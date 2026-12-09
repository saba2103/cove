import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// V3.16e goldens at 393 and 320: Where you stand (692:32263), Edit SIP
/// (692:32904) and Edit one-time saving (692:32984) at their goal chips,
/// New saving kind (692:33044), All history (692:33117) and Savings with the
/// quiet goal-reached card (692:33158).
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3SavingCelebrationActedNotifier.resetTestState();
  });

  const widths = [Size(393, 852), Size(320, 568)];
  const behind = ColoredBox(color: V3Colors.bg);

  Widget overlay(Widget sheet, {Alignment align = Alignment.bottomCenter}) =>
      Scaffold(
        backgroundColor: V3Colors.bg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: V3Colors.scrim),
            Align(
              alignment: align,
              child: Builder(
                builder: (context) => ConstrainedBox(
                  constraints: CoveMaxWidth.constraintsFor(context),
                  child: sheet,
                ),
              ),
            ),
          ],
        ),
      );

  Future<void> editAtGoal(
    WidgetTester tester,
    String name,
    V3ItemPage page,
  ) {
    final f = V3SavingsFixtures.today();
    return v3ScreenGoldenMatrix(
      tester,
      name,
      V3ToastHost(child: V3ItemSheetPreview(background: behind, page: page)),
      widths: widths,
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
      onCapture: (t, path, _, _) async {
        await t.tap(find.byKey(V3SavingDetailSheet.editButtonKey));
        await t.pumpAndSettle();
        await t.ensureVisible(find.byKey(V3SavingSheet.goalHeaderKey));
        await t.pumpAndSettle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('Where you stand', (tester) async {
    final f = V3SavingsFixtures.dayOne();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16e_where_you_stand',
      overlay(
        V3BringInSheet(
          initialStep: 3,
          initialPicks: V3BringInSamples.picks,
          initialDrafts: V3BringInSamples.drafts(),
        ),
      ),
      widths: widths,
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('Edit SIP, goal chips', (tester) async {
    await editAtGoal(
      tester,
      'v3_16e_edit_sip_goal',
      V3SavingItem.pageById(V3SavingsFixture.goaSipId, name: 'Goa trip'),
    );
  });

  testWidgets('Edit one-time saving, goal chips', (tester) async {
    await editAtGoal(
      tester,
      'v3_16e_edit_one_time_goal',
      V3SavingItem.pageById('ot_gift_2026_04_10', name: 'Amma & Appa’s gift'),
    );
  });

  testWidgets('New saving kind, fixed rate on', (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16e_new_saving_kind',
      overlay(
        V3NewSavingKindSheet(onCreateOverride: (_, _) async => 'k'),
        align: Alignment.center,
      ),
      widths: widths,
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
      onCapture: (t, path, _, _) async {
        await t.enterText(
          find.byKey(V3NewSavingKindSheet.nameInputKey),
          'Recurring deposit',
        );
        await t.tap(find.byKey(V3NewSavingKindSheet.fixedRateSwitchKey));
        await t.pumpAndSettle();
        await t.enterText(find.byKey(V3NewSavingKindSheet.rateInputKey), '7.1');
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
        await t.pumpWidget(const SizedBox());
      },
    );
  });

  testWidgets('All history', (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16e_all_history',
      const V3SavingsHistoryPage(),
      widths: widths,
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('Savings, goal reached quiet card', (tester) async {
    final f = V3SavingsFixtures.oneGoalReached();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16e_goal_reached_card',
      const V3SavingsPage(),
      widths: widths,
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });
}
