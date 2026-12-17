// The recap against a real log: the personal records it counts, the day it
// thinks it is, and how much its query reads.
//
// recap_test.dart pins the arithmetic with hand-built sets. These go through
// the database and the providers, because each of the bugs they guard lived
// in the wiring rather than in the maths: a second, looser rule for records,
// a clock read once, and three whole rows read per set.

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymfy/features/home/data/recap.dart';
import 'package:gymfy/features/home/data/recap_repository.dart';
import 'package:gymfy/features/progress/widgets/recap_section.dart';
import 'package:gymfy/features/workout/data/personal_records.dart';
import 'package:gymfy/features/workout/data/session_repository.dart';
import 'package:gymfy/shared/data/current_day.dart';
import 'package:gymfy/shared/database/app_database.dart';

import 'support/default_accent.dart';

/// Counts what every select hands back, so a test can tell a narrow query
/// from one that reads the whole table to keep a few columns of it.
class _SelectLog extends QueryInterceptor {
  final selects = <({int rows, int columns})>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final rows = await executor.runSelect(statement, args);
    selects.add((
      rows: rows.length,
      columns: rows.isEmpty ? 0 : rows.first.length,
    ));
    return rows;
  }
}

/// Inserts the exercises the tests log against.
Future<void> _seedExercises(AppDatabase db) async {
  for (final (id, name, muscles) in [
    ('barbell_bench_press', 'Barbell Bench Press', ['chest', 'triceps']),
    ('barbell_back_squat', 'Barbell Back Squat', ['quads', 'glutes']),
  ]) {
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(id: id, name: name, muscleIds: muscles),
        );
  }
}

/// A finished workout of five-rep sets of [exercise], one per entry of
/// [sets]: its weight and type. Returns the session's id.
Future<int> _workout(
  AppDatabase db, {
  required DateTime finished,
  required List<(double, SetType)> sets,
  String exercise = 'barbell_bench_press',
}) async {
  final id = await db
      .into(db.workoutSessions)
      .insert(
        WorkoutSessionsCompanion.insert(
          name: 'Push',
          startedAt: Value(finished.subtract(const Duration(hours: 1))),
          completedAt: Value(finished),
        ),
      );
  final log = SessionRepository(db);
  for (var i = 0; i < sets.length; i++) {
    final (weight, type) = sets[i];
    await log.logSet(
      sessionId: id,
      exerciseId: exercise,
      setNumber: i + 1,
      weight: weight,
      reps: 5,
      setType: type,
    );
  }
  return id;
}

/// A first bench session: three warm-ups ramping up, then three working sets.
const _firstSession = [
  (20.0, SetType.warmup),
  (40.0, SetType.warmup),
  (60.0, SetType.warmup),
  (70.0, SetType.normal),
  (70.0, SetType.normal),
  (70.0, SetType.normal),
];

void main() {
  group('personal records in the recap', () {
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      await _seedExercises(db);
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          ...defaultDisplayOverrides,
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: RecapSection())),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a first session ramping up sets no records', (tester) async {
      // The recap used to count every set heavier than the one before, warm-ups
      // included: 40, 60 and 70 each "beat" the set before them, and the card
      // said three records where the workout summary listed none.
      await _workout(
        db,
        finished: DateTime.now().subtract(const Duration(days: 2)),
        sets: _firstSession,
      );

      await pump(tester);

      expect(find.text('sessions in the last week'), findsOneWidget);
      expect(find.textContaining('personal record'), findsNothing);
    });

    testWidgets('counts what the workout summaries counted', (tester) async {
      final first = await _workout(
        db,
        finished: DateTime.now().subtract(const Duration(days: 2)),
        sets: _firstSession,
      );
      final second = await _workout(
        db,
        finished: DateTime.now().subtract(const Duration(days: 1)),
        sets: const [
          (72.5, SetType.normal),
          (75.0, SetType.normal),
          (77.5, SetType.normal),
        ],
      );
      // What each workout's summary listed. Three climbing sets are one
      // heavier weight and one better estimate — plus, here, a bigger session
      // — not one record per set.
      final records = PersonalRecordsRepository(db);
      var summarised = 0;
      for (final session in [first, second]) {
        for (final exercise in await records.recordsForSession(session)) {
          summarised += exercise.records.length;
        }
      }
      expect(summarised, 3);

      await pump(tester);

      expect(find.text('sessions • 3 personal records'), findsOneWidget);
    });
  });

  group('the recap and the calendar', () {
    test('a new day moves the week along without a new set', () async {
      // Monday evening, with a workout just finished.
      var now = DateTime(2026, 8, 24, 20);
      await withClock(Clock(() => now), () async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        try {
          await _seedExercises(db);
          await _workout(
            db,
            finished: DateTime(2026, 8, 24, 19),
            sets: const [(100.0, SetType.normal)],
          );
          container.listen(recapProvider(RecapPeriod.week), (_, _) {});
          await container.read(recapSetsProvider.future);

          expect(container.read(recapProvider(RecapPeriod.week))!.sessions, 1);

          // Eight days in the background; the app comes back to the
          // foreground, which moves the day on.
          now = DateTime(2026, 9, 1, 8);
          container.read(currentDayProvider.notifier).check();

          // Nothing was logged in the meantime, and the week has moved past
          // Monday's workout all the same.
          expect(
            container.read(recapProvider(RecapPeriod.week))!.isEmpty,
            isTrue,
          );
        } finally {
          container.dispose();
          await db.close();
        }
      });
    });
  });

  group('the recap query', () {
    late AppDatabase db;
    late _SelectLog log;

    setUp(() async {
      log = _SelectLog();
      db = AppDatabase.forTesting(NativeDatabase.memory().interceptWith(log));
      await _seedExercises(db);
    });

    tearDown(() => db.close());

    test('hands back each set as it was logged', () async {
      final finished = DateTime(2026, 8, 24, 19);
      final session = await _workout(
        db,
        finished: finished,
        sets: const [(60.0, SetType.warmup), (100.0, SetType.normal)],
      );
      final squats = await _workout(
        db,
        finished: finished,
        exercise: 'barbell_back_squat',
        sets: const [(140.0, SetType.normal)],
      );
      // A workout still running is not in the recap.
      await db
          .into(db.workoutSessions)
          .insert(WorkoutSessionsCompanion.insert(name: 'Open'));

      final sets = await RecapRepository(db).watchAllSets().first;

      expect(sets, hasLength(3));
      final bench = sets.where((s) => s.exerciseId == 'barbell_bench_press');
      expect(bench.map((s) => s.weight), [60.0, 100.0]);
      for (final set in sets) {
        // Dated by when the workout finished.
        expect(set.date, finished);
        expect(set.reps, 5);
      }
      expect(bench.first.sessionId, session);
      expect(bench.first.muscleIds, ['chest', 'triceps']);
      final squat = sets.singleWhere(
        (s) => s.exerciseId == 'barbell_back_squat',
      );
      expect(squat.muscleIds, ['quads', 'glutes']);
      expect(squat.sessionId, squats);
      expect(squat.weight, 140.0);
    });

    test('reads only the columns the recap uses', () async {
      // It re-runs whenever the Home or Progress tab comes back after a set
      // was logged, and every column of every row is built into a Dart object
      // on the UI isolate. It used to read three whole rows per set — the
      // set, its session and its exercise, some twenty-five columns.
      await _workout(
        db,
        finished: DateTime(2026, 8, 24, 19),
        sets: const [(100.0, SetType.normal), (100.0, SetType.normal)],
      );
      log.selects.clear();

      await RecapRepository(db).watchAllSets().first;

      final read = log.selects.singleWhere((s) => s.rows == 2);
      expect(read.columns, lessThanOrEqualTo(7));
    });
  });
}
