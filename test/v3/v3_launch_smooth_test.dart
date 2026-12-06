// V3.12n: the launch draw without a layer or a path extraction per frame.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_gate.dart';
import 'package:cove/v3/brand/cove_logo.dart';
import 'package:cove/v3/launch/v3_launch.dart';
import 'package:cove/v3/launch/v3_launch_frame_log.dart';
import 'package:cove/v3/launch/v3_launch_handoff.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'launch/launch_paint_ops.dart';

typedef M = CoveLaunchMotion;
typedef G = CoveLogoGeometry;

const _w = CoveLaunchMotion.lockupWidth;
final _h = _w * G.lockupSize.height / G.lockupSize.width;

/// Device pixels per lockup unit on a 3x phone.
const _px = _w / 206.17 * 3;

/// The alpha of [paint] at [dpr], drawn [ss] times larger and averaged back
/// down, off the pixel grid as the centred lockup is on a phone.
Future<List<double>> _alpha(
  void Function(Canvas, Size) paint,
  double dpr,
  int ss,
) async {
  final w = (_w * dpr).ceil() + 2, h = (_h * dpr).ceil() + 2;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec)
    ..scale(ss.toDouble())
    ..translate(0.37, 0.61)
    ..scale(dpr);
  paint(c, Size(_w, _h));
  final image = await rec.endRecording().toImage(w * ss, h * ss);
  final data = (await image.toByteData(
    format: ui.ImageByteFormat.rawRgba,
  ))!.buffer.asUint8List();
  image.dispose();
  final out = List<double>.filled(w * h, 0);
  for (var y = 0; y < h * ss; y++) {
    for (var x = 0; x < w * ss; x++) {
      out[(y ~/ ss) * w + x ~/ ss] += data[(y * w * ss + x) * 4 + 3];
    }
  }
  return [for (final v in out) v / (ss * ss)];
}

class _FlagOn extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

class _Ready extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final _ready = NotifierProvider<_Ready, bool>(_Ready.new);

/// Counts how often the app below the launch builds.
int _appBuilds = 0;
final _appBuildCounter = Provider<int>((ref) => ++_appBuilds);

class _App extends ConsumerWidget {
  const _App();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(_appBuildCounter);
    _appBuilds++;
    return const Scaffold(body: Text('the app'));
  }
}

Future<void> _pumpGate(WidgetTester tester, {bool reduceMotion = false}) =>
    tester.pumpWidget(
      ProviderScope(
        overrides: [
          v3ShellProvider.overrideWith(_FlagOn.new),
          coveAppReadyProvider.overrideWith((ref) => ref.watch(_ready)),
        ],
        child: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: CoveTheme.lightTheme,
            builder: (context, child) => V3LaunchGate(child: child!),
            home: const _App(),
          ),
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the pen, worked out once', () {
    test('matches the live extractPath at 5 times, within 0.5 px', () {
      for (final t in [120.0, 330.0, 560.0, 760.0, 930.0]) {
        final lengths = M.penPartLengths(t);
        for (var i = 0; i < lengths.length; i++) {
          final s = lengths[i];
          if (s <= 0) continue;
          final live = M.penParts[i].extractPath(0, s).computeMetrics().single;
          for (final f in [0.0, 0.25, 0.5, 0.75, 1.0]) {
            final want = live.getTangentForOffset(live.length * f)!.position;
            final got = CoveLaunchPen.centreAt(i, s * f);
            expect(
              (got - want).distance * _px,
              lessThan(0.5),
              reason: 'part $i at t=$t, $f of the way',
            );
          }
          // The pen's leading edge is centred on the live path's end.
          final o = CoveLaunchPen.outline(i, s);
          final mid = Offset.lerp(o[o.length ~/ 2 - 1], o[o.length ~/ 2], .5)!;
          final end = live.getTangentForOffset(live.length)!.position;
          expect((mid - end).distance * _px, lessThan(0.5));
        }
      }
    });

    test('about 1 unit apart: 290 samples for the whole pen', () {
      final n = CoveLaunchPen.samples.fold<int>(0, (a, l) => a + l.length);
      expect(n, inInclusiveRange(280, 300));
    });

    test(
      'covers the same ground as the V3.12d mask (8x supersampled)',
      () async {
        for (final t in [158.0, 500.0, 850.0]) {
          final now = await _alpha(
            (c, s) => CoveLaunchPainter(
              t: t,
              parts: {CoveLaunchPart.loop},
            ).paint(c, s),
            2.625,
            8,
          );
          final then = await _alpha(
            (c, s) => LegacyLoopPainter(t).paint(c, s),
            2.625,
            8,
          );
          var worst = 0.0;
          for (var i = 0; i < now.length; i++) {
            final d = (now[i] - then[i]).abs();
            if (d > worst) worst = d;
          }
          expect(worst, lessThan(12), reason: 't=$t');
        }
      },
    );
  });

  group('what a frame asks of the canvas', () {
    test('no saveLayer and at most three simple clips, 0 to 1.4 s', () {
      for (var t = 0.0; t <= 1400; t += 5) {
        final rec = ui.PictureRecorder();
        final c = CountingCanvas(Canvas(rec));
        CoveLaunchPainter(t: t).paint(c, Size(_w, _h));
        rec.endRecording().dispose();
        expect(c.saveLayers, 0, reason: 't=$t');
        final clips =
            (t > 0 && t < 950 ? 1 : 0) +
            (t > 700 && t < 1360 ? 1 : 0) +
            (t > 790 && t < 1360 ? 1 : 0);
        expect(c.clipPaths, clips, reason: 't=$t');
      }
    });

    test('the v and e are not drawn while wholly hidden', () {
      final rec = ui.PictureRecorder();
      final c = CountingCanvas(Canvas(rec));
      CoveLaunchPainter(t: 650).paint(c, Size(_w, _h));
      rec.endRecording().dispose();
      expect(c.drawPaths, 1); // the loop only
    });

    test('shouldRepaint is exact', () {
      const a = CoveLaunchPainter(t: 1400);
      expect(a.shouldRepaint(const CoveLaunchPainter(t: 1400)), isFalse);
      expect(a.shouldRepaint(const CoveLaunchPainter(t: 1399)), isTrue);
      final h = V3LaunchHandoff.settled();
      final f = V3LaunchFlightPainter(handoff: h, ms: 120);
      expect(
        f.shouldRepaint(V3LaunchFlightPainter(handoff: h, ms: 120)),
        isFalse,
      );
      expect(
        f.shouldRepaint(V3LaunchFlightPainter(handoff: h, ms: 136)),
        isTrue,
      );
    });
  });

  group('the gate', () {
    setUp(() {
      V3Launch.resetForTest();
      V3Launch.enabled = true;
      _appBuilds = 0;
    });
    tearDown(V3Launch.resetForTest);

    testWidgets('the app does not build while the pen, v and e move', (
      tester,
    ) async {
      await _pumpGate(tester);
      for (var ms = 0; ms < 1360; ms += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_appBuilds, 0, reason: 'at $ms ms');
      }
      // The frame with the e at rest, then the app in the next one.
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(_appBuilds, greaterThan(0));
      expect(find.text('the app'), findsOneWidget);
      expect(find.byType(V3LaunchPage), findsOneWidget);
    });

    testWidgets('the exit still waits for coveAppReadyProvider', (
      tester,
    ) async {
      await _pumpGate(tester);
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(seconds: 3));
      // Built and laid out, but not ready: the still lockup holds.
      expect(find.text('the app'), findsOneWidget);
      expect(find.byType(V3LaunchPage), findsOneWidget);
      ProviderScope.containerOf(
        tester.element(find.byType(_App)),
      ).read(_ready.notifier).set(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(V3LaunchPage), findsNothing);
    });

    testWidgets('Reduce Motion: the app builds at once, as before', (
      tester,
    ) async {
      await _pumpGate(tester, reduceMotion: true);
      await tester.pump();
      expect(_appBuilds, greaterThan(0));
    });
  });

  group('the Android start screen hands over without a pop', () {
    const res = 'android/app/src/main/res';

    for (final width in [393.0, 360.0]) {
      testWidgets('the first frame is plain burnt, ${width.toInt()} wide', (
        tester,
      ) async {
        tester.view
          ..physicalSize = Size(width, 800) * 2.625
          ..devicePixelRatio = 2.625;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          const RepaintBoundary(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: V3LaunchPage(t: 0),
            ),
          ),
        );
        final ro = tester.binding.renderViews.first;
        final image = await tester.runAsync(() async {
          final layer = ro.debugLayer! as OffsetLayer;
          final img = await layer.toImage(
            Offset.zero & ro.size,
            pixelRatio: 2.625,
          );
          final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
          img.dispose();
          return data!.buffer.asUint8List();
        });
        final b = V3Colors.burnt;
        int c(double v) => (v * 255).round();
        for (var i = 0; i < image!.length; i += 4) {
          expect(
            [image[i], image[i + 1], image[i + 2]],
            [c(b.r), c(b.g), c(b.b)],
          );
        }
      });
    }

    test('Android 12+ start screen: burnt, no icon, light and dark', () {
      for (final dir in ['values-v31', 'values-night-v31']) {
        final xml = File('$res/$dir/styles.xml').readAsStringSync();
        expect(
          xml,
          contains(
            '"android:windowSplashScreenBackground">'
            '@color/cove_launch_background',
          ),
        );
        expect(
          xml,
          contains(
            '"android:windowSplashScreenAnimatedIcon">'
            '@drawable/splash_blank',
          ),
        );
        // Burnt behind both, so a gap before the first frame is burnt too.
        expect(
          xml,
          contains(
            '"android:windowBackground">'
            '@color/cove_launch_background',
          ),
        );
      }
      final blank = File('$res/drawable/splash_blank.xml').readAsStringSync();
      expect(blank, contains('@android:color/transparent'));
      expect(blank, isNot(contains('pathData')));
      expect(
        File('$res/values/colors.xml').readAsStringSync(),
        contains('<color name="cove_launch_background">#B3430F</color>'),
      );
      expect(V3Colors.burnt, const Color(0xFFB3430F));
    });
  });

  group('the frame log', () {
    test('compiled in for profile builds only', () {
      expect(V3LaunchFrameLog.enabled, kProfileMode);
      expect(V3LaunchFrameLog.enabled, isFalse);
    });

    testWidgets('silent outside a profile build', (tester) async {
      V3Launch.resetForTest();
      V3Launch.enabled = true;
      addTearDown(V3Launch.resetForTest);
      final printed = <String?>[];
      final was = debugPrint;
      debugPrint = (m, {wrapWidth}) => printed.add(m);
      try {
        await _pumpGate(tester);
        expect(V3LaunchFrameLog.listening, isFalse);
        await tester.pump(const Duration(milliseconds: 1760));
      } finally {
        debugPrint = was;
      }
      expect(
        printed.where((m) => m?.contains('cove launch') ?? false),
        isEmpty,
      );
    });

    test('one line: frame number and two times, nothing else', () {
      final t = ui.FrameTiming(
        vsyncStart: 0,
        buildStart: 1000,
        buildFinish: 3500,
        rasterStart: 4000,
        rasterFinish: 9250,
        rasterFinishWallTime: 9250,
      );
      expect(
        V3LaunchFrameLog.line(7, t),
        'cove launch frame 7 build 2.50 ms raster 5.25 ms',
      );
    });
  });
}
