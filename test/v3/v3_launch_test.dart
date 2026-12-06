import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/core/widgets/cove_splash_screen.dart';
import 'package:cove/features/auth/auth_gate.dart';
import 'package:cove/v3/brand/cove_logo.dart';
import 'package:cove/v3/launch/v3_launch.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

typedef M = CoveLaunchMotion;
typedef G = CoveLogoGeometry;

const _w = CoveLaunchMotion.lockupWidth;
final _h = _w * G.lockupSize.height / G.lockupSize.width;

Future<Uint8List> _render(void Function(Canvas, Size) paint, double dpr) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(dpr);
  paint(canvas, Size(_w, _h));
  final image = await recorder
      .endRecording()
      .toImage((_w * dpr).ceil(), (_h * dpr).ceil());
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List();
}

Future<Uint8List> _frame(double t, double dpr, {Set<CoveLaunchPart>? parts}) =>
    _render(
      (c, s) => (parts == null
              ? CoveLaunchPainter(t: t)
              : CoveLaunchPainter(t: t, parts: parts))
          .paint(c, s),
      dpr,
    );

/// [region] (lockup units) filled, at the launch scale.
Future<Uint8List> _region(Path region, double dpr) => _render((c, s) {
      c.scale(s.width / G.lockupSize.width);
      c.drawPath(region, Paint()..color = V3Colors.paper);
    }, dpr);

int _alphaCount(Uint8List rgba) {
  var n = 0;
  for (var i = 3; i < rgba.length; i += 4) {
    if (rgba[i] > 0) n++;
  }
  return n;
}

class _FlagOn extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

class _FlagOff extends V3ShellFlagNotifier {
  @override
  bool build() => false;
}

class _Ready extends Notifier<bool> {
  _Ready(this.initial);
  final bool initial;
  @override
  bool build() => initial;
  void set(bool v) => state = v;
}

late NotifierProvider<_Ready, bool> _ready;

Future<void> _pumpGate(
  WidgetTester tester, {
  bool flag = true,
  bool ready = true,
  bool reduceMotion = false,
  Widget? app,
  V3LaunchExit exit = const V3LaunchFadeExit(),
}) async {
  _ready = NotifierProvider<_Ready, bool>(() => _Ready(ready));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        v3ShellProvider.overrideWith(flag ? _FlagOn.new : _FlagOff.new),
        coveAppReadyProvider.overrideWith((ref) => ref.watch(_ready)),
      ],
      child: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          builder: (context, child) => V3LaunchGate(exit: exit, child: child!),
          home: app ?? const Scaffold(body: Center(child: Text('the app'))),
        ),
      ),
    ),
  );
}

/// The test binding's ticker for the exit starts a frame or two after the
/// motion ends (one frame on a phone).
Future<void> _exitFrames(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 16));
  await tester.pump(const Duration(milliseconds: 16));
}

/// Runs the motion and hold, then the exit (which starts on the next frame).
Future<void> _finish(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 1760));
  await _exitFrames(tester);
  await tester.pump(const Duration(milliseconds: 400));
}

double? _paintedT(WidgetTester tester) {
  final f = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is CoveLaunchPainter);
  if (f.evaluate().isEmpty) return null;
  return (tester.widget<CustomPaint>(f).painter! as CoveLaunchPainter).t;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('motion A, ported from logo.js', () {
    test('one continuous pen speed: drawn length is proportional to eased time',
        () {
      for (var t = 0.0; t <= 1000; t += 5) {
        final want = M.penTotal * M.drawEase.transform((t / 950).clamp(0, 1));
        expect(M.penLength(t), closeTo(want, 1e-9));
        final parts = M.penPartLengths(t);
        expect(parts.fold<double>(0, (a, b) => a + b), closeTo(want, 1e-9));
        // In order: a part starts only once the one before is full.
        for (var i = 1; i < parts.length; i++) {
          if (parts[i] > 0) {
            expect(parts[i - 1], closeTo(M.penParts[i - 1].length, 1e-9));
          }
        }
      }
      expect(M.drawEase, const Cubic(0.4, 0, 0.2, 1));
      expect(M.penLength(950), closeTo(M.penTotal, 1e-9));
    });

    test('pen: 10.24 wide on the centre line, c and o arcs of 282 degrees', () {
      expect(G.penWidth, closeTo(10.24, 1e-9));
      final arc = G.centreLineRadius * 282 * 3.141592653589793 / 180;
      // Flutter measures arcs as conics: within 1% of the true length.
      expect(M.penParts[0].length, closeTo(arc, arc * 0.01));
      expect(M.penParts[2].length, closeTo(arc, arc * 0.01));
    });

    test('the v slides 62 from 0.70 to 1.20 s, the e 112 from 0.79 to 1.36 s',
        () {
      expect(M.vOffset(0), -62);
      expect(M.vOffset(700), -62);
      expect(M.vOffset(1200), 0);
      expect(M.eOffset(790), -112);
      expect(M.eOffset(1360), 0);
      expect(M.slideEase, const Cubic(0.22, 1, 0.36, 1));
      expect(M.vOffset(950), closeTo(-62 * (1 - M.slideEase.transform(0.5)), 1e-9));
    });
  });

  group('frames', () {
    for (final dpr in [1.0, 3.0]) {
      test('1.4 s equals the still lockup, zero pixel difference (@${dpr}x)',
          () async {
        final still = await _render(
          (c, s) => const CoveLogoPainter(lockup: true, color: V3Colors.paper)
              .paint(c, s),
          dpr,
        );
        for (final t in [1400.0, 1760.0]) {
          final frame = await _frame(t, dpr);
          expect(frame.length, still.length);
          var diff = 0;
          for (var i = 0; i < frame.length; i++) {
            if (frame[i] != still[i]) diff++;
          }
          expect(diff, 0, reason: 't=$t');
        }
      });
    }

    test('0 s is empty; the line grows; 0.95 s has the whole loop', () async {
      expect(_alphaCount(await _frame(0, 2)), 0);
      final counts = [
        for (final t in [200.0, 500.0, 949.0])
          _alphaCount(await _frame(t, 2, parts: {CoveLaunchPart.loop})),
      ];
      expect(counts[0], greaterThan(0));
      expect(counts[1], greaterThan(counts[0]));
      expect(counts[2], greaterThan(counts[1]));
      expect(await _frame(950, 2, parts: {CoveLaunchPart.loop}),
          await _frame(1400, 2, parts: {CoveLaunchPart.loop}));
    });

    test('the v and e draw no pixel inside the o\'s cover before they clear it',
        () async {
      // Before their slides start they are wholly behind the o.
      expect(_alphaCount(await _frame(700, 2, parts: {CoveLaunchPart.v})), 0);
      expect(_alphaCount(await _frame(790, 2, parts: {CoveLaunchPart.e})), 0);
      for (var t = 700.0; t < 1360; t += 20) {
        for (final part in [CoveLaunchPart.v, CoveLaunchPart.e]) {
          final frame = await _frame(t, 2, parts: {part});
          final allowed = await _region(
            part == CoveLaunchPart.v
                ? M.vVisible
                : M.eVisible(M.vOffset(t)),
            2,
          );
          for (var i = 3; i < frame.length; i += 4) {
            if (frame[i] > 0) {
              expect(allowed[i], greaterThan(0), reason: '$part at t=$t');
            }
          }
        }
      }
      // The cover itself: the o's disc plus 1.8, left of its centre, and the
      // strip under its lower half are all hidden.
      expect(M.vVisible.contains(G.oCentre), isFalse);
      expect(M.vVisible.contains(G.oCentre.translate(28.9, 0)), isFalse);
      expect(M.vVisible.contains(G.oCentre.translate(-1, -40)), isFalse);
      expect(M.vVisible.contains(G.oCentre.translate(20, 40)), isFalse);
      expect(M.vVisible.contains(G.oCentre.translate(29.2, -20)), isTrue);
    });

    test('paints a frame quickly (desktop, flutter_test)', () async {
      // V3.12n: the gate works these out before the first frame.
      CoveLaunchPen.samples;
      M.vVisible;
      final sw = Stopwatch()..start();
      const frames = 84; // 1.4 s at 60 fps
      for (var i = 0; i < frames; i++) {
        final recorder = ui.PictureRecorder();
        CoveLaunchPainter(t: i * 1400 / frames)
            .paint(Canvas(recorder)..scale(3), Size(_w, _h));
        recorder.endRecording().dispose();
      }
      sw.stop();
      final perFrameUs = sw.elapsedMicroseconds / frames;
      // ignore: avoid_print
      print('V3.12d launch frame record: ${perFrameUs.toStringAsFixed(0)} us');
      expect(perFrameUs, lessThan(8000));
    });
  });

  group('the gate', () {
    setUp(() {
      V3Launch.resetForTest();
      V3Launch.enabled = true;
    });
    tearDown(V3Launch.resetForTest);

    testWidgets('not in tests unless a test turns it on', (tester) async {
      V3Launch.resetForTest();
      await _pumpGate(tester);
      expect(find.byType(V3LaunchPage), findsNothing);
      expect(find.text('the app'), findsOneWidget);
    });

    testWidgets('flag off: no launch, the v2 splash is untouched',
        (tester) async {
      await _pumpGate(
        tester,
        flag: false,
        app: const CoveSplashScreen(key: ValueKey('splash_auth')),
      );
      expect(find.byType(V3LaunchPage), findsNothing);
      expect(find.byType(CoveSplashScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(V3LaunchPage), findsNothing);
    });

    testWidgets('cold open: plays, holds 0.36 s, fades over 0.38 s',
        (tester) async {
      await _pumpGate(tester);
      expect(find.byType(V3LaunchPage), findsOneWidget);
      expect(_paintedT(tester), 0);
      await tester.pump(const Duration(milliseconds: 500));
      expect(_paintedT(tester), closeTo(500, 1));
      await tester.pump(const Duration(milliseconds: 900));
      expect(_paintedT(tester), 1400);
      // Holding: still fully opaque.
      await tester.pump(const Duration(milliseconds: 350));
      final fade = find.ancestor(
          of: find.byType(V3LaunchPage), matching: find.byType(FadeTransition));
      expect(tester.widget<FadeTransition>(fade.first).opacity.value, 1);
      await tester.pump(const Duration(milliseconds: 10)); // 1.76 s
      await _exitFrames(tester);
      await tester.pump(const Duration(milliseconds: 190));
      final mid = tester.widget<FadeTransition>(fade.first).opacity.value;
      expect(mid, inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(V3LaunchPage), findsNothing);
      expect(find.text('the app'), findsOneWidget);
    });

    testWidgets('app ready early: the motion still finishes', (tester) async {
      await _pumpGate(tester, ready: true);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(find.byType(V3LaunchPage), findsOneWidget);
      await _finish(tester);
      expect(find.byType(V3LaunchPage), findsNothing);
    });

    testWidgets('app late: the finished lockup holds, no spinner',
        (tester) async {
      await _pumpGate(
        tester,
        ready: false,
        app: const CoveSplashScreen(showProgress: true),
      );
      await tester.pump(const Duration(seconds: 5));
      expect(find.byType(V3LaunchPage), findsOneWidget);
      expect(_paintedT(tester), 1400);
      expect(
        find.descendant(
          of: find.byType(V3LaunchPage),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );
      // The launch is opaque over the app's own loading page.
      final page = tester.widget<ColoredBox>(find
          .descendant(
              of: find.byType(V3LaunchPage), matching: find.byType(ColoredBox))
          .first);
      expect(page.color, V3Colors.burnt);
      final container =
          ProviderScope.containerOf(tester.element(find.byType(V3LaunchGate)));
      container.read(_ready.notifier).set(true);
      await _finish(tester);
      expect(find.byType(V3LaunchPage), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('reduce motion: the still lockup, the same hold, the fade',
        (tester) async {
      await _pumpGate(tester, reduceMotion: true);
      expect(_paintedT(tester), 1400);
      await tester.pump(const Duration(milliseconds: 1700));
      expect(find.byType(V3LaunchPage), findsOneWidget);
      expect(_paintedT(tester), 1400);
      await _finish(tester);
      expect(find.byType(V3LaunchPage), findsNothing);
    });

    testWidgets('TalkBack reads "Cove" once; the app below is hidden',
        (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpGate(tester);
      expect(find.bySemanticsLabel('Cove'), findsOneWidget);
      expect(find.bySemanticsLabel('the app'), findsNothing);
      await _finish(tester);
      expect(find.bySemanticsLabel('Cove'), findsNothing);
      expect(find.bySemanticsLabel('the app'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('once per process, and never when the Navigator rebuilds',
        (tester) async {
      await _pumpGate(tester);
      await _finish(tester);
      expect(find.byType(V3LaunchPage), findsNothing);
      // The Navigator rebuilds with a new route.
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('next'))));
      await tester.pumpAndSettle();
      expect(find.byType(V3LaunchPage), findsNothing);
      // A fresh app tree in the same process.
      await tester.pumpWidget(const SizedBox());
      await _pumpGate(tester);
      expect(find.byType(V3LaunchPage), findsNothing);
    });

    testWidgets('not on return from the background', (tester) async {
      await _pumpGate(tester);
      await _finish(tester);
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(V3LaunchPage), findsNothing);
    });

    testWidgets('the app keeps its state when the launch goes', (tester) async {
      await _pumpGate(tester, app: const _Counter());
      await _finish(tester);
      expect(find.text('count 1'), findsOneWidget);
    });

    testWidgets('the exit seam: a custom exit replaces the fade',
        (tester) async {
      final exit = _RecordingExit();
      await _pumpGate(tester, exit: exit);
      await tester.pump(const Duration(milliseconds: 1760));
      await _exitFrames(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(exit.lastProgress, greaterThan(0));
      expect(exit.sawLockupKey, isTrue);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(V3LaunchPage), findsNothing);
    });
  });
}

/// Counts its own inits: 1 means it was never rebuilt from scratch.
class _Counter extends StatefulWidget {
  const _Counter();
  static int inits = 0;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  @override
  void initState() {
    super.initState();
    _Counter.inits++;
  }

  @override
  Widget build(BuildContext context) => Text('count ${_Counter.inits}');
}

class _RecordingExit extends V3LaunchExit {
  double lastProgress = 0;
  bool sawLockupKey = false;

  @override
  Duration get duration => const Duration(milliseconds: 500);

  @override
  Widget build(BuildContext context, V3LaunchExitDetails details) {
    sawLockupKey = true;
    return AnimatedBuilder(
      animation: details.progress,
      builder: (context, child) {
        lastProgress = details.progress.value;
        return Opacity(
          opacity: 1 - details.progress.value,
          child: child,
        );
      },
      child: details.launch,
    );
  }
}
