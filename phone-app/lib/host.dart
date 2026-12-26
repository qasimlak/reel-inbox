import 'package:flutter/services.dart';

/// Small things only Android itself can do (android/.../MainActivity.kt). An iPhone ignores them.
abstract final class Host {
  static const _channel = MethodChannel('reel_inbox/phone');

  static Future<void> _tell(String what, [Object? more]) async {
    try {
      await _channel.invokeMethod<void>(what, more);
    } catch (_) {
      // Not Android, or not possible right now.
    }
  }

  /// Lets the app keep reading while the person is back in Instagram, for up to three minutes.
  static Future<void> hold(String title) => _tell('hold', title);
  static Future<void> release() => _tell('release');

  /// Goes back to the app the person came from, without closing this one.
  static Future<void> leave() => _tell('leave');

  /// Keeps the screen on while cooking.
  static Future<void> awake(bool on) => _tell('awake', on);

  /// What the home screen widget shows.
  static Future<void> widget(String title, List<String> reels) =>
      _tell('widget', {'title': title, 'reels': reels});
}
