import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderConstrainedBox;

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_primary_icons.dart';

/// One thing Cove is for, shown on the Welcome wheel (change 02).
class V3WelcomeFeature {
  final V3PrimaryIconKey icon;
  final String title;
  final String line;
  const V3WelcomeFeature(this.icon, this.title, this.line);
}

/// The copy table of change 02, in order (prototype `FEATS`).
const List<V3WelcomeFeature> kV3WelcomeFeatures = [
  V3WelcomeFeature(
    V3PrimaryIconKey.spend,
    'Money, made clear',
    'Spends, bills and savings, seen by both of you.',
  ),
  V3WelcomeFeature(
    V3PrimaryIconKey.loan,
    'Loan-free, sooner',
    'Watch every EMI shrink, and see the day you’re free.',
  ),
  V3WelcomeFeature(
    V3PrimaryIconKey.plan,
    'Time for each other',
    'One shared calendar for plans, chores and habits.',
  ),
];

/// Where one tile sits, relative to the tile in focus.
@immutable
class V3WelcomeTileStyle {
  /// Tile centre from the focus centre, in logical pixels.
  final Offset offset;
  final double scale;

  /// Degrees, clockwise.
  final double tilt;

  /// Blur sigma (CSS `blur(px)` is the standard deviation).
  final double blur;
  final double opacity;

  const V3WelcomeTileStyle({
    required this.offset,
    required this.scale,
    required this.tilt,
    required this.blur,
    required this.opacity,
  });
}

/// The circle maths of change 02 (prototype `featStyle`, `featD`).
abstract final class V3WelcomeWheelMath {
  /// Tiles on the ring: the three features, three times round (`WHEEL`).
  static const int ringSize = 9;
  static const double radius = 380;
  static const double degreesPerStep = 17;
  static const double tiltPerStep = 10;
  static const List<double> _scale = [1, 0.8, 0.7, 0.6];
  static const List<double> _opacity = [1, 0.85, 0.6, 0];
  static const List<double> _blur = [0, 2.5, 4, 5];

  /// Signed steps from the focus position [pos] to ring tile [k], wrapped
  /// into (-4.5, 4.5].
  static double stepsFrom(int k, double pos) {
    var d = ((k - pos) % ringSize + ringSize) % ringSize;
    if (d > ringSize / 2) d -= ringSize;
    return d;
  }

  static double _at(List<double> table, double a) {
    if (a >= table.length - 1) return table.last;
    final i = a.floor();
    final t = a - i;
    return table[i] + (table[i + 1] - table[i]) * t;
  }

  /// The tile [d] steps from focus; fractional while the wheel turns.
  static V3WelcomeTileStyle tile(double d) {
    final a = d.abs();
    final th = d * degreesPerStep * math.pi / 180;
    return V3WelcomeTileStyle(
      offset: Offset(math.sin(th) * radius, (1 - math.cos(th)) * radius),
      scale: _at(_scale, a),
      tilt: d * tiltPerStep,
      blur: _at(_blur, a),
      opacity: _at(_opacity, a),
    );
  }
}

/// The Welcome wheel (change 02): money, loans and time as white tiles on a
/// circle, with the focused feature's title and line under it. It is one
/// adjustable control for a screen reader.
///
/// Turns by itself every [turnEvery] (paused while the page is covered, the
/// app is in the background, a finger is on it, a screen reader is on, or
/// Reduce Motion is on). A swipe or a tile tap turns it and restarts the
/// timer.
class V3WelcomeWheel extends StatefulWidget {
  static const ValueKey<String> wheelKey = ValueKey<String>('v3_welcome_wheel');
  static const ValueKey<String> titleKey = ValueKey<String>(
    'v3_welcome_feature_title',
  );
  static const ValueKey<String> lineKey = ValueKey<String>(
    'v3_welcome_feature_line',
  );
  static ValueKey<String> tileKey(int k) => ValueKey<String>('v3_welcome_tile_$k');

  static const Duration turnEvery = Duration(milliseconds: 2600);
  static const Duration turnDuration = Duration(milliseconds: 700);

  /// The words fade out, then in (prototype `.wel-ben.swap`, 180 ms each).
  static const Duration wordsFade = Duration(milliseconds: 360);

  /// Strip height and the focus tile's top inside it (prototype `.wel-strip`).
  static const double stripHeight = 170;
  static const double focusTop = 14;
  static const double tileSize = 96;
  static const double iconSize = 56;

  /// Every tile keeps the same roundness: 19.8% of its size (19 at 96).
  static const double tileRadius = tileSize * 0.198;
  static const double edgeWidth = 0.6;
  static const Size glowSize = Size(109, 97);
  static const double glowOpacity = 0.22;
  static const double glowSigma = 20;

  /// Gap from the wheel to the feature title.
  static const double wordsGap = 19;

  /// The line breaks into two even lines at this width.
  static const double lineMaxWidth = 264;

  /// Horizontal padding for the words (the wheel itself runs edge to edge).
  final double wordsPadding;

  const V3WelcomeWheel({super.key, this.wordsPadding = V3Space.pageMargin});

  @override
  State<V3WelcomeWheel> createState() => V3WelcomeWheelState();
}

class V3WelcomeWheelState extends State<V3WelcomeWheel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pos = AnimationController.unbounded(
    vsync: this,
  );
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  int _target = 0;
  double _dragDx = 0;
  bool _fingerDown = false;
  bool _appResumed = true;
  bool _visible = true;
  bool _screenReader = false;
  bool _reduceMotion = false;

  /// The feature in focus, 0 to 2.
  int get feature => _target % kV3WelcomeFeatures.length;

  /// Whether the automatic turn is running (for tests).
  @visibleForTesting
  bool get isAutoTurning => _timer != null;

  /// The wheel's position in steps; fractional while it turns (for tests).
  @visibleForTesting
  double get position => _pos.value;

  @override
  void initState() {
    super.initState();
    final s = WidgetsBinding.instance.lifecycleState;
    _appResumed = s == null || s == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) {
        _appResumed = s == AppLifecycleState.resumed;
        _syncTimer();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    _screenReader = MediaQuery.accessibleNavigationOf(context);
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    _pos.dispose();
    super.dispose();
  }

  bool get _shouldAutoTurn =>
      _visible && _appResumed && !_fingerDown && !_screenReader && !_reduceMotion;

  void _syncTimer() {
    if (!_shouldAutoTurn) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(V3WelcomeWheel.turnEvery, (_) => turn(1));
    }
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = null;
    _syncTimer();
  }

  /// Turns the wheel [steps] (positive brings the next feature into focus).
  /// A [byUser] turn restarts the timer.
  void turn(int steps, {bool byUser = false}) {
    if (!mounted || steps == 0) return;
    setState(() => _target += steps);
    if (_reduceMotion) {
      _pos.stop();
      _pos.value = _target.toDouble();
    } else {
      _pos.animateTo(
        _target.toDouble(),
        duration: V3WelcomeWheel.turnDuration,
        curve: V3Motion.flowOut,
      );
    }
    if (byUser) _restartTimer();
  }

  void _goTo(int k) {
    final steps = V3WelcomeWheelMath.stepsFrom(k, _target.toDouble()).round();
    turn(steps, byUser: true);
  }

  void _finger(bool down) {
    _fingerDown = down;
    if (down) {
      _syncTimer();
    } else {
      _restartTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = kV3WelcomeFeatures.length;
    final f = kV3WelcomeFeatures[feature];
    final next = kV3WelcomeFeatures[(feature + 1) % n];
    final prev = kV3WelcomeFeatures[(feature + n - 1) % n];
    Widget strip = AnimatedBuilder(
      animation: _pos,
      builder: (context, _) => _strip(_pos.value),
    );
    if (_reduceMotion) {
      strip = AnimatedSwitcher(
        duration: V3WelcomeWheel.wordsFade,
        child: KeyedSubtree(key: ValueKey<int>(_target), child: strip),
      );
    }
    return Semantics(
      key: V3WelcomeWheel.wheelKey,
      container: true,
      value: '${f.title}, ${feature + 1} of $n',
      hint: f.line,
      increasedValue: '${next.title}, ${(feature + 1) % n + 1} of $n',
      decreasedValue: '${prev.title}, ${(feature + n - 1) % n + 1} of $n',
      onIncrease: () => turn(1, byUser: true),
      onDecrease: () => turn(-1, byUser: true),
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Listener(
              onPointerDown: (_) => _finger(true),
              onPointerUp: (_) => _finger(false),
              onPointerCancel: (_) => _finger(false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => _dragDx = 0,
                onHorizontalDragUpdate: (d) => _dragDx += d.delta.dx,
                onHorizontalDragEnd: (_) {
                  if (_dragDx.abs() > 30) {
                    turn(_dragDx < 0 ? 1 : -1, byUser: true);
                  }
                  _dragDx = 0;
                },
                child: SizedBox(
                  height: V3WelcomeWheel.stripHeight,
                  child: strip,
                ),
              ),
            ),
            const SizedBox(height: V3WelcomeWheel.wordsGap),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: widget.wordsPadding),
              child: _words(f),
            ),
          ],
        ),
      ),
    );
  }

  Widget _words(V3WelcomeFeature f) {
    final slide = !_reduceMotion;
    return AnimatedSwitcher(
      duration: V3WelcomeWheel.wordsFade,
      switchInCurve: const Interval(0.5, 1, curve: Curves.easeOut),
      switchOutCurve: const Interval(0.5, 1, curve: Curves.easeOut),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, anim) {
        final fade = FadeTransition(opacity: anim, child: child);
        if (!slide) return fade;
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(anim),
          child: fade,
        );
      },
      child: Column(
        key: ValueKey<String>(f.title),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            f.title,
            key: V3WelcomeWheel.titleKey,
            textAlign: TextAlign.center,
            style: V3Text.welcomeFeature.copyWith(color: V3Colors.ink),
          ),
          const SizedBox(height: V3Space.sm),
          _MaxWidth(
            maxWidth: V3WelcomeWheel.lineMaxWidth,
            child: Text(
              f.line,
              key: V3WelcomeWheel.lineKey,
              textAlign: TextAlign.center,
              style: V3Text.welcomeLine.copyWith(color: V3Colors.graphite),
            ),
          ),
        ],
      ),
    );
  }

  Widget _strip(double pos) {
    const size = V3WelcomeWheel.tileSize;
    const focusCentreY = V3WelcomeWheel.focusTop + size / 2;
    final focusRing =
        _target % V3WelcomeWheelMath.ringSize;
    // Paint the far tiles first so the focus tile sits on top.
    final order = List<int>.generate(V3WelcomeWheelMath.ringSize, (k) => k)
      ..sort((a, b) => V3WelcomeWheelMath.stepsFrom(b, pos).abs().compareTo(
            V3WelcomeWheelMath.stepsFrom(a, pos).abs(),
          ));
    return LayoutBuilder(
      builder: (context, c) {
        final cx = c.maxWidth / 2;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: cx - V3WelcomeWheel.glowSize.width / 2,
              top: focusCentreY - V3WelcomeWheel.glowSize.height / 2,
              width: V3WelcomeWheel.glowSize.width,
              height: V3WelcomeWheel.glowSize.height,
              child: IgnorePointer(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: V3WelcomeWheel.glowSigma,
                    sigmaY: V3WelcomeWheel.glowSigma,
                    tileMode: TileMode.decal,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: V3Colors.welcomeGlow.withValues(
                        alpha: V3WelcomeWheel.glowOpacity,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            for (final k in order)
              if (V3WelcomeWheelMath.stepsFrom(k, pos).abs() < 3)
                _tile(
                  k,
                  V3WelcomeWheelMath.tile(V3WelcomeWheelMath.stepsFrom(k, pos)),
                  cx,
                  focusCentreY,
                  focused: k == focusRing,
                ),
          ],
        );
      },
    );
  }

  Widget _tile(
    int k,
    V3WelcomeTileStyle s,
    double cx,
    double cy, {
    required bool focused,
  }) {
    const size = V3WelcomeWheel.tileSize;
    final feature = kV3WelcomeFeatures[k % kV3WelcomeFeatures.length];
    Widget tile = DecoratedBox(
      decoration: CoveShape.decoration(
        V3WelcomeWheel.tileRadius,
        color: V3Colors.paper,
        shadows: V3Shadow.welcomeTile,
        side: focused
            ? const BorderSide(
                color: V3Colors.welcomeEdge,
                width: V3WelcomeWheel.edgeWidth,
              )
            : BorderSide.none,
      ),
      child: Center(
        child: V3PrimaryIcon(
          icon: feature.icon,
          size: V3WelcomeWheel.iconSize,
          excludeFromSemantics: true,
        ),
      ),
    );
    if (s.blur > 0.01) {
      tile = ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: s.blur,
          sigmaY: s.blur,
          tileMode: TileMode.decal,
        ),
        child: tile,
      );
    }
    if (s.opacity < 0.999) tile = Opacity(opacity: s.opacity, child: tile);
    return Positioned(
      key: V3WelcomeWheel.tileKey(k),
      left: cx + s.offset.dx - size / 2,
      top: cy + s.offset.dy - size / 2,
      width: size,
      height: size,
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.rotationZ(s.tilt * math.pi / 180)
          ..scaleByDouble(s.scale, s.scale, 1, 1),
        child: GestureDetector(onTap: () => _goTo(k), child: tile),
      ),
    );
  }
}

/// `ConstrainedBox(maxWidth:)` that also measures its child at the narrower
/// width. Welcome's `SliverFillRemaining` sizes the page by intrinsic height;
/// measured at the full width, a line that wraps once more at 264 made the
/// page 48 too short at 200% text (V3.12l).
class _MaxWidth extends SingleChildRenderObjectWidget {
  final double maxWidth;
  const _MaxWidth({required this.maxWidth, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMaxWidth(maxWidth);

  @override
  void updateRenderObject(BuildContext context, _RenderMaxWidth renderObject) =>
      renderObject.additionalConstraints = BoxConstraints(maxWidth: maxWidth);
}

class _RenderMaxWidth extends RenderConstrainedBox {
  _RenderMaxWidth(double maxWidth)
      : super(additionalConstraints: BoxConstraints(maxWidth: maxWidth));

  double _w(double width) => math.min(width, additionalConstraints.maxWidth);

  @override
  double computeMinIntrinsicHeight(double width) =>
      super.computeMinIntrinsicHeight(_w(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      super.computeMaxIntrinsicHeight(_w(width));
}
