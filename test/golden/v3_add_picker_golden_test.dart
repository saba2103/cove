import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/spends/spend_fixtures.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

void _noop() {}
void _noopInt(int _) {}
void _noopType(V3AddType _) {}
void _noopExpense(LocalExpense _) {}

LocalExpense _namdharisSample(DateTime now) => LocalExpense(
      id: 'exp_namdharis',
      homeId: V3SpendFixture.homeId,
      title: 'Namdhari’s',
      amount: 842,
      currency: 'INR',
      paidBy: V3SpendFixture.viewerUserId,
      splitRatio: 0.5,
      expenseDate: DateTime(now.year, now.month, now.day - 2, 18, 15),
      category: 'Groceries',
      paymentMethod: 'upi',
      isTransfer: false,
      createdAt: DateTime(now.year, now.month, now.day - 2, 18, 15),
    );

LocalExpense _diwaliGiftsToday(DateTime now) => LocalExpense(
      id: 'exp_diwali_gifts',
      homeId: V3SpendFixture.homeId,
      title: 'Diwali gifts for Amma, Appa',
      amount: 2491,
      currency: 'INR',
      paidBy: V3SpendFixture.partnerUserId,
      splitRatio: 0.5,
      expenseDate: DateTime(now.year, now.month, now.day, 16, 30),
      category: 'Gifts',
      paymentMethod: 'upi',
      isTransfer: false,
      createdAt: DateTime(now.year, now.month, now.day, 16, 30),
    );

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets('V3Keypad atom golden across 320, 411, and 840 widths (light only)', (tester) async {
    await v3AtomGoldenMatrix(
      tester,
      'v3_keypad',
      () => const V3Keypad(
        onDigit: _noopInt,
        onDecimalPoint: _noop,
        onBackspace: _noop,
      ),
      height: 300,
    );
  });

  testWidgets('V3AddPickerSheet Today golden across 320, 411, and 840 at 1.0x and 2.0x', (tester) async {
    final fixture = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_add_picker_today',
      Scaffold(
        backgroundColor: V3Colors.bg,
        body: V3SheetBackdrop(
          background: const ColoredBox(color: V3Colors.bg),
          sheet: V3Sheet(
            onDismiss: _noop,
            child: const SizedBox.shrink(),
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      wrap: (_) => Scaffold(
        backgroundColor: V3Colors.bg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: V3Colors.bg),
            const ColoredBox(color: V3Colors.scrim),
            Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: V3Size.maxContent),
                child: const V3AddPickerSheet(
                  onSelectType: _noopType,
                  onSelectRepeatSpend: _noopExpense,
                  onDismiss: _noop,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  });

  testWidgets('V3AddPickerSheet Day one golden across 320, 411, and 840 at 1.0x and 2.0x', (tester) async {
    final fixture = V3SpendFixtures.dayOne();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_add_picker_day_one',
      const SizedBox.shrink(),
      overrides: fixture.providerOverrides(),
      wrap: (_) => Scaffold(
        backgroundColor: V3Colors.bg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: V3Colors.bg),
            const ColoredBox(color: V3Colors.scrim),
            Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: V3Size.maxContent),
                child: const V3AddPickerSheet(
                  onSelectType: _noopType,
                  onSelectRepeatSpend: _noopExpense,
                  onDismiss: _noop,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  });

  testWidgets('V3AddAgainSpendSheet golden across 320, 411, and 840 at 1.0x and 2.0x', (tester) async {
    final fixture = V3SpendFixtures.today();
    final sample = _namdharisSample(fixture.now);
    await v3ScreenGoldenMatrix(
      tester,
      'v3_add_again_spend',
      const SizedBox.shrink(),
      overrides: fixture.providerOverrides(),
      wrap: (_) => Scaffold(
        backgroundColor: V3Colors.bg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: V3Colors.bg),
            const ColoredBox(color: V3Colors.scrim),
            Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: V3Size.maxContent),
                child: V3AddAgainSpendSheet(
                  sourceExpense: sample,
                  onBack: _noop,
                  onClose: _noop,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  });

  testWidgets('V3SameSpendSheet and V3DiscardConfirmSheet atom goldens across 320, 411, and 840', (tester) async {
    final fixture = V3SpendFixtures.today();
    final duplicate = _diwaliGiftsToday(fixture.now);

    await v3AtomGoldenMatrix(
      tester,
      'v3_same_spend_added_already',
      () => Builder(
        builder: (context) => V3SheetBackdrop(
          background: const ColoredBox(color: V3Colors.bg),
          sheet: V3Sheet(
            capsLabel: 'ADDED ALREADY?',
            title: 'Ancy added this today',
            onDismiss: _noop,
            child: const SizedBox.shrink(),
          ),
        ),
      ),
      height: 520,
      padding: EdgeInsets.zero,
      constrainMaxWidth: false,
      overrides: fixture.providerOverrides(),
      onCapture: (tester, goldenPath, size, _) async {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.0),
              disableAnimations: true,
            ),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildV3GoldenTheme(),
              home: Scaffold(
                backgroundColor: V3Colors.bg,
                body: Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: V3Colors.bg),
                    const ColoredBox(color: V3Colors.scrim),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(maxWidth: V3Size.maxContent),
                        child: V3SameSpendSheet(
                          existingSpend: duplicate,
                          header: V3HomeHeaderData(
                            viewer: fixture.viewerAvatar,
                            partner: fixture.partnerAvatar,
                            currentUserId: V3SpendFixture.viewerUserId,
                            partnerUserId: V3SpendFixture.partnerUserId,
                          ),
                          timeZoneOffset: Duration.zero,
                          onAddAgain: _noop,
                          onDontAdd: _noop,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );

    await v3AtomGoldenMatrix(
      tester,
      'v3_discard_confirm_sheet',
      () => const V3DiscardConfirmSheet(
        onDiscard: _noop,
        onKeep: _noop,
      ),
      height: 280,
      padding: EdgeInsets.zero,
      alignment: Alignment.bottomCenter,
    );
  });
}
