// Material exports an animation curve also named `Split`; hide it so `Split`
// here unambiguously means our Drift row class.
import 'package:flutter/material.dart' hide Split;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/accent_color.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/database/app_database.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/name_prompt_dialog.dart';
import '../data/workout_repository.dart';
import '../../../shared/widgets/glass_app_bar.dart';
import '../../../shared/widgets/glass_scaffold.dart';
import '../../../app/theme/glass.dart';
import '../../../shared/widgets/glass_dialog.dart';
import '../../../shared/widgets/lucide_icons.dart';

/// Managing your programmes: every split you've made, which one is active, and
/// the buttons to create or delete one.
///
/// A separate screen from the Workout tab on purpose. The tab answers "what am I
/// training?" and only ever shows the active split; this screen answers "which
/// programmes do I have?", which is a rarer question and shouldn't sit between
/// you and your workout.
class SplitListScreen extends ConsumerWidget {
  const SplitListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final splitsAsync = ref.watch(splitListProvider);

    return GlassScaffold(
      appBar: GlassAppBar(
        title: Text(context.l10n.workoutSplitsTitle),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.notebookText),
            tooltip: context.l10n.workoutBrowsePrograms,
            onPressed: () => context.go('/workout/programs'),
          ),
        ],
      ),
      body: (context) => splitsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              context.l10n.workoutSplitsLoadFailed('$error'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (splits) {
          if (splits.isEmpty) return const _EmptyState();
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 88) + barInsets(context),
            itemCount: splits.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) => _SplitTile(split: splits[index]),
          );
        },
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: AppButton(
        label: context.l10n.workoutNewSplit,
        icon: LucideIcons.plus,
        expand: false,
        onPressed: () => createSplit(context, ref),
      ),
    );
  }
}

/// Prompts for a split name and creates it. Does nothing if cancelled.
///
/// Shared with the Workout tab, which offers the same action from its empty
/// state and its split switcher.
Future<void> createSplit(BuildContext context, WidgetRef ref) async {
  final name = await showNamePromptDialog(
    context,
    title: context.l10n.workoutNewSplit,
    label: context.l10n.workoutSplitNameLabel,
    hint: context.l10n.workoutSplitNameHint,
  );
  if (name == null) return;

  await ref.read(workoutRepositoryProvider).createSplit(name);
}

class _SplitTile extends ConsumerWidget {
  const _SplitTile({required this.split});

  final Split split;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = ref.watch(accentColorProvider);

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: accent.withValues(alpha: 0.15),
        child: Icon(LucideIcons.calendarRange, color: accent),
      ),
      title: Row(
        children: [
          Flexible(child: Text(split.name, overflow: TextOverflow.ellipsis)),
          // Which programme drives "today" is otherwise invisible from here,
          // and it's the first thing you want to check when the Home tab shows
          // the wrong workout.
          if (split.isActive) ...[
            const SizedBox(width: 8),
            _ActiveBadge(accent: accent),
          ],
        ],
      ),
      trailing: IconButton(
        icon: const Icon(LucideIcons.trash2),
        tooltip: context.l10n.workoutDeleteSplitTooltip,
        onPressed: () => _confirmDelete(context, ref, split),
      ),
      onTap: () => context.go('/workout/split/${split.id}'),
    );
  }
}

/// A quiet "Active" pill on the split that's currently being followed.
class _ActiveBadge extends StatelessWidget {
  const _ActiveBadge({required this.accent});

  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        context.l10n.commonActive,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: accent),
      ),
    );
  }
}

/// Confirms then deletes a split (cascading to its days/exercises).
Future<void> _confirmDelete(
  BuildContext context,
  WidgetRef ref,
  Split split,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      return GlassDialog(
        title: Text(context.l10n.workoutDeleteTitle(split.name)),
        content: Text(context.l10n.workoutDeleteSplitMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.commonDelete),
          ),
        ],
      );
    },
  );

  if (confirmed != true) return;

  await ref.read(workoutRepositoryProvider).deleteSplit(split.id);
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
              LucideIcons.calendarRange,
              size: 64,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.workoutNoSplitsTitle,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.workoutNoSplitsMessage,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
