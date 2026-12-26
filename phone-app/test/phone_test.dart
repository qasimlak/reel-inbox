import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reel_inbox/inbox.dart';
import 'package:reel_inbox/instagram.dart';
import 'package:reel_inbox/phone.dart';
import 'package:reel_inbox/reel.dart';
import 'package:reel_inbox/sound.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'world.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sample = File('test/sample.mp4').readAsBytesSync();

  group('links', () {
    test('finds the post and drops tracking', () {
      for (final (text, code, address) in [
        (
          'Look https://www.instagram.com/reel/DC_zpM2A1vW/?igsh=x',
          'DC_zpM2A1vW',
          '/reel/DC_zpM2A1vW/',
        ),
        ('https://instagram.com/reels/DC_zpM2A1vW', 'DC_zpM2A1vW', '/reel/DC_zpM2A1vW/'),
        ('https://www.instagram.com/some.one/p/ABCDEFG/', 'ABCDEFG', '/p/ABCDEFG/'),
        ('https://www.instagram.com/share/reel/Bt-Fh/', 'share_Bt-Fh', '/share/reel/Bt-Fh/'),
        ('https://www.instagram.com/share/Bt-Fh', 'share_Bt-Fh', '/share/Bt-Fh/'),
      ]) {
        final link = Instagram.find(text)!;
        expect((link.code, link.address.path), (code, address), reason: text);
      }
      for (final other in [
        '',
        'hello',
        'https://www.instagram.com/someone/',
        'https://x.com/reel/ABCDEFG',
      ]) {
        expect(Instagram.find(other), isNull, reason: other);
      }
    });

    test('follows a short share link to the real post', () async {
      final world = World(sample);
      final post = await Instagram(
        world.client,
      ).post(Uri.parse('https://www.instagram.com/share/reel/Bt-Fh/'));
      expect((post.author, post.caption), ('maker', 'A "quoted" caption\nwith two lines'));
      expect(post.video!.host, 'cdn.example');
      expect(world.asked.map((r) => r.url.path), [
        '/share/reel/Bt-Fh/',
        '/p/DC_zpM2A1vW/embed/captioned/',
      ]);
    });

    test('explains a post that is not public', () {
      final world = World(sample)..page = '<html>Log in</html>';
      expect(
        Instagram(world.client).post(Uri.parse(reelLink)),
        throwsA(isA<InboxProblem>().having((p) => p.message, 'message', contains('logged-in'))),
      );
    });
  });

  group('sound', () {
    test('comes out as a complete AAC file', () {
      final sound = soundOnly(sample)!;
      var at = 0, pieces = 0;
      while (at < sound.length) {
        expect((sound[at], sound[at + 1]), (0xFF, 0xF1));
        at += (sound[at + 3] & 3) << 11 | sound[at + 4] << 3 | sound[at + 5] >> 5;
        pieces++;
      }
      expect((at, pieces), (sound.length, 21));
    });

    test('is null for anything unreadable', () {
      expect(soundOnly(Uint8List(0)), isNull);
      expect(soundOnly(Uint8List.fromList(utf8.encode('not a video at all'))), isNull);
      for (var end = 0; end < sample.length; end += 97) {
        soundOnly(Uint8List.sublistView(sample, 0, end)); // must not throw
      }
    });
  });

  group('phone', () {
    late World world;
    late Phone phone;

    setUp(() async {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      FlutterSecureStorage.setMockInitialValues({});
      world = World(sample);
      phone = Phone(client: world.client);
      await phone.useKey('good-key');
    });

    Future<Reel> settled(String code) async {
      for (var i = 0; i < 200; i++) {
        final reel = await phone.find(code);
        if (reel != null && !reel.busy) return reel;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      fail('never finished');
    }

    test('sends only the sound unless pictures are wanted', () async {
      final saved = await phone.save('See $reelLink', 'Give me the steps', pictures: false);
      var reel = await settled(saved.reel!.code);
      expect((reel.status, reel.title, reel.summary), ('ready', 'Made up', 'Three steps.'));
      expect((reel.author, reel.transcript), ('maker', '[0:00] Hello.'));

      var [text, media] = world.sentToGemini.single['input'] as List;
      expect((media['type'], media['mime_type']), ('audio', 'audio/aac'));
      expect(base64Decode(media['data']), soundOnly(sample));
      expect(text['text'], allOf(contains('Give me the steps'), contains('A "quoted" caption')));
      expect(world.sentToGemini.single['store'], false);
      for (final request in world.asked) {
        expect('${request.url}', isNot(contains('good-key')));
        if (request.url.host != 'generativelanguage.googleapis.com') {
          expect(request.headers.values, isNot(contains('good-key')));
        }
      }

      await phone.prepare(reel, pictures: true);
      reel = await settled(reel.code);
      expect(reel.usesPictures, true);
      [text, media] = world.sentToGemini.last['input'] as List;
      expect((media['type'], media['mime_type']), ('video', 'video/mp4'));
      expect(base64Decode(media['data']), sample);
    });

    test('reads the other reply shape from Google too', () async {
      world.oldShape = true;
      final saved = await phone.save(reelLink, '', pictures: false);
      expect((await settled(saved.reel!.code)).summary, 'Three steps.');
    });

    test('uploads large videos first and removes them afterwards', () async {
      world.video = Uint8List(15 * 1024 * 1024)..setAll(0, sample);
      final saved = await phone.save(reelLink, '', pictures: true);
      expect((await settled(saved.reel!.code)).status, 'ready');
      final media = (world.sentToGemini.single['input'] as List).last as Map;
      expect((media['uri'], media.containsKey('data')), ('https://files.example/1', false));
      await Future<void>.delayed(Duration.zero);
      expect(world.asked.last.method, 'DELETE');
    });

    test('says what went wrong, and can try again', () async {
      for (final (status, body, words) in [
        (
          400,
          '[{"error":{"code":400,"message":"API key not valid. Please pass a valid API key."}}]',
          'did not accept your key',
        ),
        (401, '{"error":{"code":"authentication","message":"x"}}', 'did not accept your key'),
        (429, '{"error":{"code":"quota_exceeded","message":"x"}}', 'free limit'),
        (200, '{"status":"completed","steps":[]}', 'no summary'),
        (200, '{"status":"incomplete","steps":[]}', 'too long'),
        (404, 'not json', 'could not read'),
      ]) {
        world.geminiFails = (status, body);
        final saved = await phone.save(reelLink, '', pictures: false);
        final reel = await settled(saved.reel!.code);
        expect(reel.status, 'failed');
        expect(reel.problem, contains(words));
      }
      world.geminiFails = null;
      final reel = (await phone.find('DC_zpM2A1vW'))!;
      await phone.prepare(reel);
      expect((await settled(reel.code)).status, 'ready');

      // A reel that was read before stays readable.
      world.geminiFails = (429, '{}');
      await phone.prepare(reel, pictures: true);
      final after = await settled(reel.code);
      expect((after.status, after.summary), ('ready', 'Three steps.'));
      expect(after.problem, contains('free limit'));
    });

    test('when Instagram keeps the video back, a chosen video can take its place', () async {
      world.page = world.page.replaceAll('video_url', 'nothing');
      final saved = await phone.save(reelLink, 'Summarise it', pictures: false);
      var reel = await settled(saved.reel!.code);
      expect((reel.status, reel.author, reel.caption.isEmpty), ('failed', 'maker', false));
      expect(reel.problem, contains('Download'));
      expect(world.sentToGemini, isEmpty);

      await phone.attach(reel, 'test/sample.mp4');
      reel = await settled(reel.code);
      expect((reel.status, reel.author, reel.problem), ('ready', 'maker', ''));
      expect(
        (world.sentToGemini.single['input'] as List).first['text'],
        contains('"quoted" caption'),
      );
    });

    test('a wrong key is not kept', () async {
      final fresh = Phone(client: world.client);
      await fresh.forgetKey();
      await expectLater(fresh.useKey('bad-key'), throwsA(isA<InboxProblem>()));
      expect(await fresh.key(), isNull);
    });

    test('a deleted reel does not come back', () async {
      final saved = await phone.save(reelLink, '', pictures: false);
      await phone.delete(saved.reel!);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(await phone.find(saved.reel!.code), isNull);
    });

    test('continues a reel that was cut off when the app closed', () async {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData({
        'reel:DC_zpM2A1vW': jsonEncode({
          'code': 'DC_zpM2A1vW',
          'url': reelLink,
          'status': 'working',
          'stage': 'Getting the video',
        }),
      });
      phone = Phone(client: world.client);
      await phone.load(done: false);
      expect((await settled('DC_zpM2A1vW')).status, 'ready');
    });

    test('a video chosen on the phone needs no Instagram', () async {
      final saved = await phone.saveVideo('test/sample.mp4', '', pictures: false);
      expect((await settled(saved.reel!.code)).status, 'ready');
      expect(world.asked.map((r) => r.url.host).toSet(), {'generativelanguage.googleapis.com'});
      final gone = await phone.saveVideo('test/gone.mp4', '', pictures: false);
      expect((await settled(gone.reel!.code)).problem, contains('no longer has'));
    });
  });
}
