// Profile-mode FrameTiming benchmark for V3.3i item 5 (following the exact
// V3.1g-fix benchmark methodology in integration_test/v3_home_perf_test.dart):
//   1. Money page with 400 spends and 24 months of income (3 scroll round-trips
//      + month switches),
//   2. Monthly report sheet open time with 12 months of history (5 open ->
//      scroll -> close cycles),
//   3. Income page with 24 months of income (open from Money + 3 scroll
//      round-trips).
//
// IMPORTANT: Run ONLY on a dedicated test device or emulator (or pass
// `--keep-app-running` AFTER taking "Back Up Now"), because Flutter's
// `FlutterDriverService.stop()` uninstalls the target package on exit when
// `--keep-app-running` is omitted:
//   flutter drive --no-dds --keep-app-running \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/v3_phase3_perf_test.dart \
//     --profile -d <test_device_or_emulator_id>
import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:integration_test/integration_test.dart';

V3MoneyFixture _buildPhase3ProfileFixture() {
  final base = V3MoneyFixtures.today();
  final now = DateTime(2026, 10, 28, 19, 30);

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
  const merchants = <String>[
    "Namdhari's, produce",
    'Blinkit, groceries',
    'Toit dinner',
    'Shell petrol',
    'Apollo pharmacy',
    'Airport cab',
    'Bookshop gift',
    'Vet clinic',
  ];
  const methods = <String>['upi', 'card', 'cash', 'bank_transfer'];

  final expenses = <LocalExpense>[];
  for (var idx = 0; idx < 400; idx++) {
    final int monthsBack = idx < 160 ? 0 : ((idx - 160) % 11) + 1;
    final monthStart = DateTime(2026, 10 - monthsBack, 1);
    final day = ((idx * 13) % 27) + 1;
    final dt = DateTime(
      monthStart.year,
      monthStart.month,
      day,
      8 + (idx % 12),
      (idx * 7) % 60,
    );
    expenses.add(
      LocalExpense(
        id: 'prof_p3_exp_$idx',
        homeId: V3MoneyFixture.homeId,
        title: merchants[idx % merchants.length],
        amount: 180.0 + ((idx % 20) * 95.0),
        currency: 'INR',
        paidBy: idx.isEven
            ? V3MoneyFixture.viewerUserId
            : V3MoneyFixture.partnerUserId,
        splitRatio: 0.5,
        expenseDate: dt,
        category: categories[idx % categories.length],
        paymentMethod: methods[idx % methods.length],
        isTransfer: false,
        createdAt: dt,
      ),
    );
  }

  final catJson = encodeBudgetCategoryMap(
    V3SpendFixtures.defaultOctoberCategoryBudgets,
  );
  final budgetRows = <LocalBudgetMonth>[
    for (var m = 0; m < 12; m++)
      () {
        final d = DateTime.utc(2026, 10 - m, 1);
        return LocalBudgetMonth(
          homeId: V3MoneyFixture.homeId,
          month: formatBudgetMonthKey(d),
          total: 50000.0 + (m.isEven ? 0.0 : 2000.0),
          categoryJson: catJson,
          updatedAt: d,
          updatedBy: V3MoneyFixture.viewerUserId,
        );
      }(),
  ];

  final createdBase = DateTime.utc(2024, 11, 1, 9, 0);
  final incomes = <LocalIncome>[
    LocalIncome(
      id: 'prof_sal_you',
      homeId: V3MoneyFixture.homeId,
      name: 'Salary',
      kind: 'monthly',
      category: 'Salary',
      source: 'Studio Nine',
      whoUserId: V3MoneyFixture.viewerUserId,
      dayOfMonth: 1,
      markedHow: 'auto',
      startsOn: '2024-11-01',
      visibility: 'amount',
      createdAt: createdBase,
      createdBy: V3MoneyFixture.viewerUserId,
      updatedAt: createdBase,
      updatedBy: V3MoneyFixture.viewerUserId,
    ),
    LocalIncome(
      id: 'prof_sal_ancy',
      homeId: V3MoneyFixture.homeId,
      name: 'Salary',
      kind: 'monthly',
      category: 'Salary',
      source: 'Ancy Studio',
      whoUserId: V3MoneyFixture.partnerUserId,
      dayOfMonth: 1,
      markedHow: 'auto',
      startsOn: '2024-11-01',
      visibility: 'amount',
      createdAt: createdBase,
      createdBy: V3MoneyFixture.partnerUserId,
      updatedAt: createdBase,
      updatedBy: V3MoneyFixture.partnerUserId,
    ),
  ];

  final amounts = <LocalIncomeAmount>[
    LocalIncomeAmount(
      incomeId: 'prof_sal_you',
      effectiveFrom: '2024-11-01',
      amount: 280000.0,
      updatedAt: createdBase,
      updatedBy: V3MoneyFixture.viewerUserId,
    ),
    LocalIncomeAmount(
      incomeId: 'prof_sal_you',
      effectiveFrom: '2026-06-01',
      amount: 320000.0,
      updatedAt: DateTime.utc(2026, 6, 1),
      updatedBy: V3MoneyFixture.viewerUserId,
    ),
    LocalIncomeAmount(
      incomeId: 'prof_sal_ancy',
      effectiveFrom: '2024-11-01',
      amount: 190000.0,
      updatedAt: createdBase,
      updatedBy: V3MoneyFixture.partnerUserId,
    ),
  ];

  final receipts = <LocalIncomeReceipt>[];
  for (var m = 0; m < 24; m++) {
    final monthDate = DateTime.utc(2026, 10 - m, 1);
    final monthKey = formatIncomeMonthKey(monthDate);
    final oneTimeDate = DateTime.utc(monthDate.year, monthDate.month, 18);
    final oneTimeDateKey = formatIncomeDateKey(oneTimeDate);
    final otId = 'prof_ot_$m';

    incomes.add(
      LocalIncome(
        id: otId,
        homeId: V3MoneyFixture.homeId,
        name: 'Brand workshop',
        kind: 'one_time',
        category: 'Freelance',
        source: 'Ria’s café',
        whoUserId: V3MoneyFixture.viewerUserId,
        markedHow: 'auto',
        receivedOn: oneTimeDateKey,
        visibility: 'amount',
        createdAt: oneTimeDate,
        createdBy: V3MoneyFixture.viewerUserId,
        updatedAt: oneTimeDate,
        updatedBy: V3MoneyFixture.viewerUserId,
      ),
    );
    amounts.add(
      LocalIncomeAmount(
        incomeId: otId,
        effectiveFrom: oneTimeDateKey,
        amount: 30000.0,
        updatedAt: oneTimeDate,
        updatedBy: V3MoneyFixture.viewerUserId,
      ),
    );
    receipts.add(
      LocalIncomeReceipt(
        incomeId: 'prof_sal_you',
        month: monthKey,
        state: 'landed',
        landedOn: '$monthKey-01',
        amount: m < 5 ? 320000.0 : 280000.0,
        markedBy: V3MoneyFixture.viewerUserId,
        updatedAt: monthDate,
      ),
    );
    receipts.add(
      LocalIncomeReceipt(
        incomeId: 'prof_sal_ancy',
        month: monthKey,
        state: 'landed',
        landedOn: '$monthKey-01',
        amount: 190000.0,
        markedBy: V3MoneyFixture.partnerUserId,
        updatedAt: monthDate,
      ),
    );
  }

  return V3MoneyFixture(
    scenario: V3MoneyScenario.today,
    now: now,
    activeMonth: '2026-10',
    home: base.home.copyWith(createdAt: DateTime(2024, 11, 1)),
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: true,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: budgetRows,
    expenses: expenses,
    subscriptions: base.subscriptions,
    incomes: incomes,
    incomeAmounts: amounts,
    incomeReceipts: receipts,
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
    'V3_PHASE3_PERF [$label] frames=${summary['frames']} | '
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
    'V3.3i profile FrameTiming benchmark: Money (400 spends, 24m income), Report sheet open (12m history) & Income page (p99 < 16ms, >16.7ms < 1%)',
    (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      await V3Icons.precacheAll();
      final fixture = _buildPhase3ProfileFixture();

      await withClock(Clock.fixed(fixture.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: fixture.providerOverrides(
              loansSource: HistoricalFixtureLoansSource.standard2026(),
            ),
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
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        ScrollPosition moneyPos() => tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byKey(V3MoneyPage.pageKey),
                matching: find.byType(Scrollable),
              ),
            )
            .position;

        // Warm-up pass (discarded).
        final warmupFrames = <_MeasuredFrame>[];
        void onWarmupTimings(List<FrameTiming> list) {
          for (final t in list) {
            warmupFrames.add(
              _MeasuredFrame(
                index: warmupFrames.length,
                phaseIndex: warmupFrames.length,
                phase: 'warmup',
                detail: 'warmup',
                scrollOffsetPx: 0.0,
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
          final pos = moneyPos();
          unawaited(
            pos.animateTo(
              pos.maxScrollExtent,
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeInOut,
            ),
          );
          await tester.pumpAndSettle();
          unawaited(
            pos.animateTo(
              0.0,
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeInOut,
            ),
          );
          await tester.pumpAndSettle();

          final hostCtx = tester.element(find.byKey(V3MoneyPage.pageKey));
          unawaited(
            V3MonthReportSheet.show(
              context: hostCtx,
              month: '2026-09',
              recordDismissAsLater: false,
            ),
          );
          await tester.pumpAndSettle();
          Navigator.of(
            tester.element(find.byKey(V3MonthReportSheet.sheetKey)),
          ).pop();
          await tester.pumpAndSettle();

          await tester.tap(find.text('INCOME'));
          await tester.pumpAndSettle();
          Navigator.of(
            tester.element(find.byKey(V3IncomePage.pageKey)),
          ).pop();
          await tester.pumpAndSettle();

          await Future<void>.delayed(const Duration(milliseconds: 350));
        } finally {
          SchedulerBinding.instance.removeTimingsCallback(onWarmupTimings);
        }

        final warmupSummary = _summarizeFrames(warmupFrames);
        warmupFrames.clear();

        final allMeasured = <_MeasuredFrame>[];
        final moneyFrames = <_MeasuredFrame>[];
        final reportOpenFrames = <_MeasuredFrame>[];
        final incomeFrames = <_MeasuredFrame>[];
        var currentPhase = 'money_400spends_24m';
        var currentDetail = 'idle';

        List<_MeasuredFrame> bucketFor(String phase) {
          switch (phase) {
            case 'money_400spends_24m':
              return moneyFrames;
            case 'report_open_12m':
              return reportOpenFrames;
            default:
              return incomeFrames;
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
              scrollOffsetPx: 0.0,
              frameNumber: t.frameNumber,
              buildMs: t.buildDuration.inMicroseconds / 1000.0,
              rasterMs: t.rasterDuration.inMicroseconds / 1000.0,
              totalMs: t.totalSpan.inMicroseconds / 1000.0,
            );
            allMeasured.add(sample);
            bucket.add(sample);
          }
        }

        // 1. Money page with 400 spends & 24 months of income (3 scroll round-trips).
        currentPhase = 'money_400spends_24m';
        await binding.traceAction(() async {
          SchedulerBinding.instance.addTimingsCallback(onMeasuredTimings);
          try {
            final pos = moneyPos();
            for (var pass = 1; pass <= 3; pass++) {
              currentDetail = 'money_scroll_${pass}_down';
              unawaited(
                pos.animateTo(
                  pos.maxScrollExtent,
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeInOut,
                ),
              );
              await tester.pumpAndSettle();

              currentDetail = 'money_scroll_${pass}_up';
              unawaited(
                pos.animateTo(
                  0.0,
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeInOut,
                ),
              );
              await tester.pumpAndSettle();
            }
            await Future<void>.delayed(const Duration(milliseconds: 100));
          } finally {
            SchedulerBinding.instance.removeTimingsCallback(onMeasuredTimings);
          }
        }, reportKey: 'v3_money_400spends_24m');

        // 2. Report sheet open time with 12 months of history (5 open -> scroll -> close cycles).
        currentPhase = 'report_open_12m';
        await binding.traceAction(() async {
          SchedulerBinding.instance.addTimingsCallback(onMeasuredTimings);
          try {
            const months = <String>[
              '2026-09',
              '2026-08',
              '2026-07',
              '2026-06',
              '2026-05',
            ];
            for (var i = 0; i < months.length; i++) {
              final reportScroll = ScrollController();
              currentDetail = 'report_open_${months[i]}';
              final hostCtx = tester.element(find.byKey(V3MoneyPage.pageKey));
              unawaited(
                V3MonthReportSheet.show(
                  context: hostCtx,
                  month: months[i],
                  scrollController: reportScroll,
                  recordDismissAsLater: false,
                ),
              );
              await tester.pumpAndSettle();

              currentDetail = 'report_scroll_${months[i]}';
              unawaited(
                reportScroll.animateTo(
                  reportScroll.position.maxScrollExtent,
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeInOut,
                ),
              );
              await tester.pumpAndSettle();

              currentDetail = 'report_close_${months[i]}';
              Navigator.of(
                tester.element(find.byKey(V3MonthReportSheet.sheetKey)),
              ).pop();
              await tester.pumpAndSettle();
              reportScroll.dispose();
            }
            await Future<void>.delayed(const Duration(milliseconds: 100));
          } finally {
            SchedulerBinding.instance.removeTimingsCallback(onMeasuredTimings);
          }
        }, reportKey: 'v3_report_open_12m');

        // 3. Income page with 24 months of income (open + 3 scroll round-trips).
        currentPhase = 'income_page_24m';
        await binding.traceAction(() async {
          SchedulerBinding.instance.addTimingsCallback(onMeasuredTimings);
          try {
            currentDetail = 'income_push';
            await tester.tap(find.text('INCOME'));
            await tester.pumpAndSettle();

            final iPos = tester
                .state<ScrollableState>(
                  find.descendant(
                    of: find.byKey(V3IncomePage.pageKey),
                    matching: find.byType(Scrollable),
                  ),
                )
                .position;
            for (var pass = 1; pass <= 3; pass++) {
              currentDetail = 'income_scroll_${pass}_down';
              unawaited(
                iPos.animateTo(
                  iPos.maxScrollExtent,
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeInOut,
                ),
              );
              await tester.pumpAndSettle();

              currentDetail = 'income_scroll_${pass}_up';
              unawaited(
                iPos.animateTo(
                  0.0,
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeInOut,
                ),
              );
              await tester.pumpAndSettle();
            }
            await Future<void>.delayed(const Duration(milliseconds: 100));
          } finally {
            SchedulerBinding.instance.removeTimingsCallback(onMeasuredTimings);
          }
        }, reportKey: 'v3_income_page_24m');

        final moneySummary = _summarizeFrames(moneyFrames);
        final reportSummary = _summarizeFrames(reportOpenFrames);
        final incomeSummary = _summarizeFrames(incomeFrames);
        final combinedSummary = _summarizeFrames(allMeasured);

        final report = <String, dynamic>{
          'spends_count': 400,
          'income_months': 24,
          'report_history_months': 12,
          'warmup_discarded': warmupSummary,
          'money_400spends_24m': moneySummary,
          'report_open_12m': reportSummary,
          'income_page_24m': incomeSummary,
          'combined': combinedSummary,
        };
        (binding.reportData ??= <String, dynamic>{})[
          'v3_phase3_profile_timings'
        ] = report;

        _printPhaseSummary('warmup_discarded', warmupSummary);
        _printPhaseSummary('money_400spends_24m', moneySummary);
        _printPhaseSummary('report_open_12m', reportSummary);
        _printPhaseSummary('income_page_24m', incomeSummary);
        _printPhaseSummary('combined', combinedSummary);
        // ignore: avoid_print
        print('V3_PHASE3_PROFILE_TIMINGS:${jsonEncode(report)}');

        for (final entry in <String, Map<String, dynamic>>{
          'money_400spends_24m': moneySummary,
          'report_open_12m': reportSummary,
          'income_page_24m': incomeSummary,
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
