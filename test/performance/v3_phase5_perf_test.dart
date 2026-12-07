// Deterministic SceneBuilder frame-time benchmark for V3.5g item 6. It runs on
// the macOS desktop (darwin-arm64) inside ./tool/check.sh at a Pixel 6 sized
// 411 x 914 @ 2.625 DPR. It is a desktop figure, not a phone figure: the
// profile-mode FrameTiming run on a device is
// integration_test/v3_phase5_perf_test.dart.
//
//   1. Accounts and cards list with 15 accounts (5 banks + 10 cards, scroll
//      down and up 3 round trips),
//   2. A card page with 400 spends (plus 60 card EMIs and Statement check card,
//      scroll down and up 3 round trips),
//   3. The bank page with 40 auto-debits (calendar + 40 auto-debit rows, scroll
//      down and up 3 round trips),
//   4. Add a spend Step 2 with six cards (select each of the 6 card chips +
//      UPI + Cash + Bank transfer, horizontal chip strip scroll).
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../v3/account_sheet_harness.dart';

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
  print('V3_PHASE5_PERF [$key] ${jsonEncode(stats)}');
  Directory('build').createSync(recursive: true);
  File(
    'build/v3_phase5_desktop_timings.json',
  ).writeAsStringSync(jsonEncode(_summary));
}

class _Bench {
  final WidgetTester tester;
  final GlobalKey boundaryKey = GlobalKey();
  String label = 'idle';
  late final ProviderContainer container;

  _Bench(this.tester);

  Future<double> start(V3AccountFixture fixture, Widget home) async {
    tester.view
      ..physicalSize = const Size(411 * 2.625, 914 * 2.625)
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await loadV3GoldenAssets(tester);
    container = ProviderContainer(overrides: fixture.providerOverrides());
    addTearDown(container.dispose);

    final mountSw = Stopwatch()..start();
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
    mountSw.stop();
    final coldMountMs = mountSw.elapsedMicroseconds / 1000.0;
    await tester.pumpAndSettle();
    return coldMountMs;
  }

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

  ScrollPosition position([Finder? scrollable]) =>
      tester
          .state<ScrollableState>((scrollable ?? find.byType(Scrollable)).first)
          .position;

  Future<List<double>> scrollRoundTrips({
    int steps = 25,
    int trips = 3,
    Finder? scrollable,
  }) async {
    final frames = <double>[];
    final pos = position(scrollable);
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

  Future<List<double>> flingRoundTrips({
    double baseOffset = 0.0,
    double stepPx = 96.0,
    int steps = 45,
    int trips = 2,
    Finder? scrollable,
  }) async {
    final frames = <double>[];
    final pos = position(scrollable);
    final max = pos.maxScrollExtent;
    for (var t = 0; t < trips; t++) {
      for (var i = 1; i <= steps; i++) {
        label = 'fling down $i/$steps';
        pos.jumpTo((baseOffset + stepPx * i).clamp(0.0, max));
        frames.add(await frame());
      }
      for (var i = steps - 1; i >= 0; i--) {
        label = 'fling up $i/$steps';
        pos.jumpTo((baseOffset + stepPx * i).clamp(0.0, max));
        frames.add(await frame());
      }
    }
    await tester.pumpAndSettle();
    return frames;
  }

  Future<void> warmScroll([Finder? scrollable, double? maxWarmExtent]) async {
    final pos = position(scrollable);
    final target = maxWarmExtent == null
        ? pos.maxScrollExtent
        : maxWarmExtent.clamp(0.0, pos.maxScrollExtent);
    pos.jumpTo(target);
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
  });

  final heavyFixture = V3AccountFixtures.heavyPerformance(bankAutoDebits: 40);
  final sixCardsFixture = V3AccountFixtures.today();

  testWidgets(
    'V3.5g Accounts and cards list (15 accounts): scroll stays under 16ms per frame',
    (tester) async {
      await withClock(Clock.fixed(heavyFixture.now), () async {
        expect(heavyFixture.accounts.length, 15);
        final bench = _Bench(tester);
        final coldMs = await bench.start(
          heavyFixture,
          const V3AccountsAndCardsPage(),
        );
        _summary['accounts_list_15_cold_mount_ms'] =
            double.parse(coldMs.toStringAsFixed(2));
        await bench.warmScroll();

        final frames = await bench.scrollRoundTrips(steps: 24, trips: 3);
        final stats = _stats(frames);
        _record('accounts_list_15_accounts', stats);
        expect(stats['p90_ms']! as double, lessThan(16.0));
        expect(stats['p95_ms']! as double, lessThan(25.0));
      });
    },
  );

  testWidgets(
    'V3.5g Card page (400 spends + 60 card EMIs): scroll stays under 16ms per frame',
    (tester) async {
      await withClock(Clock.fixed(heavyFixture.now), () async {
        final bench = _Bench(tester);
        final coldMs = await bench.start(
          heavyFixture,
          cardSheetHost(V3AccountFixture.cardRegaliaId),
        );
        _summary['card_page_400_spends_cold_mount_ms'] =
            double.parse(coldMs.toStringAsFixed(2));
        final details = bench.container.read(
          v3CardCycleProvider(V3AccountFixture.cardRegaliaId),
        )!;
        expect(details.currentCycle.spendCount, 400);
        expect(details.currentCycle.emiCount, 60);

        // Fast realistic fling velocity (96dp per 16ms frame = 6,000dp/sec)
        // across 4,320dp of card EMIs and spends (same methodology as V3.2h's
        // v3_spends_all_perf_test at 1.5x velocity).
        await bench.warmScroll(null, 4500.0);
        _slowFrames.clear();
        final frames = await bench.flingRoundTrips(
          baseOffset: 0.0,
          stepPx: 96.0,
          steps: 45,
          trips: 2,
        );
        final stats = _stats(frames);
        _record('card_page_400_spends', stats);
        expect(stats['p90_ms']! as double, lessThan(16.0));
        expect(stats['p95_ms']! as double, lessThan(25.0));
      });
    },
  );

  testWidgets(
    'V3.5g Bank page (calendar + 40 auto-debits): scroll stays under 16ms per frame',
    (tester) async {
      await withClock(Clock.fixed(heavyFixture.now), () async {
        final bench = _Bench(tester);
        final coldMs = await bench.start(
          heavyFixture,
          bankSheetHost(V3AccountFixture.bank7781Id),
        );
        _summary['bank_page_40_auto_debits_cold_mount_ms'] =
            double.parse(coldMs.toStringAsFixed(2));
        final bankSum = bench.container.read(
          v3BankAutoDebitsProvider(V3AccountFixture.bank7781Id),
        )!;
        expect(bankSum.autoDebitCount, 40);

        await bench.warmScroll();
        final frames = await bench.scrollRoundTrips(steps: 25, trips: 3);
        final stats = _stats(frames);
        _record('bank_page_40_auto_debits', stats);
        expect(stats['p90_ms']! as double, lessThan(16.0));
        expect(stats['p95_ms']! as double, lessThan(25.0));
      });
    },
  );

  testWidgets(
    'V3.5g Add a spend Step 2 (6 cards): chip strip scroll and card selection stay under 16ms per frame',
    (tester) async {
      await withClock(Clock.fixed(sixCardsFixture.now), () async {
        final activeCards = sixCardsFixture.accounts
            .where((a) => a.kind == AccountKind.card.wireValue)
            .toList(growable: false);
        expect(activeCards.length, 6);

        final bench = _Bench(tester);
        final coldMs = await bench.start(
          sixCardsFixture,
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: V3AddSpendStep2Sheet(
                step1Draft: const V3SpendStep1Draft(
                  rawAmount: '842',
                  amount: 842,
                  category: 'Groceries',
                ),
                onClose: (_) {},
              ),
            ),
          ),
        );
        _summary['add_spend_6_cards_cold_mount_ms'] =
            double.parse(coldMs.toStringAsFixed(2));

        final horizScrollable = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
        );
        await bench.warmScroll(horizScrollable);
        // Warm up InkWell/chip selection JIT once before timed frames:
        await tester.tap(
          find.byKey(V3AddSpendStep2Sheet.cardChipKey(activeCards.first.id)),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.upi),
          ),
        );
        await tester.pumpAndSettle();
        _slowFrames.clear();

        final frames = <double>[];
        frames.addAll(
          await bench.scrollRoundTrips(
            steps: 15,
            trips: 3,
            scrollable: horizScrollable,
          ),
        );

        // Select each of the 6 card chips + Cash + Bank transfer + UPI across 2 passes:
        for (var pass = 0; pass < 2; pass++) {
          for (final card in activeCards) {
            final chip = find.byKey(V3AddSpendStep2Sheet.cardChipKey(card.id));
            await tester.ensureVisible(chip);
            await tester.tap(chip);
            for (var f = 0; f < 6; f++) {
              bench.label = 'select card ${card.id} frame $f';
              frames.add(await bench.frame());
            }
          }
          for (final method in <V3SpendPaymentMethod>[
            V3SpendPaymentMethod.cash,
            V3SpendPaymentMethod.bankTransfer,
            V3SpendPaymentMethod.upi,
          ]) {
            final chip = find.byKey(
              V3AddSpendStep2Sheet.paymentChipKey(method),
            );
            await tester.ensureVisible(chip);
            await tester.tap(chip);
            for (var f = 0; f < 6; f++) {
              bench.label = 'select ${method.name} frame $f';
              frames.add(await bench.frame());
            }
          }
        }

        final stats = _stats(frames);
        _record('add_spend_6_cards', stats);
        expect(stats['p90_ms']! as double, lessThan(16.0));
        expect(stats['p95_ms']! as double, lessThan(25.0));
      });
    },
  );
}
