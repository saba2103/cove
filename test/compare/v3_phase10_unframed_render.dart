// V3.10j item 5: 393-wide renders of the Phase 10 screens built without a
// design. Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run by hand:
//   flutter test --update-goldens test/compare/v3_phase10_unframed_render.dart
// Writes PNGs (light, 393 x 852, 1x, fixture data) to
// build/compare/V3.10j/unframed/.
import 'package:clock/clock.dart';
import 'package:cove/features/changelog/changelog_screen.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/more/profile/v3_category_edit_sheets.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase10_a11y_surfaces.dart';
import '../a11y/v3_phase7_a11y_surfaces.dart' show wrapV3Phase7Sheet;
import '../golden/golden_harness.dart';
import '../golden/v3_profile_golden_test.dart' show profileOverrides;

const String kOut = '../../build/compare/V3.10j/unframed';
const Size kSize = Size(393, 852);

Future<void> _pump(
  WidgetTester tester,
  Widget page,
  List<Override> overrides, {
  Size size = kSize,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MediaQuery(
        data: MediaQueryData(size: size, disableAnimations: true),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          home: V3ToastHost(autoDismiss: false, child: page),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _shot(String name) => expectLater(
  find.byType(MaterialApp),
  matchesGoldenFile('$kOut/$name.png'),
);

void _surface(A11ySurface s) {
  testWidgets(s.id, (tester) async {
    await withClock(s.clock ?? kDefaultGoldenClock, () async {
      final child = s.build();
      await _pump(tester, s.wrap != null ? s.wrap!(child) : child, s.overrides());
      await _shot(s.id);
    });
  });
}

void main() {
  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues(<String, Object>{
      V3ShellFlagNotifier.prefKey: true,
    });
    V3ShellFlagNotifier.cachedInitialValue = true;
    V3CategorySettingsNotifier.resetTestState();
  });
  tearDown(V3ShellFlagNotifier.resetTestState);

  setUpAll(ensureA11yFontsLoaded);

  for (final s in buildV3Phase10ScreenA11ySurfaces()) {
    _surface(s);
  }
  for (final s in buildV3Phase10SheetA11ySurfaces()) {
    _surface(s);
  }

  testWidgets('v3_category_actions_sheet', (tester) async {
    await withClock(Clock.fixed(V3SpendFixtures.today().now), () async {
      await _pump(
        tester,
        wrapV3Phase7Sheet(const V3CategoryActionsSheet(label: 'Books')),
        v3Phase10CategoryOverrides(),
      );
      await _shot('v3_category_actions_sheet');
    });
  });

  testWidgets('v3_income_add_paid_for', (tester) async {
    final f = V3MoneyFixtures.today();
    await withClock(Clock.fixed(f.now), () async {
      await _pump(
        tester,
        const V3AddIncomeSheet(
          initialKind: IncomeKind.monthly,
          initialDraft: V3AddIncomeDraft(
            name: 'Salary',
            category: 'Salary',
            source: 'Studio Nine',
            rawAmount: '3,20,000',
            dayOfMonth: 28,
            paidFor: IncomePaidFor.nextMonth,
          ),
        ),
        f.providerOverrides(),
      );
      await Scrollable.ensureVisible(
        tester.element(find.byKey(V3IncomePaidForRow.helperLineKey)),
        duration: Duration.zero,
      );
      await tester.pumpAndSettle();
      await _shot('v3_income_add_paid_for');
    });
  });

  testWidgets('v3_income_page_paid_for_line', (tester) async {
    final f = V3MoneyFixtures.today();
    final salaryId = f.incomes.firstWhere((i) => i.kind == 'monthly').id;
    final g = V3MoneyFixture(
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
      incomes: [
        for (final i in f.incomes)
          i.id == salaryId ? i.copyWith(paidFor: const Value('next_month')) : i,
      ],
      incomeAmounts: f.incomeAmounts,
      incomeReceipts: f.incomeReceipts,
    );
    await withClock(Clock.fixed(g.now), () async {
      await _pump(tester, const V3IncomePage(), g.providerOverrides());
      final line = find.text('Paid for the month after');
      expect(line, findsWidgets);
      await tester.scrollUntilVisible(line.first, 120,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await _shot('v3_income_page_paid_for_line');
    });
  });

  Future<void> openProfileRow(WidgetTester tester, V3ProfileRow row) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await _pump(tester, const V3ProfilePage(), [
      ...profileOverrides(),
      appDatabaseProvider.overrideWithValue(db),
    ]);
    await tester.scrollUntilVisible(
      find.byKey(V3ProfilePage.rowKey(row)),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(V3ProfilePage.rowKey(row)));
    await tester.pumpAndSettle();
  }

  testWidgets('v3_profile_privacy', (tester) async {
    await openProfileRow(tester, V3ProfileRow.privacy);
    await _shot('v3_profile_privacy');
  });

  testWidgets('v3_profile_delete_everything', (tester) async {
    await openProfileRow(tester, V3ProfileRow.deleteEverything);
    await _shot('v3_profile_delete_everything');
  });

  testWidgets('v3_about_tap_counter', (tester) async {
    await openProfileRow(tester, V3ProfileRow.about);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(ChangelogScreen.versionKey));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 400));
    await _shot('v3_about_tap_counter');
    await tester.pump(const Duration(seconds: 5));
  });
}
