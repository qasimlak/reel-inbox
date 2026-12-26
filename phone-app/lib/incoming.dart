import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the person gives the app: text with a link, or a video on this phone.
sealed class Source {}

class SharedText extends Source {
  SharedText(this.text);

  final String text;
}

class SavedVideo extends Source {
  SavedVideo(this.path);

  final String path;
}

/// What other apps send, and the link behind the PC's code. See MainActivity.kt.
class Incoming {
  static const _channel = MethodChannel('reel_inbox/incoming');

  /// Calls [handle] with what opened the app, and with anything that arrives later.
  static Future<void> listen(void Function(Source source) handle) async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // A shortcut in the iPhone's Share menu opens reelinbox://add?text=<the reel's link>.
      AppLinks().uriLinkStream.listen((link) {
        handle(SharedText(link.host == 'add' ? link.queryParameters['text'] ?? '' : '$link'));
      });
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'incoming') handle(_source(call.arguments as Map));
    });
    final first = await _channel.invokeMethod<Map<Object?, Object?>>('take');
    if (first != null) handle(_source(first));
  }

  static Source _source(Map<Object?, Object?> arrived) => arrived['video'] != null
      ? SavedVideo(arrived['video'] as String)
      : SharedText(arrived['text'] as String);
}
