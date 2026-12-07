import 'package:clock/clock.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// V3.14e goldens at 393 and 320: the tall Goal view in its three states
/// (692:28704 on track, 692:29275 missed a month, 692:29859 reached), Edit
/// goal (692:30424), the Holding view (692:30542 Mutual funds), Edit Mutual
/// funds (692:31175) and Edit SIP (692:32904).
void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  setUp(V3SavingCelebrationActedNotifier.resetTestState);

  const widths = [Size(393, 852), Size(320, 568)];
  const behind = ColoredBox(color: V3Colors.bg);
  const gift = V3SavingsFixture.giftGoalId;

  Future<void> sheet(
    WidgetTester tester,
    String name,
    V3ItemPage page,
    V3SavingsFixture fixture, {
    Key? pencil,
  }) =>
      v3ScreenGoldenMatrix(
        tester,
        name,
        V3ToastHost(child: V3ItemSheetPreview(background: behind, page: page)),
        widths: widths,
        textScales: const [1.0],
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
        onCapture: (t, path, _, _) async {
          if (pencil != null) {
            await t.tap(find.byKey(pencil));
            await t.pumpAndSettle();
          }
          await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
          await t.pumpWidget(const SizedBox());
        },
      );

  V3ItemPage goal() => V3GoalItem.pageById(gift, name: 'Amma & Appa’s gift');

  testWidgets('Goal view, on track', (tester) async {
    await sheet(tester, 'v3_14e_goal_on_track', goal(),
        V3SavingsFixtures.today());
  });

  testWidgets('Goal view, missed a month', (tester) async {
    await sheet(tester, 'v3_14e_goal_missed', goal(),
        V3SavingsFixtures.missedPayment());
  });

  testWidgets('Goal view, reached', (tester) async {
    await sheet(tester, 'v3_14e_goal_reached', goal(),
        V3SavingsFixtures.oneGoalReached());
  });

  testWidgets('Edit goal', (tester) async {
    await sheet(tester, 'v3_14e_edit_goal', goal(), V3SavingsFixtures.today(),
        pencil: V3GoalView.editKey);
  });

  testWidgets('Holding view, Mutual funds', (tester) async {
    await sheet(
      tester,
      'v3_14e_holding_mutual_funds',
      V3HoldingItem.pageById('mutual_funds', name: 'Mutual funds'),
      V3SavingsFixtures.today(),
    );
  });

  testWidgets('Edit Mutual funds', (tester) async {
    await sheet(
      tester,
      'v3_14e_edit_mutual_funds',
      V3HoldingItem.pageById('mutual_funds', name: 'Mutual funds'),
      V3SavingsFixtures.today(),
      pencil: V3HoldingView.editKey,
    );
  });

  testWidgets('Edit SIP', (tester) async {
    await sheet(
      tester,
      'v3_14e_edit_sip',
      V3SavingItem.pageById(V3SavingsFixture.goaSipId, name: 'Goa trip'),
      V3SavingsFixtures.today(),
      pencil: V3SavingDetailSheet.editButtonKey,
    );
  });
}
