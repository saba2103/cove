// V3.13b (change 28): spends ask for the day only. The `Which day?` picker
// (692:18643), the When row on Add a spend (692:18587) for Today and a past
// day, and the Spend page (692:16547), at 393 and 320 wide, 1x and 2x.
import 'package:clock/clock.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_item_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

const List<Size> _sizes = <Size>[Size(393, 852), Size(320, 568)];

void _noop() {}
void _noopClose(String? _) {}
void _noopDate(DateTime _) {}

Widget _sheetHost({required Widget sheet, Widget? backgroundSheet}) {
  return Scaffold(
    backgroundColor: V3Colors.bg,
    body: Stack(
      fit: StackFit.expand,
      children: [
        if (backgroundSheet != null)
          Align(
            alignment: Alignment.bottomCenter,
            child: IgnorePointer(child: backgroundSheet),
          ),
        const ColoredBox(color: V3Colors.scrim),
        Align(alignment: Alignment.bottomCenter, child: sheet),
      ],
    ),
  );
}

V3AddSpendStep2Sheet _step2(DateTime when) => V3AddSpendStep2Sheet(
      step1Draft: const V3SpendStep1Draft(
        rawAmount: '842',
        amount: 842,
        category: 'Groceries',
      ),
      initialStep2Draft: V3SpendStep2Draft(
        whose: V3SpendWhose.both,
        paymentMethod: V3SpendPaymentMethod.upi,
        when: when,
        note: '',
      ),
      onBack: _noop,
      onClose: _noopClose,
    );

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  final fixture = V3SpendFixtures.today();
  final now = fixture.now;

  testWidgets('Which day? picker over Add a spend', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_13b_which_day_picker',
      const SizedBox.shrink(),
      widths: _sizes,
      clock: Clock.fixed(now),
      overrides: fixture.providerOverrides(),
      wrap: (_) => _sheetHost(
        backgroundSheet: _step2(now),
        sheet: V3SpendWhenPickerSheet(
          initialDateTime: now,
          now: now,
          onDone: _noopDate,
          onCancel: _noop,
        ),
      ),
    );
  });

  testWidgets('Which day? picker with an older date (PROPOSED 3)',
      (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_13b_which_day_picker_older_date',
      const SizedBox.shrink(),
      widths: _sizes,
      clock: Clock.fixed(now),
      overrides: fixture.providerOverrides(),
      wrap: (_) => _sheetHost(
        sheet: V3SpendWhenPickerSheet(
          initialDateTime: DateTime(2026, 9, 28, 20, 15),
          now: now,
          onDone: _noopDate,
          onCancel: _noop,
        ),
      ),
    );
  });

  testWidgets('When row: Today', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_13b_when_row_today',
      const SizedBox.shrink(),
      widths: _sizes,
      clock: Clock.fixed(now),
      overrides: fixture.providerOverrides(),
      wrap: (_) => _sheetHost(sheet: _step2(now)),
    );
  });

  testWidgets('When row: a past day', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_13b_when_row_past_day',
      const SizedBox.shrink(),
      widths: _sizes,
      clock: Clock.fixed(now),
      overrides: fixture.providerOverrides(),
      wrap: (_) => _sheetHost(
        sheet: _step2(DateTime(now.year, now.month, now.day - 2, now.hour)),
      ),
    );
  });

  testWidgets('Spend page: the date only', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_13b_spend_page',
      V3ItemSheetPreview(
        background: const ColoredBox(color: V3Colors.bg),
        page: V3SpendSheet.pageById('s35', name: 'Toit'),
      ),
      widths: _sizes,
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(now),
    );
  });
}
