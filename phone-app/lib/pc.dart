import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'inbox.dart';
import 'reel.dart';

/// The PC could not be reached at all. Shared reels wait on the phone.
class PcUnreachable extends InboxProblem {
  PcUnreachable() : super('Your PC is off or on another network. Try again when it is on.');
}

/// The PC answered, but said no.
class PcRefused extends InboxProblem {
  PcRefused(super.message, {this.forgotten = false});

  /// The pairing is no longer valid; the code must be scanned again.
  final bool forgotten;
}

class Pairing {
  const Pairing(this.address, this.token);

  final Uri address;
  final String token;

  /// Reads the link behind the PC's code, or null when it is something else.
  ///
  /// Only home-network addresses are accepted, so a web page cannot trick the app into sending
  /// your reels to a server on the internet.
  static Pairing? parse(String text) {
    final link = Uri.tryParse(text.trim());
    if (link == null) return null;
    final token = link.queryParameters['token'] ?? '';
    final Uri? address;
    if (link.scheme == 'reelinbox' && link.host == 'pair') {
      address = Uri.tryParse(link.queryParameters['address'] ?? '');
    } else if (link.scheme == 'http' && link.path == '/pair') {
      address = link;
    } else {
      return null;
    }
    if (address == null || address.scheme != 'http' || token.length < 20) return null;
    if (!isHomeAddress(address.host)) return null;
    return Pairing(Uri(scheme: 'http', host: address.host, port: address.port), token);
  }

  static bool isHomeAddress(String host) {
    final ip = InternetAddress.tryParse(host);
    if (ip == null || ip.type != InternetAddressType.IPv4) return false;
    final [a, b, _, _] = ip.rawAddress;
    return a == 10 ||
        a == 127 ||
        (a == 192 && b == 168) ||
        (a == 172 && b >= 16 && b < 32) ||
        (a == 100 && b >= 64 && b < 128); // Tailscale and similar private networks
  }
}

/// Everything the app remembers and every conversation with the PC.
class Pc extends Inbox {
  Pc({http.Client? client, SharedPreferencesAsync? memory})
    : _client = client ?? http.Client(),
      _memory = memory ?? SharedPreferencesAsync();

  static const _quick = Duration(seconds: 5);

  final http.Client _client;

  // The async version keeps no copy of its own, so the share window and the main window
  // always see each other's changes.
  final SharedPreferencesAsync _memory;

  Future<Pairing?> pairing() async {
    final address = await _memory.getString('address');
    final token = await _memory.getString('token');
    return address == null || token == null ? null : Pairing(Uri.parse(address), token);
  }

  /// Checks that the PC accepts the code before remembering it.
  Future<void> connect(Pairing pairing) async {
    await _send(pairing, 'GET', '/api/hello');
    await _memory.setString('address', '${pairing.address}');
    await _memory.setString('token', pairing.token);
  }

  Future<void> disconnect() async {
    for (final key in ['address', 'token', 'reels']) {
      await _memory.remove(key);
    }
  }

  Future<List<Reel>> reels({required bool done}) async {
    final answer = await _ask('GET', '/api/reels?prepared=1&limit=100&done=${done ? 1 : 0}');
    final list = answer['reels'] as List;
    if (!done) await _memory.setString('reels', jsonEncode(list));
    return [for (final reel in list) Reel(reel)];
  }

  /// The last list we saw, for reading away from home.
  Future<List<Reel>> rememberedReels() async {
    final text = await _memory.getString('reels');
    return [for (final reel in text == null ? const [] : jsonDecode(text)) Reel(reel)];
  }

  @override
  Future<(List<Reel>, String?)> load({required bool done}) async {
    final left = await sendWaiting();
    final notes = [if (left > 0) 'Some reels are waiting on this phone to be sent.'];
    var list = <Reel>[];
    try {
      list = await reels(done: done);
    } on PcUnreachable {
      notes.add('Your PC is off or on another network. Showing what was here last time.');
      if (!done) list = await rememberedReels();
    } on PcRefused catch (refused) {
      notes.add(refused.message);
    }
    return (list, notes.isEmpty ? null : notes.join('\n'));
  }

  /// The PC always looks at the pictures, so [pictures] changes nothing here.
  @override
  Future<Saved> save(String text, String note, {required bool pictures}) async {
    return await share(text, note)
        ? const Saved('Saved. Your PC is preparing it.')
        : const Saved(
            'Saved on this phone. Open Reel Inbox when your PC is on and nearby to send it.',
            waits: true,
          );
  }

  @override
  Future<void> setDone(Reel reel, bool done) =>
      _ask('PATCH', '/api/reels/${reel.code}', {'done': done});

  @override
  Future<void> prepare(Reel reel, {bool pictures = false}) =>
      _ask('POST', '/api/reels/${reel.code}/prepare', {});

  @override
  Future<void> delete(Reel reel) => _ask('DELETE', '/api/reels/${reel.code}');

  // Shared reels are written down first and sent second, so none is ever lost.

  Future<List<String>> waiting() async => await _memory.getStringList('outbox') ?? [];

  /// Returns true when the PC already has it, false when it waits on the phone.
  Future<bool> share(String text, String note) async {
    final item = jsonEncode({'text': text, 'note': note});
    await _memory.setStringList('outbox', [...await waiting(), item]);
    return await sendWaiting() == 0;
  }

  /// Sends what is waiting and returns how many are left.
  Future<int> sendWaiting() async {
    for (final item in await waiting()) {
      try {
        await _ask('POST', '/api/reels', jsonDecode(item) as Map<String, dynamic>);
      } on PcUnreachable {
        break;
      } on PcRefused catch (refused) {
        if (refused.forgotten) break;
        // The PC will never accept this one, so do not let it block the others.
      }
      // Read again: another share may have been added while we were sending.
      await _memory.setStringList('outbox', [...await waiting()]..remove(item));
    }
    return (await waiting()).length;
  }

  Future<Map<String, dynamic>> _ask(String method, String path, [Object? body]) async {
    final known = await pairing();
    if (known == null) throw PcRefused('Connect this phone to your PC first.', forgotten: true);
    try {
      return await _send(known, method, path, body);
    } on PcUnreachable {
      final found = await _findAgain(known);
      if (found == null) rethrow;
      await _memory.setString('address', '${found.address}');
      return _send(found, method, path, body);
    }
  }

  Future<Map<String, dynamic>> _send(
    Pairing pairing,
    String method,
    String path, [
    Object? body,
  ]) async {
    final request = http.Request(method, pairing.address.resolve(path))
      ..headers['Authorization'] = 'Bearer ${pairing.token}';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    // Preparing a summary again keeps the PC busy for a while.
    final patience = path.endsWith('/prepare') ? const Duration(minutes: 5) : _quick;
    final http.Response response;
    try {
      response = await http.Response.fromStream(await _client.send(request).timeout(patience));
    } on Exception {
      throw PcUnreachable();
    }
    if (response.statusCode == 401) {
      throw PcRefused('This phone is no longer connected. Scan the code again.', forgotten: true);
    }
    Object? answer;
    try {
      answer = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw PcRefused('The PC gave an unexpected answer. Is Reel Inbox up to date there?');
    }
    if (response.statusCode >= 400 || answer is! Map<String, dynamic>) {
      throw PcRefused(answer is Map ? '${answer['error']}' : 'Something went wrong.');
    }
    return answer;
  }

  /// Routers hand out new addresses. Ask the network who holds our secret, without saying it.
  Future<Pairing?> _findAgain(Pairing known) async {
    final random = Random.secure();
    final nonce = [
      for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      final question = utf8.encode(jsonEncode({'find': 'reel-inbox', 'nonce': nonce}));
      socket.send(question, InternetAddress('255.255.255.255'), known.address.port);
      await for (final _ in socket.timeout(const Duration(seconds: 2))) {
        final packet = socket.receive();
        if (packet == null) continue;
        final port = provenPort(packet.data, known.token, nonce);
        if (port != null && Pairing.isHomeAddress(packet.address.address)) {
          final address = Uri(scheme: 'http', host: packet.address.address, port: port);
          return Pairing(address, known.token);
        }
      }
    } on Exception {
      return null; // no Wi-Fi, or nobody answered in time
    } finally {
      socket?.close();
    }
    return null;
  }

  static int? provenPort(List<int> packet, String token, String nonce) {
    try {
      final answer = jsonDecode(utf8.decode(packet));
      final proof = Hmac(sha256, utf8.encode(token)).convert(utf8.encode(nonce));
      return answer['proof'] == '$proof' ? answer['port'] as int : null;
    } catch (_) {
      return null; // not from our PC
    }
  }
}
