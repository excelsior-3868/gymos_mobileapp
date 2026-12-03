import 'dart:async';
import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'providers/auth_provider.dart';
import 'providers/branding_provider.dart';
import 'providers/gym_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/change_password_screen.dart';
import 'screens/login_screen.dart';
import 'screens/main_navigation.dart';
import 'theme/app_theme.dart';
import 'widgets/ui_components.dart';

import 'services/api_service.dart';
import 'services/app_check_service.dart';
import 'services/config.dart';
import 'services/push_notification_service.dart';

final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

DateTime? _lastGlobalNoticeAt;
String? _lastGlobalNoticeText;

void _showGlobalNotice(String message, {bool isWarning = true}) {
  final now = DateTime.now();
  if (_lastGlobalNoticeText == message &&
      _lastGlobalNoticeAt != null &&
      now.difference(_lastGlobalNoticeAt!) < const Duration(seconds: 4)) {
    return;
  }
  _lastGlobalNoticeText = message;
  _lastGlobalNoticeAt = now;

  final messenger = rootScaffoldMessengerKey.currentState;
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isWarning ? AppColors.warning : AppColors.danger,
        behavior: SnackBarBehavior.floating,
      ),
    );
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppConfig.init();
  final themeProvider = ThemeProvider();
  await themeProvider.init();
  // Activate Firebase + App Check before portal requests fire so X-Firebase-AppCheck
  // is available right from /portal/auth/login (bounded timeout; never blocks offline).
  await AppCheckService.init();
  // Initialize push notifications asynchronously so startup never blocks the first frame.
  PushNotificationService.init();

  ApiService.onAppCheckFailed = (msg) => _showGlobalNotice(msg, isWarning: true);
  ApiService.onRateLimited = (msg) => _showGlobalNotice(msg, isWarning: true);

  runApp(GymOSApp(themeProvider: themeProvider));
}

class GymOSApp extends StatelessWidget {
  final ThemeProvider? themeProvider;

  const GymOSApp({super.key, this.themeProvider});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        if (themeProvider != null)
          ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider!)
        else
          ChangeNotifierProvider<ThemeProvider>(
            create: (_) => ThemeProvider()..init(),
          ),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => BrandingProvider()),
        ChangeNotifierProvider(create: (_) => GymProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, theme, _) => MaterialApp(
          scaffoldMessengerKey: rootScaffoldMessengerKey,
          onGenerateTitle: (ctx) {
            final name =
                Provider.of<BrandingProvider>(ctx, listen: false).gymName;
            return name.isEmpty ? 'Member' : '$name Member';
          },
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: theme.themeMode,
          builder: (ctx, child) {
            AppColors.syncBrightness(Theme.of(ctx).brightness);
            return child ?? const SizedBox.shrink();
          },
          home: const AuthGate(),
        ),
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with TickerProviderStateMixin {
  late final AnimationController _splashIntroController;
  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  late final Animation<double> _barWidth;
  late final Animation<double> _taglineFade;
  late final Animation<Offset> _taglineSlide;

  late final AnimationController _transitionController;

  final GlobalKey _stackKey = GlobalKey();
  final GlobalKey _splashLogoKey = GlobalKey();
  final GlobalKey _loginLogoKey = GlobalKey();

  Timer? _minDelayTimer;
  Rect? _splashLogoRect;
  Rect? _loginLogoRect;

  bool _splashMinElapsed = false;
  bool _transitionStarted = false;
  bool _splashCompleted = false;
  bool _transitionIsToLogin = false;
  bool _allowSignedInMount = false;
  bool _prefetchedSignedInData = false;
  bool _precachedAsset = false;
  String? _precachedLogoUrl;

  @override
  void initState() {
    super.initState();

    _splashIntroController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _logoFade = CurvedAnimation(
      parent: _splashIntroController,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.86, end: 1.0).animate(
      CurvedAnimation(
        parent: _splashIntroController,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOutBack),
      ),
    );
    _barWidth = Tween<double>(begin: 0.0, end: 56.0).animate(
      CurvedAnimation(
        parent: _splashIntroController,
        curve: const Interval(0.32, 0.70, curve: Curves.easeOutCubic),
      ),
    );
    _taglineFade = CurvedAnimation(
      parent: _splashIntroController,
      curve: const Interval(0.42, 0.85, curve: Curves.easeOut),
    );
    _taglineSlide = Tween<Offset>(
      begin: const Offset(0, 0.22),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _splashIntroController,
        curve: const Interval(0.42, 0.85, curve: Curves.easeOutCubic),
      ),
    );

    _transitionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted && !_splashCompleted) {
          setState(() => _splashCompleted = true);
        }
      });

    _splashIntroController.forward();

    _minDelayTimer = Timer(const Duration(milliseconds: 1850), () {
      if (!mounted) return;
      _splashMinElapsed = true;
      _tryStartTransition();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_precachedAsset) {
      _precachedAsset = true;
      precacheImage(const AssetImage('assets/images/gym_logo.png'), context);
    }

    final logoUrl = Provider.of<BrandingProvider>(context).logoUrl;
    if (logoUrl != null && logoUrl != _precachedLogoUrl) {
      _precachedLogoUrl = logoUrl;
      precacheImage(
        NetworkImage(logoUrl),
        context,
        onError: (_, _) {},
      );
    }

    final auth = Provider.of<AuthProvider>(context);
    if (auth.isReady &&
        auth.isSignedIn &&
        !auth.mustChangePassword &&
        !_prefetchedSignedInData) {
      _prefetchedSignedInData = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final gym = Provider.of<GymProvider>(context, listen: false);
        // Login already prefetched Home data; don't load everything a second time.
        if (gym.me == null && !gym.isLoadingMe && gym.meError == null) gym.fetchAll();
      });
    }
    if (auth.isReady && _splashMinElapsed && !_transitionStarted) {
      _tryStartTransition();
    }
  }

  Rect? _measureRectInStack(GlobalKey key) {
    final stackContext = _stackKey.currentContext;
    final targetContext = key.currentContext;
    if (stackContext == null || targetContext == null) return null;
    final stackBox = stackContext.findRenderObject() as RenderBox?;
    final targetBox = targetContext.findRenderObject() as RenderBox?;
    if (stackBox == null || targetBox == null || !stackBox.hasSize || !targetBox.hasSize) {
      return null;
    }
    final topLeft = targetBox.localToGlobal(Offset.zero, ancestor: stackBox);
    return topLeft & targetBox.size;
  }

  void _tryStartTransition() {
    if (_transitionStarted || !mounted) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!auth.isReady || !_splashMinElapsed) return;

    final toLogin = !auth.isSignedIn;
    _transitionStarted = true;
    _transitionIsToLogin = toLogin;

    if (toLogin) {
      // Ensure a frame runs so LoginScreen is guaranteed laid out before measuring.
      WidgetsBinding.instance.scheduleFrame();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final splashRect = _measureRectInStack(_splashLogoKey);
        final loginRect = _measureRectInStack(_loginLogoKey);
        setState(() {
          _splashLogoRect = splashRect;
          _loginLogoRect = loginRect;
        });
        // Start on the next frame after morph state settles so frame 0 is never skipped.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _transitionController.duration = const Duration(milliseconds: 1150);
          _transitionController.forward(from: 0.0);
        });
      });
    } else {
      // Mount signed-in destination first, wait one frame for its initial layout,
      // then run a crisp fade reveal so frame-1 build time never eats the transition.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _allowSignedInMount = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _transitionController.duration = const Duration(milliseconds: 560);
          _transitionController.forward(from: 0.0);
        });
      });
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  @override
  void dispose() {
    _minDelayTimer?.cancel();
    _splashIntroController.dispose();
    _transitionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final brand = Provider.of<BrandingProvider>(context);

    final bool showSplash = !_splashCompleted;
    final bool canPreMountLogin = auth.isReady && !auth.isSignedIn;
    final bool canMountSignedIn = auth.isReady && auth.isSignedIn && (_allowSignedInMount || _splashCompleted);

    // Once splash completes, switch cleanly between Login / ChangePassword / MainNavigation.
    Widget? destination;
    if (canMountSignedIn) {
      destination = auth.mustChangePassword
          ? const ChangePasswordScreen(key: ValueKey('change_pw'), isForced: true)
          : const MainNavigation(key: ValueKey('main'));
    } else if (canPreMountLogin) {
      final bool useSplashEntrance = showSplash;
      final bool hideLoginLogo = showSplash &&
          _transitionStarted &&
          _transitionIsToLogin &&
          _splashLogoRect != null &&
          _loginLogoRect != null;
      destination = LoginScreen(
        key: const ValueKey('login'),
        entranceAnimation: useSplashEntrance ? _transitionController : null,
        logoSlotKey: showSplash ? _loginLogoKey : null,
        hideLogoSlot: hideLoginLogo,
      );
    }

    final Widget mainContent = ColoredBox(
      color: AppColors.bg,
      child: destination == null
          ? const SizedBox.expand()
          : AnimatedSwitcher(
              duration: const Duration(milliseconds: 620),
              reverseDuration: const Duration(milliseconds: 420),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInOutCubic,
              transitionBuilder: (child, animation) {
                final isIncoming = child.key == destination!.key;
                if (!isIncoming) {
                  // The login screen still shows its button spinner while it fades
                  // out; drop it instantly so it never overlaps the Home screen.
                  if (child.key == const ValueKey('login')) {
                    return const SizedBox.shrink();
                  }
                  final outScale = Tween<double>(begin: 0.96, end: 1.0).animate(animation);
                  final outSlide = Tween<Offset>(
                    begin: const Offset(0, -0.02),
                    end: Offset.zero,
                  ).animate(animation);
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: outSlide,
                      child: ScaleTransition(scale: outScale, child: child),
                    ),
                  );
                }
                final fadeIn = CurvedAnimation(
                  parent: animation,
                  curve: const Interval(0.12, 1.0, curve: Curves.easeOut),
                );
                final slideIn = Tween<Offset>(
                  begin: const Offset(0, 0.04),
                  end: Offset.zero,
                ).animate(animation);
                final scaleIn = Tween<double>(begin: 0.97, end: 1.0).animate(animation);
                return FadeTransition(
                  opacity: fadeIn,
                  child: SlideTransition(
                    position: slideIn,
                    child: ScaleTransition(scale: scaleIn, child: child),
                  ),
                );
              },
              child: destination,
            ),
    );

    if (!showSplash) {
      return mainContent;
    }

    final bool hasLogoMorph = _transitionStarted &&
        _transitionIsToLogin &&
        _splashLogoRect != null &&
        _loginLogoRect != null;

    return Stack(
      key: _stackKey,
      fit: StackFit.expand,
      children: [
        // Pre-mounted destination screen underneath (warm & laid out before transition starts).
        AnimatedBuilder(
          animation: _transitionController,
          child: mainContent,
          builder: (_, child) => IgnorePointer(
            ignoring: _transitionController.value < 0.75,
            child: child,
          ),
        ),

        // Splash overlay fading smoothly away to reveal the destination screen.
        _buildSplashOverlay(context, hideStaticLogo: hasLogoMorph),

        // Continuous flying logo morph from Splash center -> Login Hero Header badge.
        if (hasLogoMorph)
          _buildFlyingLogoMorph(
            fromRect: _splashLogoRect!,
            toRect: _loginLogoRect!,
            logoUrl: brand.logoUrl,
          ),
      ],
    );
  }

  Widget _buildSplashOverlay(BuildContext context, {required bool hideStaticLogo}) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    const uiExitCurve = Interval(0.0, 0.30, curve: Curves.easeInOutCubic);
    const bgExitToLoginCurve = Interval(0.14, 0.62, curve: Curves.easeInOutCubic);
    const bgExitToAppCurve = Interval(0.0, 1.0, curve: Curves.easeInOutCubic);

    return AnimatedBuilder(
      animation: _transitionController,
      builder: (context, _) {
        final v = _transitionController.value;
        final uiExitT = _transitionIsToLogin
            ? uiExitCurve.transform(v)
            : bgExitToAppCurve.transform(v);
        final bgOpacity = _transitionIsToLogin
            ? (1.0 - bgExitToLoginCurve.transform(v)).clamp(0.0, 1.0)
            : (1.0 - bgExitToAppCurve.transform(v)).clamp(0.0, 1.0);
        final uiOpacity = (1.0 - uiExitT).clamp(0.0, 1.0);
        final useLightStatusBar = _transitionIsToLogin && v >= 0.24;

        return IgnorePointer(
          ignoring: v > 0.55,
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: useLightStatusBar ? Brightness.light : Brightness.dark,
              statusBarBrightness: useLightStatusBar ? Brightness.dark : Brightness.light,
              systemNavigationBarColor: useLightStatusBar ? AppColors.bg : Colors.white,
              systemNavigationBarIconBrightness: Brightness.dark,
            ),
            child: Material(
              color: AppColors.bg.withValues(alpha: bgOpacity),
              child: Stack(
                children: [
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Opacity(
                          opacity: hideStaticLogo ? 0.0 : bgOpacity,
                          child: FadeTransition(
                            opacity: _logoFade,
                            child: ScaleTransition(
                              scale: _logoScale,
                              child: Container(
                                key: _splashLogoKey,
                                width: 210,
                                height: 150,
                                padding: AppColors.isDark
                                    ? const EdgeInsets.all(16)
                                    : EdgeInsets.zero,
                                decoration: AppColors.isDark
                                    ? BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(24),
                                      )
                                    : null,
                                child: Image.asset(
                                  'assets/images/gym_logo.png',
                                  fit: BoxFit.contain,
                                  gaplessPlayback: true,
                                  errorBuilder: (_, _, _) => Center(
                                    child: IconBubble(
                                      name: Icons.fitness_center,
                                      size: 64,
                                      color: AppColors.primary,
                                      bg: AppColors.primarySoft,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Opacity(
                          opacity: uiOpacity,
                          child: Transform.translate(
                            offset: Offset(0, -18.0 * uiExitT),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedBuilder(
                                  animation: _barWidth,
                                  builder: (_, _) => Container(
                                    width: _barWidth.value,
                                    height: 3.5,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [AppColors.primary, AppColors.accent],
                                      ),
                                      borderRadius: BorderRadius.circular(AppRadius.pill),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                FadeTransition(
                                  opacity: _taglineFade,
                                  child: SlideTransition(
                                    position: _taglineSlide,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 24),
                                      child: Text(
                                        'More Than Fitness. A Way of Healthy Life',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                          color: AppColors.textMuted,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 96,
                    right: 96,
                    bottom: bottomPadding + 42,
                    child: Opacity(
                      opacity: uiOpacity,
                      child: FadeTransition(
                        opacity: _taglineFade,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: LinearProgressIndicator(
                            minHeight: 3,
                            backgroundColor: AppColors.primarySoft,
                            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFlyingLogoMorph({
    required Rect fromRect,
    required Rect toRect,
    required String? logoUrl,
  }) {
    const flightInterval = Interval(0.06, 0.72, curve: Curves.easeInOutCubic);

    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _transitionController,
          builder: (context, _) {
            final t = flightInterval.transform(_transitionController.value);
            final rect = Rect.lerp(fromRect, toRect, t)!;
            final radius = lerpDouble(0, 18, t)!;
            final pad = lerpDouble(0, 8, t)!;
            final shadowAlpha = lerpDouble(0.0, 0.12, t)!;
            final bgColor = Color.lerp(
              Colors.white.withValues(alpha: 0.0),
              Colors.white,
              t,
            )!;

            return Stack(
              children: [
                Positioned.fromRect(
                  rect: rect,
                  child: Container(
                    padding: EdgeInsets.all(pad),
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(radius),
                      boxShadow: shadowAlpha > 0.005
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: shadowAlpha),
                                blurRadius: lerpDouble(0, 10, t)!,
                                offset: Offset(0, lerpDouble(0, 4, t)!),
                              ),
                            ]
                          : null,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: logoUrl == null
                        ? Image.asset(
                            'assets/images/gym_logo.png',
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.fitness_center,
                              color: AppColors.brandBlue,
                              size: 32,
                            ),
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              Opacity(
                                opacity: (1.0 - t).clamp(0.0, 1.0),
                                child: Image.asset(
                                  'assets/images/gym_logo.png',
                                  fit: BoxFit.contain,
                                  gaplessPlayback: true,
                                  errorBuilder: (_, _, _) => Icon(
                                    Icons.fitness_center,
                                    color: AppColors.brandBlue,
                                    size: 32,
                                  ),
                                ),
                              ),
                              Opacity(
                                opacity: t.clamp(0.0, 1.0),
                                child: Image.network(
                                  logoUrl,
                                  fit: BoxFit.contain,
                                  gaplessPlayback: true,
                                  errorBuilder: (_, _, _) => Image.asset(
                                    'assets/images/gym_logo.png',
                                    fit: BoxFit.contain,
                                    gaplessPlayback: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
