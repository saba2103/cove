// V3.21u: 393-wide renders of the Phase 21b NO-FRAME states no golden shows:
// the web startup error page, the passbook for a joint Salary account
// ("Joint salary account"), a Current account ("Current account" on the
// passbook, "Yours · Current" on its page) and Edit account with a Note at
// its 40-character limit. Over the same fixtures as the V3.21r goldens.
// Never the live project.
// Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run: flutter test --update-goldens test/compare/v3_21u_unframed_render.dart
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/launch/web_startup.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_profile_golden_test.dart' show profileOverrides;
import '../v3/account_sheet_harness.dart';

const _out = '../../build/compare/V3.21u/unframed';
const _phone = [Size(393, 852)];
const _tall = [Size(393, 1400)];

/// [V3AccountFixtures.passbooksWithFields] with Kotak ··6015 a joint Salary
/// account, SBI ··4410 a Current account and HDFC ··7781's Note at 40
/// characters.
V3AccountFixture _fixture() {
  final full = V3AccountFixtures.passbooksWithFields();
  return V3AccountFixture(
    scenario: V3AccountScenario.today,
    base: full.base,
    accounts: [
      for (final a in full.accounts)
        switch (a.id) {
          'acc_bank_6015' => a.copyWith(accountType: const Value<String?>('salary')),
          'acc_bank_4410' => a.copyWith(accountType: const Value<String?>('current')),
          V3AccountFixture.bank7781Id => a.copyWith(
            accountNote: const Value<String?>('Rent, school fees and car EMI land here.'),
          ),
          _ => a,
        },
    ],
    statementChecks: full.statementChecks,
    expenses: full.expenses,
    subscriptions: full.subscriptions,
    payments: full.payments,
    incomes: full.incomes,
    incomeAmounts: full.incomeAmounts,
    incomeReceipts: full.incomeReceipts,
  );
}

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
    Widget screen, {
    List<Size> widths = _phone,
  }) {
    final f = _fixture();
    return v3ScreenGoldenMatrix(
      tester,
      name,
      screen,
      widths: widths,
      textScales: const [1.0],
      goldenDirectory: _out,
      overrides: [
        ...f.providerOverrides(),
        v3ViewProvider.overrideWith(() => V3ViewController(V3View.together)),
      ],
      clock: Clock.fixed(f.now),
    );
  }

  testWidgets('web startup error page', (tester) async {
    await loadV3GoldenAssets(tester);
    tester.view
      ..physicalSize = const Size(393, 852) * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(CoveStartupErrorApp(onRetry: () {}));
    await tester.pumpAndSettle();
    expect(CoveTheme.lightTheme.brightness, Brightness.light);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/u01_web_error_page.393dp.light.png'),
    );
  });

  testWidgets('Accounts: joint Salary and Current passbooks', (tester) async {
    await shot(tester, 'u02_accounts_joint_salary_current', const V3AccountsAndCardsPage(),
        widths: _tall);
  });

  testWidgets('the account page, Current (SBI ··4410)', (tester) async {
    await shot(tester, 'u03_account_page_current', bankSheetHost('acc_bank_4410'));
  });

  testWidgets('Edit account, Note at 40 characters (HDFC ··7781)', (tester) async {
    final f = _fixture();
    await shot(
      tester,
      'u04_edit_account_note_40',
      _over(V3AccountSheet(existingAccount: f.accountById(V3AccountFixture.bank7781Id))),
      widths: _tall,
    );
  });

  testWidgets('How Cove keeps this private: the document files line', (tester) async {
    await loadV3GoldenAssets(tester);
    tester.view
      ..physicalSize = const Size(393, 1400) * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: profileOverrides(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        home: const V3HowPrivatePage(),
      ),
    ));
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pumpAndSettle();
    }
    expect(find.text(V3PrivacyCopy.neverPaperFiles), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_out/u05_how_private_document_files.393dp.light.png'),
    );
  });
}
