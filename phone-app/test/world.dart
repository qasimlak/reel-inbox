import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const reelLink = 'https://www.instagram.com/reel/DC_zpM2A1vW/';

/// Gives a test the screen of an ordinary phone.
void likeAPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2280);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

/// Scrolls the list until the words are on screen, and taps them.
Future<void> tapInList(WidgetTester tester, String words) async {
  // The newest reels lie side by side.
  final stage = find.byType(PageView).hitTestable();
  for (var i = 0; i < 5 && find.text(words).evaluate().isEmpty; i++) {
    if (stage.evaluate().isEmpty) break;
    await tester.fling(stage, const Offset(-300, 0), 1200);
    await tester.pumpAndSettle();
  }
  await tester.scrollUntilVisible(
    find.text(words),
    120,
    scrollable: find
        .descendant(
          of: find.byType(CustomScrollView).hitTestable(),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await Scrollable.ensureVisible(tester.element(find.text(words)), alignment: 0.4);
  await tester.pumpAndSettle();
  await tester.tap(find.text(words));
  await tester.pumpAndSettle();
}

/// Stands in for Instagram and Gemini, in the formats seen from both on 2026-12-26.
class World {
  World(this.video);

  Uint8List video;
  bool oldShape = false;
  int coverStatus = 404;
  (int, String)? geminiFails;

  /// What Gemini files the reel under, and what it answers to a question.
  Map<String, Object> sorted = {'folder': 'Coding', 'serves': 0, 'ingredients': <Object>[]};
  String answer = 'Use yoghurt.';
  final asked = <http.Request>[];
  final sentToGemini = <Map<String, dynamic>>[];

  String page = () {
    final data = jsonEncode({
      'gql_data': {
        'shortcode_media': {
          'is_video': true,
          'video_url': 'https://cdn.example/video.mp4?a=1&b=2',
          'owner': {'username': 'maker'},
          'display_url': 'https://cdn.example/1080.jpg',
          'display_resources': [
            for (final (width, height) in [(1080, 1920), (480, 853), (240, 427), (480, 480)])
              {
                'src': 'https://cdn.example/$width${height == width ? '-square' : ''}.jpg',
                'config_width': width,
                'config_height': height,
              },
          ],
          'edge_media_to_caption': {
            'edges': [
              {
                'node': {'text': 'A "quoted" caption\nwith two lines'},
              },
            ],
          },
        },
      },
    }).replaceAll('/', r'\/');
    return '<script>s.handle({"contextJSON":${jsonEncode(data)},"other":1})</script>';
  }();

  late final client = MockClient((request) async {
    asked.add(request);
    final url = request.url;
    http.Response json(Object body, [Map<String, String> headers = const {}]) =>
        http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: headers);
    if (url.path.endsWith('.jpg')) return http.Response.bytes([1, 2, 3], coverStatus);
    if (url.host == 'cdn.example') return http.Response.bytes(video, 200);
    if (url.host == 'www.youtube.com') {
      return json({
        'title': 'Naan at home',
        'author_name': 'Cook Well',
        'thumbnail_url': 'https://i.ytimg.example/hq.jpg',
      });
    }
    if (url.host == 'www.instagram.com') {
      return url.path.startsWith('/share/')
          ? http.Response('', 302, headers: {'location': '$reelLink?knvt=x'})
          : http.Response.bytes(utf8.encode(page), 200);
    }
    if (request.headers['x-goog-api-key'] == 'bad-key') {
      return http.Response('[{"error":{"code":400,"message":"API key not valid."}}]', 400);
    }
    if (url.path == '/upload/v1beta/files') {
      return json({}, {'x-goog-upload-url': 'https://generativelanguage.googleapis.com/up'});
    }
    final file = {'name': 'files/1', 'uri': 'https://files.example/1', 'state': 'ACTIVE'};
    if (url.path == '/up') return json({'file': file});
    if (url.path != '/v1beta/interactions') return json({});
    sentToGemini.add(jsonDecode(request.body) as Map<String, dynamic>);
    if (geminiFails case (final status, final body)) return http.Response(body, status);
    final text = {
      'type': 'text',
      // A question is asked without a wanted format and gets plain words back.
      'text': sentToGemini.last['response_format'] == null
          ? answer
          : jsonEncode({
              'title': 'Made up',
              'summary': 'Three steps.',
              'transcript': '[0:00] Hello.',
              ...sorted,
            }),
    };
    return json({
      'status': 'completed',
      if (oldShape)
        'outputs': [text]
      else
        'steps': [
          {'type': 'thought'},
          {
            'type': 'model_output',
            'content': [text],
          },
        ],
    });
  });
}
