// V3.21y goldens: Edit account with a 40-character Note at 393 and 320 (it
// wraps to two lines), and Home's headline inside a Free together window
// (morning and evening, 12- and 24-hour).
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_headline.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3Sheet.resetTestState();
    V3AutoPaymentOpenGate.resetTestState();
  });

  testWidgets('Edit account with a 40-character Note', (tester) async {
    final f = V3AccountFixtures.passbooksWithFields();
    final account = f
        .accountById('acc_bank_6015')!
        .copyWith(
          accountNote: const Value('Rent, school fees and car EMI lands here'),
        );
    await v3ScreenGoldenMatrix(
      tester,
      'v3_21y_edit_account_long_note',
      Stack(
        fit: StackFit.expand,
        children: [
          const IgnorePointer(child: V3AccountsAndCardsPage()),
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: V3AccountSheet(existingAccount: account),
              ),
            ),
          ),
        ],
      ),
      widths: const [Size(393, 1400), Size(320, 1700)],
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  // Busy 6 to 7 AM, 7:40 AM to 2 PM and 3 to 5 PM: windows 7 to 7:40 AM
  // and 5 to 11 PM.
  const signals = HomeSignals(
    busyIntervalsToday: [
      BusySpan(startMinutes: 360, endMinutes: 420),
      BusySpan(startMinutes: 460, endMinutes: 840),
      BusySpan(startMinutes: 900, endMinutes: 1020),
    ],
  );
  for (final (tag, h, m) in [('morning', 7, 10), ('evening', 18, 0)]) {
    for (final use24 in [false, true]) {
      testWidgets('Home headline inside a window, $tag, '
          '${use24 ? 24 : 12}-hour', (tester) async {
        final headline = composeHomeHeadline(
          signals,
          DateTime(2026, 10, 21, h, m),
          use24Hour: use24,
        );
        await v3AtomGoldenMatrix(
          tester,
          'v3_21y_headline_inside_${tag}_${use24 ? 24 : 12}h',
          () => V3HomeHeadline(headline: headline),
          widths: const [Size(393, 160), Size(320, 160)],
        );
      });
    }
  }
}
