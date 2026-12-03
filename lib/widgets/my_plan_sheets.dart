import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/gym_provider.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

const _weekdays = <({String key, String short})>[
  (key: 'monday', short: 'Mon'),
  (key: 'tuesday', short: 'Tue'),
  (key: 'wednesday', short: 'Wed'),
  (key: 'thursday', short: 'Thu'),
  (key: 'friday', short: 'Fri'),
  (key: 'saturday', short: 'Sat'),
  (key: 'sunday', short: 'Sun'),
];

Future<void> _showSheet(BuildContext context, Widget child) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
    ),
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: child,
    ),
  );
}

/// Server validation messages (HTTP 400) are written for members; show them as-is.
String _saveErrorMessage(Object e) =>
    e is ApiException && e.status == 400 && e.message.isNotEmpty
        ? e.message
        : 'Could not save your plan. Please try again.';

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class _Stepper extends StatelessWidget {
  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final String suffix;
  final ValueChanged<int> onChanged;

  const _Stepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.step = 1,
    this.suffix = '',
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text)),
        ),
        IconButton(
          onPressed: value - step >= min ? () => onChanged(value - step) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 56,
          child: Text('$value$suffix', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.text)),
        ),
        IconButton(
          onPressed: value + step <= max ? () => onChanged(value + step) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}

/// Lets a member pick weekdays, sets, reps and rest for a library exercise and
/// adds it to their own plan.
class AddToMyPlanSheet extends StatefulWidget {
  final RoutineExercise exercise;
  const AddToMyPlanSheet({super.key, required this.exercise});

  static Future<void> show(BuildContext context, RoutineExercise exercise) {
    HapticFeedback.selectionClick();
    return _showSheet(context, AddToMyPlanSheet(exercise: exercise));
  }

  @override
  State<AddToMyPlanSheet> createState() => _AddToMyPlanSheetState();
}

class _AddToMyPlanSheetState extends State<AddToMyPlanSheet> {
  final Set<String> _days = {AppFormat.todayWeekday()};
  int _sets = 3;
  int _reps = 10;
  int _rest = 60;
  bool _saving = false;

  Future<void> _save() async {
    if (_days.isEmpty) return;
    final gym = context.read<GymProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    setState(() => _saving = true);
    try {
      await gym.addToMyPlan(
        _days.toList(),
        widget.exercise.copyWith(sets: _sets, reps: '$_reps', restSeconds: _rest),
      );
      nav.pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Added to My plan')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack(context, _saveErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Add to My plan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text)),
          const SizedBox(height: 4),
          Text(widget.exercise.name, style: TextStyle(fontSize: 14, color: AppColors.textMuted)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in _weekdays)
                FilterChip(
                  label: Text(d.short),
                  selected: _days.contains(d.key),
                  onSelected: (on) => setState(() => on ? _days.add(d.key) : _days.remove(d.key)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _Stepper(label: 'Sets', value: _sets, min: 1, max: 10, onChanged: (v) => setState(() => _sets = v)),
          _Stepper(label: 'Reps', value: _reps, min: 1, max: 50, onChanged: (v) => setState(() => _reps = v)),
          _Stepper(label: 'Rest', value: _rest, min: 0, max: 300, step: 15, suffix: 's', onChanged: (v) => setState(() => _rest = v)),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: (_saving || _days.isEmpty) ? null : _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            child: _saving
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Add'),
          ),
        ],
      ),
    );
  }
}

/// Lists one weekday of the member's plan so exercises can be edited or removed.
class EditMyPlanDaySheet extends StatefulWidget {
  final String dayKey;
  const EditMyPlanDaySheet({super.key, required this.dayKey});

  static Future<void> show(BuildContext context, String dayKey) =>
      _showSheet(context, EditMyPlanDaySheet(dayKey: dayKey));

  @override
  State<EditMyPlanDaySheet> createState() => _EditMyPlanDaySheetState();
}

class _EditMyPlanDaySheetState extends State<EditMyPlanDaySheet> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) _snack(context, _saveErrorMessage(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final gym = context.watch<GymProvider>();
    final exercises = gym.myPlan?.days[widget.dayKey]?.exercises ?? const <RoutineExercise>[];
    final title = AppFormat.titleCase(widget.dayKey);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Edit $title', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text)),
            const SizedBox(height: 8),
            if (exercises.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text('No exercises left on this day.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted)),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: exercises.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final ex = exercises[i];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(ex.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${ex.sets} sets × ${ex.reps} · rest ${ex.restSeconds}s'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Fewer sets',
                            onPressed: _busy || ex.sets <= 1
                                ? null
                                : () => _run(() => gym.updateMyPlanExercise(widget.dayKey, i, ex.copyWith(sets: ex.sets - 1))),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          IconButton(
                            tooltip: 'More sets',
                            onPressed: _busy || ex.sets >= 10
                                ? null
                                : () => _run(() => gym.updateMyPlanExercise(widget.dayKey, i, ex.copyWith(sets: ex.sets + 1))),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                          IconButton(
                            tooltip: 'Remove',
                            onPressed: _busy ? null : () => _run(() => gym.removeFromMyPlan(widget.dayKey, i)),
                            icon: Icon(Icons.delete_outline, color: AppColors.danger),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
          ],
        ),
      ),
    );
  }
}
