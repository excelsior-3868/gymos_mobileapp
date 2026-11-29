import 'dart:convert';
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../firebase_options.dart';
import '../theme/app_theme.dart';
import 'api_service.dart';

/// Top-level background message handler required by firebase_messaging.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  final options = DefaultFirebaseOptions.currentPlatformOrNull;
  if (options == null) return;
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: options);
  }
}

class PushNotificationService {
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const AndroidNotificationChannel _androidChannel = AndroidNotificationChannel(
    'fitmaxim_default_channel',
    'FitMaxim Notifications',
    description: 'Gym updates, renewal alerts, and offers',
    importance: Importance.high,
  );

  static bool _initialized = false;
  static bool _localInitialized = false;
  static Future<void>? _initFuture;
  static String? _currentToken;
  static bool _hasPendingTap = false;
  static Map<String, dynamic> _pendingTapData = const {};

  /// Shared plugin instance so scheduled local reminders reuse the same tap handler.
  static FlutterLocalNotificationsPlugin get localNotifications =>
      _localNotifications;

  /// Ensures local notifications are initialized (even if FCM is unavailable).
  static Future<void> ensureLocalNotificationsInitialized() async {
    if (_localInitialized) return;
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_stat_fitmaxim'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (r) =>
          _handleTap(_decodePayload(r.payload)),
    );

    if (Platform.isAndroid) {
      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_androidChannel);
    }

    // Handle cold-start tap on a scheduled local notification (e.g. daily workout reminder).
    final launchDetails =
        await _localNotifications.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true) {
      final data = _decodePayload(launchDetails?.notificationResponse?.payload);
      if (data.isNotEmpty) {
        _hasPendingTap = true;
        _pendingTapData = data;
      }
    }

    _localInitialized = true;
  }

  /// Called when a push notification arrives while the app is in the foreground.
  static void Function(Map<String, dynamic> data)? onForegroundMessage;

  /// Called when the user taps a push notification (foreground, background, or terminated).
  static void Function(Map<String, dynamic> data)? onNotificationTapped;

  static bool get isInitialized => _initialized;
  static String? get currentToken => _currentToken;

  /// Initializes Firebase, local notifications, and FCM listeners.
  /// Gracefully no-ops on platforms without Firebase options configured yet.
  static Future<void> init() {
    if (_initialized) return Future.value();
    return _initFuture ??= _doInit();
  }

  static Future<void> _doInit() async {
    final options = DefaultFirebaseOptions.currentPlatformOrNull;
    if (options == null) return;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: options).timeout(const Duration(seconds: 5));
      }

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      // Show banner, badge, and sound when a notification arrives in the foreground on iOS.
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
            alert: true,
            badge: true,
            sound: true,
          )
          .timeout(const Duration(seconds: 5));

      // Initialize local notifications for Android foreground display, scheduled reminders & tap handling.
      await ensureLocalNotificationsInitialized();

      // Foreground messages
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        onForegroundMessage?.call(Map<String, dynamic>.from(message.data));
        // On iOS, setForegroundNotificationPresentationOptions already renders the system banner.
        if (Platform.isAndroid && message.notification != null) {
          _showLocalNotification(message);
        }
      });

      // Notification tapped from background
      FirebaseMessaging.onMessageOpenedApp.listen((m) => _handleTap(Map<String, dynamic>.from(m.data)));

      // Notification tapped from terminated state
      final initialMessage = await FirebaseMessaging.instance
          .getInitialMessage()
          .timeout(const Duration(seconds: 5), onTimeout: () => null);
      if (initialMessage != null) {
        _hasPendingTap = true;
        _pendingTapData = Map<String, dynamic>.from(initialMessage.data);
      }

      // Keep backend updated when FCM rotates the device token
      FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
        _currentToken = newToken;
        if (kDebugMode) {
          debugPrint('[FCM] Token refreshed.');
        }
        _syncTokenToBackend(newToken);
      });

      _initialized = true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[FCM] Initialization skipped: $e');
      }
    }
  }

  /// Consumes any pending notification tap from a cold start once navigation is mounted.
  static void consumePendingTap() {
    if (_hasPendingTap) {
      _hasPendingTap = false;
      final data = _pendingTapData;
      _pendingTapData = const {};
      onNotificationTapped?.call(data);
    }
  }

  static void _handleTap(Map<String, dynamic> data) {
    if (onNotificationTapped != null) {
      onNotificationTapped!.call(data);
    } else {
      _hasPendingTap = true;
      _pendingTapData = data;
    }
  }

  static Map<String, dynamic> _decodePayload(String? payload) {
    if (payload == null || payload.isEmpty) return const {};
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return const {};
  }

  static Future<void> _showLocalNotification(RemoteMessage message) async {
    final notif = message.notification;
    if (notif == null) return;
    await _localNotifications.show(
      notif.hashCode,
      notif.title ?? 'FitMaxim',
      notif.body ?? '',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _androidChannel.id,
          _androidChannel.name,
          channelDescription: _androidChannel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@drawable/ic_stat_fitmaxim',
          color: AppColors.primary,
          largeIcon: const DrawableResourceAndroidBitmap('ic_notif_large'),
          subText: 'FitMaxim',
          // Show the whole message (expanded) instead of a single truncated line.
          styleInformation: BigTextStyleInformation(
            notif.body ?? '',
            contentTitle: notif.title ?? 'FitMaxim',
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
      payload: jsonEncode(message.data),
    );
  }

  /// Requests OS notification permission, retrieves the FCM token, and registers
  /// it with the GymOS backend (best-effort).
  static Future<void> registerForMember() async {
    if (!_initialized) {
      await init();
    }
    if (!_initialized) return;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        if (kDebugMode) {
          debugPrint('[FCM] Notification permission denied by user.');
        }
        return;
      }

      // On iOS, APNs token is required before FCM can vend a token on physical devices.
      if (Platform.isIOS) {
        final apnsToken = await FirebaseMessaging.instance.getAPNSToken();
        if (apnsToken == null && kDebugMode) {
          debugPrint('[FCM] APNs token not yet available (expected on iOS Simulator without APNs).');
        }
      }

      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        _currentToken = token;
        if (kDebugMode) {
          debugPrint('[FCM] Device token acquired (${token.length} chars).');
        }
        await _syncTokenToBackend(token);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[FCM] Could not register device token: $e');
      }
    }
  }

  /// Best-effort unregistration on sign-out so logged-out devices stop receiving alerts.
  static Future<void> unregisterForMember() async {
    if (!_initialized) return;
    final tokenToRemove = _currentToken;
    _currentToken = null;
    if (tokenToRemove != null) {
      try {
        await ApiService.post('/portal/device-token/remove', body: {
          'token': tokenToRemove,
          'platform': Platform.isIOS ? 'ios' : 'android',
        });
      } catch (_) {
        // Ignore network errors during logout.
      }
    }
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {
      // Ignore if token deletion fails (e.g. iOS Simulator without APNs).
    }
  }

  static Future<void> _syncTokenToBackend(String token) async {
    try {
      await ApiService.post('/portal/device-token', body: {
        'token': token,
        'platform': Platform.isIOS ? 'ios' : 'android',
      });
    } catch (_) {
      // Best-effort: never disrupt app flow if backend endpoint is not yet live.
    }
  }
}
