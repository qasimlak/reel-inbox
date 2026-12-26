import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:reel_inbox/choices.dart';
import 'package:reel_inbox/folders.dart';
import 'package:reel_inbox/links.dart';
import 'package:reel_inbox/urdu.dart';

/// Sentences in the code that nobody sees on screen, or that stay as they are in every language.
const _notShown = {
  'Summaries and reminders', // the name of the channel in Android's own settings
  'Reel Inbox',
  'Poster', // the name of the letters
  'Roboto Condensed',
  'English',
  'Urdu',
  'Instagram, YouTube, TikTok, Facebook',
  'Authorization',
};

void main() {
  test('every text on screen has its Urdu', () {
    const one = r'''(?:'(?:[^'\\\n]|\\.)*'|"(?:[^"\\\n]|\\.)*")''';
    final text = RegExp('$one(?:\\s+$one)*');
    final missing = <String>{};
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final name = file.path.replaceAll(r'\', '/').split('/').last;
      // These hold the words sent to Gemini, not words on screen. Their messages are found below.
      final onlyProblems = const {'gemini.dart', 'reel.dart', 'pc.dart'}.contains(name);
      if (name == 'urdu.dart') continue;
      final code = file.readAsStringSync().replaceAll(
        RegExp(r'^\s*(//|import ).*$', multiLine: true),
        '',
      );
      for (final found in text.allMatches(code)) {
        final words = RegExp(one)
            .allMatches(found[0]!)
            .map((part) => part[0]!.substring(1, part[0]!.length - 1))
            .join()
            .replaceAll(r"\'", "'")
            .split(r'\n')
            .first;
        final sentence = RegExp(r'^[A-Z{].*[a-z]').hasMatch(words) && !words.contains(r'$');
        if (!sentence || _notShown.contains(words)) continue;
        final before = code.substring(0, found.start).trimRight();
        if (onlyProblems && !before.endsWith('InboxProblem(') && !before.endsWith('PcRefused(')) {
          continue;
        }
        if (Site.values.any((site) => site.label == words)) continue;
        if (!inUrdu.containsKey(words)) missing.add('$name: $words');
      }
    }
    expect(missing.join("\n"), "");
    for (final site in Site.values) {
      expect(inUrdu, contains(site.howToBringVideo));
      expect(inUrdu, contains('${site.label} ${site == Site.instagram ? 'reel' : 'video'}'));
    }
    expect(inUrdu.keys, containsAll(folders.keys));
  });

  test('Urdu keeps the places that are filled in, and is Urdu', () {
    final places = RegExp(r'\{\w+\}');
    inUrdu.forEach((english, urdu) {
      Set<String?> of(String text) => {for (final place in places.allMatches(text)) place[0]};
      expect(of(urdu), of(english), reason: english);
      expect(urdu, matches(RegExp('[\u0600-\u06FF]')), reason: english);
      // Letters and marks that belong to Arabic keyboards or Hindi, not to Urdu.
      expect(urdu, isNot(matches(RegExp('[\u0643\u064A\u0900-\u097F]'))), reason: english);
    });
  });

  test('a message of several lines is translated line by line', () {
    expect(
      translate('This video is too large.\nDetails', urdu: true),
      'یہ ویڈیو بہت بڑی ہے۔\nDetails',
    );
    expect(translate('{n} left to buy', urdu: false, fill: {'n': 3}), '3 left to buy');
  });
}
