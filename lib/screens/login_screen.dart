import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/branding_provider.dart';
import '../providers/gym_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ui_components.dart';

class LoginScreen extends StatefulWidget {
  /// Optional animation (0.0 → 1.0) driven by [AuthGate] during the Splash → Login
  /// handoff. When null, the screen renders immediately in its settled state.
  final Animation<double>? entranceAnimation;

  /// Optional key attached to the 64×64 logo badge so [AuthGate] can measure its
  /// exact resting rect for the continuous Splash → Login logo morph.
  final GlobalKey? logoSlotKey;

  /// Hides the static logo badge (while preserving its exact layout) while the
  /// flying logo morph is in transit.
  final bool hideLogoSlot;

  const LoginScreen({
    super.key,
    this.entranceAnimation,
    this.logoSlotKey,
    this.hideLogoSlot = false,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _isBiometricLoading = false;
  bool _biometricRefreshed = false;
  String? _error;

  @override
  void initState() {
    super.initState();

    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.savedRegistrationNumber != null && _usernameController.text.isEmpty) {
      _usernameController.text = auth.savedRegistrationNumber!;
    }
    final notice = auth.consumeAuthNotice();
    if (notice != null && notice.isNotEmpty) {
      _error = notice;
    }

    final anim = widget.entranceAnimation;
    if (anim != null && anim.status != AnimationStatus.completed) {
      anim.addStatusListener(_onEntranceStatusChanged);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refreshBiometricsOnce());
    }
  }

  @override
  void didUpdateWidget(covariant LoginScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entranceAnimation != widget.entranceAnimation) {
      oldWidget.entranceAnimation?.removeStatusListener(_onEntranceStatusChanged);
      final next = widget.entranceAnimation;
      if (next != null && next.status != AnimationStatus.completed) {
        next.addStatusListener(_onEntranceStatusChanged);
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) => _refreshBiometricsOnce());
      }
    }
  }

  void _onEntranceStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _refreshBiometricsOnce();
    }
  }

  Future<void> _refreshBiometricsOnce() async {
    if (!mounted || _biometricRefreshed) return;
    _biometricRefreshed = true;
    await Provider.of<AuthProvider>(context, listen: false).refreshBiometricStatus();
  }

  @override
  void dispose() {
    widget.entranceAnimation?.removeStatusListener(_onEntranceStatusChanged);
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleBiometricLogin() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _isBiometricLoading = true;
      _error = null;
    });

    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final gym = Provider.of<GymProvider>(context, listen: false);
      final ok = await auth.loginWithBiometrics(
        beforeNotify: () => gym.prefetchHome(),
      );
      if (ok) {
        HapticFeedback.heavyImpact();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isBiometricLoading = false);
      }
    }
  }

  Future<void> _handleLogin() async {
    final username = _usernameController.text.trim();
    final password = _passwordController.text.trim();

    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = 'Please enter your username and password.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final gym = Provider.of<GymProvider>(context, listen: false);
      await auth.login(
        registrationNumber: username,
        password: password,
        beforeNotify: () => gym.prefetchHome(),
      );
      HapticFeedback.heavyImpact();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Widget _buildEntranceSection({
    required Animation<double> anim,
    required Interval interval,
    required double slideY,
    required Widget child,
  }) {
    if (anim == kAlwaysCompleteAnimation) return child;
    return AnimatedBuilder(
      animation: anim,
      child: child,
      builder: (_, child) {
        final t = interval.transform(anim.value);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, slideY * (1.0 - t)),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final brand = Provider.of<BrandingProvider>(context);
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final entrance = widget.entranceAnimation ?? kAlwaysCompleteAnimation;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.bg,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SingleChildScrollView(
          child: Column(
            children: [
              // Hero Header — background glides in independently so the logo slot
              // stays anchored at its exact final rect for the Splash → Login morph.
              Stack(
                children: [
                  Positioned.fill(
                    child: _buildEntranceSection(
                      anim: entrance,
                      interval: const Interval(0.14, 0.66, curve: Curves.easeOutCubic),
                      slideY: -56.0,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [AppColors.primaryDeep, AppColors.primaryDark, AppColors.primary],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.only(
                            bottomLeft: Radius.circular(AppRadius.xl),
                            bottomRight: Radius.circular(AppRadius.xl),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.only(
                      top: topPadding + 28,
                      bottom: 44,
                      left: 24,
                      right: 24,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Opacity(
                          opacity: widget.hideLogoSlot ? 0.0 : 1.0,
                          child: _buildLogoBadge(brand.logoUrl),
                        ),
                        const SizedBox(height: 18),
                        _buildEntranceSection(
                          anim: entrance,
                          interval: const Interval(0.36, 0.76, curve: Curves.easeOutCubic),
                          slideY: 22.0,
                          child: Column(
                            children: [
                              Text(
                                brand.gymName,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: 'Outfit',
                                  fontSize: 32,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Your membership, workouts and gym\nlife — all in one place.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  height: 1.45,
                                  color: Color(0xCCFFFFFF),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // Form Sheet
              Padding(
                padding: EdgeInsets.fromLTRB(24, 32, 24, bottomPadding + 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildEntranceSection(
                      anim: entrance,
                      interval: const Interval(0.44, 0.82, curve: Curves.easeOutCubic),
                      slideY: 26.0,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Welcome back',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                ),
                              ),
                              SizedBox(width: 8),
                              Icon(
                                Icons.waving_hand_rounded,
                                size: 26,
                                color: AppColors.primary,
                              ),
                            ],
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Log in with your username and password.',
                            style: TextStyle(fontSize: 14, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Username & Password Fields
                    _buildEntranceSection(
                      anim: entrance,
                      interval: const Interval(0.52, 0.90, curve: Curves.easeOutCubic),
                      slideY: 30.0,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Username Field
                          Container(
                            height: 54,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              border: Border.all(color: AppColors.border, width: 1.5),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.badge_outlined, size: 20, color: AppColors.textFaint),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _usernameController,
                                    textCapitalization: TextCapitalization.characters,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.text,
                                      letterSpacing: 1.0,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'Username',
                                      hintStyle: TextStyle(
                                        color: AppColors.textFaint,
                                        fontWeight: FontWeight.w400,
                                        letterSpacing: 0,
                                      ),
                                      border: InputBorder.none,
                                      isDense: true,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Password Field
                          Container(
                            height: 54,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              border: Border.all(color: AppColors.border, width: 1.5),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.lock_outline, size: 20, color: AppColors.textFaint),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _passwordController,
                                    obscureText: _obscurePassword,
                                    style: TextStyle(
                                      fontSize: 16,
                                      color: AppColors.text,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'Password',
                                      hintStyle: TextStyle(
                                        color: AppColors.textFaint,
                                        fontWeight: FontWeight.w400,
                                      ),
                                      border: InputBorder.none,
                                      isDense: true,
                                    ),
                                    onSubmitted: (_) => _handleLogin(),
                                  ),
                                ),
                                IconButton(
                                  icon: Icon(
                                    _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                    size: 20,
                                    color: AppColors.textMuted,
                                  ),
                                  onPressed: () {
                                    setState(() => _obscurePassword = !_obscurePassword);
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      _buildErrorBanner(_error!),
                    ],

                    const SizedBox(height: 24),
                    _buildEntranceSection(
                      anim: entrance,
                      interval: const Interval(0.60, 1.0, curve: Curves.easeOutCubic),
                      slideY: 32.0,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppButton(
                            title: 'Log In',
                            loading: _isLoading,
                            onPress: _handleLogin,
                          ),

                          AnimatedSize(
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                            child: Builder(
                              builder: (ctx) {
                                final auth = Provider.of<AuthProvider>(ctx);
                                if (!auth.canLoginWithBiometrics) return const SizedBox.shrink();
                                final isFace = auth.biometricLabel.toLowerCase().contains('face');
                                return Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: OutlinedButton.icon(
                                    onPressed: (_isLoading || _isBiometricLoading) ? null : _handleBiometricLogin,
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size.fromHeight(52),
                                      foregroundColor: AppColors.primary,
                                      side: BorderSide(color: AppColors.primary, width: 1.5),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(AppRadius.md),
                                      ),
                                      backgroundColor: AppColors.primarySoft.withValues(alpha: 0.45),
                                    ),
                                    icon: _isBiometricLoading
                                        ? SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: AppColors.primary,
                                            ),
                                          )
                                        : Icon(
                                            isFace ? Icons.face_rounded : Icons.fingerprint_rounded,
                                            size: 22,
                                          ),
                                    label: Text(
                                      'Log in with ${auth.biometricLabel}',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),

                          const SizedBox(height: 24),
                          Text(
                            'Forgot your password? Visit the front desk to reset it.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAssetLogo() {
    return Image.asset(
      'assets/images/gym_logo.png',
      fit: BoxFit.contain,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => Icon(
        Icons.fitness_center,
        color: AppColors.primary,
        size: 32,
      ),
    );
  }

  Widget _buildLogoBadge(String? logoUrl) {
    return Container(
      key: widget.logoSlotKey,
      width: 64,
      height: 64,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: logoUrl != null
          ? Image.network(
              logoUrl,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => _buildAssetLogo(),
            )
          : _buildAssetLogo(),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18, color: AppColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
