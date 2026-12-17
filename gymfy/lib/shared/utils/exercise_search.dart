// Filtering the exercise library by free text and by muscle.
//
// Lives in `shared` because two screens need exactly the same rules: the
// Exercises tab and the multi-select picker that adds exercises to a workout
// day. Duplicating the logic would let the two drift apart, and "the library
// found it but the picker didn't" is a confusing bug to be on the wrong end of.
//
// It is also hot code: every keystroke runs it over the whole library, about
// 300 built-in exercises plus the user's own. So what a search compares
// against — a name in lower case, a muscle's label in lower case — is worked
// out once and remembered, rather than rebuilt as fresh strings for every
// exercise on every keystroke. On an
// older phone that rebuilding was tens of thousands of short-lived strings
// per search, and the typing lagged behind the fingers.

import 'package:flutter/foundation.dart' show setEquals;

import '../../l10n/l10n.dart';
import '../database/app_database.dart';
import '../models/equipment.dart';
import 'exercise_display.dart';

/// What searching needs from one exercise, worked out the first time it is
/// searched and kept with the row.
///
/// Drift hands out a new row object whenever the data changes, so a renamed
/// exercise arrives as a new object and gets new keys. Nothing here can go
/// stale.
final Expando<_SearchKeys> _searchKeys = Expando('exercise search keys');

class _SearchKeys {
  _SearchKeys(Exercise exercise)
    : name = exercise.name.toLowerCase(),
      equipment = Equipment.parse(exercise.equipment);

  final String name;
  final Equipment equipment;
}

_SearchKeys _keysOf(Exercise exercise) =>
    _searchKeys[exercise] ??= _SearchKeys(exercise);

/// Lower-cased muscle labels, by language and then by muscle id. The key ''
/// holds the English names every search matches whatever the language.
///
/// Small and bounded — eighteen muscles in two languages — so it is simply
/// kept for the life of the app.
final Map<String, Map<String, String>> _lowerLabels = {};

String _lowerLabel(String muscleId, AppLocalizations? l10n) =>
    (_lowerLabels[l10n?.localeName ?? ''] ??= {})[muscleId] ??= muscleLabel(
      muscleId,
      l10n: l10n,
    ).toLowerCase();

/// Whether [exercise] matches an already trimmed, lower-cased [needle].
bool _matchesNeedle(Exercise exercise, String needle, AppLocalizations? l10n) {
  if (needle.isEmpty || _keysOf(exercise).name.contains(needle)) return true;
  // Searching by muscle: "delt" finds the lateral raise even though the word
  // never appears in its name.
  for (final muscleId in exercise.muscleIds) {
    if (_lowerLabel(muscleId, null).contains(needle)) return true;
    if (l10n != null && _lowerLabel(muscleId, l10n).contains(needle)) {
      return true;
    }
  }
  return false;
}

/// Whether [exercise] survives a free-text [query] and a set of [muscleFilters].
///
/// The two combine with AND (a search *within* a filtered set), but several
/// muscle filters combine with OR: picking Chest and Triceps asks for "anything
/// that trains either", which is how you build a push day. Requiring both would
/// answer a question almost nobody has, and would usually return nothing.
///
/// An empty [query] and an empty [muscleFilters] both mean "no restriction".
///
/// With [l10n], a muscle also matches by its name in that language, so
/// "Schulter" finds the lateral raise on a German phone. The English names
/// match either way: exercise names stay English, and people search in the
/// words they see on them.
bool matchesExerciseSearch(
  Exercise exercise, {
  required String query,
  required Set<String> muscleFilters,
  Set<Equipment> equipmentFilters = const {},
  AppLocalizations? l10n,
}) {
  final matchesQuery = _matchesNeedle(
    exercise,
    query.trim().toLowerCase(),
    l10n,
  );

  final matchesMuscle =
      muscleFilters.isEmpty || exercise.muscleIds.any(muscleFilters.contains);

  // Equipment ORs within itself for the same reason muscles do: picking
  // Dumbbell and Bodyweight asks "what can I do in a hotel room", which is a
  // real question. It ANDs against the others — "dumbbell chest work" is a
  // search within a filtered set.
  final matchesEquipment =
      equipmentFilters.isEmpty ||
      equipmentFilters.contains(_keysOf(exercise).equipment);

  return matchesQuery && matchesMuscle && matchesEquipment;
}

/// Every kind of equipment that appears in [exercises], in enum order.
///
/// Enum order rather than alphabetical: these six are a fixed, small set, and
/// a bar whose chips move around as the library is filtered is a bar you have
/// to re-read every time.
List<Equipment> equipmentIn(Iterable<Exercise> exercises) {
  final present = {for (final e in exercises) _keysOf(e).equipment};
  return Equipment.values.where(present.contains).toList();
}

/// The options each filter bar should offer, given what the other filters
/// have already narrowed things to.
///
/// This is the part worth being careful about. Each facet's options are
/// computed from everything *except its own* selection — so picking "Chest"
/// narrows the equipment chips to what chest work actually needs, while the
/// muscle chips keep offering the other muscles. Computing both from the
/// fully filtered set instead would be the obvious implementation and would
/// be useless: muscle filters OR together, so after picking Chest the only
/// muscle left in the results is Chest, and every other chip would vanish the
/// instant you touched one. You could never pick a second.
///
/// What it buys is the promise in the feature's name: every chip on screen
/// has results behind it. Tap Cable and the machine-only muscles go; there is
/// no combination you can reach that shows an empty list.
///
/// Pass the same [l10n] the list is filtered with, so a query in the app's
/// language ("Brust") narrows the chips exactly as it narrows the list.
({List<String> muscles, List<Equipment> equipment}) filterOptionsFor(
  Iterable<Exercise> exercises, {
  required String query,
  required Set<String> muscleFilters,
  required Set<Equipment> equipmentFilters,
  AppLocalizations? l10n,
}) {
  final result = searchExercises(
    exercises,
    query: query,
    muscleFilters: muscleFilters,
    equipmentFilters: equipmentFilters,
    l10n: l10n,
  );
  return (muscles: result.muscles, equipment: result.equipment);
}

/// One search, whole: the exercises that survive it, and the options each
/// filter bar should offer alongside them.
typedef ExerciseSearchResult = ({
  List<Exercise> matches,
  List<String> muscles,
  List<Equipment> equipment,
});

/// The list [matchesExerciseSearch] would leave, plus the chips
/// [filterOptionsFor] would offer, in a single pass over [exercises].
///
/// One pass instead of three: the query — the expensive part — is checked
/// once per exercise, and both facets and the list are read off that answer.
///
/// Exercises in [exclude] are left out of everything, chips included, so a
/// muscle chip can never offer a list made only of hidden exercises.
ExerciseSearchResult searchExercises(
  Iterable<Exercise> exercises, {
  required String query,
  required Set<String> muscleFilters,
  required Set<Equipment> equipmentFilters,
  Set<String> exclude = const {},
  AppLocalizations? l10n,
}) {
  final needle = query.trim().toLowerCase();
  final matches = <Exercise>[];
  // A selected option always stays on its bar, even when the *other* facet
  // has narrowed it out of the results. Otherwise the chip you just tapped
  // could disappear under your finger, leaving a filter that is still
  // applied and no longer visible anywhere — the worst state a filter bar
  // can be in, because there is nothing left to tap to undo it.
  final muscles = <String>{...muscleFilters};
  final equipment = <Equipment>{...equipmentFilters};

  for (final exercise in exercises) {
    if (exclude.contains(exercise.id)) continue;
    if (!_matchesNeedle(exercise, needle, l10n)) continue;

    final kind = _keysOf(exercise).equipment;
    final byMuscle =
        muscleFilters.isEmpty || exercise.muscleIds.any(muscleFilters.contains);
    final byEquipment =
        equipmentFilters.isEmpty || equipmentFilters.contains(kind);

    // Each facet is offered what survives everything *but* itself — see
    // [filterOptionsFor].
    if (byEquipment) muscles.addAll(exercise.muscleIds);
    if (byMuscle) equipment.add(kind);
    if (byMuscle && byEquipment) matches.add(exercise);
  }

  return (
    matches: matches,
    muscles: muscles.toList()..sort(),
    equipment: equipment.toList()..sort((a, b) => a.index.compareTo(b.index)),
  );
}

/// Remembers the last [searchExercises] and hands its answer back for as long
/// as nothing it depends on has changed.
///
/// A screen rebuilds for plenty of reasons that have nothing to do with the
/// search — a row ticked, the keyboard sliding in — and each would otherwise
/// filter the whole library again to arrive at the same list.
///
/// The library is compared by identity: the provider hands out a new list
/// whenever the table changes, and the same list otherwise. The filters are
/// compared by value, because screens keep them in sets they change in place.
class ExerciseSearchMemo {
  Iterable<Exercise>? _exercises;
  String _query = '';
  Set<String> _muscleFilters = const {};
  Set<Equipment> _equipmentFilters = const {};
  Set<String> _exclude = const {};
  String? _locale;
  ExerciseSearchResult? _result;

  /// [searchExercises], or its last answer if it would be the same one.
  ExerciseSearchResult search(
    Iterable<Exercise> exercises, {
    required String query,
    required Set<String> muscleFilters,
    required Set<Equipment> equipmentFilters,
    Set<String> exclude = const {},
    AppLocalizations? l10n,
  }) {
    final locale = l10n?.localeName;
    final last = _result;
    if (last != null &&
        identical(exercises, _exercises) &&
        query == _query &&
        locale == _locale &&
        setEquals(muscleFilters, _muscleFilters) &&
        setEquals(equipmentFilters, _equipmentFilters) &&
        setEquals(exclude, _exclude)) {
      return last;
    }

    _exercises = exercises;
    _query = query;
    _locale = locale;
    // Copies: comparing against the caller's own set next time would always
    // find it unchanged, since it is the same object.
    _muscleFilters = {...muscleFilters};
    _equipmentFilters = {...equipmentFilters};
    _exclude = {...exclude};
    return _result = searchExercises(
      exercises,
      query: query,
      muscleFilters: muscleFilters,
      equipmentFilters: equipmentFilters,
      exclude: exclude,
      l10n: l10n,
    );
  }
}

/// Every muscle that actually appears in [exercises], sorted, for building the
/// filter chips.
///
/// Derived from the data rather than from a fixed list, so a chip is never
/// offered that would return nothing — and a muscle used only by a custom
/// exercise still gets one.
List<String> musclesIn(Iterable<Exercise> exercises) {
  return <String>{for (final e in exercises) ...e.muscleIds}.toList()..sort();
}
