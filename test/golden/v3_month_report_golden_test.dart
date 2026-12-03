import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

Widget _buildReportGoldenStack({
  required String month,
  required ScrollController scrollController,
}) {
  return Stack(
    fit: StackFit.expand,
    children: [
      const IgnorePointer(
        child: V3SpendsPage(enableAutoCelebration: false),
      ),
      const ColoredBox(color: V3Colors.scrim),
      Align(
        alignment: Alignment.bottomCenter,
        child: Builder(
          builder: (context) => ConstrainedBox(
            constraints: CoveMaxWidth.constraintsFor(context),
            child: V3MonthReportSheet(
              month: month,
              scrollController: scrollController,
              onDismiss: () {},
            ),
          ),
        ),
      ),
    ],
  );
}

Future<void> _pumpSlicedReportGoldens(
  WidgetTester tester, {
  required String baseName,
  required V3ReportFixture fixture,
}) async {
  // 4 overlapping scroll slices (`0%`, `33%`, `67%`, `100%` of `maxScrollExtent`)
  // cover 100% of the ~2,400dp report height across 320, 411, and 840dp.
  const fractions = <double>[0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0];

  for (var i = 0; i < fractions.length; i++) {
    final frac = fractions[i];
    final pieceIndex = i + 1;
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    await v3ScreenGoldenMatrix(
      tester,
      '${baseName}_p$pieceIndex',
      _buildReportGoldenStack(
        month: fixture.reportMonth,
        scrollController: scrollController,
      ),
      textScales: (pieceIndex == 1 || pieceIndex == 4)
          ? kV3ScreenTextScales
          : const <double>[1.0],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.moneyBase.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        expect(scrollController.hasClients, isTrue);
        final maxExtent = scrollController.position.maxScrollExtent;
        final targetOffset = (maxExtent * frac).clamp(0.0, maxExtent);
        scrollController.jumpTo(targetOffset);
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  }
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3BudgetHeldSeenNotifier.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
    V3ReportAutoOpenDismissedNotifier.resetTestState();
    V3DismissedReportSuggestionNotifier.resetTestState();
    V3ReportLeftOverHandledNotifier.resetTestState();
    V3MonthReportAutoOpenGate.resetTestState();
  });

  testWidgets(
    '1. October report (486:14738 — went over) full scroll in 4 pieces at 320/411/840',
    (tester) async {
      final fixture = V3ReportFixtures.octoberOverBudget(
        includePhase6SavingsAndGoals: true,
      );
      await _pumpSlicedReportGoldens(
        tester,
        baseName: 'v3_report_october',
        fixture: fixture,
      );
    },
  );

  testWidgets(
    '2. September report (486:15058 — held, with the "Put it in" card) full scroll in 4 pieces at 320/411/840',
    (tester) async {
      final fixture = V3ReportFixtures.septemberHeld(
        includePhase6SavingsAndGoals: true,
      );
      await _pumpSlicedReportGoldens(
        tester,
        baseName: 'v3_report_september',
        fixture: fixture,
      );
    },
  );
}
