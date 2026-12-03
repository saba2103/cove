import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/handover/v3_hand_over_sheet.dart';
import 'package:cove/v3/time/time_bought/time_bought_providers.dart';
import 'package:cove/v3/time/time_bought/time_bought_words.dart';
import 'package:cove/v3/time/time_bought/v3_time_bought_block.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/routines_harness.dart';
import '../v3/time/time_sheets_harness.dart';
import 'golden_harness.dart';

// V3.7j goldens: Hand it over (486:31602), the Time bought block (486:31291)
// and the bill sheet with its TIME BOUGHT card (486:31978). PLACEHOLDER
// figures from the frames (decision 11).

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage =
        const FlutterSecureStorage();
  });

  final fixture = V3TimeFixture.today();
  final bought = timeBoughtFromRows(fixture.bills);

  testWidgets('Hand it over (486:31602)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_hand_it_over',
      timeSheetBackdrop(
        const Align(
          alignment: Alignment.bottomCenter,
          child: V3HandOverSheet(routineEventId: 're_walk'),
        ),
      ),
      widths: const [Size(320, 852), Size(411, 852), Size(840, 852)],
      textScales: const [1.0],
      overrides: routinesOverrides(sources: fixture.toSources()),
      clock: Clock.fixed(V3TimeFixture.now),
    );
  });

  testWidgets('Time bought block (486:31291 foot)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_time_bought_block',
      Scaffold(
        backgroundColor: V3Colors.bg,
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(V3Space.pageMargin),
          child: V3TimeBoughtBlock(data: bought, onOpenBill: (_) {}),
        ),
      ),
      widths: const [Size(320, 480), Size(411, 480), Size(840, 480)],
      textScales: const [1.0],
      clock: Clock.fixed(V3TimeFixture.now),
    );
  });

  testWidgets('Bill sheet, Cook with time bought (486:31978)', (tester) async {
    final commitments = V3CommitmentFixtures.today();
    final cook = fixture.bills.firstWhere((b) => b.id == 'u9');
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bill_sheet_time_bought',
      Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: V3Colors.bg),
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: V3BillSheet(existingSubscription: cook),
              ),
            ),
          ),
        ],
      ),
      widths: const [Size(320, 852), Size(411, 852), Size(840, 852)],
      textScales: const [1.0],
      overrides: [
        ...commitments.providerOverrides(),
        v3TimeBoughtProvider.overrideWithValue(bought),
      ],
      clock: Clock.fixed(commitments.now),
    );
  });
}
