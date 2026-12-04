// Deterministic frame-time benchmark for V3.9i item 4: the three pages with
// the largest SVGs (Savings day one savings.svg, Welcome welcome.svg, Fund
// full fund-full.svg, about 25.8 KB each). It runs on the macOS desktop inside
// ./tool/check.sh at a Pixel 6 sized 411 x 914 @ 2.625 DPR. It is a DESKTOP
// figure (flutter test, debug JIT, the SVG parsed inline), not a phone figure:
// on a phone in profile or release flutter_svg parses in an isolate, so the
// parse never blocks a frame there. The device run is
// integration_test/v3_phase9_perf_test.dart.
//
// For each page: the SVG parse cold and warm (ms), then the page opening on a
// MaterialPageRoute (every frame of the slide, SceneBuilder timed), and the
// frame on which the picture is first drawn.
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_celebration_illustrations_golden_test.dart';
import '../v3/joining_harness.dart';

final Map<String, Object> _summary = <String, Object>{
  'platform': 'macos_desktop_darwin_arm64_flutter_test_debug',
  'viewport': '411x914 @ 2.625 DPR',
};

double _r(double v) => double.parse(v.toStringAsFixed(2));

Map<String, num> _stats(List<double> samples) {
  final s = List<double>.from(samples)..sort();
  double pct(double p) => _r(s[((s.length - 1) * p).round()]);
  return {
    'frames': s.length,
    'p50_ms': pct(0.5),
    'p90_ms': pct(0.9),
    'worst_ms': _r(s.last),
    'over_16ms_count': s.where((v) => v >= 16.0).length,
  };
}

void _record(String key, Object value) {
  _summary[key] = value;
  // ignore: avoid_print
  print('V3_PHASE9_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File('build/v3_phase9_desktop_timings.json')
      .writeAsStringSync(jsonEncode(_summary));
}

/// Parses [name] [runs] times with an empty cache, then once warm.
Future<Map<String, num>> _parse(WidgetTester tester, String name) async {
  final path = 'assets/v3/illustrations/$name.svg';
  final cold = <double>[];
  var warm = 0.0;
  await tester.runAsync(() async {
    for (var i = 0; i < 5; i++) {
      svg.cache.clear();
      final sw = Stopwatch()..start();
      await vg.loadPicture(SvgAssetLoader(path), null);
      cold.add(sw.elapsedMicroseconds / 1000.0);
    }
    final sw = Stopwatch()..start();
    // Warm: the bytes come from svg.cache; only the picture is rebuilt.
    await vg.loadPicture(SvgAssetLoader(path), null);
    warm = sw.elapsedMicroseconds / 1000.0;
  });
  final sorted = List<double>.from(cold)..sort();
  return {
    'parse_first_ms': _r(cold.first),
    'parse_cold_median_ms': _r(sorted[2]),
    'warm_ms': _r(warm),
  };
}

/// Opens [page] on a MaterialPageRoute and times every frame of the slide.
Future<void> _open(
  WidgetTester tester,
  String key,
  String art,
  Widget page,
  List<Override> overrides,
  DateTime now,
) async {
  tester.view
    ..physicalSize = const Size(411 * 2.625, 914 * 2.625)
    ..devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await loadV3GoldenAssets(tester);
  _record('${key}_svg', await _parse(tester, art));
  // The page's own art is parsed again so the open starts warm, as after
  // the first visit.
  await tester.runAsync(() => V3Illustration.precache([art]));

  final boundary = GlobalKey();
  final nav = GlobalKey<NavigatorState>();
  await withClock(Clock.fixed(now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            navigatorKey: nav,
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            home: const ColoredBox(color: Color(0xFFE8E8E8)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final frames = <double>[];
    int? paintedAt;
    final artFinder = find.descendant(
      of: find.byWidgetPredicate((w) => w is V3Illustration && w.name == art),
      matching: find.byWidgetPredicate(
        (w) => w.runtimeType.toString().startsWith('_Raw'),
      ),
    );
    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
    for (var i = 0; i < 30; i++) {
      final sw = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 16));
      final layer =
          (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary)
                  .debugLayer!
              as OffsetLayer;
      final builder = ui.SceneBuilder();
      layer.addToScene(builder);
      builder.build().dispose();
      frames.add(sw.elapsedMicroseconds / 1000.0);
      paintedAt ??= artFinder.evaluate().isNotEmpty ? i + 1 : null;
    }
    await tester.pumpAndSettle();
    final stats = _stats(frames);
    _record('${key}_open', {
      ...stats,
      'first_frame_ms': _r(frames.first),
      'art_drawn_on_frame': paintedAt ?? -1,
    });
    expect(tester.takeException(), isNull);
    // Frame 1 builds the route; vector_graphics turns the cached bytes into a
    // picture in a future, so the art is drawn on frame 2, 16 ms into the
    // 300 ms slide.
    expect(paintedAt, isNotNull);
    expect(paintedAt!, lessThanOrEqualTo(2), reason: 'art drawn by frame 2');
    expect(stats['p90_ms']! as double, lessThan(16.0), reason: key);
  });
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('V3.9i Savings day one opens under 16ms per frame', (
    tester,
  ) async {
    final f = V3SavingsFixtures.dayOne();
    await _open(
      tester,
      'savings_day_one',
      V3Art.savings,
      const V3SavingsPage(),
      f.providerOverrides(),
      f.now,
    );
  });

  testWidgets('V3.9i Welcome opens under 16ms per frame', (tester) async {
    await _open(
      tester,
      'welcome',
      V3Art.welcome,
      const V3WelcomeScreen(),
      joiningOverrides(JoinScript()),
      DateTime(2026, 6, 1, 9),
    );
  });

  testWidgets('V3.9i Fund full opens under 16ms per frame', (tester) async {
    final f = celebrationFrames().firstWhere((c) => c.art == V3Art.fundFull);
    await _open(
      tester,
      'fund_full',
      V3Art.fundFull,
      f.page(),
      f.overrides(),
      f.now,
    );
  });
}
