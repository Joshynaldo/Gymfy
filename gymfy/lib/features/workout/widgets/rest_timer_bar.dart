import 'dart:async';
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/accent_color.dart';
import '../../../app/theme/glass.dart';
import '../../../app/theme/motion.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/pressable.dart';
import '../data/rest_timer_controller.dart';
import '../../../shared/widgets/lucide_icons.dart';

/// The rest countdown, floating over the workout while a timer is running.
///
/// Its own widget watching its own provider so the once-a-second rebuild is
/// confined to this pane — rebuilding the whole workout screen every second
/// would be wasteful on the older hardware this app targets.
///
/// This is the one pane on the workout screen that blurs, and the one that
/// takes the accent. Both are earned: it genuinely covers a list that is still
/// scrolling underneath, and mid-workout the live countdown really is the thing
/// that matters. Everything else on the screen stays white-on-glass so this has
/// something to be louder than.
class RestTimerBar extends ConsumerWidget {
  const RestTimerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timer = ref.watch(restTimerProvider);
    if (timer == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final glass = glassOf(context);
    final accent = ref.watch(accentColorProvider);
    final done = timer.remainingSeconds <= 0;
    final controller = ref.read(restTimerProvider.notifier);
    final progress = timer.totalSeconds == 0
        ? 0.0
        : (timer.remainingSeconds / timer.totalSeconds).clamp(0.0, 1.0);

    final radius = BorderRadius.circular(24);

    return ClipRRect(
      borderRadius: radius,
      child: _Backdrop(
        blur: glass.enabled ? glass.backdropFilter(30) : null,
        child: AnimatedContainer(
          // Lights up when the rest is over, so it reads across a gym at a
          // glance rather than needing the number to be read. Animated so the
          // change registers even if you look up a second late.
          duration: motionOf(context, AppDurations.standard),
          curve: AppCurves.settle,
          decoration: BoxDecoration(
            borderRadius: radius,
            // Accent over a dark floor, not accent alone: this covers moving
            // content, and a tint with nothing behind it lets the list read
            // straight through the countdown.
            color: glass.enabled
                ? const Color(0xB30B0B15)
                : theme.colorScheme.surfaceContainerHighest,
            gradient: glass.enabled
                ? LinearGradient(
                    begin: const Alignment(-0.07, -1),
                    end: const Alignment(0.07, 1),
                    colors: [
                      accent.withValues(alpha: done ? 0.40 : 0.22),
                      accent.withValues(alpha: done ? 0.30 : 0.14),
                    ],
                  )
                : null,
            border: Border.all(
              color: done
                  ? accent.withValues(alpha: 0.46)
                  : accent.withValues(alpha: 0.24),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            done
                                ? context.l10n.workoutRestOverCaps
                                : context.l10n.workoutRestingCaps,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          _Countdown(
                            seconds: timer.remainingSeconds,
                            done: done,
                            accent: accent,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            timer.exerciseName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!done) ...[
                      // Drops out at zero. There is nothing left to add thirty
                      // seconds to, and a button that does nothing is worse
                      // than one that is not there.
                      _PaneButton(
                        onTap: () => controller.adjust(30),
                        tooltip: context.l10n.workoutRestAddTooltip,
                        child: Text(
                          '+30s',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    _PaneButton(
                      onTap: controller.stop,
                      tooltip: done
                          ? context.l10n.workoutRestDismissTooltip
                          : context.l10n.workoutRestSkipTooltip,
                      square: true,
                      child: Icon(
                        LucideIcons.x,
                        size: 17,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              _RestBar(progress: done ? 0 : progress, accent: accent),
            ],
          ),
        ),
      ),
    );
  }
}

/// The accent fill inside the rest bar.
///
/// Public only so a test can measure it. It was zero pixels tall for its
/// whole life, and nothing could see that without asking for its size.
const restProgressFillKey = Key('restProgressFill');

/// How much rest is left, as a bar that empties.
///
/// Along the foot rather than a ring beside the number. The number already says
/// how long is left; this says it without being read at all — from across a gym
/// you see a short bar, not "0:23".
///
/// Two details do the work. It runs on a *track*, so what is gone is as visible
/// as what remains: an unlit bar on a dark pane just looks like a shorter bar,
/// and you cannot tell a third left from a third used. And it slides rather
/// than stepping — the timer ticks once a second, so without this the bar jumps
/// in twelve visible steps and reads as something recalculating rather than
/// time passing.
///
/// The slide is drawn only as often as the bar visibly moves, not on every
/// frame. A rest is most of a workout, and the bar crawls: on a 90-second rest
/// it changes by about ten physical pixels a second. Animated frame by frame
/// that was some fifty frames a second, each a fraction of a pixel of change
/// bought with a full re-composite of the screen — this pane's blur, the
/// navigation pill's, the app bar's — for the whole rest. Moved a pixel at a
/// time it is about ten, and the GPU idles in between.
class _RestBar extends StatefulWidget {
  const _RestBar({required this.progress, required this.accent});

  /// 1.0 at the start of the rest, 0.0 when it runs out.
  final double progress;
  final Color accent;

  @override
  State<_RestBar> createState() => _RestBarState();
}

class _RestBarState extends State<_RestBar>
    with SingleTickerProviderStateMixin {
  /// How long the bar takes to reach each new value. A shade under the tick it
  /// is following, so each second's travel finishes just before the next
  /// begins and the bar never stalls.
  static const _travel = Duration(milliseconds: 900);

  /// The most often a step is drawn: ten a second.
  static const _fastestStep = Duration(milliseconds: 100);

  /// The largest step, in physical pixels, that still reads as a slide.
  ///
  /// A move that would need bigger steps than this at ten a second — a new
  /// rest filling the bar back up, thirty seconds added, the last seconds of
  /// a very short rest — glides frame by frame instead. Those are one-offs, not
  /// the whole rest, so they can afford it.
  static const _largestStepPixels = 3.0;

  /// What the bar shows. Changed only when the bar should visibly move, and
  /// listened to only by the bar itself, so a step repaints the bar and
  /// nothing else on the pane.
  late final ValueNotifier<double> _shown = ValueNotifier(widget.progress);

  /// Drives the frame-by-frame glide for the big moves.
  late final AnimationController _glide;

  /// Drives the stepped slide for the small ones.
  Timer? _stepper;
  int _step = 0;
  int _steps = 0;

  double _from = 0;
  double _to = 0;

  @override
  void initState() {
    super.initState();
    _glide = AnimationController(vsync: this)..addListener(_onGlide);
  }

  @override
  void didUpdateWidget(_RestBar old) {
    super.didUpdateWidget(old);
    if (widget.progress != old.progress) _moveTo(widget.progress);
  }

  void _moveTo(double target) {
    _stopMoving();
    _from = _shown.value;
    _to = target;

    final travel = motionOf(context, _travel);
    // Nothing to slide for someone who asked for less motion, or while the
    // workout is on a tab nobody is looking at — a timer, unlike a ticker,
    // would keep asking for frames there.
    if (travel == Duration.zero || !TickerMode.valuesOf(context).enabled) {
      _shown.value = target;
      return;
    }

    // How much the fill's width changes, in physical pixels. The screen's
    // width stands in for the track's: it is a little wider, so the steps come
    // out a little finer than needed rather than coarser.
    final pixels =
        (target - _from).abs() *
        MediaQuery.sizeOf(context).width *
        MediaQuery.devicePixelRatioOf(context);
    final mostSteps = travel.inMilliseconds ~/ _fastestStep.inMilliseconds;
    if (pixels > mostSteps * _largestStepPixels) {
      _glide
        ..duration = travel
        ..forward(from: 0);
      return;
    }

    // One step per pixel, at most ten a second: a long rest moves less than a
    // pixel a tenth of a second, and a step that changes nothing on screen
    // would still cost a frame.
    _steps = pixels.ceil().clamp(1, mostSteps);
    _step = 0;
    _stepper = Timer.periodic(travel ~/ _steps, (_) => _advance());
  }

  void _advance() {
    _step++;
    // Linear, like the glide: this *is* elapsing time, and easing it would
    // mean the bar moving at a speed the clock is not.
    _shown.value = lerpDouble(_from, _to, _step / _steps)!;
    if (_step >= _steps) _stopMoving();
  }

  void _onGlide() => _shown.value = lerpDouble(_from, _to, _glide.value)!;

  void _stopMoving() {
    _stepper?.cancel();
    _stepper = null;
    _glide.stop();
  }

  @override
  void dispose() {
    _stopMoving();
    _glide.dispose();
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Inset from the pane's edges and given pill ends, rather than a hard
    // line welded across the bottom. Two reasons it needs the inset as well
    // as the radius: a rounded bar flush against a rounded pane leaves a
    // sliver of mismatched curve in each corner, and a track that stops
    // short of the edge reads as a gauge rather than as part of the frame.
    //
    // Six pixels, not four. A 4px bar with 2px ends is mostly end — the
    // radius has to be small enough to leave a straight run in the middle.
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      // A box of fixed size around the moving part, and its own layer. The
      // fill's width changes on every step; without the fixed box that change
      // resized everything up to the pane and re-laid it out, and without the
      // layer each step re-recorded the whole screen's drawing to repaint six
      // pixels of bar. Centred inside it, as the pane's column centred it
      // before, so the bar looks exactly as it did. (The Center loosens the
      // height too, which is the trap described below — the six-pixel box
      // under it pins it again.)
      child: SizedBox(
        width: double.infinity,
        height: 6,
        child: RepaintBoundary(
          child: Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.10),
                  ),
                  child: ValueListenableBuilder<double>(
                    valueListenable: _shown,
                    builder: (context, value, _) => FractionallySizedBox(
                      // `heightFactor: 1` and no wrapping Align — together
                      // these are the whole reason the bar is visible at all.
                      //
                      // It was never visible. An Align hands its child
                      // *loose* constraints, a FractionallySizedBox with no
                      // heightFactor passes that looseness straight down, and
                      // a ColoredBox with no child takes the smallest size it
                      // is allowed. Measured before the fix: 150 x 0 — full
                      // width, zero height, painting nothing. Nothing about
                      // the code looks wrong, and the widget it is inside is
                      // four pixels tall, so there was never a gap where a
                      // bar should be.
                      alignment: Alignment.centerLeft,
                      widthFactor: value.clamp(0.0, 1.0),
                      heightFactor: 1,
                      child: ColoredBox(
                        key: restProgressFillKey,
                        color: widget.accent,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The digits, at the size you can read with a bar on your back.
class _Countdown extends StatelessWidget {
  const _Countdown({
    required this.seconds,
    required this.done,
    required this.accent,
  });

  final int seconds;
  final bool done;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (done) {
      return Text(
        context.l10n.workoutRestOver,
        style: theme.textTheme.headlineMedium?.copyWith(
          fontSize: 34,
          height: 1.05,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.8,
          color: accent,
        ),
      );
    }

    final minutes = seconds ~/ 60;
    final rest = (seconds % 60).toString().padLeft(2, '0');
    final style = theme.textTheme.headlineMedium?.copyWith(
      fontSize: 38,
      height: 1.05,
      fontWeight: FontWeight.w600,
      letterSpacing: -1,
      color: accent,
    );

    // The digits are tabular so they do not shuffle as they count down — but
    // the colon is not. A tabular colon is padded to the width of a digit,
    // which leaves "1 : 07" floating in the middle of the number.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$minutes',
          style: style?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(':', style: style),
        Text(
          rest,
          style: style?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// A control on the pane: a pill, or a square when it holds an icon.
class _PaneButton extends StatelessWidget {
  const _PaneButton({
    required this.child,
    required this.onTap,
    required this.tooltip,
    this.square = false,
  });

  final Widget child;
  final VoidCallback onTap;
  final String tooltip;
  final bool square;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(13);

    return Tooltip(
      message: tooltip,
      child: Pressable(
        borderRadius: radius,
        onTap: onTap,
        splash: false,
        child: Container(
          width: square ? 36 : null,
          height: 36,
          alignment: Alignment.center,
          padding: square
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.10),
            borderRadius: radius,
            border: Border.all(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.16),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Applies [blur] behind the pane, or nothing at all on a flat theme.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.blur, required this.child});

  final ImageFilter? blur;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (blur == null) return child;
    return BackdropFilter(filter: blur!, child: child);
  }
}
