import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'food.dart';
import 'inbox.dart';
import 'phone.dart';

/// One file with every reel and the shopping list. The Gemini key is never in it.
Future<File> makeBackup(Phone phone, ShoppingList shopping) async {
  final day = DateTime.now().toIso8601String().substring(0, 10);
  final file = File('${(await getTemporaryDirectory()).path}/reel-inbox-$day.json');
  return file.writeAsString(
    jsonEncode({'reel_inbox': 1, 'reels': await phone.export(), 'shopping': shopping.json}),
  );
}

/// Adds what is missing and returns how many reels came back.
Future<int> readBackup(String text, Phone phone, ShoppingList shopping) async {
  final Object? kept;
  try {
    kept = jsonDecode(text);
  } on FormatException {
    throw InboxProblem('This is not a Reel Inbox backup.');
  }
  if (kept is! Map || kept['reel_inbox'] == null || kept['reels'] is! List) {
    throw InboxProblem('This is not a Reel Inbox backup.');
  }
  final added = await phone.restore(kept['reels'] as List);
  await shopping.load();
  if (shopping.items.isEmpty && kept['shopping'] is List) {
    await shopping.replaceAll(kept['shopping'] as List);
  }
  return added;
}
