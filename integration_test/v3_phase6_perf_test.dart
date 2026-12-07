// Profile-mode FrameTiming benchmark for V3.6j item 6 (the V3.1g-fix
// methodology of integration_test/v3_home_perf_test.dart, as in V3.5g):
//   1. The Savings page with 15 goals and 400 entries (Goals and Portfolio
//      tabs),
//   2. The growth chart redraw (tab switches, the chart staying on screen),
//   3. The Mutual funds kind page with 300 entries,
//   4. The Add a saving sheet (SIP and One-time: type an amount, pick kinds).
//
// IMPORTANT: run ONLY on a dedicated test device or emulator, or pass
// `--keep-app-running` AFTER "Back up now" AND installing `app-release.apk`.
// Without `--keep-app-running`, `flutter drive` uninstalls `com.app.cove` when
// it finishes, which wipes the SQLite database and Android Keystore E2EE key on
// that device. Never point it at a phone that holds real data without
// `--keep-app-running`:
//   flutter drive --no-dds --keep-app-running \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/v3_phase6_perf_test.dart \
//     --profile -d <test_device_or_emulator_id>
import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:cove/v3/widgets/v3_widgets.dart'
    show V3ItemSheetPreview, V3ToastHost;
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
    'V3.6j profile FrameTiming benchmark: Savings page (15 goals, 400 entries), chart redraw, kind page (300 entries), Add a saving (p99 < 16ms, > 16.7ms < 1%)',
    (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      await V3Icons.precacheAll();
      final heavy = V3SavingsFixtures.heavyPerformance();

      Future<void> open(Widget home) async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: heavy.providerOverrides(),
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

      Finder pageScrollable(Key pageKey) => find
          .descendant(of: find.byKey(pageKey), matching: find.byType(Scrollable))
          .first;

      Future<void> scrollRoundTrips(int trips, Finder scrollable) async {
        final pos = tester.state<ScrollableState>(scrollable).position;
        final target = math.min(pos.maxScrollExtent, 6000.0);
        for (var pass = 0; pass < trips; pass++) {
          unawaited(
            pos.animateTo(
              target,
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeInOut,
            ),
          );
          await tester.pumpAndSettle();
          unawaited(
            pos.animateTo(
              0.0,
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeInOut,
            ),
          );
          await tester.pumpAndSettle();
        }
      }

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
        'goals': heavy.goals.length,
        'entries': heavy.entries.length,
        'mutual_fund_entries':
            heavy.entries.where((e) => e.kindKey == 'mutual_funds').length,
      };

      await withClock(Clock.fixed(heavy.now), () async {
        // 1. Savings page, both tabs.
        await open(const V3SavingsPage());
        final scrollable = pageScrollable(V3SavingsPage.pageKey);
        await scrollRoundTrips(1, scrollable); // warm-up, discarded
        report['savings_goals_tab'] = await measure(
          'v3_savings_goals_tab',
          () => scrollRoundTrips(3, scrollable),
        );
        await tester.scrollUntilVisible(
          find.byKey(V3SavingsPage.portfolioTabKey),
          200,
          scrollable: scrollable,
        );
        await tester.tap(find.byKey(V3SavingsPage.portfolioTabKey));
        await tester.pumpAndSettle();
        await scrollRoundTrips(1, scrollable);
        report['savings_portfolio_tab'] = await measure(
          'v3_savings_portfolio_tab',
          () => scrollRoundTrips(3, scrollable),
        );

        // 2. Chart redraw: switch tabs with the worth card on screen.
        await tester.scrollUntilVisible(
          find.byKey(V3SavingsPage.portfolioTabKey),
          200,
          scrollable: scrollable,
        );
        report['savings_tab_switch'] = await measure(
          'v3_savings_tab_switch',
          () async {
            for (var i = 0; i < 10; i++) {
              await tester.tap(
                find.byKey(
                  i.isEven
                      ? V3SavingsPage.goalsTabKey
                      : V3SavingsPage.portfolioTabKey,
                ),
              );
              await tester.pumpAndSettle();
            }
          },
        );

        // 3. Mutual funds kind page.
        // V3.14e: the holding is a tall item sheet.
        await open(
          V3ToastHost(
            child: V3ItemSheetPreview(
              background: const ColoredBox(color: Colors.white),
              page: V3HoldingItem.pageById(
                'mutual_funds',
                name: 'Mutual funds',
              ),
            ),
          ),
        );
        // The sheet scrolls, around the view.
        final kindScrollable = find.byType(Scrollable).first;
        await scrollRoundTrips(1, kindScrollable);
        report['kind_page_300_entries'] = await measure(
          'v3_kind_page_300_entries',
          () => scrollRoundTrips(3, kindScrollable),
        );

        // 4. Add a saving sheet.
        await open(
          const Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: V3SavingSheet(),
            ),
          ),
        );
        report['add_saving_sheet'] = await measure(
          'v3_add_saving_sheet',
          () async {
            for (final tab in <ValueKey<String>>[
              V3SavingTabSwitch.sipSegmentKey,
              V3SavingTabSwitch.oneTimeSegmentKey,
            ]) {
              await tester.tap(find.byKey(tab));
              await tester.pumpAndSettle();
              var typed = '';
              for (final ch in '25000'.split('')) {
                typed += ch;
                await tester.enterText(
                  find.byKey(V3SavingSheet.amountInputKey),
                  typed,
                );
                await tester.pumpAndSettle();
              }
              for (final k in <String>['mutual_funds', 'gold', 'ppf']) {
                final chip = find.byKey(V3SavingSheet.kindChipKey(k));
                await tester.ensureVisible(chip);
                await tester.tap(chip);
                await tester.pumpAndSettle();
              }
            }
          },
        );
      });

      (binding.reportData ??=
              <String, dynamic>{})['v3_phase6_profile_timings'] =
          report;
      // ignore: avoid_print
      print('V3_PHASE6_PROFILE_TIMINGS:${jsonEncode(report)}');

      for (final key in <String>[
        'savings_goals_tab',
        'savings_portfolio_tab',
        'savings_tab_switch',
        'kind_page_300_entries',
        'add_saving_sheet',
      ]) {
        final summary = report[key] as Map<String, dynamic>;
        expect(summary['frames'] as int, greaterThan(10), reason: key);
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
