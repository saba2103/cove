// V3.21r goldens at 393 and 320: Add an account and Edit account with the
// Type, Note and Joint owner empty and filled (1133:* "Add an account" /
// "Edit account", change 53), the account page empty and filled (486:34200,
// prototype `SCREENS.bank`), and Accounts with a joint passbook (change 09).
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/account_sheet_harness.dart';
import 'golden_harness.dart';

const _phone = [Size(393, 852), Size(320, 568)];
const _tall = [Size(393, 1400), Size(320, 1700)];

Widget _over(Widget child) => Stack(
  fit: StackFit.expand,
  children: [
    const IgnorePointer(child: V3AccountsAndCardsPage()),
    const ColoredBox(color: V3Colors.scrim),
    Align(
      alignment: Alignment.bottomCenter,
      child: Builder(
        builder: (context) => ConstrainedBox(
          constraints: CoveMaxWidth.constraintsFor(context),
          child: child,
        ),
      ),
    ),
  ],
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3Sheet.resetTestState();
    V3AutoPaymentOpenGate.resetTestState();
  });

  Future<void> shot(
    WidgetTester tester,
    String name,
    Widget screen,
    V3AccountFixture f, {
    List<Size> widths = _phone,
    V3View view = V3View.together,
  }) => v3ScreenGoldenMatrix(
    tester,
    name,
    screen,
    widths: widths,
    textScales: const [1.0],
    overrides: [
      ...f.providerOverrides(),
      v3ViewProvider.overrideWith(() => V3ViewController(view)),
    ],
    clock: Clock.fixed(f.now),
  );

  LocalAccount account(V3AccountFixture f, String id) => f.accountById(id)!;

  testWidgets('Add an account, empty', (tester) async {
    await shot(
      tester,
      'v3_21r_add_account_empty',
      _over(const V3AccountSheet(initialKind: AccountKind.bank)),
      V3AccountFixtures.passbooks(),
      widths: _tall,
    );
  });

  testWidgets('Add an account, filled (Salary, Joint)', (tester) async {
    await shot(
      tester,
      'v3_21r_add_account_filled',
      _over(
        const V3AccountSheet(
          initialKind: AccountKind.bank,
          initialDraft: V3AddAccountDraft(
            nickname: 'Kotak',
            last4: '6015',
            whose: V3AccountWhose.joint,
            accountType: AccountType.salary,
          ),
        ),
      ),
      V3AccountFixtures.passbooks(),
      widths: _tall,
    );
  });

  testWidgets('Edit account, empty (SBI ··4410)', (tester) async {
    final f = V3AccountFixtures.passbooks();
    await shot(
      tester,
      'v3_21r_edit_account_empty',
      _over(V3AccountSheet(existingAccount: account(f, 'acc_bank_4410'))),
      f,
      widths: _tall,
    );
  });

  testWidgets('Edit account, filled (Kotak ··6015)', (tester) async {
    final f = V3AccountFixtures.passbooksWithFields();
    await shot(
      tester,
      'v3_21r_edit_account_filled',
      _over(V3AccountSheet(existingAccount: account(f, 'acc_bank_6015'))),
      f,
      widths: _tall,
    );
  });

  testWidgets('the account page, empty (SBI ··4410)', (tester) async {
    await shot(
      tester,
      'v3_21r_account_page_empty',
      bankSheetHost('acc_bank_4410'),
      V3AccountFixtures.passbooks(),
    );
  });

  testWidgets('the account page, filled (Kotak ··6015, joint)', (tester) async {
    await shot(
      tester,
      'v3_21r_account_page_filled',
      bankSheetHost('acc_bank_6015'),
      V3AccountFixtures.passbooksWithFields(),
    );
  });

  testWidgets('the account page, filled (HDFC ··7781, note)', (tester) async {
    await shot(
      tester,
      'v3_21r_account_page_note',
      bankSheetHost(V3AccountFixture.bank7781Id),
      V3AccountFixtures.passbooksWithFields(),
    );
  });

  for (final view in [V3View.together, V3View.partner]) {
    testWidgets('Accounts with a joint passbook, ${view.name}', (tester) async {
      await shot(
        tester,
        'v3_21r_accounts_filled_${view.name}',
        const V3AccountsAndCardsPage(),
        V3AccountFixtures.passbooksWithFields(),
        widths: _tall,
        view: view,
      );
    });
  }
}
