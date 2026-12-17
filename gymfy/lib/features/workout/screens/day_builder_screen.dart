import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/accent_color.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/database/app_database.dart';
import '../../../shared/utils/format.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_chip.dart';
import '../../../shared/widgets/app_picker.dart';
import '../../../shared/widgets/exercise_thumbnail.dart';
import '../../../shared/widgets/number_wheel.dart';
import '../../overload/data/percent_target.dart' show formatPercent;
import '../../programs/data/training_plan_repository.dart';
import '../../programs/widgets/percent_target_picker.dart';
import '../data/session_repository.dart';
import '../data/supersets.dart';
import '../data/workout_repository.dart';
import 'widgets/exercise_picker.dart';
import '../../../shared/widgets/glass_app_bar.dart';
import '../../../shared/widgets/glass_scaffold.dart';
import '../../../app/theme/glass.dart';
import '../../../shared/widgets/glass_dialog.dart';
import '../../../shared/widgets/lucide_icons.dart';

/// The day builder: the exercises planned for one day, each with default
/// sets × reps. You can add exercises from the library, edit their targets,
/// drag them into order, pair neighbours into supersets, and remove them.
class DayBuilderScreen extends ConsumerWidget {
  const DayBuilderScreen({super.key, required this.dayId});

  final int dayId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dayAsync = ref.watch(dayProvider(dayId));
    final exercisesAsync = ref.watch(dayExercisesProvider(dayId));

    final title = dayAsync.value?.name ?? context.l10n.workoutDayFallbackTitle;

    return GlassScaffold(
      appBar: GlassAppBar(title: Text(title)),
      body: (context) => exercisesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              context.l10n.workoutDayLoadFailed('$error'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (planned) {
          if (planned.isEmpty) {
            return const _EmptyState();
          }
          return _PlannedList(dayId: dayId, dayName: title, planned: planned);
        },
      ),
      // Centred rather than tucked into the right-hand corner: it is the only
      // floating control on the screen, and a corner is where you put one of
      // several. The pill below it is centred too, so an off-centre button
      // between them read as a mistake.
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: AppButton(
        label: context.l10n.workoutAddExercises,
        icon: LucideIcons.plus,
        expand: false,
        onPressed: () => _addExercises(context, ref),
      ),
    );
  }

  Future<void> _addExercises(BuildContext context, WidgetRef ref) async {
    final ids = await showExercisePicker(context);
    if (ids == null || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final added = await ref
        .read(workoutRepositoryProvider)
        .addExercisesToDay(dayId, ids);

    // Exercises already in the day are skipped, so a flat "4 added" would
    // sometimes be a lie.
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          addedToDayMessage(added: added, asked: ids.length, l10n: l10n),
        ),
      ),
    );
  }
}

/// The day's exercises, in an order you can drag.
///
/// Stateful for one reason: the order on screen has to change in the same
/// frame as the drop. The list arrives from the database, and the new order
/// only comes back once the write and the re-query have both run on drift's
/// background isolate — several frames later, more on an older phone. Drawn
/// straight from the stream, the dropped row snapped back to where it came
/// from and then jumped to where you put it. The session's own reorder sheet
/// keeps a local order for the same reason.
class _PlannedList extends ConsumerStatefulWidget {
  const _PlannedList({
    required this.dayId,
    required this.dayName,
    required this.planned,
  });

  final int dayId;

  /// Snapshotted into a session started from here.
  final String dayName;

  /// As the database has it.
  final List<PlannedExercise> planned;

  @override
  ConsumerState<_PlannedList> createState() => _PlannedListState();
}

class _PlannedListState extends ConsumerState<_PlannedList> {
  /// The order just dropped, until the database catches up with it.
  List<PlannedExercise>? _dropped;

  @override
  void didUpdateWidget(_PlannedList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final dropped = _dropped;
    if (dropped == null || identical(widget.planned, oldWidget.planned)) {
      return;
    }

    final fresh = {for (final p in widget.planned) p.entry.id: p};
    final sameExercises =
        fresh.length == dropped.length &&
        dropped.every((p) => fresh.containsKey(p.entry.id));

    if (!sameExercises || _sameOrder(widget.planned, dropped)) {
      // Either the write has landed — the database's list is the truth
      // again, superset tidy-up included — or exercises were added or
      // removed, which a stale local order must not hide.
      _dropped = null;
    } else {
      // A list from before the write: keep the dropped order, but take
      // everything else from it, so an edit made meanwhile still shows.
      _dropped = [for (final p in dropped) fresh[p.entry.id]!];
    }
  }

  void _reorder(List<PlannedExercise> current, int from, int to) {
    final moved = [...current];
    moved.insert(to, moved.removeAt(from));
    setState(() => _dropped = moved);
    ref.read(workoutRepositoryProvider).reorderDayExercises(widget.dayId, [
      for (final p in moved) p.entry.id,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final planned = _dropped ?? widget.planned;

    // Where each exercise sits within its superset, if it is in one.
    final blocks = supersetBlocks(planned, (p) => p.entry.supersetGroup);
    final placeOf = <int, _SupersetPlace>{
      for (final block in blocks)
        if (block.length > 1)
          for (final (i, p) in block.indexed)
            p.entry.id: (first: i == 0, last: i == block.length - 1),
    };

    // Reorderable, with the drag on a handle rather than a long press on the
    // whole row: a tap on the row already opens its targets, and a long press
    // that sometimes edits and sometimes drags is a gesture nobody can
    // predict.
    return ReorderableListView.builder(
      // It had no padding at all: on a glass theme the list now runs the
      // full height of the screen, so it has to clear the bars itself. The
      // extra at the foot is room for the floating Add button.
      padding: const EdgeInsets.only(bottom: 80) + barInsets(context),
      buildDefaultDragHandles: false,
      // At the top, full width, in the accent — the shape the design gives
      // the one thing a screen is for. It was a text button in the app bar,
      // which is where you put an action you are not sure anyone wants; this
      // is the whole point of the screen.
      header: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: _StartButton(dayId: widget.dayId, dayName: widget.dayName),
      ),
      itemCount: planned.length,
      onReorderItem: (from, to) => _reorder(planned, from, to),
      itemBuilder: (context, index) {
        final item = planned[index];
        return _PlannedExerciseTile(
          key: ValueKey(item.entry.id),
          index: index,
          planned: item,
          dayExercises: planned.length,
          superset: placeOf[item.entry.id],
          hasPrevious: index > 0,
          hasNext: index < planned.length - 1,
          linkedToPrevious:
              index > 0 &&
              placeOf.containsKey(item.entry.id) &&
              !placeOf[item.entry.id]!.first,
          linkedToNext:
              placeOf.containsKey(item.entry.id) &&
              !placeOf[item.entry.id]!.last,
        );
      },
    );
  }
}

/// Whether [a] and [b] hold the same exercises in the same order.
bool _sameOrder(List<PlannedExercise> a, List<PlannedExercise> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].entry.id != b[i].entry.id) return false;
  }
  return true;
}

/// Start workout — or, while one is already running, the way back to it.
///
/// Resume rather than a second Start, exactly as on Home's Today card: two
/// live sessions would split one workout's sets across both, and the older
/// one would drop out of Home, the notification and the watch until the newer
/// one was finished, then come back as if nothing had happened.
class _StartButton extends ConsumerWidget {
  const _StartButton({required this.dayId, required this.dayName});

  final int dayId;
  final String dayName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = ref.watch(inProgressSessionProvider).value;

    if (running != null) {
      return AppButton(
        label: context.l10n.workoutResumeWorkout(running.name),
        icon: LucideIcons.play,
        onPressed: () => context.go('/workout/session/${running.id}'),
      );
    }
    return AppButton(
      label: context.l10n.workoutStartWorkout,
      icon: LucideIcons.play,
      onPressed: () => _start(context, ref),
    );
  }

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final sessions = ref.read(sessionRepositoryProvider);
    // Asked again at the tap, not left to the label: the button can be drawn
    // before the running session has loaded, and a second Start is exactly
    // what the label is there to prevent.
    final running = await sessions.watchInProgressSession().first;
    final id =
        running?.id ?? await sessions.startSession(dayId: dayId, name: dayName);
    if (!context.mounted) return;
    context.go('/workout/session/$id');
  }
}

/// Where an exercise sits in its superset.
typedef _SupersetPlace = ({bool first, bool last});

/// What the superset button on a row can do.
enum _SupersetAction { withPrevious, withNext, leave }

class _PlannedExerciseTile extends ConsumerWidget {
  const _PlannedExerciseTile({
    super.key,
    required this.index,
    required this.planned,
    required this.dayExercises,
    required this.superset,
    required this.hasPrevious,
    required this.hasNext,
    required this.linkedToPrevious,
    required this.linkedToNext,
  });

  /// Position in the list, which the drag handle reports.
  final int index;

  final PlannedExercise planned;

  /// How many exercises the day holds, for the "apply to every exercise"
  /// option. Passed down rather than re-watched here: the list already has it,
  /// and a per-row watch would be the same query once per row.
  final int dayExercises;

  /// Null when the exercise stands alone.
  final _SupersetPlace? superset;

  final bool hasPrevious;
  final bool hasNext;

  /// Already in one superset with the exercise above / below.
  final bool linkedToPrevious;
  final bool linkedToNext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final accent = ref.watch(accentColorProvider);
    final entry = planned.entry;
    final exercise = planned.exercise;
    final place = superset;
    final canLink =
        (hasPrevious && !linkedToPrevious) || (hasNext && !linkedToNext);

    final tile = ListTile(
      leading: ExerciseThumbnail(gifPath: exercise.gifPath),
      title: Text(exercise.name),
      // Separate facts joined by a bullet rather than one sentence: each is a
      // message of its own, and the last two are often absent.
      subtitle: Text(
        [
          l10n.workoutPlannedSetsReps(
            entry.defaultSets,
            formatRepTarget(entry.defaultReps, entry.defaultRepsMax),
          ),
          // Only mentioned when there are some — "0 warm-ups" on every cable
          // curl would be noise on the row it least belongs to.
          if (entry.warmupSets > 0)
            l10n.workoutPlannedWarmups(entry.warmupSets),
          if (entry.targetPercent != null)
            l10n.workoutPlannedPercent(
              formatPercent(entry.targetPercent!, l10n: l10n),
            ),
        ].join(' • '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Hidden on a one-exercise day, where there is nothing to pair with.
          if (canLink || place != null)
            IconButton(
              icon: Icon(
                LucideIcons.link,
                color: place != null ? accent : null,
              ),
              tooltip: l10n.workoutSuperset,
              visualDensity: VisualDensity.compact,
              onPressed: () => _editSuperset(context, ref),
            ),
          IconButton(
            icon: const Icon(LucideIcons.trash2),
            tooltip: l10n.workoutRemoveExerciseTooltip,
            visualDensity: VisualDensity.compact,
            onPressed: () => ref
                .read(workoutRepositoryProvider)
                .removePlannedExercise(entry.id),
          ),
          ReorderableDragStartListener(
            index: index,
            child: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Icon(
                LucideIcons.gripHorizontal,
                semanticLabel: l10n.workoutDragToReorder,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
      onTap: () => _editSetsReps(context, ref),
    );

    // A superset's rows share a rule down their left edge and a label over
    // the first, and lose the divider between them — the same "these go
    // together" the active workout draws, so a plan and the session it
    // becomes look alike.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (place != null && place.first)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Row(
              children: [
                Icon(LucideIcons.link, size: 14, color: accent),
                const SizedBox(width: 5),
                // Wraps rather than running off the edge: in German, or at a
                // large text size, the caps line is wider than the screen.
                Flexible(
                  child: Text(
                    l10n.workoutSupersetRestAfterLast,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (place == null)
          tile
        else
          Container(
            margin: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: accent.withValues(alpha: 0.55),
                  width: 2,
                ),
              ),
            ),
            child: tile,
          ),
        if (hasNext && !linkedToNext) const Divider(height: 1),
      ],
    );
  }

  /// Offers the superset edits that make sense for this row.
  Future<void> _editSuperset(BuildContext context, WidgetRef ref) async {
    final action = await showOptionPicker<_SupersetAction>(
      context: context,
      title: context.l10n.workoutSuperset,
      options: [
        if (hasPrevious && !linkedToPrevious)
          (
            value: _SupersetAction.withPrevious,
            label: context.l10n.workoutSupersetWithAbove,
            subtitle: null,
          ),
        if (hasNext && !linkedToNext)
          (
            value: _SupersetAction.withNext,
            label: context.l10n.workoutSupersetWithBelow,
            subtitle: null,
          ),
        if (superset != null)
          (
            value: _SupersetAction.leave,
            label: context.l10n.workoutSupersetLeave,
            subtitle: null,
          ),
      ],
      selected: null,
    );
    if (action == null) return;

    final repository = ref.read(workoutRepositoryProvider);
    final id = planned.entry.id;
    await switch (action) {
      _SupersetAction.withPrevious => repository.supersetWithPrevious(id),
      _SupersetAction.withNext => repository.supersetWithNext(id),
      _SupersetAction.leave => repository.leaveSuperset(id),
    };
  }

  Future<void> _editSetsReps(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final result = await showDialog<_SetsRepsResult>(
      context: context,
      builder: (context) => _SetsRepsDialog(
        initialSets: planned.entry.defaultSets,
        initialReps: planned.entry.defaultReps,
        initialRepsMax: planned.entry.defaultRepsMax,
        initialWarmups: planned.entry.warmupSets,
        otherExercises: dayExercises - 1,
        exercise: planned.exercise,
        initialPercent: planned.entry.targetPercent,
      ),
    );
    if (result == null) return;

    // The percentage belongs to this exercise alone, even under "Save to
    // all": 75 % of a squat max says nothing about a cable fly.
    if (result.percent != planned.entry.targetPercent) {
      await ref
          .read(trainingPlanRepositoryProvider)
          .setTargetPercent(planned.entry.id, result.percent);
    }

    final repository = ref.read(workoutRepositoryProvider);
    if (!result.applyToAll) {
      await repository.updatePlannedExercise(
        planned.entry.id,
        sets: result.sets,
        reps: result.reps,
        repsMax: result.repsMax,
        warmupSets: result.warmups,
      );
      return;
    }

    final changed = await repository.updateAllPlannedExercises(
      planned.entry.dayId,
      sets: result.sets,
      reps: result.reps,
      repsMax: result.repsMax,
      warmupSets: result.warmups,
    );
    // Said out loud because it is the one edit here that changes rows you
    // weren't looking at — several of them may be scrolled off screen.
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.workoutUpdatedExercises(changed))),
    );
  }
}

/// What the sets/reps dialog hands back.
typedef _SetsRepsResult = ({
  int sets,
  int reps,
  int? repsMax,
  int warmups,
  bool applyToAll,
  double? percent,
});

/// Wheel index 0 is the value 1: these wheels count from one, because zero
/// sets of zero reps is not a plan.
String _oneBased(int index) => '${index + 1}';

// Allowed ranges for the sets/reps wheels (both start at 1).
const _maxSets = 15;
const _maxReps = 50;

/// Highest planned warm-up count offered. Five is already a long ramp-up; the
/// session lets you log more than planned anyway, so this caps the *plan*, not
/// what you can actually do.
const _maxWarmups = 5;

/// Edits the default sets and reps for a planned exercise using two scroll
/// wheels. Owns its scroll controllers via a [StatefulWidget] so they're
/// disposed at the right time.
class _SetsRepsDialog extends StatefulWidget {
  const _SetsRepsDialog({
    required this.initialSets,
    required this.initialReps,
    required this.initialRepsMax,
    required this.initialWarmups,
    required this.otherExercises,
    this.exercise,
    this.initialPercent,
  });

  final int initialSets;
  final int initialReps;

  /// Null when the exercise currently has a fixed target rather than a range.
  final int? initialRepsMax;

  /// How many ramp-up sets are planned. Zero for most exercises.
  final int initialWarmups;

  /// How many *other* exercises the day holds.
  ///
  /// Zero hides the "apply to every exercise" option entirely: on a one-exercise
  /// day it would be a checkbox that changes nothing, which is worse than an
  /// absent one.
  final int otherExercises;

  /// The exercise being edited, for the percentage-of-1RM picker. Null hides
  /// the picker.
  final Exercise? exercise;

  /// The stored percentage-of-1RM target, or null for none.
  final double? initialPercent;

  @override
  State<_SetsRepsDialog> createState() => _SetsRepsDialogState();
}

class _SetsRepsDialogState extends State<_SetsRepsDialog> {
  // Wheel index 0 == value 1, so the initial index is (value - 1), clamped in
  // case stored data ever falls outside the wheel's range.
  late final _setsController = FixedExtentScrollController(
    initialItem: widget.initialSets.clamp(1, _maxSets) - 1,
  );
  late final _repsController = FixedExtentScrollController(
    initialItem: widget.initialReps.clamp(1, _maxReps) - 1,
  );
  // Opens on a sensible range rather than at 1 when the switch is first turned
  // on: a couple of reps above the minimum is what people mean by "8–12".
  late final _repsMaxController = FixedExtentScrollController(
    initialItem:
        (widget.initialRepsMax ?? widget.initialReps + 4).clamp(1, _maxReps) -
        1,
  );

  late bool _useRange = widget.initialRepsMax != null;

  late int _warmups = widget.initialWarmups.clamp(0, _maxWarmups);

  late double? _percent = widget.initialPercent;

  @override
  void dispose() {
    _setsController.dispose();
    _repsController.dispose();
    _repsMaxController.dispose();
    super.dispose();
  }

  void _submit({bool applyToAll = false}) {
    Navigator.of(context).pop((
      sets: _setsController.selectedItem + 1,
      reps: _repsController.selectedItem + 1,
      // The repository drops a max that isn't above the minimum, so scrolling
      // the top below the bottom quietly means "no range" rather than saving
      // something backwards.
      repsMax: _useRange ? _repsMaxController.selectedItem + 1 : null,
      warmups: _warmups,
      applyToAll: applyToAll,
      percent: _percent,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return GlassDialog(
      title: Text(l10n.workoutSetsRepsTitle),
      // Scrollable because the content genuinely can exceed the space: three
      // wheels, a switch, six warm-up chips and the apply-to-all row already
      // overflow a short dialog, and a large system font size makes that worse
      // rather than better. An AlertDialog does not scroll its content on its
      // own — it clips it and paints the overflow stripe.
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: NumberWheel(
                    label: l10n.workoutWheelSets,
                    controller: _setsController,
                    itemCount: _maxSets,
                    labelAt: _oneBased,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NumberWheel(
                    // The label changes with the mode, so the left wheel never
                    // silently means two different things.
                    label: _useRange
                        ? l10n.workoutWheelFrom
                        : l10n.workoutWheelReps,
                    controller: _repsController,
                    itemCount: _maxReps,
                    labelAt: _oneBased,
                  ),
                ),
                if (_useRange) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: NumberWheel(
                      label: l10n.workoutWheelTo,
                      controller: _repsMaxController,
                      itemCount: _maxReps,
                      labelAt: _oneBased,
                    ),
                  ),
                ],
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.workoutRepRange),
              value: _useRange,
              onChanged: (value) => setState(() => _useRange = value),
            ),
            // Chips rather than a fourth wheel: nobody plans nine warm-ups, and
            // three cramped wheels plus a fourth would be unreadable on a phone.
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                l10n.workoutWarmupSets,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (var n = 0; n <= _maxWarmups; n++)
                  AppChip(
                    label: '$n',
                    selected: _warmups == n,
                    onTap: () => setState(() => _warmups = n),
                  ),
              ],
            ),
            // Not for timed exercises: a percentage of a one-rep max means
            // nothing for a plank.
            if (widget.exercise case final exercise?
                when !exercise.isTimed) ...[
              const SizedBox(height: 16),
              PercentTargetPicker(
                exercise: exercise,
                value: _percent,
                onChanged: (value) => setState(() => _percent = value),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        // Hidden on a one-exercise day, where it would do exactly what Save
        // does and only raise a moment's doubt about the difference.
        if (widget.otherExercises > 0)
          TextButton(
            onPressed: () => _submit(applyToAll: true),
            // Carries the count, because this is the one action here that
            // changes rows you cannot see — several may be scrolled off the
            // screen. "Save to all" on its own hides how much is about to
            // change.
            //
            // Deliberately a TextButton beside the filled Save. Both are one
            // tap now, so the only thing keeping the wider action from being
            // hit by accident is that it looks secondary and says what it does.
            child: Text(l10n.workoutSaveToAll(widget.otherExercises + 1)),
          ),
        FilledButton(onPressed: _submit, child: Text(l10n.commonSave)),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              LucideIcons.dumbbell,
              size: 64,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.workoutDayEmptyTitle,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.workoutDayEmptyMessage,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
