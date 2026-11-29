import 'dart:async';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../firebase_options.dart';

/// Flip to `false` once Play Store (Play Integrity + App Signing SHA-256) and
/// Apple Developer (App Attest capability) are linked in Firebase Console.
const bool kUseAppCheckDebugProvider = true;

class AppCheckService {
  static bool _activated = false;
  static Future<void>? _initFuture;

  static bool get isActivated => _activated;

  /// Ensures Firebase Core is initialized and activates Firebase App Check
  /// with automatic token refresh enabled. Never throws so app startup and
  /// API requests are never blocked if Firebase/App Check is unavailable.
  static Future<void> init() {
    if (_activated) return Future.value();
    return _initFuture ??= _doInit();
  }

  static Future<void> _doInit() async {
    final options = DefaultFirebaseOptions.currentPlatformOrNull;
    if (options == null) return;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: options)
            .timeout(const Duration(seconds: 5));
      }

      final useDebug = kUseAppCheckDebugProvider || !kReleaseMode;

      await FirebaseAppCheck.instance
          .activate(
            androidProvider: useDebug
                ? AndroidProvider.debug
                : AndroidProvider.playIntegrity,
            appleProvider: useDebug
                ? AppleProvider.debug
                : AppleProvider.appAttestWithDeviceCheckFallback,
          )
          .timeout(const Duration(seconds: 5));

      await FirebaseAppCheck.instance
          .setTokenAutoRefreshEnabled(true)
          .timeout(const Duration(seconds: 5));

      _activated = true;

      // In debug builds, trigger one initial token fetch so the native debug
      // provider emits the debug secret UUID to logcat / Xcode console for
      // registration in Firebase Console -> App Check -> Manage debug tokens.
      if (kDebugMode && useDebug) {
        debugPrint(
          '[AppCheck] Debug provider active. Check Android logcat '
          '(tag: DebugAppCheckProvider) or Xcode console '
          '("Firebase App Check debug token") for the debug secret UUID to '
          'register in Firebase Console -> App Check -> Manage debug tokens.',
        );
        unawaited(
          FirebaseAppCheck.instance
              .getToken()
              .timeout(const Duration(seconds: 4))
              .then((_) {}, onError: (Object e) {
                debugPrint(
                  '[AppCheck] Initial debug token fetch failed '
                  '(expected until debug secret UUID is registered): '
                  '${e.runtimeType}',
                );
              }),
        );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[AppCheck] Activation skipped: ${e.runtimeType}');
      }
    }
  }

  /// Fetches the current App Check token via the Firebase SDK (which caches
  /// and refreshes tokens automatically). Returns `null` on failure without
  /// ever logging the token or throwing.
  static Future<String?> getToken() async {
    if (!_activated) {
      await init();
    }
    if (!_activated) return null;

    try {
      final token = await FirebaseAppCheck.instance
          .getToken()
          .timeout(const Duration(seconds: 4));
      if (token == null || token.isEmpty) {
        if (kDebugMode) {
          debugPrint('[AppCheck] No token returned; sending request without header.');
        }
        return null;
      }
      return token;
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[AppCheck] Token unavailable (${e.runtimeType}); sending request without header.',
        );
      }
      return null;
    }
  }
}
