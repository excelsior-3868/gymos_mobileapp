import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/branding_provider.dart';
import '../../providers/gym_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/workout_reminder_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/biometric_setup_sheet.dart';
import '../../widgets/ui_components.dart';
import '../change_password_screen.dart';
import '../sub_screens/billing_screen.dart';
import '../sub_screens/employee_of_the_month_screen.dart';
import '../sub_screens/feedback_screen.dart';
import '../sub_screens/freeze_request_screen.dart';
import '../sub_screens/membership_screen.dart';
import '../sub_screens/notifications_screen.dart';
import '../sub_screens/pass_screen.dart';
import '../sub_screens/personal_tracker_screen.dart';
import '../sub_screens/profile_screen.dart';
import '../sub_screens/referrals_screen.dart';

class MenuTab extends StatelessWidget {
  const MenuTab({super.key});

  Future<void> _confirmLogout(BuildContext context, String gymName) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: Text(
          auth.canLoginWithBiometrics
              ? 'You can sign back in with ${auth.biometricLabel} or your password.'
              : 'You will need your username and password to sign back in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Log out'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final gym = Provider.of<GymProvider>(context, listen: false);
      final auth = Provider.of<AuthProvider>(context, listen: false);
      gym.clearData();
      await auth.signOut();
    }
  }

  void _openProfile(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  Future<void> _pickWorkoutReminderTime(
    BuildContext context,
    GymProvider gym,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: gym.workoutReminderHour,
        minute: gym.workoutReminderMinute,
      ),
      helpText: 'Daily workout reminder time',
    );
    if (picked == null || !context.mounted) return;
    await gym.setWorkoutReminderTime(picked.hour, picked.minute);
    if (!context.mounted) return;
    final formatted =
        WorkoutReminderService.formatTime(picked.hour, picked.minute);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Daily workout reminder set for $formatted.'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
   Theme.of(context);
    Theme.of(context);
    final gym = Provider.of<GymProvider>(context);
    final brand = Provider.of<BrandingProvider>(context);
    final auth = Provider.of<AuthProvider>(context);
    final theme = Provider.of<ThemeProvider>(context);
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    if (gym.isLoadingMe && gym.me == null) {
      return const Scaffold(body: LoadingBlock());
    }

    if (gym.meError != null && gym.me == null) {
      return Scaffold(
        body: ErrorStateView(
          message: gym.meError,
          onRetry: () => gym.fetchMe(),
        ),
      );
    }

    final me = gym.me;
    if (me == null) return const Scaffold(body: LoadingBlock());

    final member = me.member;
    final due = double.tryParse(me.outstandingInvoices) ?? 0.0;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => gym.fetchMe(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            topPadding + 16,
            16,
            bottomPadding + 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ScreenTitle(
                title: 'More',
                subtitle: 'Quick access, settings & more',
              ),
              const SizedBox(height: 16),

              // Compact Profile Shortcut Card (tap avatar or card to open Profile)
              AppCard(
                onTap: () => _openProfile(context),
                child: Row(
                  children: [
                    AppAvatar(
                      name: member.fullName,
                      uri: member.photoUrl,
                      size: 54,
                      ring: true,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'ID ${member.registrationNumber} · View profile',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: AppColors.textFaint,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Main Menu Card
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    _buildRow(
                      icon: Icons.card_membership_outlined,
                      title: 'My membership',
                      subtitle: 'Plan, validity and history',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const MembershipScreen(),
                        ),
                      ),
                    ),
                    const AppDivider(),
                    _buildRow(
                      icon: Icons.credit_card_outlined,
                      title: 'Billing & payments',
                      subtitle: due > 0
                          ? '${AppFormat.money(due)} outstanding'
                          : 'Invoices and receipts',
                      right: due > 0
                          ? const AppBadge(text: 'Due', tone: BadgeTone.warning)
                          : null,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const BillingScreen(),
                        ),
                      ),
                    ),
                    const AppDivider(),
                    _buildRow(
                      icon: Icons.qr_code_2_rounded,
                      title: 'Gym pass',
                      subtitle: 'Show your QR code at the gate',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const PassScreen()),
                      ),
                    ),
                    const AppDivider(),
                    _buildRow(
                      icon: Icons.ac_unit,
                      title: 'Freeze plan',
                      subtitle: me.activeFreeze != null
                          ? 'Membership is currently frozen'
                          : 'Pause your membership temporarily',
                      right: me.activeFreeze != null
                          ? const AppBadge(text: 'Frozen', tone: BadgeTone.info)
                          : me.pendingFreezeCount > 0
                              ? const AppBadge(text: 'Pending', tone: BadgeTone.warning)
                              : null,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const FreezeRequestScreen(),
                        ),
                      ),
                    ),
                    const AppDivider(),
                    _buildRow(
                      icon: Icons.monitor_weight_outlined,
                      title: 'Personal tracker',
                      subtitle: 'Weight, BMI & body measurements',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PersonalTrackerScreen(),
                        ),
                      ),
                    ),
                    const AppDivider(),
                    _buildRow(
                      icon: Icons.emoji_events_outlined,
                      title: 'Employee of the Month',
                      subtitle: 'Current winner & award history',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const EmployeeOfTheMonthScreen(),
                        ),
                      ),
                    ),
                    const AppDivider(),
                    _buildRow(
                      icon: Icons.card_giftcard_outlined,
                      title: 'Refer & earn',
                      subtitle: 'Invite friends, earn rewards',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ReferralsScreen(),
                        ),
                      ),
                    ),
                    const AppDivider(),
                    _buildRow(
                      icon: Icons.notifications_none_outlined,
                      title: 'Notifications',
                      right: me.unreadNotifications > 0
                          ? AppBadge(
                              text: '${me.unreadNotifications} new',
                              tone: BadgeTone.info,
                            )
                          : null,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NotificationsScreen(),
                        ),
                      ),
                    ),
                    const AppDivider(),
                    _buildRow(
                      icon: Icons.rate_review_outlined,
                      title: 'Reviews & feedback',
                      subtitle: 'Rate FitMaxim, read reviews & share ideas',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const FeedbackScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Appearance & Settings Card
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              IconBubble(
                                name: theme.isDarkActive
                                    ? Icons.dark_mode_outlined
                                    : Icons.light_mode_outlined,
                                size: 38,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Appearance',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.text,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      theme.themeMode == ThemeMode.system
                                          ? 'Matches your device setting'
                                          : theme.themeMode == ThemeMode.dark
                                              ? 'Dark theme enabled'
                                              : 'Light theme enabled',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SegmentedPicker<ThemeMode>(
                            options: const [
                              (
                                value: ThemeMode.light,
                                label: 'Light',
                                icon: Icons.light_mode_outlined,
                              ),
                              (
                                value: ThemeMode.dark,
                                label: 'Dark',
                                icon: Icons.dark_mode_outlined,
                              ),
                              (
                                value: ThemeMode.system,
                                label: 'System',
                                icon: Icons.brightness_auto_outlined,
                              ),
                            ],
                            selected: theme.themeMode,
                            onSelected: (mode) => theme.setThemeMode(mode),
                          ),
                        ],
                      ),
                    ),
                    const AppDivider(),
                    _buildRow(
                      icon: Icons.alarm_outlined,
                      title: 'Daily workout reminder',
                      subtitle: !gym.hasWorkoutPlan
                          ? 'Available once a workout plan is assigned'
                          : me.activeFreeze != null
                              ? 'Paused while membership is frozen'
                              : gym.workoutReminderEnabled
                                  ? 'Workout days at ${WorkoutReminderService.formatTime(gym.workoutReminderHour, gym.workoutReminderMinute)} · Tap to change time'
                                  : 'Off · Remind me on my workout days',
                      hasChevron: false,
                      onTap: gym.hasWorkoutPlan && gym.workoutReminderEnabled
                          ? () => _pickWorkoutReminderTime(context, gym)
                          : null,
                      right: Switch.adaptive(
                        value: gym.hasWorkoutPlan && gym.workoutReminderEnabled,
                        activeTrackColor: AppColors.primary,
                        onChanged: !gym.hasWorkoutPlan
                            ? null
                            : (enabled) async {
                                HapticFeedback.selectionClick();
                                await gym.setWorkoutReminderEnabled(enabled);
                                if (!context.mounted) return;
                                final timeLabel =
                                    WorkoutReminderService.formatTime(
                                  gym.workoutReminderHour,
                                  gym.workoutReminderMinute,
                                );
                                ScaffoldMessenger.of(context)
                                  ..hideCurrentSnackBar()
                                  ..showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        enabled
                                            ? 'Daily workout reminders on ($timeLabel).'
                                            : 'Daily workout reminders turned off.',
                                      ),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                              },
                      ),
                    ),
                    const AppDivider(),
                    _buildRow(
                      icon: Icons.lock_outline,
                      title: 'Change password',
                      subtitle: 'Update your login password',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              const ChangePasswordScreen(isForced: false),
                        ),
                      ),
                    ),
                    const AppDivider(),
                    _buildRow(
                      icon: auth.biometricLabel.toLowerCase().contains('face')
                          ? Icons.face_rounded
                          : Icons.fingerprint_rounded,
                      title: '${auth.biometricLabel} login',
                      subtitle: auth.biometricAvailable
                          ? (auth.biometricEnabled
                                ? 'Enabled for quick sign-in'
                                : 'Use ${auth.biometricLabel} to sign in')
                          : auth.biometricSupported
                          ? 'Enroll fingerprint/Face ID in device settings first'
                          : 'Not available on this device',
                      hasChevron: false,
                      onTap: auth.biometricAvailable
                          ? null
                          : () async {
                              await auth.refreshBiometricStatus();
                              if (!context.mounted) return;
                              if (auth.biometricAvailable) {
                                await BiometricSetupSheet.show(
                                  context,
                                  username: member.registrationNumber,
                                  requirePassword: true,
                                );
                              } else {
                                await showDialog<void>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.md,
                                      ),
                                    ),
                                    title: Text(
                                      auth.biometricSupported
                                          ? 'Biometrics not set up'
                                          : 'Biometrics unavailable',
                                    ),
                                    content: Text(
                                      auth.biometricSupported
                                          ? 'No biometrics enrolled yet. Add a Fingerprint or Face ID in your device Settings first.'
                                          : 'Biometric authentication is not supported on this device.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(ctx),
                                        style: TextButton.styleFrom(
                                          foregroundColor: AppColors.primary,
                                        ),
                                        child: const Text('OK'),
                                      ),
                                    ],
                                  ),
                                );
                              }
                            },
                      right: Switch.adaptive(
                        value: auth.biometricAvailable && auth.biometricEnabled,
                        activeTrackColor: AppColors.primary,
                        onChanged: !auth.biometricAvailable
                            ? null
                            : (enabled) async {
                                HapticFeedback.selectionClick();
                                if (enabled) {
                                  await BiometricSetupSheet.show(
                                    context,
                                    username: member.registrationNumber,
                                    requirePassword: true,
                                  );
                                } else {
                                  await auth.disableBiometric();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '${auth.biometricLabel} login disabled.',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Logout Button
              AppButton(
                title: 'Log out',
                icon: Icons.logout_outlined,
                variant: ButtonVariant.danger,
                onPress: () => _confirmLogout(context, brand.gymName),
              ),
              const SizedBox(height: 16),
              Text(
                '${brand.gymName} Member · v1.0.0',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textFaint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? right,
    VoidCallback? onTap,
    bool hasChevron = true,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap != null
            ? () {
                HapticFeedback.selectionClick();
                onTap();
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              IconBubble(name: icon, size: 38),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (right != null) ...[right, const SizedBox(width: 8)],
              if (hasChevron && onTap != null)
                Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: AppColors.textFaint,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
