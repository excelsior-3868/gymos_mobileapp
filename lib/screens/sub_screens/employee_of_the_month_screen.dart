import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../providers/gym_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/engagement_widgets.dart';
import '../../widgets/ui_components.dart';

class EmployeeOfTheMonthScreen extends StatefulWidget {
  const EmployeeOfTheMonthScreen({super.key});

  @override
  State<EmployeeOfTheMonthScreen> createState() =>
      _EmployeeOfTheMonthScreenState();
}

class _EmployeeOfTheMonthScreenState extends State<EmployeeOfTheMonthScreen> {
  String _tab = 'race';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final gym = context.read<GymProvider>();
      gym.fetchLeaderboard();
      if (gym.attendance == null) gym.fetchAttendance();
    });
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final gym = Provider.of<GymProvider>(context);
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    final motm = gym.latestMemberOfTheMonth;
    final awardNotifications = gym.notifications
        .where((n) => n.type == 'award')
        .toList();

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => Future.wait([
          gym.fetchNoticeboard(),
          gym.fetchNotifications(),
          gym.fetchLeaderboard(),
        ]),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            topPadding + 8,
            16,
            bottomPadding + 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppHeader(
                title: 'Employee of the Month',
                onBack: () => Navigator.pop(context),
              ),
              const SizedBox(height: 16),
              SegmentedPicker<String>(
                options: const [
                  (
                    value: 'race',
                    label: 'Monthly Race',
                    icon: Icons.leaderboard_outlined,
                  ),
                  (
                    value: 'history',
                    label: 'History',
                    icon: Icons.history_rounded,
                  ),
                ],
                selected: _tab,
                onSelected: (v) => setState(() => _tab = v),
              ),
              const SizedBox(height: 16),
              if (_tab == 'race')
                _buildBadgesAndLeaderboard(gym)
              else ...[
                if (motm != null) ...[
                  MemberOfTheMonthCard(motm: motm),
                  const SizedBox(height: 18),
                ],
                if (gym.isLoadingNoticeboard &&
                    motm == null &&
                    awardNotifications.isEmpty)
                  const LoadingBlock()
                else if (motm == null && awardNotifications.isEmpty)
                  const AppCard(
                    child: EmptyStateView(
                      icon: Icons.history_rounded,
                      title: 'No history yet',
                      message: 'Past award winners will appear here.',
                    ),
                  )
                else ...[
                  if (awardNotifications.isNotEmpty) ...[
                    const SectionHeader(
                      title: 'Past winners',
                      icon: Icons.history_rounded,
                    ),
                    const SizedBox(height: 10),
                  ],
                  for (final n in awardNotifications) ...[
                    AppCard(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          IconBubble(
                            name: Icons.emoji_events_outlined,
                            color: kGold,
                            bg: kGoldSoft,
                            size: 40,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  n.title,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.text,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  n.message,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  AppFormat.timeAgo(n.createdAt),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textFaint,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBadgesAndLeaderboard(GymProvider gym) {
    final attendance = gym.attendance;
    final streak = attendance?.streak ?? 0;
    final thisMonth = attendance?.thisMonth ?? 0;
    final lb = gym.leaderboard;
    // Short month ("Dec 2026") to match the Home leaderboard header.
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
          title: 'Leaderboard · $monthName',
          icon: Icons.leaderboard_outlined,
          titleTrailing: const LeaderboardInfoButton(),
        ),
        const SizedBox(height: 12),

        // Opt-in toggle + Member of the Month motivation card
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const IconBubble(
                    name: Icons.emoji_events_outlined,
                    color: Color(0xFFB7791F),
                    bg: Color(0xFFFFF4D6),
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Member of the Month Race',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                        Text(
                          gym.leaderboardOptIn
                              ? 'Your visits are visible on the gym leaderboard'
                              : 'Hidden from public leaderboard',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: gym.leaderboardOptIn,
                    activeTrackColor: AppColors.primary,
                    onChanged: (v) {
                      HapticFeedback.selectionClick();
                      gym.setLeaderboardOptIn(v);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      lb?.myRank != null
                          ? 'Your rank'
                          : 'Your visits this month',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                    Flexible(
                      child: Text(
                        lb?.myRank != null
                            ? '#${lb!.myRank} · ${lb.myScore} pts · ${visitsLabel(lb.myVisits)}'
                            : '${visitsLabel(lb != null && lb.myVisits > 0 ? lb.myVisits : thisMonth)} · $streak day streak',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (gym.isLoadingLeaderboard && lb == null)
          const LoadingBlock()
        else if (lb != null && lb.entries.isNotEmpty)
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < lb.entries.length; i++)
                  LeaderboardRow(entry: lb.entries[i], showDivider: i > 0),
              ],
            ),
          )
        else
          const AppCard(
            child: EmptyStateView(
              icon: Icons.leaderboard_outlined,
              title: 'Leaderboard updating',
              message:
                  'Check in regularly & renew on time to climb the monthly rankings for Member of the Month!',
            ),
          ),
      ],
    );
  }
}
