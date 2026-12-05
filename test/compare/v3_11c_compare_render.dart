// V3.11c rule 10: 393-wide renders of Edit salary with the "Starts" row,
// its change line (NO-FRAME), "Delete this salary" and its confirm (NO-FRAME). Not a test (no `_test`
// suffix). Run by hand:
//   flutter test --update-goldens test/compare/v3_11c_compare_render.dart
// Writes PNGs to build/compare/V3.11c/.
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

const String kOut = '../../build/compare/V3.11c';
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

  testWidgets('Edit salary: Starts, the change line, delete and its confirm',
      (tester) async {
    final f = V3MoneyFixtures.today();
    final salary = f.incomes.firstWhere((i) => i.id == 'i1');
    final amounts = f.incomeAmounts.where((a) => a.incomeId == 'i1').toList();
    final sheet = Scaffold(
      backgroundColor: V3Colors.bg,
      body: Align(
        alignment: Alignment.bottomCenter,
        child: V3EditSalarySheet(income: salary, existingAmounts: amounts),
      ),
    );
    await pump(tester, sheet, f, f.incomes);
    await withClock(Clock.fixed(f.now), () async {
      await tester.ensureVisible(find.byKey(V3EditSalarySheet.deleteButtonKey));
      await tester.pumpAndSettle();
    });
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('$kOut/edit_salary_bottom.png'));

    await withClock(Clock.fixed(f.now), () async {
      await tester.ensureVisible(find.byKey(V3EditSalarySheet.startsRowKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3EditSalarySheet.startsRowKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(
          V3IncomeDatePickerSheet.dayCellKey(DateTime.utc(2026, 6, 15))));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3IncomeDatePickerSheet.doneButtonKey));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(V3EditSalarySheet.startChangeLineKey));
      await tester.pumpAndSettle();
    });
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('$kOut/edit_salary_start_line.png'));

    await pump(
      tester,
      Scaffold(
        backgroundColor: V3Colors.bg,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: V3IncomeConfirmSheet(
            title: 'Delete this salary?',
            body: formatDeleteMonthlyIncomeBody(salary),
            confirmLabel: 'Delete',
            keepLabel: 'Cancel',
            onConfirm: () {},
            onKeep: () {},
          ),
        ),
      ),
      f,
      f.incomes,
    );
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('$kOut/delete_confirm.png'));
  });
}
