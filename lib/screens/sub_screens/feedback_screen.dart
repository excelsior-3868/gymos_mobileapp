import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/gym_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/ui_components.dart';

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  String _tab = 'reviews'; // 'reviews' | 'feedback' | 'history'

  // Review form state
  int _reviewRating = 5;
  String _reviewAspect = 'overall';
  final _reviewCommentCtrl = TextEditingController();
  bool _submittingReview = false;
  String? _reviewError;

  // Suggestion / feedback form state
  String _category = 'suggestion';
  final _subjectCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  bool _submittingFeedback = false;
  String? _feedbackError;

  static const _reviewAspects = <({String key, String label, IconData icon})>[
    (key: 'overall', label: 'Gym Overall', icon: Icons.star_border_rounded),
    (key: 'trainers', label: 'Trainers', icon: Icons.sports_gymnastics_rounded),
    (key: 'equipment', label: 'Equipment', icon: Icons.fitness_center_rounded),
    (key: 'vibe', label: 'Vibe & Hygiene', icon: Icons.auto_awesome_outlined),
  ];

  static const _categories = <({String key, String label, IconData icon})>[
    (key: 'suggestion', label: 'Suggestion', icon: Icons.lightbulb_outline_rounded),
    (key: 'equipment', label: 'Equipment', icon: Icons.fitness_center_rounded),
    (key: 'trainer', label: 'Trainer / Plan', icon: Icons.sports_gymnastics_rounded),
    (key: 'cleanliness', label: 'Facility & Hygiene', icon: Icons.cleaning_services_outlined),
    (key: 'other', label: 'General', icon: Icons.chat_bubble_outline_rounded),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final gym = context.read<GymProvider>();
      gym.fetchReviews();
      gym.fetchFeedback();
    });
  }

  @override
  void dispose() {
    _reviewCommentCtrl.dispose();
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  String _ratingWord(int stars) {
    switch (stars) {
      case 1:
        return 'Needs improvement';
      case 2:
        return 'Fair';
      case 3:
        return 'Good';
      case 4:
        return 'Great experience';
      default:
        return 'Loved it!';
    }
  }

  String _aspectLabel(String key) {
    for (final a in _reviewAspects) {
      if (a.key == key) return a.label;
    }
    return AppFormat.titleCase(key);
  }

  Future<void> _submitReview() async {
    final comment = _reviewCommentCtrl.text.trim();
    if (comment.length < 6) {
      setState(() => _reviewError = 'Please write a short review about your experience.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _submittingReview = true;
      _reviewError = null;
    });

    try {
      await context.read<GymProvider>().submitReview(
            rating: _reviewRating,
            aspect: _reviewAspect,
            comment: comment,
          );
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      _reviewCommentCtrl.clear();
      setState(() => _reviewRating = 5);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thanks for reviewing FitMaxim!')),
      );
    } catch (e) {
      if (mounted) setState(() => _reviewError = e.toString());
    } finally {
      if (mounted) setState(() => _submittingReview = false);
    }
  }

  Future<void> _submitFeedback() async {
    final subject = _subjectCtrl.text.trim();
    final message = _messageCtrl.text.trim();
    if (subject.isEmpty) {
      setState(() => _feedbackError = 'Please enter a short subject.');
      return;
    }
    if (message.length < 8) {
      setState(() => _feedbackError = 'Please describe your suggestion or feedback in a few words.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _submittingFeedback = true;
      _feedbackError = null;
    });

    try {
      await context.read<GymProvider>().submitFeedback(
            category: _category,
            subject: subject,
            message: message,
          );
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      _subjectCtrl.clear();
      _messageCtrl.clear();
      setState(() => _tab = 'history');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thank you! Your feedback has been sent to management.')),
      );
    } catch (e) {
      if (mounted) setState(() => _feedbackError = e.toString());
    } finally {
      if (mounted) setState(() => _submittingFeedback = false);
    }
  }

  ({String label, BadgeTone tone}) _statusStyle(String status) {
    switch (status.toLowerCase()) {
      case 'resolved':
      case 'closed':
        return (label: 'Resolved', tone: BadgeTone.success);
      case 'reviewed':
      case 'in_progress':
        return (label: 'Reviewed', tone: BadgeTone.info);
      default:
        return (label: 'Submitted', tone: BadgeTone.neutral);
    }
  }

  String _categoryLabel(String key) {
    for (final c in _categories) {
      if (c.key == key) return c.label;
    }
    return AppFormat.titleCase(key);
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final gym = Provider.of<GymProvider>(context);
    final top = MediaQuery.of(context).padding.top;
    final bottom = MediaQuery.of(context).padding.bottom;
    final feedbackList = gym.feedbackItems;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => Future.wait([
          gym.fetchReviews(),
          gym.fetchFeedback(),
        ]),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, top + 8, 16, bottom + 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppHeader(
                title: 'Reviews & feedback',
                onBack: () => Navigator.pop(context),
              ),
              const SizedBox(height: 14),

              SegmentedPicker<String>(
                options: [
                  (value: 'reviews', label: 'Reviews', icon: Icons.star_outline_rounded),
                  (value: 'feedback', label: 'Suggestions', icon: Icons.lightbulb_outline_rounded),
                  (value: 'history', label: 'My tickets (${feedbackList.length})', icon: Icons.inbox_outlined),
                ],
                selected: _tab,
                onSelected: (v) => setState(() => _tab = v),
              ),
              const SizedBox(height: 16),

              SmoothTabContent(
                child: _tab == 'reviews'
                    ? KeyedSubtree(
                        key: const ValueKey('tab_reviews'),
                        child: _buildReviewsTab(gym),
                      )
                    : _tab == 'feedback'
                        ? KeyedSubtree(
                            key: const ValueKey('tab_feedback'),
                            child: _buildFeedbackForm(),
                          )
                        : KeyedSubtree(
                            key: const ValueKey('tab_history'),
                            child: _buildFeedbackHistory(gym, feedbackList),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReviewsTab(GymProvider gym) {
    final reviewsData = gym.gymReviews;
    final reviews = reviewsData?.reviews ?? const <GymReviewItem>[];
    final avg = reviewsData?.averageRating ?? 0.0;
    final count = reviewsData?.totalReviews ?? reviews.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Average Rating Hero Summary (shown once there is at least 1 review)
        if (count > 0) ...[
          AppCard(
            backgroundColor: const Color(0xFFFFF9DB).withValues(alpha: 0.65),
            borderColor: const Color(0xFFFCE694),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3BF),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    avg.toStringAsFixed(1),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFB7791F),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: List.generate(
                          5,
                          (i) => Icon(
                            i < avg.round() ? Icons.star_rounded : Icons.star_outline_rounded,
                            size: 18,
                            color: const Color(0xFFF59F00),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Based on $count member review${count == 1 ? '' : 's'}',
                        style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Write a Review Card
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Write a review',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text),
              ),
              const SizedBox(height: 4),
              Text(
                'Share what you love about training at FitMaxim.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
              ),
              const SizedBox(height: 14),

              // Star Rating Selector
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (idx) {
                  final star = idx + 1;
                  final active = star <= _reviewRating;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _reviewRating = star);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Icon(
                        active ? Icons.star_rounded : Icons.star_outline_rounded,
                        size: 36,
                        color: active ? const Color(0xFFF59F00) : AppColors.textFaint,
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 4),
              Text(
                _ratingWord(_reviewRating),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 14),

              // Aspect pills
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _reviewAspects.map((a) {
                  final selected = _reviewAspect == a.key;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _reviewAspect = a.key);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      decoration: BoxDecoration(
                        color: selected ? AppColors.primary : AppColors.surfaceAlt,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(
                          color: selected ? AppColors.primary : AppColors.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            a.icon,
                            size: 14,
                            color: selected ? Colors.white : AppColors.textMuted,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            a.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: selected ? Colors.white : AppColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),

              TextField(
                controller: _reviewCommentCtrl,
                maxLength: 400,
                minLines: 3,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Your review',
                  hintText: 'How are the trainers, equipment, and atmosphere?',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),

              if (_reviewError != null) ...[
                const SizedBox(height: 8),
                Container(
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
                          _reviewError!,
                          style: TextStyle(fontSize: 13, color: AppColors.danger),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),

              AppButton(
                title: 'Post review',
                icon: Icons.reviews_outlined,
                loading: _submittingReview,
                onPress: _submitReview,
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        const SectionHeader(title: 'Member reviews', icon: Icons.forum_outlined),
        const SizedBox(height: 12),

        if (gym.isLoadingReviews && reviews.isEmpty)
          const LoadingBlock()
        else if (reviews.isEmpty)
          const AppCard(
            child: EmptyStateView(
              icon: Icons.reviews_outlined,
              title: 'Be the first to review!',
              message: 'Member reviews for FitMaxim will show up right here.',
            ),
          )
        else
          for (final r in reviews) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AppAvatar(name: r.memberName, uri: r.photoUrl, size: 38),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.isMine ? '${r.memberName} (You)' : r.memberName,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                ...List.generate(
                                  5,
                                  (i) => Icon(
                                    i < r.rating ? Icons.star_rounded : Icons.star_outline_rounded,
                                    size: 14,
                                    color: i < r.rating ? const Color(0xFFF59F00) : AppColors.textFaint,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '· ${_aspectLabel(r.aspect)}',
                                  style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Text(
                        AppFormat.timeAgo(r.createdAt),
                        style: TextStyle(fontSize: 11, color: AppColors.textFaint),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    r.comment,
                    style: TextStyle(fontSize: 13.5, height: 1.45, color: AppColors.text),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _buildFeedbackForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          backgroundColor: AppColors.primarySoft.withValues(alpha: 0.65),
          borderColor: Colors.transparent,
          child: Row(
            children: [
              IconBubble(
                name: Icons.volunteer_activism_outlined,
                color: AppColors.primary,
                bg: AppColors.surface,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Have a suggestion or spotted an issue? Send a private note directly to FitMaxim management.',
                  style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.text),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Category',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textMuted),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _categories.map((c) {
                  final selected = _category == c.key;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _category = c.key);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: selected ? AppColors.primary : AppColors.surfaceAlt,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(
                          color: selected ? AppColors.primary : AppColors.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            c.icon,
                            size: 15,
                            color: selected ? Colors.white : AppColors.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            c.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: selected ? Colors.white : AppColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              TextField(
                controller: _subjectCtrl,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Subject',
                  hintText: 'e.g., Additional cable attachment / Class timing idea',
                  border: OutlineInputBorder(),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 14),

              TextField(
                controller: _messageCtrl,
                maxLength: 600,
                minLines: 4,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Your suggestion or feedback',
                  hintText: 'Tell us what would improve your workouts at FitMaxim...',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),

              if (_feedbackError != null) ...[
                const SizedBox(height: 8),
                Container(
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
                          _feedbackError!,
                          style: TextStyle(fontSize: 13, color: AppColors.danger),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),

              AppButton(
                title: 'Send suggestion',
                icon: Icons.send_rounded,
                loading: _submittingFeedback,
                onPress: _submitFeedback,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFeedbackHistory(GymProvider gym, List<FeedbackItem> list) {
    if (gym.isLoadingFeedback && list.isEmpty) {
      return const LoadingBlock();
    }
    if (list.isEmpty) {
      return const AppCard(
        child: EmptyStateView(
          icon: Icons.inbox_outlined,
          title: 'No submissions yet',
          message: 'Your private suggestions and management replies will appear here.',
        ),
      );
    }

    return Column(
      children: list.map((item) {
        final st = _statusStyle(item.status);
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppBadge(text: _categoryLabel(item.category), tone: BadgeTone.info),
                    const Spacer(),
                    AppBadge(text: st.label, tone: st.tone),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  item.subject,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text),
                ),
                const SizedBox(height: 4),
                Text(
                  item.message,
                  style: TextStyle(fontSize: 13.5, height: 1.45, color: AppColors.textMuted),
                ),
                if (item.adminReply != null && item.adminReply!.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'FitMaxim Team Reply',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.adminReply!,
                          style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.text),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  AppFormat.timeAgo(item.createdAt),
                  style: TextStyle(fontSize: 11, color: AppColors.textFaint),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
