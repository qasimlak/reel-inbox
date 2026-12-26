import 'package:flutter/foundation.dart';

import 'reel.dart';

/// Something went wrong that the person can understand and act on.
class InboxProblem implements Exception {
  InboxProblem(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Where reels are read and kept: on this phone with Gemini (phone.dart), or on your PC (pc.dart).
/// Listeners are told when a reel changes by itself.
abstract class Inbox extends ChangeNotifier {
  /// The reels, newest first, and a line to show above them when something needs saying.
  Future<(List<Reel>, String?)> load({required bool done});

  /// Saves a shared reel and returns its code, or null when only the PC knows it.
  Future<Saved> save(String text, String note, {required bool pictures});

  Future<void> prepare(Reel reel, {bool pictures = false});
  Future<void> setDone(Reel reel, bool done);
  Future<void> delete(Reel reel);
}

class Saved {
  const Saved(this.message, {this.reel, this.waits = false});

  final String message;

  /// The reel to show next, when this phone is reading it itself.
  final Reel? reel;

  /// The message is worth a longer look, because something is still to be done.
  final bool waits;
}
