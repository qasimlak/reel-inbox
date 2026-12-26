import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gemini.dart';
import 'host.dart';
import 'inbox.dart';
import 'instagram.dart';
import 'links.dart';
import 'reel.dart';
import 'results.dart';
import 'sound.dart';
import 'youtube.dart';

/// Reads reels on this phone with the person's own Gemini key. No PC is involved.
class Phone extends Inbox {
  Phone({
    http.Client? client,
    SharedPreferencesAsync? memory,
    FlutterSecureStorage? safe,
    Future<Directory> Function() folder = getApplicationSupportDirectory,
  }) : this._(client ?? http.Client(), memory ?? SharedPreferencesAsync(), safe, folder);

  Phone._(http.Client client, this._memory, FlutterSecureStorage? safe, this._findFolder)
    : _instagram = Instagram(client),
      _gemini = Gemini(client),
      _youtube = YouTube(client),
      _safe = safe ?? const FlutterSecureStorage();

  final Instagram _instagram;
  final Gemini _gemini;
  final YouTube _youtube;
  final SharedPreferencesAsync _memory;

  /// The phone's own protected storage, because the key works like a password.
  final FlutterSecureStorage _safe;

  final Future<Directory> Function() _findFolder;

  /// Where covers are kept. An iPhone moves it with every update, so only names are remembered.
  Directory? _folder;

  bool _working = false, _again = false;

  /// The language for summaries and answers, or empty for simple English.
  String Function() language = () => '';

  /// Told when a reel is read, or could not be. [holdTitle] is what the phone shows meanwhile.
  void Function(Reel reel)? onFinished;
  String Function() holdTitle = () => 'Reading your reel';

  Future<String?> key() => _safe.read(key: 'gemini_key');

  /// Checks that Google accepts the key before remembering it.
  Future<void> useKey(String key) async {
    await _gemini.check(key);
    await _safe.write(key: 'gemini_key', value: key);
  }

  Future<void> forgetKey() => _safe.delete(key: 'gemini_key');

  @override
  Future<(List<Reel>, String?)> load({required bool done}) async {
    await _openFolder();
    work(); // picks up anything that was cut off when the app was closed
    return (
      [
        for (final reel in await _all())
          if (reel.done == done) reel,
      ],
      null,
    );
  }

  File? cover(Reel reel) => reel.hasCover && _folder != null ? _coverFile(reel.code) : null;

  File _coverFile(String code) => File('${_folder!.path}/cover_$code.jpg');
  File _videoFile(String code) => File('${_folder!.path}/video_$code.mp4');

  /// The reel's video on this phone, if it is still here. Steps are shown from it.
  Future<File?> video(Reel reel) async {
    await _openFolder();
    for (final file in [
      if (reel.file.isNotEmpty) File(reel.file),
      if (_folder != null) _videoFile(reel.code),
    ]) {
      if (await file.exists()) return file;
    }
    return null;
  }

  /// The newest videos stay, as long as they fit in this.
  static const _roomForVideos = 500 * 1024 * 1024;

  Future<List<File>> _videos() async {
    await _openFolder();
    return [
      if (_folder case final folder?)
        await for (final file in folder.list())
          if (file is File && RegExp(r'video_[\w-]+\.mp4$').hasMatch(file.path)) file,
    ];
  }

  Future<int> videoBytes() async {
    var all = 0;
    for (final file in await _videos()) {
      all += await file.length();
    }
    return all;
  }

  /// Frees the room that videos take. The reels keep their text.
  Future<void> deleteVideos() async {
    for (final file in await _videos()) {
      await file.delete();
    }
    notifyListeners();
  }

  Future<void> _keepVideo(Reel reel, Uint8List video) async {
    try {
      await _openFolder();
      if (_folder == null) return;
      await _videoFile(reel.code).writeAsBytes(video);
      final kept = [for (final file in await _videos()) (file, await file.stat())]
        ..sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
      var room = _roomForVideos;
      for (final (file, about) in kept) {
        room -= about.size;
        if (room < 0) await file.delete();
      }
    } catch (_) {
      // Only for watching again; the reel is read without it.
    }
  }

  Future<void> _openFolder() async {
    try {
      _folder ??= await _findFolder();
    } catch (_) {
      // Reels work without their covers.
    }
  }

  Future<Reel?> find(String code) async {
    return (await _kept)[code];
  }

  @override
  Future<Saved> save(String text, String note, {required bool pictures}) async {
    final link = findLink(text);
    if (link == null) throw InboxProblem('That has no video link in it.');
    final name = link.site == Site.instagram ? 'reel' : 'video';
    return _add(link.code, note, pictures, {
      'url': '${link.address}',
      'title': '${link.site.label} $name',
    });
  }

  /// A video from the phone, for private reels or ones Instagram does not show.
  Future<Saved> saveVideo(String path, String note, {required bool pictures}) => _add(
    'video_${DateTime.now().millisecondsSinceEpoch}',
    note,
    pictures,
    {'file': path, 'title': 'Video from this phone'},
  );

  Future<Saved> _add(String code, String note, bool pictures, Map<String, String> source) async {
    final reel = {
      ...source,
      'code': code,
      'note': note,
      'pictures': pictures,
      'status': 'queued',
      'added': DateTime.now().millisecondsSinceEpoch,
    };
    await _write(code, reel);
    work();
    return Saved('Saved.', reel: Reel(reel));
  }

  @override
  Future<void> prepare(Reel reel, {bool pictures = false}) async {
    await _change(reel.code, {'status': 'queued', 'error': '', 'pictures': pictures});
    work();
  }

  /// The newest reel that still needs its video, for when one is shared from the gallery.
  Future<Reel?> waitingForVideo() async => (await _all())
      .where((reel) => reel.status == 'failed' && reel.url.isNotEmpty && reel.file.isEmpty)
      .firstOrNull;

  /// Asks Gemini about a reel and keeps the answer with it.
  Future<void> ask(Reel reel, String question) async {
    final answer = await _gemini.answer(await _needKey(), reel, question, language: language());
    final now = await find(reel.code);
    await _change(reel.code, {
      'asked': [
        ...now?.json['asked'] as List? ?? const [],
        {'question': question, 'answer': answer},
      ],
    });
  }

  /// Finds the folder and ingredients of a reel that was read before the app looked for them.
  Future<void> sort(Reel reel) async {
    await _change(reel.code, await _gemini.sort(await _needKey(), reel, language: language()));
  }

  /// Remembers how it went when the person tried it.
  Future<void> remember(Reel reel, Result? result, String learned) =>
      _change(reel.code, {'result': result?.name ?? '', 'learned': learned});

  /// Every reel, newest first, done or not.
  Future<List<Reel>> everything() => _all();

  /// Holds a reel against general knowledge and the person's other reels, those of its own folder
  /// first. Kept with the reel.
  Future<void> weigh(Reel reel) async {
    final key = await _needKey();
    final others = [
      for (final other in await _all())
        if (other.code != reel.code && other.summary.isNotEmpty) other,
    ];
    final near = [
      ...others.where((other) => other.folder == reel.folder),
      ...others.where((other) => other.folder != reel.folder),
    ];
    final check = await _gemini.weigh(key, reel, near.take(25).toList(), language: language());
    await _change(reel.code, {'check': check});
  }

  /// The food at home, as the person last left it.
  Future<List<String>> atHome() async => await _memory.getStringList('at_home') ?? const [];
  Future<void> keepAtHome(List<String> items) => _memory.setStringList('at_home', items);

  Future<List<String>> foodIn(Uint8List photo) async =>
      _gemini.foodIn(await _needKey(), photo, language: language());

  /// Which of the saved recipes can be cooked, those that need the least shopping first.
  Future<List<Meal>> mealsFrom(List<String> home) async {
    final recipes = (await _all()).where((reel) => reel.ingredients.isNotEmpty).take(40).toList();
    return _gemini.match(await _needKey(), home, recipes, language: language());
  }

  Future<String> _needKey() async {
    final key = await this.key();
    if (key == null) throw InboxProblem('Add your Gemini key first.');
    return key;
  }

  Future<void> remind(Reel reel, DateTime? when) =>
      _change(reel.code, {'remind': when?.millisecondsSinceEpoch ?? 0});

  /// Everything about every reel, with its cover. The key is never part of it.
  Future<List<Map<String, dynamic>>> export() async => [
    for (final reel in await _all())
      {
        ...reel.json,
        if (cover(reel) case final file? when file.existsSync())
          'cover_picture': base64Encode(await file.readAsBytes()),
      }..remove('file'), // a path that only means something on this phone
  ];

  /// Adds reels from a backup. Ones that are already here stay as they are.
  Future<int> restore(List<dynamic> reels) async {
    await _openFolder();
    var added = 0;
    for (final one in reels) {
      if (one is! Map) continue;
      final json = one.cast<String, dynamic>(), code = json['code'];
      if (code is! String || !RegExp(r'^[\w-]+$').hasMatch(code)) continue;
      if (await find(code) != null) continue;
      final picture = json.remove('cover_picture');
      if (picture is String && _folder != null) {
        await _coverFile(code).writeAsBytes(base64Decode(picture));
      } else {
        json.remove('cover');
      }
      await _write(code, json);
      added++;
    }
    return added;
  }

  /// Gives a reel the video that Instagram would not.
  /// A new wish replaces the one from before.
  Future<Saved> attach(Reel reel, String path, {String note = '', bool pictures = false}) async {
    await _change(reel.code, {'file': path, if (note.isNotEmpty) 'note': note});
    await prepare(reel, pictures: pictures || reel.usesPictures);
    return Saved('Saved.', reel: await find(reel.code) ?? reel);
  }

  @override
  Future<void> setDone(Reel reel, bool done) => _change(reel.code, {'done': done});

  Future<void> tick(Reel reel, Set<int> ticked) => _change(reel.code, {'ticked': ticked.toList()});

  @override
  Future<void> delete(Reel reel) async {
    (await _kept).remove(reel.code);
    await _memory.remove('reel:${reel.code}');
    for (final file in [cover(reel), if (_folder != null) _videoFile(reel.code)]) {
      try {
        await file?.delete();
      } on FileSystemException {
        // It was already gone.
      }
    }
    notifyListeners();
  }

  /// Reads waiting reels one after another. Calling it again while it works is harmless.
  Future<void> work() async {
    _again = true;
    if (_working) return;
    _working = true;
    var held = false;
    try {
      while (_again) {
        _again = false;
        // The oldest first. "working" means the app was closed in the middle of it.
        for (final reel in (await _all()).reversed) {
          if (reel.status != 'queued' && reel.status != 'working') continue;
          if (!held) await Host.hold(holdTitle());
          held = true;
          await _read(reel);
          if (await find(reel.code) case final done?) onFinished?.call(done);
        }
      }
    } finally {
      _working = false;
      if (held) await Host.release();
    }
  }

  Future<void> _read(Reel reel) async {
    Future<void> stage(String text) =>
        _change(reel.code, {'status': 'working', 'stage': text, 'error': ''});
    try {
      final key = await _needKey();
      await stage('Getting the video');
      var author = reel.author, caption = reel.caption;
      final Uint8List video;
      final site = reel.site;
      final here = await this.video(reel);
      if (here != null) {
        video = await _open(here);
      } else if (reel.file.isNotEmpty) {
        throw InboxProblem('The phone no longer has this video. Choose it again below.');
      } else if (site == Site.youtube) {
        return await _watchYouTube(reel, key);
      } else if (site == null || !site.fetchable) {
        throw InboxProblem((site ?? Site.instagram).howToBringVideo);
      } else {
        final post = await _instagram.post(Uri.parse(reel.url));
        (author, caption) = (post.author, post.caption);
        // Kept even without the video, so there is something to read and send on.
        await _change(reel.code, {'author': author, 'caption': caption});
        if (post.cover case final picture? when !reel.hasCover) await _keepCover(reel, picture);
        final address = post.video;
        if (address == null) {
          throw InboxProblem(
            'Instagram does not give this video to other apps, often because of its music.\n'
            '${Site.instagram.howToBringVideo}',
          );
        }
        video = await _instagram.download(address);
      }
      await _keepVideo(reel, video);
      // Without sound we can use, the pictures are all there is.
      final sound = reel.usesPictures ? null : soundOnly(video);
      final watching = sound == null;
      await stage(watching ? 'Gemini is watching it' : 'Gemini is listening to it');
      final reading = await _gemini.read(
        key: key,
        media: sound ?? video,
        pictures: watching,
        author: author,
        caption: caption,
        note: reel.note,
        language: language(),
      );
      await _finish(reel, reading, author: author, caption: caption, pictures: watching);
    } on InboxProblem catch (problem) {
      await _fail(reel, problem.message);
    } catch (_) {
      await _fail(reel, 'Something went wrong. Try again.');
    }
  }

  Future<void> _finish(
    Reel reel,
    Reading reading, {
    required String author,
    required String caption,
    required bool pictures,
  }) => _change(reel.code, {
    ...reading,
    'status': 'ready',
    'stage': '',
    'author': author,
    'caption': caption,
    'title': reading['title'] == '' ? reel.title : reading['title'],
    'ticked': <int>[],
    'check': null, // it was about the text from before
    'pictures': pictures,
  });

  Future<void> _watchYouTube(Reel reel, String key) async {
    final address = Uri.parse(reel.url);
    final about = await _youtube.about(address);
    await _change(reel.code, {'author': about.author, 'caption': about.title});
    if (about.cover case final picture? when !reel.hasCover) await _keepCover(reel, picture);
    await _change(reel.code, {'status': 'working', 'stage': 'Gemini is watching it'});
    final reading = await _gemini.watch(
      key: key,
      address: address,
      author: about.author,
      caption: about.title,
      note: reel.note,
      language: language(),
    );
    await _finish(reel, reading, author: about.author, caption: about.title, pictures: true);
  }

  Future<void> _keepCover(Reel reel, Uri picture) async {
    try {
      await _openFolder();
      if (_folder == null) return;
      await _coverFile(reel.code).writeAsBytes(await _instagram.cover(picture));
      await _change(reel.code, {'cover': true});
    } catch (_) {
      // Only decoration, so the reel is read without it.
    }
  }

  /// A reel that was read before stays readable when reading it again fails.
  Future<void> _fail(Reel reel, String message) => _change(reel.code, {
    'status': reel.summary.isEmpty ? 'failed' : 'ready',
    'stage': '',
    'error': message,
  });

  Future<Uint8List> _open(File file) async {
    if (await file.length() > Instagram.maxVideoBytes) {
      throw InboxProblem('This video is too large. Choose one under 100 MB.');
    }
    return file.readAsBytes();
  }

  /// Every reel by its code. Read from the phone once, then kept in step by [_write].
  late final Future<Map<String, Reel>> _kept = () async {
    final kept = await _memory.getAll();
    return {
      for (final MapEntry(:key, :value) in kept.entries)
        if (key.startsWith('reel:') && value is String)
          key.substring(5): Reel(jsonDecode(value) as Map<String, dynamic>),
    };
  }();

  Future<List<Reel>> _all() async =>
      (await _kept).values.toList()..sort((a, b) => b.added.compareTo(a.added));

  Future<void> _write(String code, Map<String, dynamic> reel) async {
    (await _kept)[code] = Reel(reel);
    await _memory.setString('reel:$code', jsonEncode(reel));
    notifyListeners();
  }

  Future<void> _change(String code, Map<String, dynamic> changes) async {
    final reel = await find(code);
    if (reel != null) await _write(code, {...reel.json, ...changes}); // null: deleted meanwhile
  }
}
