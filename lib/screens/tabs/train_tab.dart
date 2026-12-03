import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/gym_provider.dart';
import '../../services/storage_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/exercise_guide.dart';
import '../../utils/format.dart';
import '../../widgets/exercise_media_widgets.dart';
import '../../widgets/my_plan_sheets.dart';
import '../../widgets/ui_components.dart';
import '../sub_screens/workout_timer_screen.dart';

class TrainTab extends StatefulWidget {
  const TrainTab({super.key});

  @override
  State<TrainTab> createState() => _TrainTabState();
}

class _TrainTabState extends State<TrainTab> {
  String _mode = 'workout';
  String _planSource = 'trainer'; // 'trainer' | 'mine'
  late String _selectedDay;
  Map<String, bool> _completedExercises = {};
  int? _todaySessionSeconds;

  final List<({String key, String short})> _week = const [
    (key: 'monday', short: 'Mon'),
    (key: 'tuesday', short: 'Tue'),
    (key: 'wednesday', short: 'Wed'),
    (key: 'thursday', short: 'Thu'),
    (key: 'friday', short: 'Fri'),
    (key: 'saturday', short: 'Sat'),
    (key: 'sunday', short: 'Sun'),
  ];

  @override
  void initState() {
    super.initState();
    _selectedDay = AppFormat.todayWeekday();
    _loadChecklist();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final gym = context.read<GymProvider>();
      if (!gym.myPlanAttempted && !gym.isLoadingMyPlan) gym.fetchMyPlan();
    });
  }

  String _getChecklistKey(String? planId) {
    return 'workout_done_${planId ?? "unknown"}_${AppFormat.todayKey()}';
  }

  String _getSessionDurationKey(String? planId) {
    return 'workout_duration_${planId ?? "unknown"}_${AppFormat.todayKey()}';
  }

  static const _myPlanId = 'my-plan';

  Future<void> _loadChecklist({String? planId, bool reset = false}) async {
    final gym = Provider.of<GymProvider>(context, listen: false);
    planId ??= gym.fitness?.workout?.id;
    if (reset) {
      setState(() {
        _completedExercises = {};
        _todaySessionSeconds = null;
      });
    }
    final key = _getChecklistKey(planId);
    final saved = await StorageService.getString(key);
    final savedDuration = await StorageService.getString(_getSessionDurationKey(planId));
    if (!mounted) return;
    setState(() {
      if (saved != null) {
        try {
          final decoded = jsonDecode(saved) as Map<String, dynamic>;
          _completedExercises = decoded.map((k, v) => MapEntry(k, v == true));
        } catch (_) {}
      }
      _todaySessionSeconds = int.tryParse(savedDuration ?? '');
    });
  }

  Future<void> _openWorkoutTimer({
    required WorkoutPlan workout,
    required RoutineDay day,
    required int startIndex,
  }) async {
    final completedIndices = <int>{};
    for (final entry in _completedExercises.entries) {
      if (entry.value) {
        final idx = int.tryParse(entry.key);
        if (idx != null) completedIndices.add(idx);
      }
    }

    final result = await Navigator.push<WorkoutSessionResult>(
      context,
      MaterialPageRoute(
        builder: (_) => WorkoutTimerScreen(
          planName: workout.name,
          dayLabel: day.label,
          exercises: day.exercises,
          initialExerciseIndex: startIndex,
          initialCompletedIndices: completedIndices,
        ),
      ),
    );

    if (result == null || !mounted) return;

    final nextCompleted = Map<String, bool>.from(_completedExercises);
    for (final idx in result.completedExerciseIndices) {
      nextCompleted[idx.toString()] = true;
    }

    final nextDuration = (_todaySessionSeconds ?? 0) + result.totalSeconds;
    setState(() {
      _completedExercises = nextCompleted;
      if (result.totalSeconds > 0) {
        _todaySessionSeconds = nextDuration;
      }
    });

    await StorageService.setString(
      _getChecklistKey(workout.id),
      jsonEncode(nextCompleted),
    );
    if (result.totalSeconds > 0) {
      await StorageService.setString(
        _getSessionDurationKey(workout.id),
        nextDuration.toString(),
      );
    }
  }

  Future<void> _toggleExercise(int index, String? planId) async {
    final strIndex = index.toString();
    final current = _completedExercises[strIndex] ?? false;
    final next = !current;

    if (next) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }

    setState(() {
      _completedExercises[strIndex] = next;
    });

    final key = _getChecklistKey(planId);
    await StorageService.setString(key, jsonEncode(_completedExercises));
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final gym = Provider.of<GymProvider>(context);
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final todayDayKey = AppFormat.todayWeekday();

    if (gym.isLoadingFitness && gym.fitness == null) {
      return const Scaffold(body: LoadingBlock());
    }

    if (gym.fitnessError != null && gym.fitness == null) {
      return Scaffold(
        body: ErrorStateView(
          message: gym.fitnessError,
          onRetry: () => gym.fetchFitness(),
        ),
      );
    }

    final workout = gym.fitness?.workout;
    final diet = gym.fitness?.diet;
    final routine = workout?.routine;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => Future.wait([gym.fetchFitness(), gym.fetchMyPlan()]),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, topPadding + 16, 16, bottomPadding + 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ScreenTitle(title: 'Train & Diet', subtitle: 'Your workout and nutrition plans'),
              const SizedBox(height: 16),
              SegmentedPicker<String>(
                options: const [
                  (value: 'workout', label: 'Workout plan', icon: Icons.fitness_center),
                  (value: 'diet', label: 'Diet plan', icon: Icons.restaurant_menu),
                  (value: 'library', label: 'Exercise Library', icon: Icons.menu_book_outlined),
                ],
                selected: _mode,
                onSelected: (val) {
                  setState(() => _mode = val);
                  if (val == 'library') {
                    final gym = Provider.of<GymProvider>(context, listen: false);
                    if (!gym.exerciseLibraryAttempted && !gym.isLoadingExerciseLibrary) {
                      gym.fetchExerciseLibrary(changeFilters: true);
                    }
                  }
                },
              ),
              const SizedBox(height: 20),

              SmoothTabContent(
                child: _mode == 'workout'
                    ? KeyedSubtree(
                        key: const ValueKey('train_workout'),
                        child: _buildWorkoutTab(gym, workout, routine, todayDayKey),
                      )
                    : _mode == 'diet'
                        ? KeyedSubtree(
                            key: const ValueKey('train_diet'),
                            child: _buildDietView(diet),
                          )
                        : const KeyedSubtree(
                            key: ValueKey('train_library'),
                            child: _ExerciseLibraryView(),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorkoutTab(GymProvider gym, WorkoutPlan? workout, WorkoutRoutine? routine, String todayDayKey) {
    final mine = _planSource == 'mine';
    Widget content;
    if (!mine) {
      content = _buildWorkoutView(workout, routine, todayDayKey);
    } else if (!gym.hasMyPlanExercises) {
      content = AppCard(
        child: Column(
          children: [
            const EmptyStateView(
              icon: Icons.edit_calendar_outlined,
              title: 'Build your own plan',
              message: 'Pick exercises from the Exercise Library and add them to the days you want to train.',
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () {
                setState(() => _mode = 'library');
                if (!gym.exerciseLibraryAttempted && !gym.isLoadingExerciseLibrary) {
                  gym.fetchExerciseLibrary(changeFilters: true);
                }
              },
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('Browse Exercise Library'),
            ),
          ],
        ),
      );
    } else {
      final mineRoutine = gym.myPlan;
      final plan = WorkoutPlan(
        id: _myPlanId,
        name: 'My plan',
        description: 'Built by you from the Exercise Library',
        routine: mineRoutine,
      );
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildWorkoutView(plan, mineRoutine, todayDayKey),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => EditMyPlanDaySheet.show(context, _selectedDay),
            icon: const Icon(Icons.edit_outlined),
            label: Text('Edit ${AppFormat.titleCase(_selectedDay)}'),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedPicker<String>(
          options: const [
            (value: 'trainer', label: 'Trainer plan', icon: Icons.assignment_ind_outlined),
            (value: 'mine', label: 'My plan', icon: Icons.person_outline),
          ],
          selected: _planSource,
          onSelected: (v) {
            if (v == _planSource) return;
            setState(() => _planSource = v);
            _loadChecklist(planId: v == 'mine' ? _myPlanId : null, reset: true);
          },
        ),
        const SizedBox(height: 16),
        content,
      ],
    );
  }

  Widget _buildWorkoutView(WorkoutPlan? workout, WorkoutRoutine? routine, String todayDayKey) {
    if (workout == null) {
      return const AppCard(
        child: EmptyStateView(
          icon: Icons.fitness_center_outlined,
          title: 'No workout plan yet',
          message: 'Your trainer will assign a personalised plan. Check back soon.',
        ),
      );
    }

    final dayData = routine?.days[_selectedDay];
    final isToday = _selectedDay == todayDayKey;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Plan Header Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.primaryDark, AppColors.primary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'YOUR PLAN',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                  color: Color(0xCCFFFFFF),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                workout.name,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (workout.difficulty != null)
                    _buildPill(AppFormat.titleCase(workout.difficulty)),
                  if (workout.targetBodyShape != null)
                    _buildPill(workout.targetBodyShape!),
                ],
              ),
              if (workout.description != null && workout.description!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  workout.description!,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xDDFFFFFF),
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),

        if (routine != null) ...[
          // Week Strip
          Row(
            children: _week.map((d) {
              final isSelected = d.key == _selectedDay;
              final isRest = routine.days[d.key]?.isRestDay ?? false;
              final isCurrentToday = d.key == todayDayKey;

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedDay = d.key);
                    },
                    child: Container(
                      height: 64,
                      decoration: BoxDecoration(
                        color: isSelected ? AppColors.primary : AppColors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                          color: isSelected ? AppColors.primary : AppColors.border,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            d.short,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isSelected ? Colors.white : AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isSelected
                                  ? Colors.white
                                  : isCurrentToday
                                      ? AppColors.accent
                                      : isRest
                                          ? AppColors.border
                                          : AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // Day View
          if (dayData != null)
            _buildDayView(workout, dayData, isToday)
          else
            const AppCard(
              child: EmptyStateView(
                icon: Icons.coffee_outlined,
                title: 'Rest day',
                message: 'No routine defined for this day.',
              ),
            ),
        ] else if (workout.details != null && workout.details!.isNotEmpty) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Routine Details',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Text(workout.details!, style: const TextStyle(fontSize: 14, height: 1.5)),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDayView(WorkoutPlan workout, RoutineDay day, bool isToday) {
    final planId = workout.id;
    if (day.isRestDay || day.exercises.isEmpty) {
      return const AppCard(
        child: EmptyStateView(
          icon: Icons.coffee_outlined,
          title: 'Rest day',
          message: 'Recovery is where the gains happen. Stretch, hydrate and sleep well.',
        ),
      );
    }

    final total = day.exercises.length;
    final completedCount = isToday
        ? day.exercises.asMap().entries.where((e) => _completedExercises[e.key.toString()] == true).length
        : 0;

    int firstUnchecked = 0;
    for (int i = 0; i < day.exercises.length; i++) {
      if (_completedExercises[i.toString()] != true) {
        firstUnchecked = i;
        break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          day.label.isNotEmpty ? day.label : 'Workout',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          _todaySessionSeconds != null && isToday
                              ? '$total exercises · ${WorkoutTimerUtils.formatDurationLabel(_todaySessionSeconds!)} tracked today'
                              : '$total exercises',
                          style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (isToday)
                    AppBadge(
                      text: '$completedCount/$total done',
                      tone: completedCount == total ? BadgeTone.success : BadgeTone.info,
                    ),
                ],
              ),
              if (isToday) ...[
                const SizedBox(height: 14),
                AppProgressBar(
                  value: total > 0 ? completedCount / total : 0,
                  color: completedCount == total ? AppColors.success : AppColors.primary,
                ),
                const SizedBox(height: 14),
                AppButton(
                  title: completedCount == 0
                      ? 'Start workout timer'
                      : completedCount == total
                          ? 'Run workout timer again'
                          : 'Continue workout timer',
                  icon: Icons.play_arrow_rounded,
                  onPress: () => _openWorkoutTimer(
                    workout: workout,
                    day: day,
                    startIndex: completedCount == total ? 0 : firstUnchecked,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        ...day.exercises.asMap().entries.map((entry) {
          final i = entry.key;
          final ex = entry.value;
          final isChecked = isToday && (_completedExercises[i.toString()] == true);
          final guide = ExerciseGuide.resolve(ex);

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              backgroundColor: isChecked ? AppColors.successBg : AppColors.surface,
              borderColor: isChecked ? AppColors.successBorder : AppColors.border,
              onTap: isToday ? () => _toggleExercise(i, planId) : null,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: isChecked ? AppColors.success : AppColors.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: isChecked
                        ? const Icon(Icons.check, size: 18, color: Colors.white)
                        : Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                ex.name,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: isChecked ? AppColors.textMuted : AppColors.text,
                                  decoration: isChecked ? TextDecoration.lineThrough : null,
                                ),
                              ),
                            ),
                            if (ex.images.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              ExerciseViewButton(
                                exerciseName: ex.name,
                                images: ex.images,
                              ),
                            ],
                            if (isToday) ...[
                              const SizedBox(width: 8),
                              Material(
                                color: isChecked
                                    ? AppColors.surfaceAlt
                                    : AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(AppRadius.pill),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(AppRadius.pill),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    _openWorkoutTimer(
                                      workout: workout,
                                      day: day,
                                      startIndex: i,
                                    );
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.play_arrow_rounded,
                                          size: 15,
                                          color: isChecked
                                              ? AppColors.textMuted
                                              : AppColors.primary,
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          isChecked ? 'Redo' : 'Start',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: isChecked
                                                ? AppColors.textMuted
                                                : AppColors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: guide.softBg,
                                borderRadius: BorderRadius.circular(AppRadius.pill),
                              ),
                              child: Text(
                                guide.muscleGroup,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: guide.color,
                                ),
                              ),
                            ),
                            _buildExerciseChip(Icons.layers_outlined, '${ex.sets} sets'),
                            _buildExerciseChip(Icons.repeat, '${ex.reps} reps'),
                            if (ex.restSeconds > 0)
                              _buildExerciseChip(Icons.timer_outlined, '${ex.restSeconds}s rest'),
                            Material(
                              color: AppColors.surfaceAlt,
                              borderRadius: BorderRadius.circular(AppRadius.pill),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(AppRadius.pill),
                                onTap: () => ExerciseDemoSheet.show(context, ex),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.play_circle_outline_rounded, size: 13, color: AppColors.primary),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Demo',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (ex.notes.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            ex.notes,
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                        ],
                        if (ex.links.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          ExerciseLinkChips(links: ex.links),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),

        if (isToday)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Tap Start on any exercise for guided set & rest timing, or tap a card to tick it off.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ),
      ],
    );
  }

  Widget _buildDietView(DietPlan? diet) {
    if (diet == null) {
      return const AppCard(
        child: EmptyStateView(
          icon: Icons.restaurant_outlined,
          title: 'No diet plan yet',
          message: 'Ask your trainer to build a nutrition plan for your goal.',
        ),
      );
    }

    final lines = (diet.details ?? '')
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Nutrition Banner
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0B6B3A), Color(0xFF12A150)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'YOUR NUTRITION PLAN',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                  color: Color(0xCCFFFFFF),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                diet.name,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: -0.3,
                ),
              ),
              if (diet.targetGoal != null) ...[
                const SizedBox(height: 10),
                _buildPill(diet.targetGoal!),
              ],
              if (diet.description != null && diet.description!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  diet.description!,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xDDFFFFFF),
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Calorie Card
        if (diet.calories != null) ...[
          AppCard(
            child: Row(
              children: [
                IconBubble(
                  name: Icons.local_fire_department,
                  color: AppColors.flame,
                  bg: AppColors.flameSoft,
                  size: 48,
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${diet.calories} kcal',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    Text(
                      'Daily target',
                      style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Structured Meal Cards + Tips (with legacy details fallback)
        if (diet.mealPlan != null && diet.mealPlan!.meals.isNotEmpty) ...[
          for (final meal in diet.mealPlan!.meals) ...[
            _buildMealCard(meal),
            const SizedBox(height: 12),
          ],
          if (diet.mealPlan!.tips.isNotEmpty) ...[
            const SizedBox(height: 4),
            _buildDietTipsCard(diet.mealPlan!.tips),
          ],
        ] else if (lines.isNotEmpty)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Meal guide',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                ...lines.map((line) {
                  final cleanLine = line.replaceFirst(RegExp(r'^[-•*]\s*'), '');
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          margin: const EdgeInsets.only(top: 6, right: 10),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.success,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            cleanLine,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.45,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildMealCard(DietMeal meal) {
    final hasTime = meal.time.trim().isNotEmpty;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  meal.name,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              if (hasTime) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.successSoft,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.schedule, size: 12, color: AppColors.success),
                      const SizedBox(width: 4),
                      Text(
                        meal.time,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.success,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (meal.items.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (var i = 0; i < meal.items.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i == meal.items.length - 1 ? 0 : 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(top: 7, right: 10),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.success,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        meal.items[i],
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildDietTipsCard(List<String> tips) {
    return AppCard(
      backgroundColor: AppColors.warningSoft.withValues(alpha: 0.55),
      borderColor: AppColors.warningBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBubble(
                name: Icons.lightbulb_outline_rounded,
                color: AppColors.warning,
                bg: AppColors.warningSoftStrong,
                size: 36,
              ),
              SizedBox(width: 10),
              Text(
                'Tips & Guidelines',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < tips.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == tips.length - 1 ? 0 : 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(top: 7, right: 10),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.warning,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      tips[i],
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildExerciseChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppColors.primary),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}


/// Searchable exercise library, filtered by muscle group. Tapping an entry
/// opens the same demo sheet used for routine exercises.
class _ExerciseLibraryView extends StatefulWidget {
  const _ExerciseLibraryView();

  @override
  State<_ExerciseLibraryView> createState() => _ExerciseLibraryViewState();
}

class _ExerciseLibraryViewState extends State<_ExerciseLibraryView> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  String? _muscle;

  @override
  void initState() {
    super.initState();
    // The tab is rebuilt when switching modes; restore the filters the
    // provider's list was loaded with so the UI and the list agree.
    final gym = context.read<GymProvider>();
    _searchController.text = gym.exerciseSearch;
    _muscle = gym.exerciseMuscle;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _reload() {
    context.read<GymProvider>().fetchExerciseLibrary(
          search: _searchController.text,
          muscleGroup: _muscle,
          changeFilters: true,
        );
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _reload);
  }

  @override
  Widget build(BuildContext context) {
    final gym = context.watch<GymProvider>();
    final items = gym.exerciseLibrary;
    final filtering = _searchController.text.trim().isNotEmpty || _muscle != null;
    final groups = gym.exerciseMuscleGroups;

    Widget body;
    if (gym.isLoadingExerciseLibrary && items.isEmpty) {
      body = const LoadingBlock();
    } else if (gym.exerciseLibraryFailed && items.isEmpty) {
      body = AppCard(
        child: ErrorStateView(
          message: 'Could not load the exercise library.',
          onRetry: _reload,
        ),
      );
    } else if (items.isEmpty) {
      body = AppCard(
        child: EmptyStateView(
          icon: filtering ? Icons.search_off : Icons.menu_book_outlined,
          title: filtering ? 'No matches' : 'No exercises yet',
          message: filtering
              ? 'Try a different name or muscle group.'
              : 'Exercises will appear here once your gym adds them.',
        ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final ex in items) ...[
            AppCard(
              onTap: () => ExerciseDemoSheet.show(context, ex),
              child: Row(
                children: [
                  IconBubble(
                    name: Icons.fitness_center,
                    color: AppColors.primary,
                    bg: AppColors.primarySoft,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ex.name,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text),
                        ),
                        if (ex.muscleGroup != null)
                          Text(ex.muscleGroup!, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Add to My plan',
                    onPressed: () => AddToMyPlanSheet.show(context, ex),
                    icon: Icon(Icons.add_circle_outline, color: AppColors.primary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (gym.isLoadingMoreExercises)
            const LoadingBlock()
          else if (gym.exerciseHasMore)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: OutlinedButton(
                onPressed: () => gym.fetchExerciseLibrary(loadMore: true),
                child: Text('Load more (${gym.exerciseTotal - items.length} left)'),
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _searchController,
          onChanged: _onSearchChanged,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search exercises',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: AppColors.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              borderSide: BorderSide(color: AppColors.border),
            ),
          ),
        ),
        if (groups.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final m in <String?>[null, ...groups]) ...[
                  ChoiceChip(
                    label: Text(m ?? 'All'),
                    selected: _muscle == m,
                    onSelected: (_) {
                      setState(() => _muscle = m);
                      _debounce?.cancel();
                      _reload();
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        body,
      ],
    );
  }
}
