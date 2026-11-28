import 'dart:convert' show jsonEncode;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

Map<String, double> _stats(List<double> samples) {
  final sorted = List<double>.from(samples)..sort();
  double pct(double p) {
    final idx = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
    return double.parse(sorted[idx].toStringAsFixed(2));
  }

  return <String, double>{
    'p50_ms': pct(0.50),
    'p90_ms': pct(0.90),
    'p95_ms': pct(0.95),
    'worst_ms': double.parse(sorted.last.toStringAsFixed(2)),
  };
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  testWidgets(
    'V3.4f All loans lazy SliverList scroll (40 loans) virtualises rows and stays strictly under 16ms per frame',
    (tester) async {
      tester.view
        ..physicalSize = const Size(411 * 2.625, 914 * 2.625)
        ..devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);

      await loadV3GoldenAssets(tester);
      final fixture = V3CommitmentFixtures.fortyLoans(count: 40);
      final boundaryKey = GlobalKey();

      await withClock(Clock.fixed(fixture.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: fixture.providerOverrides(),
            child: RepaintBoundary(
              key: boundaryKey,
              child: MediaQuery(
                data: const MediaQueryData(
                  size: CoveWidth.phone,
                  textScaler: TextScaler.linear(1.0),
                  disableAnimations: false,
                ),
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: buildV3GoldenTheme(),
                  home: const V3AllLoansPage(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Confirm lazy SliverList virtualisation: at scroll offset 0, the final
        // loan (#40) is NOT mounted in the widget tree yet.
        expect(
          find.byKey(V3AllLoansPage.loanRowKey('perf_loan_40')),
          findsNothing,
        );

        Future<double> pumpAndMeasureFrame(Duration delta) async {
          final sw = Stopwatch()..start();
          await tester.pump(delta);
          final boundary = boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final layer = boundary.debugLayer! as OffsetLayer;
          final builder = ui.SceneBuilder();
          layer.addToScene(builder);
          final scene = builder.build();
          scene.dispose();
          sw.stop();
          return sw.elapsedMicroseconds / 1000.0;
        }

        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byKey(V3AllLoansPage.pageKey),
            matching: find.byType(Scrollable),
          ),
        );
        final pos = scrollable.position;
        expect(pos.maxScrollExtent, greaterThan(3000.0));

        const scrollSteps = 40;
        const baseOffset = 520.0;
        final stepPx = (pos.maxScrollExtent - baseOffset) / scrollSteps;

        // 1. Warmup pass to warm JIT & SquirclePathCache.
        for (var i = 1; i <= scrollSteps; i++) {
          pos.jumpTo((baseOffset + stepPx * i).clamp(0.0, pos.maxScrollExtent));
          await pumpAndMeasureFrame(const Duration(milliseconds: 16));
        }
        for (var i = scrollSteps - 1; i >= 0; i--) {
          pos.jumpTo((baseOffset + stepPx * i).clamp(0.0, pos.maxScrollExtent));
          await pumpAndMeasureFrame(const Duration(milliseconds: 16));
        }

        // 2. Timed 80-frame scroll across the 40-loan lazy SliverList.
        final scrollFrames = <double>[];
        for (var i = 1; i <= scrollSteps; i++) {
          pos.jumpTo((baseOffset + stepPx * i).clamp(0.0, pos.maxScrollExtent));
          scrollFrames.add(
            await pumpAndMeasureFrame(const Duration(milliseconds: 16)),
          );
        }
        expect(
          find.byKey(V3AllLoansPage.loanRowKey('perf_loan_40')),
          findsOneWidget,
        );

        for (var i = scrollSteps - 1; i >= 0; i--) {
          pos.jumpTo((baseOffset + stepPx * i).clamp(0.0, pos.maxScrollExtent));
          scrollFrames.add(
            await pumpAndMeasureFrame(const Duration(milliseconds: 16)),
          );
        }

        final scrollStats = _stats(scrollFrames);
        final report = <String, Object>{
          'all_loans_40_scroll_80f': scrollStats,
        };
        // ignore: avoid_print
        print('V3_ALL_LOANS_PERF_SUMMARY:${jsonEncode(report)}');

        expect(scrollStats['p95_ms']!, lessThan(16.0));
      });
    },
  );
}
