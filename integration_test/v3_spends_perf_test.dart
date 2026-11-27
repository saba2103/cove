// Profile-mode FrameTiming benchmark for V3.2l item 4 (following the exact
// V3.1g-fix benchmark methodology in integration_test/v3_home_perf_test.dart):
//   1. Spends page with 400 spends (Categories / Daily / All tab switches +
//      budget card scroll),
//   2. All tab lazy SliverList scroll across 400 spends (3 full round-trips),
//   3. Add sheet open time (+ picker slide-up -> Spend Step 1 -> close, 5 cycles).
//
// Run on a connected Android device in profile mode:
//   flutter drive --no-dds \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/v3_spends_perf_test.dart \
//     --profile -d <device_id>
import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:integration_test/integration_test.dart';

V3SpendFixture _build400SpendsFixture() {
  final base = V3SpendFixtures.today();
  final now = DateTime(2026, 10, 30, 20, 0);
  const categories = <String>[
    'Groceries',
    'Eating out',
    'Fuel',
    'Home',
    'Pets',
    'Health',
    'Travel',
    'Gifts',
  ];
  const methods = <String>['upi', 'card', 'cash', 'bank_transfer'];

  final expenses = List<LocalExpense>.generate(400, (idx) {
    final day = ((idx * 30) ~/ 400) + 1;
    final dt = DateTime(2026, 10, day, 8 + (idx % 12), (idx * 7) % 60);
    return LocalExpense(
      id: 'perf400_exp_$idx',
      homeId: V3SpendFixture.homeId,
      title: 'Household spend #${idx + 1}',
      amount: 120.0 + ((idx % 25) * 55.0),
      currency: 'INR',
      paidBy: idx.isEven
          ? V3SpendFixture.viewerUserId
          : V3SpendFixture.partnerUserId,
      splitRatio: 0.5,
      expenseDate: dt,
      category: categories[idx % categories.length],
      paymentMethod: methods[idx % methods.length],
      isTransfer: false,
      createdAt: dt,
    );
  });

  return V3SpendFixture(
    scenario: V3SpendScenario.overBudget,
    now: now,
    activeMonth: '2026-10',
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: base.budgetRows,
    expenses: expenses,
    subscriptions: base.subscriptions,
  );
}

class _MeasuredFrame {
  final int index;
  final int phaseIndex;
  final String phase;
  final String detail;
  final double scrollOffsetPx;
  final int frameNumber;
  final double buildMs;
  final double rasterMs;
  final double totalMs;

  const _MeasuredFrame({
    required this.index,
    required this.phaseIndex,
    required this.phase,
    required this.detail,
    required this.scrollOffsetPx,
    required this.frameNumber,
    required this.buildMs,
    required this.rasterMs,
    required this.totalMs,
  });

  bool get isOver16Ms => buildMs > 16.0 || rasterMs > 16.0 || totalMs > 16.0;
  bool get isOver16_7Ms => totalMs > 16.7;
  bool get isOver8_3Ms => totalMs > 8.3;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'index': index,
        'phase_index': phaseIndex,
        'phase': phase,
        'detail': detail,
        'scroll_offset_px': double.parse(scrollOffsetPx.toStringAsFixed(1)),
        'frame_number': frameNumber,
        'build_ms': double.parse(buildMs.toStringAsFixed(2)),
        'raster_ms': double.parse(rasterMs.toStringAsFixed(2)),
        'total_ms': double.parse(totalMs.toStringAsFixed(2)),
      };
}

double _percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0.0;
  final idx = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
  return double.parse(sorted[idx].toStringAsFixed(2));
}

Map<String, dynamic> _summarizeFrames(List<_MeasuredFrame> frames) {
  if (frames.isEmpty) {
    return <String, dynamic>{
      'frames': 0,
      'build_p50_ms': 0.0,
      'build_p90_ms': 0.0,
      'build_p99_ms': 0.0,
      'build_worst_ms': 0.0,
      'raster_p50_ms': 0.0,
      'raster_p90_ms': 0.0,
      'raster_p99_ms': 0.0,
      'raster_worst_ms': 0.0,
      'total_p50_ms': 0.0,
      'total_p90_ms': 0.0,
      'total_p99_ms': 0.0,
      'total_worst_ms': 0.0,
      'over_16_7ms_count': 0,
      'over_16_7ms_pct': 0.0,
      'over_8_3ms_count': 0,
      'over_8_3ms_pct': 0.0,
      'frames_over_16ms': const <Map<String, dynamic>>[],
    };
  }
  final buildMs = frames.map((f) => f.buildMs).toList()..sort();
  final rasterMs = frames.map((f) => f.rasterMs).toList()..sort();
  final totalMs = frames.map((f) => f.totalMs).toList()..sort();

  final over16_7Count = frames.where((f) => f.isOver16_7Ms).length;
  final over8_3Count = frames.where((f) => f.isOver8_3Ms).length;
  final over16List = frames
      .where((f) => f.isOver16Ms)
      .map((f) => f.toJson())
      .toList(growable: false);

  return <String, dynamic>{
    'frames': frames.length,
    'build_p50_ms': _percentile(buildMs, 0.50),
    'build_p90_ms': _percentile(buildMs, 0.90),
    'build_p99_ms': _percentile(buildMs, 0.99),
    'build_worst_ms': double.parse(buildMs.last.toStringAsFixed(2)),
    'raster_p50_ms': _percentile(rasterMs, 0.50),
    'raster_p90_ms': _percentile(rasterMs, 0.90),
    'raster_p99_ms': _percentile(rasterMs, 0.99),
    'raster_worst_ms': double.parse(rasterMs.last.toStringAsFixed(2)),
    'total_p50_ms': _percentile(totalMs, 0.50),
    'total_p90_ms': _percentile(totalMs, 0.90),
    'total_p99_ms': _percentile(totalMs, 0.99),
    'total_worst_ms': double.parse(totalMs.last.toStringAsFixed(2)),
    'over_16_7ms_count': over16_7Count,
    'over_16_7ms_pct': double.parse(
      (over16_7Count * 100.0 / frames.length).toStringAsFixed(2),
    ),
    'over_8_3ms_count': over8_3Count,
    'over_8_3ms_pct': double.parse(
      (over8_3Count * 100.0 / frames.length).toStringAsFixed(2),
    ),
    'frames_over_16ms': over16List,
  };
}

void _printPhaseSummary(String label, Map<String, dynamic> summary) {
  // ignore: avoid_print
  print(
    'V3_SPENDS_PERF [$label] frames=${summary['frames']} | '
    'build p50=${summary['build_p50_ms']}ms p90=${summary['build_p90_ms']}ms '
    'p99=${summary['build_p99_ms']}ms worst=${summary['build_worst_ms']}ms | '
    'raster p50=${summary['raster_p50_ms']}ms p90=${summary['raster_p90_ms']}ms '
    'p99=${summary['raster_p99_ms']}ms worst=${summary['raster_worst_ms']}ms | '
    'total p50=${summary['total_p50_ms']}ms p90=${summary['total_p90_ms']}ms '
    'p99=${summary['total_p99_ms']}ms worst=${summary['total_worst_ms']}ms | '
    '>16.7ms=${summary['over_16_7ms_count']} (${summary['over_16_7ms_pct']}%) | '
    '>8.3ms=${summary['over_8_3ms_count']} (${summary['over_8_3ms_pct']}%)',
  );
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'V3.2l profile FrameTiming benchmark: Spends 400 spends, All tab scroll & Add sheet open (p99 < 16ms, >16.7ms < 1%)',
    (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      await V3Icons.precacheAll();
      final fixture = _build400SpendsFixture();

      await withClock(Clock.fixed(fixture.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: fixture.providerOverrides(),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: CoveTheme.lightTheme,
              home: Center(
                child: SizedBox(
                  width: 411,
                  height: 760,
                  child: V3Shell(
                    selected: V3NavPlace.money,
                    onSelect: (_) {},
                    onAdd: () {},
                    onAddWithContext: (ctx) {
                      V3AddFlow.show(ctx);
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        ScrollPosition spendsScrollPos() => tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byKey(V3SpendsPage.pageKey),
                matching: find.byType(Scrollable),
              ),
            )
            .position;

        // Warm-up pass (discarded): switch all three Spends tabs, scroll the
        // 400-spend All tab once, and open + close Add a spend once.
        final warmupFrames = <_MeasuredFrame>[];
        void onWarmupTimings(List<FrameTiming> list) {
          for (final t in list) {
            warmupFrames.add(
              _MeasuredFrame(
                index: warmupFrames.length,
                phaseIndex: warmupFrames.length,
                phase: 'warmup',
                detail: 'warmup',
                scrollOffsetPx: spendsScrollPos().pixels,
                frameNumber: t.frameNumber,
                buildMs: t.buildDuration.inMicroseconds / 1000.0,
                rasterMs: t.rasterDuration.inMicroseconds / 1000.0,
                totalMs: t.totalSpan.inMicroseconds / 1000.0,
              ),
            );
          }
        }

        SchedulerBinding.instance.addTimingsCallback(onWarmupTimings);
        try {
          for (final tab in <V3SpendsTab>[
            V3SpendsTab.daily,
            V3SpendsTab.all,
          ]) {
            await tester.tap(find.byKey(V3SpendsPage.tabChipKey(tab)));
            await tester.pumpAndSettle();
          }
          final pos = spendsScrollPos();
          unawaited(
            pos.animateTo(
              3200.0.clamp(0.0, pos.maxScrollExtent),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeInOut,
            ),
          );
          await tester.pumpAndSettle();
          unawaited(
            pos.animateTo(
              0.0,
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeInOut,
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(V3SpendsPage.tabChipKey(V3SpendsTab.categories)),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.bySemanticsLabel('Add'));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3AddType.spend.tileKey));
          await tester.pumpAndSettle();
          Navigator.of(
            tester.element(find.byKey(V3AddSpendStep1Sheet.sheetKey)),
          ).pop();
          await tester.pumpAndSettle();

          await Future<void>.delayed(const Duration(milliseconds: 350));
        } finally {
          SchedulerBinding.instance.removeTimingsCallback(onWarmupTimings);
        }

        final warmupSummary = _summarizeFrames(warmupFrames);
        warmupFrames.clear();

        final allMeasured = <_MeasuredFrame>[];
        final pageFrames = <_MeasuredFrame>[];
        final allScrollFrames = <_MeasuredFrame>[];
        final addOpenFrames = <_MeasuredFrame>[];
        var currentPhase = 'spends_400_page';
        var currentDetail = 'idle';

        List<_MeasuredFrame> bucketFor(String phase) {
          switch (phase) {
            case 'spends_400_page':
              return pageFrames;
            case 'spends_400_all_scroll':
              return allScrollFrames;
            default:
              return addOpenFrames;
          }
        }

        void onMeasuredTimings(List<FrameTiming> list) {
          final bucket = bucketFor(currentPhase);
          for (final t in list) {
            final sample = _MeasuredFrame(
              index: allMeasured.length,
              phaseIndex: bucket.length,
              phase: currentPhase,
              detail: currentDetail,
              scrollOffsetPx: spendsScrollPos().pixels,
              frameNumber: t.frameNumber,
              buildMs: t.buildDuration.inMicroseconds / 1000.0,
              rasterMs: t.rasterDuration.inMicroseconds / 1000.0,
              totalMs: t.totalSpan.inMicroseconds / 1000.0,
            );
            allMeasured.add(sample);
            bucket.add(sample);
          }
        }

        // 1. Spends page with 400 spends (Categories / Daily / All switches + scroll).
        currentPhase = 'spends_400_page';
        await binding.traceAction(() async {
          SchedulerBinding.instance.addTimingsCallback(onMeasuredTimings);
          try {
            for (var cycle = 1; cycle <= 3; cycle++) {
              for (final tab in <V3SpendsTab>[
                V3SpendsTab.daily,
                V3SpendsTab.all,
                V3SpendsTab.categories,
              ]) {
                currentDetail = 'cycle_${cycle}_${tab.name}';
                await tester.tap(find.byKey(V3SpendsPage.tabChipKey(tab)));
                await tester.pumpAndSettle();
              }
            }
            await Future<void>.delayed(const Duration(milliseconds: 100));
          } finally {
            SchedulerBinding.instance.removeTimingsCallback(onMeasuredTimings);
          }
        }, reportKey: 'v3_spends_400_page');

        // 2. All tab scroll across 400 spends (3 round-trips).
        await tester.tap(find.byKey(V3SpendsPage.tabChipKey(V3SpendsTab.all)));
        await tester.pumpAndSettle();
        final allPos = spendsScrollPos();
        final targetExtent = allPos.maxScrollExtent.clamp(0.0, 12000.0);

        currentPhase = 'spends_400_all_scroll';
        await binding.traceAction(() async {
          SchedulerBinding.instance.addTimingsCallback(onMeasuredTimings);
          try {
            for (var pass = 1; pass <= 3; pass++) {
              currentDetail = 'all_scroll_${pass}_down';
              unawaited(
                allPos.animateTo(
                  targetExtent,
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeInOut,
                ),
              );
              await tester.pumpAndSettle();

              currentDetail = 'all_scroll_${pass}_up';
              unawaited(
                allPos.animateTo(
                  0.0,
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeInOut,
                ),
              );
              await tester.pumpAndSettle();
            }
            await Future<void>.delayed(const Duration(milliseconds: 100));
          } finally {
            SchedulerBinding.instance.removeTimingsCallback(onMeasuredTimings);
          }
        }, reportKey: 'v3_spends_400_all_scroll');

        // 3. Add sheet open time (5 open -> Spend Step 1 -> close cycles).
        currentPhase = 'add_sheet_open';
        await binding.traceAction(() async {
          SchedulerBinding.instance.addTimingsCallback(onMeasuredTimings);
          try {
            for (var cycle = 1; cycle <= 5; cycle++) {
              currentDetail = 'add_open_$cycle';
              await tester.tap(find.bySemanticsLabel('Add'));
              await tester.pumpAndSettle();

              currentDetail = 'add_spend_step1_$cycle';
              await tester.tap(find.byKey(V3AddType.spend.tileKey));
              await tester.pumpAndSettle();

              currentDetail = 'add_close_$cycle';
              Navigator.of(
                tester.element(find.byKey(V3AddSpendStep1Sheet.sheetKey)),
              ).pop();
              await tester.pumpAndSettle();
            }
            await Future<void>.delayed(const Duration(milliseconds: 100));
          } finally {
            SchedulerBinding.instance.removeTimingsCallback(onMeasuredTimings);
          }
        }, reportKey: 'v3_add_sheet_open');

        final pageSummary = _summarizeFrames(pageFrames);
        final allScrollSummary = _summarizeFrames(allScrollFrames);
        final addOpenSummary = _summarizeFrames(addOpenFrames);
        final combinedSummary = _summarizeFrames(allMeasured);

        final report = <String, dynamic>{
          'spends_count': 400,
          'all_max_scroll_extent_px':
              double.parse(allPos.maxScrollExtent.toStringAsFixed(1)),
          'warmup_discarded': warmupSummary,
          'spends_400_page': pageSummary,
          'spends_400_all_scroll': allScrollSummary,
          'add_sheet_open': addOpenSummary,
          'combined': combinedSummary,
        };
        (binding.reportData ??= <String, dynamic>{})[
          'v3_spends_profile_timings'
        ] = report;

        _printPhaseSummary('warmup_discarded', warmupSummary);
        _printPhaseSummary('spends_400_page', pageSummary);
        _printPhaseSummary('spends_400_all_scroll', allScrollSummary);
        _printPhaseSummary('add_sheet_open', addOpenSummary);
        _printPhaseSummary('combined', combinedSummary);
        // ignore: avoid_print
        print('V3_SPENDS_PROFILE_TIMINGS:${jsonEncode(report)}');

        for (final entry in <String, Map<String, dynamic>>{
          'spends_400_page': pageSummary,
          'spends_400_all_scroll': allScrollSummary,
          'add_sheet_open': addOpenSummary,
        }.entries) {
          expect(entry.value['frames'] as int, greaterThan(15));
          expect(
            entry.value['total_p99_ms'] as double,
            lessThan(16.0),
            reason: '${entry.key} p99 total must stay under 16ms after warm-up',
          );
          expect(
            entry.value['over_16_7ms_pct'] as double,
            lessThan(1.0),
            reason: '${entry.key} frames over 16.7ms must stay under 1%',
          );
        }
      });
    },
  );
}
