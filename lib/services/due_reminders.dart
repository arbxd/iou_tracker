import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/ledger.dart';
import '../utils/money_format.dart';

/// One notification to show on the morning a loan is due.
@immutable
class DueReminder {
  const DueReminder(this.id, this.at, this.title, this.body);
  final int id;
  final DateTime at;
  final String title;
  final String body;

  @override
  String toString() => 'DueReminder($id, $at, $title, $body)';
}

/// Reminders for money you lent that falls due today or later, at [hour]
/// on the due date, soonest first. Only for people who still owe you, so a
/// settled balance has nothing pending.
List<DueReminder> dueReminders(
  Ledger book,
  DateTime now, {
  int hour = 9,
  int limit = 60,
}) {
  final balances = book.balances;
  final shortDate = DateFormat('d MMM');
  final due =
      [
        for (final e in book.entries.values)
          if (e.kind == EntryKind.lent &&
              e.dueDate != null &&
              (balances[e.personId] ?? 0) > 0)
            (
              e,
              DateTime(e.dueDate!.year, e.dueDate!.month, e.dueDate!.day, hour),
            ),
      ].where((d) => d.$2.isAfter(now)).toList()..sort(
        (a, b) => a.$2.compareTo(b.$2),
      );

  return [
    for (final (i, (e, at)) in due.take(limit).indexed)
      DueReminder(
        i + 1,
        at,
        'Payment due today',
        '${book.people[e.personId]?.name ?? 'Someone'}: '
            '${formatMoney(e.amountPaise)} lent on ${shortDate.format(e.date)}'
            '${e.note == null || e.note!.trim().isEmpty ? '' : ' (${e.note!.trim()})'}'
            ' is due today.',
      ),
  ];
}

/// Where reminders are scheduled. The phone's notifications in the app;
/// a fake in tests.
abstract class ReminderSink {
  /// Asks for permission to notify. Returns whether notifications can show.
  Future<bool> requestPermission();
  Future<void> replaceAll(List<DueReminder> reminders);
  Future<void> clear();
}

class LocalReminderSink implements ReminderSink {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  Future<void> _init() => _ready ??= _plugin
      .initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_reminder'),
        ),
      )
      .then((_) {});

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> requestPermission() async {
    await _init();
    await _android?.requestNotificationsPermission();
    return await _android?.areNotificationsEnabled() ?? false;
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'due_reminders',
      'Due-date reminders',
      channelDescription: 'On the morning money you lent is due',
      icon: 'ic_stat_reminder',
      category: AndroidNotificationCategory.reminder,
      // Names and amounts stay off the lock screen.
      visibility: NotificationVisibility.private,
    ),
  );

  @override
  Future<void> replaceAll(List<DueReminder> reminders) async {
    await _init();
    // Pending ones only: a reminder already on screen stays there.
    await _plugin.cancelAllPendingNotifications();
    for (final r in reminders) {
      await _plugin.zonedSchedule(
        id: r.id,
        // An exact instant, so the zone database isn't needed.
        scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
        notificationDetails: _details,
        // Within a few minutes of the time is fine, and needs no
        // exact-alarm permission.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.title,
        body: r.body,
      );
    }
  }

  @override
  Future<void> clear() async {
    await _init();
    await _plugin.cancelAllPendingNotifications();
  }
}

/// The optional "Due-date reminders" setting. Off by default; permission to
/// notify is asked for only when it is switched on.
class DueReminders {
  DueReminders._();

  static const _prefsKey = 'due_reminders';

  static ReminderSink sink = LocalReminderSink();
  static DateTime Function() clock = DateTime.now;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static final ValueNotifier<bool> enabled = ValueNotifier(false);

  static Future<void> load() async {
    if (!supported) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled.value = prefs.getBool(_prefsKey) ?? false;
    } catch (_) {
      enabled.value = false;
    }
  }

  /// Returns why reminders could not be turned on, or null on success.
  static Future<String?> enable(Ledger book) async {
    final bool allowed;
    try {
      allowed = await sink.requestPermission();
    } catch (_) {
      return 'Could not turn on reminders on this phone.';
    }
    if (!allowed) {
      return 'Notifications are off for IOU Tracker. Allow them in your '
          'phone’s settings, then try again.';
    }
    await _save(true);
    await sync(book);
    return null;
  }

  static Future<void> disable() async {
    await _save(false);
    try {
      await sink.clear();
    } catch (_) {}
  }

  static Future<void>? _running;
  static Ledger? _next;

  /// Reschedules for [book]. Calls made while one is running are folded
  /// into a single follow-up with the latest ledger.
  static Future<void> sync(Ledger book) {
    if (!enabled.value) return Future.value();
    _next = book;
    return _running ??= _drain().whenComplete(() => _running = null);
  }

  static Future<void> _drain() async {
    while (_next != null) {
      final book = _next!;
      _next = null;
      try {
        await sink.replaceAll(dueReminders(book, clock()));
      } catch (_) {
        // Reminders are a convenience: never let them break the app.
      }
    }
  }

  static Future<void> _save(bool on) async {
    enabled.value = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, on);
  }

  @visibleForTesting
  static void reset() {
    enabled.value = false;
    sink = LocalReminderSink();
    clock = DateTime.now;
    _next = null;
    _running = null;
  }
}
