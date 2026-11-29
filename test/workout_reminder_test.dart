import 'package:flutter_test/flutter_test.dart';
import 'package:gymos_mobile/models/models.dart';
import 'package:gymos_mobile/services/storage_service.dart';
import 'package:gymos_mobile/services/workout_reminder_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(() {
    WorkoutReminderService.ensureLocalLocation();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('WorkoutReminderService.nextInstanceOfWeekdayTime', () {
    test('schedules later today when same weekday and time has not passed', () {
      final loc = tz.getLocation('Asia/Kathmandu');
      // 2026-11-30 is a Monday
      final now = tz.TZDateTime(loc, 2026, 11, 30, 6, 30);
      final next = WorkoutReminderService.nextInstanceOfWeekdayTime(
        weekday: DateTime.monday,
        hour: 7,
        minute: 0,
        now: now,
      );

      expect(next.year, 2026);
      expect(next.month, 11);
      expect(next.day, 30);
      expect(next.hour, 7);
      expect(next.minute, 0);
    });

    test('schedules next week when same weekday and time already passed', () {
      final loc = tz.getLocation('Asia/Kathmandu');
      final now = tz.TZDateTime(loc, 2026, 11, 30, 7, 1); // Monday 7:01 AM
      final next = WorkoutReminderService.nextInstanceOfWeekdayTime(
        weekday: DateTime.monday,
        hour: 7,
        minute: 0,
        now: now,
      );

      expect(next.year, 2026);
      expect(next.month, 12);
      expect(next.day, 7); // Next Monday
      expect(next.weekday, DateTime.monday);
      expect(next.hour, 7);
    });

    test('schedules upcoming weekday later in the same week and wraps across Sunday', () {
      final loc = tz.getLocation('Asia/Kathmandu');
      // 2026-12-02 is a Wednesday
      final now = tz.TZDateTime(loc, 2026, 12, 2, 10, 0);

      final friday = WorkoutReminderService.nextInstanceOfWeekdayTime(
        weekday: DateTime.friday,
        hour: 17,
        minute: 30,
        now: now,
      );
      expect(friday.day, 4);
      expect(friday.weekday, DateTime.friday);
      expect(friday.hour, 17);
      expect(friday.minute, 30);

      final monday = WorkoutReminderService.nextInstanceOfWeekdayTime(
        weekday: DateTime.monday,
        hour: 7,
        minute: 0,
        now: now,
      );
      expect(monday.day, 7);
      expect(monday.weekday, DateTime.monday);
    });
  });

  group('WorkoutReminderService.buildReminderMessage', () {
    RoutineExercise ex(String name) => RoutineExercise(
          name: name,
          sets: 3,
          reps: '10',
          restSeconds: 60,
          notes: '',
        );

    test('formats title and body for 3+ exercises', () {
      final day = RoutineDay(
        isRestDay: false,
        label: 'Lower Body & Core',
        exercises: [
          ex('Goblet Squat'),
          ex('Seated Leg Curl'),
          ex('Barbell Hip Thrust'),
        ],
      );
      final msg = WorkoutReminderService.buildReminderMessage(day);
      expect(msg.title, "💪 Today's Workout: Lower Body & Core");
      expect(
        msg.body,
        '3 exercises today: Goblet Squat, Seated Leg Curl & more. Tap to start!',
      );
    });

    test('handles 1 exercise, 2 exercises, and blank day label cleanly', () {
      final one = WorkoutReminderService.buildReminderMessage(
        RoutineDay(isRestDay: false, label: '', exercises: [ex('Deadlift')]),
      );
      expect(one.title, "💪 Time for Today's Workout");
      expect(one.body, '1 exercise today: Deadlift. Tap to start!');

      final two = WorkoutReminderService.buildReminderMessage(
        RoutineDay(
          isRestDay: false,
          label: 'Upper Push',
          exercises: [ex('Bench Press'), ex('Overhead Press')],
        ),
      );
      expect(two.title, "💪 Today's Workout: Upper Push");
      expect(
        two.body,
        '2 exercises today: Bench Press & Overhead Press. Tap to start!',
      );
    });
  });

  group('WorkoutReminderService.hasSchedulableWorkoutDays & formatting', () {
    test('returns false when plan is null or has only rest/empty days', () {
      expect(WorkoutReminderService.hasSchedulableWorkoutDays(null), isFalse);

      final restOnly = WorkoutPlan(
        id: 'p1',
        name: 'Rest Plan',
        routine: WorkoutRoutine(
          version: 1,
          days: {
            'monday': RoutineDay(isRestDay: true, label: 'Rest', exercises: const []),
            'tuesday': RoutineDay(isRestDay: false, label: 'Empty', exercises: const []),
          },
        ),
      );
      expect(WorkoutReminderService.hasSchedulableWorkoutDays(restOnly), isFalse);

      final active = WorkoutPlan(
        id: 'p2',
        name: 'Strength Plan',
        routine: WorkoutRoutine(
          version: 1,
          days: {
            'monday': RoutineDay(
              isRestDay: false,
              label: 'Push',
              exercises: [
                RoutineExercise(
                  name: 'Bench Press',
                  sets: 4,
                  reps: '8',
                  restSeconds: 90,
                  notes: '',
                ),
              ],
            ),
          },
        ),
      );
      expect(WorkoutReminderService.hasSchedulableWorkoutDays(active), isTrue);
    });

    test('formats 12-hour times accurately', () {
      expect(WorkoutReminderService.formatTime(7, 0), '7:00 AM');
      expect(WorkoutReminderService.formatTime(0, 15), '12:15 AM');
      expect(WorkoutReminderService.formatTime(12, 0), '12:00 PM');
      expect(WorkoutReminderService.formatTime(17, 45), '5:45 PM');
    });
  });

  group('StorageService workout reminder preferences', () {
    test('defaults to enabled at 7:00 AM and persists updates', () async {
      expect(await StorageService.getWorkoutReminderEnabled(), isTrue);
      expect(await StorageService.getWorkoutReminderTime(), (hour: 7, minute: 0));

      await StorageService.setWorkoutReminderEnabled(false);
      await StorageService.setWorkoutReminderTime(18, 30);

      expect(await StorageService.getWorkoutReminderEnabled(), isFalse);
      expect(await StorageService.getWorkoutReminderTime(), (hour: 18, minute: 30));
    });
  });
}
