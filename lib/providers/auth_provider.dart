import 'package:flutter/foundation.dart';
import '../services/api_service.dart';
import '../services/biometric_service.dart';
import '../services/push_notification_service.dart';
import '../services/storage_service.dart';

class AuthProvider extends ChangeNotifier {
  static const String keyMustChange = 'gymos_must_change_password';
  static const String keyRegNumber = 'gymos_saved_reg_number';

  bool _isReady = false;
  String? _token;
  bool _mustChangePassword = false;
  String? _savedRegistrationNumber;
  String? _sessionPassword;
  String? _authNotice;

  bool _biometricSupported = false;
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  bool _biometricPrompted = false;
  String _biometricLabel = 'Biometrics';

  /// True once the login spotlight (Member of the Month + notices) has been
  /// shown/dismissed for the current session. Reset on login() and signOut().
  bool spotlightShownThisSession = false;

  bool get isReady => _isReady;
  String? get token => _token;
  bool get isSignedIn => _token != null && _token!.isNotEmpty;
  bool get mustChangePassword => _mustChangePassword;
  String? get savedRegistrationNumber => _savedRegistrationNumber;
  String? get authNotice => _authNotice;

  String? consumeAuthNotice() {
    final msg = _authNotice;
    _authNotice = null;
    return msg;
  }

  bool get biometricSupported => _biometricSupported;
  bool get biometricAvailable => _biometricAvailable;
  bool get biometricEnabled => _biometricEnabled;
  bool get biometricPrompted => _biometricPrompted;
  String get biometricLabel => _biometricLabel;
  bool get hasSessionPassword => _sessionPassword != null && _sessionPassword!.isNotEmpty;

  /// True when the user is signed in (and past forced password change), the
  /// device supports biometrics, and they haven't enabled or dismissed setup yet.
  bool get shouldPromptBiometricSetup =>
      isSignedIn &&
      !mustChangePassword &&
      _biometricAvailable &&
      !_biometricEnabled &&
      !_biometricPrompted;

  /// True when biometric login can be offered on the login screen.
  bool get canLoginWithBiometrics => _biometricAvailable && _biometricEnabled;

  AuthProvider() {
    _init();
  }

  Future<void> _init() async {
    ApiService.onUnauthorized = () {
      signOut(revoke: false);
    };
    ApiService.onMustChangePassword = () {
      requirePasswordChange();
    };
    ApiService.onAccountDisabled = (message) {
      signOut(revoke: false, notice: message);
    };

    final saved = await StorageService.getToken();
    final mustChange = await StorageService.getString(keyMustChange);
    final savedReg = await StorageService.getString(keyRegNumber);

    _mustChangePassword = mustChange == 'true';
    _savedRegistrationNumber = savedReg;

    if (saved != null && saved.isNotEmpty) {
      _token = saved;
      ApiService.setToken(saved);
      // Do not make any other portal API calls (including FCM device-token registration)
      // while the member still has a restricted default-password session.
      if (!_mustChangePassword) {
        PushNotificationService.registerForMember();
      }
    }

    await _loadBiometricState();

    _isReady = true;
    notifyListeners();
  }

  /// Called when any portal endpoint responds with 403 MUST_CHANGE_PASSWORD.
  /// Moves the member straight to the forced change-password screen without logging out.
  Future<void> requirePasswordChange() async {
    if (_mustChangePassword) return;
    _mustChangePassword = true;
    await StorageService.setString(keyMustChange, 'true');
    notifyListeners();
  }

  Future<void> _loadBiometricState() async {
    _biometricSupported = await BiometricService.isDeviceSupported();
    _biometricAvailable = await BiometricService.isAvailable();
    if (_biometricAvailable) {
      _biometricLabel = await BiometricService.getBiometricLabel();
    }
    _biometricPrompted = await StorageService.getBiometricPrompted();
    final storedEnabled = await StorageService.getBiometricEnabled();
    if (storedEnabled) {
      final creds = await StorageService.getBiometricCredentials();
      if (creds != null) {
        _biometricEnabled = true;
      } else {
        _biometricEnabled = false;
        await StorageService.setBiometricEnabled(false);
      }
    } else {
      _biometricEnabled = false;
    }
  }

  Future<void> refreshBiometricStatus() async {
    await _loadBiometricState();
    notifyListeners();
  }

  Future<bool> login({
    required String registrationNumber,
    required String password,
    Future<void> Function()? beforeNotify,
  }) async {
    final cleanReg = registrationNumber.trim().toUpperCase();
    final cleanPass = password.trim();

    final res = await ApiService.post('/portal/auth/login', body: {
      'username': cleanReg,
      'password': cleanPass,
    });

    final token = res['token']?.toString();
    if (token == null || token.isEmpty) {
      throw ApiException('Invalid token received from server');
    }

    final mustChange = res['mustChangePassword'] == true;
    _mustChangePassword = mustChange;
    _savedRegistrationNumber = cleanReg;
    _sessionPassword = cleanPass;
    spotlightShownThisSession = false;

    // Sync or reset biometric credentials if a different account logs in.
    final existingCreds = await StorageService.getBiometricCredentials();
    if (_biometricEnabled && existingCreds != null) {
      if (existingCreds.username.toUpperCase() != cleanReg) {
        await StorageService.clearBiometricCredentials();
        await StorageService.setBiometricEnabled(false);
        await StorageService.setBiometricPrompted(false);
        _biometricEnabled = false;
        _biometricPrompted = false;
      } else {
        await StorageService.saveBiometricCredentials(
          username: cleanReg,
          password: cleanPass,
        );
      }
    }

    await StorageService.setString(keyMustChange, mustChange ? 'true' : 'false');
    await StorageService.setString(keyRegNumber, cleanReg);
    await signIn(token, beforeNotify: mustChange ? null : beforeNotify);

    return mustChange;
  }

  /// Authenticates via biometrics and logs in using securely stored credentials.
  /// Returns true if login succeeded, false if the user cancelled the prompt.
  Future<bool> loginWithBiometrics({
    Future<void> Function()? beforeNotify,
  }) async {
    if (!_biometricAvailable || !_biometricEnabled) {
      throw ApiException('$_biometricLabel login is not set up.');
    }

    final authResult = await BiometricService.authenticate(
      reason: 'Log in to your member account',
    );
    if (!authResult.success) {
      if (authResult.cancelled) return false;
      throw ApiException(authResult.error ?? '$_biometricLabel authentication failed.');
    }

    final creds = await StorageService.getBiometricCredentials();
    if (creds == null) {
      await disableBiometric();
      throw ApiException(
        'Saved $_biometricLabel credentials not found. Please log in with your password.',
      );
    }

    await login(
      registrationNumber: creds.username,
      password: creds.password,
      beforeNotify: beforeNotify,
    );
    return true;
  }

  /// Verifies identity via biometrics and saves credentials in secure storage.
  /// If [password] is supplied (e.g. when the user was already signed in before
  /// enabling biometrics), it is verified against the server first.
  Future<BiometricAuthResult> enableBiometric({
    String? username,
    String? password,
  }) async {
    if (!_biometricAvailable) {
      return const BiometricAuthResult(
        success: false,
        error: 'Biometric authentication is not available on this device.',
      );
    }

    final cleanUser = (username ?? _savedRegistrationNumber)?.trim().toUpperCase() ?? '';
    final cleanPass = (password ?? _sessionPassword)?.trim() ?? '';

    if (cleanUser.isEmpty || cleanPass.isEmpty) {
      return BiometricAuthResult(
        success: false,
        error: 'Please enter your password to enable $_biometricLabel login.',
      );
    }

    // Whenever a password is explicitly provided, verify it against the server
    // before storing so biometric login is guaranteed to work.
    if (password != null && password.trim().isNotEmpty) {
      final res = await ApiService.post('/portal/auth/login', body: {
        'username': cleanUser,
        'password': cleanPass,
      });
      final newToken = res['token']?.toString();
      if (newToken != null && newToken.isNotEmpty) {
        await signIn(newToken);
      }
    }

    final result = await BiometricService.authenticate(
      reason: 'Verify your identity to enable $_biometricLabel login',
    );

    if (result.success) {
      await StorageService.saveBiometricCredentials(
        username: cleanUser,
        password: cleanPass,
      );
      await StorageService.setBiometricEnabled(true);
      await StorageService.setBiometricPrompted(true);
      _savedRegistrationNumber = cleanUser;
      // Clear raw password from heap memory once securely persisted.
      _sessionPassword = null;
      _biometricEnabled = true;
      _biometricPrompted = true;
      await StorageService.setString(keyRegNumber, cleanUser);
      notifyListeners();
    }

    return result;
  }

  Future<void> disableBiometric() async {
    await StorageService.clearBiometricCredentials();
    await StorageService.setBiometricEnabled(false);
    _biometricEnabled = false;
    notifyListeners();
  }

  Future<void> dismissBiometricSetup() async {
    await StorageService.setBiometricPrompted(true);
    _biometricPrompted = true;
    _sessionPassword = null;
    notifyListeners();
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final cleanNew = newPassword.trim();
    final res = await ApiService.post('/portal/auth/change-password', body: {
      'currentPassword': currentPassword.trim(),
      'newPassword': cleanNew,
    });

    _mustChangePassword = res['mustChangePassword'] == true;
    _sessionPassword = cleanNew;
    await StorageService.setString(keyMustChange, _mustChangePassword ? 'true' : 'false');

    if (_biometricEnabled && _savedRegistrationNumber != null && _savedRegistrationNumber!.isNotEmpty) {
      await StorageService.saveBiometricCredentials(
        username: _savedRegistrationNumber!,
        password: cleanNew,
      );
    }

    // The server revokes all older tokens on password change and returns a fresh one.
    final newToken = res['token'];
    if (newToken is String && newToken.isNotEmpty) {
      await signIn(newToken);
    } else {
      if (!_mustChangePassword) {
        PushNotificationService.registerForMember();
      }
      notifyListeners();
    }
  }

  Future<void> signIn(
    String token, {
    Future<void> Function()? beforeNotify,
  }) async {
    _token = token;
    _authNotice = null;
    ApiService.setToken(token);
    await StorageService.setToken(token);
    if (!_mustChangePassword) {
      PushNotificationService.registerForMember();
      if (beforeNotify != null) {
        try {
          await beforeNotify();
        } catch (_) {
          // Never block login if initial home prefetch fails; Home can retry.
        }
      }
    }
    notifyListeners();
  }

  /// [revoke] asks the server to invalidate the session across all devices.
  /// Must ONLY be true when the user explicitly taps Logout — never on 401/403/errors.
  Future<void> signOut({bool revoke = true, String? notice}) async {
    final wasRestricted = _mustChangePassword;
    if (revoke && _token != null) {
      if (!wasRestricted) {
        await PushNotificationService.unregisterForMember();
      }
      try {
        await ApiService.post('/portal/auth/logout', body: {});
      } catch (_) {
        // Best effort: still sign out locally if offline.
      }
    }
    _token = null;
    _mustChangePassword = false;
    _sessionPassword = null;
    _authNotice = notice;
    spotlightShownThisSession = false;
    ApiService.setToken(null);
    await StorageService.removeToken();
    await StorageService.remove(keyMustChange);
    notifyListeners();
  }
}
