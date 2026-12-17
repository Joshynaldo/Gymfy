import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import 'glass.dart';

/// The field of colour the Hyper theme's glass sits on.
///
/// Not decoration. Blur only reads as glass when there is something behind it
/// worth blurring — over a flat black background a translucent pane is just a
/// slightly different grey, which is exactly what the first attempt at this
/// looked like. The backdrop is the other half of the material.
///
/// Three soft orbs on a dark ground, drifting slowly. Slowly is the point: fast
/// movement behind content you are trying to read is a distraction, and this
/// has to survive being on screen for a whole workout. A full cycle is a couple
/// of minutes, so it never appears to move while you look at it and never looks
/// static when you come back.
///
/// Renders nothing at all on the flat themes.
class HyperBackdrop extends StatefulWidget {
  const HyperBackdrop({super.key, required this.child});

  final Widget child;

  @override
  State<HyperBackdrop> createState() => _HyperBackdropState();
}

class _HyperBackdropState extends State<HyperBackdrop>
    with WidgetsBindingObserver {
  /// One full turn of the drift.
  static const _cycle = Duration(seconds: 120);

  /// How often the field is moved on.
  ///
  /// Not every frame, and this is the single biggest performance decision in
  /// the glass theme. The orbs travel about three pixels a *second*, so at 60
  /// frames a second each frame moved them a twentieth of a pixel — a change
  /// no one can see, bought with a full-screen repaint, a re-composite of
  /// every pane above it and a fresh blur under the navigation pill, sixty
  /// times a second for the whole session. That was a phone that never got to
  /// idle, and every other animation in the app competing with it for the
  /// GPU: on older hardware, exactly the stutter that makes the app feel slow.
  ///
  /// Five steps a second moves the field about half a pixel at a time across
  /// a gradient hundreds of pixels soft — indistinguishable from continuous —
  /// for a twelfth of the work. While something else is animating, the field
  /// simply holds between steps and its layer is reused as-is.
  static const _step = Duration(milliseconds: 200);

  /// Where in its cycle the drift is, 0..1.
  final ValueNotifier<double> _drift = ValueNotifier<double>(0);

  /// Time the drift has been running, so pausing it and starting again picks
  /// up where it left off instead of jumping.
  final Stopwatch _clock = Stopwatch();
  Timer? _timer;

  bool _wanted = false;
  AppLifecycleState? _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = WidgetsBinding.instance.lifecycleState;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Started from the theme rather than from initState. Starting it eagerly
    // left it running for the life of the app on every flat theme — nothing
    // to see, a wake-up every frame, and a widget tree that never settles. It
    // cost a phone battery all day and hung every widget test that waited for
    // the app to come to rest.
    // Reduced motion stops the drift but keeps the field. The orbs are not
    // decoration — a translucent pane over flat black is just another grey,
    // and every glass surface in the app depends on there being something
    // behind it to take colour from. So the backdrop is still painted, it
    // simply holds still.
    //
    // This one matters more than any single row fade: it is continuous, it is
    // behind everything, and it never ends. Ambient movement in the corner of
    // the eye for the whole session is exactly what somebody turns the setting
    // on to be rid of.
    _wanted =
        glassOf(context).enabled && !MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A timer, unlike a ticker, keeps firing with the app in the background.
    // Nothing is drawn then, but each tick would still wake the phone to
    // compute a position for a screen nobody is looking at.
    _lifecycle = state;
    _sync();
  }

  void _sync() {
    final run =
        _wanted &&
        (_lifecycle == null || _lifecycle == AppLifecycleState.resumed);
    if (run && _timer == null) {
      _clock.start();
      _timer = Timer.periodic(_step, (_) => _advance());
    } else if (!run && _timer != null) {
      _timer!.cancel();
      _timer = null;
      _clock.stop();
    }
  }

  void _advance() {
    final cycle = _cycle.inMilliseconds;
    _drift.value = (_clock.elapsedMilliseconds % cycle) / cycle;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!glassOf(context).enabled) return widget.child;

    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            // Repainted from the drift directly rather than through an
            // AnimatedBuilder. The builder rebuilt this subtree on every
            // step, which meant a brand-new painter each time — and the
            // painter does real work in its constructor. Handing the drift
            // to `repaint:` gives one painter that lives across the whole
            // session and is only replaced when the accent changes.
            child: CustomPaint(
              painter: _BackdropPainter(
                drift: _drift,
                accent: theme.colorScheme.primary,
                ground: const Color(0xFF07070F),
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

/// Three drifting orbs, painted as radial gradients.
///
/// A painter rather than stacked blurred `Container`s: this sits behind every
/// screen for the length of a session, and three gradient circles in one paint
/// pass is a great deal cheaper than three offscreen blur layers on the older
/// Android hardware this app targets.
class _BackdropPainter extends CustomPainter {
  _BackdropPainter({
    required ValueListenable<double> drift,
    required this.accent,
    required this.ground,
  }) : _drift = drift,
       // Computed once per painter, not once per frame. Each of these is an
       // RGB→HSL→RGB round trip and none of them depends on the drift, so
       // five of them ran sixty times a second for the entire session,
       // behind every screen, always arriving at the same five values.
       _washTop = _shift(accent, 6, 0.5).withValues(alpha: 0.46),
       _washBottom = _shift(accent, -10, 0.3).withValues(alpha: 0.36),
       _orbColours = [
         _shift(accent, 4, 1.06),
         _shift(accent, -6, 0.94),
         _shift(accent, 12, 0.98),
       ],
       _groundPaint = Paint()..color = ground,
       super(repaint: drift);

  /// 0..1, wrapping. One full turn of the drift. Read per repaint; the painter
  /// itself outlives the repaint.
  final ValueListenable<double> _drift;
  final Color accent;
  final Color ground;

  final Color _washTop;
  final Color _washBottom;
  final List<Color> _orbColours;
  final Paint _groundPaint;

  /// The accent wash covers the whole canvas and does not move, so its shader
  /// only has to be rebuilt when the canvas is a different size. Building a
  /// full-screen gradient shader every frame was the most expensive thing in
  /// this file, and it produced an identical shader each time.
  Rect? _washRect;
  Paint? _washPaint;

  @override
  void paint(Canvas canvas, Size size) {
    final t = _drift.value;
    final rect = Offset.zero & size;
    canvas.drawRect(rect, _groundPaint);

    // A wash of the accent over the whole ground before the orbs go on.
    //
    // The orbs alone left most of the screen at the ground colour, which is
    // near-black — and that is what made the glass read as smoked rather than
    // milky. A pane is only as pale as what is behind it, so the cards were
    // dark for a reason that had nothing to do with the cards. This lifts the
    // whole field into the accent's family first; the orbs are then bright
    // spots *in* a coloured ground rather than three lamps in a dark room.
    //
    // The two colours are `_washTop` / `_washBottom`, computed once in the
    // constructor. They sit at the level that reads as a lit room rather
    // than a lamp in your face — enough that the *middle* of the screen is
    // coloured rather than only the corners an orb sits in, because a card
    // in the gap between two orbs should still be a pane over something.
    // It was brighter for one round, to compensate for cards coming out
    // charcoal; the charcoal turned out to be the card's own shadow painting
    // through it, and once that was fixed the field was left shouting at a
    // problem that no longer existed.
    if (_washRect != rect) {
      _washRect = rect;
      _washPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_washTop, _washBottom],
        ).createShader(rect);
    }
    canvas.drawRect(rect, _washPaint!);

    // Three anchors, not three orbits. Each orb belongs to a corner of the
    // screen and only breathes around it: the composition is the same every
    // time you open the app, and what changes is too slow to catch.
    //
    // The hues are the accent and two neighbours of it. Keeping the whole field
    // inside one family is what stops the ground picking up a colour the
    // interface has no use for — a green wash under a purple accent reads as a
    // second, competing accent.
    _orb(
      canvas,
      size,
      t: t,
      anchor: const Offset(0.24, 0.06),
      radius: 0.78,
      colour: _orbColours[0],
      phase: 0,
      travel: const Offset(0.15, 0.10),
    );
    _orb(
      canvas,
      size,
      t: t,
      anchor: const Offset(0.95, 0.52),
      radius: 0.70,
      colour: _orbColours[1],
      phase: 0.41,
      travel: const Offset(-0.18, -0.07),
    );
    _orb(
      canvas,
      size,
      t: t,
      anchor: const Offset(0.5, 0.97),
      radius: 0.72,
      colour: _orbColours[2],
      phase: 0.72,
      travel: const Offset(0.10, -0.09),
    );
  }

  /// The accent, moved a little round the wheel and pushed towards its purest
  /// version of itself.
  ///
  /// Two orbs of exactly the accent and one of something else blend into a
  /// single soft blob and the depth goes with it; three near-neighbours keep
  /// the field reading as one light with several sources.
  ///
  /// The saturation lift is what stops the field going muddy. These are painted
  /// at low alpha over a near-black ground, and low alpha *is* a blend towards
  /// the ground — so an orb painted in the accent's own saturation arrives
  /// greyer than the accent, every time. Pushing it up first is how the colour
  /// survives the dilution.
  static Color _shift(Color colour, double degrees, double lightness) {
    final hsl = HSLColor.fromColor(colour);
    return hsl
        .withHue((hsl.hue + degrees) % 360)
        .withSaturation((hsl.saturation * 1.45).clamp(0.0, 1.0))
        .withLightness((hsl.lightness * lightness).clamp(0.0, 1.0))
        .toColor();
  }

  void _orb(
    Canvas canvas,
    Size size, {
    required double t,
    required Offset anchor,
    required double radius,
    required Color colour,
    required double phase,
    required Offset travel,
  }) {
    // A slow figure of eight around the anchor — different periods per axis, so
    // the path never repeats exactly and the field never looks like it loops.
    final angle = (t + phase) * 2 * math.pi;
    final centre = Offset(
      size.width * (anchor.dx + travel.dx * math.cos(angle)),
      size.height * (anchor.dy + travel.dy * math.sin(angle * 0.8 + phase)),
    );
    final r = size.shortestSide * radius;

    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            // Bright enough to read as colour rather than as a stain.
            //
            // The ceiling is legibility rather than taste: text sits on these
            // panes, the panes are translucent, and the field shows through
            // them. At 0.62 an orb passing behind a card is visible *in* the
            // card — which is the effect — without the numbers on it losing
            // their edge. Past about three quarters it starts to.
            colour.withValues(alpha: 0.5),
            colour.withValues(alpha: 0.36),
            colour.withValues(alpha: 0),
          ],
          // Held flat to a quarter of the radius before it falls away, which is
          // what gives an orb a body instead of a hotspot in the middle.
          stops: const [0, 0.26, 0.72],
        ).createShader(Rect.fromCircle(center: centre, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_BackdropPainter old) =>
      // No `t` here any more: the drift repaints through `repaint:`, so this
      // only has to answer "is this a different painter", which happens when
      // the accent or the ground changes.
      old.accent != accent || old.ground != ground;
}
