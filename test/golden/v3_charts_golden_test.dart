import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/charts/v3_charts.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

Future<void> _pumpChartLightMatrix(
  WidgetTester tester,
  String name,
  Widget Function() buildChart, {
  required double height,
}) async {
  await loadCoveFonts();
  const widths = <(String, double)>[
    ('320dp', 320),
    ('411dp', 411),
    ('840dp', 840),
  ];

  await withClock(kDefaultGoldenClock, () async {
    for (final (tag, w) in widths) {
      final size = Size(w, height);
      final originalOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exceptionAsString().contains('A RenderFlex overflowed by')) {
          fail(
            'Layout overflow in $name.$tag.light: ${details.exceptionAsString()}',
          );
        }
        originalOnError?.call(details);
      };

      try {
        tester.view
          ..physicalSize = size * 2
          ..devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.0),
            ),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: Material(
                type: MaterialType.transparency,
                child: ColoredBox(
                  color: V3Colors.bg,
                  child: Padding(
                    padding: const EdgeInsets.all(V3Space.pageMargin),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: CoveMaxWidth(
                        child: buildChart(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/$name.$tag.light.png'),
        );
      } finally {
        FlutterError.onError = originalOnError;
      }
    }
  });
}

List<V3TimeSlotKind> _fixtureDaySlots() {
  // 68 15-minute slots from 6 AM to 11 PM (17 hours * 4).
  return List<V3TimeSlotKind>.generate(68, (i) {
    final hour = 6.0 + i * 0.25;
    if ((hour >= 11.0 && hour < 12.0) ||
        (hour >= 13.0 && hour < 14.0) ||
        (hour >= 16.0 && hour < 17.0) ||
        (hour >= 19.0 && hour < 19.5)) {
      return V3TimeSlotKind.plan;
    }
    if ((hour >= 6.0 && hour < 8.5) ||
        (hour >= 18.0 && hour < 19.0) ||
        (hour >= 20.0 && hour < 21.5) ||
        (hour >= 22.0 && hour <= 23.0)) {
      return V3TimeSlotKind.routine;
    }
    if ((hour >= 19.5 && hour < 20.0) || (hour >= 21.5 && hour < 22.0)) {
      return V3TimeSlotKind.freeTogether;
    }
    return V3TimeSlotKind.quiet;
  });
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets('1. V3TickBar at 320, 411, 840 (light)', (tester) async {
    await _pumpChartLightMatrix(
      tester,
      'v3_chart_tick_bar',
      height: 220,
      () => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3WidgetCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const V3TickBar(
                  count: 34,
                  filledShare: 38420 / 50000,
                  color: V3Colors.ink,
                  height: V3Size.spentTrackHeight,
                  trackColor: V3Colors.mist,
                  trackPadding: EdgeInsets.symmetric(horizontal: V3Space.sm),
                  expand: true,
                ),
                const SizedBox(height: V3Space.gridGap),
                const V3TickBar(
                  count: 71,
                  filledShare: 14 / 48,
                  color: V3Colors.good,
                  height: V3Size.linkArrow,
                  expand: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  });

  testWidgets('2. V3SplitBars at 320, 411, 840 (light)', (tester) async {
    await _pumpChartLightMatrix(
      tester,
      'v3_chart_split_bars',
      height: 280,
      () => const V3SplitBars(
        items: [
          V3SplitBarItem(
            label: 'Left',
            amount: 207363,
            barColor: V3Colors.burnt,
          ),
          V3SplitBarItem(
            label: 'Saved',
            amount: 19000,
            barColor: V3Colors.good,
            amountColor: V3Colors.goodTextOnBg,
          ),
          V3SplitBarItem(
            label: 'Spends',
            amount: 38420,
            barColor: V3Colors.ink,
          ),
          V3SplitBarItem(
            label: 'Loans',
            amount: 139310,
            barColor: V3Colors.midMark,
            amountColor: V3Colors.graphite,
          ),
          V3SplitBarItem(
            label: 'Bills',
            amount: 145907,
            barColor: V3Colors.billsFillMark,
            amountColor: V3Colors.billsText,
          ),
        ],
      ),
    );
  });

  testWidgets('3. V3ArcGauge at 320, 411, 840 (light)', (tester) async {
    await _pumpChartLightMatrix(
      tester,
      'v3_chart_arc_gauge',
      height: 210,
      () => const V3WidgetCard(
        variant: V3CardVariant.mist,
        child: V3ArcGauge(
          progress: 27500 / 40000,
          nextShare: 31500 / 40000,
          centerSemanticValue: '₹27,500',
          center: CoveAmount(
            amount: 27500,
            style: V3Text.monoWidget,
            color: V3Colors.ink,
          ),
          leftLabel: 'Goal',
          leftValue: '₹40,000',
          rightLabel: 'By when',
          rightValue: 'Jan 2027',
        ),
      ),
    );
  });

  testWidgets('4. V3TimeStrip at 320, 411, 840 (light)', (tester) async {
    await _pumpChartLightMatrix(
      tester,
      'v3_chart_time_strip',
      height: 150,
      () => const V3WidgetCard(
        child: V3TimeStrip(pinHour: 19.0),
      ),
    );
  });

  testWidgets('5. V3DayRing states at 320, 411, 840 (light)', (tester) async {
    await _pumpChartLightMatrix(
      tester,
      'v3_chart_day_ring',
      height: 180,
      () => const V3WidgetCard(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Flexible(
              child: V3DayRing(
                remainingShare: 0.31,
                isDone: false,
                isUrgent: false,
              ),
            ),
            Flexible(
              child: V3DayRing(
                remainingShare: 0.11,
                isDone: false,
                isUrgent: true,
              ),
            ),
            Flexible(
              child: V3DayRing(
                remainingShare: 0.31,
                isDone: true,
                doneTone: V3DayRingDoneTone.burnt,
              ),
            ),
          ],
        ),
      ),
    );
  });

  testWidgets('6. V3WeekDots at 320, 411, 840 (light)', (tester) async {
    await _pumpChartLightMatrix(
      tester,
      'v3_chart_week_dots',
      height: 130,
      () => const V3WidgetCard(
        child: V3WeekDots(
          states: [
            V3WeekDotState.ticked,
            V3WeekDotState.ticked,
            V3WeekDotState.today,
            V3WeekDotState.empty,
            V3WeekDotState.empty,
            V3WeekDotState.empty,
            V3WeekDotState.empty,
          ],
        ),
      ),
    );
  });

  testWidgets('7. V3Candles at 320, 411, 840 (light)', (tester) async {
    await _pumpChartLightMatrix(
      tester,
      'v3_chart_candles',
      height: 190,
      () => const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          V3WidgetCard(
            variant: V3CardVariant.burnt,
            child: V3Candles.onBurnt(
              counts: [48, 44, 40, 34, 28, 22, 16, 11, 8, 5, 3, 1],
              paidCount: 3,
              solidCount: 1,
            ),
          ),
          SizedBox(height: V3Space.gridGap),
          V3WidgetCard(
            child: V3Candles(
              counts: [48, 44, 40, 34, 28, 22, 16, 11, 8, 5, 3, 1],
              paidCount: 3,
              solidCount: 2,
            ),
          ),
        ],
      ),
    );
  });

  testWidgets('8. V3FreeStrip at 320, 411, 840 (light)', (tester) async {
    await _pumpChartLightMatrix(
      tester,
      'v3_chart_free_strip',
      height: 195,
      () => V3WidgetCard(
        child: V3FreeStrip(
          slots: _fixtureDaySlots(),
          nowIndex: 50, // 6:30 PM
          showLegend: true,
        ),
      ),
    );
  });

  testWidgets('9. V3GrowthBars at 320, 411, 840 (light)', (tester) async {
    await _pumpChartLightMatrix(
      tester,
      'v3_chart_growth_bars',
      height: 270,
      () => const V3WidgetCard(
        child: V3GrowthBars(
          pastPutIn: [
            392000,
            411000,
            430000,
            449000,
            468000,
            487000,
            506000,
            525000,
            544000,
            563000,
            582000,
            601000,
          ],
          pastWorth: [
            399000,
            421000,
            439000,
            462500,
            484800,
            503500,
            528800,
            552300,
            570700,
            597300,
            622700,
            648500,
          ],
          futureWorth: [
            716000,
            786000,
            858000,
            932000,
            1008000,
            1087000,
            1168000,
            1251000,
            1337000,
            1426000,
            1517000,
            1611000,
            1708000,
            1808000,
            1911000,
            2017000,
            2030000,
          ],
          projectionSuffix: "by Dec '30",
          startLabel: "Nov '25",
          endLabel: 'At this pace',
        ),
      ),
    );
  });

  testWidgets('10. V3ArcGauge.spend states at 320, 411, 840 (light)',
      (tester) async {
    await _pumpChartLightMatrix(
      tester,
      'v3_chart_arc_gauge_spend',
      height: 360,
      () => const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          V3WidgetCard(
            padding: EdgeInsets.symmetric(vertical: V3Space.gridGap),
            child: V3ArcGauge.spend(
              daysInMonth: 31,
              currentDay: 21,
              monthShort: 'Oct',
              depletionDay: 27,
            ),
          ),
          SizedBox(height: V3Space.gridGap),
          V3WidgetCard(
            padding: EdgeInsets.symmetric(vertical: V3Space.gridGap),
            child: V3ArcGauge.spend(
              daysInMonth: 31,
              currentDay: 30,
              monthShort: 'Oct',
              depletionDay: 27,
              isOverBudget: true,
            ),
          ),
        ],
      ),
    );
  });

  testWidgets('11. V3LoansPayoffCurve at 320, 411, 840 (light)',
      (tester) async {
    // 6 past months (Apr ’26 .. Oct ’26) + 34 future months down to Aug ’29 (`0`),
    // matching `Chart v3/Loans left` (`486:10675` in `486:10496` & `charts.js` `loanSeries`).
    const values = <double>[
      3163958,
      3024648,
      2885338,
      2746028,
      2606718,
      2467408,
      2328098,
      2188788,
      2049478,
      1910168,
      1774832,
      1640796,
      1523901,
      1413206,
      1325008,
      1236810,
      1151111,
      1065412,
      979713,
      894014,
      808315,
      729486,
      653657,
      577828,
      514349,
      450870,
      402402,
      353934,
      305466,
      256998,
      208530,
      176042,
      143554,
      126406,
      100804,
      75603,
      50402,
      25201,
      0,
    ];
    await _pumpChartLightMatrix(
      tester,
      'v3_chart_loans_payoff_curve',
      height: 268,
      () => const V3WidgetCard(
        padding: EdgeInsets.all(V3Space.pageMargin),
        child: V3LoansPayoffCurve(
          values: values,
          todayIndex: 6,
          startLabel: 'Apr ’26',
          endLabel: 'Loan-free · Aug ’29',
        ),
      ),
    );
  });
}
