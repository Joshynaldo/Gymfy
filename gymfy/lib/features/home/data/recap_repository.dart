import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../shared/data/current_day.dart';
import '../../../shared/database/app_database.dart';
import 'recap.dart';

part 'recap_repository.g.dart';

/// Feeds the Home tab's recap charts.
///
/// Reads every logged set once and hands the lot to [summariseRecap], which
/// applies each period's window. The same list also feeds the goals, the
/// totals and the reviews, so one query serves them all.
///
/// On older hardware this is the one place worth watching. It is a single
/// join with no per-row queries, and a few thousand sets is nothing for
/// SQLite — but it runs again whenever the log changes, and its rows are
/// turned into Dart objects on the UI isolate. So it reads only the seven
/// columns a [RecapSet] needs; see [watchAllSets].
class RecapRepository {
  RecapRepository(this._db);

  final AppDatabase _db;

  /// Every set from a completed session, with its date and muscles.
  ///
  /// Only completed sessions, matching the streak and the weekly totals: a
  /// workout you started and walked out of isn't training.
  ///
  /// Only the columns a [RecapSet] holds, not three whole rows per set. This
  /// stream re-runs when a tab that shows it comes back after sets were
  /// logged, in the same frame the tab starts sliding in; with an imported
  /// log of thousands of sets, building a full set, session and exercise
  /// object for each — and decoding the same exercise's muscle list once per
  /// set — was enough to stall that transition. Each exercise's muscles are
  /// now decoded once per emission.
  Stream<List<RecapSet>> watchAllSets() {
    final sets = _db.loggedSets;
    final sessions = _db.workoutSessions;
    final exercises = _db.exercises;

    final query =
        _db.selectOnly(sets).join([
          innerJoin(
            sessions,
            sessions.id.equalsExp(sets.sessionId) &
                sessions.completedAt.isNotNull(),
            useColumns: false,
          ),
          innerJoin(
            exercises,
            exercises.id.equalsExp(sets.exerciseId),
            useColumns: false,
          ),
        ])..addColumns([
          sets.sessionId,
          sets.exerciseId,
          sets.weight,
          sets.reps,
          sessions.completedAt,
          sessions.startedAt,
          exercises.muscleIds,
        ]);

    return query.watch().map((rows) {
      final musclesByExercise = <String, List<String>>{};
      return [
        for (final row in rows)
          () {
            final exerciseId = row.read(sets.exerciseId)!;
            return (
              // Dated by when the workout finished, so a session that ran past
              // midnight counts once, on the day it was completed — the same
              // day the streak and the weekly totals credit it to.
              date:
                  row.read(sessions.completedAt) ??
                  row.read(sessions.startedAt)!,
              sessionId: row.read(sets.sessionId)!,
              exerciseId: exerciseId,
              weight: row.read(sets.weight)!,
              reps: row.read(sets.reps)!,
              muscleIds: musclesByExercise[exerciseId] ??= $ExercisesTable
                  .$convertermuscleIds
                  .fromSql(row.read(exercises.muscleIds)!),
            );
          }(),
      ];
    });
  }
}

/// App-wide access to the [RecapRepository].
@Riverpod(keepAlive: true)
RecapRepository recapRepository(Ref ref) {
  return RecapRepository(ref.watch(appDatabaseProvider));
}

/// Every logged set, for the recap.
final recapSetsProvider = StreamProvider<List<RecapSet>>((ref) {
  return ref.watch(recapRepositoryProvider).watchAllSets();
});

/// The recap for one period. Recomputed when the log changes, not on a timer.
///
/// And when the date does ([currentDayProvider]): this provider lives as long
/// as the app, which is often left in the background overnight, and nothing
/// in the log changes at midnight. Reading the clock only when a set was saved
/// left the week card counting yesterday as today until the next workout.
final recapProvider = Provider.family<RecapSummary?, RecapPeriod>((
  ref,
  period,
) {
  ref.watch(currentDayProvider);
  final sets = ref.watch(recapSetsProvider).value;
  if (sets == null) return null;
  return summariseRecap(period: period, today: clock.now(), allSets: sets);
});
