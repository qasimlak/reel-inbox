import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'reel.dart';

/// Notifications: a summary is ready, or it is time for a reel the person asked to be reminded of.
/// Everything still works when they are not allowed, only silently.
class Alerts {
  final _plugin = FlutterLocalNotificationsPlugin();

  static const _look = NotificationDetails(
    android: AndroidNotificationDetails(
      'reels',
      'Summaries and reminders',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  /// [onTap] receives the code of the reel whose notification was tapped.
  Future<void> start(void Function(String code) onTap) async {
    void open(NotificationResponse? tapped) {
      if (tapped?.payload case final code? when code.isNotEmpty) onTap(code);
    }

    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_note'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: open,
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) open(launch?.notificationResponse);
    } catch (_) {
      // No notifications on this device.
    }
  }

  /// Asks once; the phone remembers the answer.
  Future<bool> allowed() async {
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) return await android.requestNotificationsPermission() ?? false;
      final apple = _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      return await apple?.requestPermissions(alert: true, sound: true) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> show(Reel reel, String title, String body) => _quietly(
    () => _plugin.show(
      id: _id(reel),
      title: title,
      body: body,
      notificationDetails: _look,
      payload: reel.code,
    ),
  );

  /// Android may bring it up to an hour late. Being exact would need another permission.
  Future<void> remind(Reel reel, DateTime when, String title) => _quietly(
    () => _plugin.zonedSchedule(
      id: _id(reel) ^ 1,
      scheduledDate: tz.TZDateTime.from(when, tz.UTC),
      notificationDetails: _look,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: reel.title,
      payload: reel.code,
    ),
  );

  Future<void> forget(Reel reel) => _quietly(() async {
    await _plugin.cancel(id: _id(reel));
    await _plugin.cancel(id: _id(reel) ^ 1);
  });

  /// The same number for a reel every time, also after the app was closed.
  static int _id(Reel reel) =>
      reel.code.codeUnits.fold(7, (sum, unit) => (sum * 31 + unit) & 0x3FFFFFFF) << 1;

  static Future<void> _quietly(Future<void> Function() work) async {
    try {
      await work();
    } catch (_) {
      // Not allowed, or not possible here.
    }
  }
}
