import 'package:cove/v3/charts/v3_charts.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapChart(
  Widget child, {
  bool disableAnimations = false,
  double width = 353,
  double textScale = 1.0,
}) {
  return MediaQuery(
    data: MediaQueryData(
      size: Size(width + 40, 840),
      disableAnimations: disableAnimations,
      textScaler: TextScaler.linear(textScale),
    ),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: V3Colors.bg,
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            child: child,
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('V3ChartTween & Reduce Motion', () {
    testWidgets('animates over V3Motion.chart (150-250ms) when animations enabled',
        (tester) async {
      expect(
        V3Motion.chart.inMilliseconds,
        inInclusiveRange(150, 250),
      );

      final recorded = <double>[];
      await tester.pumpWidget(
        _wrapChart(
          V3ChartTween(
            target: 0.8,
            builder: (context, value) {
              recorded.add(value);
              return const SizedBox(width: 100, height: 10);
            },
          ),
        ),
      );

      expect(recorded.last, closeTo(0.0, 1e-4));

      await tester.pump(const Duration(milliseconds: 110));
      final midpoint = recorded.last;
      expect(midpoint, greaterThan(0.1));
      expect(midpoint, lessThan(0.8));

      await tester.pump(const Duration(milliseconds: 130));
      expect(recorded.last, closeTo(0.8, 1e-4));

      // Updating target animates smoothly from 0.8 -> 0.3.
      await tester.pumpWidget(
        _wrapChart(
          V3ChartTween(
            target: 0.3,
            builder: (context, value) {
              recorded.add(value);
              return const SizedBox(width: 100, height: 10);
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(recorded.last, lessThan(0.8));
      expect(recorded.last, greaterThan(0.3));

      await tester.pumpAndSettle();
      expect(recorded.last, closeTo(0.3, 1e-4));
    });

    testWidgets('snaps immediately with zero animation under Reduce Motion',
        (tester) async {
      final recorded = <double>[];
      await tester.pumpWidget(
        _wrapChart(
          disableAnimations: true,
          V3ChartTween(
            target: 0.75,
            builder: (context, value) {
              recorded.add(value);
              return const SizedBox(width: 100, height: 10);
            },
          ),
        ),
      );

      // Immediate target at t=0 without pumping extra frames.
      expect(recorded.last, equals(0.75));

      await tester.pumpWidget(
        _wrapChart(
          disableAnimations: true,
          V3ChartTween(
            target: 0.25,
            builder: (context, value) {
              recorded.add(value);
              return const SizedBox(width: 100, height: 10);
            },
          ),
        ),
      );
      expect(recorded.last, equals(0.25));
    });
  });

  group('Spoken Semantics & Parameters across all 9 charts', () {
    testWidgets('1. V3TickBar states percentage and tick count in words',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3TickBar(
              count: 40,
              filledShare: 0.75,
              color: V3Colors.ink,
              height: 14,
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byType(V3TickBar)).label,
          '75 percent filled, 30 of 40 ticks',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('2. V3SplitBars states each slice amount and largest-remainder %',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3SplitBars(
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
                  label: 'Others',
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
          ),
        );
        final label = tester.getSemantics(find.byType(V3SplitBars)).label;
        expect(label, contains('Where the income went:'));
        expect(label, contains('Left ₹2.07L (38%)'));
        expect(label, contains('Saved ₹19K (3%)'));
        expect(label, contains('Others ₹38.4K (7%)'));
        expect(label, contains('Loans ₹1.39L (25%)'));
        expect(label, contains('Bills ₹1.46L (27%)'));
      } finally {
        handle.dispose();
      }
    });

    testWidgets('3. V3ArcGauge states centre figure, share, and left/right labels',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3ArcGauge(
              progress: 27500 / 40000,
              nextShare: 31500 / 40000,
              centerSemanticValue: '₹27,500',
              center: CoveAmount(
                amount: 27500,
                style: V3Text.monoCard,
                color: V3Colors.ink,
              ),
              leftLabel: 'Goal',
              leftValue: '₹40,000',
              rightLabel: 'By when',
              rightValue: 'Jan 2027',
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byType(V3ArcGauge)).label,
          '₹27,500, 69 percent. Goal ₹40,000. By when Jan 2027',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('3b. V3ArcGauge.spend states Today, Runs out, Ran out, and Lasts till',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        // On pace
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3ArcGauge.spend(
              daysInMonth: 31,
              currentDay: 21,
              monthShort: 'Oct',
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byType(V3ArcGauge)).label,
          'Today is 21 Oct, on pace to last till 31 Oct',
        );

        // Heading over (486:13469)
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3ArcGauge.spend(
              daysInMonth: 31,
              currentDay: 21,
              monthShort: 'Oct',
              depletionDay: 27,
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byType(V3ArcGauge)).label,
          'Today is 21 Oct, at this pace budget runs out on 27 Oct',
        );

        // Over budget (486:14549)
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3ArcGauge.spend(
              daysInMonth: 31,
              currentDay: 30,
              monthShort: 'Oct',
              depletionDay: 27,
              isOverBudget: true,
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byType(V3ArcGauge)).label,
          'Today is 30 Oct, budget ran out on 27 Oct',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('4. V3TimeStrip states event time and window bounds',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3TimeStrip(pinHour: 19.0),
          ),
        );
        expect(
          tester.getSemantics(find.byType(V3TimeStrip)).label,
          'Plan at 7:00 PM on timeline from 6 PM to 11 PM',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
        '5. V3DayRing handles not-yet, urgent, done states, tap & >= 48dp target',
        (tester) async {
      final handle = tester.ensureSemantics();
      var tapped = false;
      try {
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            V3DayRing(
              remainingShare: 0.12,
              isDone: false,
              isUrgent: true,
              timeLeftText: '2h 10m left',
              onTap: () => tapped = true,
            ),
          ),
        );

        final finder = find.byType(V3DayRing);
        final rect = tester.getRect(finder);
        expect(rect.width, greaterThanOrEqualTo(V3Size.minTapTarget));
        expect(rect.height, greaterThanOrEqualTo(V3Size.minTapTarget));
        expect(
          tester.getSemantics(finder).label,
          'Not done yet, 2h 10m left, 12 percent of day left, time running short',
        );

        await tester.tap(finder);
        expect(tapped, isTrue);

        // Done state (both burnt and good tones).
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3DayRing(
              remainingShare: 0.5,
              isDone: true,
              doneTone: V3DayRingDoneTone.good,
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byType(V3DayRing)).label,
          'Done for today',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('6. V3WeekDots states ticked count, today, and per-day status',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3WeekDots(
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
        final label = tester.getSemantics(find.byType(V3WeekDots)).label;
        expect(label, contains('Week progress: 2 of 7 days ticked'));
        expect(label, contains('Wednesday is today'));
        expect(label, contains('Monday ticked, Tuesday ticked, Wednesday today'));
      } finally {
        handle.dispose();
      }
    });

    testWidgets('7. V3Candles states paid, remaining, and period counts',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3Candles.onBurnt(
              counts: [48, 44, 40, 34, 28, 22, 16, 11, 8, 5, 3, 1],
              paidCount: 3,
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byType(V3Candles)).label,
          'Loan-free staircase: 12 periods, 3 paid, 9 to go from 34 down to 1',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('8. V3FreeStrip states plans, routines, free together, and now',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3FreeStrip(
              slots: [
                V3TimeSlotKind.routine,
                V3TimeSlotKind.quiet,
                V3TimeSlotKind.plan,
                V3TimeSlotKind.routine,
                V3TimeSlotKind.freeTogether,
                V3TimeSlotKind.freeTogether,
              ],
              nowIndex: 3,
              showLegend: true,
            ),
          ),
        );
        final label = tester.getSemantics(find.byType(V3FreeStrip)).label;
        expect(label, contains('Day timeline from 6 AM to 11 PM:'));
        expect(label, contains('1 plans, 2 routines, 2 free together'));
        expect(label, contains('now at'));
      } finally {
        handle.dispose();
      }
    });

    testWidgets('9. V3GrowthBars states put-in, today worth, and projected worth',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3GrowthBars(
              pastPutIn: [392000, 487000, 601000],
              pastWorth: [399000, 504000, 648500],
              futureWorth: [820000, 1240000, 1680000, 2030000],
              projectionSuffix: "by Dec '30",
              startLabel: "Nov '25",
              endLabel: 'At this pace',
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byType(V3GrowthBars)).label,
          "Savings worth growth: ₹6.01L put in, worth ₹6.49L today, growing to ₹20.3L by Dec '30",
        );
      } finally {
        handle.dispose();
      }
    });
  });

  group('Narrow 320dp & 2.0x text-scale resilience + empty edge cases', () {
    testWidgets('all 9 charts hold at 280dp inner width and 2.0x text scale',
        (tester) async {
      await tester.pumpWidget(
        _wrapChart(
          disableAnimations: true,
          width: 280,
          textScale: 2.0,
          const SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                V3TickBar(count: 71, filledShare: 0.4),
                V3TickBar(count: 0, filledShare: 0.0),
                V3SplitBars(
                  items: [
                    V3SplitBarItem(
                      label: 'Left',
                      amount: 207363,
                      barColor: V3Colors.burnt,
                    ),
                    V3SplitBarItem(
                      label: 'Bills',
                      amount: 145907,
                      barColor: V3Colors.billsFillMark,
                      amountColor: V3Colors.billsText,
                    ),
                  ],
                ),
                V3ArcGauge(
                  progress: 0.69,
                  leftLabel: 'Goal',
                  leftValue: '₹40,000',
                  rightLabel: 'By when',
                  rightValue: 'Jan 2027',
                ),
                V3ArcGauge.spend(
                  daysInMonth: 31,
                  currentDay: 26,
                  monthShort: 'Oct',
                  depletionDay: 27,
                ),
                V3ArcGauge.spend(
                  daysInMonth: 31,
                  currentDay: 30,
                  monthShort: 'Oct',
                  depletionDay: 27,
                  isOverBudget: true,
                ),
                V3ArcGauge.spend(
                  daysInMonth: 30,
                  currentDay: 1,
                  monthShort: 'Nov',
                ),
                V3TimeStrip(pinHour: 18.0),
                V3TimeStrip(pinHour: 23.0),
                V3DayRing(remainingShare: 0.65, isDone: false),
                V3WeekDots(
                  states: [
                    V3WeekDotState.ticked,
                    V3WeekDotState.today,
                    V3WeekDotState.empty,
                    V3WeekDotState.empty,
                    V3WeekDotState.empty,
                    V3WeekDotState.empty,
                    V3WeekDotState.empty,
                  ],
                ),
                V3Candles(counts: [34, 24, 14, 6, 2], paidCount: 1),
                V3FreeStrip(
                  slots: [
                    V3TimeSlotKind.quiet,
                    V3TimeSlotKind.plan,
                    V3TimeSlotKind.routine,
                    V3TimeSlotKind.freeTogether,
                  ],
                  nowIndex: 2,
                  showLegend: true,
                ),
                V3GrowthBars(
                  pastPutIn: [400000, 601000],
                  pastWorth: [420000, 648500],
                  futureWorth: [950000, 1450000, 2030000],
                  projectionSuffix: "by Dec '30",
                  startLabel: "Nov '25",
                  endLabel: 'At this pace',
                ),
                V3LoansPayoffCurve(
                  values: [3163958, 2746028, 2328098, 1200000, 400000, 0],
                  todayIndex: 2,
                  startLabel: 'Apr ’26',
                  endLabel: 'Loan-free · Aug ’29',
                ),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('V3LoansPayoffCurve (Chart v3/Loans left 486:10675)', () {
    testWidgets(
        'renders start/end labels with mono digits, exposes screen-reader summary, and handles edge indices',
        (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3LoansPayoffCurve(
              values: [3163958, 2746028, 2328098, 1150000, 0],
              todayIndex: 2,
              startLabel: 'Apr ’26',
              endLabel: 'Loan-free · Aug ’29',
            ),
          ),
        );

        expect(find.byKey(V3LoansPayoffCurve.canvasKey), findsOneWidget);
        expect(find.byKey(V3LoansPayoffCurve.footerKey), findsOneWidget);
        expect(find.text('Apr ’26'), findsOneWidget);
        expect(find.text('Loan-free · Aug ’29'), findsOneWidget);
        expect(
          tester.getSemantics(find.byType(V3LoansPayoffCurve)).label,
          equals(
            'Left to pay curve: from Apr ’26, ₹23.3L left today, to Loan-free · Aug ’29.',
          ),
        );

        // Edge case 1: todayIndex == 0 (loan starting this month)
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3LoansPayoffCurve(
              values: [500000, 250000, 0],
              todayIndex: 0,
              startLabel: 'Oct ’26',
              endLabel: 'Loan-free · Dec ’26',
            ),
          ),
        );
        expect(tester.takeException(), isNull);

        // Edge case 2: empty values
        await tester.pumpWidget(
          _wrapChart(
            disableAnimations: true,
            const V3LoansPayoffCurve(
              values: <num>[],
              todayIndex: 0,
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byType(V3LoansPayoffCurve)).label,
          equals('Left to pay curve: no loans'),
        );
        expect(tester.takeException(), isNull);
      } finally {
        semanticsHandle.dispose();
      }
    });
  });
}
