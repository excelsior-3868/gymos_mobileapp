import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/gym_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/ui_components.dart';

class ActivityTab extends StatefulWidget {
  const ActivityTab({super.key});

  @override
  State<ActivityTab> createState() => _ActivityTabState();
}

class _ActivityTabState extends State<ActivityTab> {
  String _subTab = 'checkins';
  late DateTime _displayedMonth;
  late DateTime _currentMonth;

  @override
  void initState() {
    super.initState();
    final today = DateTime.parse('${AppFormat.todayKey()}T00:00:00Z');
    _currentMonth = DateTime.utc(today.year, today.month, 1);
    _displayedMonth = _currentMonth;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<GymProvider>().fetchLeaderboard();
    });
  }

  bool get _canGoNext =>
      _displayedMonth.year < _currentMonth.year ||
      (_displayedMonth.year == _currentMonth.year && _displayedMonth.month < _currentMonth.month);

  void _changeMonth(int delta) {
    HapticFeedback.selectionClick();
    setState(() {
      _displayedMonth = DateTime.utc(_displayedMonth.year, _displayedMonth.month + delta, 1);
    });
  }

  Widget _buildCalendarCard(Set<String> visitSet, String todayKey) {
    final year = _displayedMonth.year;
    final month = _displayedMonth.month;
    final daysInMonth = DateTime.utc(year, month + 1, 0).day;
    // Sunday = 0, Monday = 1, ..., Saturday = 6
    final leadingBlanks = DateTime.utc(year, month, 1).weekday % 7;
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;

    final monthPrefix = '$year-${month.toString().padLeft(2, '0')}-';
    final visitsInMonth = visitSet.where((d) => d.startsWith(monthPrefix)).length;
    final monthTitle = DateFormat('MMMM yyyy').format(_displayedMonth);
    const weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Month Header + Navigation
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      monthTitle,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$visitsInMonth visit${visitsInMonth == 1 ? '' : 's'} logged',
                      style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              _monthNavButton(
                icon: Icons.chevron_left_rounded,
                onTap: () => _changeMonth(-1),
              ),
              const SizedBox(width: 6),
              _monthNavButton(
                icon: Icons.chevron_right_rounded,
                onTap: _canGoNext ? () => _changeMonth(1) : null,
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Weekday Labels
          Row(
            children: weekdays
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textFaint,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),

          // Calendar Weeks
          for (int row = 0; row < totalCells ~/ 7; row++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: List.generate(7, (col) {
                  final cellIndex = row * 7 + col;
                  final dayNum = cellIndex - leadingBlanks + 1;
                  if (dayNum < 1 || dayNum > daysInMonth) {
                    return const Expanded(child: SizedBox(height: 36));
                  }

                  final dateKey = '$monthPrefix${dayNum.toString().padLeft(2, '0')}';
                  final visited = visitSet.contains(dateKey);
                  final isToday = dateKey == todayKey;
                  final isFuture = dateKey.compareTo(todayKey) > 0;

                  return Expanded(
                    child: Center(
                      child: Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: visited
                              ? AppColors.primary
                              : isToday
                                  ? AppColors.primarySoft
                                  : Colors.transparent,
                          border: isToday
                              ? Border.all(
                                  color: visited ? AppColors.accent : AppColors.primary,
                                  width: 1.8,
                                )
                              : null,
                        ),
                        child: Text(
                          '$dayNum',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: visited || isToday ? FontWeight.w700 : FontWeight.w500,
                            color: visited
                                ? Colors.white
                                : isToday
                                    ? AppColors.primary
                                    : isFuture
                                        ? AppColors.textFaint
                                        : AppColors.text,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),

          const SizedBox(height: 12),
          Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 10),

          // Legend
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Visited',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
              const SizedBox(width: 16),
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.primary, width: 1.5),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Today',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _monthNavButton({required IconData icon, VoidCallback? onTap}) {
    final disabled = onTap == null;
    return Material(
      color: AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: onTap,
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(
            icon,
            size: 20,
            color: disabled ? AppColors.textFaint : AppColors.text,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final gym = Provider.of<GymProvider>(context);
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    if (gym.isLoadingAttendance && gym.attendance == null) {
      return const Scaffold(body: LoadingBlock());
    }

    if (gym.attendanceError != null && gym.attendance == null) {
      return Scaffold(
        body: ErrorStateView(
          message: gym.attendanceError,
          onRetry: () => gym.fetchAttendance(),
        ),
      );
    }

    final attendance = gym.attendance;
    final visitSet = (attendance?.visitDates ?? []).toSet();
    final todayKey = AppFormat.todayKey();

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => Future.wait([
          gym.fetchAttendance(),
          gym.fetchLeaderboard(),
        ]),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, topPadding + 16, 16, bottomPadding + 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ScreenTitle(title: 'Check-ins', subtitle: 'Your gym visits, badges & leaderboard'),
              const SizedBox(height: 14),

              SegmentedPicker<String>(
                options: const [
                  (value: 'checkins', label: 'Calendar & logs', icon: Icons.calendar_month_outlined),
                  (value: 'badges', label: 'Badges & Rank', icon: Icons.emoji_events_outlined),
                ],
                selected: _subTab,
                onSelected: (v) => setState(() => _subTab = v),
              ),
              const SizedBox(height: 16),

              if (_subTab == 'badges')
                _buildBadgesAndLeaderboard(gym, attendance)
              else ...[
                // Stat Tiles
                Row(
                  children: [
                    StatTile(
                      icon: Icons.local_fire_department,
                      label: 'Day visit streak',
                      value: '${attendance?.streak ?? 0}',
                      tint: AppColors.flame,
                      bg: AppColors.flameSoft,
                    ),
                    const SizedBox(width: 10),
                    StatTile(
                      icon: Icons.calendar_month_outlined,
                      label: 'Visits this month',
                      value: '${attendance?.thisMonth ?? 0}',
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Monthly Visit Calendar Card
                _buildCalendarCard(visitSet, todayKey),
                const SizedBox(height: 24),

                // Recent Visits
                const Text(
                  'Recent visits',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),

                if (attendance == null || attendance.recent.isEmpty)
                  const AppCard(
                    child: EmptyStateView(
                      icon: Icons.directions_walk_outlined,
                      title: 'No visits yet',
                      message: 'Your check-ins at the gym gate will show up here.',
                    ),
                  )
                else
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: attendance.recent.asMap().entries.map((entry) {
                        final i = entry.key;
                        final r = entry.value;
                        final isDenied = r.status == 'denied';

                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            border: i > 0
                                ? Border(top: BorderSide(color: AppColors.border, width: 0.8))
                                : null,
                          ),
                          child: Row(
                            children: [
                              IconBubble(
                                name: isDenied ? Icons.cancel_outlined : Icons.login_outlined,
                                color: isDenied ? AppColors.danger : AppColors.primary,
                                bg: isDenied ? AppColors.dangerSoft : AppColors.primarySoft,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AppFormat.formatDayLabel(r.checkInTime),
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.text,
                                      ),
                                    ),
                                    Text(
                                      '${AppFormat.formatTime(r.checkInTime)}${r.checkOutTime != null ? " – ${AppFormat.formatTime(r.checkOutTime)}" : ""}${r.method != null ? " · ${AppFormat.titleCase(r.method)}" : ""}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                    if (r.reason != null && r.reason!.isNotEmpty)
                                      Text(
                                        r.reason!,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.danger,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (isDenied)
                                const AppBadge(text: 'Denied', tone: BadgeTone.danger),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Counts renewals where a membership started within 7 days after the
  /// previous one ended (or overlapped it).
  int _timelyRenewals(List<MembershipView> history) {
    final items = history
        .map((m) => (start: DateTime.tryParse(m.startDate), end: DateTime.tryParse(m.endDate)))
        .where((m) => m.start != null && m.end != null)
        .toList()
      ..sort((a, b) => a.start!.compareTo(b.start!));
    var count = 0;
    for (var i = 1; i < items.length; i++) {
      final gap = items[i].start!.difference(items[i - 1].end!).inDays;
      if (gap <= 7) count++;
    }
    return count;
  }

  Widget _buildBadgesAndLeaderboard(GymProvider gym, AttendanceResponse? attendance) {
    final streak = attendance?.streak ?? 0;
    final thisMonth = attendance?.thisMonth ?? 0;
    final total = attendance?.totalLast120Days ?? 0;
    final timelyRenewals = _timelyRenewals(gym.membershipHistory);

    final badges = <({
      String title,
      String subtitle,
      IconData icon,
      Color color,
      Color bg,
      int current,
      int target,
    })>[
      (
        title: '7-Day Streak',
        subtitle: '7 consecutive days',
        icon: Icons.local_fire_department_rounded,
        color: const Color(0xFFE8590C),
        bg: const Color(0xFFFFEDE0),
        current: streak,
        target: 7,
      ),
      (
        title: 'Monthly 15',
        subtitle: '15 visits in a month',
        icon: Icons.event_available_rounded,
        color: const Color(0xFF0CA678),
        bg: const Color(0xFFD3F9D8),
        current: thisMonth,
        target: 15,
      ),
      (
        title: '25 Visits',
        subtitle: '25 check-ins logged',
        icon: Icons.fitness_center_rounded,
        color: const Color(0xFF1971C2),
        bg: const Color(0xFFD0EBFF),
        current: total,
        target: 25,
      ),
      (
        title: 'Timely Renew',
        subtitle: 'Renewed within 7 days of expiry',
        icon: Icons.autorenew_rounded,
        color: const Color(0xFF7048E8),
        bg: const Color(0xFFE5DBFF),
        current: timelyRenewals > 1 ? 1 : timelyRenewals,
        target: 1,
      ),
    ];

    final unlockedCount = badges.where((b) => b.current >= b.target).length;
    final lb = gym.leaderboard;
    final monthName = (lb != null && lb.monthLabel.isNotEmpty)
        ? lb.monthLabel
        : DateFormat('MMMM yyyy').format(_currentMonth);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Milestone badges ($unlockedCount/${badges.length})',
          icon: Icons.workspace_premium_outlined,
        ),
        const SizedBox(height: 12),

        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: badges.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.18,
          ),
          itemBuilder: (_, idx) {
            final b = badges[idx];
            final unlocked = b.current >= b.target;
            final progress = (b.current / b.target).clamp(0.0, 1.0);
            return AppCard(
              padding: const EdgeInsets.all(12),
              borderColor: unlocked ? b.color.withValues(alpha: 0.55) : AppColors.border,
              borderWidth: unlocked ? 1.5 : 1.0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: unlocked ? b.bg : AppColors.surfaceAlt,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          b.icon,
                          size: 20,
                          color: unlocked ? b.color : AppColors.textFaint,
                        ),
                      ),
                      if (unlocked)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.successSoft,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            'Unlocked',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.success,
                            ),
                          ),
                        )
                      else
                        Text(
                          '${b.current}/${b.target}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    b.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: unlocked ? AppColors.text : AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    b.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: AppColors.textFaint),
                  ),
                  const SizedBox(height: 8),
                  AppProgressBar(
                    value: progress,
                    color: unlocked ? b.color : AppColors.primary,
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 24),

        SectionHeader(
          title: 'Monthly leaderboard · $monthName',
          icon: Icons.leaderboard_outlined,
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
                          style: TextStyle(fontSize: 12, color: AppColors.textMuted),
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
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      lb?.myRank != null
                          ? 'Your rank: #${lb!.myRank}'
                          : 'Your visits this month',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                    Text(
                      '${lb != null && lb.myVisits > 0 ? lb.myVisits : thisMonth} visits · $streak day streak',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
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
              children: lb.entries.asMap().entries.map((entry) {
                final i = entry.key;
                final row = entry.value;
                final medal = row.rank == 1
                    ? '🥇'
                    : row.rank == 2
                        ? '🥈'
                        : row.rank == 3
                            ? '🥉'
                            : '#${row.rank}';

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: row.isCurrentMember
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
                          medal,
                          style: TextStyle(
                            fontSize: row.rank <= 3 ? 18 : 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                      AppAvatar(name: row.fullName, uri: row.photoUrl, size: 36),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row.isCurrentMember ? '${row.fullName} (You)' : row.fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                            if (row.streak > 0)
                              Text(
                                '🔥 ${row.streak} day streak',
                                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                              ),
                          ],
                        ),
                      ),
                      AppBadge(
                        text: '${row.visits} visits',
                        tone: row.rank == 1 ? BadgeTone.warning : BadgeTone.info,
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          )
        else
          const AppCard(
            child: EmptyStateView(
              icon: Icons.leaderboard_outlined,
              title: 'Leaderboard updating',
              message: 'Check in regularly & renew on time to climb the monthly rankings for Member of the Month!',
            ),
          ),
      ],
    );
  }
}
