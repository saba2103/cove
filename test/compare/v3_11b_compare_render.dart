// V3.11b rule 10: 393-wide renders of the Income page and the Edit salary
// sheet with the new "would no longer count" line (NO-FRAME). Not a test (no `_test`
// suffix). Run by hand:
//   flutter test --update-goldens test/compare/v3_11b_compare_render.dart
// Writes PNGs to build/compare/V3.11b/.
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

const String kOut = '../../build/compare/V3.11b';
const Size kSize = Size(393, 852);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<void> pump(WidgetTester tester, Widget page, V3MoneyFixture f,
      List<LocalIncome> incomes) async {
    await loadV3GoldenAssets(tester);
    tester.view
      ..physicalSize = kSize
      ..devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await withClock(Clock.fixed(f.now), () async {
      await tester.pumpWidget(ProviderScope(
        overrides: V3MoneyFixture(
          scenario: f.scenario,
          now: f.now,
          activeMonth: f.activeMonth,
          home: f.home,
          authUser: f.authUser,
          viewerProfile: f.viewerProfile,
          partnerProfile: f.partnerProfile,
          hasPartner: f.hasPartner,
          viewerAvatar: f.viewerAvatar,
          partnerAvatar: f.partnerAvatar,
          budgetRows: f.budgetRows,
          expenses: f.expenses,
          subscriptions: f.subscriptions,
          incomes: incomes,
          incomeAmounts: f.incomeAmounts,
          incomeReceipts: f.incomeReceipts,
        ).providerOverrides(),
        child: MediaQuery(
          data: const MediaQueryData(size: kSize, disableAnimations: true),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            home: V3ToastHost(autoDismiss: false, child: page),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('Income page, Edit salary, and the hidden-month line',
      (tester) async {
    final f = V3MoneyFixtures.today();
    await pump(tester, const V3IncomePage(), f, f.incomes);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('$kOut/income_page.png'));

    final salary = f.incomes
        .firstWhere((i) => i.id == 'i1')
        .copyWith(dayOfMonth: const Value(25), startsOn: const Value('2026-10-15'));
    final amounts = <LocalIncomeAmount>[
      const LocalIncomeAmount(
          incomeId: 'i1', effectiveFrom: '2026-10-15', amount: 320000),
    ];
    await pump(
      tester,
      Scaffold(
        backgroundColor: V3Colors.bg,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: V3EditSalarySheet(income: salary, existingAmounts: amounts),
        ),
      ),
      f,
      [for (final i in f.incomes) i.id == 'i1' ? salary : i],
    );
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('$kOut/edit_salary.png'));

    await withClock(Clock.fixed(f.now), () async {
      await tester.tap(find.byKey(V3EditSalarySheet.comesInOnRowKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3IncomeDayOfMonthPickerSheet.dayKey(1)));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(V3IncomeDayOfMonthPickerSheet.doneButtonKey));
      await tester.pumpAndSettle();
    });
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('$kOut/edit_salary_hidden_line.png'));
  });
}
