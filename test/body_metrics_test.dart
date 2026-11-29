import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gymos_mobile/models/models.dart';
import 'package:gymos_mobile/providers/gym_provider.dart';
import 'package:gymos_mobile/screens/sub_screens/personal_tracker_screen.dart';
import 'package:gymos_mobile/theme/app_theme.dart';
import 'package:provider/provider.dart';

class _StubGymProvider extends GymProvider {
  final BodyMetricsResponse _stubData;

  _StubGymProvider(this._stubData);

  @override
  BodyMetricsResponse? get bodyMetrics => _stubData;

  @override
  Future<void> fetchBodyMetrics() async {}
}

void main() {
  group('BodyMetricsResponse & BodyMetricEntry', () {
    test('parses numeric strings and sorts newest recordedDate first', () {
      final res = BodyMetricsResponse.fromJson({
        'heightCm': '175.0',
        'targetWeightKg': 70,
        'entries': [
          {
            'id': 1,
            'recordedDate': '2026-10-01T00:00:00.000Z',
            'weightKg': '78.50',
            'waistCm': '86.0',
          },
          {
            'id': 2,
            'recorded_date': '2026-11-20',
            'weight_kg': '75.20',
            'body_fat_pct': '18.4',
            'chest_cm': '99.5',
            'arms_cm': '35.5',
            'note': 'Morning fasted',
          },
        ],
      });

      expect(res.heightCm, 175.0);
      expect(res.targetWeightKg, 70.0);
      expect(res.entries.length, 2);
      expect(res.latestEntry?.recordedDate, '2026-11-20');
      expect(res.latestEntry?.weightKg, 75.2);
      expect(res.latestEntry?.bodyFatPct, 18.4);
      expect(res.latestEntry?.note, 'Morning fasted');
      expect(res.startingEntry?.recordedDate, '2026-10-01');
      expect(res.entryForDate('2026-10-01')?.id, '1');
      expect(res.entryForDate('2026-09-01'), isNull);
    });
  });

  group('BodyMetricsUtils', () {
    test('calculates and classifies BMI accurately', () {
      expect(BodyMetricsUtils.calculateBmi(weightKg: 70, heightCm: 175), closeTo(22.86, 0.01));
      expect(BodyMetricsUtils.calculateBmi(weightKg: null, heightCm: 175), isNull);
      expect(BodyMetricsUtils.calculateBmi(weightKg: 70, heightCm: 0), isNull);

      expect(BodyMetricsUtils.classifyBmi(17.5).category, BmiCategory.underweight);
      expect(BodyMetricsUtils.classifyBmi(22.5).category, BmiCategory.normal);
      expect(BodyMetricsUtils.classifyBmi(27.0).category, BmiCategory.overweight);
      expect(BodyMetricsUtils.classifyBmi(31.2).category, BmiCategory.obese);
    });

    test('filters entries by timeframe and returns chronological order', () {
      final now = DateTime(2026, 11, 27);
      final entries = [
        const BodyMetricEntry(id: '3', recordedDate: '2026-11-25', weightKg: 74.0),
        const BodyMetricEntry(id: '2', recordedDate: '2026-10-01', weightKg: 76.0),
        const BodyMetricEntry(id: '1', recordedDate: '2026-06-15', weightKg: 80.0),
      ];

      final oneMonth = BodyMetricsUtils.filterForChart(entries, '1M', now: now);
      expect(oneMonth.map((e) => e.id).toList(), ['3']);

      final threeMonths = BodyMetricsUtils.filterForChart(entries, '3M', now: now);
      expect(threeMonths.map((e) => e.id).toList(), ['2', '3']);

      final all = BodyMetricsUtils.filterForChart(entries, 'All', now: now);
      expect(all.map((e) => e.id).toList(), ['1', '2', '3']);
    });

    test('formats numbers, signed deltas, and feet/inches conversions cleanly', () {
      expect(BodyMetricsUtils.formatNumber(74.0), '74');
      expect(BodyMetricsUtils.formatNumber(74.5), '74.5');
      expect(BodyMetricsUtils.formatSignedDelta(-1.5), '-1.5 kg');
      expect(BodyMetricsUtils.formatSignedDelta(0.8), '+0.8 kg');
      expect(BodyMetricsUtils.formatSignedDelta(0.01), '0 kg');

      expect(BodyMetricsUtils.feetInchesToCm(5, 8), 172.7);
      expect(BodyMetricsUtils.cmToFeetInches(172.7), (feet: 5, inches: 8));
      expect(BodyMetricsUtils.formatHeightFeetInches(175.0), "5' 9\"");
    });
  });

  testWidgets('PersonalTrackerScreen renders summary, chart, measurements and history', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final stub = _StubGymProvider(
      BodyMetricsResponse.fromJson({
        'heightCm': 175.0,
        'targetWeightKg': 70.0,
        'entries': [
          {
            'id': '2',
            'recordedDate': '2026-11-25',
            'weightKg': 74.5,
            'waistCm': 82.0,
            'bodyFatPct': 18.2,
            'note': 'Morning check-in',
          },
          {
            'id': '1',
            'recordedDate': '2026-11-10',
            'weightKg': 76.0,
          },
        ],
      }),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<GymProvider>.value(
        value: stub,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const PersonalTrackerScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Personal tracker'), findsOneWidget);
    expect(find.text('74.5 kg'), findsWidgets);
    expect(find.text('Normal'), findsOneWidget);
    expect(find.text('Weight trend'), findsOneWidget);
    expect(find.text('Latest measurements'), findsOneWidget);
    expect(find.text('82 cm'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Morning check-in'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
