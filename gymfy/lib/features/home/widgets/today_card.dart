// Material exports an animation curve also named `Split`; hide it so `Split`
// here unambiguously means our Drift row class.
import 'package:flutter/material.dart' hide Split;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../l10n/l10n.dart';
import '../../../shared/data/current_day.dart';
import '../../../shared/database/app_database.dart';
import '../../../shared/utils/format.dart';
import '../../../shared/utils/weekday.dart';
import '../../workout/data/session_repository.dart';
import '../../workout/data/workout_repository.dart';
import '../../workout/widgets/free_workout.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../app/theme/motion.dart';
import '../../../shared/widgets/lucide_icons.dart';

/// The centrepiece of the Home tab: what today is.
///
/// Four states, and each says something different about what to do next:
/// no active split, a rest day, today's workout, and a workout already running.
/// "Rest" is the absence of a scheduled day rather than something stored, so
/// this can never disagree with the schedule.
class TodayCard extends ConsumerWidget {
  const TodayCard({super.key, this.today});

  /// Overridable so tests can pick a weekday instead of depending on when they
  /// happen to run — a card that only passes on Tuesdays isn't a test.
  final DateTime? today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The app's idea of today, not the clock's, so the card is built again
    // when Gymfy comes back on a new day. Home stays built behind the other
    // tabs and in the background, and nothing in the database changes at
    // midnight: read off the clock here, Monday's "Push · Start workout" was
    // still on screen on Tuesday morning, and starting it began Monday's day.
    final DateTime date = today ?? ref.watch(currentDayProvider);
    final weekday = date.weekday;
    final l10n = context.l10n;

    final splitAsync = ref.watch(activeSplitProvider);
    final activeSplit = splitAsync.value;
    final dayAsync = ref.watch(dayForWeekdayProvider(weekday));

    final day = dayAsync.value;
    // The day's exercises are a second query that only starts once the day is
    // known. Waited for as well: drawn before it answered, the workout card
    // said "No exercises yet" with an "Add exercises" button for a frame or
    // two, then grew into the real list — on every app start.
    final exercisesAsync = day == null
        ? null
        : ref.watch(dayExercisesProvider(day.id));

    // Still waiting on a first answer. An error counts as an answer, so a
    // failed query cannot pin the card on its placeholder.
    bool waiting(AsyncValue<Object?>? value) =>
        value != null && !value.hasValue && !value.hasError;

    // The four states, each with a key naming it. The key is what lets the
    // switcher below tell "the same card with new numbers" from "a different
    // card" — without one it would cross-fade every time the volume ticked.
    final (String state, Widget card) = switch (null) {
      // Held back until every query the card reads has answered, rather than
      // flashing "Rest day", "No active split" or an empty day and correcting
      // itself a frame later. The card then appears once, at its real size.
      _
          when dayAsync.isLoading ||
              waiting(splitAsync) ||
              waiting(exercisesAsync) =>
        ('loading', const _CardShell(child: SizedBox(height: 96))),
      _ when activeSplit == null => (
        'no-split',
        _MessageCard(
          weekday: weekday,
          icon: LucideIcons.circleHelp,
          title: l10n.homeTodayNoSplitTitle,
          // Names what the Workout tab now asks for, so the two screens agree.
          message: l10n.homeTodayNoSplitMessage,
          actionLabel: l10n.homeTodayNoSplitAction,
          onAction: () => context.go('/workout'),
          footer: const _FreeWorkoutFooter(),
        ),
      ),
      _ when day == null => (
        'rest',
        _MessageCard(
          weekday: weekday,
          icon: LucideIcons.moon,
          title: l10n.homeTodayRestTitle,
          message: l10n.homeTodayRestMessage(activeSplit.name),
          footer: const _FreeWorkoutFooter(),
        ),
      ),
      _ => (
        'workout',
        _WorkoutCard(weekday: weekday, split: activeSplit, day: day),
      ),
    };

    // This card is the first thing on the Home tab and it changes underneath
    // you: the split loads, a workout starts, the day rolls over. Swapping the
    // contents between two frames reads as a glitch — as though the screen had
    // been showing the wrong thing and corrected itself. Crossing over, at the
    // size it needs, reads as the card knowing something new.
    return AnimatedSize(
      duration: motionOf(context, AppDurations.standard),
      curve: AppCurves.settle,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: motionOf(context, AppDurations.standard),
        switchInCurve: AppCurves.settle,
        switchOutCurve: AppCurves.exit,
        // The default stacks the outgoing child under the incoming one and
        // sizes to the largest. Inside an AnimatedSize that fights the resize,
        // so the outgoing card is taken out of the layout and only painted.
        //
        // Pinned to the top at its *own* height, not stretched over the new
        // card's box. `Positioned.fill` forced the old card into the new one's
        // size while it faded: a rest-day card leaving as a taller workout
        // card arrived was laid out stretched, and a workout card leaving for
        // a shorter one overflowed its box for the length of the fade. The
        // AnimatedSize around this clips whatever hangs below.
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [
            for (final child in previous)
              Positioned(top: 0, left: 0, right: 0, child: child),
            ?current,
          ],
        ),
        child: KeyedSubtree(key: ValueKey(state), child: card),
      ),
    );
  }
}

/// Today's training day: what's planned, and one button to get started.
class _WorkoutCard extends ConsumerWidget {
  const _WorkoutCard({
    required this.weekday,
    required this.split,
    required this.day,
  });

  final int weekday;
  final Split split;
  final WorkoutDay day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final planned = ref.watch(dayExercisesProvider(day.id)).value ?? const [];
    final running = ref.watch(inProgressSessionProvider).value;

    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Heading(weekday: weekday, trailing: split.name),
          const SizedBox(height: 10),
          // The largest word on the tab. It is the answer to the question the
          // app is opened to ask, and the two tracked caps above it are what
          // let it be this size without the card needing a title as well.
          Text(day.name, style: theme.textTheme.headlineMedium),
          const SizedBox(height: 20),
          if (planned.isEmpty)
            Text(
              l10n.homeTodayNoExercises,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            for (final p in planned)
              Padding(
                padding: const EdgeInsets.only(bottom: 11),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.exercise.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      formatSetTarget(
                        p.entry.defaultSets,
                        p.entry.defaultReps,
                        p.entry.defaultRepsMax,
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 13),
          if (running != null)
            // Resuming rather than offering a second Start: two live sessions
            // would split one workout's sets across both.
            AppButton(
              label: l10n.homeTodayResume(running.name),
              icon: LucideIcons.play,
              onPressed: () => context.go('/workout/session/${running.id}'),
            )
          else if (planned.isNotEmpty)
            AppButton(
              label: l10n.homeTodayStart,
              icon: LucideIcons.play,
              onPressed: () => _start(context, ref),
            )
          else
            AppButton(
              label: l10n.homeTodayAddExercises,
              icon: LucideIcons.plus,
              kind: AppButtonKind.secondary,
              onPressed: () =>
                  context.go('/workout/split/${split.id}/day/${day.id}'),
            ),
        ],
      ),
    );
  }

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final router = GoRouter.of(context);
    final sessionId = await ref
        .read(sessionRepositoryProvider)
        .startSession(dayId: day.id, name: day.name);
    router.go('/workout/session/$sessionId');
  }
}

/// The rest-day and no-split states: a short explanation, optionally with the
/// one action that fixes it.
class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.weekday,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.footer,
  });

  final int weekday;
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Shown under everything else, full width.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Heading(weekday: weekday),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(icon, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: theme.textTheme.headlineSmall),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (onAction != null) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ),
          ],
          if (footer != null) ...[const SizedBox(height: 16), footer!],
        ],
      ),
    );
  }
}

/// The way to train on a day the plan has nothing for: start a free workout,
/// or resume the one already running.
///
/// Resume wins for the same reason it does on the workout card — two live
/// sessions would split one workout's sets across both — and because a free
/// workout started on a rest day would otherwise have no way back from Home.
class _FreeWorkoutFooter extends ConsumerWidget {
  const _FreeWorkoutFooter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = ref.watch(inProgressSessionProvider).value;
    final l10n = context.l10n;

    if (running != null) {
      return AppButton(
        label: l10n.homeTodayResume(running.name),
        icon: LucideIcons.play,
        onPressed: () => context.go('/workout/session/${running.id}'),
      );
    }
    return AppButton(
      label: l10n.homeTodayStartEmpty,
      icon: LucideIcons.zap,
      // Secondary: on a rest day, resting is the plan. This is for the day
      // you train anyway, and it should not shout over the message above.
      kind: AppButtonKind.secondary,
      onPressed: () => startFreeWorkout(context, ref),
    );
  }
}

/// The weekday, with the split name on the right when there is one.
class _Heading extends StatelessWidget {
  const _Heading({required this.weekday, this.trailing});

  final int weekday;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      letterSpacing: 1,
    );

    return Row(
      children: [
        Text(
          weekdayName(weekday, l10n: context.l10n).toUpperCase(),
          style: style,
        ),
        if (trailing != null) ...[
          const Spacer(),
          Flexible(
            child: Text(
              trailing!.toUpperCase(),
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // AppCard, not a bare Material Card. Home was the last tab still drawing
    // its own surfaces, so its centrepiece missed the glass pane, the press
    // scale and the highlight every other card in the app has.
    // Twenty-two, not sixteen: this is the one card on the tab with a heading,
    // a list and an action in it, and at sixteen the button crowds its own
    // edge. The rest of the app's cards stay at their own padding.
    return AppCard(padding: const EdgeInsets.all(22), child: child);
  }
}
