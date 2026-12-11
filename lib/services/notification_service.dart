import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/marine_data.dart';

class TideNotificationService {
  TideNotificationService._();

  static final TideNotificationService instance = TideNotificationService._();

  static const _prefsKey = 'capitan.scheduled_tide_notifications';
  static const _channelId = 'tide_reminders';
  static const _channelName = 'Tide reminders';
  static const _channelDescription =
      'Reminders for planned high and low tides.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;

    tz_data.initializeTimeZones();
    try {
      final dynamic local = await FlutterTimezone.getLocalTimezone();
      final String name = local is String
          ? local
          : (local.identifier as String);
      tz.setLocalLocation(tz.getLocation(name));
    } catch (e) {
      // Fall back to a fixed-offset local timezone.
      final now = DateTime.now();
      final offsetMs = now.timeZoneOffset.inMilliseconds;
      final locations = <int, tz.Location>{
        0: tz.Location('DeviceLocal', [tz.minTime], [0], [
          tz.TimeZone(offsetMs, isDst: false, abbreviation: now.timeZoneName),
        ]),
      };
      tz.setLocalLocation(locations[0]!);
      if (kDebugMode) debugPrint('Timezone fallback to fixed offset: $e');
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(android: android, iOS: ios);

    await _plugin.initialize(settings);
    _initialized = true;
  }

  Future<bool> requestPermission() async {
    await init();

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      final granted = await android.requestNotificationsPermission();
      return granted ?? true;
    }

    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      final granted = await ios.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }

    return true;
  }

  static int notificationIdFor(TideEvent tide) {
    // Stable 31-bit positive id derived from the tide time.
    return tide.time.millisecondsSinceEpoch ~/ 60000 % 2147483647;
  }

  Future<Set<int>> scheduledIds() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey) ?? const <String>[];
    return raw.map(int.parse).toSet();
  }

  Future<void> _saveIds(Set<int> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _prefsKey,
      ids.map((id) => id.toString()).toList(),
    );
  }

  Future<bool> isScheduled(TideEvent tide) async {
    final ids = await scheduledIds();
    return ids.contains(notificationIdFor(tide));
  }

  /// Schedules a reminder [leadTime] before [tide]. Returns a user-facing
  /// result message.
  Future<NotificationScheduleResult> scheduleTideReminder(
    TideEvent tide, {
    String? locationName,
    Duration leadTime = const Duration(minutes: 30),
  }) async {
    await init();
    final granted = await requestPermission();
    if (!granted) {
      return const NotificationScheduleResult(
        ok: false,
        message: 'Notification permission is not enabled.',
      );
    }

    final scheduledAt = tide.time.subtract(leadTime);
    if (!scheduledAt.isAfter(DateTime.now())) {
      return const NotificationScheduleResult(
        ok: false,
        message: 'That tide is too soon to schedule a reminder.',
      );
    }

    final id = notificationIdFor(tide);
    final when = tz.TZDateTime.from(scheduledAt, tz.local);

    final place = (locationName == null || locationName.trim().isEmpty)
        ? ''
        : ' at ${locationName.trim()}';
    final label = tide.isHigh ? 'High tide' : 'Low tide';
    final height = tide.heightMsl.toStringAsFixed(2);
    final timeLabel =
        '${tide.time.hour.toString().padLeft(2, '0')}:${tide.time.minute.toString().padLeft(2, '0')}';

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        icon: '@mipmap/ic_launcher',
      ),
      iOS: const DarwinNotificationDetails(),
    );

    final leadMinutes = leadTime.inMinutes;
    final body = '$label$place is in $leadMinutes min ($timeLabel, $height m).';

    await _plugin.zonedSchedule(
      id,
      '$label coming up',
      body,
      when,
      details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: jsonEncode({
        'type': 'tide',
        'time': tide.time.toIso8601String(),
        'isHigh': tide.isHigh,
        'heightMsl': tide.heightMsl,
      }),
    );

    final ids = await scheduledIds();
    ids.add(id);
    await _saveIds(ids);

    return NotificationScheduleResult(
      ok: true,
      message: 'Reminder set for $leadMinutes min before $label.',
      notificationId: id,
    );
  }

  Future<void> cancelTideReminder(TideEvent tide) async {
    await init();
    final id = notificationIdFor(tide);
    await _plugin.cancel(id);
    final ids = await scheduledIds();
    ids.remove(id);
    await _saveIds(ids);
  }
}

class NotificationScheduleResult {
  const NotificationScheduleResult({
    required this.ok,
    required this.message,
    this.notificationId,
  });

  final bool ok;
  final String message;
  final int? notificationId;
}
