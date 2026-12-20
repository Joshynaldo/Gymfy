import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import 'glass.dart';

/// The app's motion vocabulary: how long things take, and how they move.
///
/// One file rather than a duration picked by hand at each call site. Motion is
/// the part of an interface you feel rather than see, and it only reads as
/// deliberate if everything moves the same way — a card that springs, a sheet
/// that eases and a number that snaps look like three different apps.
///
/// Everything here is available on every theme. The glass material is Hyper's
/// alone, but how quickly a thing settles is not a palette decision.

/// A damped spring, expressed as a [Curve].
///
/// Flutter ships spring *simulations* (physics driving an unbounded animation)
/// but no spring *curve*, and a curve is what the animated widgets take. This
/// solves the same second-order system analytically over a fixed one-second
/// span, so it can be dropped anywhere a `Curves.easeOut` would go.
///
/// The reason to bother: eased curves decelerate into their target and stop
/// dead. A spring carries a little momentum past it and comes back, which is
/// what makes a control feel like an object rather than a value being
/// interpolated. The overshoot is small enough here to register as weight, not
/// as bounce.
class SpringCurve extends Curve {
  const SpringCurve({
    required this.stiffness,
    required this.damping,
    this.mass = 1,
  });

  /// How hard the spring pulls toward the target. Higher is snappier.
  final double stiffness;

  /// How much the motion is resisted. This is the dial that sets overshoot:
  /// below critical damping the curve passes its target and returns, at or
  /// above it the curve never overshoots at all.
  final double damping;

  final double mass;

  /// The curve's t (0..1) is stretched over this many seconds of spring time.
  ///
  /// The constants below are tuned so the spring has settled to within a
  /// rounding error by the end of it — otherwise the curve would arrive at its
  /// target by being cut off, which is exactly the snap it exists to avoid.
  static const _span = 1.0;

  @override
  double transformInternal(double t) {
    final omega = math.sqrt(stiffness / mass);
    final zeta = damping / (2 * math.sqrt(stiffness * mass));
    final x = t * _span;

    if (zeta < 1) {
      // Underdamped: oscillates toward the target inside a decaying envelope.
      final damped = omega * math.sqrt(1 - zeta * zeta);
      return 1 -
          math.exp(-zeta * omega * x) *
              (math.cos(damped * x) +
                  (zeta * omega / damped) * math.sin(damped * x));
    }
    // Critically damped: the fastest approach that never overshoots.
    return 1 - math.exp(-omega * x) * (1 + omega * x);
  }
}

/// The four ways anything in Gymfy is allowed to move.
abstract final class AppCurves {
  /// Arrivals and releases — a card springing back, a value landing.
  ///
  /// About 9% overshoot: visible as weight, not as a bounce you wait through.
  static const spring = SpringCurve(stiffness: 180, damping: 16);

  /// Anything whose *size* or position in a layout changes.
  ///
  /// Critically damped, so it never overshoots. Overshoot on a size change
  /// means a frame where the content is larger than the box holding it, which
  /// shows up as clipping or a scrollbar flicking in and out.
  static const settle = SpringCurve(stiffness: 200, damping: 28.3);

  /// Reserved for the few moments worth emphasising — a finished workout, a new
  /// rank. Loose enough to read as a flourish.
  static const emphasis = SpringCurve(stiffness: 150, damping: 11);

  /// Leaving. Quick and unremarkable: a thing on its way out should not ask for
  /// attention on the way.
  static const exit = Curves.easeInCubic;
}

/// How long things take.
///
/// Four steps, because a scale with more than that stops being a decision and
/// becomes a search for the number that looks right.
abstract final class AppDurations {
  /// Direct response to a finger. Anything slower feels like lag rather than
  /// feedback.
  static const press = Duration(milliseconds: 90);

  /// Small state changes — a tick appearing, a colour shifting.
  static const quick = Duration(milliseconds: 170);

  /// The default. Most things that appear, move or resize.
  static const standard = Duration(milliseconds: 260);

  /// Whole screens and sheets, where the distance travelled is larger.
  static const slow = Duration(milliseconds: 380);
}

/// [duration], or nothing at all when the system asks for reduced motion.
///
/// "Reduce motion" is an accessibility setting people turn on because movement
/// makes them ill, so it is not a preference to style around — the animation
/// simply does not happen and the widget jumps to its end state. Routing every
/// duration through here means honouring it is one call rather than a policy
/// each widget has to remember.
Duration motionOf(BuildContext context, Duration duration) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;

/// Gymfy's screen-to-screen transition.
///
/// The incoming screen slides a short way in from the right and fades; the one
/// underneath drifts the other way, dims and shrinks a little. That second half
/// is the part that matters — moving both layers at different rates is what
/// reads as depth, and it is why the outgoing screen looks like it is being
/// covered rather than simply replaced.
///
/// Deliberately shorter travel than Material's default. A full-width slide is a
/// long way to watch on every tap; a tenth of the screen plus a fade says the
/// same thing in less time.
class GymfyPageTransitionsBuilder extends PageTransitionsBuilder {
  const GymfyPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;

    return _GymfyPageTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      seeThrough: glassOf(context).enabled,
      child: child,
    );
  }
}

/// The transition itself. Stateful for three reasons, each of which was a
/// visible fault while this was a stateless chain of tweens.
///
/// **Going back mirrors going forward.** A curve applied through a tween runs
/// the same way whichever direction the animation travels. The settle spring
/// does almost all of its moving in the first third, so played backwards — on
/// every back press — it did almost nothing for two thirds of the time and
/// then snapped: the screen sat there as if the tap had been missed, then
/// vanished. Here every curve has a mirrored reverse, so a page leaves the
/// moment you ask and decelerates out, exactly as it arrived.
///
/// **On glass, the page underneath fades all the way out.** Hyper's screens
/// are transparent so the shared backdrop shows through them — which meant
/// the covered screen showed through the new one too. Two screens of text
/// were legible on top of each other for the whole transition, and at the end
/// the old one was still there at half strength until it was cut away in a
/// single frame. Both pages sit on the same backdrop, so a full cross-fade
/// over it is clean; the flat themes keep the dimmed page behind their opaque
/// one, where fading it out would open a hole instead.
///
/// **A page cleared while out of sight leaves without a performance.**
/// Tapping a tab resets it to its first screen (see ScaffoldWithNavBar). The
/// reset happens in the same frame the tab appears, so the screen that was
/// left open there used to animate away in full view, over the tab's own
/// entrance — a screen you had not asked for flashing up and sliding off. A
/// navigator that was hidden until this very frame has nothing to animate
/// for: its pages are simply already where they belong.
class _GymfyPageTransition extends StatefulWidget {
  const _GymfyPageTransition({
    required this.animation,
    required this.secondaryAnimation,
    required this.seeThrough,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;

  /// Whether screens are transparent over a shared backdrop (the glass
  /// theme), so a covered screen must fade out fully rather than dim.
  final bool seeThrough;

  final Widget child;

  @override
  State<_GymfyPageTransition> createState() => _GymfyPageTransitionState();
}

class _GymfyPageTransitionState extends State<_GymfyPageTransition> {
  static const _back = FlippedCurve(AppCurves.settle);

  static final _enterSlide = Tween<Offset>(
    begin: const Offset(0.10, 0),
    end: Offset.zero,
  );
  static final _coverSlide = Tween<Offset>(
    begin: Offset.zero,
    end: const Offset(-0.05, 0),
  );
  static final _coverScale = Tween<double>(begin: 1, end: 0.97);

  late CurvedAnimation _enterMove;
  late CurvedAnimation _enterFade;
  late CurvedAnimation _coverMove;
  late CurvedAnimation _coverFade;

  ValueListenable<TickerModeData>? _navigatorTickers;
  bool _justRevealed = false;
  bool _skipExit = false;
  bool _skipUncover = false;

  @override
  void initState() {
    super.initState();
    _wire();
  }

  void _wire() {
    _enterMove = CurvedAnimation(
      parent: widget.animation,
      curve: AppCurves.settle,
      reverseCurve: _back,
    );
    // Fades in over the first half, and on the way back fades out over the
    // first half of *that* — so a departing page is gone while it is still
    // moving, rather than hanging on at full strength.
    _enterFade = CurvedAnimation(
      parent: widget.animation,
      curve: const Interval(0, 0.55, curve: Curves.easeOut),
      reverseCurve: const Interval(0.45, 1, curve: Curves.easeIn),
    );
    _coverMove = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: AppCurves.settle,
      reverseCurve: _back,
    );
    _coverFade = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: widget.seeThrough
          ? const Interval(0, 0.6, curve: Curves.easeOut)
          : Curves.easeOut,
      reverseCurve: widget.seeThrough
          ? const Interval(0.4, 1, curve: Curves.easeIn)
          : Curves.easeIn,
    );
    widget.animation.addStatusListener(_onEnterStatus);
    widget.secondaryAnimation.addStatusListener(_onCoverStatus);
  }

  void _unwire(_GymfyPageTransition from) {
    from.animation.removeStatusListener(_onEnterStatus);
    from.secondaryAnimation.removeStatusListener(_onCoverStatus);
    _enterMove.dispose();
    _enterFade.dispose();
    _coverMove.dispose();
    _coverFade.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The ticker mode *above the navigator* — the one go_router turns off for
    // a tab that is not showing. Not this route's own: the overlay also turns
    // tickers off for a screen covered by another, and a covered screen being
    // uncovered by an ordinary back press must still animate.
    final navigator = Navigator.maybeOf(context);
    final tickers = navigator == null
        ? null
        : TickerMode.getValuesNotifier(navigator.context);
    if (tickers == _navigatorTickers) return;
    _navigatorTickers?.removeListener(_onNavigatorTickers);
    _navigatorTickers = tickers?..addListener(_onNavigatorTickers);
  }

  void _onNavigatorTickers() {
    if (!_navigatorTickers!.value.enabled) return;
    // Notified while the tab's TickerMode updates, which is before the
    // navigator beneath it applies its new pages. So a pop that lands in this
    // same frame is the tab reset, not a back press.
    _justRevealed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _justRevealed = false);
  }

  void _onEnterStatus(AnimationStatus status) {
    final skip = status == AnimationStatus.reverse
        ? _justRevealed
        : status == AnimationStatus.dismissed && _skipExit;
    if (skip != _skipExit) setState(() => _skipExit = skip);
  }

  void _onCoverStatus(AnimationStatus status) {
    final skip = status == AnimationStatus.reverse
        ? _justRevealed
        : status == AnimationStatus.dismissed && _skipUncover;
    if (skip != _skipUncover) setState(() => _skipUncover = skip);
  }

  @override
  void didUpdateWidget(_GymfyPageTransition old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation ||
        old.secondaryAnimation != widget.secondaryAnimation ||
        old.seeThrough != widget.seeThrough) {
      _unwire(old);
      _wire();
    }
  }

  @override
  void dispose() {
    _navigatorTickers?.removeListener(_onNavigatorTickers);
    _unwire(widget);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The same widgets in every state, with only the animations they follow
    // swapped. Swapping the *widgets* would remount the screen underneath —
    // its scroll position and every bit of its state gone the moment it
    // reappeared.
    final Animation<double> cover = _skipUncover
        ? kAlwaysDismissedAnimation
        : _coverMove;
    final Animation<double> coverFade = _skipUncover
        ? kAlwaysDismissedAnimation
        : _coverFade;

    return SlideTransition(
      position: _coverSlide.animate(cover),
      child: FadeTransition(
        opacity: Tween<double>(
          begin: 1,
          // On glass the covered page goes completely: it and the new page
          // share one backdrop, and anything above zero is the old screen's
          // text showing through the new one.
          end: widget.seeThrough ? 0 : 0.55,
        ).animate(coverFade),
        child: ScaleTransition(
          scale: _coverScale.animate(cover),
          child: SlideTransition(
            position: _enterSlide.animate(_enterMove),
            child: FadeTransition(
              opacity: _skipExit ? kAlwaysDismissedAnimation : _enterFade,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
