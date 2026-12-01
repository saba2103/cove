// Profile-mode FrameTiming benchmark for V3.4l item 6 (the V3.1g-fix
// methodology of integration_test/v3_home_perf_test.dart, as in V3.3i):
//   1. Loans overview with 40 loans and 60 months of history,
//   2. All loans with 40 loans (scroll),
//   3. Bills with 60 bills (scroll),
//   4. Close early with live ticks (16 loans ticked and un-ticked).
//
// IMPORTANT: run ONLY on a dedicated test device or emulator, or pass
// `--keep-app-running` AFTER "Back up now". Without `--keep-app-running`,
// `flutter drive` uninstalls the app when it finishes, which wipes the app's
// data on that device. Never point it at a phone that holds real data without
// `--keep-app-running`:
//   flutter drive --no-dds --keep-app-running \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/v3_phase4_perf_test.dart \
//     --profile -d <test_device_or_emulator_id>
import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:integration_test/integration_test.dart';

double _percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0.0;
  final idx = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
  return double.parse(sorted[idx].toStringAsFixed(2));
}

Map<String, dynamic> _summarize(List<FrameTiming> timings) {
  if (timings.isEmpty) {
    return <String, dynamic>{'frames': 0};
  }
  List<double> ms(Duration Function(FrameTiming) pick) =>
      (timings.map((t) => pick(t).inMicroseconds / 1000.0).toList()..sort());
  final build = ms((t) => t.buildDuration);
  final raster = ms((t) => t.rasterDuration);
  final total = ms((t) => t.totalSpan);
  final over16 = total.where((v) => v > 16.7).length;
  return <String, dynamic>{
    'frames': timings.length,
    'build_p50_ms': _percentile(build, 0.50),
    'build_p90_ms': _percentile(build, 0.90),
    'build_p99_ms': _percentile(build, 0.99),
    'build_worst_ms': double.parse(build.last.toStringAsFixed(2)),
    'raster_p50_ms': _percentile(raster, 0.50),
    'raster_p90_ms': _percentile(raster, 0.90),
    'raster_p99_ms': _percentile(raster, 0.99),
    'raster_worst_ms': double.parse(raster.last.toStringAsFixed(2)),
    'total_p50_ms': _percentile(total, 0.50),
    'total_p90_ms': _percentile(total, 0.90),
    'total_p99_ms': _percentile(total, 0.99),
    'total_worst_ms': double.parse(total.last.toStringAsFixed(2)),
    'over_16_7ms_count': over16,
    'over_16_7ms_pct':
        double.parse((over16 * 100.0 / total.length).toStringAsFixed(2)),
  };
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'V3.4l profile FrameTiming benchmark: Loans overview, All loans, Bills and Close early on a big household (p99 < 16ms, > 16.7ms < 1%)',
    (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      await V3Icons.precacheAll();
      final fixture = V3CommitmentFixtures.heavyHousehold(
        loans: 40,
        bills: 60,
        historyMonths: 60,
      );

      Future<void> open(Widget home) async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: fixture.providerOverrides(),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: CoveTheme.lightTheme,
              home: Center(
                child: SizedBox(width: 411, height: 760, child: home),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      ScrollPosition position() =>
          tester.state<ScrollableState>(find.byType(Scrollable).first).position;

      Future<void> scrollRoundTrips(int trips) async {
        final pos = position();
        for (var pass = 0; pass < trips; pass++) {
          unawaited(
            pos.animateTo(
              pos.maxScrollExtent,
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeInOut,
            ),
          );
          await tester.pumpAndSettle();
          unawaited(
            pos.animateTo(
              0.0,
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeInOut,
            ),
          );
          await tester.pumpAndSettle();
        }
      }

      /// Runs [body] between the timing callback being added and removed, the
      /// frames it sees are the measured ones.
      Future<Map<String, dynamic>> measure(
        String key,
        Future<void> Function() body,
      ) async {
        final frames = <FrameTiming>[];
        void onTimings(List<FrameTiming> list) => frames.addAll(list);
        await binding.traceAction(() async {
          SchedulerBinding.instance.addTimingsCallback(onTimings);
          try {
            await body();
            await Future<void>.delayed(const Duration(milliseconds: 100));
          } finally {
            SchedulerBinding.instance.removeTimingsCallback(onTimings);
          }
        }, reportKey: key);
        return _summarize(frames);
      }

      final report = <String, dynamic>{
        'loans': 40,
        'bills': 60,
        'history_months': 60,
      };

      await withClock(Clock.fixed(fixture.now), () async {
        // 1. Loans overview.
        await open(const V3LoansPage(isDebugBuildOverride: false));
        await scrollRoundTrips(1); // warm-up, discarded
        report['loans_overview'] = await measure('v3_loans_overview', () async {
          await scrollRoundTrips(3);
          for (final extra in kLoanPlanExtraOptions) {
            final chip = find.byKey(V3LoansPage.extraChipKey(extra));
            await tester.ensureVisible(chip);
            await tester.tap(chip);
            await tester.pumpAndSettle();
          }
        });

        // 2. All loans.
        await open(const V3AllLoansPage(isDebugBuildOverride: false));
        await scrollRoundTrips(1);
        report['all_loans'] = await measure('v3_all_loans', () async {
          await scrollRoundTrips(3);
        });

        // 3. Bills.
        await open(const V3BillsPage());
        await scrollRoundTrips(1);
        report['bills'] = await measure('v3_bills_60', () async {
          await scrollRoundTrips(3);
          for (final tab in BillsTabFilter.values) {
            await tester.tap(find.byKey(V3BillsPage.tabChipKey(tab)));
            await tester.pumpAndSettle();
          }
        });

        // 4. Close early with live ticks.
        await open(const V3CloseEarlyPage());
        await scrollRoundTrips(1);
        final ids = fixture
            .loansOverview()
            .runningLoans
            .take(16)
            .map((l) => l.subscription.id)
            .toList(growable: false);
        report['close_early'] = await measure('v3_close_early', () async {
          for (var pass = 0; pass < 2; pass++) {
            for (final id in ids) {
              final row = find.byKey(V3CloseEarlyPage.loanRowKey(id));
              await tester.ensureVisible(row);
              await tester.tap(row);
              await tester.pumpAndSettle();
            }
          }
          await scrollRoundTrips(2);
        });
      });

      (binding.reportData ??= <String, dynamic>{})['v3_phase4_profile_timings'] =
          report;
      // ignore: avoid_print
      print('V3_PHASE4_PROFILE_TIMINGS:${jsonEncode(report)}');

      for (final key in <String>[
        'loans_overview',
        'all_loans',
        'bills',
        'close_early',
      ]) {
        final summary = report[key] as Map<String, dynamic>;
        expect(summary['frames'] as int, greaterThan(15), reason: key);
        expect(
          summary['total_p99_ms'] as double,
          lessThan(16.0),
          reason: '$key p99 total must stay under 16ms after warm-up',
        );
        expect(
          summary['over_16_7ms_pct'] as double,
          lessThan(1.0),
          reason: '$key frames over 16.7ms must stay under 1%',
        );
      }
    },
  );
}
