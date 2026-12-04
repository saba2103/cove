// V3.10c rule 10: 393-wide renders of the Income page and the Edit salary
// sheet with a salary paid for the month after. Not a test (no `_test`
// suffix). Run by hand:
//   flutter test --update-goldens test/compare/v3_10c_compare_render.dart
// Writes PNGs to build/compare/V3.10c/.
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

const String kOut = '../../build/compare/V3.10c';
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

  testWidgets('Income page and Edit salary, paid for the month after',
      (tester) async {
    final f = V3MoneyFixtures.today();
    final incomes = [
      for (final i in f.incomes)
        i.kind == 'monthly' && i.whoUserId == V3MoneyFixture.viewerUserId
            ? i.copyWith(paidFor: const Value('next_month'))
            : i,
    ];
    await pump(tester, const V3IncomePage(), f, incomes);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('$kOut/income_page.png'));

    final salary = incomes.firstWhere((i) => i.paidFor == 'next_month');
    await pump(
      tester,
      Scaffold(
        backgroundColor: V3Colors.bg,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: V3EditSalarySheet(
            income: salary,
            existingAmounts: f.incomeAmounts
                .where((a) => a.incomeId == salary.id)
                .toList(),
          ),
        ),
      ),
      f,
      incomes,
    );
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('$kOut/edit_salary.png'));
  });
}
