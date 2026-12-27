// V3.21w: the Activity day labels (the date's number at the words' weight) and
// the Bills widget's tick (as wide as its ring), at 393 and 320 wide.
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/widgets/bills_widget.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

final _now = DateTime(2026, 12, 30, 10);

final _car = V3CommitmentFixtures.today().subscriptions.firstWhere(
  (s) => s.name == 'Car insurance',
);

V3BillsWidgetData _bills(V3BillsState state) => V3BillsWidgetData(
  state: state,
  leftAmount: 3600,
  totalMonthAmount: 146000,
  monthName: 'October',
  nextCommitment: _car,
  dueDate: DateTime(2026, 10, 22),
);

Future<void> _pump(WidgetTester tester, double width, Widget child) async {
  await loadV3GoldenAssets(tester);
  tester.view.physicalSize = Size(width, 300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        home: Scaffold(
          backgroundColor: V3Colors.bg,
          body: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(V3Space.pageMargin),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  for (final width in const [393.0, 320.0]) {
    final w = width.toInt();
    testWidgets('Activity day labels at $w', (tester) async {
      await _pump(
        tester,
        width,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final d in [
              _now,
              DateTime(2026, 12, 29),
              DateTime(2026, 12, 28),
            ])
              V3Section(label: v3ActivityDay(d, _now), monoDigits: true),
          ],
        ),
      );
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/v3_21w_activity_days.${w}dp.light.png'),
      );
    });

    testWidgets('Bills widget To pay and Paid at $w', (tester) async {
      final half = (width - V3Space.pageMargin * 2 - V3Space.gridGap) / 2;
      await _pump(
        tester,
        width,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: half,
              child: V3BillsWidget(
                data: _bills(V3BillsState.toPay),
                onTap: () {},
                onMarkPaid: () {},
              ),
            ),
            const SizedBox(width: V3Space.gridGap),
            SizedBox(
              width: half,
              child: V3BillsWidget(
                data: _bills(V3BillsState.paid),
                onTap: () {},
              ),
            ),
          ],
        ),
      );
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/v3_21w_bills_tick.${w}dp.light.png'),
      );
    });
  }
}
