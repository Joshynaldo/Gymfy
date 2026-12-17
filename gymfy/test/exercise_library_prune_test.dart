// Built-in exercises that leave the library.
//
// The seed upsert only ever adds and updates rows, so an exercise taken off
// the built-in list used to stay in the library forever. Seeding now tidies
// up after it: a lift nobody touched is deleted, and one with any history, a
// plan, a goal or a tested max is archived instead, so the history keeps its
// name and nothing pointing at it breaks.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymfy/features/exercises/data/exercise_repository.dart';
import 'package:gymfy/features/exercises/data/exercise_seed_data.dart';
import 'package:gymfy/shared/database/app_database.dart';

void main() {
  late AppDatabase db;
  late ExerciseRepository repo;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = ExerciseRepository(db);
    await repo.seed();
  });

  tearDown(() => db.close());

  /// A built-in row as an older version of the app would have left it: not
  /// custom, and no longer in [exerciseSeedData].
  Future<void> retired(String id) => db
      .into(db.exercises)
      .insert(
        ExercisesCompanion.insert(
          id: id,
          name: 'Retired $id',
          muscleIds: const ['chest'],
        ),
      );

  Future<Exercise?> row(String id) => (db.select(
    db.exercises,
  )..where((e) => e.id.equals(id))).getSingleOrNull();

  Future<int> session() => db
      .into(db.workoutSessions)
      .insert(WorkoutSessionsCompanion.insert(name: 'Push'));

  test('the retired ids really are gone from the seed list', () {
    final seeded = {for (final e in exerciseSeedData) e.id.value};
    for (final id in ['old_untouched', 'old_logged', 'old_planned']) {
      expect(seeded, isNot(contains(id)));
    }
  });

  test('a retired exercise nobody used is deleted', () async {
    await retired('old_untouched');

    await repo.seed();

    expect(await row('old_untouched'), isNull);
  });

  test(
    'a retired exercise with logged sets is archived, not deleted',
    () async {
      await retired('old_logged');
      final sessionId = await session();
      await db
          .into(db.loggedSets)
          .insert(
            LoggedSetsCompanion.insert(
              sessionId: sessionId,
              exerciseId: 'old_logged',
              setNumber: 1,
            ),
          );

      await repo.seed();

      final kept = await row('old_logged');
      expect(kept, isNotNull);
      expect(kept!.isArchived, isTrue);
      expect(kept.name, 'Retired old_logged');
      final active = await repo.watchActiveExercises().first;
      expect(active.map((e) => e.id), isNot(contains('old_logged')));
    },
  );

  test('a retired exercise that is only in a session is archived', () async {
    await retired('old_in_session');
    final sessionId = await session();
    await db
        .into(db.sessionExercises)
        .insert(
          SessionExercisesCompanion.insert(
            sessionId: sessionId,
            exerciseId: 'old_in_session',
          ),
        );

    await repo.seed();

    expect((await row('old_in_session'))!.isArchived, isTrue);
  });

  test('a retired exercise that is only in a plan is archived', () async {
    await retired('old_planned');
    final splitId = await db
        .into(db.splits)
        .insert(SplitsCompanion.insert(name: 'PPL'));
    final dayId = await db
        .into(db.workoutDays)
        .insert(WorkoutDaysCompanion.insert(splitId: splitId, name: 'Push'));
    await db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            dayId: dayId,
            exerciseId: 'old_planned',
          ),
        );

    await repo.seed();

    expect((await row('old_planned'))!.isArchived, isTrue);
  });

  test('a goal, a tested max or a rest length keeps it as well', () async {
    // These three cascade on delete: deleting the exercise would quietly
    // delete what the user set up for it.
    await retired('old_goal');
    await retired('old_max');
    await retired('old_rest');
    await db
        .into(db.goals)
        .insert(
          GoalsCompanion.insert(
            kind: 'lift',
            target: 100,
            exerciseId: const Value('old_goal'),
          ),
        );
    await db
        .into(db.testedOneRms)
        .insert(
          TestedOneRmsCompanion.insert(
            exerciseId: 'old_max',
            weightKg: 100,
            testedOn: DateTime(2026, 1, 1),
          ),
        );
    await db
        .into(db.restTimers)
        .insert(
          RestTimersCompanion.insert(exerciseId: 'old_rest', seconds: 90),
        );

    await repo.seed();

    for (final id in ['old_goal', 'old_max', 'old_rest']) {
      expect((await row(id))!.isArchived, isTrue, reason: id);
    }
    expect(await db.select(db.goals).get(), hasLength(1));
    expect(await db.select(db.testedOneRms).get(), hasLength(1));
    expect(await db.select(db.restTimers).get(), hasLength(1));
  });

  test('custom exercises are never touched', () async {
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: 'custom_my_lift',
            name: 'My Lift',
            muscleIds: const ['chest'],
            isCustom: const Value(true),
          ),
        );

    await repo.seed();

    final mine = await row('custom_my_lift');
    expect(mine, isNotNull);
    expect(mine!.isArchived, isFalse);
  });

  test('a built-in exercise that comes back is active again', () async {
    // Archived because it left the list once; the list now has it again.
    final id = exerciseSeedData.first.id.value;
    await (db.update(db.exercises)..where((e) => e.id.equals(id))).write(
      const ExercisesCompanion(isArchived: Value(true)),
    );

    await repo.seed();

    expect((await row(id))!.isArchived, isFalse);
  });

  test('the tidy-up runs even when the seed list has not changed', () async {
    // A restored backup from an older version brings the retired rows back
    // while the stored fingerprint already matches, so the upsert is skipped.
    await retired('old_untouched');
    await retired('old_logged');
    final sessionId = await session();
    await db
        .into(db.loggedSets)
        .insert(
          LoggedSetsCompanion.insert(
            sessionId: sessionId,
            exerciseId: 'old_logged',
            setNumber: 1,
          ),
        );

    await repo.seed();

    expect(await row('old_untouched'), isNull);
    expect((await row('old_logged'))!.isArchived, isTrue);
  });

  test('every seeded exercise stays active', () async {
    await repo.seed();

    final active = await repo.watchActiveExercises().first;
    expect(active.length, exerciseSeedData.length);
  });
}
