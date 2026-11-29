import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/io_client.dart';
import '../models/models.dart';
import '../utils/format.dart';
import 'config.dart';

/// Persistent 30-day disk cache for immutable exercise library photos, backed
/// by a keep-alive HTTP client so multiple photos reuse TLS connections.
class ExerciseImageCacheManager extends CacheManager with ImageCacheManager {
  static const String cacheKey = 'fitmaximExerciseImages';
  static const Duration _cacheLifetime = Duration(days: 30);

  static ExerciseImageCacheManager? _instance;
  static ExerciseImageCacheManager get instance =>
      _instance ??= ExerciseImageCacheManager._();

  ExerciseImageCacheManager._()
      : super(
          Config(
            cacheKey,
            stalePeriod: _cacheLifetime,
            maxNrOfCacheObjects: 300,
            fileService: _KeepAliveExerciseFileService(_cacheLifetime),
          ),
        );
}

class _KeepAliveExerciseFileService extends FileService {
  final Duration _minLifetime;
  final HttpFileService _inner;

  _KeepAliveExerciseFileService(this._minLifetime)
      : _inner = HttpFileService(
          httpClient: IOClient(
            HttpClient()
              ..maxConnectionsPerHost = 6
              ..connectionTimeout = const Duration(seconds: 12)
              ..idleTimeout = const Duration(seconds: 30),
          ),
        );

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final response = await _inner.get(url, headers: headers);
    return _LongLivedResponse(response, _minLifetime);
  }
}

class _LongLivedResponse implements FileServiceResponse {
  final FileServiceResponse _delegate;
  final Duration _minLifetime;

  _LongLivedResponse(this._delegate, this._minLifetime);

  @override
  Stream<List<int>> get content => _delegate.content;

  @override
  int? get contentLength => _delegate.contentLength;

  @override
  int get statusCode => _delegate.statusCode;

  @override
  String? get eTag => _delegate.eTag;

  @override
  String get fileExtension => _delegate.fileExtension;

  @override
  DateTime get validTill {
    final floor = DateTime.now().add(_minLifetime);
    final serverValidTill = _delegate.validTill;
    return serverValidTill.isAfter(floor) ? serverValidTill : floor;
  }
}

/// Pre-warms exercise photos in the background (today's workout first) so
/// thumbnails and popup previews open instantaneously when the user visits
/// the Train & Diet tab.
class ExerciseImageCache {
  static final Set<String> _warmedUrls = <String>{};

  /// Disabled in unit tests to avoid unwanted background network/disk activity.
  @visibleForTesting
  static bool enabled = true;

  /// Fire-and-forget warmup of exercise photos for [workout].
  static void prefetchWorkout(WorkoutPlan? workout) {
    if (!enabled) return;
    final routine = workout?.routine;
    if (routine == null || routine.days.isEmpty) return;

    final today = AppFormat.todayWeekday();
    final orderedDays = <RoutineDay>[
      if (routine.days[today] != null) routine.days[today]!,
      for (final entry in routine.days.entries)
        if (entry.key != today) entry.value,
    ];

    final urls = <String>[];
    for (final day in orderedDays) {
      for (final ex in day.exercises) {
        for (final img in ex.images) {
          final resolved = AppConfig.apiMediaUrl(img.url);
          if (resolved != null &&
              resolved.isNotEmpty &&
              _warmedUrls.add(resolved)) {
            urls.add(resolved);
          }
        }
      }
    }

    if (urls.isEmpty) return;
    unawaited(_downloadInBatches(urls, concurrency: 4));
  }

  static Future<void> _downloadInBatches(
    List<String> urls, {
    required int concurrency,
  }) async {
    int cursor = 0;
    Future<void> worker() async {
      while (cursor < urls.length) {
        final url = urls[cursor++];
        try {
          await ExerciseImageCacheManager.instance
              .getSingleFile(url)
              .timeout(const Duration(seconds: 15));
        } catch (_) {
          // Allow a future attempt if prefetch failed while offline.
          _warmedUrls.remove(url);
        }
      }
    }

    final workerCount = urls.length < concurrency ? urls.length : concurrency;
    await Future.wait(List.generate(workerCount, (_) => worker()));
  }
}
