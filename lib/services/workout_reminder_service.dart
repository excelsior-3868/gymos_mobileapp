import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../models/models.dart';
import '../theme/app_theme.dart';
import 'push_notification_service.dart';
import 'storage_service.dart';

/// Manages on-device recurring daily workout reminders for members who have an
/// assigned [WorkoutPlan].
///
/// Uses deterministic notification IDs (7101..7107 for Monday..Sunday) so
/// scheduling/cancellation never interferes with incoming FCM notifications.
class WorkoutReminderService {
  static const int _baseNotificationId = 7100;

  static const AndroidNotificationChannel _reminderChannel =
      AndroidNotificationChannel(
    'fitmaxim_workout_reminders',
    'Daily Workout Reminders',
    description: 'Daily reminders for your scheduled workout days',
    importance: Importance.high,
  );

  static const List<({String key, int weekday})> _weekDays = [
    (key: 'monday', weekday: DateTime.monday),
    (key: 'tuesday', weekday: DateTime.tuesday),
    (key: 'wednesday', weekday: DateTime.wednesday),
    (key: 'thursday', weekday: DateTime.thursday),
    (key: 'friday', weekday: DateTime.friday),
    (key: 'saturday', weekday: DateTime.saturday),
    (key: 'sunday', weekday: DateTime.sunday),
  ];

  static bool _tzInitialized = false;

  /// Disabled in unit tests that don't mock the notification plugin channel.
  @visibleForTesting
  static bool schedulingEnabled = true;

  /// Ensures timezone database is loaded and local location matches the device offset.
  static tz.Location ensureLocalLocation() {
    if (!_tzInitialized) {
      tz_data.initializeTimeZones();
      _tzInitialized = true;
    }

    final offsetMs = DateTime.now().timeZoneOffset.inMilliseconds;
    // Fast-path Nepal Standard Time (+05:45), FitMaxim's primary timezone.
    if (offsetMs == const Duration(hours: 5, minutes: 45).inMilliseconds) {
      final ktm = tz.getLocation('Asia/Kathmandu');
      tz.setLocalLocation(ktm);
      return ktm;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.timeZone(nowMs).offset == offsetMs) {
        tz.setLocalLocation(loc);
        return loc;
      }
    }

    tz.setLocalLocation(tz.UTC);
    return tz.UTC;
  }

  /// Returns the next [tz.TZDateTime] matching [weekday] (`DateTime.monday`..
  /// `DateTime.sunday`) at [hour]:[minute] strictly after [now].
  static tz.TZDateTime nextInstanceOfWeekdayTime({
    required int weekday,
    required int hour,
    required int minute,
    required tz.TZDateTime now,
  }) {
    var scheduled = tz.TZDateTime(
      now.location,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    var daysUntil = (weekday - now.weekday) % 7;
    if (daysUntil < 0) daysUntil += 7;
    scheduled = scheduled.add(Duration(days: daysUntil));
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 7));
    }
    return scheduled;
  }

  /// Builds the reminder title and body for a non-rest [RoutineDay].
  /// Keeps [title] short so OS single-line notification titles never truncate,
  /// and places the full day label + exercise list in the multi-line [body].
  static ({String title, String body}) buildReminderMessage(RoutineDay day) {
    final label = day.label.trim();
    const title = "💪 Today's Workout";

    final count = day.exercises.length;
    final names = day.exercises
        .map((e) => e.name.trim())
        .where((n) => n.isNotEmpty)
        .toList();

    final countLabel = count == 1 ? '1 exercise' : '$count exercises';
    final prefix = label.isNotEmpty ? '$label ($countLabel)' : countLabel;

    final String body;
    if (names.isEmpty) {
      body = '$prefix scheduled today. Tap to start your session!';
    } else {
      body = '$prefix: ${names.join(', ')}.';
    }
    return (title: title, body: body);
  }

  /// Returns true if [workout] has at least one non-rest day with exercises.
  static bool hasSchedulableWorkoutDays(WorkoutPlan? workout) {
    final routine = workout?.routine;
    if (routine == null) return false;
    return routine.days.values.any(
      (day) => !day.isRestDay && day.exercises.isNotEmpty,
    );
  }

  /// Formats an hour/minute pair into a friendly 12-hour label (e.g. "7:00 AM").
  static String formatTime(int hour, int minute) {
    final period = hour >= 12 ? 'PM' : 'AM';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final mm = minute.toString().padLeft(2, '0');
    return '$h12:$mm $period';
  }

  /// Requests OS notification permission when the user explicitly turns on reminders.
  static Future<bool> requestPermissionIfNeeded() async {
    if (!schedulingEnabled) return true;
    try {
      await PushNotificationService.ensureLocalNotificationsInitialized();
      if (Platform.isAndroid) {
        final android = PushNotificationService.localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        final granted = await android?.requestNotificationsPermission() ?? true;
        if (granted) {
          final canExact = await android?.canScheduleExactNotifications() ?? false;
          if (!canExact) {
            await android?.requestExactAlarmsPermission();
          }
        }
        return granted;
      }
      if (Platform.isIOS) {
        final ios = PushNotificationService.localNotifications
            .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>();
        final granted = await ios?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? true;
      }
    } catch (_) {}
    return true;
  }

  /// Cancels all 7 weekday workout reminders without touching other notifications.
  static Future<void> cancelAll() async {
    if (!schedulingEnabled) return;
    try {
      await PushNotificationService.ensureLocalNotificationsInitialized();
      final plugin = PushNotificationService.localNotifications;
      for (final d in _weekDays) {
        await plugin.cancel(_baseNotificationId + d.weekday);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[WorkoutReminder] Cancel skipped: ${e.runtimeType}');
      }
    }
  }

  /// Synchronizes recurring weekly reminders with [workout] and saved user settings.
  ///
  /// Clears all reminders if reminders are turned off, the member has no workout
  /// plan, the plan has no workout days, or the membership is currently frozen.
  static Future<int> syncWithWorkout(
    WorkoutPlan? workout, {
    bool isFrozen = false,
  }) async {
    if (!schedulingEnabled) return 0;

    try {
      await PushNotificationService.ensureLocalNotificationsInitialized();
      final plugin = PushNotificationService.localNotifications;

      var scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
      if (Platform.isAndroid) {
        final android = plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await android?.createNotificationChannel(_reminderChannel);
        final canExact = await android?.canScheduleExactNotifications() ?? false;
        if (canExact) {
          scheduleMode = AndroidScheduleMode.exactAllowWhileIdle;
        }
      }

      // Always clear stale schedules first so deleted/changed workout days don't linger.
      await cancelAll();

      final enabled = await StorageService.getWorkoutReminderEnabled();
      if (!enabled || isFrozen || !hasSchedulableWorkoutDays(workout)) {
        return 0;
      }

      final time = await StorageService.getWorkoutReminderTime();
      final location = ensureLocalLocation();
      final now = tz.TZDateTime.now(location);
      final routine = workout!.routine!;
      final payload = jsonEncode(const {'screen': 'train'});

      int scheduledCount = 0;
      for (final d in _weekDays) {
        final day = routine.days[d.key];
        if (day == null || day.isRestDay || day.exercises.isEmpty) {
          continue;
        }

        final msg = buildReminderMessage(day);
        final fireAt = nextInstanceOfWeekdayTime(
          weekday: d.weekday,
          hour: time.hour,
          minute: time.minute,
          now: now,
        );

        await plugin.zonedSchedule(
          _baseNotificationId + d.weekday,
          msg.title,
          msg.body,
          fireAt,
          NotificationDetails(
            android: AndroidNotificationDetails(
              _reminderChannel.id,
              _reminderChannel.name,
              channelDescription: _reminderChannel.description,
              importance: Importance.high,
              priority: Priority.high,
              icon: '@drawable/ic_stat_fitmaxim',
              color: AppColors.brandBlue,
              largeIcon: const DrawableResourceAndroidBitmap('ic_notif_large'),
              subText: 'FitMaxim',
              styleInformation: BigTextStyleInformation(
                msg.body,
                contentTitle: msg.title,
                summaryText: 'FitMaxim',
              ),
            ),
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentBanner: true,
              presentList: true,
              presentBadge: true,
              presentSound: true,
            ),
          ),
          androidScheduleMode: scheduleMode,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          payload: payload,
        );
        scheduledCount++;
      }

      if (kDebugMode) {
        debugPrint(
          '[WorkoutReminder] Scheduled $scheduledCount workout day(s) at '
          '${formatTime(time.hour, time.minute)}.',
        );
      }
      return scheduledCount;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[WorkoutReminder] Scheduling skipped: ${e.runtimeType}');
      }
      return 0;
    }
  }
}
