import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/accent_color.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/database/app_database.dart';
import '../../../shared/models/equipment.dart';
import '../../../shared/utils/exercise_display.dart';
import '../../../shared/utils/exercise_search.dart';
import '../../../shared/utils/format.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/muscle_filter_bar.dart';
import '../../workout/data/workout_repository.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/fade_slide_in.dart';
import '../../../shared/widgets/exercise_thumbnail.dart';
import '../data/exercise_repository.dart';
import '../widgets/equipment_filter_sheet.dart';
import '../data/muscle_groups.dart';
import 'widgets/add_to_day_sheet.dart';
import '../../../shared/widgets/glass_app_bar.dart';
import '../../../shared/widgets/glass_scaffold.dart';
import '../../../app/theme/glass.dart';
import '../../../shared/widgets/lucide_icons.dart';

/// The Exercises tab: a searchable, filterable list of the whole exercise
/// library, read live from the database.
///
/// Search text, the selected muscle filter, and the current selection are
/// transient view state, so they live here in the widget (a
/// [ConsumerStatefulWidget]); the exercise data itself comes from Riverpod via
/// [exerciseListProvider].
class ExerciseLibraryScreen extends ConsumerStatefulWidget {
  const ExerciseLibraryScreen({super.key});

  @override
  ConsumerState<ExerciseLibraryScreen> createState() =>
      _ExerciseLibraryScreenState();
}

class _ExerciseLibraryScreenState extends ConsumerState<ExerciseLibraryScreen> {
  String _query = '';

  /// The muscles being filtered on. Empty means "All".
  final _muscleFilters = <String>{};

  /// The equipment being filtered on. Empty means "All".
  final _equipmentFilters = <Equipment>{};

  /// Exercise ids picked for a bulk "add to day".
  ///
  /// Ids rather than rows, so a selection survives the list re-sorting or an
  /// exercise being renamed underneath it. Empty means normal browsing mode —
  /// there's no separate "am I selecting?" flag to keep in sync.
  final _selected = <String>{};

  bool get _selecting => _selected.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final exercisesAsync = ref.watch(exerciseListProvider);

    // Computed here rather than inside the list's data callback: the app bar
    // is built first, so a field filled in further down would leave the chips
    // empty for that frame — and nothing would rebuild to correct it.
    //
    // Each bar is offered the options that survive the *other* filters, so
    // every chip on screen has results behind it. See `filterOptionsFor` for
    // why each facet excludes its own selection.
    final options = filterOptionsFor(
      exercisesAsync.value ?? const <Exercise>[],
      query: _query,
      muscleFilters: _muscleFilters,
      equipmentFilters: _equipmentFilters,
      l10n: l10n,
    );

    return GlassScaffold(
      appBar: _selecting
          ? GlassAppBar(
              leading: IconButton(
                icon: const Icon(LucideIcons.x),
                onPressed: () => setState(_selected.clear),
                tooltip: l10n.exercisesCancelSelection,
              ),
              title: Text(l10n.exercisesSelected(_selected.length)),
              actions: [
                IconButton(
                  icon: const Icon(LucideIcons.listPlus),
                  onPressed: _addSelectedToDay,
                  tooltip: l10n.exercisesAddToDayTooltip,
                ),
              ],
            )
          : GlassAppBar(
              title: Text(l10n.exercisesTitle),
              // In the bar, not at the top of the body. Two things follow from
              // that: the scrim that fades in on scroll covers the search field
              // too, so the list passes *under* one surface rather than under
              // a title and then behind a floating box; and the field cannot
              // scroll away, which on a screen whose whole purpose is finding
              // something would be the one control you always have to go back
              // for.
              bottom: _SearchHeader(
                onQuery: (value) => setState(() => _query = value),
                muscles: options.muscles,
                selected: _muscleFilters,
                onToggle: _toggleMuscle,
                onClear: () => setState(_muscleFilters.clear),
                // Leads the chips rather than sitting in the app bar: both
                // narrow the same list, so they read as one row of filters.
                // Only once there is more than one kind to choose between —
                // one kind is a label on the only answer there is.
                equipmentButton: options.equipment.length > 1
                    ? EquipmentFilterButton(
                        count: _equipmentFilters.length,
                        onPressed: () => showEquipmentFilterSheet(
                          context: context,
                          available: options.equipment,
                          selected: _equipmentFilters,
                          onToggle: _toggleEquipment,
                          onClear: () => setState(_equipmentFilters.clear),
                        ),
                      )
                    : null,
              ),
            ),
      body: (context) => exercisesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              l10n.exercisesLoadFailed('$error'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (all) {
          final filtered = all.where(_matches).toList();

          if (filtered.isEmpty) return const _NoMatches();
          return _CategorisedList(
            rows: _rowsFor(filtered),
            selected: _selected,
            selecting: _selecting,
            onToggle: _toggle,
          );
        },
      ),
      // Hidden while selecting: the app bar owns the actions then, and a FAB
      // for an unrelated action would just be in the way.
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _selecting
          ? null
          : AppButton(
              label: l10n.exercisesAddExercise,
              icon: LucideIcons.plus,
              expand: false,
              onPressed: () => context.go('/exercises/new'),
            ),
    );
  }

  void _toggleMuscle(String muscleId) {
    setState(() {
      if (!_muscleFilters.remove(muscleId)) _muscleFilters.add(muscleId);
    });
  }

  void _toggleEquipment(Equipment equipment) {
    setState(() {
      if (!_equipmentFilters.remove(equipment)) {
        _equipmentFilters.add(equipment);
      }
    });
  }

  /// Whether an exercise survives the search box and the muscle chips. The
  /// rules live in `shared/utils/exercise_search.dart` so the exercise picker
  /// filters identically.
  bool _matches(Exercise exercise) => matchesExerciseSearch(
    exercise,
    query: _query,
    muscleFilters: _muscleFilters,
    equipmentFilters: _equipmentFilters,
    l10n: context.l10n,
  );

  void _toggle(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  /// Flattens the categorised exercises into one list of rows.
  ///
  /// Flat so the list can stay lazy — only what's on screen is built, which is
  /// what keeps scrolling smooth on older hardware with seventy-eight of them.
  List<_Row> _rowsFor(List<Exercise> exercises) {
    return [
      for (final entry in groupExercises(
        exercises,
        (e) => e.muscleIds,
      ).entries) ...[
        _HeaderRow(group: entry.key, count: entry.value.length),
        for (final exercise in entry.value) _ExerciseRow(exercise: exercise),
      ],
    ];
  }

  Future<void> _addSelectedToDay() async {
    final ids = _selected.toList();
    final dayId = await showAddToDaySheet(context, count: ids.length);
    if (dayId == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final added = await ref
        .read(workoutRepositoryProvider)
        .addExercisesToDay(dayId, ids);

    setState(_selected.clear);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          addedToDayMessage(added: added, asked: ids.length, l10n: l10n),
        ),
      ),
    );
  }
}

/// The search box and the muscle chips, as the app bar's lower half.
///
/// A [PreferredSizeWidget] so the bar reserves room for it, which is also what
/// makes `barInsets` come out right for the list underneath: Scaffold measures
/// the whole bar, header included, and hands the body the number.
class _SearchHeader extends StatelessWidget implements PreferredSizeWidget {
  const _SearchHeader({
    required this.onQuery,
    required this.muscles,
    required this.selected,
    required this.onToggle,
    required this.onClear,
    this.equipmentButton,
  });

  final ValueChanged<String> onQuery;
  final List<String> muscles;
  final Set<String> selected;
  final ValueChanged<String> onToggle;
  final VoidCallback onClear;
  final Widget? equipmentButton;

  /// Added up rather than written down. An app bar sizes its bottom from this
  /// number alone, so any slack between it and the real content becomes a gap
  /// under the chips that nothing on screen explains — which is what the
  /// previous hand-kept 108 was, against 102 of content.
  @override
  Size get preferredSize =>
      const Size.fromHeight(_SearchField.height + filterBarHeight);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SearchField(onChanged: onQuery),
        MuscleFilterBar(
          muscles: muscles,
          selected: selected,
          onToggle: onToggle,
          onClear: onClear,
          leading: equipmentButton,
        ),
      ],
    );
  }
}

/// The search box: rounded, filled, and clearable.
class _SearchField extends StatefulWidget {
  const _SearchField({required this.onChanged});

  /// Two above, a 44 pill, ten below. Stated here so the app bar hosting it
  /// can add it up instead of remembering it.
  static const double height = 2 + 44 + 8;

  final ValueChanged<String> onChanged;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    widget.onChanged('');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final muted = theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: GlassSurface(
        // A pill rather than a rounded rectangle — it reads as a search field
        // on sight, before the magnifier is even noticed.
        borderRadius: BorderRadius.circular(22),
        // The material's own pane, not a filled Material input. An
        // InputDecoration fill is a flat colour, which on this theme is the one
        // opaque rectangle in a screen made of glass.
        tier: GlassTier.quiet,
        fallbackColor: theme.colorScheme.surfaceContainerHigh,
        child: SizedBox(
          height: 44,
          child: Row(
            children: [
              const SizedBox(width: 16),
              Icon(LucideIcons.search, size: 18, color: muted),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  style: theme.textTheme.bodyMedium,
                  onChanged: (value) {
                    widget.onChanged(value);
                    // Only to swap the clear button in and out — the query
                    // itself lives on the screen above.
                    setState(() {});
                  },
                  decoration: InputDecoration(
                    // Names the second thing it searches, which is otherwise
                    // invisible: "chest" finding the bench press looks like
                    // magic or a bug.
                    hintText: context.l10n.exercisesSearchHint,
                    hintStyle: theme.textTheme.bodyMedium?.copyWith(
                      color: muted,
                    ),
                    isDense: true,
                    // The pane is the field's edge and fill; the input inside
                    // it draws nothing of its own.
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              // Absent until there's something to clear, so the field stays
              // quiet while you're only reading.
              if (_controller.text.isNotEmpty)
                IconButton(
                  icon: Icon(LucideIcons.x, size: 17, color: muted),
                  visualDensity: VisualDensity.compact,
                  tooltip: context.l10n.exercisesClearSearch,
                  onPressed: _clear,
                ),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    );
  }
}

/// One entry in the flattened list: either a category heading or an exercise.
sealed class _Row {
  const _Row();
}

class _HeaderRow extends _Row {
  const _HeaderRow({required this.group, required this.count});

  final MuscleGroup group;
  final int count;
}

class _ExerciseRow extends _Row {
  const _ExerciseRow({required this.exercise});

  final Exercise exercise;
}

/// The library: cards under plain category headings.
class _CategorisedList extends StatefulWidget {
  const _CategorisedList({
    required this.rows,
    required this.selected,
    required this.selecting,
    required this.onToggle,
  });

  final List<_Row> rows;
  final Set<String> selected;
  final bool selecting;
  final ValueChanged<String> onToggle;

  @override
  State<_CategorisedList> createState() => _CategorisedListState();
}

class _CategorisedListState extends State<_CategorisedList> {
  /// Set by the first scroll, and never cleared.
  ///
  /// The rows on screen when the library opens settle in; every row after
  /// that — reached by scrolling, or brought back by scrolling up again — is
  /// simply there. A fling through a few hundred exercises should move the
  /// list, not set off a fade on each row it passes. Not state: nothing on
  /// screen changes when it flips, it only decides how rows built *later*
  /// arrive.
  bool _scrolled = false;

  /// Rows past this index start below the fold on any phone, so they would
  /// only ever be reached by scrolling anyway.
  static const _entranceRows = 14;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rows = widget.rows;
    final selected = widget.selected;
    final selecting = widget.selecting;
    final onToggle = widget.onToggle;

    return NotificationListener<ScrollUpdateNotification>(
      onNotification: (notification) {
        if (notification.depth == 0) _scrolled = true;
        return false;
      },
      child: ListView.builder(
        // Room to scroll the last card clear of the FAB, plus whatever the
        // floating navigation pill covers. Only the bottom: the screen has
        // already held its search header clear of the app bar.
        // Both insets: the list runs the full height of the screen and passes
        // under the bar at the top and the pill at the bottom, which is the
        // arrangement that gives either of them anything to blur.
        padding: const EdgeInsets.only(bottom: 96) + barInsets(context),
        itemCount: rows.length,
        itemBuilder: (context, index) {
          final row = rows[index];
          return FadeSlideIn(
            animate: !_scrolled && index < _entranceRows,
            child: switch (row) {
              _HeaderRow() => AppSectionHeader(
                title: row.group.localizedLabel(l10n),
                count: row.count,
                first: index == 0,
              ),
              _ExerciseRow() => AppTile(
                icon: exerciseIcon,
                // A still of the movement rather than the same dumbbell symbol
                // seventy-eight times. Recognising a lift by its shape is faster
                // than reading its name, which is the whole job of this list.
                leading: ExerciseThumbnail(
                  gifPath: row.exercise.gifPath,
                  selected: selected.contains(row.exercise.id),
                  // This is the list the detail screen is pushed from, so this is
                  // the still that flies up into the player there.
                  heroTag: exerciseHeroTag(row.exercise.id),
                ),
                title: row.exercise.name,
                subtitle: row.exercise.muscleIds
                    .map((id) => muscleLabel(id, l10n: l10n))
                    .join(' · '),
                titleTrailing: row.exercise.isCustom
                    ? const _CustomBadge()
                    : null,
                selected: selected.contains(row.exercise.id),
                // Long-press starts a selection; once one is running, a plain tap
                // toggles instead of navigating. Keeping tap as "open" until then
                // means browsing never costs an extra step.
                onTap: selecting
                    ? () => onToggle(row.exercise.id)
                    : () => context.go('/exercises/${row.exercise.id}'),
                onLongPress: selecting ? null : () => onToggle(row.exercise.id),
              ),
            },
          );
        },
      ),
    );
  }
}

/// Shown when the search and filters between them match nothing.
class _NoMatches extends StatelessWidget {
  const _NoMatches();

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
              LucideIcons.searchX,
              size: 56,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              context.l10n.exercisesNoMatchesTitle,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              context.l10n.exercisesNoMatchesMessage,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small "Custom" pill. Deliberately quiet — it labels a row, it isn't a
/// call to action.
class _CustomBadge extends ConsumerWidget {
  const _CustomBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = ref.watch(accentColorProvider);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        context.l10n.exercisesCustomBadge,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: accent),
      ),
    );
  }
}
