import 'dart:ui' show PathMetric, Tangent;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_gate.dart';
import '../brand/cove_logo.dart';
import '../shell/v3_shell_flag.dart';
import '../theme/v3_tokens.dart';
import 'v3_launch_frame_log.dart';
import 'v3_launch_handoff.dart';

typedef _G = CoveLogoGeometry;

/// Launch motion A, "draw the loop" (change log 04 and 07, Figma 692:47771).
/// Every number is ported from the prototype's `src/logo.js` (`DRAW`, `T`
/// 1400, `render(t)`). Times are in milliseconds.
abstract final class CoveLaunchMotion {
  /// The motion (`T`).
  static const double totalMs = 1400;

  /// The finished lockup holds this long before the exit (logo.js `360`).
  static const double holdMs = 360;

  /// `TIME.draw`, `TIME.v`, `TIME.e`.
  static const (double, double) drawWindow = (0, 950);
  static const (double, double) vWindow = (700, 1200);
  static const (double, double) eWindow = (790, 1360);

  /// `EASE_DRAW` cubic-bezier(.4, 0, .2, 1), `EASE_SLIDE` (.22, 1, .36, 1).
  static const Curve drawEase = Cubic(0.4, 0, 0.2, 1);
  static const Curve slideEase = Cubic(0.22, 1, 0.36, 1);

  /// `GAP`: the o's cover reaches 1.8 past its outer edge.
  static const double coverGap = 1.8;

  /// The launch lockup is 223 wide (Figma 692:47771: 223.06 × 58.99).
  static const double lockupWidth = 223.06;

  /// `seg(t, [a, b])`.
  static double seg(double t, (double, double) w) =>
      ((t - w.$1) / (w.$2 - w.$1)).clamp(0.0, 1.0);

  /// The pen's three parts in order: in at the c's cut, round the c, across
  /// the link, round the o, out at the o's cut.
  static final List<PathMetric> penParts = [
    _G.cCentreLine,
    _G.linkCentreLine,
    _G.oCentreLine,
  ].map((p) => p.computeMetrics().first).toList(growable: false);

  static final double penTotal = penParts.fold(0.0, (sum, m) => sum + m.length);

  /// Drawn length at [t]: one continuous speed curve along the whole path.
  static double penLength(double t) =>
      penTotal * drawEase.transform(seg(t, drawWindow));

  /// How much of each part is drawn at [t] (they sum to [penLength]).
  static List<double> penPartLengths(double t) {
    final d = penLength(t);
    var off = 0.0;
    return [
      for (final m in penParts)
        () {
          final s = (d - off).clamp(0.0, m.length);
          off += m.length;
          return s;
        }(),
    ];
  }

  /// The v slides 62 right, the e 112 (`tv`, `te`; 0 at rest).
  static double vOffset(double t) =>
      -_G.vSlide * (1 - slideEase.transform(seg(t, vWindow)));
  static double eOffset(double t) =>
      -_G.eSlide * (1 - slideEase.transform(seg(t, eWindow)));

  /// Where the v and e may show (logo.js `mv`): right of the o's centre,
  /// outside its disc plus [coverGap] and outside the strip under its lower
  /// half. Lockup units.
  static final Path vVisible = Path.combine(
    PathOperation.difference,
    Path()..addRect(Rect.fromLTWH(_G.oCentre.dx, -60, 400, 180)),
    Path.combine(
      PathOperation.union,
      Path()..addOval(
        Rect.fromCircle(center: _G.oCentre, radius: _G.outerRadius + coverGap),
      ),
      Path()..addRect(
        Rect.fromLTWH(
          _G.oCentre.dx,
          _G.oCentre.dy,
          _G.outerRadius + coverGap,
          60,
        ),
      ),
    ),
  );

  /// The e also hides behind the v's right edge (logo.js `cdMeV`), which
  /// moves with the v: [tv] is [vOffset]. This is the side of that edge the
  /// e may show on, a four-point clip.
  static Path behindVEdge(double tv) {
    const k = -19.162 / 51.882, y0 = 1.293;
    final x0 = 154.799 + tv + 0.6;
    return Path()
      ..moveTo(x0 + k * (-60 - y0), -60)
      ..lineTo(x0 + k * (120 - y0), 120)
      ..lineTo(600, 120)
      ..lineTo(600, -60)
      ..close();
  }

  /// Where the e may show: [vVisible] on the right of the v's edge. The
  /// painter clips by both in turn; this one path is for tests.
  static Path eVisible(double tv) =>
      Path.combine(PathOperation.intersect, vVisible, behindVEdge(tv));
}

/// V3.12n: the pen's ground, worked out once. Each pen part is sampled every
/// [step] units along its centre line (position and the unit normal), so a
/// frame builds the pen's outline from ready points: no `extractPath`, no
/// layer. The pen is 10.24 wide and the loop's stroke 7.24, so the outline's
/// sides lie 1.5 units outside the loop and only its leading (butt) edge
/// shows, exactly as the V3.12d mask did.
abstract final class CoveLaunchPen {
  /// Sample spacing in lockup units (a 23.64 arc then strays 0.007 units
  /// from its chord, 0.02 px at 3x).
  static const double step = 1.0;

  /// Per part: the samples along the centre line, 0 to its length.
  static final List<List<Tangent>> samples = [
    for (final m in CoveLaunchMotion.penParts)
      [
        for (var i = 0, n = (m.length / step).ceil(); i <= n; i++)
          m.getTangentForOffset(i == n ? m.length : i * step)!,
      ],
  ];

  static const double _half = _G.penWidth / 2;

  static Offset _normal(Tangent t) => Offset(-t.vector.dy, t.vector.dx);

  /// The centre-line point at [d] along part [part], interpolated between
  /// the two samples either side.
  static Offset centreAt(int part, double d) => _at(part, d).$1;

  static (Offset, Offset) _at(int part, double d) {
    final list = samples[part];
    final x = (d / step).clamp(0.0, (list.length - 1).toDouble());
    final i = x.floor().clamp(0, list.length - 2);
    var f = x - i;
    // The last gap is shorter than [step].
    if (i == list.length - 2) {
      final len = CoveLaunchMotion.penParts[part].length;
      final gap = len - i * step;
      f = gap <= 0 ? 1 : ((d - i * step) / gap).clamp(0.0, 1.0);
    }
    final a = list[i], b = list[i + 1];
    final p = Offset.lerp(a.position, b.position, f)!;
    final n = Offset.lerp(_normal(a), _normal(b), f)!;
    return (p, n / n.distance);
  }

  /// The pen's outline over the first [d] units of part [part]: one side out,
  /// the butt end, the other side back.
  static List<Offset> outline(int part, double d) {
    final list = samples[part];
    final full = d >= CoveLaunchMotion.penParts[part].length;
    final count = full ? list.length : (d / step).floor() + 1;
    final left = <Offset>[], right = <Offset>[];
    for (var i = 0; i < count; i++) {
      final t = list[i];
      final n = _normal(t) * _half;
      left.add(t.position + n);
      right.add(t.position - n);
    }
    if (!full) {
      final (p, n) = _at(part, d);
      left.add(p + n * _half);
      right.add(p - n * _half);
    }
    return [...left, ...right.reversed];
  }

  /// The ground the pen has covered at [t] ms, or null before it starts.
  static Path? region(double t) {
    final lengths = CoveLaunchMotion.penPartLengths(t);
    Path? path;
    for (var i = 0; i < lengths.length; i++) {
      if (lengths[i] <= 0) continue;
      (path ??= Path()).addPolygon(outline(i, lengths[i]), true);
    }
    return path;
  }
}

/// One frame of motion A at [t] ms: the real logo art revealed by the pen,
/// so from [CoveLaunchMotion.totalMs] on it is the still lockup, pixel for
/// pixel (the same calls as [CoveLogoPainter]).
///
/// V3.12n: the loop is drawn once under a clip of the pen's outline
/// ([CoveLaunchPen]) instead of in two layers with a dstIn mask; the v and e
/// share one clip ([CoveLaunchMotion.vVisible]) and the e adds the v's edge
/// as a four-point clip, so no path is combined in a frame. Before their
/// slides start the v and e are wholly hidden and not drawn.
class CoveLaunchPainter extends CustomPainter {
  final double t;
  final Color color;

  /// Which parts to paint; tests isolate the v or the e.
  final Set<CoveLaunchPart> parts;

  const CoveLaunchPainter({
    required this.t,
    this.color = V3Colors.paper,
    this.parts = const {
      CoveLaunchPart.loop,
      CoveLaunchPart.v,
      CoveLaunchPart.e,
    },
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _G.lockupSize.width;
    canvas.save();
    canvas.scale(scale);
    final fill = Paint()
      ..color = color
      ..isAntiAlias = true;
    if (parts.contains(CoveLaunchPart.loop)) _paintLoop(canvas, fill);
    _paintVE(canvas, fill);
    canvas.restore();
  }

  void _paintLoop(Canvas canvas, Paint fill) {
    if (t >= CoveLaunchMotion.drawWindow.$2) {
      canvas.drawPath(_G.loop, fill);
      return;
    }
    final region = CoveLaunchPen.region(t);
    if (region == null) return;
    canvas.save();
    canvas.clipPath(region);
    canvas.drawPath(_G.loop, fill);
    canvas.restore();
  }

  void _paintVE(Canvas canvas, Paint fill) {
    final (v0, v1) = CoveLaunchMotion.vWindow;
    final (e0, e1) = CoveLaunchMotion.eWindow;
    final v = parts.contains(CoveLaunchPart.v) && t > v0;
    final e = parts.contains(CoveLaunchPart.e) && t > e0;
    final vClip = v && t < v1, eClip = e && t < e1;
    if (v && !vClip) canvas.drawPath(_G.v, fill);
    if (e && !eClip) canvas.drawPath(_G.e, fill);
    if (!vClip && !eClip) return;
    canvas.save();
    canvas.clipPath(CoveLaunchMotion.vVisible);
    if (vClip) {
      final dx = CoveLaunchMotion.vOffset(t);
      canvas.translate(dx, 0);
      canvas.drawPath(_G.v, fill);
      canvas.translate(-dx, 0);
    }
    if (eClip) {
      canvas.clipPath(
        CoveLaunchMotion.behindVEdge(CoveLaunchMotion.vOffset(t)),
      );
      canvas.translate(CoveLaunchMotion.eOffset(t), 0);
      canvas.drawPath(_G.e, fill);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CoveLaunchPainter old) =>
      old.t != t || old.color != color || !setEquals(old.parts, parts);
}

enum CoveLaunchPart { loop, v, e }

/// The launch page: burnt, the white lockup 223 wide, centred
/// (Figma 692:47771). Read as "Cove".
class V3LaunchPage extends StatelessWidget {
  /// Milliseconds into motion A; [CoveLaunchMotion.totalMs] is the still.
  final double t;

  /// Marks the lockup so an exit can find where it is on screen.
  final GlobalKey? lockupKey;

  const V3LaunchPage({super.key, required this.t, this.lockupKey});

  static const String semanticLabel = 'Cove';

  @override
  Widget build(BuildContext context) {
    const w = CoveLaunchMotion.lockupWidth;
    final h = w * _G.lockupSize.height / _G.lockupSize.width;
    return ColoredBox(
      color: V3Colors.burnt,
      child: Center(
        child: Semantics(
          label: semanticLabel,
          image: true,
          // V3.12n: only the lockup repaints while the pen draws.
          child: RepaintBoundary(
            child: CustomPaint(
              key: lockupKey,
              size: Size(w, h),
              painter: CoveLaunchPainter(t: t),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the exit gets: [progress] runs 0 to 1 over [V3LaunchExit.duration];
/// [launch] is the finished launch page; [lockupKey] finds the lockup.
@immutable
class V3LaunchExitDetails {
  final Animation<double> progress;
  final Widget launch;
  final GlobalKey lockupKey;

  /// V3.12e: the mode, the clock and where the Home header loop is.
  final V3LaunchHandoff handoff;

  const V3LaunchExitDetails({
    required this.progress,
    required this.launch,
    required this.lockupKey,
    required this.handoff,
  });
}

/// The seam where the launch hands over to the app. V3.12d fades
/// ([V3LaunchFadeExit]); V3.12e plugs in the flight into Home.
abstract class V3LaunchExit {
  const V3LaunchExit();

  Duration get duration;

  /// Whether this exit is the V3.12e hand-off: Home's blocks wait hidden
  /// while the launch plays and rise in with it.
  bool get choreographed => false;

  /// How long the exit runs in [mode].
  Duration durationFor(V3LaunchMode mode) => duration;

  /// From when the app takes taps and is read out.
  Duration interactiveAfter(V3LaunchMode mode) => durationFor(mode);

  /// Builds what sits over the app while the exit plays. The app is already
  /// laid out underneath.
  Widget build(BuildContext context, V3LaunchExitDetails details);
}

/// The launch fades to the app over 0.38 s (CSS `ease`, `.launch`).
class V3LaunchFadeExit extends V3LaunchExit {
  const V3LaunchFadeExit();

  @override
  Duration get duration => const Duration(milliseconds: 380);

  @override
  Widget build(BuildContext context, V3LaunchExitDetails details) =>
      FadeTransition(
        opacity: ReverseAnimation(
          CurvedAnimation(parent: details.progress, curve: Curves.ease),
        ),
        child: details.launch,
      );
}

/// Once per process: [main] sets [enabled]; tests leave it off unless they
/// turn it on.
abstract final class V3Launch {
  static bool enabled = false;
  static bool _claimed = false;

  /// True the first time only.
  static bool claim() {
    if (_claimed) return false;
    _claimed = true;
    return true;
  }

  @visibleForTesting
  static void resetForTest() {
    enabled = false;
    _claimed = false;
  }
}

/// Sits above the Navigator (in `MaterialApp.builder`), so a Navigator rebuild
/// never replays it. On the first mount in a process, with the v3 flag on, it
/// plays motion A, holds 0.36 s, waits for [coveAppReadyProvider] (no
/// spinner), then runs [exit]. With the flag off it is the app, untouched.
class V3LaunchGate extends ConsumerStatefulWidget {
  final Widget child;
  final V3LaunchExit exit;

  const V3LaunchGate({
    super.key,
    required this.child,
    this.exit = const V3LaunchFadeExit(),
  });

  @override
  ConsumerState<V3LaunchGate> createState() => _V3LaunchGateState();
}

class _V3LaunchGateState extends ConsumerState<V3LaunchGate>
    with TickerProviderStateMixin {
  final GlobalKey _lockupKey = GlobalKey(debugLabel: 'v3_launch_lockup');
  AnimationController? _motion;
  AnimationController? _exit;
  late V3LaunchHandoff _handoff;
  V3LaunchMode _mode = V3LaunchMode.settled;
  bool _reduceMotion = false;
  bool _done = true;
  bool _interactive = true;

  /// V3.12n: the app below is not built until the v and e are at rest
  /// ([CoveLaunchMotion.eWindow] ends), so its first build never shares a
  /// frame with the draw. [coveAppReadyProvider] loads all along.
  bool _appShown = true;

  /// The app has been laid out once, so the exit can find Home's blocks.
  bool _appLaidOut = true;

  @override
  void initState() {
    super.initState();
    _handoff = V3LaunchHandoff.settled();
    if (!V3Launch.enabled) return;
    final first = V3Launch.claim();
    if (!first || !ref.read(v3ShellProvider)) return;
    _done = false;
    _interactive = false;
    _appShown = false;
    _appLaidOut = false;
    V3LaunchFrameLog.start();
    // The pen's samples and the v's cover are worked out here, before the
    // first frame, not in the first frame that draws.
    CoveLaunchPen.samples;
    CoveLaunchMotion.vVisible;
    _motion =
        AnimationController(
            vsync: this,
            duration: Duration(
              milliseconds: (CoveLaunchMotion.totalMs + CoveLaunchMotion.holdMs)
                  .round(),
            ),
          )
          ..addListener(_checkAppTime)
          ..addStatusListener((s) {
            if (s == AnimationStatus.completed) _maybeExit();
          });
    final exit = AnimationController(
      vsync: this,
      duration: widget.exit.duration,
    );
    _exit = exit
      ..addListener(_checkInteractive)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) {
          _checkInteractive();
          _handoff.settle();
          V3LaunchFrameLog.stop();
          setState(() => _done = true);
        }
      });
    _handoff = V3LaunchHandoff(
      playing: true,
      clock: exit,
      choreographed: widget.exit.choreographed,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = _motion;
    if (motion == null || motion.isAnimating || motion.value > 0) return;
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    // Reduce Motion shows the still lockup: nothing to keep clear of.
    if (_reduceMotion) _showApp();
    motion.forward();
  }

  /// Ms into the motion and hold.
  double get _motionMs =>
      (_motion?.value ?? 1) *
      (CoveLaunchMotion.totalMs + CoveLaunchMotion.holdMs);

  /// Once the frame with the v and e at rest has been drawn, the app is
  /// built in the frame after it, under the still lockup.
  void _checkAppTime() {
    if (_motionMs < CoveLaunchMotion.eWindow.$2) return;
    _motion?.removeListener(_checkAppTime);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_appShown) setState(_showApp);
    });
  }

  void _showApp() {
    if (_appShown) return;
    _appShown = true;
    _motion?.removeListener(_checkAppTime);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _appLaidOut = true;
      _maybeExit();
    });
  }

  void _maybeExit() {
    final exit = _exit;
    if (!mounted || exit == null || exit.isAnimating || exit.value > 0) return;
    if (!(_motion?.isCompleted ?? false)) return;
    if (!_appLaidOut) return;
    if (!ref.read(coveAppReadyProvider)) return;
    final lockup = _lockupKey.currentContext?.findRenderObject();
    final self = context.findRenderObject();
    _mode = _handoff.begin(
      reduceMotion: _reduceMotion,
      lockup: lockup is RenderBox && lockup.hasSize
          ? lockup.localToGlobal(Offset.zero) & lockup.size
          : null,
      screen: self is RenderBox && self.hasSize
          ? self.size
          : MediaQuery.sizeOf(context),
    );
    exit.duration = widget.exit.durationFor(_mode);
    exit.forward();
  }

  void _checkInteractive() {
    final exit = _exit;
    if (_interactive || exit == null || !mounted) return;
    final d = exit.duration ?? Duration.zero;
    final at = widget.exit.interactiveAfter(_mode);
    if (exit.value * d.inMicroseconds + 0.5 < at.inMicroseconds &&
        !exit.isCompleted) {
      return;
    }
    setState(() => _interactive = true);
    // The screen reader hears the page, from Home's first element.
    WidgetsBinding.instance.addPostFrameCallback((_) => _handoff.landed());
  }

  @override
  void dispose() {
    V3LaunchFrameLog.stop();
    _motion?.dispose();
    _exit?.dispose();
    _handoff.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // One stable tree, so the app below keeps its state when the launch goes.
    final app = _appShown
        ? ExcludeSemantics(excluding: !_interactive, child: widget.child)
        : const SizedBox.shrink();
    if (_done) {
      return V3LaunchScope(
        handoff: _handoff,
        child: Stack(fit: StackFit.expand, children: [app]),
      );
    }
    ref.listen<bool>(coveAppReadyProvider, (_, ready) {
      if (ready) _maybeExit();
    });
    final motion = _motion!;
    final launch = AnimatedBuilder(
      animation: motion,
      builder: (context, _) {
        final ms =
            motion.value * (CoveLaunchMotion.totalMs + CoveLaunchMotion.holdMs);
        return V3LaunchPage(
          lockupKey: _lockupKey,
          t: _reduceMotion
              ? CoveLaunchMotion.totalMs
              : ms.clamp(0.0, CoveLaunchMotion.totalMs),
        );
      },
    );
    return V3LaunchScope(
      handoff: _handoff,
      child: Stack(
        fit: StackFit.expand,
        children: [
          app,
          AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: V3Colors.burnt,
            ),
            child: IgnorePointer(
              ignoring: _interactive,
              child: AbsorbPointer(
                absorbing: !_interactive,
                child: ExcludeSemantics(
                  excluding: _interactive,
                  child: widget.exit.build(
                    context,
                    V3LaunchExitDetails(
                      progress: _exit!,
                      launch: launch,
                      lockupKey: _lockupKey,
                      handoff: _handoff,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
