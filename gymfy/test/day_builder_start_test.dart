// The day builder's Start workout button — and what it does while a workout
// is already running.
//
// Two live sessions would split one workout's sets across both, and the older
// one would vanish from Home, the notification and the watch until the newer
// one was finished. Home's Today card offers Resume instead of a second Start;
// the day builder has to do the same.
//
// The session repository is faked: drift's native database does not make
// progress inside a widget test's fake clock.

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gymfy/features/workout/data/session_repository.dart';
import 'package:gymfy/features/workout/data/workout_repository.dart';
import 'package:gymfy/features/workout/screens/day_builder_screen.dart';
import 'package:gymfy/shared/database/app_database.dart';

import 'support/default_accent.dart';

const _dayId = 10;

final _day = WorkoutDay(id: _dayId, splitId: 1, name: 'Push', position: 0);

final _bench = PlannedExercise(
  entry: const WorkoutExercise(
    id: 1,
    dayId: _dayId,
    exerciseId: 'bench',
    position: 0,
    defaultSets: 3,
    defaultReps: 10,
    warmupSets: 0,
  ),
  exercise: const Exercise(
    id: 'bench',
    name: 'Bench press',
    muscleIds: ['chest'],
    isPlateLoaded: false,
    isCustom: false,
    isArchived: false,
    isTimed: false,
    equipment: 'other',
  ),
);

/// A workout already under way — a different day from the one on screen.
final _legs = WorkoutSession(
  id: 3,
  dayId: 11,
  name: 'Legs',
  startedAt: DateTime(2026, 9, 30, 18),
);

/// Hands out session 7 for a new workout and remembers each one started.
/// [running] is what the database says is in progress.
class _FakeSessions extends SessionRepository {
  _FakeSessions(super.db, {this.running});

  final WorkoutSession? running;
  final started = <({int dayId, String name})>[];

  @override
  Stream<WorkoutSession?> watchInProgressSession() => Stream.value(running);

  @override
  Future<int> startSession({required int dayId, required String name}) async {
    started.add((dayId: dayId, name: name));
    return 7;
  }
}

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  /// The day builder for Push, and a stand-in for the session screen that
  /// says which session it opened.
  ///
  /// [shown] is the running session the button has heard about; it defaults
  /// to the one the repository reports. Passing null while the repository
  /// reports one is a button drawn before the running session loaded.
  Future<void> pump(
    WidgetTester tester,
    _FakeSessions sessions, {
    WorkoutSession? Function()? shown,
  }) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/day',
      routes: [
        GoRoute(
          path: '/day',
          builder: (context, state) => const DayBuilderScreen(dayId: _dayId),
        ),
        GoRoute(
          path: '/workout/session/:id',
          builder: (context, state) =>
              Text('session ${state.pathParameters['id']}'),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...defaultDisplayOverrides,
          sessionRepositoryProvider.overrideWithValue(sessions),
          if (shown != null)
            inProgressSessionProvider.overrideWith(
              (ref) => Stream.value(shown()),
            ),
          dayProvider.overrideWith((ref, id) => Stream.value(_day)),
          dayExercisesProvider.overrideWith(
            (ref, dayId) => Stream.value([_bench]),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('with nothing running, Start starts this day', (tester) async {
    final sessions = _FakeSessions(db);
    await pump(tester, sessions);

    expect(find.textContaining('Resume'), findsNothing);
    await tester.tap(find.text('Start workout'));
    await tester.pumpAndSettle();

    expect(sessions.started, [(dayId: _dayId, name: 'Push')]);
    expect(find.text('session 7'), findsOneWidget);
  });

  testWidgets('with a workout running, the button resumes it', (tester) async {
    final sessions = _FakeSessions(db, running: _legs);
    await pump(tester, sessions);

    expect(find.text('Start workout'), findsNothing);
    await tester.tap(find.text('Resume Legs'));
    await tester.pumpAndSettle();

    expect(sessions.started, isEmpty);
    expect(find.text('session 3'), findsOneWidget);
  });

  testWidgets('a Start drawn before the running workout loaded still opens '
      'that one', (tester) async {
    // The label is not the only guard: the tap asks the database again.
    final sessions = _FakeSessions(db, running: _legs);
    await pump(tester, sessions, shown: () => null);

    await tester.tap(find.text('Start workout'));
    await tester.pumpAndSettle();

    expect(sessions.started, isEmpty);
    expect(find.text('session 3'), findsOneWidget);
  });
}
