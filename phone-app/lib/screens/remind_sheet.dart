import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../choices.dart';
import '../phone.dart';
import '../reel.dart';
import '../widgets/playful.dart';

/// Lets the person choose when to be reminded of a reel, and sets it.
Future<void> askWhenToRemind(BuildContext context, Phone phone, Reel reel) async {
  final alerts = Tools.of(context).alerts, messenger = ScaffoldMessenger.of(context);
  final title = context.t('Time for this reel');
  final denied = context.t('Allow notifications for Reel Inbox in the phone settings first.');
  final removed = context.t('Reminder removed.');
  void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));

  final now = DateTime.now(), today = DateTime(now.year, now.month, now.day);
  final saturday = now.day + (DateTime.saturday - now.weekday) % 7;
  final choices = [
    ('This evening', CupertinoIcons.moon, DateTime(now.year, now.month, now.day, 19)),
    ('Tomorrow morning', CupertinoIcons.sun_max, DateTime(now.year, now.month, now.day + 1, 9)),
    ('Saturday', CupertinoIcons.calendar, DateTime(now.year, now.month, saturday, 11)),
  ].where((choice) => choice.$3.isAfter(now));

  final picked = await showModalBottomSheet<(DateTime?, bool)>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (name, icon, at) in choices)
            MenuRow(
              icon: icon,
              title: context.t(name),
              about: _moment(context, at),
              onTap: () => Navigator.pop(context, (at, false)),
            ),
          MenuRow(
            icon: CupertinoIcons.clock,
            title: context.t('Pick a day and time'),
            onTap: () => Navigator.pop(context, (null, false)),
          ),
          if (reel.reminder case final at?)
            MenuRow(
              icon: CupertinoIcons.bell_slash,
              title: context.t('Remove the reminder'),
              about: _moment(context, at),
              onTap: () => Navigator.pop(context, (null, true)),
            ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
  if (picked == null || !context.mounted) return;
  if (picked.$2) {
    await alerts.forget(reel);
    await phone.remind(reel, null);
    return say(removed);
  }
  var when = picked.$1;
  if (when == null) {
    final day = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (day == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: (now.hour + 1) % 24, minute: 0),
    );
    if (time == null || !context.mounted) return;
    when = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (!when.isAfter(DateTime.now())) return say(context.t('That time is already over.'));
  }
  final done = context.t('I will remind you around {when}.', {'when': _moment(context, when)});
  if (!await alerts.allowed()) return say(denied);
  await alerts.remind(reel, when, title);
  await phone.remind(reel, when);
  say(done);
}

String _moment(BuildContext context, DateTime at) =>
    '${MaterialLocalizations.of(context).formatMediumDate(at)}, '
    '${TimeOfDay.fromDateTime(at).format(context)}';
