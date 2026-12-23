import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/app_setting.dart';
import '../models/body_measurement.dart';
import '../models/exercise.dart';
import '../models/goal.dart';
import '../models/progress_photo.dart';
import '../models/rest_timer.dart';
import '../models/tested_one_rm.dart';
import '../models/workout_log.dart';
import '../models/workout_plan.dart';
import 'repeated_plan_slots.dart';

part 'app_database.g.dart';

/// The app's single local SQLite database (via Drift).
///
/// Tables get added phase by phase. Whenever you add or change a table you
/// MUST bump [schemaVersion] and extend the [migration] below.
@DriftDatabase(
  tables: [
    Exercises,
    Splits,
    WorkoutDays,
    WorkoutDaySchedules,
    WorkoutExercises,
    WorkoutSessions,
    LoggedSets,
    SessionExercises,
    BodyMeasurements,
    ProgressPhotos,
    TestedOneRms,
    AppSettings,
    RestTimers,
    Goals,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// Builds a database on a caller-provided executor. Used by tests to run
  /// against an in-memory SQLite instance (no device / file needed).
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 30;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    // Fresh install: create every table that currently exists.
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // v1 shipped an empty database; v2 adds the exercises table. This keeps
      // any device that already ran Phase 1 working without a reinstall.
      if (from < 2) {
        await m.createTable(exercises);
      }
      // v3 adds the workout-plan tables (splits, days, planned exercises).
      if (from < 3) {
        await m.createTable(splits);
        await m.createTable(workoutDays);
        await m.createTable(workoutExercises);
      }
      // v4 adds the workout-log tables (sessions and their logged sets).
      if (from < 4) {
        await m.createTable(workoutSessions);
        await m.createTable(loggedSets);
      }
      // v5 added the calorie and habit tables. Neither is created any more:
      // v17 removed the habit tracker and v29 the calorie log, so a device
      // coming from v4 would only be building tables to drop them again.
      // v6 adds the body-measurements table.
      if (from < 6) {
        await m.createTable(bodyMeasurements);
      }
      // v7 adds the progress-photos table.
      if (from < 7) {
        await m.createTable(progressPhotos);
      }
      // v8 adds the manually tested one-rep maxes.
      if (from < 8) {
        await m.createTable(testedOneRms);
      }
      // v9 adds the key-value settings table.
      if (from < 9) {
        await m.createTable(appSettings);
      }
      // v10 adds per-exercise rest timer lengths.
      if (from < 10) {
        await m.createTable(restTimers);
      }
      // v11 adds user-created exercises. Both columns are additive with a
      // default of false, so every existing row keeps working untouched: the
      // whole seeded library reads as built-in and nothing is archived.
      if (from < 11) {
        await m.addColumn(exercises, exercises.isCustom);
        await m.addColumn(exercises, exercises.isArchived);
      }
      // v12 drops the push/pull/legs/core column. Exercises are described by
      // the muscles they train; a second, coarser grouping only invited
      // arguments about which bucket a lift belongs in.
      //
      // Raw SQL rather than drift's `alterTable`, deliberately: `alterTable`
      // rebuilds the table from the *current* Dart definition, so it copies
      // columns that later versions added and this one knows nothing about. A
      // device upgrading from v11 straight to v15 would rebuild the table
      // asking for `is_plate_loaded` before v15 had created it, and crash on
      // first launch. `DROP COLUMN` touches exactly the one column named here,
      // which is what a migration step should do.
      if (from < 12) {
        await customStatement('ALTER TABLE exercises DROP COLUMN category');
      }
      // v13 puts split days on weekdays. Nothing is scheduled to begin with, so
      // an upgrading device reads as "every day is a rest day" until the user
      // assigns some — the honest answer, since we can't guess their week.
      if (from < 13) {
        await m.createTable(workoutDaySchedules);
        await m.addColumn(splits, splits.isActive);
      }
      // v14 allows a rep *range* per planned exercise. The new column is
      // nullable and starts null, so every existing entry keeps its fixed
      // target and reads exactly as it did before.
      if (from < 14) {
        await m.addColumn(workoutExercises, workoutExercises.defaultRepsMax);
      }
      // v15 marks the barbell exercises so the log dialog can offer plate
      // stacking. The column defaults to false; the built-in library gets its
      // real values from the seed upsert on the very next launch, which runs
      // before any screen reads an exercise.
      if (from < 15) {
        await m.addColumn(exercises, exercises.isPlateLoaded);
      }
      // v16 adds progressive overload settings per planned exercise. All three
      // are off or unset to begin with, so nothing starts suggesting weights at
      // anyone without being switched on first.
      // v16 added the per-exercise overload settings. All raw SQL now, because
      // v19 and v20 removed these columns from the Dart schema — a device
      // coming from v15 still has to pass through the v16 that had them, and
      // `addColumn` can only add columns that still exist. They are dropped
      // again a few steps below.
      if (from < 16) {
        await customStatement(
          'ALTER TABLE workout_exercises '
          'ADD COLUMN overload_enabled INTEGER NOT NULL DEFAULT 0',
        );
        await customStatement(
          'ALTER TABLE workout_exercises ADD COLUMN overload_increment REAL',
        );
        await customStatement(
          'ALTER TABLE workout_exercises ADD COLUMN deload_after_weeks INTEGER',
        );
      }
      // v17 removes the habit tracker. The streak it existed for is now counted
      // from logged workouts instead, which is the thing this app is actually
      // about.
      //
      // This DELETES any habit history on the device — there is nowhere for it
      // to go, since nothing else in the app reads it. Entries go before habits
      // so the foreign key is never dangling, even mid-migration.
      if (from < 17) {
        await customStatement('DROP TABLE IF EXISTS habit_entries');
        await customStatement('DROP TABLE IF EXISTS habits');
      }
      // v18 allows a percentage increment instead of a fixed one. Nullable and
      // starting null, so every exercise keeps whatever it already had.
      if (from < 18) {
        await customStatement(
          'ALTER TABLE workout_exercises ADD COLUMN overload_percent REAL',
        );
      }
      // v19 moves "is overload on" from a per-exercise column to a single
      // app-wide setting. Nobody loses a preference: the column defaulted to
      // false and the setting defaults to on, so this switches suggestions on
      // rather than off — which is what the setting is for.
      if (from < 19) {
        await customStatement(
          'ALTER TABLE workout_exercises DROP COLUMN overload_enabled',
        );
      }
      // v20 finishes the move: the step size and the deload schedule are app
      // settings now too, so the last three per-exercise columns go. Nothing is
      // migrated across — the per-exercise values were only reachable through a
      // dialog that no longer exists, and the app-wide defaults are better
      // starting points than whatever one exercise happened to hold.
      if (from < 20) {
        for (final column in [
          'overload_increment',
          'overload_percent',
          'deload_after_weeks',
        ]) {
          await customStatement(
            'ALTER TABLE workout_exercises DROP COLUMN $column',
          );
        }
      }
      // v21 adds warm-up sets. Both columns are additive and default to
      // "nothing is a warm-up": every set already on the device stays a working
      // set, and no planned exercise suddenly grows ramp-up rows. That is the
      // safe direction — mistaking a working set for a warm-up would quietly
      // erase it from your progress charts.
      //
      // The set column is raw SQL now, for the same reason as v16: v26 replaced
      // it with `set_type` and removed it from the Dart schema, but a device
      // coming from v20 still has to pass through the v21 that had it — v26
      // reads it to know which sets were warm-ups before dropping it.
      if (from < 21) {
        await customStatement(
          'ALTER TABLE logged_sets ADD COLUMN is_warmup INTEGER NOT NULL '
          'DEFAULT 0 CHECK ("is_warmup" IN (0, 1))',
        );
        await m.addColumn(workoutExercises, workoutExercises.warmupSets);
      }
      // Per-exercise bar weight. Nullable and unset, so every existing row
      // keeps falling back to the gym-wide default for its unit — the
      // behaviour before this column existed.
      if (from < 22) {
        await m.addColumn(exercises, exercises.barWeightKg);
      }
      // v23 adds the user's own note per exercise. Nullable and unset, so
      // every existing row reads as "no note" — which is what it was.
      if (from < 23) {
        await m.addColumn(exercises, exercises.notes);
      }
      // v24 adds exercises measured in time rather than reps, and the
      // duration of a set. Both are additive and read as "nothing here is
      // timed": every existing exercise stays a rep exercise and every set
      // already logged keeps its reps. The built-in library gets its real
      // values from the seed upsert on the very next launch.
      if (from < 24) {
        await m.addColumn(exercises, exercises.isTimed);
        await m.addColumn(loggedSets, loggedSets.seconds);
      }
      // v25 records what each movement needs. Everything already on the
      // device lands in "other" — the honest answer, since nothing in an
      // existing row says which it is. The built-in library gets its real
      // values from the seed upsert on the very next launch, and a custom
      // exercise keeps "other" until its owner says otherwise.
      if (from < 25) {
        await m.addColumn(exercises, exercises.equipment);
      }
      // v26 is one migration for a whole round of features, so the parallel
      // work on them never fights over the schema:
      //
      // - Set types replace the warm-up boolean. Every old warm-up becomes a
      //   `warmup` and every other set `normal` — exactly what the boolean
      //   said, so no chart, PR or suggestion moves. The flag is copied before
      //   the column is dropped, in the same transaction, so there is no
      //   moment where a warm-up has been forgotten.
      // - RPE / RIR, superset groups, percent-of-1RM targets and the training
      //   block fields are all nullable and start null: every existing set is
      //   unrated, every planned exercise standalone with no percentage, and
      //   every split runs week after week, as before.
      // - The session running order is a new table. A session still in
      //   progress gets its day's plan copied in, so a workout left open across
      //   the update resumes with the same exercises. Finished sessions get
      //   nothing — their history is their logged sets, and today's plan is not
      //   what they did.
      //
      // Drift does not run `onUpgrade` in a transaction, and SQLite commits
      // each ALTER on its own. So this step is both: one transaction, so an
      // app killed halfway through rolls the whole step back, and every
      // statement safe to run twice, because `user_version` is only written
      // after `onUpgrade` returns — a kill in that gap reruns the step against
      // a database that already has it. Without both, a phone killed during
      // its first launch after the update would fail on "duplicate column" at
      // every launch after, and the only way out would be wiping the log.
      if (from < 26) {
        await transaction(() async {
          await _addColumnOnce(m, loggedSets, loggedSets.setType);
          await _addColumnOnce(m, loggedSets, loggedSets.rpe);
          await _addColumnOnce(m, loggedSets, loggedSets.rir);
          if (await _hasColumn('logged_sets', 'is_warmup')) {
            await customStatement(
              "UPDATE logged_sets SET set_type = 'warmup' WHERE is_warmup = 1",
            );
            await customStatement(
              'ALTER TABLE logged_sets DROP COLUMN is_warmup',
            );
          }

          await _addColumnOnce(
            m,
            workoutExercises,
            workoutExercises.supersetGroup,
          );
          await _addColumnOnce(
            m,
            workoutExercises,
            workoutExercises.targetPercent,
          );

          await _addColumnOnce(m, splits, splits.blockWeeks);
          await _addColumnOnce(m, splits, splits.deloadPercent);
          await _addColumnOnce(m, splits, splits.blockStartedAt);

          // Backfilled only when the table is new here: a rerun that finds it
          // already there must not copy the open session's plan in twice.
          if (!await _hasTable('session_exercises')) {
            await m.createTable(sessionExercises);
            await customStatement(
              'INSERT INTO session_exercises '
              '(session_id, exercise_id, position, workout_exercise_id) '
              'SELECT s.id, we.exercise_id, '
              'ROW_NUMBER() OVER (PARTITION BY s.id '
              'ORDER BY we.position, we.id) - 1, we.id '
              'FROM workout_sessions s '
              'JOIN workout_exercises we ON we.day_id = s.day_id '
              'WHERE s.completed_at IS NULL',
            );
          }
        });
      }
      // v27 adds goals. A new table and nothing else: no existing row changes,
      // and an upgrading device simply has no goals yet.
      //
      // Written like v26 — one transaction, and safe to run twice — for the
      // same reason: `user_version` is only written after `onUpgrade`
      // returns, so an app killed in that gap runs this step again against a
      // database that already has the table.
      if (from < 27) {
        await transaction(() async {
          if (!await _hasTable('goals')) await m.createTable(goals);
        });
      }
      // v28 gives each session's running order its own superset groups, so a
      // superset can be made during a workout — including a free one, or with
      // an exercise added mid-session, neither of which has a plan slot.
      //
      // Every existing entry takes its group from the plan slot it came from,
      // which is where the app read it until now, so nothing changes on
      // screen. The UPDATE runs whether or not the column was added just
      // now: a device coming from v25 gets the table from v26 above with this
      // column already in it, and its open session still needs the groups.
      // Only empty groups are filled, so a rerun after a kill finds nothing
      // left to do.
      if (from < 28) {
        await transaction(() async {
          await _addColumnOnce(
            m,
            sessionExercises,
            sessionExercises.supersetGroup,
          );
          await customStatement(
            'UPDATE session_exercises SET superset_group = '
            '(SELECT we.superset_group FROM workout_exercises we '
            'WHERE we.id = session_exercises.workout_exercise_id) '
            'WHERE superset_group IS NULL AND workout_exercise_id IS NOT NULL',
          );
        });
      }
      // v29 removes the calorie log. It is becoming an app of its own, and a
      // workout tracker that also half-tracks food did neither well.
      //
      // This DELETES any meals logged on the device — nothing else in the app
      // reads them. IF EXISTS because a device coming from before v5 never
      // had the table.
      if (from < 29) {
        await customStatement('DROP TABLE IF EXISTS calorie_entries');
      }
      // v30 lets a session say which exercise was swapped away, and drops
      // plan entries that exactly repeat another one in the same day.
      //
      // Existing entries all start as "not swapped away". That only matters to
      // a workout open during the update: an exercise already swapped away in
      // it is listed as unfinished until that workout ends.
      if (from < 30) {
        await transaction(() async {
          await _addColumnOnce(
            m,
            sessionExercises,
            sessionExercises.swappedAway,
          );
          await _dropRepeatedPlanSlots();
        });
      }
    },
    // SQLite doesn't enforce foreign keys unless we turn them on per
    // connection. We need them for the cascade deletes on the workout-plan
    // tables (deleting a split removes its days and their exercises).
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Removes the plan entries [repeatedPlanSlots] finds.
  ///
  /// Sessions that point at a repeat are moved to the entry it repeats, which
  /// has the same targets. By hand, because foreign keys are not enforced
  /// during a migration, so nothing would clear those links for us.
  Future<void> _dropRepeatedPlanSlots() async {
    final slots = await customSelect('SELECT * FROM workout_exercises').get();
    final repeats = repeatedPlanSlots([for (final s in slots) s.data]);
    for (final MapEntry(key: repeat, value: first) in repeats.entries) {
      await customStatement(
        'UPDATE session_exercises SET workout_exercise_id = ? '
        'WHERE workout_exercise_id = ?',
        [first, repeat],
      );
      await customStatement('DELETE FROM workout_exercises WHERE id = ?', [
        repeat,
      ]);
    }
  }

  /// Whether [table] currently has [column] on disk.
  ///
  /// A device that started before v4 created `logged_sets` from today's Dart
  /// definition, so it may already have `set_type` and never have had
  /// `is_warmup`; and a v26 step interrupted before `user_version` was written
  /// runs again over columns it already added. Asking is cheaper than crashing
  /// on a duplicate column.
  Future<bool> _hasColumn(String table, String column) async {
    final rows = await customSelect('PRAGMA table_info($table)').get();
    return rows.any((row) => row.data['name'] == column);
  }

  /// Whether a table called [name] exists on disk.
  Future<bool> _hasTable(String name) async {
    final rows = await customSelect(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [Variable.withString(name)],
    ).get();
    return rows.isNotEmpty;
  }

  /// Adds [column] to [table] unless an interrupted earlier run of the same
  /// migration step already did.
  Future<void> _addColumnOnce(
    Migrator m,
    TableInfo table,
    GeneratedColumn column,
  ) async {
    if (await _hasColumn(table.actualTableName, column.name)) return;
    await m.addColumn(table, column);
  }
}

/// Opens (and creates on first run) the on-device database file.
///
/// `drift_flutter` handles the platform details for us — the correct file
/// location and the bundled SQLite engine — so this stays a one-liner.
QueryExecutor _openConnection() {
  return driftDatabase(name: 'gymfy');
}

/// App-wide access to the database. Kept alive for the app's lifetime and
/// closed automatically when the provider is disposed.
///
/// Use it later with: `final db = ref.watch(appDatabaseProvider);`
@Riverpod(keepAlive: true)
AppDatabase appDatabase(Ref ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
}
