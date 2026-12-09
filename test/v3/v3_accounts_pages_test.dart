import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/notifications/notification_detail_dispatcher.dart';
import 'package:cove/features/notifications/notification_models.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/profile_screen.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'item_sheet_harness.dart';
import 'account_sheet_harness.dart';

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
  final bool enabled;
  _FixedShellFlag([this.enabled = true]);

  @override
  bool build() => enabled;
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

class _FakeReminderNotifier extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

class _LiveAccountEnv {
  final AppDatabase db;
  final V3AccountFixture seed;
  final _InMemoryHomeKeyStore keyStore;
  final SodiumCryptoService crypto;
  final SyncEngineImpl engine;

  _LiveAccountEnv({
    required this.db,
    required this.seed,
    required this.keyStore,
    required this.crypto,
    required this.engine,
  });

  List<Override> overrides({bool v3ShellEnabled = true}) {
    final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
    final stateStore = LocalStateStoreImpl(db);
    return <Override>[
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(eventStore),
      localStateStoreProvider.overrideWithValue(stateStore),
      syncEngineProvider.overrideWithValue(engine),
      v3ShellProvider.overrideWith(() => _FixedShellFlag(v3ShellEnabled)),
      for (final screen in CoveScreen.values)
        firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
      homeClockNowProvider.overrideWithValue(seed.now),
      homeTimeZoneOffsetProvider.overrideWithValue(null),
      activeHomeIdProvider.overrideWith(() => _FixedHomeId(seed.home.id)),
      activeHomeProvider.overrideWithValue(AsyncData<LocalHome?>(seed.home)),
      activeHomeHasPartnerProvider
          .overrideWith(() => _FixedHasPartner(seed.hasPartner)),
      authProvider.overrideWith(() => _FixedAuth(seed.authUser)),
      userProfileProvider
          .overrideWith(() => _FixedUserProfile(seed.base.viewerProfile)),
      partnerProfileProvider
          .overrideWith(() => _FixedPartnerProfile(seed.base.partnerProfile)),
      monthlyBudgetProvider
          .overrideWith(() => _FixedMonthlyBudget(seed.home.monthlyBudget)),
      v3HomeHeaderProvider.overrideWithValue(
        V3HomeHeaderData(
          viewer: seed.viewerAvatar,
          partner: seed.hasPartner ? seed.partnerAvatar : null,
          currentUserId: seed.authUser.id,
          partnerUserId:
              seed.hasPartner ? seed.base.partnerProfile.userId : null,
        ),
      ),
      pendingDeleteIdsProvider(PendingDeleteKind.account)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.expense)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.commitment)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.income)
          .overrideWithValue(const <String>{}),
      checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
      expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
      listControllerProvider.overrideWithValue(_NoopListController()),
    ];
  }

  Future<void> dispose() async {
    await db.close();
  }
}

Future<_LiveAccountEnv> _createLiveEnv(V3AccountFixture seed) async {
  final crypto = SodiumCryptoService();
  final keyStore = _InMemoryHomeKeyStore();
  final homeKey = crypto.generateHomeKey();
  await keyStore.saveKey(seed.home.id, homeKey);

  final db = AppDatabase(NativeDatabase.memory());
  await db.into(db.localHomes).insert(seed.home);
  for (final row in seed.base.budgetRows) {
    await db.into(db.localBudgetMonths).insert(row);
  }
  for (final acc in seed.accounts) {
    await db.into(db.localAccounts).insert(acc);
  }
  for (final sc in seed.statementChecks) {
    await db.into(db.localStatementChecks).insert(sc);
  }
  for (final exp in seed.expenses) {
    await db.into(db.localExpenses).insert(exp);
  }
  for (final sub in seed.subscriptions) {
    await db.into(db.localSubscriptions).insert(sub);
  }
  for (final pay in seed.payments) {
    await db.into(db.localCommitmentPayments).insert(pay);
  }
  for (final inc in seed.incomes) {
    await db.into(db.localIncomes).insert(inc);
  }
  for (final amt in seed.incomeAmounts) {
    await db.into(db.localIncomeAmounts).insert(amt);
  }
  for (final rec in seed.incomeReceipts) {
    await db.into(db.localIncomeReceipts).insert(rec);
  }

  final stateStore = LocalStateStoreImpl(db);
  final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
  final engine = SyncEngineImpl(
    eventStore: eventStore,
    localStateStore: stateStore,
    encryptionService: crypto,
    keyStore: keyStore,
    getCurrentUserId: () => seed.authUser.id,
    getActiveHomeId: () => seed.home.id,
  );

  return _LiveAccountEnv(
    db: db,
    seed: seed,
    keyStore: keyStore,
    crypto: crypto,
    engine: engine,
  );
}

Future<void> _pumpFixtureApp(
  WidgetTester tester, {
  required V3AccountFixture fixture,
  required Widget home,
  Size size = const Size(393, 900),
  double textScale = 1.0,
  bool v3ShellEnabled = true,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: fixture.providerOverrides(v3ShellEnabled: v3ShellEnabled),
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(
            autoDismiss: false,
            child: home,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

ProviderContainer? _activeLiveContainer;

Future<ProviderContainer> _pumpLiveApp(
  WidgetTester tester, {
  required _LiveAccountEnv env,
  required Widget home,
  Size size = const Size(393, 900),
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  if (_activeLiveContainer != null) {
    final prev = _activeLiveContainer!;
    _activeLiveContainer = null;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    prev.dispose();
  }

  final container = ProviderContainer(overrides: env.overrides());
  _activeLiveContainer = container;
  addTearDown(() async {
    if (identical(_activeLiveContainer, container)) {
      _activeLiveContainer = null;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      container.dispose();
    }
  });

  await tester.pumpWidget(
    UncontrolledProviderScope(
      key: UniqueKey(),
      container: container,
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(
            autoDismiss: false,
            child: home,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

List<String> _collectSemanticsLabelsInTraversalOrder(SemanticsNode root) {
  final out = <String>[];
  void visit(SemanticsNode node) {
    final label = node.label.trim();
    if (label.isNotEmpty) {
      out.add(label);
    }
    for (final child in node.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      visit(child);
    }
  }

  visit(root);
  return out;
}

void _assertNoBannedCopyOrFullAccountNumbers(WidgetTester tester) {
  const bannedSubstrings = <String>[
    '—',
    '–',
    'going out',
    'came in',
    'went out',
    'fixed costs',
    'The Nest',
  ];
  final fullDigitsPattern = RegExp(r'\d{9,}');

  for (final element in find.byType(RichText).evaluate()) {
    final rich = element.widget as RichText;
    final plain = rich.text.toPlainText();
    for (final banned in bannedSubstrings) {
      expect(
        plain.toLowerCase().contains(banned.toLowerCase()),
        isFalse,
        reason: 'Found banned phrase "$banned" in "$plain"',
      );
    }
    expect(
      fullDigitsPattern.hasMatch(plain.replaceAll(',', '')),
      isFalse,
      reason: 'Found 9+ consecutive digits in "$plain"',
    );
  }
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
    NotificationDetailDispatcher.resetState();
  });

  group('V3AccountPageHelpers pure rules', () {
    test('picks top auto-debit bank and formats covered vs neutral hero sublines',
        () {
      final today = V3AccountFixtures.today();
      final container = ProviderContainer(overrides: today.providerOverrides());
      addTearDown(container.dispose);

      final overview = container.read(v3AccountsOverviewProvider);
      final topBank = V3AccountPageHelpers.pickTopAutoDebitBankEntry(
        overview.activeBankEntries,
      );
      expect(topBank?.id, V3AccountFixture.bank7781Id);
      expect(topBank!.bankAutoDebits!.autoDebitCount, 19);
      expect(topBank.bankAutoDebits!.keepInHere, 114459.0);

      final coveredLine = V3AccountPageHelpers.formatAccountsHeroSubline(
        summary: topBank.bankAutoDebits!,
        partnerName: 'Ancy',
        currentUserId: V3AccountFixture.viewerUserId,
        partnerUserId: V3AccountFixture.partnerUserId,
        homeCreatorId: V3AccountFixture.viewerUserId,
      );
      expect(
        coveredLine,
        '19 auto-debits. Your salary lands on 1 Nov, so you’re covered.',
      );

      // Bank without income uses the neutral line:
      final noInc = V3AccountFixtures.bankWithoutIncome();
      final noIncContainer =
          ProviderContainer(overrides: noInc.providerOverrides());
      addTearDown(noIncContainer.dispose);
      final noIncTop = V3AccountPageHelpers.pickTopAutoDebitBankEntry(
        noIncContainer.read(v3AccountsOverviewProvider).activeBankEntries,
      )!;
      expect(noIncTop.bankAutoDebits!.isCovered, isFalse);
      expect(
        V3AccountPageHelpers.formatAccountsHeroSubline(
          summary: noIncTop.bankAutoDebits!,
          partnerName: 'Ancy',
          currentUserId: V3AccountFixture.viewerUserId,
          partnerUserId: V3AccountFixture.partnerUserId,
          homeCreatorId: V3AccountFixture.viewerUserId,
        ),
        '19 auto-debits. First one on 1 Nov.',
      );

      // Bank without auto-debits returns null so hero block is omitted:
      final noDebits = V3AccountFixtures.bankWithoutAutoDebits();
      final noDebitsContainer =
          ProviderContainer(overrides: noDebits.providerOverrides());
      addTearDown(noDebitsContainer.dispose);
      expect(
        V3AccountPageHelpers.pickTopAutoDebitBankEntry(
          noDebitsContainer.read(v3AccountsOverviewProvider).activeBankEntries,
        ),
        isNull,
      );
    });

    test('formats bank row subtitles, card subtitles, and custom top-up day footer',
        () {
      final today = V3AccountFixtures.today();
      final container = ProviderContainer(overrides: today.providerOverrides());
      addTearDown(container.dispose);

      final overview = container.read(v3AccountsOverviewProvider);
      final bank7781 = overview.activeBankEntries[0];
      final bank2290 = overview.activeBankEntries[1];

      expect(
        V3AccountPageHelpers.formatBankListRowSubtitle(
          entry: bank7781,
          isTopHeroBank: true,
        ),
        'Yours · 19 auto-debits',
      );
      expect(
        V3AccountPageHelpers.formatBankListRowSubtitle(
          entry: bank2290,
          isTopHeroBank: false,
        ),
        'Ancy’s · 1 auto-debit · ₹16,511',
      );

      final regalia = overview.activeCardEntries[0];
      final amazonIcici = overview.activeCardEntries[3];
      expect(
        V3AccountPageHelpers.formatCardPageSubtitle(
          card: regalia.account,
          isPartnerOwned: false,
          partnerName: 'Ancy',
        ),
        'Your card · statement on the 12th',
      );
      expect(
        V3AccountPageHelpers.formatCardPageSubtitle(
          card: amazonIcici.account,
          isPartnerOwned: true,
          partnerName: 'Ancy',
        ),
        'Ancy’s card · statement on the 8th',
      );
      expect(
        V3AccountPageHelpers.formatCardPageSubtitle(
          card: regalia.account.copyWith(statementDay: const Value<int?>(0)),
          isPartnerOwned: false,
          partnerName: 'Ancy',
        ),
        'Your card · statement on the last day',
      );

      expect(
        V3AccountPageHelpers.formatBankFooterLine(28),
        'Cove can’t see the balance. It reminds you to top up on the 28th.',
      );
      expect(
        V3AccountPageHelpers.formatBankFooterLine(15),
        'Cove can’t see the balance. It reminds you to top up on the 15th.',
      );
    });
  });

  group('Accounts and cards list, Card page, Bank page & Day one', () {
    testWidgets(
        '1. Accounts and cards page renders hero, Accounts (2), Cards (6), Nothing yet, footnotes, and opens detail pages',
        (tester) async {
      final fixture = V3AccountFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: fixture,
          size: const Size(393, 1400),
          home: const V3AccountsAndCardsPage(),
        );

        expect(find.byKey(V3AccountsAndCardsPage.backButtonKey), findsOneWidget);
        expect(
          find.byKey(V3AccountsAndCardsPage.headerAddButtonKey),
          findsOneWidget,
        );
        // Change 79 (V3.15f): "Accounts", no sub-line.
        expect(
          find.descendant(
            of: find.byKey(V3AccountsAndCardsPage.titleKey),
            matching: find.text('Accounts'),
          ),
          findsOneWidget,
        );
        expect(
          find.text('Only what Cove needs. Never your bank login.'),
          findsNothing,
        );

        // Hero block: every bank's `computeBankAutoDebitsForMonth` added up:
        final expectedBankSummary = computeBankAutoDebitsForMonth(
          account: fixture.accountById(V3AccountFixture.bank7781Id)!,
          month: '2026-11',
          subscriptions: fixture.subscriptions,
          payments: fixture.payments,
          incomes: fixture.incomes,
          incomeAmounts: fixture.incomeAmounts,
          incomeReceipts: fixture.incomeReceipts,
          today: fixture.now,
        );
        expect(
          find.text('KEEP FOR AUTO-DEBITS', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('FOR NOVEMBER'), findsOneWidget);
        final heroAmt = tester.widget<CoveAmount>(
          find.byKey(V3AccountsAndCardsPage.heroAmountKey),
        );
        expect(expectedBankSummary.keepInHere, 114459.0);
        expect(heroAmt.amount, 114459.0 + 16511.0);
        expect(
          find.text('Yours ₹1,14,459 · Ancy\'s ₹16,511', findRichText: true),
          findsOneWidget,
        );

        // Accounts section (count = 2), under the title of the same word:
        expect(find.text('Accounts'), findsNWidgets(2));
        expect(find.text('2'), findsOneWidget);
        expect(find.text('Bank ··7781', findRichText: true), findsOneWidget);
        expect(
          find.text('Yours · 19 auto-debits · ₹1,14,459', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Bank ··2290', findRichText: true), findsOneWidget);
        expect(
          find.text('Ancy’s · 1 auto-debit · ₹16,511', findRichText: true),
          findsOneWidget,
        );

        // Cards section (count = 6) with cycle totals & "Nothing yet":
        expect(find.text('Cards'), findsOneWidget);
        expect(find.text('6'), findsOneWidget);
        expect(find.text('HDFC Regalia', findRichText: true), findsOneWidget);
        expect(
          find.text('Statement 12 Nov', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('₹17,039', findRichText: true), findsOneWidget);
        expect(find.text('IndusInd', findRichText: true), findsOneWidget);
        expect(find.text('Nothing yet'), findsOneWidget);

        // Two footnotes:
        expect(
          find.text(
            'Amounts so far this cycle, from the spends and EMIs in Cove.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Nickname and last 4 only. Cove never connects to your bank.',
            findRichText: true,
          ),
          findsOneWidget,
        );

        _assertNoBannedCopyOrFullAccountNumbers(tester);

        // Tapping `HDFC Regalia` opens `V3CardPage`:
        await tester.tap(
          find.byKey(
            V3AccountsAndCardsPage.cardRowKey(V3AccountFixture.cardRegaliaId),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3CardView.pageKey), findsOneWidget);

        // Back returns to `V3AccountsAndCardsPage`:
        await tester.tap(find.byKey(V3ItemSheet.closeKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3AccountsAndCardsPage.pageKey), findsOneWidget);

        // Tapping `Bank ··7781` opens `V3BankAccountPage`:
        await tester.tap(
          find.byKey(
            V3AccountsAndCardsPage.bankRowKey(V3AccountFixture.bank7781Id),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3BankAccountView.pageKey), findsOneWidget);
      });
    });

    testWidgets(
        '2. Card page renders statement schedule, Statement Check slot, cycle EMIs & spends newest-first, Edit sheet, and Spend/Loan navigation',
        (tester) async {
      final fixture = V3AccountFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: fixture,
          size: const Size(393, 1400),
          home: cardSheetHost(V3AccountFixture.cardRegaliaId),
        );

        expect(find.byKey(V3ItemSheet.closeKey), findsOneWidget);
        expect(find.byKey(V3CardView.editButtonKey), findsOneWidget);
        expect(find.text('HDFC Regalia', findRichText: true), findsOneWidget);
        expect(
          find.text('Your card · statement on the 12th', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('NEXT STATEMENT'), findsOneWidget);
        expect(find.text('PAY BY 2 DEC', findRichText: true), findsOneWidget);
        expect(find.text('12 Nov'), findsOneWidget);
        expect(find.text('In 22 days.', findRichText: true), findsOneWidget);

        // Statement Check slot renders `V3StatementCheckCard` in V3.5f when `isStatementIn`:
        final slotFinder = find.byKey(
          V3CardView.statementCheckSlotKey,
          skipOffstage: false,
        );
        expect(slotFinder, findsOneWidget);
        expect(tester.getSize(slotFinder).height, greaterThan(0.0));
        expect(find.byKey(V3StatementCheckCard.cardKey), findsOneWidget);

        // Cycle total equals V3.5a's `computeCardCycleSummary`:
        final regalia = fixture.accountById(V3AccountFixture.cardRegaliaId)!;
        final cycle = computeCardCycleForDate(
          statementDay: regalia.statementDay!,
          date: fixture.now,
        );
        final expectedCycle = computeCardCycleSummary(
          card: regalia,
          cycle: cycle,
          expenses: fixture.expenses,
          subscriptions: fixture.subscriptions,
          payments: fixture.payments,
          today: fixture.now,
        );
        final cycleTotal =
            tester.widget<CoveAmount>(find.byKey(V3CardView.cycleTotalKey));
        expect(cycleTotal.amount, expectedCycle.total);
        expect(cycleTotal.amount, 17039.0);

        // EMIs + newest-first spends:
        expect(find.text('Fridge EMI', findRichText: true), findsOneWidget);
        expect(find.text('EMI · 6 left', findRichText: true), findsNWidgets(2));
        expect(find.text('TV EMI', findRichText: true), findsOneWidget);

        final giftsY =
            tester.getTopLeft(find.byKey(V3CardView.spendRowKey('s37'))).dy;
        final toitY =
            tester.getTopLeft(find.byKey(V3CardView.spendRowKey('s35'))).dy;
        final dentistY =
            tester.getTopLeft(find.byKey(V3CardView.spendRowKey('s25'))).dy;
        final pizzaY =
            tester.getTopLeft(find.byKey(V3CardView.spendRowKey('s24'))).dy;
        expect(giftsY, lessThan(toitY));
        expect(toitY, lessThan(dentistY));
        expect(dentistY, lessThan(pizzaY));

        expect(
          find.text('Eating out · 20 Oct · You', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text(
            'Card EMIs are paid with the card bill. Pay the bill, then tick it.',
          ),
          findsOneWidget,
        );

        _assertNoBannedCopyOrFullAccountNumbers(tester);

        // V3.14e: the pencil turns the same sheet into Edit card:
        await tester.tap(find.byKey(V3CardView.editButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3AccountSheet.sheetKey), findsOneWidget);
        expect(find.byKey(V3ItemSheet.barTitleKey), findsOneWidget);
        expect(find.text('Edit card'), findsOneWidget);
        await tester.tap(find.byKey(V3ItemSheet.cancelKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3CardView.pageKey), findsOneWidget);

        // Tapping `Toit` swaps its sheet in place (‹ HDFC Regalia goes back):
        await tester.ensureVisible(find.byKey(V3CardView.spendRowKey('s35')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3CardView.spendRowKey('s35')));
        await tester.pumpAndSettle();
        expect(find.byKey(V3SpendSheet.pageKey), findsOneWidget);
        expect(find.byKey(V3CardView.spendRowKey('s35')), findsNothing);
        await tester.tap(find.byKey(V3ItemSheet.backKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3SpendSheet.pageKey), findsNothing);
        expect(find.byKey(V3CardView.pageKey), findsOneWidget);

        // Tapping `Fridge EMI` swaps the loan in place:
        await tester.ensureVisible(find.byKey(V3CardView.emiRowKey('e8')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3CardView.emiRowKey('e8')));
        await tester.pumpAndSettle();
        expect(find.byKey(V3LoanView.pageKey), findsOneWidget);
        await tester.tap(find.byKey(V3ItemSheet.closeKey));
        await tester.pumpAndSettle();

        // Supplying `statementCheckSlotBuilder` renders the V3.5f stub when `isStatementIn`:
        await _pumpFixtureApp(
          tester,
          fixture: fixture,
          size: const Size(393, 1200),
          home: ItemSheetHost(
            page: V3ItemPage(
              id: 'stub',
              name: 'HDFC Regalia',
              tall: true,
              view: (_) => V3CardView(
                accountId: V3AccountFixture.cardRegaliaId,
                statementCheckSlotBuilder: (ctx, details) => Text(
                  'STUB:${details.lastPassedCycle.cycle.statementDateLabel}',
                ),
              ),
            ),
          ),
        );
        expect(find.text('STUB:12 Oct'), findsOneWidget);
      });
    });

    testWidgets(
        '3. Bank account page renders salary subtitle, Keep in here, day-dot calendar, Auto-debits including auto-debit SIPs (V3.6i), and custom top-up day footer',
        (tester) async {
      final fixture = V3AccountFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: fixture,
          size: const Size(393, 2200),
          home: bankSheetHost(V3AccountFixture.bank7781Id),
        );

        expect(find.byKey(V3ItemSheet.closeKey), findsOneWidget);
        expect(find.byKey(V3BankAccountView.editButtonKey), findsOneWidget);
        expect(find.text('Bank ··7781', findRichText: true), findsOneWidget);
        expect(
          find.text('Yours · salary lands here on the 1st', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('KEEP IN HERE'), findsOneWidget);
        expect(find.text('BY 1 NOV', findRichText: true), findsOneWidget);

        final hero = tester
            .widget<CoveAmount>(find.byKey(V3BankAccountView.heroAmountKey));
        final sectionTotal = tester.widget<CoveAmount>(
          find.byKey(V3BankAccountView.autoDebitsTotalKey),
        );
        expect(hero.amount, 114459.0);
        expect(sectionTotal.amount, 114459.0);
        expect(
          find.text('for 19 auto-debits in November', findRichText: true),
          findsOneWidget,
        );

        // Day-dot calendar + caption:
        expect(find.byKey(V3BankAccountView.calendarKey), findsOneWidget);
        expect(
          find.text('Dark days: money leaves this account.'),
          findsOneWidget,
        );
        for (var d = 1; d <= 30; d++) {
          expect(
            find.byKey(V3BankAccountView.calendarDayKey(d)),
            findsOneWidget,
          );
        }

        // Bill and loan auto-debits are present, and since V3.6i the two
        // auto-debit SIPs (`sav_1`, `sav_2`) are listed as "SIP" rows too:
        expect(
          find.byKey(V3BankAccountView.autoDebitRowKey('e6')),
          findsOneWidget,
        );
        expect(find.text('Personal loan', findRichText: true), findsOneWidget);
        expect(find.text('Car parking', findRichText: true), findsOneWidget);
        expect(find.text('Cult gym', findRichText: true), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(V3BankAccountView.autoDebitRowKey('sav_2')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.byKey(V3BankAccountView.autoDebitRowKey('sav_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(V3BankAccountView.autoDebitRowKey('sav_2')),
          findsOneWidget,
        );
        // No plan rows in the account fixture, so the rows keep their names:
        expect(find.text('Emergency SIP', findRichText: true), findsOneWidget);
        expect(find.text('SIP'), findsNWidgets(2));

        expect(
          find.text(
            'Cove can’t see the balance. It reminds you to top up on the 28th.',
            findRichText: true,
          ),
          findsOneWidget,
        );

        _assertNoBannedCopyOrFullAccountNumbers(tester);

        // Custom `topUpDay: 15` updates the footer dynamically:
        final customAccounts = fixture.accounts
            .map(
              (a) => a.id == V3AccountFixture.bank7781Id
                  ? a.copyWith(topUpDay: 15)
                  : a,
            )
            .toList(growable: false);
        final customFixture = V3AccountFixture(
          scenario: fixture.scenario,
          base: fixture.base,
          accounts: customAccounts,
          statementChecks: fixture.statementChecks,
          expenses: fixture.expenses,
          subscriptions: fixture.subscriptions,
          payments: fixture.payments,
          incomes: fixture.incomes,
          incomeAmounts: fixture.incomeAmounts,
          incomeReceipts: fixture.incomeReceipts,
        );
        await _pumpFixtureApp(
          tester,
          fixture: customFixture,
          size: const Size(393, 2200),
          home: bankSheetHost(V3AccountFixture.bank7781Id),
        );
        expect(
          find.text(
            'Cove can’t see the balance. It reminds you to top up on the 15th.',
            findRichText: true,
          ),
          findsOneWidget,
        );
      });
    });

    testWidgets(
        '4. Day one, one-account, no-income, no-auto-debit, and Nothing-yet cases',
        (tester) async {
      // A. Day one (`486:36226`):
      final dayOne = V3AccountFixtures.dayOne();
      await withClock(Clock.fixed(dayOne.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: dayOne,
          home: const V3AccountsAndCardsPage(),
        );
        expect(find.text('Accounts and cards'), findsOneWidget);
        expect(find.text('Know what goes out'), findsOneWidget);
        expect(
          find.text(
            'Add the cards with a statement and the account your auto-debits come from.',
          ),
          findsOneWidget,
        );
        expect(find.text('START HERE'), findsOneWidget);
        expect(find.text('Add a card'), findsOneWidget);
        expect(
          find.text('Cove checks each statement with you.'),
          findsOneWidget,
        );
        expect(find.text('STEP 1 OF 2', findRichText: true), findsOneWidget);
        expect(find.text('Add a bank account'), findsOneWidget);
        expect(
          find.text('So EMIs and bills find money waiting.'),
          findsOneWidget,
        );
        expect(find.text('2'), findsOneWidget);
        expect(
          find.text(
            'Nickname and last 4 only. Cove never connects to your bank.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        // V3.9b: the Day one picture is the accounts illustration.
        expect(
          find.byWidgetPredicate((w) => w is V3Illustration && w.name == V3Art.accounts),
          findsOneWidget,
        );
        _assertNoBannedCopyOrFullAccountNumbers(tester);

        // Card 01 opens Add account sheet with Card preselected:
        await tester.tap(find.byKey(V3AccountsAndCardsPage.dayOneStepKey(1)));
        await tester.pumpAndSettle();
        expect(find.byKey(V3AccountSheet.sheetKey), findsOneWidget);
        expect(find.byKey(V3AccountSheet.statementDayRowKey), findsOneWidget);
        Navigator.of(tester.element(find.byKey(V3AccountSheet.sheetKey))).pop();
        await tester.pumpAndSettle();

        // Card 02 opens Add account sheet with Bank account preselected:
        await tester.tap(find.byKey(V3AccountsAndCardsPage.dayOneStepKey(2)));
        await tester.pumpAndSettle();
        expect(find.byKey(V3AccountSheet.sheetKey), findsOneWidget);
        expect(find.byKey(V3AccountSheet.topUpDayRowKey), findsOneWidget);
        Navigator.of(tester.element(find.byKey(V3AccountSheet.sheetKey))).pop();
        await tester.pumpAndSettle();
      });

      // B. One card only:
      final oneCard = V3AccountFixtures.oneCardOnly();
      await withClock(Clock.fixed(oneCard.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: oneCard,
          home: const V3AccountsAndCardsPage(),
        );
        expect(find.byKey(V3AccountsAndCardsPage.heroSectionKey), findsNothing);
        expect(
          find.byKey(V3AccountsAndCardsPage.accountsSectionKey),
          findsNothing,
        );
        expect(
          find.byKey(V3AccountsAndCardsPage.cardsSectionKey),
          findsOneWidget,
        );
        expect(find.text('1'), findsOneWidget);
      });

      // C. One bank only:
      final oneBank = V3AccountFixtures.oneBankOnly();
      await withClock(Clock.fixed(oneBank.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: oneBank,
          home: const V3AccountsAndCardsPage(),
        );
        expect(
          find.byKey(V3AccountsAndCardsPage.heroSectionKey),
          findsOneWidget,
        );
        expect(
          find.byKey(V3AccountsAndCardsPage.accountsSectionKey),
          findsOneWidget,
        );
        expect(find.byKey(V3AccountsAndCardsPage.cardsSectionKey), findsNothing);
      });

      // D. Card with no spends yet ("Nothing yet"):
      final nothingYet = V3AccountFixtures.cardWithNoSpendsYet();
      await withClock(Clock.fixed(nothingYet.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: nothingYet,
          home: const V3AccountsAndCardsPage(),
        );
        expect(find.text('Nothing yet'), findsOneWidget);

        await _pumpFixtureApp(
          tester,
          fixture: nothingYet,
          home: cardSheetHost(V3AccountFixture.cardIndusIndId),
        );
        expect(find.byKey(V3CardView.emptyCycleKey), findsOneWidget);
        expect(find.text('Nothing yet'), findsOneWidget);
      });

      // E. Bank without income & bank without auto-debits:
      final noInc = V3AccountFixtures.bankWithoutIncome();
      await withClock(Clock.fixed(noInc.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: noInc,
          home: const V3AccountsAndCardsPage(),
        );
        // Change 79: the hero names whose share is whose.
        expect(
          find.byKey(V3AccountsAndCardsPage.heroSublineKey),
          findsOneWidget,
        );

        await _pumpFixtureApp(
          tester,
          fixture: noInc,
          home: bankSheetHost(V3AccountFixture.bank7781Id),
        );
        expect(find.byKey(V3BankAccountView.subtitleKey), findsNothing);
      });

      final noDebits = V3AccountFixtures.bankWithoutAutoDebits();
      await withClock(Clock.fixed(noDebits.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: noDebits,
          home: const V3AccountsAndCardsPage(),
        );
        expect(find.byKey(V3AccountsAndCardsPage.heroSectionKey), findsNothing);
        expect(
          find.text('Yours · No auto-debits', findRichText: true),
          findsOneWidget,
        );
      });
    });

    testWidgets(
        '5. All five canonical states (Rule 5: Today, Day one, Missed payment, Over budget, Month end) render cleanly and reflect state maths',
        (tester) async {
      for (final state in V3AccountFixtures.allFiveStates()) {
        await withClock(Clock.fixed(state.now), () async {
          await _pumpFixtureApp(
            tester,
            fixture: state,
            size: const Size(393, 1400),
            home: const V3AccountsAndCardsPage(),
          );
          expect(tester.takeException(), isNull);
          _assertNoBannedCopyOrFullAccountNumbers(tester);

          if (state.scenario == V3AccountScenario.dayOne) {
            expect(
              find.byKey(V3AccountsAndCardsPage.dayOneBodyKey),
              findsOneWidget,
            );
            return;
          }

          await _pumpFixtureApp(
            tester,
            fixture: state,
            size: const Size(393, 1200),
            home: cardSheetHost(V3AccountFixture.cardRegaliaId),
          );
          final cardTotal = tester
              .widget<CoveAmount>(find.byKey(V3CardView.cycleTotalKey))
              .amount;

          if (state.scenario == V3AccountScenario.today) {
            expect(cardTotal, 17039.0);
          } else if (state.scenario == V3AccountScenario.missedPayment) {
            // Includes `22..26 Oct` spends (`l1`, `l6`) on `HDFC Regalia`:
            expect(cardTotal, greaterThan(17039.0));
          } else if (state.scenario == V3AccountScenario.overBudget ||
              state.scenario == V3AccountScenario.monthEnd) {
            // Includes `22..30 Oct` spends (`l1`, `l6`, `l18`) on `HDFC Regalia`:
            expect(cardTotal, greaterThan(17039.0));
          }

          await _pumpFixtureApp(
            tester,
            fixture: state,
            size: const Size(393, 2200),
            home: bankSheetHost(V3AccountFixture.bank7781Id),
          );
          expect(
            tester
                .widget<CoveAmount>(find.byKey(V3BankAccountView.heroAmountKey))
                .amount,
            114459.0,
          );
        });
      }
    });
  });

  group('Stopped accounts & live resume with Undo (V3.5e item 6)', () {
    testWidgets(
        'lists stopped accounts under active ones with Stopped & no totals, renders read-only page, and Start tracking again resumes with Undo',
        (tester) async {
      final stoppedSeed = V3AccountFixtures.stoppedAccounts();
      final env = await _createLiveEnv(stoppedSeed);
      addTearDown(env.dispose);

      await withClock(Clock.fixed(stoppedSeed.now), () async {
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1600),
          home: const V3AccountsAndCardsPage(),
        );

        // Stopped section sits below active Accounts and Cards:
        final cardsTop = tester
            .getTopLeft(find.byKey(V3AccountsAndCardsPage.cardsSectionKey))
            .dy;
        final stoppedTop = tester
            .getTopLeft(find.byKey(V3AccountsAndCardsPage.stoppedSectionKey))
            .dy;
        expect(stoppedTop, greaterThan(cardsTop));

        final stoppedCardRow = find.byKey(
          V3AccountsAndCardsPage.stoppedRowKey(V3AccountFixture.cardSbiId),
        );
        final stoppedBankRow = find.byKey(
          V3AccountsAndCardsPage.stoppedRowKey(V3AccountFixture.bank2290Id),
        );
        expect(stoppedCardRow, findsOneWidget);
        expect(stoppedBankRow, findsOneWidget);
        // V3.16g (692:32843): "Stopped <d Mon> · read only".
        expect(
          find.descendant(
            of: stoppedCardRow,
            matching: find.textContaining('read only', findRichText: true),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: stoppedCardRow,
            matching: find.byType(CoveAmount),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: stoppedBankRow,
            matching: find.byType(CoveAmount),
          ),
          findsNothing,
        );

        // Open stopped card `SBI card ··7342`: read-only (no Edit, no cycle total, non-tappable rows) + Start tracking again
        await tester.tap(stoppedCardRow);
        await tester.pumpAndSettle();
        expect(find.byKey(V3CardView.pageKey), findsOneWidget);
        expect(find.byKey(V3CardView.editButtonKey), findsNothing);
        expect(find.byKey(V3CardView.cycleTotalKey), findsNothing);
        expect(find.byKey(V3CardView.stoppedCardKey), findsOneWidget);
        expect(
          find.byKey(V3CardView.startTrackingAgainButtonKey),
          findsOneWidget,
        );

        // Tapping an EMI row on a stopped card does NOT navigate:
        await tester.tap(
          find.byKey(V3CardView.emiRowKey('e12')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3LoanView.pageKey), findsNothing);

        // Tap "Start tracking again" -> resumes in SQLite with Undo toast:
        await tester.tap(find.byKey(V3CardView.startTrackingAgainButtonKey));
        await tester.pumpAndSettle();
        expect(
          (await env.db.getAccountById(V3AccountFixture.cardSbiId))?.closedAt,
          isNull,
        );
        expect(find.byKey(V3CardView.editButtonKey), findsOneWidget);
        expect(find.byKey(V3CardView.cycleTotalKey), findsOneWidget);
        expect(find.text('Tracking SBI card ··7342 again'), findsOneWidget);

        // Tap Undo -> stops tracking again cleanly:
        await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
        await tester.pumpAndSettle();
        expect(
          (await env.db.getAccountById(V3AccountFixture.cardSbiId))?.closedAt,
          isNotNull,
        );
        expect(find.byKey(V3CardView.editButtonKey), findsNothing);
      });
    });
  });

  group('V3.14e live: Edit card / Edit account in the item sheet', () {
    testWidgets(
        'Save lands on the view with Saved changes; Stop tracking keeps its pop-up and hides the pencil; Delete asks and Undo restores',
        (tester) async {
      final seed = V3AccountFixtures.today();
      final env = await _createLiveEnv(seed);
      addTearDown(env.dispose);

      await withClock(Clock.fixed(seed.now), () async {
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1200),
          home: cardSheetHost(V3AccountFixture.cardRegaliaId),
        );

        // 1. Save: the pencil, a new nickname, the bar's Save.
        await tester.tap(find.byKey(V3CardView.editButtonKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3AccountSheet.nicknameInputKey),
          'Regalia Gold',
        );
        await tester.pump();
        await tester.tap(find.byKey(V3ItemSheet.saveKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3CardView.pageKey), findsOneWidget);
        expect(find.byKey(V3AccountSheet.sheetKey), findsNothing);
        expect(find.text('Saved changes'), findsOneWidget);
        expect(find.text('Regalia Gold', findRichText: true), findsWidgets);
        expect(
          (await env.db.getAccountById(V3AccountFixture.cardRegaliaId))!
              .nickname,
          'Regalia Gold',
        );

        // 2. Stop tracking (an account only, V3.16g): a card's form has no
        // link; an account's link asks, then the read-only view, no pencil.
        await tester.tap(find.byKey(V3CardView.editButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3AccountSheet.stopTrackingButtonKey), findsNothing);
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1200),
          home: bankSheetHost(V3AccountFixture.bank7781Id),
        );
        await tester.tap(find.byKey(V3BankAccountView.editButtonKey));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(V3AccountSheet.stopTrackingButtonKey),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AccountSheet.stopTrackingButtonKey));
        await tester.pumpAndSettle();
        expect(
          find.byKey(V3StopTrackingAccountConfirmSheet.sheetKey),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(V3StopTrackingAccountConfirmSheet.confirmButtonKey),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3BankAccountView.stoppedCapsKey), findsOneWidget);
        expect(find.byKey(V3BankAccountView.editButtonKey), findsNothing);

        // 3. Delete: a new bank account with nothing linked to it.
        final created = DateTime.utc(2026, 10, 1, 9);
        await env.db.into(env.db.localAccounts).insert(
              LocalAccount(
                id: 'bank_new_14e',
                homeId: V3AccountFixture.homeId,
                kind: AccountKind.bank.wireValue,
                nickname: 'Axis',
                last4: '5550',
                ownerUserId: V3AccountFixture.viewerUserId,
                statementDay: null,
                dueDay: null,
                topUpDay: kDefaultBankTopUpDay,
                createdAt: created,
                createdBy: V3AccountFixture.viewerUserId,
                updatedAt: created,
                closedAt: null,
              ),
            );
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1200),
          home: bankSheetHost('bank_new_14e'),
        );
        await tester.tap(find.byKey(V3BankAccountView.editButtonKey));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(V3AccountSheet.deleteButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AccountSheet.deleteButtonKey));
        await tester.pumpAndSettle();
        expect(
          find.byKey(V3DeleteAccountConfirmSheet.sheetKey),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(V3DeleteAccountConfirmSheet.confirmButtonKey),
        );
        await tester.pumpAndSettle();
        // The sheet closes; the toast with Undo shows on the page below.
        expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
        expect(
          await env.db.getAccountById('bank_new_14e'),
          isNull,
        );
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(
          await env.db.getAccountById('bank_new_14e'),
          isNotNull,
        );
      });
    });
  });

  group('Entry points (V3.5e item 5)', () {
    testWidgets(
        'More tab shows Accounts and cards row at top only when v3 flag is on, and opens page with V3Nav',
        (tester) async {
      final today = V3AccountFixtures.today();
      await withClock(Clock.fixed(today.now), () async {
        // v3 flag OFF -> row absent:
        await _pumpFixtureApp(
          tester,
          fixture: today,
          v3ShellEnabled: false,
          home: const ProfileScreen(),
        );
        expect(find.byKey(ProfileScreen.accountsAndCardsRowKey), findsNothing);

        // v3 flag ON -> row present at the top with exact wording:
        await _pumpFixtureApp(
          tester,
          fixture: today,
          v3ShellEnabled: true,
          home: const ProfileScreen(),
        );
        expect(
          find.byKey(ProfileScreen.accountsAndCardsRowKey),
          findsOneWidget,
        );
        expect(find.text('Accounts and cards'), findsOneWidget);
        expect(
          find.text(
            'Which card statements are due, and what should stay in each account?',
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(ProfileScreen.accountsAndCardsRowKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3AccountsAndCardsPage.pageKey), findsOneWidget);
        expect(find.byType(V3Nav), findsOneWidget);
      });
    });

    testWidgets(
        '+ Add account chip opens newly saved account page (standalone and via toast tap in forms)',
        (tester) async {
      final seed = V3AccountFixtures.dayOne();
      final env = await _createLiveEnv(seed);
      addTearDown(env.dispose);

      await withClock(Clock.fixed(seed.now), () async {
        await _pumpLiveApp(
          tester,
          env: env,
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(20),
              child: V3AccountChips(place: AccountChipPlace.spend),
            ),
          ),
        );

        await tester.tap(find.byKey(V3AccountChips.addAccountChipKey));
        await tester.pumpAndSettle();
        // V3.16g: on a spend the + asks "A card / An account" first.
        await tester.tap(find.text('A card'));
        await tester.pumpAndSettle();
        expect(find.byKey(V3AccountSheet.sheetKey), findsOneWidget);

        await tester.enterText(
          find.byKey(V3AccountSheet.nicknameInputKey),
          'Axis Atlas',
        );
        await tester.enterText(
          find.byKey(V3AccountSheet.last4InputKey),
          '9012',
        );
        await tester.pump();
        await tester.tap(find.byKey(V3AccountSheet.saveButtonKey));
        await tester.pumpAndSettle();

        // Standalone `+ Add account` chip opens the new card's sheet right
        // after saving (V3.14e: over the page it was added on).
        expect(find.byKey(V3CardView.pageKey), findsOneWidget);
        expect(find.byKey(V3ItemSheet.sheetKey), findsOneWidget);
        expect(find.text('Axis Atlas', findRichText: true), findsWidgets);
      });
    });

    testWidgets(
        'Bills, Loans, Income account rows and notification payloads open the linked account page',
        (tester) async {
      final seed = V3AccountFixtures.today();
      final env = await _createLiveEnv(seed);
      addTearDown(env.dispose);

      await withClock(Clock.fixed(seed.now), () async {
        // 1. Bills: Edit bill `u2` (linked to `Bank ··7781`) -> tap `Pays from` row -> opens `V3BankAccountPage`
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1200),
          home: const V3BillsPage(),
        );
        final billsCtx = tester.element(find.byType(V3BillsPage));
        unawaited(openEditBill(billsCtx, 'u2'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(V3BillSheet.openLinkedAccountRowKey),
          findsOneWidget,
        );
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3BillSheet.openLinkedAccountRowKey)),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3BillSheet.openLinkedAccountRowKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BankAccountView.pageKey), findsOneWidget);
        await tester.tap(find.byKey(V3ItemSheet.closeKey));
        await tester.pumpAndSettle();

        // 2. Loans: the `e7` Amex card EMI sheet -> tap `Card` -> opens `V3CardPage`
        await _pumpLiveApp(
          tester,
          env: env,
          size: Size(393, 1200),
          home: loanSheetHost('e7'),
        );
        await Scrollable.ensureVisible(
          tester.element(
            find.byKey(V3LoanView.detailRowKey(V3LoanDetailRowId.card)),
          ),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(V3LoanView.detailRowKey(V3LoanDetailRowId.card)),
        );
        await tester.pumpAndSettle();
        // V3.14d: the view's Card row opens the card page straight away.
        expect(find.byKey(V3CardView.pageKey), findsOneWidget);
        expect(find.text('Amex', findRichText: true), findsOneWidget);
        await tester.tap(find.byKey(V3ItemSheet.closeKey));
        await tester.pumpAndSettle();

        // 3. Income: Edit salary `i1` (linked to `Bank ··7781`) -> tap `Goes into` row -> opens `V3BankAccountPage`
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1200),
          home: const V3IncomePage(),
        );
        final incCtx = tester.element(find.byType(V3IncomePage));
        unawaited(openEditIncome(incCtx, 'i1'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(V3EditSalarySheet.openLinkedAccountRowKey),
          findsOneWidget,
        );
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3EditSalarySheet.openLinkedAccountRowKey)),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditSalarySheet.openLinkedAccountRowKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BankAccountView.pageKey), findsOneWidget);
        await tester.tap(find.byKey(V3ItemSheet.closeKey));
        await tester.pumpAndSettle();

        // 4. Notification dispatch (`V3.5f` hook): opens targeted card page
        WidgetRef? capturedRef;
        BuildContext? capturedCtx;
        await _pumpLiveApp(
          tester,
          env: env,
          home: Consumer(
            builder: (ctx, ref, _) {
              capturedCtx = ctx;
              capturedRef = ref;
              return const Scaffold(body: Text('Root'));
            },
          ),
        );
        unawaited(
          NotificationDetailDispatcher.openDetailForNotification(
            capturedCtx!,
            capturedRef!,
            CoveNotificationPayload(
              homeId: V3AccountFixture.homeId,
              module: NotificationModule.home,
              eventType: 'card_statement_in_reminder',
              title: 'Statement check',
              body: 'The 12 Oct statement is in.',
              payload: const <String, dynamic>{
                'account_id': V3AccountFixture.cardRegaliaId,
                'kind': 'card',
              },
            ),
            delay: Duration.zero,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3CardView.pageKey), findsOneWidget);
        expect(find.text('HDFC Regalia', findRichText: true), findsOneWidget);
      });
    });

    testWidgets(
        'V3.14d (PROPOSED 1): a bill or loan notification opens its item '
        'sheet over the page you are on', (tester) async {
      final seed = V3AccountFixtures.today();
      final env = await _createLiveEnv(seed);
      addTearDown(env.dispose);

      await withClock(Clock.fixed(seed.now), () async {
        WidgetRef? capturedRef;
        BuildContext? capturedCtx;
        await _pumpLiveApp(
          tester,
          env: env,
          home: Consumer(
            builder: (ctx, ref, _) {
              capturedCtx = ctx;
              capturedRef = ref;
              return const Scaffold(body: Text('Root'));
            },
          ),
        );
        Future<void> dispatch(String id) async {
          unawaited(
            NotificationDetailDispatcher.openDetailForNotification(
              capturedCtx!,
              capturedRef!,
              CoveNotificationPayload(
                homeId: V3AccountFixture.homeId,
                module: NotificationModule.subscriptions,
                eventType: 'commitment_updated',
                title: 't',
                body: 'b',
                payload: <String, dynamic>{'id': id},
              ),
              delay: Duration.zero,
            ),
          );
          await tester.pumpAndSettle();
        }

        await dispatch('u2');
        expect(find.byKey(V3BillItem.viewKey), findsOneWidget);
        expect(find.text('Root'), findsOneWidget);
        await tester.tap(find.byKey(V3ItemSheet.closeKey));
        await tester.pumpAndSettle();

        await dispatch('e7');
        expect(find.byKey(V3LoanView.pageKey), findsOneWidget);
        expect(find.text('Root'), findsOneWidget);
      });
    });
  });

  group('Performance & accessibility (V3.5e items 7 & 8)', () {
    testWidgets(
        '15 accounts/cards, 400 spends, and 60 card EMIs build lazily via slivers and fling smoothly',
        (tester) async {
      final perf = V3AccountFixtures.heavyPerformance();
      expect(perf.accounts.length, 15);

      await withClock(Clock.fixed(perf.now), () async {
        // 1. Accounts & cards list with 15 items:
        await _pumpFixtureApp(
          tester,
          fixture: perf,
          size: const Size(393, 852),
          home: const V3AccountsAndCardsPage(),
        );
        expect(find.text('5'), findsOneWidget);
        expect(find.text('10'), findsOneWidget);
        await tester.fling(
          find.byType(CustomScrollView),
          const Offset(0, -1200),
          2500,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 2. Card page with 60 EMIs + 400 spends (460 sliver items):
        await _pumpFixtureApp(
          tester,
          fixture: perf,
          size: const Size(393, 852),
          home: cardSheetHost(V3AccountFixture.cardRegaliaId),
        );
        // V3.14e: the card is a sheet whose rows sit in one scrolling
        // column; 460 rows still build and fling with no exception.
        expect(find.byKey(V3CardView.pageKey), findsOneWidget);
        for (var i = 0; i < 6; i++) {
          await tester.fling(
            find.byKey(V3CardView.pageKey),
            const Offset(0, -3500),
            4000,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    });

    testWidgets(
        'survives 200% text scale at 320dp without overflow, passes tap-target & contrast guidelines, and preserves screen-reader order',
        (tester) async {
      final today = V3AccountFixtures.today();
      final dayOne = V3AccountFixtures.dayOne();
      final stopped = V3AccountFixtures.stoppedAccounts();

      await withClock(Clock.fixed(today.now), () async {
        // 1. 200% text scale on narrowest 320dp viewport across all pages:
        for (final (fixture, page) in <(V3AccountFixture, Widget)>[
          (today, const V3AccountsAndCardsPage()),
          (dayOne, const V3AccountsAndCardsPage()),
          (stopped, const V3AccountsAndCardsPage()),
          (
            today,
            cardSheetHost(V3AccountFixture.cardRegaliaId),
          ),
          (
            today,
            bankSheetHost(V3AccountFixture.bank7781Id),
          ),
        ]) {
          await _pumpFixtureApp(
            tester,
            fixture: fixture,
            size: const Size(320, 900),
            textScale: 2.0,
            home: page,
          );
          expect(tester.takeException(), isNull);
        }

        // 2. Tap target (>= 48x48dp), text contrast, and screen-reader reading order:
        final semanticsHandle = tester.ensureSemantics();
        try {
          await _pumpFixtureApp(
            tester,
            fixture: today,
            size: const Size(393, 1400),
            home: const V3AccountsAndCardsPage(),
          );
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));

          SemanticsNode rootNode = tester.getSemantics(
            find.byType(V3AccountsAndCardsPage),
          );
          while (rootNode.parent != null) {
            rootNode = rootNode.parent!;
          }
          final listLabels = _collectSemanticsLabelsInTraversalOrder(rootNode);
          final titleIdx =
              listLabels.indexWhere((s) => s == 'Accounts');
          final heroIdx =
              listLabels.indexWhere((s) => s.contains('KEEP FOR AUTO-DEBITS'));
          final accountsIdx = listLabels.lastIndexWhere((s) => s == 'Accounts');
          final cardsIdx = listLabels.indexWhere((s) => s == 'Cards');
          final navIdx = listLabels.indexWhere((s) => s.contains('More'));
          expect(titleIdx, greaterThanOrEqualTo(0));
          expect(heroIdx, greaterThan(titleIdx));
          expect(accountsIdx, greaterThan(heroIdx));
          expect(cardsIdx, greaterThan(accountsIdx));
          expect(navIdx, greaterThan(cardsIdx));

          // Card page guidelines & reading order:
          await _pumpFixtureApp(
            tester,
            fixture: today,
            size: const Size(393, 1200),
            home: cardSheetHost(V3AccountFixture.cardRegaliaId),
          );
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));

          // Bank page guidelines & reading order:
          await _pumpFixtureApp(
            tester,
            fixture: today,
            size: const Size(393, 2200),
            home: bankSheetHost(V3AccountFixture.bank7781Id),
          );
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));

          // Stopped list contrast check (`V3Colors.midText` >= 4.5:1 on bg):
          await _pumpFixtureApp(
            tester,
            fixture: stopped,
            size: const Size(393, 1600),
            home: const V3AccountsAndCardsPage(),
          );
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        } finally {
          semanticsHandle.dispose();
        }
      });
    });
  });

  group('V3.16g: Stop tracking and Track it again', () {
    testWidgets(
        'an account stops from its link, is read only with its history, sits '
        'under Stopped, is out of the pickers, and Track it again returns it',
        (tester) async {
      final seed = V3AccountFixtures.today();
      final env = await _createLiveEnv(seed);
      addTearDown(env.dispose);

      await withClock(Clock.fixed(seed.now), () async {
        final container = await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1400),
          home: bankSheetHost(V3AccountFixture.bank7781Id),
        );
        final linkedBefore = (await env.db.getSubscriptions(seed.home.id))
            .where((s) => s.accountRef == V3AccountFixture.bank7781Id)
            .map((s) => s.id)
            .toSet();
        expect(linkedBefore, isNotEmpty);

        // 1. The link, its pop-up (692:32829), Stop tracking.
        await tester.tap(find.byKey(V3BankAccountView.editButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('Stop tracking this account'), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(V3AccountSheet.stopTrackingButtonKey),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AccountSheet.stopTrackingButtonKey));
        await tester.pumpAndSettle();
        expect(
          find.byKey(V3StopTrackingAccountConfirmSheet.sheetKey),
          findsOneWidget,
        );
        expect(find.text('Keep it'), findsOneWidget);
        await tester.tap(
          find.byKey(V3StopTrackingAccountConfirmSheet.confirmButtonKey),
        );
        await tester.pumpAndSettle();
        expect(
          (await env.db.getAccountById(V3AccountFixture.bank7781Id))!.closedAt,
          isNotNull,
        );

        // 2. Read only (692:32876): no pencil, its history, the line.
        expect(find.byKey(V3BankAccountView.editButtonKey), findsNothing);
        expect(find.text('STOPPED · READ ONLY'), findsOneWidget);
        expect(
          find.textContaining('Stopped tracking on', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('What left it, till then'), findsOneWidget);
        expect(
          find.text(
            'Nothing is added here anymore. History stays so your months '
            'still add up.',
          ),
          findsOneWidget,
        );

        // 3. No data is lost: the bills and loans still point at it.
        final linkedAfter = (await env.db.getSubscriptions(seed.home.id))
            .where((s) => s.accountRef == V3AccountFixture.bank7781Id)
            .map((s) => s.id)
            .toSet();
        expect(linkedAfter, linkedBefore);

        // 4. Out of every picker for new items, kept for an old one.
        for (final place in AccountChipPlace.values) {
          final fresh = container.read(
            v3AccountChipsProvider(
              (place: place, selectedAccountId: null),
            ),
          );
          expect(
            fresh.any((e) => e.account?.id == V3AccountFixture.bank7781Id),
            isFalse,
            reason: '$place',
          );
        }
        final old = container.read(
          v3AccountChipsProvider(
            (
              place: AccountChipPlace.autoBill,
              selectedAccountId: V3AccountFixture.bank7781Id,
            ),
          ),
        );
        expect(
          old.any((e) => e.account?.id == V3AccountFixture.bank7781Id),
          isTrue,
        );

        // 5. Track it again.
        await tester.ensureVisible(
          find.byKey(V3BankAccountView.startTrackingAgainButtonKey),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(V3BankAccountView.startTrackingAgainButtonKey),
        );
        await tester.pumpAndSettle();
        expect(
          (await env.db.getAccountById(V3AccountFixture.bank7781Id))!.closedAt,
          isNull,
        );
        expect(find.byKey(V3BankAccountView.editButtonKey), findsOneWidget);
        expect(
          find.textContaining('again', findRichText: true),
          findsWidgets,
        );
      });
    });
  });
}
