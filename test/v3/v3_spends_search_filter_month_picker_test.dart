import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/reports/v3_month_report_sheet.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

LocalExpense _makeExp({
  required String id,
  required DateTime date,
  required String title,
  required String category,
  required double amount,
  bool byViewer = true,
  String paymentMethod = 'upi',
  String? notes,
  bool isTransfer = false,
}) {
  final catField = (notes != null && notes.isNotEmpty)
      ? '$category • $notes'
      : category;
  return LocalExpense(
    id: id,
    homeId: V3SpendFixture.homeId,
    title: title,
    amount: amount,
    currency: 'INR',
    paidBy: byViewer
        ? V3SpendFixture.viewerUserId
        : V3SpendFixture.partnerUserId,
    splitRatio: 0.5,
    expenseDate: date,
    category: catField,
    paymentMethod: paymentMethod,
    isTransfer: isTransfer,
    createdAt: date,
  );
}

/// Builds a multi-month fixture augmenting [V3SpendFixtures.today] with the
/// exact September (`5` Fuel `"Auto"` spends = `₹1,040` inside `₹46,180`) and
/// August (`6` Fuel `"Auto"` spends = `₹1,310` inside `₹51,200`) records shown
/// in Figma `486:14166` (`Search ('auto')`) and `486:14713` (`Month picker`).
V3SpendFixture buildSearchAndHistoryFixture() {
  final base = V3SpendFixtures.today();

  // Replace sep_8 (`Petrol and cab rides` ₹4,300) with 5 Fuel Auto spends = ₹1,040
  // + 1 Petrol spend = ₹3,260 so September still totals ₹46,180 (`₹3,820 under budget`)
  // and has 5 `"Auto"` Fuel spends totalling `₹1,040` as in `486:14217`.
  final updatedExpenses = <LocalExpense>[
    for (final e in base.expenses)
      if (e.id != 'sep_8') e,
    _makeExp(
      id: 'sep_auto_1',
      date: DateTime(2026, 9, 4, 9, 0),
      title: 'Auto',
      category: 'Fuel',
      amount: 180,
      paymentMethod: 'cash',
    ),
    _makeExp(
      id: 'sep_auto_2',
      date: DateTime(2026, 9, 9, 10, 0),
      title: 'Auto to station',
      category: 'Fuel',
      amount: 220,
      paymentMethod: 'cash',
    ),
    _makeExp(
      id: 'sep_auto_3',
      date: DateTime(2026, 9, 14, 11, 0),
      title: 'Auto',
      category: 'Fuel',
      amount: 190,
      paymentMethod: 'cash',
    ),
    _makeExp(
      id: 'sep_auto_4',
      date: DateTime(2026, 9, 19, 12, 0),
      title: 'Auto',
      category: 'Fuel',
      amount: 210,
      paymentMethod: 'cash',
    ),
    _makeExp(
      id: 'sep_auto_5',
      date: DateTime(2026, 9, 24, 15, 0),
      title: 'Auto home',
      category: 'Fuel',
      amount: 240,
      paymentMethod: 'cash',
    ),
    _makeExp(
      id: 'sep_petrol_rest',
      date: DateTime(2026, 9, 20, 9, 30),
      title: 'Petrol',
      category: 'Fuel',
      amount: 3260,
      paymentMethod: 'card',
    ),
    // August: ₹51,200 total (`₹1,200 over budget` vs ₹50,000), including 6 `"Auto"`
    // Fuel spends = `₹1,310` (`486:14218`).
    _makeExp(
      id: 'aug_auto_1',
      date: DateTime(2026, 8, 3, 9, 0),
      title: 'Auto',
      category: 'Fuel',
      amount: 200,
      paymentMethod: 'cash',
    ),
    _makeExp(
      id: 'aug_auto_2',
      date: DateTime(2026, 8, 8, 9, 30),
      title: 'Auto',
      category: 'Fuel',
      amount: 220,
      paymentMethod: 'cash',
    ),
    _makeExp(
      id: 'aug_auto_3',
      date: DateTime(2026, 8, 12, 11, 0),
      title: 'Auto to clinic',
      category: 'Fuel',
      amount: 250,
      paymentMethod: 'cash',
    ),
    _makeExp(
      id: 'aug_auto_4',
      date: DateTime(2026, 8, 17, 14, 0),
      title: 'Auto',
      category: 'Fuel',
      amount: 190,
      paymentMethod: 'cash',
    ),
    _makeExp(
      id: 'aug_auto_5',
      date: DateTime(2026, 8, 22, 16, 0),
      title: 'Auto',
      category: 'Fuel',
      amount: 210,
      paymentMethod: 'cash',
    ),
    _makeExp(
      id: 'aug_auto_6',
      date: DateTime(2026, 8, 28, 18, 0),
      title: 'Auto',
      category: 'Fuel',
      amount: 240,
      paymentMethod: 'cash',
    ),
    _makeExp(
      id: 'aug_rest',
      date: DateTime(2026, 8, 15, 19, 0),
      title: 'Weekend in Coorg and household spends',
      category: 'Travel',
      amount: 49890,
      byViewer: false,
      paymentMethod: 'card',
    ),
  ];

  final budgetRows = <LocalBudgetMonth>[
    LocalBudgetMonth(
      homeId: V3SpendFixture.homeId,
      month: '2026-08',
      total: 50000,
      categoryJson:
          encodeBudgetCategoryMap(V3SpendFixtures.defaultOctoberCategoryBudgets),
      updatedAt: DateTime.utc(2026, 8, 1, 9, 0),
      updatedBy: V3SpendFixture.viewerUserId,
    ),
    ...base.budgetRows,
  ];

  return V3SpendFixture(
    scenario: base.scenario,
    now: base.now,
    activeMonth: base.activeMonth,
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: budgetRows,
    expenses: updatedExpenses,
    subscriptions: base.subscriptions,
  );
}

void _assertNoTextEllipsis(WidgetTester tester) {
  for (final element in find.byType(RichText).evaluate()) {
    final richText = element.widget as RichText;
    expect(
      richText.overflow,
      isNot(equals(TextOverflow.ellipsis)),
      reason:
          'Unexpected TextOverflow.ellipsis on ${richText.text.toPlainText()}',
    );
  }
}

Future<ProviderContainer> _pumpInteractiveShell(
  WidgetTester tester, {
  required V3SpendFixture fixture,
  List<Override> extraOverrides = const <Override>[],
  Size size = const Size(393, 852),
  double textScale = 1.0,
  bool boldText = false,
  V3NavPlace initialPlace = V3NavPlace.money,
  V3SpendsTab initialSpendsTab = V3SpendsTab.categories,
  Widget? customHome,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: <Override>[
      ...fixture.providerOverrides(),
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
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, navChild) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: scaler,
              boldText: boldText,
              disableAnimations: true,
            ),
            child: navChild ?? const SizedBox.shrink(),
          ),
          home: customHome ??
              _StatefulTestV3ShellHost(
                initialPlace: initialPlace,
                initialSpendsTab: initialSpendsTab,
              ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

class _StatefulTestV3ShellHost extends StatefulWidget {
  final V3NavPlace initialPlace;
  final V3SpendsTab initialSpendsTab;

  const _StatefulTestV3ShellHost({
    required this.initialPlace,
    required this.initialSpendsTab,
  });

  @override
  State<_StatefulTestV3ShellHost> createState() =>
      _StatefulTestV3ShellHostState();
}

class _StatefulTestV3ShellHostState extends State<_StatefulTestV3ShellHost> {
  late V3NavPlace _selected = widget.initialPlace;

  void _selectPlace(BuildContext context, V3NavPlace place) {
    if (place == V3NavPlace.money) {
      ProviderScope.containerOf(
        context,
        listen: false,
      ).read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
    }
    setState(() => _selected = place);
  }

  @override
  Widget build(BuildContext context) {
    if (_selected == V3NavPlace.money) {
      return V3SpendsPage(
        initialTab: widget.initialSpendsTab,
        onSelectNavPlace: (place) => _selectPlace(context, place),
      );
    }
    return V3Shell(
      selected: _selected,
      initialSpendsTab: widget.initialSpendsTab,
      onSelect: (place) => _selectPlace(context, place),
      onAdd: () {},
    );
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadCoveFonts();
  });

  group('Pure search matching, ordering, filters & combinations (V3.2j items 1, 2, 5)', () {
    test('matches title, note, category, and formatted/plain/rupee/paise amounts case- and apostrophe-insensitively', () {
      final fixture = buildSearchAndHistoryFixture();
      final toit = fixture.expenses.firstWhere((e) => e.id == 's35');
      final diwaliGifts = fixture.expenses.firstWhere((e) => e.id == 's37');
      final namdhariOct = fixture.expenses.firstWhere((e) => e.id == 's38');
      final paiseExp = _makeExp(
        id: 'paise_1',
        date: DateTime(2026, 10, 19, 14, 0),
        title: 'Filter coffee',
        category: 'Eating out',
        amount: 145.50,
        notes: 'With Amma at MTR',
      );
      final customCatExp = _makeExp(
        id: 'custom_1',
        date: DateTime(2026, 10, 18, 20, 0),
        title: 'Indie concert',
        category: 'Entertainment',
        amount: 1850,
      );

      // 1. Title (case + curly/straight apostrophe)
      expect(matchesSpendSearchQuery(toit, 'toit'), isTrue);
      expect(matchesSpendSearchQuery(toit, 'TOIT'), isTrue);
      expect(matchesSpendSearchQuery(namdhariOct, "namdhari's"), isTrue);
      expect(matchesSpendSearchQuery(namdhariOct, 'namdhari’s'), isTrue);

      // 2. Note (` • Friday drinks with Ria`, ` • Silk saree and a watch`)
      expect(matchesSpendSearchQuery(toit, 'ria'), isTrue);
      expect(matchesSpendSearchQuery(toit, 'friday drinks'), isTrue);
      expect(matchesSpendSearchQuery(diwaliGifts, 'silk saree'), isTrue);
      expect(matchesSpendSearchQuery(paiseExp, 'mtr'), isTrue);

      // 3. Category (canonical & custom)
      expect(matchesSpendSearchQuery(toit, 'eating out'), isTrue);
      expect(matchesSpendSearchQuery(diwaliGifts, 'gifts'), isTrue);
      expect(matchesSpendSearchQuery(customCatExp, 'entertainment'), isTrue);

      // 4. Amount (Indian-grouped, plain digits, ₹-prefixed, and paise)
      expect(matchesSpendSearchQuery(diwaliGifts, '2,491'), isTrue);
      expect(matchesSpendSearchQuery(diwaliGifts, '2491'), isTrue);
      expect(matchesSpendSearchQuery(diwaliGifts, '₹2,491'), isTrue);
      expect(matchesSpendSearchQuery(diwaliGifts, '₹2491'), isTrue);
      expect(matchesSpendSearchQuery(paiseExp, '145.5'), isTrue);
      expect(matchesSpendSearchQuery(paiseExp, '145.50'), isTrue);
      expect(matchesSpendSearchQuery(paiseExp, '₹145.50'), isTrue);

      // 5. Multi-token match (`toit 620`, `gifts watch`) and non-match
      expect(matchesSpendSearchQuery(toit, 'toit 620'), isTrue);
      expect(matchesSpendSearchQuery(diwaliGifts, 'gifts watch'), isTrue);
      expect(matchesSpendSearchQuery(toit, 'zzzz_nomatch'), isFalse);
    });

    test('computeSpendSearchResults orders newest-first, builds Earlier past-month summaries, and expands across all months when active month has 0 matches', () {
      final fixture = buildSearchAndHistoryFixture();

      // 1. Query "auto" in October -> 4 October rows newest-first + Earlier (September & August)
      final autoRes = computeSpendSearchResults(
        allExpenses: fixture.expenses,
        query: 'auto',
        filter: const V3SpendFilter(),
        viewedMonth: '2026-10',
        now: fixture.now,
        currentUserId: V3SpendFixture.viewerUserId,
        partnerLabel: 'Ancy',
      );
      expect(autoRes.expandedToAllMonths, isFalse);
      expect(autoRes.matches.map((e) => e.id).toList(), <String>[
        's39', // 21 Oct ₹500
        's31', // 18 Oct ₹164
        's27', // 16 Oct ₹236
        's11', // 6 Oct ₹300
      ]);
      expect(autoRes.total, 1200.0);
      expect(autoRes.summaryLine, '4 spends · ₹1,200 · all by you');
      expect(autoRes.earlierRightCaption, '“auto” in past months');
      expect(autoRes.earlierMonths.length, 2);
      expect(autoRes.earlierMonths[0].month, '2026-09');
      expect(autoRes.earlierMonths[0].monthTitle, 'September');
      expect(autoRes.earlierMonths[0].subline, '5 spends · Fuel');
      expect(autoRes.earlierMonths[0].total, 1040.0);
      expect(autoRes.earlierMonths[1].month, '2026-08');
      expect(autoRes.earlierMonths[1].monthTitle, 'August');
      expect(autoRes.earlierMonths[1].subline, '6 spends · Fuel');
      expect(autoRes.earlierMonths[1].total, 1310.0);

      // 2. Query "Goa" (exists only in September, 0 in October) -> automatically surfaces September rows!
      final goaRes = computeSpendSearchResults(
        allExpenses: fixture.expenses,
        query: 'Goa',
        filter: const V3SpendFilter(),
        viewedMonth: '2026-10',
        now: fixture.now,
        currentUserId: V3SpendFixture.viewerUserId,
        partnerLabel: 'Ancy',
      );
      expect(goaRes.expandedToAllMonths, isTrue);
      expect(goaRes.matches.map((e) => e.id).toList(), <String>[
        'sep_4', // 12 Sep 19:20 ₹3,100
        'sep_3', // 12 Sep 14:00 ₹6,800
      ]);
      expect(goaRes.total, 9900.0);
      expect(goaRes.summaryLine, '2 spends · ₹9,900');
      expect(goaRes.dayGroups.single.headerLabel, '12 SEP');

      // 3. Query "842" (September Namdhari's amount) -> matches across months
      final amtRes = computeSpendSearchResults(
        allExpenses: fixture.expenses,
        query: '842',
        filter: const V3SpendFilter(),
        viewedMonth: '2026-10',
        now: fixture.now,
        currentUserId: V3SpendFixture.viewerUserId,
        partnerLabel: 'Ancy',
      );
      expect(amtRes.matches.single.id, 'sep_12');

      // 4. Empty result -> "0 spends · ₹0" and empty lists
      final emptyRes = computeSpendSearchResults(
        allExpenses: fixture.expenses,
        query: 'nonexistent_item_99999',
        filter: const V3SpendFilter(),
        viewedMonth: '2026-10',
        now: fixture.now,
        currentUserId: V3SpendFixture.viewerUserId,
        partnerLabel: 'Ancy',
      );
      expect(emptyRes.matches, isEmpty);
      expect(emptyRes.earlierMonths, isEmpty);
      expect(emptyRes.summaryLine, '0 spends · ₹0');
    });

    test('each filter dimension (who, category, how, month, date range, amount range) and combinations filter accurately and exclude transfers/mirrors', () {
      final base = buildSearchAndHistoryFixture();
      final withExcluded = <LocalExpense>[
        ...base.expenses,
        _makeExp(
          id: 'transfer_ignored',
          date: DateTime(2026, 10, 20, 12, 0),
          title: 'Settlement transfer',
          category: 'Fuel',
          amount: 500,
          paymentMethod: 'upi',
          isTransfer: true,
        ),
        _makeExp(
          id: 'emi_mirror_ignored',
          date: DateTime(2026, 10, 20, 13, 0),
          title: 'Loan EMI mirror',
          category: 'Fuel',
          amount: 500,
          paymentMethod: 'upi',
          notes: 'EMI payment via Auto',
        ),
      ];

      // 1. Who = You
      final youOnly = filterAndSearchSpends(
        expenses: withExcluded,
        filter: const V3SpendFilter(who: V3SpendWhoFilter.you),
        viewedMonth: '2026-10',
        now: base.now,
        currentUserId: V3SpendFixture.viewerUserId,
      );
      expect(youOnly.length, 16);
      expect(
        youOnly.fold<double>(0.0, (s, e) => s + e.amount),
        21560.0,
      );

      // 2. Who = Partner (Ancy)
      final ancyOnly = filterAndSearchSpends(
        expenses: withExcluded,
        filter: const V3SpendFilter(who: V3SpendWhoFilter.partner),
        viewedMonth: '2026-10',
        now: base.now,
        currentUserId: V3SpendFixture.viewerUserId,
      );
      expect(ancyOnly.length, 23);
      expect(
        ancyOnly.fold<double>(0.0, (s, e) => s + e.amount),
        16860.0,
      );

      // 3. Category = Eating out
      final eatingOut = filterAndSearchSpends(
        expenses: withExcluded,
        filter: const V3SpendFilter(category: 'Eating out'),
        viewedMonth: '2026-10',
        now: base.now,
        currentUserId: V3SpendFixture.viewerUserId,
      );
      expect(eatingOut.length, 9);
      expect(eatingOut.fold<double>(0.0, (s, e) => s + e.amount), 4350.0);

      // 4. Paid with = Bank transfer
      final bankTransfers = filterAndSearchSpends(
        expenses: withExcluded,
        filter: const V3SpendFilter(paymentMethod: 'bank_transfer'),
        viewedMonth: '2026-10',
        now: base.now,
        currentUserId: V3SpendFixture.viewerUserId,
      );
      expect(bankTransfers.map((e) => e.id).toList(), <String>['s38', 's18']);

      // 5. Month = Any month + Category = Fuel
      final allFuel = filterAndSearchSpends(
        expenses: withExcluded,
        filter: const V3SpendFilter(
          category: 'Fuel',
          monthMode: V3SpendSpendMonthAnyHelper.any,
        ),
        viewedMonth: '2026-10',
        now: base.now,
        currentUserId: V3SpendFixture.viewerUserId,
      );
      // 6 in Oct + 6 in Sep + 6 in Aug = 18 (transfers & EMI mirrors excluded!)
      expect(allFuel.length, 18);

      // 6. Date range (`10 Oct`..`18 Oct`) + Amount range (`₹200`..`₹600`) + Who = You
      final combo = V3SpendFilter(
        who: V3SpendWhoFilter.you,
        startDate: DateTime(2026, 10, 10),
        endDate: DateTime(2026, 10, 18),
        minAmount: 200,
        maxAmount: 600,
      );
      final comboMatches = filterAndSearchSpends(
        expenses: withExcluded,
        filter: combo,
        viewedMonth: '2026-10',
        now: base.now,
        currentUserId: V3SpendFixture.viewerUserId,
      );
      // Matches in 10..18 Oct by You between ₹200..₹600:
      // s28 (17 Oct ₹440), s27 (16 Oct ₹236), s19 (12 Oct ₹490), s17 (10 Oct ₹400)
      expect(
        comboMatches.map((e) => e.id).toList(),
        <String>['s28', 's27', 's19', 's17'],
      );

      // Verify removable chips have zero em/en dashes (Rule 1).
      final chips = combo.buildRemovableChips(
        viewedMonth: '2026-10',
        partnerLabel: 'Ancy',
        now: base.now,
      );
      expect(
        chips.map((c) => c.label).toList(),
        <String>['You', '10 Oct to 18 Oct', '₹200 to ₹600'],
      );
      for (final chip in chips) {
        expect(chip.label.contains('—'), isFalse);
        expect(chip.label.contains('–'), isFalse);
      }
    });
  });

  group('Month picker rules & V3.2a historical budget preservation (V3.2j items 3 & 5)', () {
    test('current month is never blank (Day one), future months are excluded, and past months keep their own budget when this month changes', () async {
      // 1. Day one (`1 Jun 2026`, zero spends, no budget) -> offers `June` (`2026-06`).
      final dayOne = V3SpendFixtures.dayOne();
      final dayOneItems = computeMonthPickerItems(
        expenses: dayOne.expenses,
        budgetRows: dayOne.budgetRows,
        now: dayOne.now,
      );
      expect(dayOneItems.length, 1);
      expect(dayOneItems.single.month, '2026-06');
      expect(dayOneItems.single.title, 'June');
      expect(dayOneItems.single.isCurrentMonth, isTrue);
      expect(dayOneItems.single.statusLine, 'Now · day 1');

      // 2. Future months (`2026-11`, `2026-12`) are excluded even if future rows exist.
      final now = DateTime(2026, 10, 21, 18, 30);
      final withFuture = computeMonthPickerItems(
        expenses: <LocalExpense>[
          _makeExp(
            id: 'future_exp',
            date: DateTime(2026, 11, 5, 10, 0),
            title: 'Future flight',
            category: 'Travel',
            amount: 8000,
          ),
          _makeExp(
            id: 'sep_exp',
            date: DateTime(2026, 9, 10, 10, 0),
            title: 'September groceries',
            category: 'Groceries',
            amount: 12000,
          ),
        ],
        budgetRows: <LocalBudgetMonth>[
          LocalBudgetMonth(
            homeId: V3SpendFixture.homeId,
            month: '2026-12',
            total: 70000,
            categoryJson: '{}',
            updatedAt: DateTime.utc(2026, 10, 1),
            updatedBy: V3SpendFixture.viewerUserId,
          ),
        ],
        now: now,
      );
      expect(
        withFuture.map((m) => m.month).toList(),
        <String>['2026-10', '2026-09'],
      );

      // 3. Real Drift SQLite + BudgetMonthsController: editing October's budget
      // leaves September's historical budget (`₹42,000`) completely untouched!
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final store = LocalStateStoreImpl(db);
      final homeId = V3SpendFixture.homeId;
      await db.into(db.localHomes).insert(
            LocalHomesCompanion.insert(
              id: homeId,
              name: 'Our home',
              createdAt: DateTime.utc(2026, 6, 1),
              createdBy: V3SpendFixture.viewerUserId,
            ),
          );

      final container = ProviderContainer(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(db),
          localStateStoreProvider.overrideWithValue(store),
          homeClockNowProvider.overrideWithValue(now),
          v3ShellProvider.overrideWith(() => _TestShellFlagNotifier(true)),
          activeHomeIdProvider.overrideWith(() => _TestActiveHomeId(homeId)),
          authProvider.overrideWith(() => _TestAuthNotifier()),
          userProfileProvider.overrideWith(() => _TestUserProfileNotifier()),
          partnerProfileProvider.overrideWith(
            () => _TestPartnerProfileNotifier(),
          ),
          monthlyBudgetProvider.overrideWith(
            () => _TestMonthlyBudgetNotifier(),
          ),
          coveEmitActionProvider.overrideWithValue(({
            required String eventType,
            required Map<String, dynamic> payload,
            String? targetHomeId,
          }) async {
            await store.applyEvent(
              homeId: targetHomeId ?? homeId,
              eventType: eventType,
              payload: payload,
              timestamp: DateTime.parse(
                (payload['updated_at'] ?? payload['deleted_at']) as String,
              ),
              authorId: V3SpendFixture.viewerUserId,
            );
          }),
        ],
      );
      addTearDown(container.dispose);

      final expSub = container.listen(activeHomeExpensesProvider, (_, _) {});
      final budSub =
          container.listen(activeHomeBudgetMonthsProvider, (_, _) {});
      final homeSub = container.listen(activeHomeProvider, (_, _) {});
      addTearDown(expSub.close);
      addTearDown(budSub.close);
      addTearDown(homeSub.close);
      await pumpEventQueue();

      // Insert a September spend (`₹39,000`) and an October spend (`₹18,000`).
      await store.applyEvent(
        homeId: homeId,
        eventType: 'expense_logged',
        timestamp: DateTime.utc(2026, 9, 15, 10, 0),
        authorId: V3SpendFixture.viewerUserId,
        payload: <String, dynamic>{
          'id': 'hist_sep_1',
          'home_id': homeId,
          'title': 'September living',
          'amount': 39000.0,
          'currency': 'INR',
          'paid_by': V3SpendFixture.viewerUserId,
          'split_ratio': 0.5,
          'expense_date': DateTime(2026, 9, 15, 10, 0).toIso8601String(),
          'category': 'Groceries',
          'payment_method': 'upi',
        },
      );
      await store.applyEvent(
        homeId: homeId,
        eventType: 'expense_logged',
        timestamp: DateTime.utc(2026, 10, 10, 10, 0),
        authorId: V3SpendFixture.viewerUserId,
        payload: <String, dynamic>{
          'id': 'hist_oct_1',
          'home_id': homeId,
          'title': 'October living',
          'amount': 18000.0,
          'currency': 'INR',
          'paid_by': V3SpendFixture.viewerUserId,
          'split_ratio': 0.5,
          'expense_date': DateTime(2026, 10, 10, 10, 0).toIso8601String(),
          'category': 'Groceries',
          'payment_method': 'upi',
        },
      );

      final budgetCtrl = container.read(budgetMonthsControllerProvider);
      // September had a ₹42,000 budget (`₹3,000 under budget`).
      await budgetCtrl.setMonthBudget(
        month: '2026-09',
        total: 42000,
        categories: const <String, double>{'Groceries': 10000},
        nowOverride: DateTime.utc(2026, 9, 1, 9, 0),
      );
      // October changes its budget to ₹65,000.
      await budgetCtrl.setMonthBudget(
        month: '2026-10',
        total: 65000,
        categories: const <String, double>{'Groceries': 16000},
        nowOverride: DateTime.utc(2026, 10, 21, 12, 0),
      );

      // Let Drift watch streams emit into the active listeners.
      await pumpEventQueue();

      final pickerItems = container.read(v3MonthPickerItemsProvider);
      expect(pickerItems.map((e) => e.month).toList(), <String>[
        '2026-10',
        '2026-09',
      ]);

      final octItem = pickerItems[0];
      final sepItem = pickerItems[1];
      expect(octItem.budget.effectiveTotal, 65000.0);
      expect(sepItem.budget.effectiveTotal, 42000.0);
      expect(sepItem.budget.categoryBudget('Groceries'), 10000.0);
      expect(sepItem.statusLine, '₹3,000 under budget');
      expect(sepItem.statusTone, MonthPickerStatusTone.good);
    });
  });

  group('Widget flows — Search, Filter on All tab, Month picker & Money tab reset', () {
    testWidgets(
        'Search page opens from header, debounces input, searches across months, shows Earlier, clears, and navigates back',
        (tester) async {
      final fixture = buildSearchAndHistoryFixture();
      await _pumpInteractiveShell(tester, fixture: fixture);

      // Open Search from Spends header button.
      await tester.tap(find.byKey(V3SpendsPage.searchButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsSearchPage.pageKey), findsOneWidget);
      expect(find.text('39 spends · ₹38,420', findRichText: true), findsOneWidget);

      // Enter 'auto' -> debounced (`180ms` default): before 180ms still 39 spends, after 180ms -> 4 spends!
      await tester.enterText(find.byKey(V3SpendsSearchPage.textFieldKey), 'auto');
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('39 spends · ₹38,420', findRichText: true), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();
      expect(
        find.text('4 spends · ₹1,200 · all by you', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Auto to the market', findRichText: true), findsOneWidget);
      expect(find.text('Earlier'), findsOneWidget);
      expect(find.text('“auto” in past months', findRichText: true), findsOneWidget);
      expect(find.text('September', findRichText: true), findsOneWidget);
      expect(find.text('5 spends · Fuel', findRichText: true), findsOneWidget);

      // Tapping September under Earlier switches month scope to September (`5 spends · ₹1,040`).
      final searchScroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(V3SpendsSearchPage.pageKey),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      searchScroll.position.jumpTo(searchScroll.position.maxScrollExtent);
      await tester.pump();
      await tester.tap(
        find.byKey(V3SpendsSearchPage.earlierMonthRowKey('2026-09')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('5 spends · ₹1,040 · all by you', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Auto to station', findRichText: true), findsOneWidget);

      // Clear resets query immediately; scroll back to top first so the search bar is visible.
      searchScroll.position.jumpTo(0.0);
      await tester.pump();
      await tester.tap(find.byKey(V3SpendsSearchPage.clearButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsSearchPage.clearButtonKey), findsNothing);

      // Search a non-existent string -> empty result `'0 spends · ₹0'`.
      await tester.enterText(
        find.byKey(V3SpendsSearchPage.textFieldKey),
        'zzzz_nothing',
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.text('0 spends · ₹0', findRichText: true), findsOneWidget);

      // Back button returns cleanly to Spends.
      await tester.tap(find.byKey(V3SpendsSearchPage.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsSearchPage.pageKey), findsNothing);
      expect(find.byKey(V3SpendsPage.pageKey), findsOneWidget);
    });

    testWidgets(
        'Filter sheet applies to All tab as removable chips with Clear all and NEVER changes the budget card',
        (tester) async {
      final fixture = buildSearchAndHistoryFixture();
      await _pumpInteractiveShell(
        tester,
        fixture: fixture,
        initialSpendsTab: V3SpendsTab.all,
      );

      // Budget card shows whole October: ₹38,420 / ₹50,000, Left ₹11.6K.
      expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
      expect(find.text('₹38,420', findRichText: true), findsOneWidget);
      expect(find.text('/₹50,000'), findsOneWidget);
      expect(find.text('₹11.6K', findRichText: true), findsOneWidget);
      expect(find.text('39 spends', findRichText: true), findsOneWidget);
      expect(find.byKey(V3SpendsAllTab.activeFilterBarKey), findsNothing);

      // Open Filter spends from Search filter chip ("where the frame puts it"),
      // choose Who = You, Category = Fuel, Paid with = Cash -> Show 4 spends.
      await tester.tap(find.byKey(V3SpendsPage.searchButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3SpendsSearchPage.filterChipKey('who')));
      await tester.pumpAndSettle();

      expect(find.byKey(V3SpendsFilterSheet.sheetKey), findsOneWidget);
      expect(find.text('Filter spends'), findsOneWidget);
      expect(find.text('Show 39 spends'), findsOneWidget);

      await tester.tap(find.byKey(V3SpendsFilterSheet.whoChipKey('you')));
      await tester.pumpAndSettle();
      expect(find.text('Show 16 spends'), findsOneWidget);

      await tester.tap(find.byKey(V3SpendsFilterSheet.categoryChipKey('Fuel')));
      await tester.pumpAndSettle();
      expect(find.text('Show 4 spends'), findsOneWidget);

      await tester.tap(find.byKey(V3SpendsFilterSheet.paymentChipKey('cash')));
      await tester.pumpAndSettle();
      expect(find.text('Show 4 spends'), findsOneWidget);

      await tester.tap(find.byKey(V3SpendsFilterSheet.showButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsFilterSheet.sheetKey), findsNothing);

      // Return to Spends All tab -> removable chips + Clear all are visible,
      // list is filtered to 4 spends, AND Budget card is untouched!
      await tester.tap(find.byKey(V3SpendsSearchPage.backButtonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(V3SpendsAllTab.activeFilterBarKey), findsOneWidget);
      expect(find.text('4 spends', findRichText: true), findsOneWidget);
      expect(
        find.byKey(
          V3SpendsAllTab.removableChipKey(V3RemovableFilterChipKind.who, 'You'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          V3SpendsAllTab.removableChipKey(
            V3RemovableFilterChipKind.category,
            'Fuel',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          V3SpendsAllTab.removableChipKey(
            V3RemovableFilterChipKind.paymentMethod,
            'Cash',
          ),
        ),
        findsOneWidget,
      );

      // Budget card MUST still show the whole month (`₹38,420 / ₹50,000`, `₹11.6K`).
      expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
      expect(find.text('₹38,420', findRichText: true), findsOneWidget);
      expect(find.text('/₹50,000'), findsOneWidget);
      expect(find.text('₹11.6K', findRichText: true), findsOneWidget);

      // Remove individual `Cash` chip -> still `You` + `Fuel` (`4 spends`).
      await tester.tap(
        find.byKey(
          V3SpendsAllTab.removableChipKey(
            V3RemovableFilterChipKind.paymentMethod,
            'Cash',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          V3SpendsAllTab.removableChipKey(
            V3RemovableFilterChipKind.paymentMethod,
            'Cash',
          ),
        ),
        findsNothing,
      );

      // Remove `Fuel` chip -> `You` only (`16 spends`).
      await tester.tap(
        find.byKey(
          V3SpendsAllTab.removableChipKey(
            V3RemovableFilterChipKind.category,
            'Fuel',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('16 spends', findRichText: true), findsOneWidget);

      // Open Filter sheet via Search chip and pick an empty combination
      // (`Who = You` + `Category = Gifts` -> `0 spends`), then return to All tab.
      await tester.tap(find.byKey(V3SpendsPage.searchButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3SpendsSearchPage.filterChipKey('category')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsFilterSheet.sheetKey), findsOneWidget);
      await tester.tap(find.byKey(V3SpendsFilterSheet.categoryChipKey('Gifts')));
      await tester.pumpAndSettle();
      expect(find.text('Show 0 spends'), findsOneWidget);
      await tester.tap(find.byKey(V3SpendsFilterSheet.showButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3SpendsSearchPage.backButtonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(V3SpendsAllTab.filteredEmptyStateKey), findsOneWidget);
      expect(find.text('0 spends · ₹0', findRichText: true), findsOneWidget);
      // Budget card STILL shows whole month!
      expect(find.text('₹38,420', findRichText: true), findsOneWidget);
      expect(find.text('/₹50,000'), findsOneWidget);

      // Tap `Clear all` on the All tab chip row -> restores all 39 spends and hides chip row.
      await tester.tap(find.byKey(V3SpendsAllTab.clearAllFiltersKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsAllTab.activeFilterBarKey), findsNothing);
      expect(find.text('39 spends', findRichText: true), findsOneWidget);
    });

    testWidgets(
        'Month picker switches month with its own budget, keeps tab and resets scroll top, and Money tab tap returns to current month',
        (tester) async {
      final base = buildSearchAndHistoryFixture();
      // Give September a distinct ₹48,000 budget (`₹1,820 under budget`) while
      // October has ₹55,000 budget, proving old month shows its own budget!
      final distinctBudgetsFixture = V3SpendFixture(
        scenario: base.scenario,
        now: base.now,
        activeMonth: base.activeMonth,
        home: LocalHome(
          id: base.home.id,
          name: base.home.name,
          createdAt: base.home.createdAt,
          createdBy: base.home.createdBy,
          currency: base.home.currency,
          monthlyBudget: 55000,
        ),
        authUser: base.authUser,
        viewerProfile: base.viewerProfile,
        partnerProfile: base.partnerProfile,
        hasPartner: base.hasPartner,
        viewerAvatar: base.viewerAvatar,
        partnerAvatar: base.partnerAvatar,
        budgetRows: <LocalBudgetMonth>[
          LocalBudgetMonth(
            homeId: V3SpendFixture.homeId,
            month: '2026-08',
            total: 50000,
            categoryJson: '{}',
            updatedAt: DateTime.utc(2026, 8, 1, 9, 0),
            updatedBy: V3SpendFixture.viewerUserId,
          ),
          LocalBudgetMonth(
            homeId: V3SpendFixture.homeId,
            month: '2026-09',
            total: 48000,
            categoryJson: '{}',
            updatedAt: DateTime.utc(2026, 9, 1, 9, 0),
            updatedBy: V3SpendFixture.viewerUserId,
          ),
          LocalBudgetMonth(
            homeId: V3SpendFixture.homeId,
            month: '2026-10',
            total: 55000,
            categoryJson: '{}',
            updatedAt: DateTime.utc(2026, 10, 1, 9, 0),
            updatedBy: V3SpendFixture.viewerUserId,
          ),
        ],
        expenses: base.expenses,
        subscriptions: base.subscriptions,
      );

      final container = await _pumpInteractiveShell(
        tester,
        fixture: distinctBudgetsFixture,
        initialSpendsTab: V3SpendsTab.daily,
        size: const Size(393, 852),
      );

      // Start on Daily tab in October (`/₹55,000`).
      expect(find.byType(V3SpendsDailyTab), findsOneWidget);
      expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
      expect(find.text('/₹55,000'), findsOneWidget);

      // Scroll slightly down while keeping Month pill visible, then open Month picker.
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(V3SpendsPage.pageKey),
          matching: find.byType(Scrollable),
        ),
      );
      scrollable.position.jumpTo(28.0);
      await tester.pump();
      expect(scrollable.position.pixels, closeTo(28.0, 0.5));

      await tester.tap(find.byKey(V3SpendsPage.monthPillKey));
      await tester.pumpAndSettle();

      expect(find.byKey(V3MonthMenu.menuKey), findsOneWidget);
      expect(find.text('PICK A MONTH'), findsOneWidget);
      expect(
        find.text('₹1,820 under budget', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('₹1,200 over budget', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Past months open their report.'), findsOneWidget);

      // V3.13d: a past month opens its report; the page stays on October.
      await tester.tap(find.byKey(V3MonthMenu.rowKey('2026-09')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3MonthMenu.menuKey), findsNothing);
      expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
      expect(container.read(v3EffectiveSpendMonthProvider), '2026-10');
      Navigator.of(tester.element(find.byKey(V3MonthReportSheet.sheetKey)))
          .pop();
      await tester.pumpAndSettle();

      // The page still renders a selected month (the provider stays):
      // September shows ₹46,180 / ₹48,000 and keeps the Daily tab.
      container
          .read(v3SelectedSpendMonthProvider.notifier)
          .selectMonth('2026-09');
      scrollable.position.jumpTo(0.0);
      await tester.pumpAndSettle();

      expect(find.text('SPENT IN SEPTEMBER'), findsOneWidget);
      expect(find.text('₹46,180', findRichText: true), findsOneWidget);
      expect(find.text('/₹48,000'), findsOneWidget);
      expect(find.byType(V3SpendsDailyTab), findsOneWidget);
      expect(scrollable.position.pixels, closeTo(0.0, 0.5));

      // Switch to Home tab, then tap Money tab -> returns to October (current month)!
      await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.home)));
      await tester.pumpAndSettle();
      expect(container.read(v3EffectiveSpendMonthProvider), '2026-09');

      await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)));
      await tester.pumpAndSettle();
      expect(container.read(v3EffectiveSpendMonthProvider), '2026-10');
      expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
      expect(find.text('/₹55,000'), findsOneWidget);
    });

    testWidgets(
        'Accessibility & responsive: >= 48x48dp hit targets and zero overflow/ellipsis at 320dp 200% Bold Text across Search, Filter & Month picker',
        (tester) async {
      final fixture = buildSearchAndHistoryFixture();

      // 1. Search page hit targets at 393dp + 320dp @ 200% Bold Text
      await _pumpInteractiveShell(
        tester,
        fixture: fixture,
        customHome: const V3SpendsSearchPage(
          initialQuery: 'auto',
          debounceDuration: Duration.zero,
        ),
      );
      for (final key in <Key>[
        V3SpendsSearchPage.backButtonKey,
        V3SpendsSearchPage.clearButtonKey,
        V3SpendsSearchPage.filterChipKey('who'),
        V3SpendsSearchPage.filterChipKey('category'),
        V3SpendsSearchPage.filterChipKey('payment'),
      ]) {
        final size = tester.getSize(find.byKey(key));
        expect(size.width, greaterThanOrEqualTo(V3Size.minTapTarget));
        expect(size.height, greaterThanOrEqualTo(V3Size.minTapTarget));
      }

      await _pumpInteractiveShell(
        tester,
        fixture: fixture,
        size: CoveWidth.cover,
        textScale: 2.0,
        boldText: true,
        customHome: const V3SpendsSearchPage(
          initialQuery: 'auto',
          debounceDuration: Duration.zero,
        ),
      );
      expect(tester.takeException(), isNull);
      _assertNoTextEllipsis(tester);

      // 2. Filter sheet at 320dp @ 200% Bold Text
      await _pumpInteractiveShell(
        tester,
        fixture: fixture,
        size: CoveWidth.cover,
        textScale: 2.0,
        boldText: true,
        customHome: Scaffold(
          backgroundColor: V3Colors.bg,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: V3SpendsFilterSheet(
              searchQuery: 'auto',
              onDismiss: () {},
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      _assertNoTextEllipsis(tester);

      // 3. Month menu at 320dp @ 200% Bold Text
      await _pumpInteractiveShell(
        tester,
        fixture: fixture,
        size: CoveWidth.cover,
        textScale: 2.0,
        boldText: true,
        customHome: const Scaffold(
          backgroundColor: V3Colors.bg,
          body: SingleChildScrollView(child: V3MonthMenu()),
        ),
      );
      expect(tester.takeException(), isNull);
      _assertNoTextEllipsis(tester);
    });
  });
}

abstract final class V3SpendSpendMonthAnyHelper {
  static const V3SpendMonthFilterMode any = V3SpendMonthFilterMode.anyMonth;
}

class _TestShellFlagNotifier extends V3ShellFlagNotifier {
  final bool enabled;
  _TestShellFlagNotifier(this.enabled);

  @override
  bool build() => enabled;
}

class _TestActiveHomeId extends ActiveHomeNotifier {
  final String id;
  _TestActiveHomeId(this.id);

  @override
  String? build() => id;
}

class _TestAuthNotifier extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData<CoveUser?>(
        CoveUser(
          id: V3SpendFixture.viewerUserId,
          email: 'saba@cove.local',
          displayName: 'Saba',
        ),
      );
}

class _TestUserProfileNotifier extends UserProfileNotifier {
  @override
  UserProfileState build() => const UserProfileState(
        displayName: 'Saba',
        email: 'saba@cove.local',
      );
}

class _TestPartnerProfileNotifier extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() => const PartnerProfileState(
        displayName: 'Ancy',
        userId: V3SpendFixture.partnerUserId,
      );
}

class _TestMonthlyBudgetNotifier extends MonthlyBudgetNotifier {
  @override
  double? build() => null;
}
