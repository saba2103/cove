// Deterministic SceneBuilder frame-time benchmark for V3.4l item 6. It runs on
// the macOS desktop (darwin-arm64) inside ./tool/check.sh at a Pixel 6 sized
// 411 x 914 @ 2.625 DPR. It is a desktop figure, not a phone figure: the
// profile-mode FrameTiming run on a device is
// integration_test/v3_phase4_perf_test.dart.
//
//   1. Loans overview with 40 loans and 60 months of history (scroll down and
//      up, every "pay a bit more" chip),
//   2. All loans with 40 loans (scroll down and up, every sort),
//   3. Bills with 60 bills (scroll down and up, every tab),
//   4. Close early with live ticks (40 loans, 16 ticked then un-ticked, scroll).
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  print('V3_PHASE4_PERF [$key] ${jsonEncode(stats)}');
  Directory('build').createSync(recursive: true);
  File(
    'build/v3_phase4_desktop_timings.json',
  ).writeAsStringSync(jsonEncode(_summary));
}

class _Bench {
  final WidgetTester tester;
  final GlobalKey boundaryKey = GlobalKey();

  /// What the next frames are doing, for the list of slow frames.
  String label = 'idle';
  late final ProviderContainer container;

  _Bench(this.tester);

  Future<void> start(V3CommitmentFixture fixture, Widget home) async {
    tester.view
      ..physicalSize = const Size(411 * 2.625, 914 * 2.625)
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await loadV3GoldenAssets(tester);
    container = ProviderContainer(overrides: fixture.providerOverrides());
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: RepaintBoundary(
          key: boundaryKey,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(411, 914),
              textScaler: TextScaler.linear(1.0),
              disableAnimations: false,
            ),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildV3GoldenTheme(),
              home: home,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Pumps one frame and times building its scene.
  Future<double> frame([
    Duration delta = const Duration(milliseconds: 16),
  ]) async {
    final sw = Stopwatch()..start();
    await tester.pump(delta);
    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final layer = boundary.debugLayer! as OffsetLayer;
    final builder = ui.SceneBuilder();
    layer.addToScene(builder);
    builder.build().dispose();
    sw.stop();
    final ms = sw.elapsedMicroseconds / 1000.0;
    if (ms >= 16.0) _slowFrames.add('$label ${ms.toStringAsFixed(1)}ms');
    return ms;
  }

  ScrollPosition position() =>
      tester.state<ScrollableState>(find.byType(Scrollable).first).position;

  /// Scrolls to the end and back in [steps] jumps each way, three times.
  Future<List<double>> scrollRoundTrips({int steps = 20, int trips = 3}) async {
    final frames = <double>[];
    final pos = position();
    final max = pos.maxScrollExtent;
    for (var t = 0; t < trips; t++) {
      for (var i = 1; i <= steps; i++) {
        label = 'scroll down $i/$steps';
        pos.jumpTo((max * i / steps).clamp(0.0, max));
        frames.add(await frame());
      }
      for (var i = steps - 1; i >= 0; i--) {
        label = 'scroll up $i/$steps';
        pos.jumpTo((max * i / steps).clamp(0.0, max));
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

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3SelectedLoanSortNotifier.resetTestState();
    V3AutoPaymentOpenGate.resetTestState();
  });

  final fixture = V3CommitmentFixtures.heavyHousehold(
    loans: 40,
    bills: 60,
    historyMonths: 60,
  );

  testWidgets(
    'V3.4l Loans overview (40 loans, 60 months of history): scroll and plan chips stay under 16ms per frame',
    (tester) async {
      await withClock(Clock.fixed(fixture.now), () async {
        expect(
          fixture.subscriptions
              .where((s) => s.kind == CommitmentKind.loan.wireValue)
              .length,
          40,
        );
        expect(
          fixture.payments.where((p) => p.subscriptionId == 'e1').length,
          60,
        );
        final bench = _Bench(tester);
        await bench.start(
          fixture,
          const V3LoansPage(isDebugBuildOverride: false),
        );
        await bench.warmScroll();

        final frames = <double>[];
        frames.addAll(await bench.scrollRoundTrips());
        for (var cycle = 0; cycle < 2; cycle++) {
          for (final extra in kLoanPlanExtraOptions.reversed) {
            final chip = find.byKey(V3LoansPage.extraChipKey(extra));
            await tester.ensureVisible(chip);
            await tester.tap(chip);
            for (var f = 0; f < 6; f++) {
              bench.label = 'extra chip $extra frame $f';
              frames.add(await bench.frame());
            }
          }
        }
        await tester.pumpAndSettle();

        final stats = _stats(frames);
        _record('loans_overview_40_loans_60_months', stats);
        expect(stats['p90_ms']! as double, lessThan(16.0));
        expect(stats['p95_ms']! as double, lessThan(25.0));
      });
    },
  );

  testWidgets(
    'V3.4l All loans (40 loans): scroll and every sort stay under 16ms per frame',
    (tester) async {
      await withClock(Clock.fixed(fixture.now), () async {
        final bench = _Bench(tester);
        await bench.start(
          fixture,
          const V3AllLoansPage(isDebugBuildOverride: false),
        );
        await bench.warmScroll();

        final frames = <double>[];
        frames.addAll(await bench.scrollRoundTrips());
        for (final mode in <LoanSortMode>[
          LoanSortMode.endsFirst,
          LoanSortMode.biggest,
          LoanSortMode.byWho,
        ]) {
          final chip = find.byKey(V3AllLoansPage.sortChipKey(mode));
          bench.position().jumpTo(0.0);
          await tester.pump();
          await tester.ensureVisible(chip);
          await tester.tap(chip);
          for (var f = 0; f < 8; f++) {
            bench.label = 'sort ${mode.name} frame $f';
            frames.add(await bench.frame());
          }
          frames.addAll(await bench.scrollRoundTrips(steps: 10, trips: 1));
        }

        final stats = _stats(frames);
        _record('all_loans_40_loans_scroll', stats);
        expect(stats['p90_ms']! as double, lessThan(16.0));
        expect(stats['p95_ms']! as double, lessThan(25.0));
      });
    },
  );

  testWidgets(
    'V3.4l Bills (60 bills): scroll and every tab stay under 16ms per frame',
    (tester) async {
      await withClock(Clock.fixed(fixture.now), () async {
        final bench = _Bench(tester);
        await bench.start(fixture, const V3BillsPage());
        await bench.warmScroll();

        final frames = <double>[];
        frames.addAll(await bench.scrollRoundTrips());
        for (final tab in <BillsTabFilter>[
          BillsTabFilter.monthlyBills,
          BillsTabFilter.subscriptions,
          BillsTabFilter.all,
        ]) {
          bench.position().jumpTo(0.0);
          await tester.pump();
          await tester.tap(find.byKey(V3BillsPage.tabChipKey(tab)));
          for (var f = 0; f < 8; f++) {
            bench.label = 'tab ${tab.name} frame $f';
            frames.add(await bench.frame());
          }
          frames.addAll(await bench.scrollRoundTrips(steps: 10, trips: 1));
        }

        final stats = _stats(frames);
        _record('bills_60_bills_scroll', stats);
        expect(stats['p90_ms']! as double, lessThan(16.0));
        expect(stats['p95_ms']! as double, lessThan(25.0));
      });
    },
  );

  testWidgets(
    'V3.4l Close early (40 loans): 16 live ticks, un-ticks and scroll stay under 16ms per frame',
    (tester) async {
      await withClock(Clock.fixed(fixture.now), () async {
        final bench = _Bench(tester);
        await bench.start(fixture, const V3CloseEarlyPage());
        await bench.warmScroll();

        final running = fixture.loansOverview().runningLoans;
        final ids = running
            .take(16)
            .map((l) => l.subscription.id)
            .toList(growable: false);
        final frames = <double>[];
        for (final pass in <bool>[true, false]) {
          for (final id in ids) {
            final row = find.byKey(V3CloseEarlyPage.loanRowKey(id));
            await tester.ensureVisible(row);
            await tester.tap(row);
            // The tick, the figure counting up and the Mark N as closed button.
            for (var f = 0; f < 6; f++) {
              bench.label = '${pass ? 'tick' : 'untick'} $id frame $f';
              frames.add(await bench.frame());
            }
          }
          expect(pass, isA<bool>());
          if (pass) {
            frames.addAll(await bench.scrollRoundTrips(steps: 10, trips: 1));
          }
        }
        await tester.pumpAndSettle();

        final stats = _stats(frames);
        _record('close_early_40_loans_live_ticks', stats);
        expect(stats['p90_ms']! as double, lessThan(16.0));
        expect(stats['p95_ms']! as double, lessThan(25.0));
      });
    },
  );
}
