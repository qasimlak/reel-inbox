import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'alerts.dart';
import 'food.dart';
import 'urdu.dart';

/// What the person picked in Settings.
class Choices extends ChangeNotifier {
  Choices([SharedPreferencesAsync? memory]) : _memory = memory ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _memory;

  bool _urdu = false;
  String _summaries = '';

  /// The app's own language.
  bool get urdu => _urdu;

  /// The language of summaries: English, Urdu, or empty for the app's language.
  String get summaries => _summaries;

  /// What Gemini is told. Empty keeps its usual rule, simple English.
  String get writeIn => _summaries.isNotEmpty ? _summaries : (_urdu ? 'Urdu' : '');

  Future<void> load() async {
    _urdu = await _memory.getBool('urdu') ?? false;
    _summaries = await _memory.getString('summaries') ?? '';
    notifyListeners();
  }

  Future<void> setUrdu(bool urdu) {
    _urdu = urdu;
    notifyListeners();
    return _memory.setBool('urdu', urdu);
  }

  Future<void> setSummaries(String language) {
    _summaries = language;
    notifyListeners();
    return _memory.setString('summaries', language);
  }
}

/// What every screen may need, without handing it down one by one.
class Tools extends InheritedWidget {
  const Tools({
    super.key,
    required this.choices,
    required this.shopping,
    required this.alerts,
    required super.child,
  });

  final Choices choices;
  final ShoppingList shopping;
  final Alerts alerts;

  static Tools of(BuildContext context) => context.getInheritedWidgetOfExactType<Tools>()!;

  @override
  bool updateShouldNotify(Tools old) => false;
}

/// The Urdu for an English text, or the English when there is none. Lines are looked up one by one.
/// {name} in the text is replaced by what [fill] has for it.
String translate(String english, {required bool urdu, Map<String, Object> fill = const {}}) {
  var text = urdu
      ? inUrdu[english] ?? english.split('\n').map((line) => inUrdu[line] ?? line).join('\n')
      : english;
  fill.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
  return text;
}

extension Translate on BuildContext {
  bool get urdu => Localizations.localeOf(this).languageCode == 'ur';

  /// The side where lines begin. Titles keep to it in any language, so that lists stay straight.
  TextAlign get side => urdu ? TextAlign.right : TextAlign.left;

  /// Keeps names such as "@maker" and "2 lemons" in their own order among Urdu words.
  String apart(String text) => urdu ? '\u2068$text\u2069' : text;

  String t(String english, [Map<String, Object> fill = const {}]) =>
      translate(english, urdu: urdu, fill: fill);
}
