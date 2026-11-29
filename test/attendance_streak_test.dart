import 'package:flutter_test/flutter_test.dart';
import 'package:gymos_mobile/models/models.dart';

void main() {
  group('AttendanceResponse.calculateStreakExcludingSaturdays', () {
    // 2026-11-28 is a Saturday; 2026-11-29 is Sunday; 2026-11-30 is Monday.
    test('continues streak across Saturday when checked in on Sunday', () {
      final streak = AttendanceResponse.calculateStreakExcludingSaturdays(
        ['2026-11-29', '2026-11-27', '2026-11-26'],
        today: DateTime.utc(2026, 11, 29),
      );
      expect(streak, 3);
    });

    test('keeps Friday streak alive on Sunday before check-in', () {
      final streak = AttendanceResponse.calculateStreakExcludingSaturdays(
        ['2026-11-27', '2026-11-26'],
        today: DateTime.utc(2026, 11, 29),
      );
      expect(streak, 2);
    });

    test('keeps Friday streak alive on Saturday holiday', () {
      final streak = AttendanceResponse.calculateStreakExcludingSaturdays(
        ['2026-11-27', '2026-11-26'],
        today: DateTime.utc(2026, 11, 28),
      );
      expect(streak, 2);
    });

    test('does not count Saturday check-ins toward streak', () {
      final streak = AttendanceResponse.calculateStreakExcludingSaturdays(
        ['2026-11-29', '2026-11-28', '2026-11-27'],
        today: DateTime.utc(2026, 11, 29),
      );
      expect(streak, 2);
    });

    test('breaks streak when an open day (Sunday) is missed', () {
      final streak = AttendanceResponse.calculateStreakExcludingSaturdays(
        ['2026-11-27', '2026-11-26'],
        today: DateTime.utc(2026, 11, 30),
      );
      expect(streak, 0);
    });

    test('breaks streak on Saturday if Friday was missed', () {
      final streak = AttendanceResponse.calculateStreakExcludingSaturdays(
        ['2026-11-26'],
        today: DateTime.utc(2026, 11, 28),
      );
      expect(streak, 0);
    });

    test('spans multiple weeks skipping every Saturday', () {
      // Sun Nov 29 -> Fri Nov 27..Sun Nov 22 -> Fri Nov 20 (8 open days)
      final streak = AttendanceResponse.calculateStreakExcludingSaturdays(
        [
          '2026-11-29',
          '2026-11-27',
          '2026-11-26',
          '2026-11-25',
          '2026-11-24',
          '2026-11-23',
          '2026-11-22',
          '2026-11-20',
        ],
        today: DateTime.utc(2026, 11, 29),
      );
      expect(streak, 8);
    });
  });
}
