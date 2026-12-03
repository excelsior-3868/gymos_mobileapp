import 'dart:async';
import 'dart:convert';
import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/config.dart';
import '../services/exercise_image_cache.dart';
import '../services/storage_service.dart';
import '../services/workout_reminder_service.dart';

class GymProvider extends ChangeNotifier {
  MeResponse? _me;
  AttendanceResponse? _attendance;
  FitnessResponse? _fitness;
  List<ClassSession> _classes = [];
  BillingResponse? _billing;
  List<NotificationItem> _notifications = [];
  ReferralsResponse? _referrals;
  List<PackageInfo> _packages = [];
  List<MembershipView> _membershipHistory = [];
  List<Offer> _offers = [];
  List<FreezeRequest> _freezeRequests = [];
  NoticeboardResponse? _noticeboard;
  BodyMetricsResponse? _bodyMetrics;

  bool _isLoadingFreeze = false;
  bool _isLoadingNoticeboard = false;
  bool _isLoadingBodyMetrics = false;
  String? _freezeError;
  String? _noticeboardError;
  String? _bodyMetricsError;

  bool _isLoadingMe = false;
  bool _isLoadingAttendance = false;
  bool _isLoadingFitness = false;
  bool _isLoadingClasses = false;
  bool _isLoadingBilling = false;
  bool _isLoadingNotifications = false;
  bool _isLoadingReferrals = false;
  bool _isLoadingPackages = false;
  bool _isLoadingHistory = false;

  String? _meError;
  String? _attendanceError;
  String? _fitnessError;
  String? _classesError;
  String? _billingError;
  String? _notificationsError;
  String? _referralsError;

  bool _workoutReminderEnabled = true;
  int _workoutReminderHour = 7;
  int _workoutReminderMinute = 0;
  bool _workoutReminderPrefsLoaded = false;

  bool get workoutReminderEnabled => _workoutReminderEnabled;
  int get workoutReminderHour => _workoutReminderHour;
  int get workoutReminderMinute => _workoutReminderMinute;
  bool get hasWorkoutPlan =>
      WorkoutReminderService.hasSchedulableWorkoutDays(_fitness?.workout);

  Future<void> loadWorkoutReminderPrefs() async {
    if (_workoutReminderPrefsLoaded) return;
    _workoutReminderPrefsLoaded = true;
    try {
      _workoutReminderEnabled =
          await StorageService.getWorkoutReminderEnabled();
      final time = await StorageService.getWorkoutReminderTime();
      _workoutReminderHour = time.hour;
      _workoutReminderMinute = time.minute;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setWorkoutReminderEnabled(bool enabled) async {
    if (enabled) {
      await WorkoutReminderService.requestPermissionIfNeeded();
    }
    _workoutReminderEnabled = enabled;
    notifyListeners();
    try {
      await StorageService.setWorkoutReminderEnabled(enabled);
    } catch (_) {}
    await WorkoutReminderService.syncWithWorkout(
      _fitness?.workout,
      isFrozen: _me?.activeFreeze != null,
    );
  }

  Future<void> setWorkoutReminderTime(int hour, int minute) async {
    _workoutReminderHour = hour.clamp(0, 23);
    _workoutReminderMinute = minute.clamp(0, 59);
    notifyListeners();
    try {
      await StorageService.setWorkoutReminderTime(
        _workoutReminderHour,
        _workoutReminderMinute,
      );
    } catch (_) {}
    await WorkoutReminderService.syncWithWorkout(
      _fitness?.workout,
      isFrozen: _me?.activeFreeze != null,
    );
  }

  MeResponse? get me => _me;
  AttendanceResponse? get attendance => _attendance;
  FitnessResponse? get fitness => _fitness;
  List<ClassSession> get classes => _classes;
  BillingResponse? get billing => _billing;
  List<NotificationItem> get notifications => _notifications;
  ReferralsResponse? get referrals => _referrals;
  List<PackageInfo> get packages => _packages;
  List<MembershipView> get membershipHistory => _membershipHistory;
  /// Only offers still inside their validity period; re-evaluated on every read
  /// so an offer disappears once its end date passes, even without a refetch.
  List<Offer> get offers {
    final now = DateTime.now();
    return _offers.where((o) => o.isValidAt(now)).toList();
  }

  List<FreezeRequest> get freezeRequests => _freezeRequests;
  FreezeAllowance? _freezePolicy;
  FreezeAllowance? get freezePolicy => _freezePolicy;
  bool _isLoadingFreezePolicy = false;
  bool get isLoadingFreezePolicy => _isLoadingFreezePolicy;

  LeaderboardResponse? _leaderboard;
  LeaderboardResponse? get leaderboard => _leaderboard;
  bool _isLoadingLeaderboard = false;
  bool get isLoadingLeaderboard => _isLoadingLeaderboard;
  bool _leaderboardOptIn = true;
  bool get leaderboardOptIn => _leaderboard?.optedIn ?? _leaderboardOptIn;

  List<FeedbackItem> _feedbackItems = [];
  List<FeedbackItem> get feedbackItems => _feedbackItems;
  bool _isLoadingFeedback = false;
  bool get isLoadingFeedback => _isLoadingFeedback;

  GymReviewsResponse? _gymReviews;
  GymReviewsResponse? get gymReviews => _gymReviews;
  bool _isLoadingReviews = false;
  bool get isLoadingReviews => _isLoadingReviews;

  NoticeboardResponse? get noticeboard => _noticeboard;
  BodyMetricsResponse? get bodyMetrics => _bodyMetrics;
  bool get isLoadingFreeze => _isLoadingFreeze;
  bool get isLoadingNoticeboard => _isLoadingNoticeboard;
  bool get isLoadingBodyMetrics => _isLoadingBodyMetrics;
  String? get freezeError => _freezeError;
  String? get noticeboardError => _noticeboardError;
  String? get bodyMetricsError => _bodyMetricsError;

  /// Latest Member of the Month regardless of age (used for Noticeboard history).
  MemberOfTheMonth? get latestMemberOfTheMonth =>
      _noticeboard?.memberOfTheMonth ?? _me?.memberOfTheMonth;

  /// Member of the Month shown in today's spotlight / Home banner — only visible
  /// on the calendar day the announcement was published.
  MemberOfTheMonth? get memberOfTheMonth {
    final m = latestMemberOfTheMonth;
    return (m != null && m.isAnnouncedToday()) ? m : null;
  }

  bool get isLoadingMe => _isLoadingMe;
  bool get isLoadingAttendance => _isLoadingAttendance;
  bool get isLoadingFitness => _isLoadingFitness;
  bool get isLoadingClasses => _isLoadingClasses;
  bool get isLoadingBilling => _isLoadingBilling;
  bool get isLoadingNotifications => _isLoadingNotifications;
  bool get isLoadingReferrals => _isLoadingReferrals;
  bool get isLoadingPackages => _isLoadingPackages;
  bool get isLoadingHistory => _isLoadingHistory;

  String? get meError => _meError;
  String? get attendanceError => _attendanceError;
  String? get fitnessError => _fitnessError;
  String? get classesError => _classesError;
  String? get billingError => _billingError;
  String? get notificationsError => _notificationsError;
  String? get referralsError => _referralsError;

  Future<void>? _fetchAllInFlight;

  Future<void> fetchAll() {
    return _fetchAllInFlight ??= _runFetchAll().whenComplete(() {
      _fetchAllInFlight = null;
    });
  }

  Future<void>? _meFetch;

  Future<void> _runFetchAll() async {
    final meFetch = _meFetch = fetchMe();
    await Future.wait([
      meFetch,
      fetchAttendance(),
      fetchFitness(),
      fetchBilling(),
      fetchNotifications(),
      fetchReferrals(),
      fetchPackages(),
      fetchMembershipHistory(),
      fetchOffers(),
      fetchNoticeboard(),
      fetchFreezeRequests(),
      fetchFreezePolicy(),
      fetchLeaderboard(),
    ]);
  }

  /// Preloads Home data right after authentication so the user transitions
  /// directly from the Login button spinner into a populated Home screen
  /// without seeing a second full-screen loading spinner.
  Future<void> prefetchHome() async {
    final allFuture = fetchAll();
    try {
      // Home only needs the profile to render; the other sections fill in
      // behind it. Waiting on all 13 requests made slow ones push Home to its
      // own loader (a second spinner) after the Login button spinner.
      await (_meFetch ?? allFuture).timeout(const Duration(seconds: 15));
    } catch (_) {
      // Remaining requests continue in the background.
    }
    // One quiet retry while the Login button spinner is still showing, so a
    // transient failure doesn't surface later as Home's own loader.
    if (_me == null && _meError != null) {
      try {
        await fetchMe().timeout(const Duration(seconds: 10));
      } catch (_) {}
    }
  }

  /// Refreshes everything a freeze/award/event/notice push can affect.
  Future<void> refreshEngagement() async {
    await Future.wait([
      fetchMe(),
      fetchFreezeRequests(),
      fetchFreezePolicy(),
      fetchNoticeboard(),
      fetchNotifications(),
    ]);
  }

  Future<void>? _noticeboardInFlight;

  /// Concurrent callers (e.g. fetchAll + the login spotlight) share one request.
  Future<void> fetchNoticeboard() {
    return _noticeboardInFlight ??= _fetchNoticeboard().whenComplete(() => _noticeboardInFlight = null);
  }

  Future<void> _fetchNoticeboard() async {
    _isLoadingNoticeboard = true;
    _noticeboardError = null;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/noticeboard');
      if (res is Map) {
        _noticeboard = NoticeboardResponse.fromJson(Map<String, dynamic>.from(res));
      }
    } catch (e) {
      _noticeboardError = e.toString();
    } finally {
      _isLoadingNoticeboard = false;
      notifyListeners();
    }
  }

  Future<void> fetchFreezeRequests() async {
    _isLoadingFreeze = true;
    _freezeError = null;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/freeze-requests');
      if (res is List) {
        _freezeRequests = res
            .whereType<Map>()
            .map((e) => FreezeRequest.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (e) {
      _freezeError = e.toString();
    } finally {
      _isLoadingFreeze = false;
      notifyListeners();
    }
  }

  Future<void> fetchFreezePolicy() async {
    _isLoadingFreezePolicy = true;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/freeze-policy');
      final parsed = FreezeAllowance.tryParse(res);
      if (parsed != null) {
        _freezePolicy = parsed;
      }
    } catch (_) {
      // Keep last known policy on transient errors.
    } finally {
      _isLoadingFreezePolicy = false;
      notifyListeners();
    }
  }

  /// Throws [ApiException] with the backend's message on validation errors.
  Future<void> submitFreezeRequest({
    required String startDate,
    required String endDate,
    String? reason,
  }) async {
    final trimmed = reason?.trim() ?? '';
    await ApiService.post('/portal/freeze-requests', body: {
      'startDate': startDate,
      'endDate': endDate,
      if (trimmed.isNotEmpty) 'reason': trimmed,
    });
    await Future.wait([fetchFreezeRequests(), fetchFreezePolicy(), fetchMe()]);
  }

  Future<void> cancelFreezeRequest(String id) async {
    await ApiService.delete('/portal/freeze-requests/$id');
    await Future.wait([fetchFreezeRequests(), fetchFreezePolicy(), fetchMe()]);
  }

  Future<void> _precacheAvatar(String? uri, {bool forceReload = false}) async {
    final url = AppConfig.mediaUrl(uri);
    if (url == null || url.isEmpty) return;
    try {
      final provider = NetworkImage(url);
      if (forceReload) {
        await provider.evict();
      }
      final completer = Completer<void>();
      final stream = provider.resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (_, _) {
          stream.removeListener(listener);
          if (!completer.isCompleted) completer.complete();
        },
        onError: (_, _) {
          stream.removeListener(listener);
          if (!completer.isCompleted) completer.complete();
        },
      );
      stream.addListener(listener);
      await completer.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () {
          stream.removeListener(listener);
        },
      );
    } catch (_) {
      // Never block home screen rendering if avatar prefetch fails.
    }
  }

  Future<void> fetchMe({bool forceAvatarReload = false}) async {
    _isLoadingMe = true;
    _meError = null;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/me');
      if (res != null) {
        final nextMe = MeResponse.fromJson(res);
        final prevPhoto = _me?.member.photoUrl;
        final nextPhoto = nextMe.member.photoUrl;
        // Pre-load the avatar into Flutter's ImageCache before revealing the home page
        // so it renders on the very first frame alongside the rest of the header.
        if (nextPhoto != null &&
            nextPhoto.isNotEmpty &&
            (_me == null || nextPhoto != prevPhoto || forceAvatarReload)) {
          await _precacheAvatar(nextPhoto, forceReload: forceAvatarReload);
        }
        _me = nextMe;
        if (_fitness != null) {
          unawaited(
            WorkoutReminderService.syncWithWorkout(
              _fitness?.workout,
              isFrozen: _me?.activeFreeze != null,
            ),
          );
        }
      }
    } catch (e) {
      _meError = e.toString();
    } finally {
      _isLoadingMe = false;
      notifyListeners();
    }
  }

  Future<void> fetchAttendance() async {
    _isLoadingAttendance = true;
    _attendanceError = null;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/attendance');
      if (res != null) {
        _attendance = AttendanceResponse.fromJson(res);
      }
    } catch (e) {
      _attendanceError = e.toString();
    } finally {
      _isLoadingAttendance = false;
      notifyListeners();
    }
  }

  Future<void> fetchFitness() async {
    _isLoadingFitness = true;
    _fitnessError = null;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/fitness');
      if (res != null) {
        _fitness = FitnessResponse.fromJson(res);
        ExerciseImageCache.prefetchWorkout(_fitness?.workout);
        await loadWorkoutReminderPrefs();
        unawaited(
          WorkoutReminderService.syncWithWorkout(
            _fitness?.workout,
            isFrozen: _me?.activeFreeze != null,
          ),
        );
      }
    } catch (e) {
      _fitnessError = e.toString();
    } finally {
      _isLoadingFitness = false;
      notifyListeners();
    }
  }

  Future<void> fetchClasses() async {
    _isLoadingClasses = true;
    _classesError = null;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/classes');
      if (res is List) {
        _classes = res.map((e) => ClassSession.fromJson(e)).toList();
      }
    } catch (e) {
      _classesError = e.toString();
    } finally {
      _isLoadingClasses = false;
      notifyListeners();
    }
  }

  Future<void> fetchBilling() async {
    _isLoadingBilling = true;
    _billingError = null;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/billing');
      if (res != null) {
        _billing = BillingResponse.fromJson(res);
      }
    } catch (e) {
      _billingError = e.toString();
    } finally {
      _isLoadingBilling = false;
      notifyListeners();
    }
  }

  Future<void> fetchNotifications() async {
    _isLoadingNotifications = true;
    _notificationsError = null;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/notifications');
      final List<dynamic>? rawList = res is List
          ? res
          : (res is Map && res['notifications'] is List)
              ? res['notifications'] as List
              : null;
      if (rawList != null) {
        final items = rawList
            .whereType<Map>()
            .map((e) => NotificationItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        items.sort((a, b) {
          final da = DateTime.tryParse(a.createdAt);
          final db = DateTime.tryParse(b.createdAt);
          if (da != null && db != null) {
            final cmp = db.compareTo(da);
            if (cmp != 0) return cmp;
          }
          return b.id.compareTo(a.id);
        });
        _notifications = items;
      }
    } catch (e) {
      _notificationsError = e.toString();
    } finally {
      _isLoadingNotifications = false;
      notifyListeners();
    }
  }

  Future<void> fetchReferrals() async {
    _isLoadingReferrals = true;
    _referralsError = null;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/referrals');
      if (res != null) {
        _referrals = ReferralsResponse.fromJson(res);
      }
    } catch (e) {
      _referralsError = e.toString();
    } finally {
      _isLoadingReferrals = false;
      notifyListeners();
    }
  }

  Future<void> fetchPackages() async {
    _isLoadingPackages = true;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/packages');
      if (res is List) {
        _packages = res.map((e) => PackageInfo.fromJson(e)).toList();
      }
    } catch (_) {
    } finally {
      _isLoadingPackages = false;
      notifyListeners();
    }
  }

  Future<void> fetchOffers() async {
    try {
      final res = await ApiService.get('/portal/offers');
      if (res is Map && res['offers'] is List) {
        _offers = (res['offers'] as List)
            .map((e) => Offer.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {
      // Offers are optional; on failure keep whatever was loaded before.
    } finally {
      notifyListeners();
    }
  }

  Future<void> fetchMembershipHistory() async {
    _isLoadingHistory = true;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/membership/history');
      if (res is List) {
        _membershipHistory = res.map((e) => MembershipView.fromJson(e)).toList();
      }
    } catch (_) {
    } finally {
      _isLoadingHistory = false;
      notifyListeners();
    }
  }

  Future<void> bookClass(int scheduleId, String date) async {
    await ApiService.post('/portal/classes/book', body: {
      'scheduleId': scheduleId,
      'bookingDate': date,
    });
    await fetchClasses();
  }

  Future<void> cancelBooking(int bookingId) async {
    await ApiService.delete('/portal/classes/bookings/$bookingId');
    await fetchClasses();
  }

  Future<void> markNotificationRead(dynamic id) async {
    await ApiService.put('/portal/notifications/$id/read');
    await Future.wait([fetchNotifications(), fetchMe()]);
  }

  Future<void> markAllNotificationsRead() async {
    await ApiService.put('/portal/notifications/all/read');
    await Future.wait([fetchNotifications(), fetchMe()]);
  }

  Future<void> uploadProfilePhoto(String filePath, {String mime = 'image/jpeg'}) async {
    await ApiService.uploadFile('/portal/me/photo', 'photo', filePath, mime: mime);
    await fetchMe(forceAvatarReload: true);
  }

  Future<void> removeProfilePhoto() async {
    await ApiService.delete('/portal/me/photo');
    await fetchMe();
  }

  Future<void> updateProfile(Map<String, dynamic> data) async {
    await ApiService.put('/portal/me', body: data);
    await fetchMe();
  }

  Future<void> fetchBodyMetrics() async {
    _isLoadingBodyMetrics = true;
    _bodyMetricsError = null;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/body-metrics');
      if (res is Map) {
        _bodyMetrics = BodyMetricsResponse.fromJson(Map<String, dynamic>.from(res));
      }
    } catch (e) {
      _bodyMetricsError = e.toString();
    } finally {
      _isLoadingBodyMetrics = false;
      notifyListeners();
    }
  }

  Future<void> updateBodyMetricsSettings({
    double? heightCm,
    double? targetWeightKg,
  }) async {
    await ApiService.put('/portal/body-metrics/settings', body: {
      'heightCm': heightCm,
      'targetWeightKg': targetWeightKg,
    });
    await fetchBodyMetrics();
  }

  Future<void> logBodyMetric({
    required String recordedDate,
    required double weightKg,
    double? bodyFatPct,
    double? waistCm,
    double? chestCm,
    double? armsCm,
    String? note,
  }) async {
    final trimmedNote = note?.trim();
    await ApiService.post('/portal/body-metrics', body: {
      'recordedDate': recordedDate,
      'weightKg': weightKg,
      'bodyFatPct': bodyFatPct,
      'waistCm': waistCm,
      'chestCm': chestCm,
      'armsCm': armsCm,
      'note': (trimmedNote != null && trimmedNote.isNotEmpty) ? trimmedNote : null,
    });
    await fetchBodyMetrics();
  }

  Future<void> updateBodyMetric(
    String id, {
    required String recordedDate,
    required double weightKg,
    double? bodyFatPct,
    double? waistCm,
    double? chestCm,
    double? armsCm,
    String? note,
  }) async {
    final trimmedNote = note?.trim();
    await ApiService.put('/portal/body-metrics/$id', body: {
      'recordedDate': recordedDate,
      'weightKg': weightKg,
      'bodyFatPct': bodyFatPct,
      'waistCm': waistCm,
      'chestCm': chestCm,
      'armsCm': armsCm,
      'note': (trimmedNote != null && trimmedNote.isNotEmpty) ? trimmedNote : null,
    });
    await fetchBodyMetrics();
  }

  static const String _keyLeaderboardOptIn = 'gymos_leaderboard_opt_in';
  static const String _keyLocalFeedback = 'gymos_local_feedback_cache';
  static const String _keyLocalReviews = 'gymos_local_reviews_cache';

  // Exercise library (GET /portal/exercises), paged and filtered server-side.
  // Entries reuse RoutineExercise so they open in the same demo sheet.
  static const int _exercisePageSize = 30;
  List<RoutineExercise> _exerciseLibrary = [];
  List<String> _exerciseMuscleGroups = [];
  bool _isLoadingExerciseLibrary = false;
  bool _isLoadingMoreExercises = false;
  bool _exerciseLibraryAttempted = false;
  bool _exerciseLibraryFailed = false;
  bool _exerciseHasMore = false;
  int _exerciseTotal = 0;
  int _exercisePage = 0;
  String _exerciseSearch = '';
  String? _exerciseMuscle;
  int _exerciseRequestId = 0;

  List<RoutineExercise> get exerciseLibrary => _exerciseLibrary;
  List<String> get exerciseMuscleGroups => _exerciseMuscleGroups;
  bool get isLoadingExerciseLibrary => _isLoadingExerciseLibrary;
  bool get isLoadingMoreExercises => _isLoadingMoreExercises;
  bool get exerciseLibraryAttempted => _exerciseLibraryAttempted;
  bool get exerciseLibraryFailed => _exerciseLibraryFailed;
  bool get exerciseHasMore => _exerciseHasMore;
  int get exerciseTotal => _exerciseTotal;
  String get exerciseSearch => _exerciseSearch;
  String? get exerciseMuscle => _exerciseMuscle;

  /// Loads page 1 for the given filters (replacing the list), or the next page
  /// of the current filters when [loadMore] is true. Stale responses (the user
  /// changed the filter meanwhile) are dropped.
  Future<void> fetchExerciseLibrary({
    String? search,
    String? muscleGroup,
    bool changeFilters = false,
    bool loadMore = false,
  }) async {
    if (loadMore) {
      if (!_exerciseHasMore || _isLoadingMoreExercises || _isLoadingExerciseLibrary) return;
    } else if (changeFilters) {
      _exerciseSearch = (search ?? '').trim();
      _exerciseMuscle = muscleGroup;
    }
    final requestId = ++_exerciseRequestId;
    final page = loadMore ? _exercisePage + 1 : 1;
    _exerciseLibraryAttempted = true;
    if (loadMore) {
      _isLoadingMoreExercises = true;
    } else {
      _isLoadingExerciseLibrary = true;
      _isLoadingMoreExercises = false;
      _exerciseLibraryFailed = false;
    }
    notifyListeners();
    try {
      final query = <String, String>{
        'page': '$page',
        'limit': '$_exercisePageSize',
        if (_exerciseSearch.isNotEmpty) 'search': _exerciseSearch,
        'muscleGroup': ?_exerciseMuscle,
      };
      final res = await ApiService.get('/portal/exercises?${Uri(queryParameters: query).query}');
      if (requestId != _exerciseRequestId) return;
      if (res is Map) {
        final raw = res['exercises'];
        final items = raw is List
            ? raw
                .whereType<Map>()
                .map((e) => RoutineExercise.fromJson(Map<String, dynamic>.from(e)))
                .where((e) => e.name.trim().isNotEmpty)
                .toList()
            : <RoutineExercise>[];
        _exerciseLibrary = loadMore ? [..._exerciseLibrary, ...items] : items;
        _exercisePage = page;
        _exerciseHasMore = res['hasMore'] == true;
        _exerciseTotal = res['total'] is int ? res['total'] as int : _exerciseLibrary.length;
        final groups = res['muscleGroups'];
        if (groups is List) {
          _exerciseMuscleGroups = groups.map((g) => g.toString()).toList();
        }
      }
    } catch (_) {
      if (requestId != _exerciseRequestId) return;
      if (!loadMore) _exerciseLibraryFailed = true;
    } finally {
      if (requestId == _exerciseRequestId) {
        _isLoadingExerciseLibrary = false;
        _isLoadingMoreExercises = false;
        notifyListeners();
      }
    }
  }

  // Member-built plan (GET/PUT /portal/my-plan), kept apart from the trainer's plan.
  WorkoutRoutine? _myPlan;
  bool _isLoadingMyPlan = false;
  bool _myPlanAttempted = false;
  WorkoutRoutine? get myPlan => _myPlan;
  bool get isLoadingMyPlan => _isLoadingMyPlan;
  bool get myPlanAttempted => _myPlanAttempted;

  bool get hasMyPlanExercises =>
      _myPlan?.days.values.any((d) => !d.isRestDay && d.exercises.isNotEmpty) ?? false;

  Future<void> fetchMyPlan() async {
    _myPlanAttempted = true;
    _isLoadingMyPlan = true;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/my-plan');
      if (res is Map) {
        final plan = res['plan'];
        final routine = plan is Map ? plan['routine'] : null;
        _myPlan = routine is Map
            ? WorkoutRoutine.fromJson(Map<String, dynamic>.from(routine))
            : null;
      }
    } catch (_) {
      // Keep the current plan if the endpoint is unavailable.
    } finally {
      _isLoadingMyPlan = false;
      notifyListeners();
    }
  }

  /// Applies [change] to a copy of the member's routine, saves it, and rolls
  /// back (rethrowing) if the server rejects it.
  Future<void> _updateMyPlan(void Function(Map<String, RoutineDay> days) change) async {
    final previous = _myPlan;
    final days = Map<String, RoutineDay>.from(previous?.days ?? {});
    change(days);
    days.removeWhere((_, d) => d.exercises.isEmpty);
    final next = WorkoutRoutine(version: previous?.version ?? 1, days: days);
    _myPlan = days.isEmpty ? null : next;
    notifyListeners();
    try {
      if (days.isEmpty) {
        await ApiService.delete('/portal/my-plan');
      } else {
        final res = await ApiService.put('/portal/my-plan', body: {'routine': next.toJson()});
        // The server returns the saved plan with library media/demo links filled in.
        final routine = res is Map && res['plan'] is Map ? (res['plan'] as Map)['routine'] : null;
        if (routine is Map) {
          _myPlan = WorkoutRoutine.fromJson(Map<String, dynamic>.from(routine));
          notifyListeners();
        }
      }
    } catch (e) {
      _myPlan = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> addToMyPlan(List<String> dayKeys, RoutineExercise exercise) {
    return _updateMyPlan((days) {
      for (final key in dayKeys) {
        final day = days[key];
        final list = [...?day?.exercises];
        final dup = list.any((e) =>
            (exercise.exerciseId != null && e.exerciseId == exercise.exerciseId) ||
            e.name.toLowerCase() == exercise.name.toLowerCase());
        if (!dup) list.add(exercise);
        days[key] = RoutineDay(isRestDay: false, label: day?.label ?? '', exercises: list);
      }
    });
  }

  Future<void> updateMyPlanExercise(String dayKey, int index, RoutineExercise exercise) {
    return _updateMyPlan((days) {
      final day = days[dayKey];
      if (day == null || index < 0 || index >= day.exercises.length) return;
      final list = [...day.exercises]..[index] = exercise;
      days[dayKey] = RoutineDay(isRestDay: false, label: day.label, exercises: list);
    });
  }

  Future<void> removeFromMyPlan(String dayKey, int index) {
    return _updateMyPlan((days) {
      final day = days[dayKey];
      if (day == null || index < 0 || index >= day.exercises.length) return;
      final list = [...day.exercises]..removeAt(index);
      days[dayKey] = RoutineDay(isRestDay: false, label: day.label, exercises: list);
    });
  }

  Future<void> clearMyPlan() => _updateMyPlan((days) => days.clear());

  bool _leaderboardAttempted = false;
  bool get leaderboardAttempted => _leaderboardAttempted;

  Future<void> fetchLeaderboard() async {
    _leaderboardAttempted = true;
    _isLoadingLeaderboard = true;
    notifyListeners();
    try {
      final savedOpt = await StorageService.getString(_keyLeaderboardOptIn);
      if (savedOpt != null) {
        _leaderboardOptIn = savedOpt != 'false';
      }
      final res = await ApiService.get('/portal/leaderboard');
      if (res is Map) {
        _leaderboard = LeaderboardResponse.fromJson(Map<String, dynamic>.from(res));
        _leaderboardOptIn = _leaderboard!.optedIn;
      }
    } catch (_) {
      // Gracefully keep local state if backend endpoint isn't deployed yet.
    } finally {
      _isLoadingLeaderboard = false;
      notifyListeners();
    }
  }

  Future<void> setLeaderboardOptIn(bool optedIn) async {
    _leaderboardOptIn = optedIn;
    await StorageService.setString(_keyLeaderboardOptIn, optedIn ? 'true' : 'false');
    notifyListeners();
    try {
      await ApiService.put('/portal/leaderboard/opt-in', body: {'optedIn': optedIn});
      await fetchLeaderboard();
    } catch (_) {
      // Keep local preference if backend endpoint isn't deployed yet.
    }
  }

  Future<void> fetchFeedback() async {
    _isLoadingFeedback = true;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/feedback');
      final rawList = res is List ? res : (res is Map ? res['feedback'] : null);
      if (rawList is List) {
        _feedbackItems = rawList
            .whereType<Map>()
            .map((e) => FeedbackItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {
      // Fall back to locally cached submissions if endpoint isn't live yet.
      try {
        final raw = await StorageService.getString(_keyLocalFeedback);
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            _feedbackItems = decoded
                .whereType<Map>()
                .map((e) => FeedbackItem.fromJson(Map<String, dynamic>.from(e)))
                .toList();
          }
        }
      } catch (_) {}
    } finally {
      _isLoadingFeedback = false;
      notifyListeners();
    }
  }

  Future<void> submitFeedback({
    required String category,
    required String subject,
    required String message,
    int? rating,
  }) async {
    try {
      await ApiService.post('/portal/feedback', body: {
        'category': category,
        'subject': subject,
        'message': message,
        'rating': ?rating,
      });
      await fetchFeedback();
    } on ApiException catch (e) {
      if (e.status == 404) {
        // Store locally while backend endpoint is pending deployment so UI works end-to-end.
        final item = FeedbackItem(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          category: category,
          subject: subject,
          message: message,
          rating: rating,
          status: 'submitted',
          createdAt: DateTime.now().toUtc().toIso8601String(),
        );
        _feedbackItems = [item, ..._feedbackItems];
        await StorageService.setString(
          _keyLocalFeedback,
          jsonEncode(_feedbackItems.map((f) => f.toJson()).toList()),
        );
        notifyListeners();
        return;
      }
      rethrow;
    }
  }

  Future<void> fetchReviews() async {
    _isLoadingReviews = true;
    notifyListeners();
    try {
      final res = await ApiService.get('/portal/reviews');
      if (res is Map) {
        _gymReviews = GymReviewsResponse.fromJson(Map<String, dynamic>.from(res));
      } else if (res is List) {
        _gymReviews = GymReviewsResponse.fromJson({'reviews': res});
      }
    } catch (_) {
      try {
        final raw = await StorageService.getString(_keyLocalReviews);
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            _gymReviews = GymReviewsResponse.fromJson({'reviews': decoded});
          }
        }
      } catch (_) {}
    } finally {
      _isLoadingReviews = false;
      notifyListeners();
    }
  }

  Future<void> submitReview({
    required int rating,
    required String aspect,
    required String comment,
  }) async {
    try {
      await ApiService.post('/portal/reviews', body: {
        'rating': rating,
        'aspect': aspect,
        'comment': comment,
      });
      await fetchReviews();
    } on ApiException catch (e) {
      if (e.status == 404) {
        final newReview = GymReviewItem(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          memberName: _me?.member.fullName ?? 'Member',
          photoUrl: _me?.member.photoUrl,
          rating: rating,
          aspect: aspect,
          comment: comment,
          createdAt: DateTime.now().toUtc().toIso8601String(),
          isMine: true,
        );
        final existing = _gymReviews?.reviews ?? const <GymReviewItem>[];
        final updated = [newReview, ...existing];
        _gymReviews = GymReviewsResponse.fromJson({
          'reviews': updated.map((r) => r.toJson()).toList(),
        });
        await StorageService.setString(
          _keyLocalReviews,
          jsonEncode(updated.map((r) => r.toJson()).toList()),
        );
        notifyListeners();
        return;
      }
      rethrow;
    }
  }

  Future<void> deleteBodyMetric(String id) async {
    await ApiService.delete('/portal/body-metrics/$id');
    await fetchBodyMetrics();
  }

  void clearData() {
    _me = null;
    _attendance = null;
    _fitness = null;
    _classes = [];
    _billing = null;
    _notifications = [];
    _referrals = null;
    _packages = [];
    _membershipHistory = [];
    _offers = [];
    _freezeRequests = [];
    _freezePolicy = null;
    _leaderboard = null;
    _leaderboardAttempted = false;
    _myPlan = null;
    _myPlanAttempted = false;
    _exerciseLibrary = [];
    _exerciseMuscleGroups = [];
    _exerciseLibraryAttempted = false;
    _exerciseLibraryFailed = false;
    _exerciseHasMore = false;
    _exerciseTotal = 0;
    _exercisePage = 0;
    _exerciseSearch = '';
    _exerciseMuscle = null;
    _exerciseRequestId++;
    _feedbackItems = [];
    _gymReviews = null;
    _noticeboard = null;
    _bodyMetrics = null;
    _bodyMetricsError = null;
    unawaited(WorkoutReminderService.cancelAll());
    notifyListeners();
  }
}
