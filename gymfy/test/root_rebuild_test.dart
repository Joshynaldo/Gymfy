// The app root stays still while a workout runs.
//
// The bug this pins down: logging a set, a rest starting or ending, +30s and
// skip all change what the watch and the ongoing notification are sent. The
// root *watched* those two providers, only to keep them alive, so every one of
// those moments rebuilt it — and the rebuilt root built a fresh ThemeData,
// which MaterialApp never finds equal to the last one and so animates to.
// That is 200 ms of the whole app, offstage tabs included, rebuilding on
// every frame, three or four times per set, right on top of the workout
// screen's own transitions.
//
// Two halves, either of which stops the stutter on its own, so each is tested
// on its own: the root no longer rebuilds for a workout event, and when it
// does rebuild for a real reason it hands MaterialApp the very same theme.
// The last test is the other side of that: a real theme change must still
// reach the screen.

import 'dart:async';

// Material exports an animation curve also named `Split`; hide it so `Split`
// here unambiguously means our Drift row class.
import 'package:flutter/material.dart' hide Split;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:gymfy/app/theme/accent_color.dart';
import 'package:gymfy/app/theme/hyper_backdrop.dart';
import 'package:gymfy/features/onboarding/data/onboarding_repository.dart';
import 'package:gymfy/features/wear/data/wear_bridge.dart';
import 'package:gymfy/features/wear/data/wear_sync.dart';
import 'package:gymfy/features/workout/data/workout_repository.dart';
import 'package:gymfy/features/workout_notification/data/workout_notification.dart';
import 'package:gymfy/l10n/app_language.dart';
import 'package:gymfy/main.dart';
import 'package:gymfy/shared/database/app_database.dart';
import 'package:gymfy/shared/utils/units.dart';

import 'support/default_accent.dart';

final _session = WorkoutSession(
  id: 1,
  dayId: 10,
  name: 'Push',
  startedAt: DateTime(2026, 9, 19, 18),
);

/// The watch's payload once the first set is in — the commonest event of all.
final _oneSetLogged = wearWorkoutFrom(
  session: _session,
  rest: null,
  loggedSets: 1,
  now: DateTime(2026, 9, 19, 18, 5),
);

/// The watch sync with its payload in the test's hands rather than worked out
/// from a database. Counts its builds, so the test can tell it was started by
/// the root and not by the test reaching for it.
class _FakeWearSync extends WearSync {
  var builds = 0;

  @override
  WearWorkout build() {
    builds++;
    return idleWearWorkout;
  }

  void emit(WearWorkout payload) => state = payload;
}

/// The same, for the ongoing workout notification.
class _FakeNotificationSync extends WorkoutNotificationSync {
  var builds = 0;

  @override
  WorkoutNotificationContent? build() {
    builds++;
    return null;
  }

  void emit(WorkoutNotificationContent? content) => state = content;
}

/// Boots the real app root with just enough overridden to keep it off a
/// database. [accent] replaces the pinned default accent when given.
Future<ProviderContainer> _boot(
  WidgetTester tester, {
  Override? accent,
  List<Override> overrides = const [],
}) async {
  final container = ProviderContainer(
    overrides: [
      accent ?? defaultAccentOverride,
      // The app root shows onboarding until this says otherwise, so a
      // returning user has to be stated explicitly.
      onboardingCompleteProvider.overrideWith((ref) => Stream.value(true)),
      splitListProvider.overrideWith((ref) => Stream.value(<Split>[])),
      wearSyncProvider.overrideWith(_FakeWearSync.new),
      workoutNotificationSyncProvider.overrideWith(_FakeNotificationSync.new),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const GymfyApp()),
  );
  await tester.pumpAndSettle();
  return container;
}

/// The widget the root built last. A const root under a scope that never
/// rebuilds makes a new one only when the root itself rebuilds.
MaterialApp _app(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp));

/// The theme every screen actually reads — what MaterialApp's own theme
/// animation is showing at this moment, not merely what it was handed.
ThemeData _themeInUse(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(HyperBackdrop)));

void main() {
  testWidgets('a set reaching the watch does not rebuild the app root', (
    tester,
  ) async {
    final container = await _boot(tester);
    // Started by the root, before anything here reached for it: the push to
    // the watch must not depend on some screen happening to be open.
    expect(container.exists(wearSyncProvider), isTrue);
    final sync = container.read(wearSyncProvider.notifier) as _FakeWearSync;
    expect(sync.builds, 1);

    final app = _app(tester);
    final theme = _themeInUse(tester);

    sync.emit(_oneSetLogged);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(container.read(wearSyncProvider), _oneSetLogged);
    expect(
      _app(tester),
      same(app),
      reason: 'the root rebuilt for a change only the watch cares about',
    );
    expect(_themeInUse(tester), same(theme));
  });

  testWidgets('a set reaching the notification does not rebuild the root', (
    tester,
  ) async {
    final container = await _boot(tester);
    expect(container.exists(workoutNotificationSyncProvider), isTrue);
    final sync =
        container.read(workoutNotificationSyncProvider.notifier)
            as _FakeNotificationSync;
    expect(sync.builds, 1);

    final app = _app(tester);
    final content = workoutNotificationFrom(
      session: _session,
      next: null,
      rest: null,
      now: DateTime(2026, 9, 19, 18, 5),
      unit: WeightUnit.kg,
      logId: 'shade-1',
    );

    sync.emit(content);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(container.read(workoutNotificationSyncProvider), content);
    expect(
      _app(tester),
      same(app),
      reason: 'the root rebuilt for a change only the notification cares about',
    );
  });

  testWidgets('a root rebuild hands MaterialApp the very same theme', (
    tester,
  ) async {
    // The language is one of the things the root rightly rebuilds for, and
    // has nothing to do with the theme — so it is the cleanest way to rebuild
    // the root and ask whether the theme moved.
    final language = StreamController<AppLanguage?>();
    addTearDown(language.close);
    await _boot(
      tester,
      overrides: [
        storedAppLanguageProvider.overrideWith((ref) => language.stream),
      ],
    );

    final handed = _app(tester).theme;
    final inUse = _themeInUse(tester);

    language.add(AppLanguage.german);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // The root really did rebuild...
    expect(_app(tester).locale, const Locale('de'));
    // ...and handed over the identical theme, so nothing started animating.
    expect(_app(tester).theme, same(handed));
    expect(
      _themeInUse(tester),
      same(inUse),
      reason: 'a theme animation started for a rebuild that changed no colour',
    );
  });

  testWidgets('picking an accent still re-themes the app', (tester) async {
    final accent = StreamController<Color?>();
    addTearDown(accent.close);
    await _boot(
      tester,
      accent: storedAccentProvider.overrideWith((ref) => accent.stream),
    );
    final before = _app(tester).theme;
    expect(_themeInUse(tester).colorScheme.primary, AccentPalette.blue);

    accent.add(AccentPalette.green);
    await tester.pumpAndSettle();

    expect(_app(tester).theme, isNot(same(before)));
    expect(_themeInUse(tester).colorScheme.primary, AccentPalette.green);
  });
}
