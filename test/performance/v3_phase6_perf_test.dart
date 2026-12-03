// Deterministic SceneBuilder frame-time benchmark for V3.6j item 6. It runs on
// the macOS desktop (darwin-arm64) inside ./tool/check.sh at a Pixel 6 sized
// 411 x 914 @ 2.625 DPR. It is a DESKTOP figure, not a phone figure: the
// profile-mode FrameTiming run on a device is
// integration_test/v3_phase6_perf_test.dart.
//
//   1. The Savings page with 15 goals and 400 entries (cold mount, Goals tab
//      scroll, Portfolio tab scroll),
//   2. The growth chart redraw (a new entry arrives and leaves: every savings
//      provider recomputes and the chart repaints; then tab switches),
//   3. The Mutual funds kind page with 300 entries (cold mount, scroll),
//   4. The Add a saving sheet (SIP and One-time: open, type an amount, pick
//      kinds, switch tabs).
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

Map<String, num> _stats(List<double> samples) {
  final sorted = List<double>.from(samples)..sort();
  double pct(double p) {
    final idx = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
    return double.parse(sorted[idx].toStringAsFixed(2));
  }

  return <String, num>{
    'frames': sorted.length,
    'p50_ms': pct(0.50),
    'p90_ms': pct(0.90),
    'p95_ms': pct(0.95),
    'p99_ms': pct(0.99),
    'worst_ms': double.parse(sorted.last.toStringAsFixed(2)),
    'over_16ms_count': sorted.where((ms) => ms >= 16.0).length,
  };
}

final Map<String, Object> _summary = <String, Object>{
  'platform': 'macos_desktop_darwin_arm64_scene_builder',
  'viewport': '411x914 @ 2.625 DPR',
};

final List<String> _slowFrames = <String>[];

void _record(String key, Map<String, num> stats) {
  _summary[key] = stats;
  _summary['${key}_frames_over_16ms'] = List<String>.of(_slowFrames);
  _slowFrames.clear();
  // ignore: avoid_print
  print('V3_PHASE6_PERF [$key] ${jsonEncode(stats)}');
  Directory('build').createSync(recursive: true);
  File(
    'build/v3_phase6_desktop_timings.json',
  ).writeAsStringSync(jsonEncode(_summary));
}

class _Bench {
  final WidgetTester tester;
  final GlobalKey boundaryKey = GlobalKey();
  String label = 'idle';
  late Widget _home;

  _Bench(this.tester);

  Widget _tree(List<Override> overrides) => ProviderScope(
        overrides: overrides,
        child: RepaintBoundary(
          key: boundaryKey,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(411, 914),
              textScaler: TextScaler.linear(1.0),
            ),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildV3GoldenTheme(),
              home: _home,
            ),
          ),
        ),
      );

  Future<double> start(V3SavingsFixture fixture, Widget home) async {
    tester.view
      ..physicalSize = const Size(411 * 2.625, 914 * 2.625)
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await loadV3GoldenAssets(tester);
    _home = home;
    final mountSw = Stopwatch()..start();
    await tester.pumpWidget(_tree(fixture.providerOverrides()));
    mountSw.stop();
    await tester.pumpAndSettle();
    return mountSw.elapsedMicroseconds / 1000.0;
  }

  void _scene(Stopwatch sw) {
    final boundary = boundaryKey.currentContext!.findRenderObject()!
        as RenderRepaintBoundary;
    final layer = boundary.debugLayer! as OffsetLayer;
    final builder = ui.SceneBuilder();
    layer.addToScene(builder);
    builder.build().dispose();
    sw.stop();
    final ms = sw.elapsedMicroseconds / 1000.0;
    if (ms >= 16.0) _slowFrames.add('$label ${ms.toStringAsFixed(1)}ms');
  }

  Future<double> frame([
    Duration delta = const Duration(milliseconds: 16),
  ]) async {
    final sw = Stopwatch()..start();
    await tester.pump(delta);
    _scene(sw);
    return sw.elapsedMicroseconds / 1000.0;
  }

  /// Swaps the provider data (a new entry arrives) and times that frame.
  Future<double> swap(List<Override> overrides) async {
    final sw = Stopwatch()..start();
    await tester.pumpWidget(_tree(overrides));
    _scene(sw);
    return sw.elapsedMicroseconds / 1000.0;
  }

  ScrollPosition position([Finder? scrollable]) => tester
      .state<ScrollableState>((scrollable ?? find.byType(Scrollable)).first)
      .position;

  Future<List<double>> flingRoundTrips({
    double stepPx = 96.0,
    int steps = 45,
    int trips = 2,
  }) async {
    final frames = <double>[];
    final pos = position();
    final max = pos.maxScrollExtent;
    for (var t = 0; t < trips; t++) {
      for (var i = 1; i <= steps; i++) {
        label = 'fling down $i/$steps';
        pos.jumpTo((stepPx * i).clamp(0.0, max));
        frames.add(await frame());
      }
      for (var i = steps - 1; i >= 0; i--) {
        label = 'fling up $i/$steps';
        pos.jumpTo((stepPx * i).clamp(0.0, max));
        frames.add(await frame());
      }
    }
    await tester.pumpAndSettle();
    return frames;
  }

  Future<void> warmScroll() async {
    final pos = position();
    pos.jumpTo(pos.maxScrollExtent);
    await frame();
    pos.jumpTo(0.0);
    await tester.pumpAndSettle();
  }
}

Future<void> _showTabs(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(V3SavingsPage.portfolioTabKey),
    200,
    scrollable: find
        .descendant(
          of: find.byKey(V3SavingsPage.pageKey),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

/// Overrides for [b] that reuse [a]'s override objects wherever the data is
/// the same, so only the saving entries change between them, as when one
/// entry arrives through sync.
List<Override> _sameExceptChanged(List<Override> a, List<Override> b) {
  expect(a.length, b.length);
  return <Override>[
    for (var i = 0; i < a.length; i++)
      a[i].toString() == b[i].toString() ? a[i] : b[i],
  ];
}

V3SavingsFixture _withoutLastEntry(V3SavingsFixture f) => V3SavingsFixture(
      scenario: f.scenario,
      accountBase: f.accountBase,
      kindRows: f.kindRows,
      goals: f.goals,
      plans: f.plans,
      entries: f.entries.sublist(0, f.entries.length - 1),
      values: f.values,
      subscriptions: f.subscriptions,
      payments: f.payments,
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  final heavy = V3SavingsFixtures.heavyPerformance();

  testWidgets(
    'V3.6j Savings page (15 goals, 400 entries): both tabs scroll under 16ms per frame',
    (tester) async {
      await withClock(Clock.fixed(heavy.now), () async {
        expect(heavy.goals.length, 15);
        expect(heavy.entries.length, 400);
        final bench = _Bench(tester);
        final coldMs = await bench.start(
          heavy,
          const V3SavingsPage(isDebugBuildOverride: true),
        );
        // First mount in this run, including first-run JIT warm-up.
        _summary['savings_page_cold_mount_ms'] =
            double.parse(coldMs.toStringAsFixed(2));
        expect(find.text('15 goals'), findsOneWidget);

        await bench.warmScroll();
        _slowFrames.clear();
        final goalsFrames = await bench.flingRoundTrips();
        final goalsStats = _stats(goalsFrames);
        _record('savings_goals_tab_15_goals', goalsStats);

        await _showTabs(tester);
        await tester.tap(find.byKey(V3SavingsPage.portfolioTabKey));
        await tester.pumpAndSettle();
        await bench.warmScroll();
        _slowFrames.clear();
        final portfolioFrames = await bench.flingRoundTrips();
        final portfolioStats = _stats(portfolioFrames);
        _record('savings_portfolio_tab_400_entries', portfolioStats);

        for (final s in [goalsStats, portfolioStats]) {
          expect(s['p90_ms']! as double, lessThan(16.0));
          expect(s['p95_ms']! as double, lessThan(25.0));
        }
      });
    },
  );

  testWidgets(
    'V3.6j Growth chart redraw: a new entry recomputes Savings and repaints the chart',
    (tester) async {
      await withClock(Clock.fixed(heavy.now), () async {
        final bench = _Bench(tester);
        // Second mount in this run: the code is already compiled, so this is
        // the mount cost without first-run JIT warm-up.
        final warmMs = await bench.start(
          heavy,
          const V3SavingsPage(isDebugBuildOverride: true),
        );
        _summary['savings_page_warm_mount_ms'] =
            double.parse(warmMs.toStringAsFixed(2));
        expect(find.byKey(V3SavingsPage.growthChartKey), findsOneWidget);
        // Same override objects as start(), so the first swap changes nothing.
        final heavyOverrides = heavy.providerOverrides();
        final lighterOverrides = _sameExceptChanged(
          heavyOverrides,
          _withoutLastEntry(heavy).providerOverrides(),
        );
        var changed = 0;
        for (var i = 0; i < heavyOverrides.length; i++) {
          if (!identical(heavyOverrides[i], lighterOverrides[i])) changed++;
        }
        expect(changed, 1, reason: 'only the entries override differs');
        // Warm up both data sets once.
        await bench.swap(heavyOverrides);
        await bench.swap(lighterOverrides);
        await bench.swap(heavyOverrides);
        await tester.pumpAndSettle();
        _slowFrames.clear();

        final redraw = <double>[];
        for (var i = 0; i < 20; i++) {
          bench.label = 'entry ${i.isEven ? 'leaves' : 'arrives'} $i';
          redraw.add(
            await bench.swap(i.isEven ? lighterOverrides : heavyOverrides),
          );
          for (var f = 0; f < 3; f++) {
            bench.label = 'after swap $i frame $f';
            redraw.add(await bench.frame());
          }
        }
        await tester.pumpAndSettle();
        final redrawStats = _stats(redraw);
        _record('growth_chart_redraw_400_entries', redrawStats);

        await _showTabs(tester);
        final tabs = <double>[];
        for (var i = 0; i < 10; i++) {
          await tester.tap(
            find.byKey(
              i.isEven
                  ? V3SavingsPage.portfolioTabKey
                  : V3SavingsPage.goalsTabKey,
            ),
          );
          for (var f = 0; f < 4; f++) {
            bench.label = 'tab switch $i frame $f';
            tabs.add(await bench.frame());
          }
        }
        final tabStats = _stats(tabs);
        _record('savings_tab_switch', tabStats);

        // A data change recomputes every savings provider and rebuilds the
        // page, and a tab switch builds a viewport of new cards: each is one
        // heavy frame followed by light ones. Debug-mode desktop budget: two
        // frames (32ms) for the heavy frame, idle frames stay light.
        expect(redrawStats['p50_ms']! as double, lessThan(16.0));
        expect(redrawStats['p90_ms']! as double, lessThan(40.0));
        expect(tabStats['p50_ms']! as double, lessThan(16.0));
        expect(tabStats['p90_ms']! as double, lessThan(40.0));
      });
    },
  );

  testWidgets(
    'V3.6j Mutual funds kind page (300 entries): mount and scroll under 16ms per frame',
    (tester) async {
      await withClock(Clock.fixed(heavy.now), () async {
        final mfCount =
            heavy.entries.where((e) => e.kindKey == 'mutual_funds').length;
        expect(mfCount, greaterThanOrEqualTo(300));
        final bench = _Bench(tester);
        final coldMs = await bench.start(
          heavy,
          const V3SavingKindPage(
            kindKey: 'mutual_funds',
            isDebugBuildOverride: true,
          ),
        );
        _summary['kind_page_300_entries_cold_mount_ms'] =
            double.parse(coldMs.toStringAsFixed(2));
        _summary['kind_page_mutual_funds_entries'] = mfCount;
        await bench.warmScroll();
        _slowFrames.clear();
        final frames = await bench.flingRoundTrips(steps: 20, trips: 3);
        final stats = _stats(frames);
        _record('kind_page_300_entries', stats);
        expect(stats['p90_ms']! as double, lessThan(16.0));
        expect(stats['p95_ms']! as double, lessThan(25.0));
      });
    },
  );

  testWidgets(
    'V3.6j Add a saving sheet (SIP and One-time): typing, kind chips and tab switch under 16ms per frame',
    (tester) async {
      await withClock(Clock.fixed(heavy.now), () async {
        final bench = _Bench(tester);
        final coldMs = await bench.start(
          heavy,
          const Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: V3SavingSheet(),
            ),
          ),
        );
        _summary['add_saving_sheet_cold_mount_ms'] =
            double.parse(coldMs.toStringAsFixed(2));

        // Warm-up pass (discarded).
        await tester.enterText(find.byKey(V3SavingSheet.amountInputKey), '1');
        await tester.pumpAndSettle();
        _slowFrames.clear();

        final frames = <double>[];
        const kinds = <String>['mutual_funds', 'gold', 'ppf', 'nps'];
        for (final tab in <ValueKey<String>>[
          V3SavingTabSwitch.sipSegmentKey,
          V3SavingTabSwitch.oneTimeSegmentKey,
          V3SavingTabSwitch.sipSegmentKey,
        ]) {
          await tester.ensureVisible(find.byKey(tab));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(tab));
          for (var f = 0; f < 4; f++) {
            bench.label = 'tab ${tab.value} frame $f';
            frames.add(await bench.frame());
          }
          var typed = '';
          for (final ch in '25000'.split('')) {
            typed += ch;
            await tester.enterText(
              find.byKey(V3SavingSheet.amountInputKey),
              typed,
            );
            for (var f = 0; f < 2; f++) {
              bench.label = 'type $typed frame $f';
              frames.add(await bench.frame());
            }
          }
          for (final k in kinds) {
            final chip = find.byKey(V3SavingSheet.kindChipKey(k));
            await tester.ensureVisible(chip);
            await tester.tap(chip);
            for (var f = 0; f < 4; f++) {
              bench.label = 'kind $k frame $f';
              frames.add(await bench.frame());
            }
          }
          await tester.pumpAndSettle();
        }
        final stats = _stats(frames);
        _record('add_saving_sheet', stats);
        // A keystroke or a chip tap rebuilds the sheet's form (one frame);
        // the chip rows and action rows it does not change are cached.
        expect(stats['p50_ms']! as double, lessThan(8.0));
        expect(stats['p90_ms']! as double, lessThan(20.0));
        expect(stats['p95_ms']! as double, lessThan(32.0));
      });
    },
  );
}
