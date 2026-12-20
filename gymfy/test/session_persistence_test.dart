// Verifies that logged workout data actually persists to (and reads back from)
// the database, using an in-memory SQLite instance — no device needed.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymfy/features/workout/data/session_repository.dart';
import 'package:gymfy/features/workout/data/workout_repository.dart';
import 'package:gymfy/shared/database/app_database.dart';
import 'package:gymfy/shared/utils/dates.dart';
import 'package:gymfy/shared/utils/session_length.dart';

void main() {
  late AppDatabase db;
  late WorkoutRepository workout;
  late SessionRepository sessions;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    workout = WorkoutRepository(db);
    sessions = SessionRepository(db);

    // A session needs a day to belong to, and a logged set needs a real
    // exercise to reference (foreign keys are enforced).
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: 'barbell_bench_press',
            name: 'Barbell Bench Press',
            muscleIds: const ['chest', 'triceps'],
          ),
        );
  });

  tearDown(() async {
    await db.close();
  });

  test('logged sets persist and read back correctly', () async {
    final splitId = await workout.createSplit('PPL');
    final dayId = await workout.createDay(splitId, 'Push');
    final sessionId = await sessions.startSession(dayId: dayId, name: 'Push');

    await sessions.logSet(
      sessionId: sessionId,
      exerciseId: 'barbell_bench_press',
      setNumber: 1,
      weight: 60,
      reps: 10,
    );
    await sessions.logSet(
      sessionId: sessionId,
      exerciseId: 'barbell_bench_press',
      setNumber: 2,
      weight: 62.5,
      reps: 8,
    );

    final logged = await sessions.watchSessionSets(sessionId).first;

    expect(logged, hasLength(2));
    expect(logged[0].weight, 60);
    expect(logged[0].reps, 10);
    expect(logged[1].weight, 62.5);
    expect(logged[1].reps, 8);
  });

  test('finishing a session stamps completedAt', () async {
    final dayId = await workout.createDay(
      await workout.createSplit('PPL'),
      'Push',
    );
    final sessionId = await sessions.startSession(dayId: dayId, name: 'Push');

    final before = await sessions.watchSession(sessionId).first;
    expect(before!.completedAt, isNull);

    await sessions.completeSession(sessionId);

    final after = await sessions.watchSession(sessionId).first;
    expect(after!.completedAt, isNotNull);
  });

  group('finishing a workout left open', () {
    /// A session that started at [startedAt].
    Future<int> startedAt(DateTime startedAt) => db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            name: 'Push',
            startedAt: Value(startedAt),
          ),
        );

    test('a normal workout ends when Finish is tapped', () async {
      final start = DateTime(2026, 9, 14, 18);
      final now = start.add(const Duration(minutes: 90));
      final id = await startedAt(start);

      await sessions.completeSession(id, now: now);

      final session = await sessions.watchSession(id).first;
      expect(session!.completedAt, now);
      expect(
        sessionLength(session.startedAt, session.completedAt),
        const Duration(minutes: 90),
      );
    });

    test(
      'overnight, it stays on the day it was trained, length unknown',
      () async {
        // Trained Monday evening, phone put away without tapping Finish,
        // finished from Home on Tuesday. Stamping Tuesday would move the
        // streak day and claim a 26-hour workout on the summary, the year
        // grid and Health Connect.
        final start = DateTime(2026, 9, 14, 18);
        final now = start.add(const Duration(hours: 26));
        final id = await startedAt(start);

        await sessions.completeSession(id, now: now);

        final session = await sessions.watchSession(id).first;
        expect(session!.completedAt, isNotNull);
        expect(dateOnly(session.completedAt!), dateOnly(start));
        expect(sessionLength(session.startedAt, session.completedAt), isNull);
      },
    );

    test('a long but believable workout keeps its end', () async {
      final start = DateTime(2026, 9, 14, 18);
      final now = start.add(maxWorkoutDuration);
      final id = await startedAt(start);

      await sessions.completeSession(id, now: now);

      final session = await sessions.watchSession(id).first;
      expect(session!.completedAt, now);
    });
  });

  test('deleting a session cascades to its logged sets', () async {
    final dayId = await workout.createDay(
      await workout.createSplit('PPL'),
      'Push',
    );
    final sessionId = await sessions.startSession(dayId: dayId, name: 'Push');
    await sessions.logSet(
      sessionId: sessionId,
      exerciseId: 'barbell_bench_press',
      setNumber: 1,
      weight: 60,
      reps: 10,
    );

    await sessions.deleteSession(sessionId);

    // No sets should remain anywhere once the session is gone.
    final remaining = await db.select(db.loggedSets).get();
    expect(remaining, isEmpty);
  });
}
