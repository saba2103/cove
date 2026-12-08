// V3.15k: 393-wide renders of the Phase 15 states built without a Figma
// frame that no golden shows.
// Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run: flutter test --update-goldens test/compare/v3_15k_unframed_render.dart
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart' show AppDatabase, LocalBudgetMonth, LocalHome;
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/v3/accounts/v3_accounts_and_cards_page.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/commitments/v3_who_pays_tiles.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/home/v3_home_data.dart' show V3HomeHeaderData, v3HomeHeaderProvider;
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../v3/time/habits_harness.dart';
import '../v3/time/time_page_harness.dart';
import '../v3/v3_15d_view_money_test.dart' show viewFixture;
import '../v3/v3_15e_view_loans_savings_test.dart' show loansViewFixture;
import '../v3/v3_15f_harness.dart';

const _out = '../../build/compare/V3.15k/unframed';
const _size = Size(393, 852);

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  required List<Override> overrides,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = _size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: V3ToastHost(autoDismiss: false, child: home),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _show(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String name) async {
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('$_out/$name.393.png'),
  );
  // Unmount so drift streams close before the test ends.
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

List<Override> _view(V3View v) =>
    [v3ViewProvider.overrideWith(() => V3ViewController(v))];

V3CommitmentFixture _copy(
  V3CommitmentFixture f, {
  List<LocalBudgetMonth>? budgetRows,
  LocalHome? home,
}) =>
    V3CommitmentFixture(
      scenario: f.scenario,
      now: f.now,
      activeMonth: f.activeMonth,
      home: home ?? f.home,
      authUser: f.authUser,
      viewerProfile: f.viewerProfile,
      partnerProfile: f.partnerProfile,
      hasPartner: f.hasPartner,
      viewerAvatar: f.viewerAvatar,
      partnerAvatar: f.partnerAvatar,
      budgetRows: budgetRows ?? f.budgetRows,
      expenses: f.expenses,
      subscriptions: f.subscriptions,
      payments: f.payments,
      incomes: f.incomes,
      incomeAmounts: f.incomeAmounts,
      incomeReceipts: f.incomeReceipts,
    );

Widget _sheetHost(Widget sheet) => Scaffold(
      backgroundColor: V3Colors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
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

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage =
        const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
    V3SavingCelebrationActedNotifier.resetTestState();
  });

  testWidgets('legacy_split_edit_line', (tester) async {
    final f = V3CommitmentFixtures.today();
    final cook = f.subscriptions.firstWhere((s) => s.id == 'u9').copyWith(
          splitJson: const Value<String?>('{"you":4500,"ancy":3000}'),
        );
    await withClock(Clock.fixed(f.now), () async {
      await _pump(
        tester,
        Scaffold(body: V3BillSheet(existingSubscription: cook)),
        overrides: f.providerOverrides(),
      );
      await _show(tester, V3WhoPaysKeys.section);
      await _capture(tester, 'legacy_split_edit_line');
    });
  });

  testWidgets('money_no_budget_line', (tester) async {
    // No spend budget: no month rows and none on the home.
    final base = viewFixture();
    final f = _copy(
      base,
      budgetRows: const [],
      home: base.home.copyWith(monthlyBudget: const Value<double?>(null)),
    );
    await withClock(Clock.fixed(f.now), () async {
      await _pump(
        tester,
        const V3MoneyPage(hasBottomNav: false),
        overrides: [...f.providerOverrides(), ..._view(V3View.viewer)],
      );
      await _show(tester, V3MoneyPage.viewSpentLineKey);
      await _capture(tester, 'money_no_budget_line');
    });
  });

  testWidgets('legacy_split_row_person_view', (tester) async {
    final f = viewFixture();
    await withClock(Clock.fixed(f.now), () async {
      await _pump(
        tester,
        const V3BillsPage(),
        overrides: [...f.providerOverrides(), ..._view(V3View.viewer)],
      );
      // Rent is paid: open the whole Paid list first.
      await _show(tester, V3BillsPage.expandAllPaidButtonKey);
      await tester.tap(find.byKey(V3BillsPage.expandAllPaidButtonKey));
      await tester.pumpAndSettle();
      await _show(tester, V3BillsPage.rowPartKey('u1'));
      await _capture(tester, 'legacy_split_row_person_view');
    });
  });

  testWidgets('all_loans_person_view', (tester) async {
    final f = loansViewFixture();
    await withClock(Clock.fixed(f.now), () async {
      await _pump(
        tester,
        const V3AllLoansPage(),
        overrides: [...f.providerOverrides(), ..._view(V3View.viewer)],
      );
      await _capture(tester, 'all_loans_person_view');
    });
  });

  testWidgets('mood_insights_partner_view', (tester) async {
    // The insights fixture: Sat 17 is Great, so one day stands out.
    final db = AppDatabase(NativeDatabase.memory());
    await V3MoreFixture.moodInsights().insertInto(db);
    addTearDown(db.close);
    await _pump(
      tester,
      const V3MoodInsightsPage(hasBottomNav: false),
      overrides: moreOverrides(
        db,
        onAncyPhone: false,
        view: moreViewOf('Ancy', onAncyPhone: false),
      ),
    );
    await _show(tester, V3MoodInsightsPage.standsOutKey);
    await _capture(tester, 'mood_insights_partner_view');
  });

  testWidgets('bring_in_refusal_line', (tester) async {
    final f = V3SavingsFixtures.today();
    final drafts =
        V3BringInSamples.drafts(accountRef: V3AccountFixture.bank7781Id);
    drafts['mutual_funds'] = [
      drafts['mutual_funds']!.first.copyWith(
            who: const V3WhoPutInDraft(
              split: V3PutInSplit.setAmounts,
              rawYours: '1,30,000',
            ),
          ),
    ];
    await withClock(Clock.fixed(f.now), () async {
      await _pump(
        tester,
        _sheetHost(
          V3BringInSheet(
            initialStep: 2,
            initialPicks: V3BringInSamples.picks,
            initialDrafts: drafts,
          ),
        ),
        overrides: f.providerOverrides(),
      );
      await _show(tester, V3WhoPutInKeys.tooMuch);
      await _capture(tester, 'bring_in_refusal_line');
    });
  });

  testWidgets('spends_daily_tab_picked', (tester) async {
    final f = V3SpendFixtures.today();
    await withClock(Clock.fixed(f.now), () async {
      await _pump(
        tester,
        const V3SpendsPage(initialTab: V3SpendsTab.daily),
        overrides: [
          ...f.providerOverrides(),
          v3SpendsWhoPickProvider.overrideWith(
            () => V3SpendsWhoPickNotifier(initial: V3SpendsWhoPick.partner),
          ),
        ],
      );
      await _capture(tester, 'spends_daily_tab_picked');
    });
  });

  testWidgets('habits_person_view_empty', (tester) async {
    // Only Saba's own Gym: Ancy has no habits while he does.
    final gym = HabitsFixture.habits().where((h) => h.id == 'h_gym').toList();
    await withClock(Clock.fixed(kTimePageNow), () async {
      await _pump(
        tester,
        // Initials, not the fixture photo, which never decodes in a test.
        ProviderScope(
          overrides: [
            v3HomeHeaderProvider.overrideWithValue(
              const V3HomeHeaderData(
                viewer: V3AvatarPerson(name: 'Saba'),
                partner: V3AvatarPerson(name: 'Ancy'),
                currentUserId: V3TimeFixture.youId,
                partnerUserId: V3TimeFixture.ancyId,
              ),
            ),
          ],
          child: const V3HabitsPage(
            hasBottomNav: false,
            initialWho: V3View.partner,
          ),
        ),
        overrides: habitsOverrides(
          sources: HabitsFixture.sources(habits: gym),
        ),
      );
      await _capture(tester, 'habits_person_view_empty');
    });
  });

  testWidgets('accounts_day_one_no_pill', (tester) async {
    final f = V3AccountFixtures.dayOne(hasPartner: true);
    await withClock(Clock.fixed(f.now), () async {
      await _pump(
        tester,
        const V3AccountsAndCardsPage(hasBottomNav: false),
        overrides: f.providerOverrides(),
      );
      await _capture(tester, 'accounts_day_one_no_pill');
    });
  });
}
