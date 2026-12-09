import 'dart:typed_data';

import 'package:cove/v3/pickers/v3_day_picker.dart';
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/expenses_screen.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/features/subscriptions/emi_tracker_screen.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/features/subscriptions/subscriptions_screen.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/charts/v3_split_bars.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/v3_home_actions.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

class _FixedSavingsSource implements MoneySavingsSource {
  final MoneySavingsSnapshot snapshot;
  const _FixedSavingsSource(this.snapshot);

  @override
  MoneySavingsSnapshot savingsForMonth({
    required String month,
    required DateTime now,
  }) =>
      snapshot;
}

class _InMemoryHomeKeyStore extends HomeKeyStore {
  final Map<String, Uint8List> _keys = <String, Uint8List>{};

  @override
  Future<void> saveKey(String homeId, Uint8List key) async {
    _keys[homeId] = Uint8List.fromList(key);
  }

  @override
  Future<Uint8List?> getKey(String homeId) async => _keys[homeId];

  @override
  Future<List<String>> getAllHomeIds() async => _keys.keys.toList();
}

class _FixedShellFlag extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

class _FixedHomeId extends ActiveHomeNotifier {
  final String id;
  _FixedHomeId(this.id);

  @override
  String? build() => id;
}

class _FixedHasPartner extends ActiveHomePartnerNotifier {
  final bool value;
  _FixedHasPartner(this.value);

  @override
  bool build() => value;
}

class _FixedAuth extends AuthNotifier {
  final CoveUser user;
  _FixedAuth(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
}

class _FixedUserProfile extends UserProfileNotifier {
  final UserProfileState initial;
  _FixedUserProfile(this.initial);

  @override
  UserProfileState build() => initial;
}

class _FixedPartnerProfile extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _FixedPartnerProfile(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _FixedMonthlyBudget extends MonthlyBudgetNotifier {
  final double? initial;
  _FixedMonthlyBudget(this.initial);

  @override
  double? build() => initial;
}

class _NoopSubscriptionController extends Fake
    implements SubscriptionController {}

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

class _FakeReminderNotifier extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _StubHomeDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;

  @override
  Future<int> clearProfileActivityEvents() async => 0;

  @override
  Future<void> close() async {}
}

List<Override> _sharedHomeAndMoneyOverrides(V3MoneyFixture fixture) {
  return <Override>[
    appDatabaseProvider.overrideWithValue(_StubHomeDatabase()),
    checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    activeHomeHabitsProvider.overrideWith(
      (_) => Stream<List<LocalHabit>>.value(const <LocalHabit>[]),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWith(
      (_) => Stream<List<LocalHabitCheckin>>.value(
        const <LocalHabitCheckin>[],
      ),
    ),
    activeHomeCalendarEventsProvider.overrideWith(
      (_) => Stream<List<LocalCalendarEvent>>.value(
        const <LocalCalendarEvent>[],
      ),
    ),
    activeHomeRoutinesProvider.overrideWith(
      (_) => Stream<List<Routine>>.value(const <Routine>[]),
    ),
    activeHomeAllRoutineEventsProvider.overrideWith(
      (_) => Stream<List<RoutineEvent>>.value(const <RoutineEvent>[]),
    ),
    activeHomeListsProvider.overrideWith(
      (_) => Stream<List<LocalList>>.value(const <LocalList>[]),
    ),
    activeHomeListItemsProvider.overrideWith(
      (_, _) => Stream<List<LocalListItem>>.value(const <LocalListItem>[]),
    ),
    activeHomeAllListItemsProvider.overrideWith(
      (_) => Stream<List<LocalListItem>>.value(const <LocalListItem>[]),
    ),
    activeHomeOutboxProvider.overrideWith(
      (_) => Stream<List<LocalOutboxEvent>>.value(const <LocalOutboxEvent>[]),
    ),
    subscriptionControllerProvider.overrideWithValue(
      _NoopSubscriptionController(),
    ),
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    listControllerProvider.overrideWithValue(_NoopListController()),
  ];
}

Future<ProviderContainer> _pumpMoneyPage(
  WidgetTester tester, {
  required V3MoneyFixture fixture,
  List<Override> extraOverrides = const <Override>[],
  MoneySavingsSource? savingsSource,
  String? selectedMonth,
  Size size = const Size(393, 950),
  double textScale = 1.0,
  bool boldText = false,
  bool disableAnimations = true,
  Widget? child,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: <Override>[
      ...fixture.providerOverrides(
        savingsSource: savingsSource,
        selectedMonth: selectedMonth,
      ),
      ...extraOverrides,
    ],
  );
  addTearDown(container.dispose);

  final scaler = TextScaler.linear(textScale);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: scaler,
          boldText: boldText,
          disableAnimations: disableAnimations,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, navChild) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: scaler,
              boldText: boldText,
              disableAnimations: disableAnimations,
            ),
            child: navChild ?? const SizedBox.shrink(),
          ),
          home: child ??
              V3Shell(
                selected: V3NavPlace.money,
                onSelect: (_) {},
                onAdd: () {},
                enableAutoReport: false,
              ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void _expectNoClippedParagraphs(WidgetTester tester) {
  final paragraphs = tester.renderObjectList<RenderParagraph>(
    find.byType(RichText),
  );
  for (final paragraph in paragraphs) {
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: 'Truncated text detected: "${paragraph.text.toPlainText()}"',
    );
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    await loadCoveFonts();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    V3BudgetHeldCelebrationGate.resetTestState();
    V3BudgetHeldSeenNotifier.resetTestState();
  });

  group('V3MoneyPage — five canonical household states (rule 5)', () {
    testWidgets(
        '1. Today (486:12083, Wed 21 Oct) renders Income block, 4-tier V3SplitBars without Saved, Expenses shares, and 3-card layout without Saved so far',
        (tester) async {
      final fixture = V3MoneyFixtures.today();
      await _pumpMoneyPage(tester, fixture: fixture);

      // Header + month pill
      expect(find.byType(V3MoneyPage), findsOneWidget);
      expect(find.byKey(V3MoneyPage.monthPillKey), findsOneWidget);
      expect(find.text('October'), findsOneWidget);

      // Zero illustration / isometric artwork anywhere on Money
      expect(find.byType(V3Illustration), findsNothing);
      expect(find.byType(V3IllustrationPlaceholder), findsNothing);
      expect(find.byType(V3PrimaryIcon), findsNothing);

      // Income block
      expect(find.text('INCOME'), findsOneWidget);
      expect(find.text('PAYDAY IN'), findsOneWidget);
      expect(find.text('11 days', findRichText: true), findsOneWidget);
      expect(find.text('₹5,50,000', findRichText: true), findsOneWidget);
      expect(
        find.text('2 salaries · 1 freelance job', findRichText: true),
        findsOneWidget,
      );

      // V3SplitBars omits Saved while ZeroMoneySavingsSource returns noData
      final splitBars = tester.widget<V3SplitBars>(
        find.byKey(V3MoneyPage.incomeSplitBarsKey),
      );
      expect(
        splitBars.items.map((i) => i.label).toList(),
        equals(const <String>['Left', 'Spends', 'Loans', 'Bills']),
      );
      expect(
        tester.getSize(find.byKey(V3MoneyPage.incomeSplitBarsKey)).height,
        equals(166.0),
      );

      // Expenses block + largest-remainder percents (45% + 43% + 12% = 100%)
      expect(find.text('EXPENSES'), findsOneWidget);
      expect(find.text('₹3,23,637', findRichText: true), findsOneWidget);
      expect(find.text('45%'), findsOneWidget);
      expect(find.text('BILLS'), findsOneWidget);
      expect(find.text('43%'), findsOneWidget);
      expect(find.text('LOANS'), findsOneWidget);
      expect(find.text('12%'), findsOneWidget);
      expect(find.text('SPENDS'), findsOneWidget);

      // Status cards: 3-card reflow (SAVED SO FAR left out until Phase 6)
      expect(find.byKey(V3MoneyPage.leftToSpendCardKey), findsOneWidget);
      expect(find.byKey(V3MoneyPage.billsLeftCardKey), findsOneWidget);
      expect(find.byKey(V3MoneyPage.loanFreeCardKey), findsOneWidget);
      expect(find.byKey(V3MoneyPage.savedSoFarCardKey), findsNothing);
      expect(find.text('SAVED SO FAR'), findsNothing);

      expect(find.text('LEFT TO SPEND'), findsOneWidget);
      expect(find.text('₹11.6K', findRichText: true), findsOneWidget);
      expect(
        find.text('of ₹50K · runs out 27 Oct', findRichText: true),
        findsOneWidget,
      );

      expect(find.text('BILLS LEFT'), findsOneWidget);
      expect(find.text('₹3.6K', findRichText: true), findsOneWidget);
      expect(find.text('Car insurance, tomorrow'), findsOneWidget);

      expect(find.text('LOAN-FREE IN'), findsOneWidget);
      expect(find.text('Aug 2029', findRichText: true), findsOneWidget);
      expect(find.text('34 EMIs to go', findRichText: true), findsOneWidget);

      // Verify 3-card 2x2 grid reflow geometry: row 1 has Left to spend + Bills left,
      // row 2 has Loan-free in aligned to column 1 with matching card width.
      final leftCardRect =
          tester.getRect(find.byKey(V3MoneyPage.leftToSpendCardKey));
      final billsCardRect =
          tester.getRect(find.byKey(V3MoneyPage.billsLeftCardKey));
      final loanCardRect =
          tester.getRect(find.byKey(V3MoneyPage.loanFreeCardKey));
      expect(leftCardRect.top, closeTo(billsCardRect.top, 0.1));
      expect(loanCardRect.left, closeTo(leftCardRect.left, 0.1));
      expect(loanCardRect.width, closeTo(leftCardRect.width, 0.1));
      expect(
        loanCardRect.top,
        closeTo(leftCardRect.bottom + V3Space.gridGap, 0.5),
      );
    });

    testWidgets(
        '2. Day one (486:35677, Mon 1 Jun) renders exact copy, omits month pill, shows the money illustration, and lists all 3 START HERE steps',
        (tester) async {
      final fixture = V3MoneyFixtures.dayOne();
      await _pumpMoneyPage(tester, fixture: fixture);

      expect(find.byKey(V3MoneyPage.monthPillKey), findsNothing);
      // V3.9b: the Day one picture is the money illustration.
      expect(
        find.byWidgetPredicate((w) => w is V3Illustration && w.name == V3Art.money),
        findsOneWidget,
      );
      expect(find.byType(V3IllustrationPlaceholder), findsNothing);
      expect(find.byType(V3PrimaryIcon), findsNothing);

      expect(find.text('One look at your month'), findsOneWidget);
      expect(
        find.text('Add your pay and what goes out. Cove shows where it all goes.'),
        findsOneWidget,
      );
      expect(find.text('START HERE'), findsOneWidget);

      expect(find.byKey(V3MoneyPage.dayOneStepKey(1)), findsOneWidget);
      expect(find.text('Add your income'), findsOneWidget);
      expect(
        find.text('Salary or freelance. Cove plans around it.'),
        findsOneWidget,
      );

      expect(find.byKey(V3MoneyPage.dayOneStepKey(2)), findsOneWidget);
      expect(find.text('Add your bills'), findsOneWidget);
      expect(find.text('Rent, the cook, Wi-Fi, Netflix.'), findsOneWidget);

      expect(find.byKey(V3MoneyPage.dayOneStepKey(3)), findsOneWidget);
      expect(find.text('Add your loans'), findsOneWidget);
      expect(find.text('The EMI and how many are left.'), findsOneWidget);

      expect(find.text('Skip any step. Nothing locks.'), findsOneWidget);
    });

    testWidgets(
        '3. Missed a payment (Mon 26 Oct) renders calm Money overview without Home/Loans missed-payment banner',
        (tester) async {
      final fixture = V3MoneyFixtures.missedPayment();
      await _pumpMoneyPage(tester, fixture: fixture);

      expect(find.text('PAYDAY IN'), findsOneWidget);
      expect(find.text('6 days', findRichText: true), findsOneWidget);
      expect(find.text('₹5,50,000', findRichText: true), findsOneWidget);
      expect(find.text('₹3,33,178', findRichText: true), findsOneWidget);
      expect(find.text('₹2K', findRichText: true), findsOneWidget);
      expect(
        find.text('of ₹50K · runs out 27 Oct', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Nothing due till 2 Nov', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Mark it paid'), findsNothing);
    });

    testWidgets(
        '4. Over budget (Fri 30 Oct) renders −₹2.3K in burnt on LEFT TO SPEND with ran out 27 Oct',
        (tester) async {
      final fixture = V3MoneyFixtures.overBudget();
      await _pumpMoneyPage(tester, fixture: fixture);

      expect(find.text('PAYDAY IN'), findsOneWidget);
      expect(find.text('2 days', findRichText: true), findsOneWidget);
      expect(find.text('₹3,37,557', findRichText: true), findsOneWidget);
      expect(
        find.text('$kCoveTrueMinus₹2.3K', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('of ₹50K · ran out 27 Oct', findRichText: true),
        findsOneWidget,
      );

      final leftAmountWidget = tester.widget<CoveAmount>(
        find.descendant(
          of: find.byKey(V3MoneyPage.leftToSpendCardKey),
          matching: find.byType(CoveAmount),
        ),
      );
      expect(leftAmountWidget.amount, equals(-2340.0));
      expect(leftAmountWidget.color, equals(V3Colors.burnt));

      // Expenses hero stays ink (burnt restraint: Rule 2)
      final expensesHero = tester.widget<CoveAmount>(
        find.byKey(V3MoneyPage.expensesHeroAmountKey),
      );
      expect(expensesHero.color, equals(V3Colors.ink));
    });

    testWidgets(
        '5. Month end (Sun 1 Nov) renders November payday Today, fresh ₹50K budget, and Rent tomorrow',
        (tester) async {
      final fixture = V3MoneyFixtures.monthEnd();
      await _pumpMoneyPage(tester, fixture: fixture);

      expect(find.text('November'), findsOneWidget);
      expect(find.text('PAYDAY IN'), findsOneWidget);
      expect(find.text('Today', findRichText: true), findsOneWidget);
      expect(find.text('₹5,10,000', findRichText: true), findsOneWidget);
      expect(find.text('2 salaries', findRichText: true), findsOneWidget);
      expect(find.text('₹2,85,217', findRichText: true), findsOneWidget);
      expect(find.text('51%'), findsOneWidget);
      expect(find.text('49%'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);

      expect(find.text('₹50K', findRichText: true), findsOneWidget);
      expect(find.text('of ₹50K', findRichText: true), findsOneWidget);
      expect(find.text('Rent, tomorrow'), findsOneWidget);
      expect(find.text('Aug 2029', findRichText: true), findsOneWidget);
    });

    testWidgets(
        '6. Savings source override enables 5-bar staircase with Saved and 4-card 2x2 grid with SAVED SO FAR (+₹19K this month)',
        (tester) async {
      final fixture = V3MoneyFixtures.today();
      await _pumpMoneyPage(
        tester,
        fixture: fixture,
        savingsSource: const _FixedSavingsSource(
          MoneySavingsSnapshot(
            savedThisMonth: 19000,
            savedSoFar: 648500,
            hasData: true,
          ),
        ),
      );

      final splitBars = tester.widget<V3SplitBars>(
        find.byKey(V3MoneyPage.incomeSplitBarsKey),
      );
      expect(
        splitBars.items.map((i) => i.label).toList(),
        equals(const <String>['Left', 'Saved', 'Spends', 'Loans', 'Bills']),
      );
      expect(
        tester.getSize(find.byKey(V3MoneyPage.incomeSplitBarsKey)).height,
        equals(208.0),
      );

      expect(find.byKey(V3MoneyPage.savedSoFarCardKey), findsOneWidget);
      expect(find.text('SAVED SO FAR'), findsOneWidget);
      expect(find.text('₹6.49L', findRichText: true), findsOneWidget);
      expect(find.text('+₹19K this month', findRichText: true), findsOneWidget);

      final loanRect = tester.getRect(find.byKey(V3MoneyPage.loanFreeCardKey));
      final savedRect =
          tester.getRect(find.byKey(V3MoneyPage.savedSoFarCardKey));
      expect(loanRect.top, closeTo(savedRect.top, 0.1));
      expect(savedRect.width, closeTo(loanRect.width, 0.1));
    });
  });

  group('V3MoneyPage — Month picker & Home/Money agreement', () {
    testWidgets(
        'Month picker (V3.2j) drives Income, Split bars, Expenses, and Status cards; tapping Money tab resets to current month and scrolls to top',
        (tester) async {
      final fixture = V3MoneyFixtures.today();
      await _pumpMoneyPage(tester, fixture: fixture);

      expect(find.text('October'), findsOneWidget);
      expect(find.text('₹5,50,000', findRichText: true), findsOneWidget);
      expect(find.text('₹3,23,637', findRichText: true), findsOneWidget);

      // V3.13d: the month menu opens past months' reports; the page still
      // renders a selected month, so select September (2026-09) directly.
      ProviderScope.containerOf(tester.element(find.byType(V3MoneyPage)))
          .read(v3SelectedSpendMonthProvider.notifier)
          .selectMonth('2026-09');
      await tester.pumpAndSettle();

      // Every month-scoped number updates to September
      expect(find.text('September'), findsOneWidget);
      expect(find.text('₹5,10,000', findRichText: true), findsOneWidget);
      expect(find.text('2 salaries', findRichText: true), findsOneWidget);
      // Sept expenses: ₹46,180 spends + ₹1,39,310 loans + ₹1,45,907 bills = ₹3,31,397
      expect(find.text('₹3,31,397', findRichText: true), findsOneWidget);
      // Sept left to spend: ₹50,000 - ₹46,180 = ₹3,820 -> ₹3.8K
      expect(find.text('₹3.8K', findRichText: true), findsOneWidget);
      expect(find.text('All paid'), findsOneWidget);

      // Scroll down and re-tap Money in V3Nav -> resets to October and scrolls to 0.0
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(V3MoneyPage.pageKey),
          matching: find.byType(Scrollable),
        ),
      );
      scrollable.position.jumpTo(180.0);
      await tester.pump();
      expect(scrollable.position.pixels, closeTo(180.0, 0.5));

      await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)));
      await tester.pumpAndSettle();
      expect(find.text('October'), findsOneWidget);
      expect(find.text('₹5,50,000', findRichText: true), findsOneWidget);
      expect(scrollable.position.pixels, closeTo(0.0, 0.5));
    });

    testWidgets(
        'Home and Money agree: feeding one shared fixture to V3Home and V3MoneyPage produces matching Spent/Left, Bills left, and Loan-free numbers',
        (tester) async {
      final baseToday = V3MoneyFixtures.today();
      // Include a legacy v2 commitment-mirror expense to ensure neither Home
      // nor Money double-counts it into day-to-day spends.
      final mirrorExpense = LocalExpense(
        id: 'legacy_rent_mirror',
        homeId: baseToday.home.id,
        title: 'Rent',
        amount: 38000,
        currency: 'INR',
        paidBy: V3MoneyFixture.viewerUserId,
        splitRatio: 0.5,
        expenseDate: DateTime(2026, 10, 2, 10, 0),
        category: 'Housing • Recurring subscription renewal',
        isTransfer: false,
        createdAt: DateTime(2026, 10, 2, 10, 0),
      );
      final sharedToday = V3MoneyFixture(
        scenario: baseToday.scenario,
        now: baseToday.now,
        activeMonth: baseToday.activeMonth,
        home: baseToday.home,
        authUser: baseToday.authUser,
        viewerProfile: baseToday.viewerProfile,
        partnerProfile: baseToday.partnerProfile,
        hasPartner: baseToday.hasPartner,
        viewerAvatar: baseToday.viewerAvatar,
        partnerAvatar: baseToday.partnerAvatar,
        budgetRows: baseToday.budgetRows,
        expenses: <LocalExpense>[...baseToday.expenses, mirrorExpense],
        subscriptions: baseToday.subscriptions,
        incomes: baseToday.incomes,
        incomeAmounts: baseToday.incomeAmounts,
        incomeReceipts: baseToday.incomeReceipts,
      );

      // 1) Pump V3Home with the shared fixture
      final homeContainer = await _pumpMoneyPage(
        tester,
        fixture: sharedToday,
        extraOverrides: _sharedHomeAndMoneyOverrides(sharedToday),
        child: const V3Home(),
      );

      final homeSpent = homeContainer.read(v3SpentWidgetDataProvider);
      final homeBills = homeContainer.read(v3BillsWidgetDataProvider);
      final homeLoans = homeContainer.read(v3LoanFreeWidgetDataProvider);

      expect(find.byKey(V3SpentWidget.cardKey), findsOneWidget);
      expect(find.text('₹38.4K', findRichText: true), findsOneWidget);
      expect(find.text('of ₹50K', findRichText: true), findsOneWidget);

      expect(find.byKey(V3BillsWidget.cardKey), findsOneWidget);
      expect(
        find.text('₹3.6K left of ₹1.46L', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('CAR INSURANCE'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(V3LoanFreeWidget.cardKey),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3LoanFreeWidget.cardKey), findsOneWidget);
      expect(find.text('Aug ’29', findRichText: true), findsOneWidget);

      // 2) Pump V3MoneyPage with the EXACT same shared fixture
      final moneyContainer = await _pumpMoneyPage(
        tester,
        fixture: sharedToday,
        extraOverrides: _sharedHomeAndMoneyOverrides(sharedToday),
        child: const V3MoneyPage(),
      );

      final moneySpendTotals =
          moneyContainer.read(v3ActiveMonthSpendTotalsProvider);
      final moneySplit =
          moneyContainer.read(v3ActiveMonthOverviewSplitProvider);
      final moneyBills = moneyContainer.read(v3ActiveMonthBillsProvider);
      final moneyLoans = moneyContainer.read(v3ActiveMonthLoansProvider);

      // Exact underlying numeric agreement:
      expect(moneySpendTotals.spent, equals(homeSpent.spent));
      expect(moneySplit.others, equals(homeSpent.spent));
      expect(moneySpendTotals.budget, equals(homeSpent.budget));
      expect(
        moneySpendTotals.left,
        equals(homeSpent.budget! - homeSpent.spent),
      );
      expect(moneyBills.left, equals(homeBills.leftAmount));
      expect(moneyBills.total, equals(homeBills.totalMonthAmount));
      expect(moneyBills.nextBill?.name, equals(homeBills.nextCommitment?.name));
      expect(moneyLoans.loanFreeDate, equals(homeLoans?.lastInstalmentMonth));

      // Visible formatted numbers agree across Home and Money:
      final expectedBillsLeftText =
          '₹${formatCoveAmount(homeBills.leftAmount, compact: true)}';
      final expectedSpendLeftText = formatCoveCurrency(
        homeSpent.budget! - homeSpent.spent,
        '₹',
        compact: true,
      );
      expect(find.text(expectedSpendLeftText, findRichText: true), findsOneWidget);
      expect(find.text(expectedBillsLeftText, findRichText: true), findsOneWidget);
      expect(find.text('Car insurance, tomorrow'), findsOneWidget);
      expect(find.text('Aug 2029', findRichText: true), findsOneWidget);

      // 3) Also verify Over-budget agreement (Home ₹52.3K burnt <-> Money −₹2.3K burnt)
      final overFixture = V3MoneyFixtures.overBudget();
      await _pumpMoneyPage(
        tester,
        fixture: overFixture,
        extraOverrides: _sharedHomeAndMoneyOverrides(overFixture),
        child: const V3Home(),
      );
      expect(find.text('₹52.3K', findRichText: true), findsOneWidget);

      await _pumpMoneyPage(
        tester,
        fixture: overFixture,
        extraOverrides: _sharedHomeAndMoneyOverrides(overFixture),
        child: const V3MoneyPage(),
      );
      expect(
        find.text('$kCoveTrueMinus₹2.3K', findRichText: true),
        findsOneWidget,
      );
    });
  });

  group('V3MoneyPage — Hand-offs & navigation', () {
    testWidgets(
        'INCOME > opens V3IncomePage; EXPENSES and LEFT TO SPEND open V3SpendsPage; BILLS LEFT opens V3BillsPage; LOAN-FREE IN opens V3LoansPage; flag off keeps ExpensesScreen only: Bills and Loans always open the v3 pages (V3.4k)',
        (tester) async {
      final fixture = V3MoneyFixtures.today();
      await _pumpMoneyPage(
        tester,
        fixture: fixture,
        extraOverrides: _sharedHomeAndMoneyOverrides(fixture),
      );

      // 1. INCOME > -> V3IncomePage, then Money nav pops back to V3MoneyPage
      await tester.tap(find.text('INCOME'));
      await tester.pumpAndSettle();
      expect(find.byType(V3IncomePage), findsOneWidget);

      await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)).last);
      await tester.pumpAndSettle();
      expect(find.byType(V3IncomePage), findsNothing);
      expect(find.byType(V3MoneyPage), findsOneWidget);

      // 2. EXPENSES -> V3SpendsPage, then system pop returns to V3MoneyPage
      await tester.tap(find.byKey(V3MoneyPage.expensesBlockKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendsPage), findsOneWidget);

      Navigator.of(tester.element(find.byType(V3SpendsPage))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendsPage), findsNothing);
      expect(find.byType(V3MoneyPage), findsOneWidget);

      // 3. LEFT TO SPEND -> V3SpendsPage, then Money nav pops back to V3MoneyPage
      await tester.scrollUntilVisible(
        find.byKey(V3MoneyPage.leftToSpendCardKey),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3MoneyPage.leftToSpendCardKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendsPage), findsOneWidget);

      await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)).last);
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendsPage), findsNothing);
      expect(find.byType(V3MoneyPage), findsOneWidget);

      // 4. BILLS LEFT -> V3BillsPage (V3.4c)
      await tester.tap(find.byKey(V3MoneyPage.billsLeftCardKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3BillsPage), findsOneWidget);

      Navigator.of(tester.element(find.byType(V3BillsPage))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(V3MoneyPage), findsOneWidget);

      // 5. LOAN-FREE IN -> V3LoansPage (V3.4e), then Money nav pops back to V3MoneyPage
      await tester.scrollUntilVisible(
        find.byKey(V3MoneyPage.loanFreeCardKey),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3MoneyPage.loanFreeCardKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3LoansPage), findsOneWidget);

      await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)).last);
      await tester.pumpAndSettle();
      expect(find.byType(V3LoansPage), findsNothing);
      expect(find.byType(V3MoneyPage), findsOneWidget);

      // 6. Flag off -> openV3Expenses pushes the legacy v2 screen; openV3Bills & openV3Loans always push the v3 pages
      await withClock(Clock.fixed(fixture.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: fixture.providerOverrides(v3ShellEnabled: false),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: CoveTheme.darkTheme,
              home: Builder(
                builder: (context) => Scaffold(
                  body: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ElevatedButton(
                        onPressed: () => openV3Expenses(context),
                        child: const Text('Open legacy expenses'),
                      ),
                      ElevatedButton(
                        onPressed: () => openV3Bills(context),
                        child: const Text('Open bills'),
                      ),
                      ElevatedButton(
                        onPressed: () => openV3Loans(context),
                        child: const Text('Open loans'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open legacy expenses'));
        await tester.pumpAndSettle();
        expect(find.byType(ExpensesScreen), findsOneWidget);
        expect(find.byType(V3MoneyPage), findsNothing);

        Navigator.of(tester.element(find.byType(ExpensesScreen))).pop();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open bills'));
        await tester.pumpAndSettle();
        expect(find.byType(SubscriptionsScreen), findsNothing);
        expect(find.byType(V3BillsPage), findsOneWidget);

        Navigator.of(tester.element(find.byType(V3BillsPage))).pop();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open loans'));
        await tester.pumpAndSettle();
        expect(find.byType(EmiTrackerScreen), findsNothing);
        expect(find.byType(V3LoansPage), findsOneWidget);
      });
    });
  });

  group('V3MoneyPage — Day-one progressive row hiding & live v2 SQLite flows', () {
    testWidgets(
        'live SQLite Day-one: Add your income (v3), Add your bills (v3), and Add your loans (v3) each show as done as data appears and open normal overview when all three exist',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final seed = V3MoneyFixtures.dayOne();
      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
      await keyStore.saveKey(seed.home.id, crypto.generateHomeKey());
      await db.into(db.localHomes).insert(seed.home);

      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 950) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      await withClock(Clock.fixed(seed.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(db),
              homeKeyStoreProvider.overrideWithValue(keyStore),
              sodiumCryptoServiceProvider.overrideWithValue(crypto),
              homeClockNowProvider.overrideWithValue(seed.now),
              homeTimeZoneOffsetProvider.overrideWithValue(null),
              v3ShellProvider.overrideWith(_FixedShellFlag.new),
              activeHomeIdProvider.overrideWith(() => _FixedHomeId(seed.home.id)),
              activeHomeHasPartnerProvider.overrideWith(
                () => _FixedHasPartner(seed.hasPartner),
              ),
              authProvider.overrideWith(() => _FixedAuth(seed.authUser)),
              userProfileProvider.overrideWith(
                () => _FixedUserProfile(seed.viewerProfile),
              ),
              partnerProfileProvider.overrideWith(
                () => _FixedPartnerProfile(seed.partnerProfile),
              ),
              monthlyBudgetProvider.overrideWith(
                () => _FixedMonthlyBudget(seed.home.monthlyBudget),
              ),
              expenseControllerProvider.overrideWithValue(
                _NoopExpenseController(),
              ),
              listControllerProvider.overrideWithValue(_NoopListController()),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildV3GoldenTheme(),
              home: const V3MoneyPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Step 0: All three START HERE rows are visible.
        expect(find.byKey(V3MoneyPage.dayOneBodyKey), findsOneWidget);
        expect(find.byKey(V3MoneyPage.dayOneStepKey(1)), findsOneWidget);
        expect(find.byKey(V3MoneyPage.dayOneStepKey(2)), findsOneWidget);
        expect(find.byKey(V3MoneyPage.dayOneStepKey(3)), findsOneWidget);

        // Step 1: Tap "Add your income" -> save ₹3,20,000 monthly salary via V3AddIncomeSheet.
        await tester.tap(find.byKey(V3MoneyPage.dayOneStepKey(1)));
        await tester.pumpAndSettle();
        // V3.16f: How do you get paid? first.
        await tester.tap(
          find.byKey(V3HowDoYouGetPaidPopup.rowKey(V3HowPaid.salary)),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3AddIncomeSheet.sheetKey), findsOneWidget);

        await tester.enterText(
          find.byKey(V3AddIncomeSheet.amountInputKey),
          '320000',
        );
        await tester.pump();

        final incomeSheetScroll = find.descendant(
          of: find.byKey(V3AddIncomeSheet.sheetKey),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.byKey(V3AddIncomeSheet.saveButtonKey),
          180,
          scrollable: incomeSheetScroll.first,
        );
        await tester.tap(find.byKey(V3AddIncomeSheet.saveButtonKey));
        await tester.pumpAndSettle();

        // V3.12h: income shows as done; the button moves to bills.
        expect(find.byKey(V3MoneyPage.dayOneBodyKey), findsOneWidget);
        expect(find.byKey(V3MoneyPage.dayOneStepKey(1)), findsOneWidget);
        expect(find.text('Done'), findsOneWidget);
        expect(find.text('STEP 2 OF 3', findRichText: true), findsOneWidget);
        expect(find.byKey(V3MoneyPage.dayOneStepKey(2)), findsOneWidget);
        expect(find.byKey(V3MoneyPage.dayOneStepKey(3)), findsOneWidget);

        // Step 2: Tap "Add your bills" -> save ₹38,000 monthly bill ("Rent") via V3BillSheet.
        await tester.tap(find.byKey(V3MoneyPage.dayOneStepKey(2)));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BillSheet.sheetKey), findsOneWidget);
        expect(find.text('New monthly bill'), findsOneWidget);

        await tester.enterText(
          find.byKey(V3BillSheet.nameInputKey),
          'Rent',
        );
        await tester.enterText(
          find.byKey(V3BillSheet.amountInputKey),
          '38000',
        );
        await tester.pump();

        final billSheetScroll = find.descendant(
          of: find.byKey(V3BillSheet.sheetKey),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.byKey(V3BillSheet.saveButtonKey),
          180,
          scrollable: billSheetScroll.first,
        );
        await tester.tap(find.byKey(V3BillSheet.saveButtonKey));
        await tester.pumpAndSettle();

        // Income and bills done; loans is the button.
        expect(find.byKey(V3MoneyPage.dayOneBodyKey), findsOneWidget);
        expect(find.text('Done'), findsNWidgets(2));
        expect(find.text('STEP 3 OF 3', findRichText: true), findsOneWidget);
        expect(find.byKey(V3MoneyPage.dayOneStepKey(3)), findsOneWidget);

        // Step 3: Tap "Add your loans" -> save ₹45,000 loan ("Home loan", 24 EMIs, 0 paid, due 10th) via V3LoanSheet (`V3.4h`).
        await withClock(
          Clock.fixed(seed.now.add(const Duration(seconds: 5))),
          () async {
            await tester.tap(find.byKey(V3MoneyPage.dayOneStepKey(3)));
            await tester.pumpAndSettle();
            expect(find.byKey(V3LoanSheet.sheetKey), findsOneWidget);
            expect(find.text('New loan'), findsOneWidget);

            await tester.enterText(
              find.byKey(V3LoanSheet.nameInputKey),
              'Home loan',
            );
            await tester.enterText(
              find.byKey(V3LoanSheet.amountInputKey),
              '45000',
            );
            await tester.pump();

            final loanSheetScroll = find.descendant(
              of: find.byKey(V3LoanSheet.sheetKey),
              matching: find.byType(Scrollable),
            );
            await tester.scrollUntilVisible(
              find.byKey(V3LoanSheet.dueOnRowKey),
              180,
              scrollable: loanSheetScroll.first,
            );
            await tester.tap(find.byKey(V3LoanSheet.dueOnRowKey));
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(V3DayOfMonthPicker.dayKey(10)));
            await tester.pumpAndSettle();

            await tester.scrollUntilVisible(
              find.byKey(V3LoanSheet.saveButtonKey),
              220,
              scrollable: loanSheetScroll.first,
            );
            await tester.tap(find.byKey(V3LoanSheet.saveButtonKey));
            await tester.pumpAndSettle();
          },
        );

        // All three now have data -> transitions to normal Money overview!
        expect(find.byKey(V3MoneyPage.dayOneBodyKey), findsNothing);
        expect(find.byKey(V3MoneyPage.incomeBlockKey), findsOneWidget);
        expect(find.byKey(V3MoneyPage.expensesBlockKey), findsOneWidget);
        expect(find.text('₹3,20,000', findRichText: true), findsOneWidget);
        expect(find.text('₹83,000', findRichText: true), findsOneWidget);
        expect(find.text('Rent, 5 Jun', findRichText: true), findsOneWidget);
        expect(find.text('24 EMIs to go', findRichText: true), findsOneWidget);
      });

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 4));
      await db.close();
    });
  });

  group('V3MoneyPage — Accessibility & responsive widths', () {
    testWidgets(
        'all interactive targets meet >= 48x48dp floor and 200% text scale + Bold Text has zero overflow or clipped text across 320 / 411 / 840dp',
        (tester) async {
      // 1. Hit target check on Today
      await _pumpMoneyPage(
        tester,
        fixture: V3MoneyFixtures.today(),
      );
      for (final key in <Key>[
        V3MoneyPage.monthPillKey,
        V3MoneyPage.expensesBlockKey,
        V3MoneyPage.leftToSpendCardKey,
        V3MoneyPage.billsLeftCardKey,
        V3MoneyPage.loanFreeCardKey,
      ]) {
        final sz = tester.getSize(find.byKey(key));
        expect(sz.width, greaterThanOrEqualTo(V3Size.minTapTarget));
        expect(sz.height, greaterThanOrEqualTo(V3Size.minTapTarget));
      }

      // 2. Hit target check on Day one
      await _pumpMoneyPage(
        tester,
        fixture: V3MoneyFixtures.dayOne(),
      );
      for (final step in <int>[1, 2, 3]) {
        final sz = tester.getSize(find.byKey(V3MoneyPage.dayOneStepKey(step)));
        expect(sz.width, greaterThanOrEqualTo(V3Size.minTapTarget));
        expect(sz.height, greaterThanOrEqualTo(V3Size.minTapTarget));
      }

      // 3. 200% text scale + Bold Text across 320 / 411 / 840dp
      for (final width in <double>[320.0, 411.0, 840.0]) {
        for (final fixture in <V3MoneyFixture>[
          V3MoneyFixtures.today(),
          V3MoneyFixtures.dayOne(),
          V3MoneyFixtures.overBudget(),
          V3MoneyFixtures.monthEnd(),
          V3MoneyFixtures.incomeBelowBills(),
        ]) {
          await _pumpMoneyPage(
            tester,
            fixture: fixture,
            size: Size(width, 960),
            textScale: 2.0,
            boldText: true,
          );
          expect(tester.takeException(), isNull);
          _expectNoClippedParagraphs(tester);
        }
      }
    });
  });

  group('V3.13a — Spends, not Others (change 26)', () {
    testWidgets('graph and Expenses split say Spends, on screen and to a screen reader',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await _pumpMoneyPage(tester, fixture: V3MoneyFixtures.today());
        final bars = tester.widget<V3SplitBars>(
          find.byKey(V3MoneyPage.incomeSplitBarsKey),
        );
        expect(bars.items.map((i) => i.label), contains('Spends'));
        expect(bars.items.map((i) => i.label), isNot(contains('Others')));
        expect(find.text('SPENDS'), findsOneWidget);
        expect(find.text('OTHER'), findsNothing);
        expect(
          find.bySemanticsLabel(RegExp(r'^Where the income went: .*Spends ₹')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp(r'^Expenses: .*Spends 12%\.$')),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(RegExp(r'\bOthers?\b')), findsNothing);
      } finally {
        handle.dispose();
      }
    });
  });
}
