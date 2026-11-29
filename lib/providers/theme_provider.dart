import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';

/// Manages the user's Light / Dark / System theme preference, persists it via
/// [StorageService], reacts to OS brightness changes when set to System, and
/// keeps system status/navigation bar styling in sync.
class ThemeProvider extends ChangeNotifier with WidgetsBindingObserver {
  ThemeMode _themeMode = ThemeMode.system;
  bool _observing = false;

  ThemeProvider() {
    _syncPlatformOverlay();
  }

  ThemeMode get themeMode => _themeMode;

  /// Effective brightness right now (resolves [ThemeMode.system] against the
  /// device's current platform brightness).
  bool get isDarkActive {
    switch (_themeMode) {
      case ThemeMode.dark:
        return true;
      case ThemeMode.light:
        return false;
      case ThemeMode.system:
        return WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark;
    }
  }

  Future<void> init() async {
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    try {
      final saved = await StorageService.getThemeMode();
      _themeMode = _parseMode(saved);
    } catch (_) {
      _themeMode = ThemeMode.system;
    }
    _syncPlatformOverlay();
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    _syncPlatformOverlay();
    notifyListeners();
    try {
      await StorageService.setThemeMode(_serializeMode(mode));
    } catch (_) {
      // Non-fatal if storage is unavailable (e.g. unit tests without mock prefs).
    }
  }

  @override
  void didChangePlatformBrightness() {
    if (_themeMode == ThemeMode.system) {
      _syncPlatformOverlay();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_observing) {
      WidgetsBinding.instance.removeObserver(this);
      _observing = false;
    }
    super.dispose();
  }

  void _syncPlatformOverlay() {
    final dark = isDarkActive;
    AppColors.syncBrightness(dark ? Brightness.dark : Brightness.light);
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: AppColors.surface,
        systemNavigationBarIconBrightness:
            dark ? Brightness.light : Brightness.dark,
      ),
    );
  }

  static ThemeMode _parseMode(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  static String _serializeMode(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }
}
