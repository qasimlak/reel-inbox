import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reel_inbox/main.dart';
import 'package:reel_inbox/pc.dart';
import 'package:reel_inbox/phone.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'world.dart';

const token = 'abcdefghijklmnopqrstuvwxyz';
const channel = MethodChannel('reel_inbox/incoming');

void main() {
  final posted = <Map<String, dynamic>>[];
  final client = MockClient((request) async {
    if (request.method == 'POST') posted.add(jsonDecode(request.body));
    return http.Response(
      jsonEncode({
        'reels': [
          {
            'code': 'A',
            'title': 'QR code in Python',
            'status': 'ready',
            'summary': 'Four lines of code.',
            'frames': <Object>[],
          },
        ],
      }),
      200,
    );
  });

  void openedWith(WidgetTester tester, String? text) => tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async => text == null ? null : {'text': text});

  setUp(() {
    posted.clear();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });

  Future<Pc> connected() async {
    final pc = Pc(client: client);
    await pc.connect(Pairing(Uri.parse('http://127.0.0.1:9'), token));
    return pc;
  }

  testWidgets('asks to connect, and confirms before trusting a link', (tester) async {
    likeAPhone(tester);
    openedWith(tester, 'http://192.168.1.10:8787/pair?token=$token');
    final pc = Pc(client: client);
    await tester.pumpWidget(
      ReelInboxApp(
        phone: Phone(client: client),
        pc: pc,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Connect to this PC?'), findsOneWidget);
    expect(await pc.pairing(), isNull);
    await tester.tap(find.text('Connect').last);
    await tester.pumpAndSettle();
    expect(find.text('QR code in Python'), findsOneWidget);
  });

  testWidgets('sharing from Instagram saves with a note', (tester) async {
    likeAPhone(tester);
    openedWith(tester, 'https://www.instagram.com/reel/DC_zpM2A1vW/');
    await tester.pumpWidget(
      ReelInboxApp(
        phone: Phone(client: client),
        pc: await connected(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Build this for me'));
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Saved. Your PC is preparing it.'), findsOneWidget);
    expect(posted.single['note'], 'Build this for me');
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  testWidgets('opens a reel from the list', (tester) async {
    likeAPhone(tester);
    openedWith(tester, null);
    await tester.pumpWidget(
      ReelInboxApp(
        phone: Phone(client: client),
        pc: await connected(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('QR code in Python'));
    await tester.pumpAndSettle();
    expect(find.text('Send to Claude or Gemini'), findsOneWidget);
    expect(find.text('Four lines of code.'), findsOneWidget);
  });

  testWidgets('a new share is not hidden behind an open reel', (tester) async {
    likeAPhone(tester);
    openedWith(tester, null);
    await tester.pumpWidget(
      ReelInboxApp(
        phone: Phone(client: client),
        pc: await connected(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('QR code in Python'));
    await tester.pumpAndSettle();
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('incoming', {'text': reelLink})),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.text('Save this reel'), findsOneWidget);
    expect(find.text('Four lines of code.'), findsNothing);
  });

  testWidgets('a key is all the phone needs, and a shared reel shows its summary', (tester) async {
    likeAPhone(tester);
    openedWith(tester, reelLink);
    final world = World(File('test/sample.mp4').readAsBytesSync());
    final phone = Phone(client: world.client);
    await tester.pumpWidget(
      ReelInboxApp(
        phone: phone,
        pc: Pc(client: client),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Set up Reel Inbox'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'bad-key');
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.textContaining('did not accept your key'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' good-key ');
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    // The reel that opened the app was not lost while setting up.
    expect(find.text('Look at the pictures too'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, false);
    await tester.tap(find.text('Save'));
    // Receiving the video needs real time, which the test clock does not give.
    for (var i = 0; i < 50 && find.text('Three steps.').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.text('Three steps.'), findsOneWidget);
    expect(find.text('Send to Claude or Gemini'), findsOneWidget);
  });
}
