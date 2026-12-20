// Regression test: the exercise progress screen must lay out and render its
// records + chart without throwing (an earlier version crashed on an infinite
// height from a stretch Row inside the scrolling list).

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymfy/features/exercises/data/exercise_repository.dart';
import 'package:gymfy/features/progress/data/progress_repository.dart';
import 'package:gymfy/features/progress/screens/exercise_progress_screen.dart';
import 'package:gymfy/shared/database/app_database.dart';

import 'support/default_accent.dart';

void main() {
  testWidgets('renders records and chart for an exercise with history', (
    tester,
  ) async {
    final exercise = Exercise(
      id: 'barbell_back_squat',
      name: 'Barbell Back Squat',
      muscleIds: const ['quads'],
      isPlateLoaded: false,
      isCustom: false,
      isArchived: false,
      isTimed: false,
      equipment: 'other',
    );
    final points = [
      ExerciseHistoryPoint(
        date: DateTime(2026, 1, 1),
        topWeight: 100,
        repsAtTop: 5,
        totalVolume: 1500,
      ),
      ExerciseHistoryPoint(
        date: DateTime(2026, 1, 8),
        topWeight: 110,
        repsAtTop: 3,
        totalVolume: 1200,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          defaultAccentOverride,
          exerciseProvider(
            'barbell_back_squat',
          ).overrideWith((ref) => Stream.value(exercise)),
          exerciseHistoryProvider(
            'barbell_back_squat',
          ).overrideWith((ref) => Stream.value(points)),
        ],
        child: const MaterialApp(
          home: ExerciseProgressScreen(exerciseId: 'barbell_back_squat'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Personal records'), findsOneWidget);
    expect(find.text('Top-set weight'), findsOneWidget);
    // Heaviest PR value shown.
    expect(find.text('110 kg'), findsOneWidget);
  });

  testWidgets('a bodyweight exercise is charted and recorded in reps', (
    tester,
  ) async {
    final exercise = Exercise(
      id: 'pull_up',
      name: 'Pull-up',
      muscleIds: const ['lats'],
      isPlateLoaded: false,
      isCustom: false,
      isArchived: false,
      isTimed: false,
      equipment: 'other',
    );
    // Three weeks at bodyweight: 3 × 8, then 3 × 10, then 3 × 12.
    final points = [
      for (final (week, reps) in [(0, 8), (1, 10), (2, 12)])
        ExerciseHistoryPoint(
          date: DateTime(2026, 1, 1 + week * 7),
          topWeight: 0,
          repsAtTop: reps,
          // Reps stand in for volume when there is no weight.
          totalVolume: reps * 3.0,
        ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          defaultAccentOverride,
          exerciseProvider(
            'pull_up',
          ).overrideWith((ref) => Stream.value(exercise)),
          exerciseHistoryProvider(
            'pull_up',
          ).overrideWith((ref) => Stream.value(points)),
        ],
        child: const MaterialApp(
          home: ExerciseProgressScreen(exerciseId: 'pull_up'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Not a flat line along zero: the reps climb.
    final chart = tester.widget<LineChart>(find.byType(LineChart));
    expect(chart.data.lineBarsData.single.spots.map((s) => s.y), [8, 10, 12]);
    expect(find.text('Top-set weight'), findsNothing);

    // "Heaviest 0 kg × 12" and a best volume of "36 kg" were both wrong.
    expect(find.text('Most reps'), findsOneWidget);
    expect(find.text('12 reps'), findsOneWidget);
    expect(find.text('36 reps'), findsOneWidget);
    expect(find.text('0 kg'), findsNothing);
    expect(find.textContaining('36 kg'), findsNothing);

    // No one-rep max of a bodyweight: there is no weight to take one of.
    expect(find.text('Estimated 1RM'), findsNothing);
  });
}
