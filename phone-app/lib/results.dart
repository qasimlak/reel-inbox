import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/widgets.dart';

import 'look.dart';
import 'reel.dart';

/// How it went when the person tried what a reel shows.
enum Result {
  worked('It worked', CupertinoIcons.checkmark_circle_fill, Look.good),
  partly('Partly', CupertinoIcons.minus_circle_fill, Look.fair),
  failed('Did not work', CupertinoIcons.xmark_circle_fill, Look.bad);

  const Result(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

/// How the reels of one maker did for this person. No other app can know this.
class Record {
  Record(this.by);

  final String by;
  final tried = <Reel>[];

  int count(Result result) => tried.where((reel) => reel.result == result).length;

  int get worked => count(Result.worked);

  /// From 0 to 1. One lucky try does not count as much as several good ones.
  double get score => (worked + count(Result.partly) / 2 + 1) / (tried.length + 2);
}

/// Every maker whose reels were tried, the most reliable first.
List<Record> recordsOf(Iterable<Reel> reels) {
  final found = <String, Record>{};
  for (final reel in reels) {
    if (reel.result == null || reel.author.isEmpty) continue;
    found.putIfAbsent(reel.author.toLowerCase(), () => Record(reel.by)).tried.add(reel);
  }
  return found.values.toList()..sort((a, b) => b.score.compareTo(a.score));
}

/// What Gemini thinks of a reel's claims, and how they fit the person's other reels.
class Check {
  Check(this._json);

  final Map<String, dynamic> _json;

  /// What the maker gains from it, or nothing.
  String get selling => _json['selling'] as String? ?? '';
  List<String> get leftOut => [...?(_json['left_out'] as List?)?.cast<String>()];

  List<({String claim, String why})> get doubts => [
    for (final one in (_json['doubts'] as List? ?? const []).cast<Map>())
      (claim: '${one['claim']}', why: '${one['why']}'),
  ];

  List<({String code, bool agrees, String why})> get others => [
    for (final one in (_json['others'] as List? ?? const []).cast<Map>())
      (code: '${one['code']}', agrees: one['agrees'] == true, why: '${one['why']}'),
  ];
}

/// A saved recipe held against what is at home.
typedef Meal = ({Reel reel, List<int> missing, String swap});
