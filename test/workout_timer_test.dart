import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gymos_mobile/models/models.dart';
import 'package:gymos_mobile/screens/sub_screens/workout_timer_screen.dart';
import 'package:gymos_mobile/theme/app_theme.dart';

void main() {
  group('WorkoutTimerUtils', () {
    test('formats clock and duration labels cleanly', () {
      expect(WorkoutTimerUtils.formatClock(0), '00:00');
      expect(WorkoutTimerUtils.formatClock(65), '01:05');
      expect(WorkoutTimerUtils.formatClock(3661), '1:01:01');
      expect(WorkoutTimerUtils.formatDurationLabel(45), '45s');
      expect(WorkoutTimerUtils.formatDurationLabel(120), '2m');
      expect(WorkoutTimerUtils.formatDurationLabel(135), '2m 15s');
      expect(WorkoutTimerUtils.formatDurationLabel(3900), '1h 5m');
      expect(WorkoutTimerUtils.effectiveRestSeconds(45), 45);
      expect(WorkoutTimerUtils.effectiveRestSeconds(0), 60);
    });
  });

  testWidgets('Guided flow: Start Exercise -> Finish Set -> Rest -> Finish Workout summary', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final exercises = [
      RoutineExercise(name: 'Bench Press', sets: 2, reps: '10', restSeconds: 45, notes: ''),
      RoutineExercise(name: 'Incline Dumbbell Press', sets: 1, reps: '12', restSeconds: 30, notes: ''),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: WorkoutTimerScreen(
          planName: 'Push Pull Legs',
          dayLabel: 'Push Day',
          exercises: exercises,
        ),
      ),
    );

    // Starts in READY phase on Exercise 1, Set 1.
    expect(find.text('READY TO START'), findsOneWidget);
    expect(find.text('Bench Press'), findsWidgets);
    expect(find.text('Start Exercise'), findsOneWidget);

    // Start Set 1 and let 3 seconds tick.
    await tester.tap(find.text('Start Exercise'));
    await tester.pump();
    expect(find.text('EXERCISING'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('00:03'), findsWidgets);

    // Finish Set 1 -> automatically enters REST TIME (45s).
    await tester.tap(find.text('Finish Set 1'));
    await tester.pump();
    expect(find.text('REST TIME'), findsOneWidget);
    expect(find.text('00:45'), findsOneWidget);

    // Tap +15s -> 01:00, tick 2 seconds -> 00:58, then Skip Rest.
    await tester.tap(find.text('+15s'));
    await tester.pump();
    expect(find.text('01:00'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('00:58'), findsOneWidget);

    await tester.tap(find.text('Skip Rest'));
    await tester.pump();
    expect(find.text('Start Set 2'), findsOneWidget);

    // Start Set 2 (final set of Bench Press) -> Finish Exercise -> Rest before Exercise 2.
    await tester.tap(find.text('Start Set 2'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('Finish Exercise'));
    await tester.pump();
    expect(find.text('REST TIME'), findsOneWidget);
    expect(find.text('Next: Incline Dumbbell Press'), findsOneWidget);

    // Skip rest -> moves to Exercise 2 -> Start Exercise -> Finish Exercise -> Workout Complete!
    await tester.tap(find.text('Skip Rest'));
    await tester.pump();
    expect(find.text('Start Exercise'), findsOneWidget);
    await tester.tap(find.text('Start Exercise'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('Finish Exercise'));
    await tester.pump();

    expect(find.text('Workout Complete!'), findsOneWidget);
    expect(find.text('Push Day · 2/2 exercises done'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
