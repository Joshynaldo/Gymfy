// The states of the Home tab's "today" card: no active split, a rest day, a
// workout to start, and a workout already running.

// Material exports an animation curve also named `Split`; hide it so `Split`
// here unambiguously means the Drift row class.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart' hide Split;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymfy/features/home/widgets/today_card.dart';
import 'package:gymfy/features/workout/data/session_repository.dart';
import 'package:gymfy/features/workout/data/workout_repository.dart';
import 'package:gymfy/shared/data/current_day.dart';
import 'package:gymfy/shared/database/app_database.dart';

import 'support/default_accent.dart';

void main() {
  // A fixed Monday, so the card is tested against a weekday we chose rather
  // than whichever one the suite happens to run on.
  final monday = DateTime(2026, 8, 17);
  final tuesday = DateTime(2026, 8, 18);

  late AppDatabase db;
  late WorkoutRepository repo;
  late ProviderContainer container;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = WorkoutRepository(db);
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        defaultAccentOverride,
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<void> pump(WidgetTester tester, {required DateTime today}) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(body: TodayCard(today: today)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('says so when no split is active', (tester) async {
    await pump(tester, today: monday);

    expect(find.text('No active split'), findsOneWidget);
    // Pointing at the fix, not just naming the problem.
    expect(find.text('Choose a split'), findsOneWidget);
  });

  testWidgets('an unscheduled weekday is a rest day', (tester) async {
    final splitId = await repo.createSplit('PPL');
    final push = await repo.createDay(splitId, 'Push');
    await repo.assignWeekday(dayId: push, weekday: 1);

    await pump(tester, today: tuesday);

    expect(find.text('Rest day'), findsOneWidget);
    // Named, so it's clear which programme decided that.
    expect(find.textContaining('PPL'), findsOneWidget);
  });

  testWidgets('shows the day scheduled for today', (tester) async {
    final splitId = await repo.createSplit('PPL');
    final push = await repo.createDay(splitId, 'Push');
    await repo.assignWeekday(dayId: push, weekday: 1);
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: 'barbell_bench_press',
            name: 'Barbell Bench Press',
            muscleIds: const ['chest'],
          ),
        );
    await repo.addExercisesToDay(push, ['barbell_bench_press']);

    await pump(tester, today: monday);

    expect(find.text('MONDAY'), findsOneWidget);
    expect(find.text('Push'), findsOneWidget);
    expect(find.text('Barbell Bench Press'), findsOneWidget);
    // The plan is on the card, so you can see the session before starting it.
    expect(find.text('3 × 10'), findsOneWidget);
    expect(find.text('Start workout'), findsOneWidget);
    expect(find.text('Rest day'), findsNothing);
  });

  testWidgets('rep ranges are shown as ranges', (tester) async {
    final splitId = await repo.createSplit('PPL');
    final push = await repo.createDay(splitId, 'Push');
    await repo.assignWeekday(dayId: push, weekday: 1);
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: 'barbell_bench_press',
            name: 'Barbell Bench Press',
            muscleIds: const ['chest'],
          ),
        );
    await repo.addExercisesToDay(push, ['barbell_bench_press']);
    // A plain query, not `watchDayExercises(...).first`: awaiting a Drift
    // *stream* inside `testWidgets` deadlocks, because the faked clock never
    // runs the timers the stream depends on.
    final entry = (await db.select(db.workoutExercises).get()).single;
    await repo.updatePlannedExercise(entry.id, sets: 4, reps: 8, repsMax: 12);

    await pump(tester, today: monday);

    expect(find.text('4 × 8–12'), findsOneWidget);
  });

  testWidgets('offers to resume a workout that is still running', (
    tester,
  ) async {
    final splitId = await repo.createSplit('PPL');
    final push = await repo.createDay(splitId, 'Push');
    await repo.assignWeekday(dayId: push, weekday: 1);
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: 'barbell_bench_press',
            name: 'Barbell Bench Press',
            muscleIds: const ['chest'],
          ),
        );
    await repo.addExercisesToDay(push, ['barbell_bench_press']);
    await SessionRepository(db).startSession(dayId: push, name: 'Push');

    await pump(tester, today: monday);

    // Starting a second session would split one workout's sets across both.
    expect(find.text('Resume Push'), findsOneWidget);
    expect(find.text('Start workout'), findsNothing);
  });

  testWidgets('a finished workout does not block starting a new one', (
    tester,
  ) async {
    final splitId = await repo.createSplit('PPL');
    final push = await repo.createDay(splitId, 'Push');
    await repo.assignWeekday(dayId: push, weekday: 1);
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: 'barbell_bench_press',
            name: 'Barbell Bench Press',
            muscleIds: const ['chest'],
          ),
        );
    await repo.addExercisesToDay(push, ['barbell_bench_press']);
    final sessions = SessionRepository(db);
    final id = await sessions.startSession(dayId: push, name: 'Push');
    await sessions.completeSession(id);

    await pump(tester, today: monday);

    expect(find.text('Start workout'), findsOneWidget);
    expect(find.textContaining('Resume'), findsNothing);
  });

  testWidgets('a scheduled day with no exercises invites filling it', (
    tester,
  ) async {
    final splitId = await repo.createSplit('PPL');
    final push = await repo.createDay(splitId, 'Push');
    await repo.assignWeekday(dayId: push, weekday: 1);

    await pump(tester, today: monday);

    // Not a rest day — it's scheduled, just empty, and those need different
    // wording or the user goes looking for a bug.
    expect(find.text('Push'), findsOneWidget);
    expect(find.textContaining('No exercises yet'), findsOneWidget);
  });

  testWidgets('only the active split decides the day', (tester) async {
    final ppl = await repo.createSplit('PPL');
    final push = await repo.createDay(ppl, 'Push');
    await repo.assignWeekday(dayId: push, weekday: 1);

    final other = await repo.createSplit('Upper/Lower');
    final upper = await repo.createDay(other, 'Upper');
    await repo.assignWeekday(dayId: upper, weekday: 1);
    await repo.setActiveSplit(other);

    await pump(tester, today: monday);

    expect(find.text('Upper'), findsOneWidget);
    expect(find.text('Push'), findsNothing);
  });

  testWidgets('a rest day still offers an empty workout', (tester) async {
    // Resting is the plan, but some days you train anyway — and with no day
    // to start, a free workout is the only way in.
    final splitId = await repo.createSplit('PPL');
    final push = await repo.createDay(splitId, 'Push');
    await repo.assignWeekday(dayId: push, weekday: 1);

    await pump(tester, today: tuesday);

    expect(find.text('Rest day'), findsOneWidget);
    expect(find.text('Start empty workout'), findsOneWidget);
  });

  testWidgets('so does having no split at all', (tester) async {
    await pump(tester, today: monday);

    expect(find.text('Choose a split'), findsOneWidget);
    expect(find.text('Start empty workout'), findsOneWidget);
  });

  testWidgets('a free workout left running is resumed from a rest day', (
    tester,
  ) async {
    // Without this, a free workout started on a rest day had no way back from
    // Home: the resume button only lived on the workout-day card.
    final splitId = await repo.createSplit('PPL');
    final push = await repo.createDay(splitId, 'Push');
    await repo.assignWeekday(dayId: push, weekday: 1);
    await SessionRepository(db).startFreeSession(name: 'Free workout');

    await pump(tester, today: tuesday);

    expect(find.text('Resume Free workout'), findsOneWidget);
    expect(find.text('Start empty workout'), findsNothing);
  });

  testWidgets('and from a scheduled day too', (tester) async {
    final splitId = await repo.createSplit('PPL');
    final push = await repo.createDay(splitId, 'Push');
    await repo.assignWeekday(dayId: push, weekday: 1);
    await SessionRepository(db).startFreeSession(name: 'Free workout');

    await pump(tester, today: monday);

    expect(find.text('Resume Free workout'), findsOneWidget);
  });

  testWidgets('moves on to the new day when the app comes back on one', (
    tester,
  ) async {
    // Home stays built in the background. Read off the clock, the card went
    // on offering Monday's workout on Tuesday morning — and starting it began
    // Monday's day.
    final splitId = await repo.createSplit('PPL');
    final push = await repo.createDay(splitId, 'Push');
    final pull = await repo.createDay(splitId, 'Pull');
    await repo.assignWeekday(dayId: push, weekday: 1);
    await repo.assignWeekday(dayId: pull, weekday: 2);
    // Monday evening, when the app was last opened.
    withClock(
      Clock.fixed(monday.add(const Duration(hours: 20))),
      () => container.read(currentDayProvider),
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: TodayCard())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Push'), findsOneWidget);

    // Back in the foreground on Tuesday morning.
    withClock(
      Clock.fixed(tuesday.add(const Duration(hours: 7))),
      () => container.read(currentDayProvider.notifier).check(),
    );
    await tester.pumpAndSettle();

    expect(find.text('TUESDAY'), findsOneWidget);
    expect(find.text('Pull'), findsOneWidget);
    expect(find.text('Push'), findsNothing);
  });

  group('while the day is still loading', () {
    // On a cold start the day and then its exercises arrive one after the
    // other, a frame or more apart. Drawn before the second answered, the
    // card said "No exercises yet" with an "Add exercises" button, then grew
    // into the real list: a flash of the wrong card and two resizes, every
    // time the app opened.

    testWidgets("waits for the day's exercises rather than calling it empty", (
      tester,
    ) async {
      final splitId = await repo.createSplit('PPL');
      final push = await repo.createDay(splitId, 'Push');
      await repo.assignWeekday(dayId: push, weekday: 1);
      final exercises = StreamController<List<PlannedExercise>>();
      addTearDown(exercises.close);
      final scoped = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          defaultAccentOverride,
          dayExercisesProvider(push).overrideWith((ref) => exercises.stream),
        ],
      );
      addTearDown(scoped.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scoped,
          child: MaterialApp(
            home: Scaffold(body: TodayCard(today: monday)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('No exercises yet'), findsNothing);
      expect(find.text('Add exercises'), findsNothing);
      expect(find.text('Start workout'), findsNothing);

      // Once it answers — here, that the day really is empty — the card
      // appears, once.
      exercises.add(const []);
      await tester.pumpAndSettle();

      expect(find.text('Push'), findsOneWidget);
      expect(find.textContaining('No exercises yet'), findsOneWidget);
    });

    testWidgets('waits for the active split rather than saying there is none', (
      tester,
    ) async {
      final splitId = await repo.createSplit('PPL');
      final push = await repo.createDay(splitId, 'Push');
      await repo.assignWeekday(dayId: push, weekday: 1);
      final split = StreamController<Split?>();
      addTearDown(split.close);
      final scoped = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          defaultAccentOverride,
          activeSplitProvider.overrideWith((ref) => split.stream),
        ],
      );
      addTearDown(scoped.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scoped,
          child: MaterialApp(
            home: Scaffold(body: TodayCard(today: monday)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No active split'), findsNothing);
      expect(find.text('Choose a split'), findsNothing);

      // A plain query, not a stream — see 'rep ranges are shown as ranges'.
      split.add((await db.select(db.splits).get()).single);
      await tester.pumpAndSettle();

      expect(find.text('Push'), findsOneWidget);
    });
  });
}
