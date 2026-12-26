import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reel_inbox/colour.dart';
import 'package:reel_inbox/look.dart';
import 'package:reel_inbox/main.dart';
import 'package:reel_inbox/pc.dart';
import 'package:reel_inbox/phone.dart';
import 'package:reel_inbox/reel.dart';
import 'package:reel_inbox/summary.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'world.dart';

void main() {
  test('finds steps and code in a plain summary', () {
    final parts = partsOf(
      'It **works**.\n\nSteps:\n1. Open it\n2) Run 2**3 here\n- Salt\n```\na = 1\n  b\n```\nDone',
    );
    expect(
      [for (final part in parts) '${part.runtimeType}: ${part.text}'],
      [
        'Words: It works.',
        'Words: Steps:',
        'Point: Open it',
        'Point: Run 2**3 here',
        'Point: Salt',
        'Code: a = 1\n  b',
        'Words: Done',
      ],
    );
    expect(parts.whereType<Point>().map((point) => point.mark), ['1', '2', '']);
  });

  test('Urdu reads from right to left', () {
    expect(directionOf('1. میدہ دو کپ'), TextDirection.rtl);
    expect(directionOf('Pizza پیزا'), TextDirection.ltr);
    expect(directionOf('123'), TextDirection.ltr);
  });

  test('the colour of a reel is the one with life in it, not the most common one', () {
    List<int> dots(int count, int red, int green, int blue) => [
      for (var i = 0; i < count; i++) ...[red, green, blue, 255],
    ];
    final found = strongest([...dots(80, 128, 126, 124), ...dots(20, 220, 90, 30)]);
    expect(HSLColor.fromColor(found).hue, inInclusiveRange(10, 35));
    expect(strongest(const []), Look.ink);
  });

  testWidgets('words stay readable in the colour of any reel', (tester) async {
    double contrast(Color a, Color b) {
      final lights = [a.computeLuminance(), b.computeLuminance()]..sort();
      return (lights.last + 0.05) / (lights.first + 0.05);
    }

    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (inside) {
            context = inside;
            return const SizedBox();
          },
        ),
      ),
    );
    for (var hue = 0.0; hue < 360; hue += 15) {
      for (final saturation in [0.0, 0.3, 0.6, 1.0]) {
        for (final light in [0.05, 0.5, 0.95]) {
          final mood = HSLColor.fromAHSL(1, hue, saturation, light).toColor();
          final colors = Look.world(context, mood).colorScheme, about = '$hue $saturation $light';
          for (final behind in [colors.surface, colors.surfaceContainerHighest]) {
            expect(contrast(colors.onSurface, behind), greaterThan(7), reason: about);
            expect(contrast(colors.onSurfaceVariant, behind), greaterThan(4.5), reason: about);
            expect(contrast(colors.secondary, behind), greaterThan(4.5), reason: about);
          }
          expect(contrast(colors.onPrimary, colors.primary), greaterThan(4.5), reason: about);
          for (final brightness in Brightness.values) {
            final page = Look.theme(brightness, urdu: false).colorScheme;
            expect(
              contrast(page.onSurface, Look.wash(mood, brightness)),
              greaterThan(4.5),
              reason: about,
            );
          }
        }
      }
    }
  });

  group('the cover', () {
    late Directory folder;
    setUp(() async {
      folder = await Directory.systemTemp.createTemp('reel_covers');
      FlutterSecureStorage.setMockInitialValues({'gemini_key': 'good-key'});
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    });
    tearDown(() => folder.delete(recursive: true));

    Future<(Phone, Reel)> read(World world) async {
      final phone = Phone(client: world.client, folder: () async => folder);
      await phone.save(reelLink, '', pictures: false);
      for (var i = 0; i < 200; i++) {
        final reel = await phone.find('DC_zpM2A1vW');
        if (reel != null && !reel.busy) return (phone, reel);
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      throw StateError('never finished');
    }

    test('is kept with the reel and goes when the reel goes', () async {
      final world = World(File('test/sample.mp4').readAsBytesSync())..coverStatus = 200;
      final (phone, reel) = await read(world);
      expect(reel.summary, 'Three steps.');
      expect(
        world.asked.map((request) => '${request.url}'),
        contains('https://cdn.example/480.jpg'),
      );
      final file = phone.cover(reel)!;
      expect(file.readAsBytesSync(), [1, 2, 3]);
      await phone.delete(reel);
      expect(file.existsSync(), false);
    });

    test('may be missing without spoiling the summary', () async {
      final world = World(File('test/sample.mp4').readAsBytesSync())..coverStatus = 500;
      final (phone, reel) = await read(world);
      expect(reel.summary, 'Three steps.');
      expect(phone.cover(reel), isNull);
    });
  });

  group('on screen', () {
    late Phone phone;
    Future<void> open(WidgetTester tester, {bool blocked = false}) async {
      likeAPhone(tester);
      FlutterSecureStorage.setMockInitialValues({'gemini_key': 'good-key'});
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData({
        'reel:A': jsonEncode({
          'code': 'A',
          'title': 'Flat bread',
          'status': 'ready',
          'summary': 'Easy.\n1. Mix\n2. Bake',
          'added': 1,
        }),
        if (blocked)
          'reel:B': jsonEncode({
            'code': 'B',
            'title': 'Kept back',
            'status': 'failed',
            'error': 'No video.',
            'added': 2,
          }),
      });
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('reel_inbox/incoming'),
        (_) async => null,
      );
      final client = MockClient((_) async => http.Response('', 500));
      phone = Phone(client: client, folder: () async => throw StateError('no folder'));
      await tester.pumpWidget(
        ReelInboxApp(
          phone: phone,
          pc: Pc(client: client),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('steps can be ticked off, and stay ticked', (tester) async {
      await open(tester);
      expect(find.text('0 of 2 steps'), findsOneWidget);
      await tester.tap(find.text('Flat bread'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bake'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bake'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 2'), findsOneWidget);
      expect((await phone.find('A'))!.ticked, {1});
      await tester.tap(find.text('Mix'));
      await tester.pumpAndSettle();
      expect(find.text('2 of 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('2 of 2 steps'), findsOneWidget);
    });

    Future<void> choose(WidgetTester tester, String what) async {
      await tester.tap(find.byTooltip('More for this reel').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(what));
      await tester.pumpAndSettle();
    }

    testWidgets('a reel is finished from its menu, and it can be taken back', (tester) async {
      await open(tester);
      await choose(tester, 'Mark as done');
      expect(find.text('Flat bread'), findsNothing);
      expect((await phone.find('A'))!.done, true);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Flat bread'), findsOneWidget);
      expect((await phone.find('A'))!.done, false);
    });

    testWidgets('it asks before deleting', (tester) async {
      await open(tester);
      await choose(tester, 'Delete');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Flat bread'), findsOneWidget);
      await choose(tester, 'Delete');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Flat bread'), findsNothing);
      expect(await phone.find('A'), isNull);
    });

    testWidgets('a reel that could not be read says so, and cannot be finished', (tester) async {
      await open(tester, blocked: true);
      expect(find.text('Needs attention'), findsOneWidget);
      await tester.tap(find.byTooltip('More for this reel').first);
      await tester.pumpAndSettle();
      expect(find.text('Mark as done'), findsNothing);
      await tester.tapAt(const Offset(20, 60));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kept back'));
      await tester.pumpAndSettle();
      expect(find.text('No video.'), findsOneWidget);
      expect(find.text('Choose the video'), findsOneWidget);
    });
  });
}
