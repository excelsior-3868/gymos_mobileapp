import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/gym_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/engagement_widgets.dart';
import '../../widgets/ui_components.dart';

class EmployeeOfTheMonthScreen extends StatelessWidget {
  const EmployeeOfTheMonthScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final gym = Provider.of<GymProvider>(context);
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    final motm = gym.latestMemberOfTheMonth;
    final awardNotifications =
        gym.notifications.where((n) => n.type == 'award').toList();

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => Future.wait([
          gym.fetchNoticeboard(),
          gym.fetchNotifications(),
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
              if (gym.isLoadingNoticeboard &&
                  motm == null &&
                  awardNotifications.isEmpty)
                const LoadingBlock()
              else if (motm == null && awardNotifications.isEmpty)
                const AppCard(
                  child: EmptyStateView(
                    icon: Icons.emoji_events_outlined,
                    title: 'No announcements yet',
                    message:
                        'Monthly award winners and past history will appear here.',
                  ),
                )
              else ...[
                if (motm != null) ...[
                  MemberOfTheMonthCard(motm: motm),
                  const SizedBox(height: 18),
                ],
                if (awardNotifications.isNotEmpty) ...[
                  const SectionHeader(
                    title: 'History',
                    icon: Icons.history_rounded,
                  ),
                  const SizedBox(height: 10),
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
}
