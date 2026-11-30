import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui_components.dart';

enum WorkoutPhase { ready, exercising, resting, finished }

class WorkoutSessionResult {
  final Set<int> completedExerciseIndices;
  final int totalSeconds;
  final int activeSeconds;
  final int restSeconds;
  final int completedSets;

  const WorkoutSessionResult({
    required this.completedExerciseIndices,
    required this.totalSeconds,
    required this.activeSeconds,
    required this.restSeconds,
    required this.completedSets,
  });
}

class WorkoutTimerUtils {
  static const int fallbackRestSeconds = 60;

  static int effectiveRestSeconds(int restSeconds) =>
      restSeconds > 0 ? restSeconds : fallbackRestSeconds;

  /// Formats seconds as MM:SS (or H:MM:SS if >= 1 hour).
  static String formatClock(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final hours = safe ~/ 3600;
    final mins = (safe % 3600) ~/ 60;
    final secs = safe % 60;
    final mm = mins.toString().padLeft(2, '0');
    final ss = secs.toString().padLeft(2, '0');
    if (hours > 0) return '$hours:$mm:$ss';
    return '$mm:$ss';
  }

  /// Compact human label like "4m 12s" or "45s".
  static String formatDurationLabel(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final hours = safe ~/ 3600;
    final mins = (safe % 3600) ~/ 60;
    final secs = safe % 60;
    if (hours > 0) return '${hours}h ${mins}m';
    if (mins > 0) return secs > 0 ? '${mins}m ${secs}s' : '${mins}m';
    return '${secs}s';
  }
}

class WorkoutTimerScreen extends StatefulWidget {
  final String planName;
  final String dayLabel;
  final List<RoutineExercise> exercises;
  final int initialExerciseIndex;
  final Set<int> initialCompletedIndices;

  const WorkoutTimerScreen({
    super.key,
    required this.planName,
    required this.dayLabel,
    required this.exercises,
    this.initialExerciseIndex = 0,
    this.initialCompletedIndices = const {},
  });

  @override
  State<WorkoutTimerScreen> createState() => _WorkoutTimerScreenState();
}

class _WorkoutTimerScreenState extends State<WorkoutTimerScreen> {
  Timer? _ticker;

  late int _exerciseIndex;
  late Set<int> _completedExercises;
  final Map<int, int> _completedSetsPerExercise = {};
  final Map<int, int> _activeSecondsPerExercise = {};

  WorkoutPhase _phase = WorkoutPhase.ready;
  bool _isPaused = false;
  bool _sessionStarted = false;
  bool _restJustCompleted = false;

  int _totalSessionSeconds = 0;
  int _totalActiveSeconds = 0;
  int _totalRestSeconds = 0;
  int _currentSetSeconds = 0;
  int _restRemainingSeconds = 0;
  int _restDurationSeconds = 60;
  int _totalSetsCompleted = 0;

  // When resting after the final set of an exercise, remembers where to go next.
  int? _nextExerciseAfterRest;

  @override
  void initState() {
    super.initState();
    _completedExercises = Set<int>.from(widget.initialCompletedIndices);
    _exerciseIndex = widget.initialExerciseIndex.clamp(
      0,
      math.max(0, widget.exercises.length - 1),
    );
    for (final idx in _completedExercises) {
      if (idx >= 0 && idx < widget.exercises.length) {
        _completedSetsPerExercise[idx] = math.max(1, widget.exercises[idx].sets);
      }
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  RoutineExercise get _currentExercise => widget.exercises[_exerciseIndex];

  int get _currentExerciseTotalSets => math.max(1, _currentExercise.sets);

  int get _currentSetNumber {
    final done = _completedSetsPerExercise[_exerciseIndex] ?? 0;
    return math.min(done + 1, _currentExerciseTotalSets);
  }

  void _ensureTickerRunning() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _onTick() {
    if (!mounted || _isPaused || _phase == WorkoutPhase.finished) return;

    setState(() {
      if (_sessionStarted) {
        _totalSessionSeconds++;
      }

      if (_phase == WorkoutPhase.exercising) {
        _currentSetSeconds++;
        _totalActiveSeconds++;
        _activeSecondsPerExercise[_exerciseIndex] =
            (_activeSecondsPerExercise[_exerciseIndex] ?? 0) + 1;
      } else if (_phase == WorkoutPhase.resting) {
        _totalRestSeconds++;
        if (_restRemainingSeconds > 1) {
          _restRemainingSeconds--;
        } else {
          _restRemainingSeconds = 0;
          _completeRest(autoTriggered: true);
        }
      }
    });
  }

  void _startExerciseSet() {
    HapticFeedback.mediumImpact();
    _ensureTickerRunning();
    setState(() {
      _sessionStarted = true;
      _isPaused = false;
      _restJustCompleted = false;
      _currentSetSeconds = 0;
      _phase = WorkoutPhase.exercising;
    });
  }

  void _togglePause() {
    HapticFeedback.selectionClick();
    setState(() => _isPaused = !_isPaused);
  }

  void _finishCurrentSet() {
    HapticFeedback.heavyImpact();

    final prevDone = _completedSetsPerExercise[_exerciseIndex] ?? 0;
    final nextDone = math.min(prevDone + 1, _currentExerciseTotalSets);
    _completedSetsPerExercise[_exerciseIndex] = nextDone;
    _totalSetsCompleted++;

    final finishedExercise = nextDone >= _currentExerciseTotalSets;
    if (finishedExercise) {
      _completedExercises.add(_exerciseIndex);
    }

    // Check if the entire workout is now done.
    final nextUnfinished = _findNextIncompleteExercise(after: _exerciseIndex);
    if (finishedExercise && nextUnfinished == null) {
      _finishWorkout();
      return;
    }

    // Start automatic rest countdown using exercise.restSeconds.
    final restSecs = WorkoutTimerUtils.effectiveRestSeconds(
      _currentExercise.restSeconds,
    );
    _ensureTickerRunning();
    setState(() {
      _isPaused = false;
      _restJustCompleted = false;
      _currentSetSeconds = 0;
      _restDurationSeconds = restSecs;
      _restRemainingSeconds = restSecs;
      _nextExerciseAfterRest = finishedExercise ? nextUnfinished : null;
      _phase = WorkoutPhase.resting;
    });
  }

  int? _findNextIncompleteExercise({required int after}) {
    for (int i = after + 1; i < widget.exercises.length; i++) {
      if (!_completedExercises.contains(i)) return i;
    }
    for (int i = 0; i < after; i++) {
      if (!_completedExercises.contains(i)) return i;
    }
    return null;
  }

  void _completeRest({bool autoTriggered = false}) {
    if (autoTriggered) {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
    } else {
      HapticFeedback.selectionClick();
    }

    final nextEx = _nextExerciseAfterRest;
    _nextExerciseAfterRest = null;
    if (nextEx != null && nextEx >= 0 && nextEx < widget.exercises.length) {
      _exerciseIndex = nextEx;
    }

    _phase = WorkoutPhase.ready;
    _restRemainingSeconds = 0;
    _restJustCompleted = autoTriggered;
  }

  void _skipRest() {
    setState(() => _completeRest(autoTriggered: false));
  }

  void _adjustRest(int deltaSeconds) {
    HapticFeedback.selectionClick();
    setState(() {
      final updated = _restRemainingSeconds + deltaSeconds;
      if (updated <= 0) {
        _completeRest(autoTriggered: false);
      } else {
        _restRemainingSeconds = updated;
        if (_restRemainingSeconds > _restDurationSeconds) {
          _restDurationSeconds = _restRemainingSeconds;
        }
      }
    });
  }

  void _startManualRest() {
    HapticFeedback.selectionClick();
    final restSecs = WorkoutTimerUtils.effectiveRestSeconds(
      _currentExercise.restSeconds,
    );
    _ensureTickerRunning();
    setState(() {
      _sessionStarted = true;
      _isPaused = false;
      _restJustCompleted = false;
      _restDurationSeconds = restSecs;
      _restRemainingSeconds = restSecs;
      _nextExerciseAfterRest = null;
      _phase = WorkoutPhase.resting;
    });
  }

  void _selectExercise(int index) {
    if (index == _exerciseIndex && _phase == WorkoutPhase.ready) return;
    HapticFeedback.selectionClick();
    setState(() {
      _exerciseIndex = index;
      _nextExerciseAfterRest = null;
      _currentSetSeconds = 0;
      _restRemainingSeconds = 0;
      _restJustCompleted = false;
      _phase = WorkoutPhase.ready;
      _isPaused = false;
    });
  }

  void _finishWorkout() {
    HapticFeedback.heavyImpact();
    _ticker?.cancel();
    _ticker = null;
    setState(() {
      _phase = WorkoutPhase.finished;
      _isPaused = false;
    });
  }

  Future<void> _confirmEndEarly() async {
    if (!_sessionStarted) {
      Navigator.pop(context);
      return;
    }
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        title: const Text('Finish workout?'),
        content: Text(
          'You have completed ${_completedExercises.length} of ${widget.exercises.length} exercises (${WorkoutTimerUtils.formatDurationLabel(_totalSessionSeconds)}).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Keep going'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'finish'),
            style: TextButton.styleFrom(foregroundColor: AppColors.primary),
            child: const Text('Finish & save'),
          ),
        ],
      ),
    );
    if (action == 'finish' && mounted) {
      _finishWorkout();
    }
  }

  void _closeWithResult() {
    Navigator.pop(
      context,
      WorkoutSessionResult(
        completedExerciseIndices: Set<int>.from(_completedExercises),
        totalSeconds: _totalSessionSeconds,
        activeSeconds: _totalActiveSeconds,
        restSeconds: _totalRestSeconds,
        completedSets: _totalSetsCompleted,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return PopScope(
      canPop: _phase == WorkoutPhase.finished || !_sessionStarted,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _confirmEndEarly();
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, topPadding + 8, 16, bottomPadding + 28),
          child: _phase == WorkoutPhase.finished
              ? _buildSummaryView()
              : _buildActiveSessionView(),
        ),
      ),
    );
  }

  Widget _buildActiveSessionView() {
    final ex = _currentExercise;
    final totalSets = _currentExerciseTotalSets;
    final doneSets = _completedSetsPerExercise[_exerciseIndex] ?? 0;
    final isLastSet = _currentSetNumber >= totalSets;

    final Color accentColor = _phase == WorkoutPhase.exercising
        ? AppColors.success
        : _phase == WorkoutPhase.resting
            ? AppColors.warning
            : AppColors.primary;

    final double ringProgress = _phase == WorkoutPhase.resting
        ? (_restDurationSeconds > 0
            ? (_restRemainingSeconds / _restDurationSeconds).clamp(0.0, 1.0)
            : 0.0)
        : _phase == WorkoutPhase.exercising
            ? ((_currentSetSeconds % 60) / 60.0)
            : (doneSets / totalSets).clamp(0.0, 1.0);

    final String phaseLabel = _phase == WorkoutPhase.exercising
        ? (_isPaused ? 'PAUSED' : 'EXERCISING')
        : _phase == WorkoutPhase.resting
            ? (_isPaused ? 'REST PAUSED' : 'REST TIME')
            : _restJustCompleted
                ? 'REST OVER · READY'
                : 'READY TO START';

    final String bigClock = _phase == WorkoutPhase.resting
        ? WorkoutTimerUtils.formatClock(_restRemainingSeconds)
        : WorkoutTimerUtils.formatClock(_currentSetSeconds);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Controls Bar (back button + live session clock + Finish)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              IconButton(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _confirmEndEarly();
                },
                icon: Icon(Icons.arrow_back_ios_new, size: 20, color: AppColors.text),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: AppColors.border),
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: _sessionStarted ? AppColors.primary : AppColors.textMuted,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      WorkoutTimerUtils.formatClock(_totalSessionSeconds),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                  ],
                ),
              ),
              if (_sessionStarted) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _confirmEndEarly,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Finish',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Full Workout Day Title (full width, never truncated)
        Text(
          widget.dayLabel.isNotEmpty ? widget.dayLabel : 'Workout',
          softWrap: true,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 10),

        // Overall Workout Progress Bar
        Row(
          children: [
            Text(
              'Exercise ${_exerciseIndex + 1} of ${widget.exercises.length}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textMuted,
              ),
            ),
            const Spacer(),
            Text(
              '${_completedExercises.length}/${widget.exercises.length} done',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        AppProgressBar(
          value: widget.exercises.isNotEmpty
              ? _completedExercises.length / widget.exercises.length
              : 0,
          color: _completedExercises.length == widget.exercises.length
              ? AppColors.success
              : AppColors.primary,
        ),
        const SizedBox(height: 16),

        // Main Guided Timer Card
        AppCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              // Phase Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  phaseLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: accentColor,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Exercise Name & Target Info
              Text(
                _phase == WorkoutPhase.resting && _nextExerciseAfterRest != null
                    ? 'Next: ${widget.exercises[_nextExerciseAfterRest!].name}'
                    : ex.name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  AppBadge(
                    text: 'Set $_currentSetNumber of $totalSets',
                    tone: BadgeTone.info,
                    icon: Icons.layers_outlined,
                  ),
                  AppBadge(
                    text: '${ex.reps} reps',
                    tone: BadgeTone.neutral,
                    icon: Icons.repeat_rounded,
                  ),
                  AppBadge(
                    text: '${WorkoutTimerUtils.effectiveRestSeconds(ex.restSeconds)}s rest',
                    tone: BadgeTone.warning,
                    icon: Icons.timer_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Circular Timer Ring
              SizedBox(
                width: 176,
                height: 176,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(176, 176),
                      painter: _TimerRingPainter(
                        progress: ringProgress,
                        color: accentColor,
                        trackColor: AppColors.surfaceAlt,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          bigClock,
                          style: TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                            fontFeatures: [FontFeature.tabularFigures()],
                            letterSpacing: -1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _phase == WorkoutPhase.resting
                              ? 'Catch your breath'
                              : _phase == WorkoutPhase.exercising
                                  ? 'Active set time'
                                  : 'Tap Start when ready',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Set Progress Dots
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(totalSets, (s) {
                  final completed = s < doneSets;
                  final active = s == doneSets && _phase == WorkoutPhase.exercising;
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: active ? 24 : 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: completed
                          ? AppColors.success
                          : active
                              ? AppColors.primary
                              : AppColors.border,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  );
                }),
              ),
              if (ex.notes.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Text(
                    ex.notes,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 22),

              // Primary Phase Controls
              if (_phase == WorkoutPhase.ready) ...[
                AppButton(
                  title: doneSets == 0
                      ? 'Start Exercise'
                      : 'Start Set $_currentSetNumber',
                  icon: Icons.play_arrow_rounded,
                  onPress: _startExerciseSet,
                ),
                const SizedBox(height: 10),
                AppButton(
                  title: 'Take Rest (${WorkoutTimerUtils.effectiveRestSeconds(ex.restSeconds)}s)',
                  icon: Icons.timer_outlined,
                  variant: ButtonVariant.secondary,
                  onPress: _startManualRest,
                ),
              ] else if (_phase == WorkoutPhase.exercising) ...[
                AppButton(
                  title: isLastSet ? 'Finish Exercise' : 'Finish Set $_currentSetNumber',
                  icon: Icons.check_circle_outline_rounded,
                  onPress: _finishCurrentSet,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        title: _isPaused ? 'Resume' : 'Pause',
                        icon: _isPaused
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded,
                        variant: ButtonVariant.secondary,
                        onPress: _togglePause,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppButton(
                        title: 'Rest',
                        icon: Icons.timer_outlined,
                        variant: ButtonVariant.ghost,
                        onPress: _startManualRest,
                      ),
                    ),
                  ],
                ),
              ] else if (_phase == WorkoutPhase.resting) ...[
                AppButton(
                  title: 'Skip Rest',
                  icon: Icons.skip_next_rounded,
                  onPress: _skipRest,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        title: '-15s',
                        variant: ButtonVariant.ghost,
                        small: true,
                        onPress: () => _adjustRest(-15),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppButton(
                        title: _isPaused ? 'Resume' : 'Pause',
                        variant: ButtonVariant.secondary,
                        small: true,
                        onPress: _togglePause,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppButton(
                        title: '+15s',
                        variant: ButtonVariant.ghost,
                        small: true,
                        onPress: () => _adjustRest(15),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Exercise Queue (tap any exercise to jump if equipment is busy)
        const SectionHeader(
          title: 'Workout queue',
          icon: Icons.format_list_numbered_rounded,
        ),
        const SizedBox(height: 10),
        for (int i = 0; i < widget.exercises.length; i++) ...[
          _buildQueueRow(i),
          if (i < widget.exercises.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildQueueRow(int index) {
    final item = widget.exercises[index];
    final isCurrent = index == _exerciseIndex;
    final isDone = _completedExercises.contains(index);
    final setsDone = _completedSetsPerExercise[index] ?? 0;
    final totalSets = math.max(1, item.sets);
    final activeSecs = _activeSecondsPerExercise[index] ?? 0;

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      backgroundColor: isCurrent
          ? AppColors.activeRowBg
          : isDone
              ? AppColors.successBg
              : AppColors.surface,
      borderColor: isCurrent
          ? AppColors.primary
          : isDone
              ? AppColors.successBorder
              : AppColors.border,
      borderWidth: isCurrent ? 1.5 : 1.0,
      onTap: () => _selectExercise(index),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDone
                  ? AppColors.success
                  : isCurrent
                      ? AppColors.primary
                      : AppColors.primarySoft,
            ),
            alignment: Alignment.center,
            child: isDone
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isCurrent ? Colors.white : AppColors.primary,
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: isDone ? AppColors.textMuted : AppColors.text,
                    decoration: isDone ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$setsDone/$totalSets sets · ${item.reps} reps${activeSecs > 0 ? ' · ${WorkoutTimerUtils.formatDurationLabel(activeSecs)}' : ''}',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          if (isCurrent)
            const AppBadge(text: 'Active', tone: BadgeTone.info),
        ],
      ),
    );
  }

  Widget _buildSummaryView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        AppCard(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              IconBubble(
                name: Icons.emoji_events_rounded,
                color: AppColors.success,
                bg: AppColors.successSoft,
                size: 68,
              ),
              const SizedBox(height: 16),
              Text(
                'Workout Complete!',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${widget.dayLabel.isNotEmpty ? widget.dayLabel : widget.planName} · ${_completedExercises.length}/${widget.exercises.length} exercises done',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: AppColors.textMuted),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  _summaryStat(
                    label: 'Total time',
                    value: WorkoutTimerUtils.formatDurationLabel(_totalSessionSeconds),
                    icon: Icons.schedule_rounded,
                    color: AppColors.primary,
                    bg: AppColors.primarySoft,
                  ),
                  const SizedBox(width: 8),
                  _summaryStat(
                    label: 'Active',
                    value: WorkoutTimerUtils.formatDurationLabel(_totalActiveSeconds),
                    icon: Icons.fitness_center_rounded,
                    color: AppColors.success,
                    bg: AppColors.successSoft,
                  ),
                  const SizedBox(width: 8),
                  _summaryStat(
                    label: 'Rest',
                    value: WorkoutTimerUtils.formatDurationLabel(_totalRestSeconds),
                    icon: Icons.timer_outlined,
                    color: AppColors.warning,
                    bg: AppColors.warningSoft,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Breakdown Card
        const SectionHeader(
          title: 'Exercise breakdown',
          icon: Icons.fact_check_outlined,
        ),
        const SizedBox(height: 10),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              for (int i = 0; i < widget.exercises.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Icon(
                        _completedExercises.contains(i)
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked,
                        size: 20,
                        color: _completedExercises.contains(i)
                            ? AppColors.success
                            : AppColors.textFaint,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.exercises[i].name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                      Text(
                        '${_completedSetsPerExercise[i] ?? 0}/${math.max(1, widget.exercises[i].sets)} sets'
                        '${(_activeSecondsPerExercise[i] ?? 0) > 0 ? ' · ${WorkoutTimerUtils.formatDurationLabel(_activeSecondsPerExercise[i]!)}' : ''}',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < widget.exercises.length - 1) const AppDivider(leftIndent: 44),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),

        AppButton(
          title: 'Done',
          icon: Icons.check_rounded,
          onPress: _closeWithResult,
        ),
      ],
    );
  }

  Widget _summaryStat({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    required Color bg,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Column(
          children: [
            IconBubble(name: icon, color: color, bg: bg, size: 32),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimerRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;

  _TimerRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const strokeWidth = 10.0;
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );

    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    if (sweep > 0.001) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TimerRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor;
}
