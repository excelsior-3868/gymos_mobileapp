import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/gym_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/ui_components.dart';

class PersonalTrackerScreen extends StatefulWidget {
  const PersonalTrackerScreen({super.key});

  @override
  State<PersonalTrackerScreen> createState() => _PersonalTrackerScreenState();
}

class _PersonalTrackerScreenState extends State<PersonalTrackerScreen> {
  String _range = '1M';
  int? _selectedPointIndex;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Provider.of<GymProvider>(context, listen: false).fetchBodyMetrics();
    });
  }

  BadgeTone _bmiTone(BmiCategory category) {
    switch (category) {
      case BmiCategory.underweight:
        return BadgeTone.info;
      case BmiCategory.normal:
        return BadgeTone.success;
      case BmiCategory.overweight:
        return BadgeTone.warning;
      case BmiCategory.obese:
        return BadgeTone.danger;
    }
  }

  Future<void> _openSettingsSheet(BodyMetricsResponse data) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (ctx) => _SettingsSheet(
        initialHeightCm: data.heightCm,
        initialTargetWeightKg: data.targetWeightKg,
      ),
    );
  }

  Future<void> _openLogSheet(
    BodyMetricsResponse data, {
    BodyMetricEntry? editing,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (ctx) => _LogEntrySheet(
        data: data,
        editing: editing,
      ),
    );
  }

  Future<void> _confirmDelete(BodyMetricEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        title: const Text('Delete entry?'),
        content: Text(
          'Remove the ${BodyMetricsUtils.formatNumber(entry.weightKg)} kg log from ${AppFormat.formatDate(entry.recordedDate)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Provider.of<GymProvider>(context, listen: false)
          .deleteBodyMetric(entry.id);
      if (mounted) {
        setState(() => _selectedPointIndex = null);
        messenger.showSnackBar(
          const SnackBar(content: Text('Entry deleted.')),
        );
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final gym = Provider.of<GymProvider>(context);
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    final data = gym.bodyMetrics;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => gym.fetchBodyMetrics(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, topPadding + 8, 16, bottomPadding + 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppHeader(
                title: 'Personal tracker',
                onBack: () => Navigator.pop(context),
                right: IconButton(
                  tooltip: 'Height & target weight',
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    _openSettingsSheet(data ?? const BodyMetricsResponse());
                  },
                  icon: Icon(Icons.tune_rounded, size: 20, color: AppColors.text),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: AppColors.border),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              if (gym.isLoadingBodyMetrics && data == null)
                const LoadingBlock()
              else if (gym.bodyMetricsError != null && data == null)
                ErrorStateView(
                  message: gym.bodyMetricsError,
                  onRetry: () => gym.fetchBodyMetrics(),
                )
              else
                _buildBody(context, data ?? const BodyMetricsResponse()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, BodyMetricsResponse data) {
    final latest = data.latestEntry;
    final start = data.startingEntry;
    final todayKey = AppFormat.todayKey();
    final todayEntry = data.entryForDate(todayKey);

    final latestBmi = BodyMetricsUtils.calculateBmi(
      weightKg: latest?.weightKg,
      heightCm: data.heightCm,
    );
    final bmiInfo = latestBmi != null ? BodyMetricsUtils.classifyBmi(latestBmi) : null;

    final double? deltaSinceStart = (latest != null && start != null && data.entries.length >= 2)
        ? latest.weightKg - start.weightKg
        : null;
    final double? diffToTarget = (latest != null && data.targetWeightKg != null)
        ? latest.weightKg - data.targetWeightKg!
        : null;

    final chartEntries = BodyMetricsUtils.filterForChart(data.entries, _range);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top 2-column Summary Cards: Weight & BMI
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const IconBubble(
                          name: Icons.monitor_weight_outlined,
                          size: 30,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Weight',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      latest != null
                          ? '${BodyMetricsUtils.formatNumber(latest.weightKg)} kg'
                          : '—',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (diffToTarget != null)
                      Text(
                        diffToTarget.abs() < 0.1
                            ? 'Target reached!'
                            : '${BodyMetricsUtils.formatNumber(diffToTarget.abs())} kg ${diffToTarget > 0 ? 'above' : 'below'} goal',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: diffToTarget.abs() < 0.1
                              ? AppColors.success
                              : AppColors.primary,
                        ),
                      )
                    else if (deltaSinceStart != null)
                      Text(
                        '${BodyMetricsUtils.formatSignedDelta(deltaSinceStart)} since start',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      )
                    else
                      Text(
                        data.targetWeightKg != null
                            ? 'Goal: ${BodyMetricsUtils.formatNumber(data.targetWeightKg!)} kg'
                            : 'Log to track trend',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textFaint,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppCard(
                padding: const EdgeInsets.all(14),
                onTap: () => _openSettingsSheet(data),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBubble(
                          name: Icons.accessibility_new_rounded,
                          color: AppColors.accent,
                          bg: AppColors.primarySoft,
                          size: 30,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'BMI',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          latestBmi != null ? latestBmi.toStringAsFixed(1) : '—',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                            height: 1.1,
                          ),
                        ),
                        if (bmiInfo != null) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: AppBadge(
                              text: bmiInfo.label,
                              tone: _bmiTone(bmiInfo.category),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      data.heightCm != null
                          ? 'Height ${BodyMetricsUtils.formatHeightFeetInches(data.heightCm!)} · Edit'
                          : 'Tap to set height',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Quick Log CTA
        AppButton(
          title: todayEntry != null ? "Update today's log" : "Log today's weight",
          icon: todayEntry != null ? Icons.edit_outlined : Icons.add_rounded,
          onPress: () => _openLogSheet(data, editing: todayEntry),
        ),
        const SizedBox(height: 20),

        // Weight Trend Chart
        if (data.entries.isNotEmpty) ...[
          _buildChartCard(data, chartEntries),
          const SizedBox(height: 16),
        ],

        // Latest Measurements Card
        if (latest != null && latest.hasOptionalMeasurements) ...[
          _buildLatestMeasurementsCard(latest),
          const SizedBox(height: 20),
        ],

        // History Section
        if (data.entries.isEmpty)
          AppCard(
            child: EmptyStateView(
              icon: Icons.show_chart_rounded,
              title: 'Start your progress log',
              message:
                  'Track your weight, BMI, and body measurements over time to stay on top of your gym goals.',
              action: 'Set height & goal',
              onAction: () => _openSettingsSheet(data),
            ),
          )
        else ...[
          SectionHeader(
            title: 'History',
            icon: Icons.history_rounded,
            action: 'Log past date',
            onAction: () => _openLogSheet(data),
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < data.entries.length; i++) ...[
            _buildHistoryCard(
              data: data,
              entry: data.entries[i],
              previous: i + 1 < data.entries.length ? data.entries[i + 1] : null,
            ),
            if (i < data.entries.length - 1) const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }

  Widget _buildChartCard(BodyMetricsResponse data, List<BodyMetricEntry> points) {
    final safeIdx = (_selectedPointIndex != null &&
            _selectedPointIndex! >= 0 &&
            _selectedPointIndex! < points.length)
        ? _selectedPointIndex
        : null;
    final inspected = safeIdx != null ? points[safeIdx] : (points.isNotEmpty ? points.last : null);
    final inspectedBmi = BodyMetricsUtils.calculateBmi(
      weightKg: inspected?.weightKg,
      heightCm: data.heightCm,
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Weight trend',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: ['1M', '3M', 'All'].map((r) {
                    final selected = _range == r;
                    return GestureDetector(
                      onTap: () {
                        if (_range != r) {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _range = r;
                            _selectedPointIndex = null;
                          });
                        }
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: selected ? AppColors.surface : Colors.transparent,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          r,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected ? AppColors.primary : AppColors.textMuted,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (points.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Text(
                'No entries in this timeframe yet.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.textMuted),
              ),
            )
          else ...[
            if (inspected != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Row(
                  children: [
                    Text(
                      AppFormat.formatDate(inspected.recordedDate),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${BodyMetricsUtils.formatNumber(inspected.weightKg)} kg',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                    if (inspectedBmi != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        'BMI ${inspectedBmi.toStringAsFixed(1)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 12),
            SizedBox(
              height: 180,
              child: LayoutBuilder(
                builder: (ctx, constraints) {
                  void handleTouch(Offset localPos) {
                    if (points.isEmpty) return;
                    const leftPad = 42.0;
                    const rightPad = 12.0;
                    final plotW = math.max(1.0, constraints.maxWidth - leftPad - rightPad);
                    final dx = (localPos.dx - leftPad).clamp(0.0, plotW);
                    final idx = points.length == 1
                        ? 0
                        : ((dx / plotW) * (points.length - 1))
                            .round()
                            .clamp(0, points.length - 1);
                    if (idx != _selectedPointIndex) {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedPointIndex = idx);
                    }
                  }

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => handleTouch(d.localPosition),
                    onHorizontalDragUpdate: (d) => handleTouch(d.localPosition),
                    child: CustomPaint(
                      size: Size(constraints.maxWidth, 180),
                      painter: _WeightChartPainter(
                        points: points,
                        targetWeightKg: data.targetWeightKg,
                        selectedIndex: safeIdx ?? (points.length - 1),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (data.targetWeightKg != null) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    width: 14,
                    height: 2,
                    color: AppColors.success,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Target: ${BodyMetricsUtils.formatNumber(data.targetWeightKg!)} kg',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.success,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildLatestMeasurementsCard(BodyMetricEntry latest) {
    final items = <({String label, String value})>[
      if (latest.bodyFatPct != null)
        (label: 'Body fat', value: '${BodyMetricsUtils.formatNumber(latest.bodyFatPct!)}%'),
      if (latest.waistCm != null)
        (label: 'Waist', value: '${BodyMetricsUtils.formatNumber(latest.waistCm!)} cm'),
      if (latest.chestCm != null)
        (label: 'Chest', value: '${BodyMetricsUtils.formatNumber(latest.chestCm!)} cm'),
      if (latest.armsCm != null)
        (label: 'Arms', value: '${BodyMetricsUtils.formatNumber(latest.armsCm!)} cm'),
    ];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.straighten_rounded, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                'Latest measurements',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const Spacer(),
              Text(
                AppFormat.formatDate(latest.recordedDate),
                style: TextStyle(fontSize: 11.5, color: AppColors.textFaint),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: items.map((item) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.label,
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.value,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard({
    required BodyMetricsResponse data,
    required BodyMetricEntry entry,
    required BodyMetricEntry? previous,
  }) {
    final bmi = BodyMetricsUtils.calculateBmi(
      weightKg: entry.weightKg,
      heightCm: data.heightCm,
    );
    final delta = previous != null ? entry.weightKg - previous.weightKg : null;

    final measurements = <String>[
      if (entry.bodyFatPct != null)
        'Body fat ${BodyMetricsUtils.formatNumber(entry.bodyFatPct!)}%',
      if (entry.waistCm != null)
        'Waist ${BodyMetricsUtils.formatNumber(entry.waistCm!)} cm',
      if (entry.chestCm != null)
        'Chest ${BodyMetricsUtils.formatNumber(entry.chestCm!)} cm',
      if (entry.armsCm != null)
        'Arms ${BodyMetricsUtils.formatNumber(entry.armsCm!)} cm',
    ];

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppFormat.formatDate(entry.recordedDate),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Text(
                          '${BodyMetricsUtils.formatNumber(entry.weightKg)} kg',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                        if (delta != null) ...[
                          const SizedBox(width: 8),
                          AppBadge(
                            text: BodyMetricsUtils.formatSignedDelta(delta),
                            tone: delta.abs() < 0.05
                                ? BadgeTone.neutral
                                : (delta < 0 ? BadgeTone.success : BadgeTone.info),
                          ),
                        ],
                        if (bmi != null) ...[
                          const SizedBox(width: 6),
                          AppBadge(
                            text: 'BMI ${bmi.toStringAsFixed(1)}',
                            tone: BadgeTone.neutral,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit entry',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.edit_outlined, size: 19, color: AppColors.textMuted),
                onPressed: () => _openLogSheet(data, editing: entry),
              ),
              IconButton(
                tooltip: 'Delete entry',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.delete_outline, size: 19, color: AppColors.danger),
                onPressed: () => _confirmDelete(entry),
              ),
            ],
          ),
          if (measurements.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              measurements.join(' · '),
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.textMuted,
              ),
            ),
          ],
          if (entry.note != null) ...[
            const SizedBox(height: 6),
            Text(
              entry.note!,
              style: TextStyle(
                fontSize: 12.5,
                fontStyle: FontStyle.italic,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeightChartPainter extends CustomPainter {
  final List<BodyMetricEntry> points;
  final double? targetWeightKg;
  final int selectedIndex;

  _WeightChartPainter({
    required this.points,
    required this.targetWeightKg,
    required this.selectedIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const leftPad = 42.0;
    const rightPad = 12.0;
    const topPad = 12.0;
    const bottomPad = 24.0;

    final plotW = math.max(1.0, size.width - leftPad - rightPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);

    double minVal = points.map((p) => p.weightKg).reduce(math.min);
    double maxVal = points.map((p) => p.weightKg).reduce(math.max);
    if (targetWeightKg != null) {
      minVal = math.min(minVal, targetWeightKg!);
      maxVal = math.max(maxVal, targetWeightKg!);
    }

    final span = maxVal - minVal;
    final padding = span < 1.0 ? 2.0 : span * 0.18;
    minVal = (minVal - padding).floorToDouble().clamp(0.0, double.infinity);
    maxVal = (maxVal + padding).ceilToDouble();
    final range = math.max(1.0, maxVal - minVal);

    double yFor(double v) => topPad + plotH * (1.0 - ((v - minVal) / range));
    double xFor(int i) => points.length == 1
        ? leftPad + plotW / 2
        : leftPad + (plotW * i / (points.length - 1));

    // Horizontal grid lines + Y labels (min, mid, max)
    final gridPaint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    final midVal = minVal + range / 2;
    for (final v in [minVal, midVal, maxVal]) {
      final y = yFor(v);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width - rightPad, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: BodyMetricsUtils.formatNumber(v, decimals: 0),
          style: TextStyle(fontSize: 10.5, color: AppColors.textFaint),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));
    }

    // Dashed target weight line
    if (targetWeightKg != null) {
      final ty = yFor(targetWeightKg!);
      final targetPaint = Paint()
        ..color = AppColors.success.withValues(alpha: 0.75)
        ..strokeWidth = 1.5;
      const dashW = 5.0;
      const dashGap = 4.0;
      double x = leftPad;
      while (x < size.width - rightPad) {
        final endX = math.min(x + dashW, size.width - rightPad);
        canvas.drawLine(Offset(x, ty), Offset(endX, ty), targetPaint);
        x += dashW + dashGap;
      }
    }

    final offsets = List.generate(
      points.length,
      (i) => Offset(xFor(i), yFor(points[i].weightKg)),
    );

    // Line & gradient area fill
    if (offsets.length >= 2) {
      final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      for (int i = 0; i < offsets.length - 1; i++) {
        final p0 = offsets[i];
        final p1 = offsets[i + 1];
        final midX = (p0.dx + p1.dx) / 2;
        linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
      }

      final fillPath = Path.from(linePath)
        ..lineTo(offsets.last.dx, topPad + plotH)
        ..lineTo(offsets.first.dx, topPad + plotH)
        ..close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.primary.withValues(alpha: 0.22),
            AppColors.primary.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(leftPad, topPad, plotW, plotH));
      canvas.drawPath(fillPath, fillPaint);

      final linePaint = Paint()
        ..shader = LinearGradient(
          colors: [AppColors.primary, AppColors.accent],
        ).createShader(Rect.fromLTWH(leftPad, topPad, plotW, plotH))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(linePath, linePaint);
    }

    // Data point dots
    for (int i = 0; i < offsets.length; i++) {
      final isSelected = i == selectedIndex;
      if (isSelected) {
        canvas.drawCircle(
          offsets[i],
          7.5,
          Paint()..color = AppColors.primary.withValues(alpha: 0.18),
        );
      }
      canvas.drawCircle(
        offsets[i],
        isSelected ? 4.5 : 3.2,
        Paint()..color = isSelected ? AppColors.primary : AppColors.surface,
      );
      canvas.drawCircle(
        offsets[i],
        isSelected ? 4.5 : 3.2,
        Paint()
          ..color = AppColors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    // X-axis date labels (first & last)
    String shortDate(String iso) {
      final dt = DateTime.tryParse(iso);
      return dt != null ? DateFormat('d MMM').format(dt) : iso;
    }

    final firstTp = TextPainter(
      text: TextSpan(
        text: shortDate(points.first.recordedDate),
        style: TextStyle(fontSize: 10.5, color: AppColors.textFaint),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    firstTp.paint(canvas, Offset(leftPad, size.height - firstTp.height));

    if (points.length >= 2) {
      final lastTp = TextPainter(
        text: TextSpan(
          text: shortDate(points.last.recordedDate),
          style: TextStyle(fontSize: 10.5, color: AppColors.textFaint),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      lastTp.paint(
        canvas,
        Offset(size.width - rightPad - lastTp.width, size.height - lastTp.height),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WeightChartPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.targetWeightKg != targetWeightKg ||
      oldDelegate.selectedIndex != selectedIndex;
}

class _SettingsSheet extends StatefulWidget {
  final double? initialHeightCm;
  final double? initialTargetWeightKg;

  const _SettingsSheet({
    this.initialHeightCm,
    this.initialTargetWeightKg,
  });

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  late final TextEditingController _feetController;
  late final TextEditingController _inchesController;
  late final TextEditingController _targetController;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final fi = widget.initialHeightCm != null
        ? BodyMetricsUtils.cmToFeetInches(widget.initialHeightCm!)
        : null;
    _feetController = TextEditingController(text: fi != null ? '${fi.feet}' : '');
    _inchesController = TextEditingController(text: fi != null ? '${fi.inches}' : '');
    _targetController = TextEditingController(
      text: widget.initialTargetWeightKg != null
          ? BodyMetricsUtils.formatNumber(widget.initialTargetWeightKg!)
          : '',
    );
  }

  @override
  void dispose() {
    _feetController.dispose();
    _inchesController.dispose();
    _targetController.dispose();
    super.dispose();
  }

  double? _parseOptionalDouble(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    return double.tryParse(t);
  }

  Future<void> _save() async {
    final feetRaw = _feetController.text.trim();
    final inchesRaw = _inchesController.text.trim();
    final targetRaw = _targetController.text.trim();

    double? heightCm;
    if (feetRaw.isNotEmpty || inchesRaw.isNotEmpty) {
      final feet = int.tryParse(feetRaw);
      final inches = inchesRaw.isEmpty ? 0 : int.tryParse(inchesRaw);
      if (feet == null || feet < 3 || feet > 8) {
        setState(() => _error = 'Enter a valid height in feet (3–8).');
        return;
      }
      if (inches == null || inches < 0 || inches > 11) {
        setState(() => _error = 'Enter valid inches (0–11).');
        return;
      }
      heightCm = BodyMetricsUtils.feetInchesToCm(feet, inches);
    }

    final target = _parseOptionalDouble(targetRaw);
    if (targetRaw.isNotEmpty && (target == null || target < 20 || target > 350)) {
      setState(() => _error = 'Enter a valid target weight in kg (20–350).');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await Provider.of<GymProvider>(context, listen: false)
          .updateBodyMetricsSettings(
        heightCm: heightCm,
        targetWeightKg: target,
      );
      HapticFeedback.lightImpact();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final inset = MediaQuery.of(context).viewInsets.bottom;
    final bottom = MediaQuery.of(context).padding.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, inset + bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Height & target weight',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Your height is remembered for automatic BMI calculation.',
            style: TextStyle(fontSize: 13, color: AppColors.textMuted),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _MetricField(
                  label: 'Height (ft)',
                  hint: 'e.g. 5',
                  controller: _feetController,
                  integerOnly: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricField(
                  label: 'Inches (in)',
                  hint: 'e.g. 8',
                  controller: _inchesController,
                  integerOnly: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _MetricField(
            label: 'Target weight (kg) — optional',
            hint: 'e.g. 70',
            controller: _targetController,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(fontSize: 13, color: AppColors.danger),
            ),
          ],
          const SizedBox(height: 20),
          AppButton(
            title: 'Save settings',
            loading: _saving,
            onPress: _save,
          ),
        ],
      ),
    );
  }
}

class _LogEntrySheet extends StatefulWidget {
  final BodyMetricsResponse data;
  final BodyMetricEntry? editing;

  const _LogEntrySheet({
    required this.data,
    this.editing,
  });

  @override
  State<_LogEntrySheet> createState() => _LogEntrySheetState();
}

class _LogEntrySheetState extends State<_LogEntrySheet> {
  late String _dateKey;
  late final TextEditingController _weightController;
  late final TextEditingController _feetController;
  late final TextEditingController _inchesController;
  late final TextEditingController _waistController;
  late final TextEditingController _chestController;
  late final TextEditingController _armsController;
  late final TextEditingController _bodyFatController;
  late final TextEditingController _noteController;

  bool _showOptional = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _dateKey = e?.recordedDate ?? AppFormat.todayKey();
    _weightController = TextEditingController(
      text: e != null ? BodyMetricsUtils.formatNumber(e.weightKg) : '',
    );
    _feetController = TextEditingController();
    _inchesController = TextEditingController();
    _waistController = TextEditingController(
      text: e?.waistCm != null ? BodyMetricsUtils.formatNumber(e!.waistCm!) : '',
    );
    _chestController = TextEditingController(
      text: e?.chestCm != null ? BodyMetricsUtils.formatNumber(e!.chestCm!) : '',
    );
    _armsController = TextEditingController(
      text: e?.armsCm != null ? BodyMetricsUtils.formatNumber(e!.armsCm!) : '',
    );
    _bodyFatController = TextEditingController(
      text: e?.bodyFatPct != null ? BodyMetricsUtils.formatNumber(e!.bodyFatPct!) : '',
    );
    _noteController = TextEditingController(text: e?.note ?? '');
    _showOptional = e != null && (e.hasOptionalMeasurements || e.note != null);
  }

  @override
  void dispose() {
    _weightController.dispose();
    _feetController.dispose();
    _inchesController.dispose();
    _waistController.dispose();
    _chestController.dispose();
    _armsController.dispose();
    _bodyFatController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  double? _parseOpt(TextEditingController c) {
    final t = c.text.trim();
    if (t.isEmpty) return null;
    return double.tryParse(t);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_dateKey) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    final nextKey = DateFormat('yyyy-MM-dd').format(picked);
    setState(() => _dateKey = nextKey);
  }

  Future<void> _save() async {
    final weight = _parseOpt(_weightController);
    if (weight == null || weight < 20 || weight > 350) {
      setState(() => _error = 'Please enter a valid weight in kg (20–350).');
      return;
    }

    double? heightCm;
    final feetRaw = _feetController.text.trim();
    final inchesRaw = _inchesController.text.trim();
    if (feetRaw.isNotEmpty || inchesRaw.isNotEmpty) {
      final feet = int.tryParse(feetRaw);
      final inches = inchesRaw.isEmpty ? 0 : int.tryParse(inchesRaw);
      if (feet == null || feet < 3 || feet > 8) {
        setState(() => _error = 'Enter a valid height in feet (3–8).');
        return;
      }
      if (inches == null || inches < 0 || inches > 11) {
        setState(() => _error = 'Enter valid inches (0–11).');
        return;
      }
      heightCm = BodyMetricsUtils.feetInchesToCm(feet, inches);
    }

    final bodyFat = _parseOpt(_bodyFatController);
    if (_bodyFatController.text.trim().isNotEmpty &&
        (bodyFat == null || bodyFat < 2 || bodyFat > 75)) {
      setState(() => _error = 'Enter a valid body fat percentage (2–75).');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final gym = Provider.of<GymProvider>(context, listen: false);
      if (widget.data.heightCm == null && heightCm != null) {
        await gym.updateBodyMetricsSettings(
          heightCm: heightCm,
          targetWeightKg: widget.data.targetWeightKg,
        );
      }

      if (widget.editing != null && widget.editing!.recordedDate == _dateKey) {
        await gym.updateBodyMetric(
          widget.editing!.id,
          recordedDate: _dateKey,
          weightKg: weight,
          bodyFatPct: bodyFat,
          waistCm: _parseOpt(_waistController),
          chestCm: _parseOpt(_chestController),
          armsCm: _parseOpt(_armsController),
          note: _noteController.text,
        );
      } else {
        await gym.logBodyMetric(
          recordedDate: _dateKey,
          weightKg: weight,
          bodyFatPct: bodyFat,
          waistCm: _parseOpt(_waistController),
          chestCm: _parseOpt(_chestController),
          armsCm: _parseOpt(_armsController),
          note: _noteController.text,
        );
      }

      HapticFeedback.heavyImpact();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final inset = MediaQuery.of(context).viewInsets.bottom;
    final bottom = MediaQuery.of(context).padding.bottom;
    final existingOnDate = widget.data.entryForDate(_dateKey);
    final isUpdatingExisting = existingOnDate != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, inset + bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.editing != null ? 'Edit body log' : 'Log body metrics',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 14),

            // Date Picker Row
            GestureDetector(
              onTap: _pickDate,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Icon(Icons.calendar_today_outlined, size: 18, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Text(
                      AppFormat.formatDate(_dateKey),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Change date',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (isUpdatingExisting && widget.editing == null) ...[
              const SizedBox(height: 8),
              Text(
                'An entry already exists for ${AppFormat.formatDate(_dateKey)} — saving will update it.',
                style: TextStyle(fontSize: 12, color: AppColors.info),
              ),
            ],
            const SizedBox(height: 14),

            _MetricField(
              label: 'Weight (kg) *',
              hint: 'e.g. 74.5',
              controller: _weightController,
              autofocus: widget.editing == null,
            ),

            if (widget.data.heightCm == null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MetricField(
                      label: 'Height (ft) — for BMI',
                      hint: 'e.g. 5',
                      controller: _feetController,
                      integerOnly: true,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MetricField(
                      label: 'Inches (in)',
                      hint: 'e.g. 8',
                      controller: _inchesController,
                      integerOnly: true,
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 12),
            // Collapsible optional measurements
            InkWell(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              onTap: () => setState(() => _showOptional = !_showOptional),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      _showOptional
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Body measurements & note (optional)',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (_showOptional) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _MetricField(
                      label: 'Waist (cm)',
                      hint: '82',
                      controller: _waistController,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MetricField(
                      label: 'Chest (cm)',
                      hint: '98',
                      controller: _chestController,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _MetricField(
                      label: 'Arms (cm)',
                      hint: '35.5',
                      controller: _armsController,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MetricField(
                      label: 'Body fat (%)',
                      hint: '18.2',
                      controller: _bodyFatController,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _MetricField(
                label: 'Note',
                hint: 'e.g. Morning fasted',
                controller: _noteController,
                numeric: false,
              ),
            ],

            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(fontSize: 13, color: AppColors.danger),
              ),
            ],
            const SizedBox(height: 18),
            AppButton(
              title: isUpdatingExisting ? 'Update entry' : 'Save entry',
              loading: _saving,
              onPress: _save,
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricField extends StatelessWidget {
  final String label;
  final String hint;
  final TextEditingController controller;
  final bool numeric;
  final bool integerOnly;
  final bool autofocus;

  const _MetricField({
    required this.label,
    required this.hint,
    required this.controller,
    this.numeric = true,
    this.integerOnly = false,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.border, width: 1.2),
          ),
          child: TextField(
            controller: controller,
            autofocus: autofocus,
            keyboardType: !numeric
                ? TextInputType.text
                : integerOnly
                    ? TextInputType.number
                    : const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: integerOnly
                ? [FilteringTextInputFormatter.digitsOnly]
                : null,
            style: TextStyle(fontSize: 15, color: AppColors.text),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: AppColors.textFaint, fontSize: 14),
              border: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
      ],
    );
  }
}
