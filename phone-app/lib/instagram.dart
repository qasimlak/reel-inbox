import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'inbox.dart';

/// Everything the phone knows about Instagram's website. This is the only file to replace if you
/// switch to an official or licensed way of getting reels.
class Instagram {
  Instagram(this._client);

  static const _patience = Duration(seconds: 30);
  static const maxVideoBytes = 100 * 1024 * 1024;
  static const _maxCoverBytes = 3 * 1024 * 1024;

  final http.Client _client;

  static final _link = RegExp(
    r'https?://(?:www\.|m\.)?(?:instagram\.com|instagr\.am)/(share/)?'
    r'(?:(?!share/|reels?/|p/|tv/)[\w.]+/)?(?:(reels?|p|tv)/)?([\w-]{5,})',
  );

  /// The first post in shared text, with tracking removed, or null.
  static ({String code, Uri address})? find(String text) {
    for (final match in _link.allMatches(text)) {
      final share = match[1] != null, kind = match[2], code = match[3]!;
      if (share) {
        final path = 'share/${kind == null ? '' : '$kind/'}$code/';
        return (code: 'share_$code', address: Uri.https('www.instagram.com', path));
      }
      if (kind == null) continue; // a profile page, not a post
      final folder = kind.startsWith('reel') ? 'reel' : kind;
      return (code: code, address: Uri.https('www.instagram.com', '$folder/$code/'));
    }
    return null;
  }

  /// One public post, read from the page Instagram offers for embedding. Nobody is logged in.
  /// The video is null when Instagram keeps it back, which it does for much licensed music.
  Future<({Uri? video, Uri? cover, String author, String caption})> post(Uri address) async {
    final code = await _realCode(address);
    final page = await _text(Uri.https('www.instagram.com', 'p/$code/embed/captioned/'));
    final media = _media(page);
    if (media == null) {
      throw InboxProblem(
        'Instagram only shows this one to logged-in people, or it was removed. '
        'If you have the video on this phone, choose it below.',
      );
    }
    if (media['is_video'] != true) {
      throw InboxProblem('This is a photo post. Reel Inbox can only read videos.');
    }
    final video = Uri.tryParse(media['video_url'] as String? ?? '');
    final cover = Uri.tryParse(_cover(media));
    final captions = (media['edge_media_to_caption'] as Map?)?['edges'] as List? ?? const [];
    return (
      video: video != null && video.isScheme('https') ? video : null,
      cover: cover != null && cover.isScheme('https') ? cover : null,
      author: (media['owner'] as Map?)?['username'] as String? ?? '',
      caption: captions.isEmpty ? '' : '${(captions.first as Map)['node']?['text'] ?? ''}'.trim(),
    );
  }

  /// The smallest upright picture that still looks sharp on a phone.
  static String _cover(Map<String, dynamic> media) {
    var best = media['display_url'] as String? ?? '', width = 1 << 20;
    for (final size in media['display_resources'] as List? ?? const []) {
      if (size case {
        'src': final String src,
        'config_width': final int w,
        'config_height': final int h,
      } when w >= 480 && w < width && h > w) {
        (best, width) = (src, w);
      }
    }
    return best;
  }

  Future<Uint8List> cover(Uri picture) => _get(picture, _maxCoverBytes);

  Future<Uint8List> download(Uri video) => _get(video, maxVideoBytes);

  Future<Uint8List> _get(Uri address, int most) async {
    final bytes = BytesBuilder(copy: false);
    try {
      final response = await _client.send(http.Request('GET', address)).timeout(_patience);
      if (response.statusCode != 200) throw _refused(response.statusCode);
      await for (final part in response.stream.timeout(_patience)) {
        bytes.add(part);
        if (bytes.length > most) throw InboxProblem('This video is too large.');
      }
    } on InboxProblem {
      rethrow;
    } on Exception {
      throw _unreachable();
    }
    return bytes.takeBytes();
  }

  /// Short share links only point at the post, so follow them to the real one.
  Future<String> _realCode(Uri address) async {
    for (var hop = 0; hop < 4; hop++) {
      final link = find('$address');
      if (link != null && !link.code.startsWith('share_')) return link.code;
      final http.StreamedResponse response;
      try {
        final request = http.Request('GET', address)..followRedirects = false;
        response = await _client.send(request).timeout(_patience);
        unawaited(response.stream.drain<void>().catchError((_) {}));
      } on Exception {
        throw _unreachable();
      }
      final next = response.headers['location'];
      if (next == null) break;
      address = address.resolve(next);
      if (!address.host.endsWith('instagram.com')) break;
    }
    throw InboxProblem('This share link did not lead to a reel. Open the reel and share it again.');
  }

  Future<String> _text(Uri address) async {
    final http.Response response;
    try {
      response = await _client.get(address).timeout(_patience);
    } on Exception {
      throw _unreachable();
    }
    if (response.statusCode != 200) throw _refused(response.statusCode);
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  /// The page carries its data as JSON inside a JSON string.
  static Map<String, dynamic>? _media(String page) {
    final found = RegExp(r'"contextJSON":("(?:[^"\\]|\\.)*")').firstMatch(page);
    if (found == null) return null;
    try {
      final data = jsonDecode(jsonDecode(found[1]!) as String) as Map<String, dynamic>;
      return (data['gql_data'] as Map?)?['shortcode_media'] as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }

  static InboxProblem _refused(int status) => InboxProblem(
    status == 429
        ? 'Instagram asked us to slow down. Try this one again later.'
        : 'Instagram did not let us open this reel. Try again later.',
  );

  static InboxProblem _unreachable() =>
      InboxProblem('Could not reach Instagram. Check your internet connection and try again.');
}
