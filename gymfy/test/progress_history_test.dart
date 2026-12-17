// Verifies the progress history query: one point per session, correct top set,
// oldest first. Uses an in-memory database.

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymfy/features/progress/data/progress_repository.dart';
import 'package:gymfy/features/workout/data/session_repository.dart';
import 'package:gymfy/shared/database/app_database.dart';

void main() {
  late AppDatabase db;
  late ProgressRepository progress;
  late SessionRepository sessions;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    progress = ProgressRepository(db);
    sessions = SessionRepository(db);

    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: 'barbell_back_squat',
            name: 'Barbell Back Squat',
            muscleIds: const ['quads', 'glutes'],
          ),
        );
  });

  tearDown(() async {
    await db.close();
  });

  // Inserts a session with an explicit start date and returns its id.
  Future<int> sessionOn(DateTime date) {
    return db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(name: 'Legs', startedAt: Value(date)),
        );
  }

  test('one point per session, top set captured, oldest first', () async {
    final older = await sessionOn(DateTime(2026, 1, 1));
    final newer = await sessionOn(DateTime(2026, 1, 8));

    // Older session: heaviest set is 105 x 3.
    await sessions.logSet(
      sessionId: older,
      exerciseId: 'barbell_back_squat',
      setNumber: 1,
      weight: 100,
      reps: 5,
    );
    await sessions.logSet(
      sessionId: older,
      exerciseId: 'barbell_back_squat',
      setNumber: 2,
      weight: 105,
      reps: 3,
    );
    // Newer session: heaviest set is 110 x 5.
    await sessions.logSet(
      sessionId: newer,
      exerciseId: 'barbell_back_squat',
      setNumber: 1,
      weight: 110,
      reps: 5,
    );

    final history = await progress
        .watchExerciseHistory('barbell_back_squat')
        .first;

    expect(history, hasLength(2));
    expect(history[0].date, DateTime(2026, 1, 1));
    expect(history[0].topWeight, 105);
    expect(history[0].repsAtTop, 3);
    expect(history[1].topWeight, 110);
  });

  test('exercises with history lists only trained exercises', () async {
    final s = await sessionOn(DateTime(2026, 1, 1));
    await sessions.logSet(
      sessionId: s,
      exerciseId: 'barbell_back_squat',
      setNumber: 1,
      weight: 100,
      reps: 5,
    );

    final list = await progress.watchExercisesWithHistory().first;
    expect(list.map((e) => e.id), ['barbell_back_squat']);
  });

  group('exercises with history, on a long log', () {
    // It runs again whenever the Progress tab comes back after a set was
    // saved, and every row it reads is built into an object on the UI
    // isolate. It used to read one whole exercise row per working set ever
    // logged — thousands, on an imported history — to end up with a few dozen.
    late AppDatabase counted;
    late _SelectLog log;

    setUp(() async {
      log = _SelectLog();
      counted = AppDatabase.forTesting(
        NativeDatabase.memory().interceptWith(log),
      );
      for (final (id, name) in [
        ('deadlift', 'Deadlift'),
        ('barbell_back_squat', 'Barbell Back Squat'),
        ('pull_up', 'Pull-up'),
      ]) {
        await counted
            .into(counted.exercises)
            .insert(
              ExercisesCompanion.insert(
                id: id,
                name: name,
                muscleIds: const [],
              ),
            );
      }
      final session = await counted
          .into(counted.workoutSessions)
          .insert(WorkoutSessionsCompanion.insert(name: 'Imported'));
      final logged = SessionRepository(counted);
      for (var i = 0; i < 300; i++) {
        await logged.logSet(
          sessionId: session,
          exerciseId: i.isEven ? 'deadlift' : 'barbell_back_squat',
          setNumber: i + 1,
          weight: 100,
          reps: 5,
        );
      }
      // Warm-ups alone don't give an exercise a chart.
      await logged.logSet(
        sessionId: session,
        exerciseId: 'pull_up',
        setNumber: 301,
        weight: 0,
        reps: 5,
        setType: SetType.warmup,
      );
    });

    tearDown(() => counted.close());

    test('reads the exercises, not every set', () async {
      log.rows.clear();

      final list = await ProgressRepository(
        counted,
      ).watchExercisesWithHistory().first;

      // The same answer, in the same order...
      expect(list.map((e) => e.name), ['Barbell Back Squat', 'Deadlift']);
      // ...from two rows rather than three hundred.
      expect(log.rows, [2]);
    });

    test('still updates when a first working set gives one a chart', () async {
      final progress = ProgressRepository(counted);
      final answers = <List<String>>[];
      final subscription = progress.watchExercisesWithHistory().listen(
        (list) => answers.add([for (final e in list) e.id]),
      );
      addTearDown(subscription.cancel);
      await pumpEventQueue();

      final session = await counted
          .into(counted.workoutSessions)
          .insert(WorkoutSessionsCompanion.insert(name: 'Back'));
      await SessionRepository(counted).logSet(
        sessionId: session,
        exerciseId: 'pull_up',
        setNumber: 1,
        weight: 0,
        reps: 8,
      );
      await pumpEventQueue();

      expect(answers.last, ['barbell_back_squat', 'deadlift', 'pull_up']);
    });
  });
}

/// Records how many rows each select hands back.
class _SelectLog extends QueryInterceptor {
  final rows = <int>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final result = await executor.runSelect(statement, args);
    rows.add(result.length);
    return result;
  }
}
