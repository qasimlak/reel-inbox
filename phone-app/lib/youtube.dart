import 'dart:convert';

import 'package:http/http.dart' as http;

import 'inbox.dart';

/// YouTube's own public description of a video (oEmbed). The video itself is opened by Gemini.
class YouTube {
  YouTube(this._client);

  final http.Client _client;

  Future<({String title, String author, Uri? cover})> about(Uri video) async {
    final http.Response response;
    try {
      response = await _client
          .get(Uri.https('www.youtube.com', '/oembed', {'format': 'json', 'url': '$video'}))
          .timeout(const Duration(seconds: 30));
    } on Exception {
      throw InboxProblem('Could not reach YouTube. Check your internet connection and try again.');
    }
    if (response.statusCode != 200) {
      throw InboxProblem('This YouTube video is private or was removed.');
    }
    final about = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final cover = Uri.tryParse('${about['thumbnail_url'] ?? ''}');
    return (
      title: '${about['title'] ?? ''}',
      author: '${about['author_name'] ?? ''}',
      cover: cover != null && cover.isScheme('https') ? cover : null,
    );
  }
}
