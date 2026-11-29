import 'package:clock/clock.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/bills_celebration_maths.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/widgets/bills_widget.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// The frame's figures (`486:16830`: 22 bills, ₹1,45,907, Rent ₹85,000 on
/// Mon 2 Nov, reminder on the 31st), built straight from the data class.
final AllBillsPaidCelebrationData _frameData = AllBillsPaidCelebrationData(
  month: '2026-10',
  monthName: 'October',
  billCount: 22,
  totalPaid: 145907,
  nextUp: AllBillsPaidNextUp(
    name: 'Rent',
    amount: 85000,
    dueDate: DateTime(2026, 11, 2),
    reminderDay: 31,
  ),
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  testWidgets(
      '1. All bills paid, a whole page (486:16830) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.allBillsPaid();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_all_bills_paid_celebration',
      V3AllBillsPaidCelebrationPage(data: _frameData),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. Home Bills widget, all five variants (486:11196) at 320/411/840',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    final carInsurance = fixture.subscriptions.firstWhere(
      (s) => s.name == 'Car insurance',
    );
    final states = <V3BillsWidgetData>[
      V3BillsWidgetData(
        state: V3BillsState.toPay,
        leftAmount: 3600,
        totalMonthAmount: 145907,
        monthName: 'October',
        nextCommitment: carInsurance,
        dueDate: DateTime(2026, 10, 22),
      ),
      V3BillsWidgetData(
        state: V3BillsState.paid,
        totalMonthAmount: 145907,
        monthName: 'October',
        nextCommitment: carInsurance,
        dueDate: DateTime(2026, 10, 22),
      ),
      V3BillsWidgetData(
        state: V3BillsState.allPaid,
        totalMonthAmount: 145907,
        monthName: 'October',
        dueDate: DateTime(2026, 11, 2),
      ),
      V3BillsWidgetData(
        state: V3BillsState.upcoming,
        totalMonthAmount: 145907,
        monthName: 'November',
        dueDate: DateTime(2026, 11, 2),
        upcomingBillCount: 22,
        firstUpcomingBillName: 'Rent',
      ),
      V3BillsWidgetData.empty(monthName: 'October'),
    ];
    await v3AtomGoldenMatrix(
      tester,
      'v3_home_bills_states',
      () => Wrap(
        spacing: V3Space.gridGap,
        runSpacing: V3Space.gridGap,
        children: <Widget>[
          for (final data in states)
            SizedBox(
              width: 171,
              child: V3BillsWidget(data: data),
            ),
        ],
      ),
      height: 560,
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
