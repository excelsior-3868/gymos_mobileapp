import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/gym_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/engagement_widgets.dart';
import '../../widgets/ui_components.dart';
import '../sub_screens/billing_screen.dart';
import '../sub_screens/freeze_request_screen.dart';
import '../sub_screens/membership_screen.dart';
import '../sub_screens/notifications_screen.dart';
import '../sub_screens/referrals_screen.dart';

class HomeTab extends StatelessWidget {
  final VoidCallback onNavigateToTrain;
  final VoidCallback onNavigateToOffers;
  final VoidCallback onNavigateToProfile;
  final VoidCallback onNavigateToLeaderboard;

  const HomeTab({
    super.key,
    required this.onNavigateToTrain,
    required this.onNavigateToOffers,
    required this.onNavigateToProfile,
    required this.onNavigateToLeaderboard,
  });

  void _openFreeze(BuildContext context) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => const FreezeRequestScreen()));

  void _openNotifications(BuildContext context) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));

  Widget _buildRecentNotification(BuildContext context, GymProvider gym, NotificationItem n) {
    final t = notificationTypeStyle(n.type);
    final isNew = n.status == 'unread';
    return AppCard(
      padding: const EdgeInsets.all(12),
      backgroundColor: isNew ? AppColors.unreadBg : AppColors.surface,
      borderColor: isNew ? AppColors.unreadBorder : AppColors.border,
      onTap: () {
        if (isNew) {
          gym.markNotificationRead(n.id);
        }
        _openNotifications(context);
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBubble(name: t.icon, color: t.color, bg: t.bg, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        n.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    if (isNew)
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(left: 6),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.primary,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  n.message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppFormat.timeAgo(n.createdAt),
                  style: TextStyle(fontSize: 11, color: AppColors.textFaint),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLatestNotificationsSection(BuildContext context, GymProvider gym) {
    final latest = gym.notifications.take(3).toList();
    if (gym.isLoadingNotifications && latest.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Latest notifications',
          icon: Icons.notifications_none_rounded,
          action: 'View all',
          onAction: () => _openNotifications(context),
        ),
        const SizedBox(height: 12),
        if (latest.isEmpty)
          AppCard(
            onTap: () => _openNotifications(context),
            child: Row(
              children: [
                IconBubble(
                  name: Icons.notifications_off_outlined,
                  color: AppColors.textMuted,
                  bg: AppColors.surfaceAlt,
                  size: 38,
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "You're all caught up",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Your latest gym updates and reminders will appear here.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else
          for (int i = 0; i < latest.length; i++) ...[
            _buildRecentNotification(context, gym, latest[i]),
            if (i < latest.length - 1) const SizedBox(height: 8),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final gym = Provider.of<GymProvider>(context);

    if (gym.isLoadingMe && gym.me == null) {
      return const Scaffold(
        body: LoadingBlock(),
      );
    }

    if (gym.meError != null && gym.me == null) {
      return Scaffold(
        body: ErrorStateView(
          message: gym.meError,
          onRetry: () => gym.fetchAll(),
        ),
      );
    }

    final me = gym.me;
    if (me == null) {
      return const Scaffold(
        body: LoadingBlock(),
      );
    }

    final member = me.member;
    final membership = me.membership;
    final due = double.tryParse(me.outstandingInvoices) ?? 0.0;
    final dayKey = AppFormat.todayWeekday();
    final todayRoutine = gym.fitness?.workout?.routine?.days[dayKey];
    final activeServices = me.services.where((s) => s.status == 'active').toList();
    final today = AppFormat.todayKey();
    final visitedToday = gym.attendance?.visitDates.contains(today) ?? false;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => gym.fetchAll(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            MediaQuery.of(context).padding.top + 16,
            16,
            MediaQuery.of(context).padding.bottom + 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header: identity + notifications
              _buildHeader(context, member, me),
              const SizedBox(height: 14),

              // Membership Hero Banner
              _buildMembershipHero(
                context,
                membership,
                visitedToday,
                me.activeFreeze,
                streak: gym.attendance?.streak ?? 0,
                visitsThisMonth: gym.attendance?.thisMonth ?? 0,
              ),
              const SizedBox(height: 12),
              if (me.upcomingFreeze != null && me.activeFreeze == null) ...[
                UpcomingFreezeBanner(freeze: me.upcomingFreeze!, onTap: () => _openFreeze(context)),
                const SizedBox(height: 12),
              ],
              if (gym.memberOfTheMonth != null) ...[
                MemberOfTheMonthCard(
                  motm: gym.memberOfTheMonth!,
                  compact: true,
                ),
                const SizedBox(height: 12),
              ],
              if (gym.offers.isNotEmpty) ...[
                _OfferCarousel(
                  offers: gym.offers,
                  onTapOffer: onNavigateToOffers,
                ),
                const SizedBox(height: 12),
              ],

              // Quick Access Grid
              const SectionHeader(title: 'Quick access', icon: Icons.bolt_rounded),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildQuickTile(
                      icon: Icons.credit_card_outlined,
                      label: 'Billing',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const BillingScreen()),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildQuickTile(
                      icon: Icons.card_giftcard_outlined,
                      label: 'Refer & earn',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ReferralsScreen()),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildQuickTile(
                      icon: Icons.ac_unit,
                      label: 'Freeze Plan',
                      onTap: () => _openFreeze(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Outstanding Invoices Alert
              if (due > 0) ...[
                AppCard(
                  backgroundColor: AppColors.warningSoft,
                  borderColor: AppColors.warningBorder,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const BillingScreen()),
                    );
                  },
                  child: Row(
                    children: [
                      IconBubble(
                        name: Icons.receipt_long_outlined,
                        color: AppColors.warning,
                        bg: AppColors.warningSoftStrong,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${AppFormat.money(due)} outstanding',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                            Text(
                              'Tap to review your unpaid invoices.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: AppColors.warning),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Top 3 leaderboard
              _TopThreeLeaderboard(onShowAll: onNavigateToLeaderboard),

              // Today's Workout Section
              if (gym.fitness?.workout != null) ...[
              SectionHeader(
                title: "Today's workout",
                icon: Icons.fitness_center,
                action: 'Open plan',
                onAction: onNavigateToTrain,
              ),
              const SizedBox(height: 12),
              AppCard(
                onTap: onNavigateToTrain,
                child: gym.fitness?.workout != null
                    ? (todayRoutine != null && !todayRoutine.isRestDay && todayRoutine.exercises.isNotEmpty)
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const IconBubble(name: Icons.fitness_center),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          todayRoutine.label.isNotEmpty ? todayRoutine.label : gym.fitness!.workout!.name,
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.text,
                                          ),
                                        ),
                                        Text(
                                          '${todayRoutine.exercises.length} exercises · ${gym.fitness!.workout!.name}',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Divider(height: 1, color: AppColors.border),
                              const SizedBox(height: 4),
                              for (final e in todayRoutine.exercises.take(4).toList().asMap().entries)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 7),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 22,
                                        height: 22,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: AppColors.primarySoft,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Text(
                                          '${e.key + 1}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          e.value.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                            color: AppColors.text,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${e.value.sets} × ${e.value.reps}',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (todayRoutine.exercises.length > 4)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    '+${todayRoutine.exercises.length - 4} more exercises',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                            ],
                          )
                        : Row(
                            children: [
                              IconBubble(
                                name: Icons.coffee_outlined,
                                color: AppColors.success,
                                bg: AppColors.successSoft,
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Rest day',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.text,
                                      ),
                                    ),
                                    Text(
                                      'Recover well. Your next session is on the plan.',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                    : Row(
                        children: [
                          IconBubble(
                            name: Icons.assignment_outlined,
                            color: AppColors.textMuted,
                            bg: AppColors.surfaceAlt,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'No plan assigned yet',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.text,
                                  ),
                                ),
                                Text(
                                  'Ask your trainer to set up a workout plan for you.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 24),
              ],

              // Latest Notifications (top 3 + View all)
              _buildLatestNotificationsSection(context, gym),
              const SizedBox(height: 24),

              // Active Add-on Services
              if (activeServices.isNotEmpty) ...[
                const SectionHeader(title: 'Add-on services', icon: Icons.add_circle_outline),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: activeServices.map((s) {
                    return AppBadge(
                      text: '${s.name} · till ${AppFormat.formatDate(s.endDate)}',
                      tone: BadgeTone.info,
                      icon: Icons.check_circle_outline,
                    );
                  }).toList(),
                ),
                const SizedBox(height: 24),
              ],

            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, Member member, MeResponse me) {
    final unread = me.unreadNotifications;
    final displayName = member.fullName.trim();

    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            label: 'Open profile, ${member.fullName}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                onNavigateToProfile();
              },
              child: Row(
                children: [
                  AppAvatar(
                    name: member.fullName,
                    uri: member.photoUrl,
                    size: 52,
                    ring: true,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppFormat.greeting(),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textMuted,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                            letterSpacing: -0.4,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 6),
                        // Member ID chip: a quiet identity detail, not a second headline.
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.badge_outlined, size: 12, color: AppColors.primary),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  member.registrationNumber,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primary,
                                    letterSpacing: 0.4,
                                  ),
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
            ),
          ),
        ),
        const SizedBox(width: 12),
        Semantics(
          button: true,
          label: unread > 0 ? 'Notifications, $unread unread' : 'Notifications',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const NotificationsScreen()),
              );
            },
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primaryDeep.withValues(alpha: 0.08),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.notifications_none_rounded,
                    size: 24,
                    color: AppColors.text,
                  ),
                ),
                if (unread > 0)
                  Positioned(
                    top: -2,
                    right: -2,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.danger,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.bg, width: 2),
                      ),
                      child: Text(
                        unread > 9 ? '9+' : '$unread',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTodayCheckIn() {
    return Row(
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.success),
          child: const Icon(Icons.check, size: 14, color: Colors.white),
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(
            'Checked in at the gym today',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroStat({required IconData icon, required String value, required String label}) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 18, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white, height: 1.1),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Color(0xCCFFFFFF)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMembershipHero(
    BuildContext context,
    MembershipView? m,
    bool visitedToday,
    FreezeRequest? activeFreeze, {
    int streak = 0,
    int visitsThisMonth = 0,
  }) {
    if (m == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.primaryDark, AppColors.primary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'NO MEMBERSHIP',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 1,
                color: Color(0xBFFFFFFF),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Join a plan to get started',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Visit the front desk or browse the plans available.',
              style: TextStyle(fontSize: 13, color: Color(0xCCFFFFFF)),
            ),
            const SizedBox(height: 16),
            AppButton(
              title: 'View plans',
              variant: ButtonVariant.light,
              small: true,
              onPress: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const MembershipScreen()),
                );
              },
            ),
          ],
        ),
      );
    }

    final isFrozen = m.status == 'frozen';
    final isExpired = m.status == 'expired' || (m.daysLeft < 0 && !isFrozen);
    final isExpiring = !isExpired && !isFrozen && m.daysLeft <= 7;

    List<Color> gradientColors = isFrozen
        ? [const Color(0xFF0B4F6C), const Color(0xFF0E7490), const Color(0xFF22A6C8)]
        : isExpired
        ? [const Color(0xFF5B1A1A), const Color(0xFF8E2B2B), const Color(0xFFB53A3A)]
        : isExpiring
            ? [const Color(0xFF7A4A00), const Color(0xFFB26B00), const Color(0xFFD98A00)]
            : [AppColors.primaryDeep, AppColors.primaryDark, AppColors.primary];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const MembershipScreen()),
        );
      },
      child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.md),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.12),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.package.name.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                        color: Color(0xBFFFFFFF),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isFrozen
                          ? 'Membership Frozen'
                          : isExpired
                          ? 'Membership expired'
                          : m.daysLeft == 0
                              ? 'Expires today'
                              : '${m.daysLeft} day${m.daysLeft == 1 ? '' : 's'} left',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  isExpired ? 'Expired' : (isFrozen ? 'Frozen' : AppFormat.titleCase(m.status)),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          if (isFrozen) ...[
            const SizedBox(height: 4),
            Text(
              'Paused till ${AppFormat.formatDate(activeFreeze?.endDate)} · Expiry extended to ${AppFormat.formatDate(m.endDate)}',
              style: const TextStyle(fontSize: 12, color: Color(0xE6FFFFFF)),
            ),
          ],
          const SizedBox(height: 10),
          AppProgressBar(
            value: isExpired ? 1.0 : m.progress,
            color: Colors.white,
            track: Colors.white.withOpacity(0.25),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppFormat.formatDate(m.startDate),
                style: const TextStyle(fontSize: 12, color: Color(0xCCFFFFFF)),
              ),
              Text(
                '${isExpired ? "Ended" : "Valid till"} ${AppFormat.formatDate(m.endDate)}',
                style: const TextStyle(fontSize: 12, color: Color(0xCCFFFFFF)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.2)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildHeroStat(
                  icon: Icons.local_fire_department,
                  value: '$streak',
                  label: 'Day visit streak',
                ),
              ),
              Expanded(
                child: _buildHeroStat(
                  icon: Icons.calendar_month_outlined,
                  value: '$visitsThisMonth',
                  label: 'Visits this month',
                ),
              ),
            ],
          ),
          if (visitedToday) ...[
            const SizedBox(height: 12),
            _buildTodayCheckIn(),
          ],
          if (isExpired || isExpiring) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Tap to renew',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.chevron_right, size: 16, color: Colors.white.withValues(alpha: 0.85)),
              ],
            ),
          ],
        ],
      ),
      ),
    );
  }

  Widget _buildQuickTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconBubble(name: icon, size: 36),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
          ),
        ],
      ),
    );
  }

}

class _OfferCarousel extends StatefulWidget {
  final List<Offer> offers;
  final VoidCallback onTapOffer;

  const _OfferCarousel({
    required this.offers,
    required this.onTapOffer,
  });

  @override
  State<_OfferCarousel> createState() => _OfferCarouselState();
}

class _OfferCarouselState extends State<_OfferCarousel> {
  final ScrollController _scrollController = ScrollController();
  int _activeIndex = 0;
  double _lastStep = 1.0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _lastStep <= 0) return;
    final maxExtent = _scrollController.position.maxScrollExtent;
    final offset = _scrollController.offset.clamp(0.0, maxExtent);
    final idx = (maxExtent > 0 && offset >= maxExtent - 4)
        ? widget.offers.length - 1
        : (offset / _lastStep).round().clamp(0, widget.offers.length - 1);
    if (idx != _activeIndex) {
      setState(() => _activeIndex = idx);
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  Widget _buildOfferCard(Offer offer) {
    final badge = offer.daysLeft <= 1 ? 'Last day!' : '${offer.daysLeft}d left';
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTapOffer();
        },
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.flame, Color(0xFFF59F00)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Row(
            children: [
              const Icon(Icons.local_offer, color: Colors.white, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      offer.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tap to see details',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.95),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final offers = widget.offers;
    if (offers.length == 1) {
      return _buildOfferCard(offers.first);
    }

    const gap = 10.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = (constraints.maxWidth * 0.86).clamp(220.0, constraints.maxWidth);
        _lastStep = cardWidth + gap;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SingleChildScrollView(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              clipBehavior: Clip.none,
              child: Row(
                children: [
                  for (int i = 0; i < offers.length; i++) ...[
                    SizedBox(
                      width: cardWidth,
                      child: _buildOfferCard(offers[i]),
                    ),
                    if (i < offers.length - 1) const SizedBox(width: gap),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 0; i < offers.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _activeIndex ? 16 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _activeIndex
                          ? AppColors.flame
                          : AppColors.border,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Top three of the monthly leaderboard, shown under the Check-ins stats on Home.
class _TopThreeLeaderboard extends StatefulWidget {
  final VoidCallback onShowAll;
  const _TopThreeLeaderboard({required this.onShowAll});

  @override
  State<_TopThreeLeaderboard> createState() => _TopThreeLeaderboardState();
}

class _TopThreeLeaderboardState extends State<_TopThreeLeaderboard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final gym = context.read<GymProvider>();
      if (gym.leaderboard == null && !gym.isLoadingLeaderboard) {
        gym.fetchLeaderboard();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final gym = context.watch<GymProvider>();
    final lb = gym.leaderboard;
    final top = (lb?.entries ?? const <LeaderboardEntry>[]).take(3).toList();
    if (top.isEmpty) return const SizedBox.shrink();

    const medals = ['🥇', '🥈', '🥉'];
    // Short month ("Nov 2026") so the title fits beside "Show all".
    DateTime monthDate = DateTime.now();
    if (lb != null && lb.monthLabel.isNotEmpty) {
      try {
        monthDate = DateFormat('MMMM yyyy').parse(lb.monthLabel);
      } catch (_) {}
    }
    final monthName = DateFormat('MMM yyyy').format(monthDate);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Monthly leaderboard · $monthName',
          icon: Icons.leaderboard_outlined,
          action: 'Show all',
          onAction: widget.onShowAll,
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: EdgeInsets.zero,
          onTap: widget.onShowAll,
          child: Column(
            children: [
              for (var i = 0; i < top.length; i++)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: top[i].isCurrentMember
                        ? AppColors.primarySoft.withValues(alpha: 0.45)
                        : null,
                    border: i > 0
                        ? Border(top: BorderSide(color: AppColors.border, width: 0.8))
                        : null,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 30,
                        child: Text(
                          i < medals.length ? medals[i] : '#${top[i].rank}',
                          style: const TextStyle(fontSize: 18),
                        ),
                      ),
                      AppAvatar(name: top[i].fullName, uri: top[i].photoUrl, size: 36),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              top[i].isCurrentMember ? '${top[i].fullName} (You)' : top[i].fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                            if (top[i].streak > 0)
                              Text(
                                '🔥 ${top[i].streak} day streak',
                                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                              ),
                          ],
                        ),
                      ),
                      AppBadge(
                        text: '${top[i].visits} visits',
                        tone: i == 0 ? BadgeTone.warning : BadgeTone.info,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
