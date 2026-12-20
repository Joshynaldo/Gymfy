// The rest timer's progress bar has to actually have pixels.
//
// It did not. The fill measured 150 x 0 — full width, zero height, painting
// nothing — and had never been visible since the bar was written. Nothing
// about the source looks wrong, the widget it lives in is only four pixels
// tall, and no existing test asked about size, so there was nothing to
// notice: the bar simply was not there.
//
// Measured rather than reasoned about. Working out constraint propagation by
// reading it is what cost three wrong attempts on the filter chips.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gymfy/features/workout/data/rest_timer_controller.dart';
import 'package:gymfy/features/workout/widgets/rest_timer_bar.dart';

import 'support/default_accent.dart';

void main() {
  Future<void> pumpBar(WidgetTester tester, RestTimerState? state) async {
    await tester.pumpWidget(
      ProviderScope(
        // Keyed on the state so a second pumpWidget actually rebuilds the
        // scope. Without it Flutter reuses the element tree, the override
        // is never re-applied, and both measurements come back identical —
        // which reads exactly like a bar that does not move.
        key: ValueKey(state?.remainingSeconds),
        overrides: [restTimerProvider.overrideWith(() => _FakeTimer(state))],
        child: MaterialApp(
          home: Scaffold(body: Center(child: RestTimerBar())),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the progress fill has height, not just width', (tester) async {
    await pumpBar(tester, (
      exerciseId: 'bench',
      exerciseName: 'Bench Press',
      totalSeconds: 120,
      remainingSeconds: 60,
    ));

    final size = tester.getSize(find.byKey(restProgressFillKey));
    expect(
      size.height,
      greaterThan(0),
      reason:
          'a zero-height fill paints nothing — this is the bug, and it '
          'looks identical to a bar that simply has not started',
    );
    expect(size.width, greaterThan(0));
    await tester.pumpAndSettle();
  });

  testWidgets('and it gets narrower as the rest runs down', (tester) async {
    await pumpBar(tester, (
      exerciseId: 'bench',
      exerciseName: 'Bench Press',
      totalSeconds: 120,
      remainingSeconds: 120,
    ));
    final full = tester.getSize(find.byKey(restProgressFillKey)).width;

    await pumpBar(tester, (
      exerciseId: 'bench',
      exerciseName: 'Bench Press',
      totalSeconds: 120,
      remainingSeconds: 30,
    ));
    // Let the tween land rather than reading it mid-flight.
    await tester.pumpAndSettle();
    final quarter = tester.getSize(find.byKey(restProgressFillKey)).width;

    expect(
      quarter,
      lessThan(full),
      reason:
          'the fill must shrink with the remaining time, or it is not a '
          'progress bar',
    );
  });

  // A rest is most of a workout, and the pane sits over the workout with a
  // blur behind it. Every frame drawn during a rest re-composites the whole
  // screen, blurs included, so the bar must only ask for one when it visibly
  // moves — not for the nine-tenths of every second it used to spend
  // animating a fraction of a pixel at a time.
  group('while the rest runs down', () {
    late ProviderContainer container;

    RestTimerState rest(int remaining) => (
      exerciseId: 'bench',
      exerciseName: 'Bench Press',
      totalSeconds: 120,
      remainingSeconds: remaining,
    );

    /// The bar on a timer the test moves on by hand, one tick at a time.
    Future<void> pumpTicking(WidgetTester tester, int remaining) async {
      container = ProviderContainer(
        overrides: [
          defaultAccentOverride,
          restTimerProvider.overrideWith(() => _FakeTimer(rest(remaining))),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(body: Center(child: RestTimerBar())),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    void tick(int remaining) =>
        (container.read(restTimerProvider.notifier) as _FakeTimer).value = rest(
          remaining,
        );

    /// Pumps a second of 60 Hz frames, and counts the ones actually drawn.
    Future<int> framesDrawnInASecond(WidgetTester tester) async {
      var frames = 0;
      var counting = true;
      // Persistent callbacks run once for every frame drawn, and only then:
      // a pump with nothing scheduled draws nothing.
      tester.binding.addPersistentFrameCallback((_) {
        if (counting) frames++;
      });
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      counting = false;
      return frames;
    }

    testWidgets('a tick costs a handful of frames, not a second of them', (
      tester,
    ) async {
      await pumpTicking(tester, 60);

      tick(59);
      final frames = await framesDrawnInASecond(tester);

      // About ten: the tick itself, then a step for each pixel the bar moves,
      // ten a second at most. It was fifty-odd.
      expect(frames, lessThan(15));
    });

    testWidgets('and still lands exactly where the clock says', (tester) async {
      await pumpTicking(tester, 60);
      final half = tester.getSize(find.byKey(restProgressFillKey)).width;

      tick(59);
      await framesDrawnInASecond(tester);
      final after = tester.getSize(find.byKey(restProgressFillKey)).width;

      expect(after, moreOrLessEquals(half * 59 / 60, epsilon: 0.01));
    });

    testWidgets('a big move, like a new rest, still lands', (tester) async {
      await pumpTicking(tester, 30);
      final quarter = tester.getSize(find.byKey(restProgressFillKey)).width;

      tick(120);
      await tester.pumpAndSettle();

      expect(
        tester.getSize(find.byKey(restProgressFillKey)).width,
        moreOrLessEquals(quarter * 4, epsilon: 0.01),
      );
    });

    testWidgets('a step repaints the bar, not the pane around it', (
      tester,
    ) async {
      await pumpTicking(tester, 60);

      // The nearest layer of its own above the fill. Repainting the fill
      // repaints everything under that layer, so it must not reach as far as
      // the rest of the pane — let alone the screen behind it.
      RenderObject? layer = tester.renderObject(
        find.byKey(restProgressFillKey),
      );
      while (layer != null && !layer.isRepaintBoundary) {
        layer = layer.parent;
      }

      final name = tester.renderObject(find.text('Bench Press'));
      var insideLayer = false;
      for (RenderObject? up = name; up != null; up = up.parent) {
        if (identical(up, layer)) insideLayer = true;
      }
      expect(insideLayer, isFalse);
    });
  });
}

class _FakeTimer extends RestTimer {
  _FakeTimer(this._state);

  final RestTimerState? _state;

  @override
  RestTimerState? build() => _state;

  /// Moves the timer on, as its once-a-second tick would.
  set value(RestTimerState? next) => state = next;
}
