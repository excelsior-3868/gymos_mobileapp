double? _asNullableDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  final trimmed = v.toString().trim();
  if (trimmed.isEmpty) return null;
  return double.tryParse(trimmed);
}

class BodyMetricEntry {
  final String id;
  final String recordedDate; // YYYY-MM-DD
  final double weightKg;
  final double? bodyFatPct;
  final double? waistCm;
  final double? chestCm;
  final double? armsCm;
  final String? note;

  const BodyMetricEntry({
    required this.id,
    required this.recordedDate,
    required this.weightKg,
    this.bodyFatPct,
    this.waistCm,
    this.chestCm,
    this.armsCm,
    this.note,
  });

  bool get hasOptionalMeasurements =>
      bodyFatPct != null ||
      waistCm != null ||
      chestCm != null ||
      armsCm != null;

  factory BodyMetricEntry.fromJson(Map<String, dynamic> json) {
    final rawDate = (json['recordedDate'] ?? json['recorded_date'] ?? '').toString().trim();
    final dateOnly = rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
    final rawNote = json['note']?.toString().trim();

    return BodyMetricEntry(
      id: json['id']?.toString() ?? '',
      recordedDate: dateOnly,
      weightKg: _asNullableDouble(json['weightKg'] ?? json['weight_kg']) ?? 0.0,
      bodyFatPct: _asNullableDouble(json['bodyFatPct'] ?? json['body_fat_pct']),
      waistCm: _asNullableDouble(json['waistCm'] ?? json['waist_cm']),
      chestCm: _asNullableDouble(json['chestCm'] ?? json['chest_cm']),
      armsCm: _asNullableDouble(json['armsCm'] ?? json['arms_cm']),
      note: (rawNote != null && rawNote.isNotEmpty) ? rawNote : null,
    );
  }

  Map<String, dynamic> toPayload() => {
        'recordedDate': recordedDate,
        'weightKg': weightKg,
        'bodyFatPct': bodyFatPct,
        'waistCm': waistCm,
        'chestCm': chestCm,
        'armsCm': armsCm,
        'note': (note != null && note!.trim().isNotEmpty) ? note!.trim() : null,
      };
}

class BodyMetricsResponse {
  final double? heightCm;
  final double? targetWeightKg;

  /// Entries sorted newest `recordedDate` first.
  final List<BodyMetricEntry> entries;

  const BodyMetricsResponse({
    this.heightCm,
    this.targetWeightKg,
    this.entries = const [],
  });

  BodyMetricEntry? get latestEntry => entries.isNotEmpty ? entries.first : null;
  BodyMetricEntry? get startingEntry => entries.isNotEmpty ? entries.last : null;
  BodyMetricEntry? get previousEntry => entries.length >= 2 ? entries[1] : null;

  BodyMetricEntry? entryForDate(String dateKey) {
    for (final e in entries) {
      if (e.recordedDate == dateKey) return e;
    }
    return null;
  }

  factory BodyMetricsResponse.fromJson(Map<String, dynamic> json) {
    final rawEntries = json['entries'] is List
        ? json['entries'] as List
        : (json['logs'] is List ? json['logs'] as List : const []);

    final entries = rawEntries
        .whereType<Map>()
        .map((e) => BodyMetricEntry.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.weightKg > 0 && e.recordedDate.isNotEmpty)
        .toList();

    entries.sort((a, b) {
      final cmp = b.recordedDate.compareTo(a.recordedDate);
      if (cmp != 0) return cmp;
      return b.id.compareTo(a.id);
    });

    return BodyMetricsResponse(
      heightCm: _asNullableDouble(json['heightCm'] ?? json['height_cm']),
      targetWeightKg: _asNullableDouble(json['targetWeightKg'] ?? json['target_weight_kg']),
      entries: entries,
    );
  }
}

enum BmiCategory { underweight, normal, overweight, obese }

class BodyMetricsUtils {
  /// Calculates BMI given weight in kg and height in cm. Returns null if invalid.
  static double? calculateBmi({
    required double? weightKg,
    required double? heightCm,
  }) {
    if (weightKg == null || heightCm == null) return null;
    if (weightKg <= 0 || heightCm <= 0) return null;
    final heightM = heightCm / 100.0;
    return weightKg / (heightM * heightM);
  }

  static ({BmiCategory category, String label}) classifyBmi(double bmi) {
    if (bmi < 18.5) {
      return (category: BmiCategory.underweight, label: 'Underweight');
    }
    if (bmi < 25.0) {
      return (category: BmiCategory.normal, label: 'Normal');
    }
    if (bmi < 30.0) {
      return (category: BmiCategory.overweight, label: 'Overweight');
    }
    return (category: BmiCategory.obese, label: 'Obese');
  }

  /// Filters entries by range ('1M', '3M', 'All') and returns them in
  /// chronological order (oldest -> newest) for chart rendering.
  static List<BodyMetricEntry> filterForChart(
    List<BodyMetricEntry> entries,
    String range, {
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    final today = DateTime(reference.year, reference.month, reference.day);

    DateTime? cutoff;
    if (range == '1M') {
      cutoff = today.subtract(const Duration(days: 30));
    } else if (range == '3M') {
      cutoff = today.subtract(const Duration(days: 90));
    }

    final filtered = entries.where((e) {
      if (cutoff == null) return true;
      final parsed = DateTime.tryParse(e.recordedDate);
      if (parsed == null) return false;
      final d = DateTime(parsed.year, parsed.month, parsed.day);
      return !d.isBefore(cutoff);
    }).toList();

    filtered.sort((a, b) => a.recordedDate.compareTo(b.recordedDate));
    return filtered;
  }

  static String formatNumber(double value, {int decimals = 1}) {
    final fixed = value.toStringAsFixed(decimals);
    if (decimals > 0 && fixed.endsWith('.${'0' * decimals}')) {
      return fixed.substring(0, fixed.length - decimals - 1);
    }
    return fixed;
  }

  static String formatSignedDelta(double delta, {String unit = 'kg'}) {
    if (delta.abs() < 0.05) return '0 $unit';
    final sign = delta > 0 ? '+' : '-';
    return '$sign${formatNumber(delta.abs())} $unit';
  }

  /// Converts height in feet & inches to centimeters (rounded to 1 decimal).
  static double feetInchesToCm(int feet, int inches) {
    final totalInches = feet * 12 + inches;
    return double.parse((totalInches * 2.54).toStringAsFixed(1));
  }

  /// Converts height in centimeters to whole feet & inches.
  static ({int feet, int inches}) cmToFeetInches(double cm) {
    final totalInches = (cm / 2.54).round();
    final feet = totalInches ~/ 12;
    final inches = totalInches % 12;
    return (feet: feet, inches: inches);
  }

  static String formatHeightFeetInches(double cm) {
    final fi = cmToFeetInches(cm);
    return "${fi.feet}' ${fi.inches}\"";
  }
}
