// V3.12e: launch to Home (change log 10). After motion A and its hold the
// loop flies into Saba ∞ Ancy and the page rises in. Ported from the 5 Dec
// prototype, `src/logo.js` `handoff()`.
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../brand/cove_logo.dart';
import '../theme/v3_tokens.dart';
import 'v3_launch.dart';

typedef _G = CoveLogoGeometry;

/// The numbers of the hand-off, in ms from the end of the 0.36 s hold.
abstract final class V3LaunchHomeMotion {
  /// The loop flies and shrinks to the header loop.
  static const double flightMs = 760;
  static const Curve flightEase = Cubic(0.6, 0, 0.2, 1);

  /// The v and e fade as the lockup lifts (`ease-out`).
  static const (double, double) veFade = (0, 260);
  static const Curve veEase = Curves.easeOut;

  /// White to the header loop's burnt (V3.12s), and the outline grows to the header's weight (`ease`).
  static const (double, double) colour = (140, 560);
  static const Curve colourEase = Curves.ease;

  /// The burnt screen fades away (`.launch { transition: opacity .5s ease }`).
  static const (double, double) burnt = (100, 600);
  static const Curve burntEase = Curves.ease;

  /// The page rises: each block from [riseStart] + [riseLead] + i × [riseStep]
  /// (i capped at [riseCap]), [riseMs] long, up [riseDy].
  static const double riseStart = 500;
  static const double riseLead = 40;
  static const double riseStep = 70;
  static const int riseCap = 7;
  static const double riseMs = 640;
  static const double riseDy = 18;
  static const Curve riseEase = Cubic(0.22, 1, 0.36, 1);

  /// The bottom bar after the blocks.
  static const double navMs = 560;
  static const double navDy = 14;

  /// From the landing: Saba and Ancy slide [namesDx] out from the loop, then
  /// the photos and the gear.
  static const double headerMs = 460;
  static const double namesDx = 8;
  static const double avatarDelay = 80;
  static const double trailingDelay = 120;

  /// Not on Home, Welcome: the burnt fades over 0.5 s; Reduce Motion: 0.38 s.
  static const double pageFadeMs = 500;
  static const double stillFadeMs = 380;

  /// The last block finishes rising.
  static double get flightTotalMs =>
      riseStart + riseLead + riseCap * riseStep + riseMs;

  static double seg(double ms, (double, double) w) =>
      ((ms - w.$1) / (w.$2 - w.$1)).clamp(0.0, 1.0);

  static double eased(double ms, double start, double length, Curve c) =>
      c.transform(((ms - start) / length).clamp(0.0, 1.0));
}

typedef _M = V3LaunchHomeMotion;

/// How the launch hands over, decided when the exit begins.
enum V3LaunchMode {
  /// The launch is on screen; Home waits, hidden.
  pending,

  /// The loop flies into the Home header and Home rises in.
  flight,

  /// The first page is not Home: the burnt fades and the page rises in.
  // NO-FRAME: launch to a page other than Home (change log 10 words only).
  page,

  /// No home yet: the burnt fades to Welcome (PROPOSED).
  welcome,

  /// Reduce Motion: the still lockup fades; the page is simply there.
  still,

  /// Nothing plays (a normal visit, a resume, the launch is over).
  settled,
}

/// What rises.
enum V3LaunchRiseKind {
  /// A Home block (headline, card, widget, pill, foot line).
  block,

  /// The bottom bar.
  nav,

  /// The whole first page when it is not Home.
  page,
}

/// The header loop the flight lands on.
@immutable
class V3LaunchLanding {
  /// Global position of the loop box's top-left.
  final Offset origin;

  /// Global pixels per box pixel (text scaling included).
  final double scale;
  final Size boxSize;
  final CoveLogoPainter painter;

  const V3LaunchLanding({
    required this.origin,
    required this.scale,
    required this.boxSize,
    required this.painter,
  });

  Rect get rect => origin & (boxSize * scale);
}

/// Shared by the gate, Home's blocks and header, and the bar.
class V3LaunchHandoff extends ChangeNotifier {
  V3LaunchHandoff({
    required bool playing,
    this.clock,
    this.choreographed = true,
  }) : _mode = playing && choreographed
           ? V3LaunchMode.pending
           : V3LaunchMode.settled;

  /// Settled from the start: a normal visit.
  V3LaunchHandoff.settled()
    : _mode = V3LaunchMode.settled,
      clock = null,
      choreographed = false;

  /// The exit controller; [ms] reads it.
  final AnimationController? clock;

  /// Whether the exit is this hand-off (otherwise the blocks never hide).
  final bool choreographed;

  V3LaunchMode _mode;
  V3LaunchMode get mode => _mode;

  /// Global rect of the launch lockup when the exit began.
  Rect? sourceLockup;

  /// Tests: keep the flier on the landing frame and the header loop hidden.
  @visibleForTesting
  static bool debugHoldLanding = false;

  final Set<_V3LaunchRiseState> _rises = <_V3LaunchRiseState>{};
  final Map<_V3LaunchRiseState, int> _order = <_V3LaunchRiseState, int>{};
  int _seen = 0;
  _V3LaunchPairNamesState? _header;
  final Set<_V3LaunchWelcomeMarkState> _welcome = <_V3LaunchWelcomeMarkState>{};

  Listenable? _listenable;
  Listenable get listenable =>
      _listenable ??= Listenable.merge(<Listenable?>[this, clock]);

  /// Ms since the exit began.
  double get ms {
    final c = clock;
    if (c == null) return 0;
    return c.value * (c.duration?.inMicroseconds ?? 0) / 1000;
  }

  /// Blocks counted as on screen when the exit began.
  int get seenCount => _seen;

  /// Order of a rise among the blocks on screen, or null.
  int? orderOf(State state) => _order[state];

  /// Decides the mode and orders the blocks on screen, top to bottom.
  V3LaunchMode begin({
    required bool reduceMotion,
    required Rect? lockup,
    required Size screen,
  }) {
    if (_mode != V3LaunchMode.pending) return _mode;
    sourceLockup = lockup;
    if (!choreographed || reduceMotion) {
      _mode = V3LaunchMode.still;
    } else if (lockup != null && (_header?.landing(screen) != null)) {
      _mode = V3LaunchMode.flight;
    } else if (_welcome.any((w) => w.isCurrent)) {
      _mode = V3LaunchMode.welcome;
    } else {
      // NO-FRAME: also Home with one member (no loop between the names to
      // land on), which takes the page path.
      _mode = V3LaunchMode.page;
    }
    if (_mode == V3LaunchMode.flight) {
      final placed = <(_V3LaunchRiseState, Rect)>[];
      for (final r in _rises) {
        if (r.widget.kind != V3LaunchRiseKind.block) continue;
        final rect = r.globalRect();
        if (rect == null) continue;
        if (rect.top >= screen.height || rect.bottom <= 0) continue;
        placed.add((r, rect));
      }
      placed.sort((a, b) {
        final dy = a.$2.top - b.$2.top;
        if (dy.abs() > 0.5) return dy.sign.toInt();
        return a.$2.left.compareTo(b.$2.left);
      });
      for (var i = 0; i < placed.length; i++) {
        _order[placed[i].$1] = i;
      }
      _seen = placed.length;
    }
    notifyListeners();
    return _mode;
  }

  /// Where the header loop is now, if the flight can land on it.
  V3LaunchLanding? landing(Size screen) => _header?.landing(screen);

  /// The flight has landed: the screen reader goes to Home's first element.
  void landed() {
    if (_mode == V3LaunchMode.flight) _header?.focus();
  }

  /// The exit is over.
  void settle() {
    if (_mode == V3LaunchMode.settled) return;
    _mode = V3LaunchMode.settled;
    _order.clear();
    notifyListeners();
  }

  /// Opacity and lift of a rise right now.
  (double opacity, double dy) riseValues(State state, V3LaunchRiseKind kind) {
    final t = ms;
    switch (_mode) {
      case V3LaunchMode.pending:
        return kind == V3LaunchRiseKind.page ? (1, 0) : (0, 0);
      case V3LaunchMode.flight:
        switch (kind) {
          case V3LaunchRiseKind.page:
            return (1, 0);
          case V3LaunchRiseKind.block:
            final i = _order[state];
            if (i == null) return (1, 0);
            final start =
                _M.riseStart +
                _M.riseLead +
                math.min(i, _M.riseCap) * _M.riseStep;
            final p = _M.eased(t, start, _M.riseMs, _M.riseEase);
            return (p, _M.riseDy * (1 - p));
          case V3LaunchRiseKind.nav:
            final start =
                _M.riseStart +
                _M.riseLead +
                math.min(_seen, _M.riseCap) * _M.riseStep;
            final p = _M.eased(t, start, _M.navMs, _M.riseEase);
            return (p, _M.navDy * (1 - p));
        }
      case V3LaunchMode.page:
        if (kind != V3LaunchRiseKind.page) return (1, 0);
        final p = _M.eased(t, _M.riseLead, _M.riseMs, _M.riseEase);
        return (p, _M.riseDy * (1 - p));
      case V3LaunchMode.welcome:
      case V3LaunchMode.still:
      case V3LaunchMode.settled:
        return (1, 0);
    }
  }

  /// Opacity of a header part ([delay] after the landing); 0 while pending.
  double headerOpacity(double delay) => switch (_mode) {
    V3LaunchMode.pending => 0,
    V3LaunchMode.flight => _M.eased(
      ms,
      _M.flightMs + delay,
      _M.headerMs,
      _M.riseEase,
    ),
    _ => 1,
  };

  /// Whether the header's own loop shows (it is hidden while the flier flies).
  bool get headerLoopShown => switch (_mode) {
    V3LaunchMode.pending => false,
    V3LaunchMode.flight => !debugHoldLanding && ms >= _M.flightMs,
    _ => true,
  };
}

/// Puts the [V3LaunchHandoff] above the app.
class V3LaunchScope extends InheritedWidget {
  final V3LaunchHandoff handoff;

  const V3LaunchScope({super.key, required this.handoff, required super.child});

  static V3LaunchHandoff? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<V3LaunchScope>()?.handoff;

  @override
  bool updateShouldNotify(V3LaunchScope old) => old.handoff != handoff;
}

/// Holds a block back while the launch plays, then rises it in. Always the
/// same Opacity and Transform, so the tree never changes shape; at rest they
/// are 1 and zero (no layer).
class V3LaunchRise extends StatefulWidget {
  final V3LaunchRiseKind kind;
  final Widget child;

  const V3LaunchRise({super.key, required this.child})
    : kind = V3LaunchRiseKind.block;

  const V3LaunchRise.nav({super.key, required this.child})
    : kind = V3LaunchRiseKind.nav;

  const V3LaunchRise.page({super.key, required this.child})
    : kind = V3LaunchRiseKind.page;

  @override
  State<V3LaunchRise> createState() => _V3LaunchRiseState();
}

class _V3LaunchRiseState extends State<V3LaunchRise> {
  V3LaunchHandoff? _handoff;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final h = V3LaunchScope.maybeOf(context);
    if (!identical(h, _handoff)) {
      _handoff?._rises.remove(this);
      _handoff = h;
      if (h != null && h.mode == V3LaunchMode.pending) h._rises.add(this);
    }
  }

  @override
  void dispose() {
    _handoff?._rises.remove(this);
    _handoff?._order.remove(this);
    super.dispose();
  }

  Rect? globalRect() {
    final ro = context.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) return null;
    return ro.localToGlobal(Offset.zero) & ro.size;
  }

  Widget _wrap(double opacity, double dy) =>
      V3LaunchFadeBox(opacity: opacity, dy: dy, child: widget.child);

  @override
  Widget build(BuildContext context) {
    final h = _handoff;
    if (h == null) return _wrap(1, 0);
    return ListenableBuilder(
      listenable: h.listenable,
      builder: (context, _) {
        final (o, dy) = h.riseValues(this, widget.kind);
        return _wrap(o, dy);
      },
    );
  }
}

/// Fades and lifts its child. Unlike [Opacity] it adds no layer at 1, so a
/// normal visit paints exactly as before.
class V3LaunchFadeBox extends SingleChildRenderObjectWidget {
  final double opacity;
  final double dy;

  const V3LaunchFadeBox({
    super.key,
    required this.opacity,
    this.dy = 0,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFadeBox(opacity, dy);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderFadeBox)
      ..opacity = opacity
      ..dy = dy;
  }
}

class _RenderFadeBox extends RenderProxyBox {
  _RenderFadeBox(this._opacity, this._dy);

  double _opacity;
  set opacity(double v) {
    if (v == _opacity) return;
    final wasLayer = alwaysNeedsCompositing;
    final wasHidden = _opacity <= 0;
    _opacity = v;
    if (wasLayer != alwaysNeedsCompositing) markNeedsCompositingBitsUpdate();
    if (wasHidden != (_opacity <= 0)) markNeedsSemanticsUpdate();
    markNeedsPaint();
  }

  double _dy;
  set dy(double v) {
    if (v == _dy) return;
    _dy = v;
    markNeedsPaint();
  }

  int get _alpha => (_opacity.clamp(0.0, 1.0) * 255).round();

  @override
  bool get alwaysNeedsCompositing =>
      child != null && _alpha > 0 && _alpha < 255;

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null || _alpha == 0) {
      layer = null;
      return;
    }
    final at = offset + Offset(0, _dy);
    if (_alpha == 255) {
      layer = null;
      context.paintChild(child, at);
      return;
    }
    layer = context.pushOpacity(
      at,
      _alpha,
      (c, o) => c.paintChild(child, o),
      oldLayer: layer as OpacityLayer?,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintOffset(
        offset: Offset(0, _dy),
        position: position,
        hitTest: (r, p) => super.hitTestChildren(r, position: p),
      );

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.translateByDouble(0, _dy, 0, 1);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_alpha > 0) super.visitChildrenForSemantics(visitor);
  }
}

/// A header part (the photos, the gear) that fades in after the landing.
class V3LaunchHeaderFade extends StatelessWidget {
  final double delayMs;
  final Widget child;

  const V3LaunchHeaderFade({
    super.key,
    required this.delayMs,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final h = V3LaunchScope.maybeOf(context);
    if (h == null) return V3LaunchFadeBox(opacity: 1, child: child);
    return ListenableBuilder(
      listenable: h.listenable,
      builder: (context, _) =>
          V3LaunchFadeBox(opacity: h.headerOpacity(delayMs), child: child),
    );
  }
}

/// Marks Welcome, so a cold open with no home fades to it (PROPOSED).
class V3LaunchWelcomeMark extends StatefulWidget {
  final Widget child;

  const V3LaunchWelcomeMark({super.key, required this.child});

  @override
  State<V3LaunchWelcomeMark> createState() => _V3LaunchWelcomeMarkState();
}

class _V3LaunchWelcomeMarkState extends State<V3LaunchWelcomeMark> {
  V3LaunchHandoff? _handoff;

  bool get isCurrent => mounted && (ModalRoute.isCurrentOf(context) ?? true);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final h = V3LaunchScope.maybeOf(context);
    if (!identical(h, _handoff)) {
      _handoff?._welcome.remove(this);
      _handoff = h;
      if (h != null && h.mode == V3LaunchMode.pending) h._welcome.add(this);
    }
  }

  @override
  void dispose() {
    _handoff?._welcome.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Home's Saba ∞ Ancy during the hand-off: hidden while the launch plays, the
/// loop appears when the flier lands, then the names slide out from it.
/// [builder] gets the key to put on the loop (see [CovePairNames.loopBoxKey]).
class V3LaunchPairNames extends StatefulWidget {
  final Widget Function(GlobalKey loopBoxKey) builder;

  const V3LaunchPairNames({super.key, required this.builder});

  @override
  State<V3LaunchPairNames> createState() => _V3LaunchPairNamesState();
}

class _V3LaunchPairNamesState extends State<V3LaunchPairNames> {
  final GlobalKey _loopBoxKey = GlobalKey(debugLabel: 'v3_launch_header_loop');
  V3LaunchHandoff? _handoff;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final h = V3LaunchScope.maybeOf(context);
    if (!identical(h, _handoff)) {
      if (identical(_handoff?._header, this)) _handoff?._header = null;
      _handoff = h;
      if (h != null && h.mode == V3LaunchMode.pending) h._header = this;
    }
  }

  @override
  void dispose() {
    if (identical(_handoff?._header, this)) _handoff?._header = null;
    super.dispose();
  }

  V3LaunchLanding? landing(Size screen) {
    if (!mounted || !(ModalRoute.isCurrentOf(context) ?? true)) return null;
    var ro = _loopBoxKey.currentContext?.findRenderObject();
    while (ro is RenderProxyBox && ro is! RenderCustomPaint) {
      ro = ro.child;
    }
    if (ro is! RenderCustomPaint || !ro.attached || !ro.hasSize) return null;
    final painter = ro.painter;
    if (painter is! CoveLogoPainter) return null;
    final m = ro.getTransformTo(null);
    final origin = MatrixUtils.transformPoint(m, Offset.zero);
    final right = MatrixUtils.transformPoint(m, Offset(ro.size.width, 0));
    final scale = (right.dx - origin.dx) / ro.size.width;
    final l = V3LaunchLanding(
      origin: origin,
      scale: scale,
      boxSize: ro.size,
      painter: painter,
    );
    if (!(Offset.zero & screen).overlaps(l.rect)) return null;
    return l;
  }

  void focus() {
    if (!mounted) return;
    context.findRenderObject()?.sendSemanticsEvent(const FocusSemanticEvent());
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.builder(_loopBoxKey);
    final h = _handoff;
    if (h == null) {
      return _PairReveal(
        loopBoxKey: _loopBoxKey,
        names: 1,
        loop: true,
        child: child,
      );
    }
    return ListenableBuilder(
      listenable: h.listenable,
      builder: (context, child) => _PairReveal(
        loopBoxKey: _loopBoxKey,
        names: h.headerOpacity(0),
        loop: h.headerLoopShown,
        child: child,
      ),
      child: child,
    );
  }
}

class _PairReveal extends SingleChildRenderObjectWidget {
  final GlobalKey loopBoxKey;
  final double names;
  final bool loop;

  const _PairReveal({
    required this.loopBoxKey,
    required this.names,
    required this.loop,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPairReveal(loopBoxKey, names, loop);

  @override
  void updateRenderObject(BuildContext context, _RenderPairReveal ro) {
    ro
      ..loopBoxKey = loopBoxKey
      ..names = names
      ..loop = loop;
  }
}

/// Paints the names row as three pieces: the first name (left of the loop),
/// the loop, the second name (right of it). At rest it paints as is.
class _RenderPairReveal extends RenderProxyBox {
  _RenderPairReveal(this._loopBoxKey, this._names, this._loop);

  GlobalKey _loopBoxKey;
  set loopBoxKey(GlobalKey v) {
    if (v == _loopBoxKey) return;
    _loopBoxKey = v;
    markNeedsPaint();
  }

  double _names;
  set names(double v) {
    if (v == _names) return;
    final was = _atRest;
    _names = v;
    if (was != _atRest) markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  bool _loop;
  set loop(bool v) {
    if (v == _loop) return;
    final was = _atRest;
    _loop = v;
    if (was != _atRest) markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  bool get _atRest => _loop && _names >= 1;

  @override
  bool get alwaysNeedsCompositing => child != null && !_atRest;

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (_atRest) {
      context.paintChild(child, offset);
      return;
    }
    final ro = _loopBoxKey.currentContext?.findRenderObject();
    final alpha = (_names.clamp(0.0, 1.0) * 255).round();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) {
      if (alpha > 0) {
        context.pushOpacity(offset, alpha, (c, o) => c.paintChild(child, o));
      }
      return;
    }
    final box = MatrixUtils.transformRect(
      ro.getTransformTo(this),
      Offset.zero & ro.size,
    );
    // The loop's outline (0.017 em) sits outside its box; the 0.34 em gap
    // keeps the names clear of this margin.
    final mid = box.inflate(box.height * 0.08);
    final big = (Offset.zero & size).inflate(1e4);
    final left = Rect.fromLTRB(big.left, big.top, mid.left, big.bottom);
    final rest = Path.combine(
      PathOperation.difference,
      Path()..addRect(big),
      Path()
        ..addRect(left)
        ..addRect(mid),
    );
    final dx = V3LaunchHomeMotion.namesDx * (1 - _names);
    if (alpha > 0) {
      context.pushClipRect(needsCompositing, offset, left, (c, o) {
        c.pushOpacity(
          o,
          alpha,
          (c2, o2) => c2.paintChild(child, o2 + Offset(dx, 0)),
        );
      });
      context.pushClipPath(needsCompositing, offset, big, rest, (c, o) {
        c.pushOpacity(
          o,
          alpha,
          (c2, o2) => c2.paintChild(child, o2 - Offset(dx, 0)),
        );
      });
    }
    if (_loop) {
      context.pushClipRect(
        needsCompositing,
        offset,
        mid,
        (c, o) => c.paintChild(child, o),
      );
    }
  }
}

/// The exit for V3.12e: the loop flies into the Home header and the page
/// rises in; on another first page the burnt fades and that page rises; on
/// Welcome the burnt fades; with Reduce Motion the still lockup fades.
class V3LaunchHomeExit extends V3LaunchExit {
  const V3LaunchHomeExit();

  @override
  bool get choreographed => true;

  @override
  Duration get duration =>
      Duration(microseconds: (_M.flightTotalMs * 1000).round());

  @override
  Duration durationFor(V3LaunchMode mode) => switch (mode) {
    V3LaunchMode.flight => duration,
    V3LaunchMode.page => Duration(
      microseconds: ((_M.riseLead + _M.riseStep + _M.navMs) * 1000).round(),
    ),
    V3LaunchMode.welcome => Duration(
      microseconds: (_M.pageFadeMs * 1000).round(),
    ),
    _ => Duration(microseconds: (_M.stillFadeMs * 1000).round()),
  };

  @override
  Duration interactiveAfter(V3LaunchMode mode) => switch (mode) {
    V3LaunchMode.flight => Duration(microseconds: (_M.flightMs * 1000).round()),
    V3LaunchMode.page || V3LaunchMode.welcome => Duration(
      microseconds: (_M.pageFadeMs * 1000).round(),
    ),
    _ => durationFor(mode),
  };

  @override
  Widget build(BuildContext context, V3LaunchExitDetails details) {
    final h = details.handoff;
    return AnimatedBuilder(
      animation: details.progress,
      builder: (context, _) {
        final ms = h.ms;
        switch (h.mode) {
          case V3LaunchMode.flight:
            final burnt = 1 - _M.burntEase.transform(_M.seg(ms, _M.burnt));
            return Stack(
              fit: StackFit.expand,
              children: [
                Opacity(
                  opacity: burnt,
                  child: const ColoredBox(color: V3Colors.burnt),
                ),
                CustomPaint(
                  key: V3LaunchFlightPainter.overlayKey,
                  painter: V3LaunchFlightPainter(handoff: h, ms: ms),
                ),
              ],
            );
          case V3LaunchMode.page:
          case V3LaunchMode.welcome:
            return Opacity(
              opacity:
                  1 -
                  Curves.ease.transform((ms / _M.pageFadeMs).clamp(0.0, 1.0)),
              child: details.launch,
            );
          default:
            return Opacity(
              opacity:
                  1 -
                  Curves.ease.transform((ms / _M.stillFadeMs).clamp(0.0, 1.0)),
              child: details.launch,
            );
        }
      },
    );
  }
}

/// Draws the flying lockup: the loop moves and shrinks onto the header loop,
/// the v and e fade. On the landing frame it is the header's own painter.
class V3LaunchFlightPainter extends CustomPainter {
  final V3LaunchHandoff handoff;
  final double ms;

  V3LaunchFlightPainter({required this.handoff, required this.ms});

  static final GlobalKey overlayKey = GlobalKey(debugLabel: 'v3_launch_flight');

  /// The flier's rect (global) at [ms], or null when it is not drawn.
  static Rect? flierRect(V3LaunchHandoff h, double ms, Size screen) {
    final p = _place(h, ms, screen);
    if (p == null) return null;
    return p.$1 & (_G.markSize * p.$2);
  }

  /// Global origin and px per logo unit of the loop at [ms].
  static (Offset, double, V3LaunchLanding, double)? _place(
    V3LaunchHandoff h,
    double ms,
    Size screen,
  ) {
    final src = h.sourceLockup;
    final dst = h.landing(screen);
    if (src == null || dst == null) return null;
    final hold = V3LaunchHandoff.debugHoldLanding;
    if (ms >= _M.flightMs && !hold) return null;
    final e = hold
        ? 1.0
        : _M.flightEase.transform((ms / _M.flightMs).clamp(0.0, 1.0));
    final k0 = src.width / _G.lockupSize.width;
    final k1 = dst.scale * dst.boxSize.width / _G.markSize.width;
    if (e >= 1) return (dst.origin, k1, dst, e);
    return (
      Offset.lerp(src.topLeft, dst.origin, e)!,
      k0 + (k1 - k0) * e,
      dst,
      e,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ro = overlayKey.currentContext?.findRenderObject();
    if (ro is! RenderBox || !ro.attached) return;
    final screen = ro.size;
    final p = _place(handoff, ms, screen);
    if (p == null) return;
    final (origin, k, dst, e) = p;
    final local = ro.globalToLocal(origin);
    final cp = V3LaunchHandoff.debugHoldLanding
        ? 1.0
        : _M.colourEase.transform(_M.seg(ms, _M.colour));
    final header = dst.painter;
    if (e >= 1 && cp >= 1) {
      // The landing frame: exactly what the header draws.
      canvas.save();
      canvas.translate(local.dx, local.dy);
      canvas.scale(dst.scale);
      header.paint(canvas, dst.boxSize);
      canvas.restore();
      return;
    }
    // White to the header loop's own colour (burnt, V3.12s).
    final color = Color.lerp(V3Colors.paper, header.color, cp)!;
    final outlinePx = header.outline * dst.scale * cp;
    canvas.save();
    canvas.translate(local.dx, local.dy);
    canvas.scale(k);
    final fill = Paint()
      ..color = color
      ..isAntiAlias = true;
    canvas.drawPath(_G.loop, fill);
    if (outlinePx > 0) {
      canvas.drawPath(
        _G.loop,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * outlinePx / k
          ..isAntiAlias = true,
      );
    }
    final ve = 1 - _M.veEase.transform(_M.seg(ms, _M.veFade));
    if (ve > 0) {
      final p = Paint()
        ..color = color.withValues(alpha: color.a * ve)
        ..isAntiAlias = true;
      canvas.drawPath(_G.v, p);
      canvas.drawPath(_G.e, p);
    }
    canvas.restore();
  }

  /// V3.12n: only when the flight moves (it reads the landing live, and the
  /// landing only moves while the exit clock runs).
  @override
  bool shouldRepaint(V3LaunchFlightPainter old) =>
      old.ms != ms || !identical(old.handoff, handoff);
}
