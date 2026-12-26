import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One thing a recipe needs. The amount is null when the reel does not say.
class Ingredient {
  const Ingredient(this.item, {this.amount, this.unit = ''});

  factory Ingredient.of(Map<String, dynamic> json) => Ingredient(
    '${json['item'] ?? ''}'.trim(),
    amount: numberIn('${json['amount'] ?? ''}'),
    unit: '${json['unit'] ?? ''}'.trim(),
  );

  final String item;
  final double? amount;
  final String unit;

  Map<String, dynamic> get json => {'item': item, 'amount': amount, 'unit': unit};

  Ingredient times(double factor) =>
      Ingredient(item, amount: amount == null ? null : amount! * factor, unit: unit);

  /// "1½ cups", "to taste", or nothing.
  String get measure => [if (amount != null) spoken(amount!), if (unit.isNotEmpty) unit].join(' ');

  @override
  String toString() => measure.isEmpty ? item : '$measure $item';
}

/// Reads "2", "1.5", "1/2" and "1 1/2". Null for anything else.
double? numberIn(String text) {
  final found = RegExp(
    r'^\s*(?:(\d+(?:[.,]\d+)?)(?!\s*/))?(?:\s*(\d+)\s*/\s*(\d+))?\s*$',
  ).firstMatch(text);
  if (found == null || (found[1] == null && found[2] == null)) return null;
  final whole = double.parse((found[1] ?? '0').replaceAll(',', '.'));
  final under = double.parse(found[3] ?? '1');
  return under == 0 ? null : whole + double.parse(found[2] ?? '0') / under;
}

/// An amount the way a cookbook prints it.
String spoken(double amount) {
  if (amount >= 20) return '${amount.round()}';
  final whole = amount.floor(), rest = amount - whole;
  for (final (value, sign) in const [
    (0.0, ''),
    (0.25, '¼'),
    (1 / 3, '⅓'),
    (0.5, '½'),
    (2 / 3, '⅔'),
    (0.75, '¾'),
    (1.0, ''),
  ]) {
    if ((rest - value).abs() > 0.03) continue;
    final full = value == 1 ? whole + 1 : whole;
    if (full == 0 && sign.isEmpty) break;
    return '${full == 0 ? '' : full}$sign';
  }
  return amount.toStringAsFixed(amount < 0.1 ? 2 : 1);
}

/// The waiting time a cooking step mentions, the shorter one for "20-25 minutes".
Duration? waitIn(String step) {
  final found = RegExp(
    r'(\d+)(?:\s*(?:-|–|to|سے)\s*\d+)?\s*(seconds?|secs?|minutes?|mins?|hours?|hrs?|سیکنڈ|منٹ|گھنٹ[ےہا])',
    caseSensitive: false,
  ).firstMatch(step);
  if (found == null) return null;
  final number = int.parse(found[1]!), unit = found[2]!.toLowerCase();
  if (unit.startsWith('s') || unit == 'سیکنڈ') return Duration(seconds: number);
  if (unit.startsWith('m') || unit == 'منٹ') return Duration(minutes: number);
  return Duration(hours: number);
}

class Item {
  Item(this.id, this.what, {this.from = '', this.bought = false});

  factory Item._of(Map<String, dynamic> json) => Item(
    json['id'] as int,
    Ingredient.of(json),
    from: json['from'] as String? ?? '',
    bought: json['bought'] == true,
  );

  final int id;
  final Ingredient what;

  /// The recipes it is for.
  final String from;
  final bool bought;

  Map<String, dynamic> get json => {...what.json, 'id': id, 'from': from, 'bought': bought};
}

/// What to buy, kept on this phone.
class ShoppingList extends ChangeNotifier {
  ShoppingList([SharedPreferencesAsync? memory]) : _memory = memory ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _memory;
  List<Item> _items = [];
  Future<void>? _loading;

  /// Still to buy first, then what is already in the basket.
  List<Item> get items => [
    ..._items.where((item) => !item.bought),
    ..._items.where((item) => item.bought),
  ];

  int get left => _items.where((item) => !item.bought).length;

  Future<void> load() => _loading ??= () async {
    final text = await _memory.getString('shopping');
    if (text != null) _fill(jsonDecode(text) as List);
    notifyListeners();
  }();

  void _fill(List<dynamic> kept) =>
      _items = [for (final item in kept) Item._of((item as Map).cast<String, dynamic>())];

  Future<void> replaceAll(List<dynamic> kept) {
    _fill(kept);
    return _keep();
  }

  List<Map<String, dynamic>> get json => [for (final item in _items) item.json];

  /// The same thing in the same unit is counted together: 2 onions and 1 onion are 3 onions.
  Future<void> add(List<Ingredient> all, {String from = ''}) async {
    await load();
    for (final what in all) {
      final at = _items.indexWhere(
        (item) =>
            !item.bought &&
            item.what.item.toLowerCase() == what.item.toLowerCase() &&
            item.what.unit.toLowerCase() == what.unit.toLowerCase() &&
            (item.what.amount == null) == (what.amount == null),
      );
      if (at < 0) {
        final id = _items.fold(0, (most, item) => item.id > most ? item.id : most) + 1;
        _items.add(Item(id, what, from: from));
        continue;
      }
      final old = _items[at], amount = what.amount;
      final both = {...old.from.split(' · '), from}..remove('');
      _items[at] = Item(
        old.id,
        Ingredient(
          old.what.item,
          amount: amount == null ? null : old.what.amount! + amount,
          unit: old.what.unit,
        ),
        from: both.join(' · '),
      );
    }
    await _keep();
  }

  Future<void> tick(Item item) =>
      _replace(item.id, (old) => Item(old.id, old.what, from: old.from, bought: !old.bought));

  Future<void> remove(Item item) => _replace(item.id, (_) => null);

  Future<void> clearBought() {
    _items.removeWhere((item) => item.bought);
    return _keep();
  }

  Future<void> _replace(int id, Item? Function(Item) change) {
    _items = [
      for (final item in _items)
        if (item.id == id) ?change(item) else item,
    ];
    return _keep();
  }

  /// Ready to send to someone at the shop.
  String asText(String title) => [
    title,
    for (final item in _items)
      if (!item.bought) '- ${item.what}',
  ].join('\n');

  Future<void> _keep() async {
    notifyListeners();
    await _memory.setString('shopping', jsonEncode(json));
  }
}
