import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/add/add_flow.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/subscriptions/emi_tracker_screen.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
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
import 'item_sheet_harness.dart';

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

class _LiveLoansHarness {
  final AppDatabase db;
  final V3CommitmentFixture seed;
  final _InMemoryHomeKeyStore keyStore;
  final SodiumCryptoService crypto;

  _LiveLoansHarness._({
    required this.db,
    required this.seed,
    required this.keyStore,
    required this.crypto,
  });

  static Future<_LiveLoansHarness> create({
    V3CommitmentFixture? fixture,
    bool seedCommitments = false,
    bool seedIncomes = true,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
    V3SelectedLoanPlanStrategyNotifier.resetTestState();

    final resolvedSeed = fixture ?? V3CommitmentFixtures.today();
    final db = AppDatabase(NativeDatabase.memory());
    final crypto = SodiumCryptoService();
    final keyStore = _InMemoryHomeKeyStore();
    await keyStore.saveKey(resolvedSeed.home.id, crypto.generateHomeKey());

    await db.into(db.localHomes).insert(resolvedSeed.home);
    for (final row in resolvedSeed.budgetRows) {
      await db.into(db.localBudgetMonths).insert(row);
    }
    if (seedIncomes) {
      for (final inc in resolvedSeed.incomes) {
        await db.into(db.localIncomes).insert(inc);
      }
      for (final amt in resolvedSeed.incomeAmounts) {
        await db.into(db.localIncomeAmounts).insert(amt);
      }
      for (final rec in resolvedSeed.incomeReceipts) {
        await db.into(db.localIncomeReceipts).insert(rec);
      }
    }
    if (seedCommitments) {
      for (final sub in resolvedSeed.subscriptions) {
        await db.into(db.localSubscriptions).insert(sub);
      }
      for (final pay in resolvedSeed.payments) {
        await db.into(db.localCommitmentPayments).insert(pay);
      }
    }

    return _LiveLoansHarness._(
      db: db,
      seed: resolvedSeed,
      keyStore: keyStore,
      crypto: crypto,
    );
  }

  Future<void> dispose() async {
    await db.close();
  }

  List<Override> overrides({
    DateTime? nowOverride,
    bool v3Enabled = true,
    bool hasPartner = true,
  }) {
    final effectiveNow = nowOverride ?? seed.now;
    return <Override>[
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      homeClockNowProvider.overrideWithValue(effectiveNow),
      homeTimeZoneOffsetProvider.overrideWithValue(null),
      v3ShellProvider.overrideWith(() => _FixedShellFlag(v3Enabled)),
      activeHomeIdProvider.overrideWith(() => _FixedHomeId(seed.home.id)),
      activeHomeHasPartnerProvider.overrideWith(
        () => _FixedHasPartner(hasPartner),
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
      checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
      for (final screen in CoveScreen.values)
        firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
      expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
      listControllerProvider.overrideWithValue(_NoopListController()),
    ];
  }
}

Future<ProviderContainer> _pumpLiveApp(
  WidgetTester tester, {
  required _LiveLoansHarness harness,
  required Widget home,
  Size size = const Size(393, 950),
  double textScale = 1.0,
  bool boldText = false,
  bool v3Enabled = true,
  bool hasPartner = true,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: harness.overrides(
      v3Enabled: v3Enabled,
      hasPartner: hasPartner,
    ),
  );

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
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: scaler,
              boldText: boldText,
              disableAnimations: true,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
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

Future<void> _teardownLiveApp(
  WidgetTester tester,
  _LiveLoansHarness harness, [
  ProviderContainer? container,
]) async {
  await tester.pump(const Duration(seconds: 4));
  await tester.pumpWidget(const SizedBox.shrink());
  container?.dispose();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.runAsync(harness.dispose);
}

Future<void> _scrollSheetTo(WidgetTester tester, Finder target) async {
  var scrollables = find.descendant(
    of: find.byKey(V3LoanSheet.sheetKey),
    matching: find.byType(Scrollable),
  );
  // V3.14d: Edit loan inside the loan's item sheet scrolls with the sheet.
  if (scrollables.evaluate().isEmpty) {
    scrollables = find.descendant(
      of: find.byKey(V3ItemSheet.sheetKey),
      matching: find.byType(Scrollable),
    );
  }
  await tester.scrollUntilVisible(
    target,
    180,
    scrollable: scrollables.first,
  );
  await tester.pumpAndSettle();
}

void _expectNoClippedParagraphs(WidgetTester tester) {
  final paragraphs = tester.renderObjectList<RenderParagraph>(
    find.byType(RichText),
  );
  for (final p in paragraphs) {
    expect(
      p.didExceedMaxLines,
      isFalse,
      reason: 'Clipped text detected: "${p.text.toPlainText()}"',
    );
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await loadCoveFonts();
  });

  // ===========================================================================
  // 1. ADD BANK LOAN (`486:21484` + `486:23450` + `486:21703`):
  //    writes 1 subscription row (`kind: 'loan'`), 15 inferred payments,
  //    1 outbox event, Loan-free shift line, JUST ADDED badge, and Undo toast
  // ===========================================================================
  group('1. Save Bank loan, inferred payments, outbox, JUST ADDED & Undo', () {
    testWidgets(
        'saves Car loan (60m, 15 paid, Aug 2025, optional Loan amount + Rate + Last4), shows Loan-free shift, JUST ADDED & Undo',
        (tester) async {
      final harness = await _LiveLoansHarness.create(seedCommitments: true);
      late ProviderContainer container;

      await withClock(Clock.fixed(harness.seed.now), () async {
        container = await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 2400),
          home: const V3AllLoansPage(),
        );

        final outboxBefore =
            await harness.db.select(harness.db.localOutboxEvents).get();
        expect(outboxBefore, isEmpty);

        // Open Add Loan sheet via `openAddLoan`:
        final hostCtx = tester.element(find.byType(V3AllLoansPage));
        String? savedId;
        openAddLoan(hostCtx).then((id) => savedId = id);
        await tester.pumpAndSettle();

        expect(find.byKey(V3LoanSheet.sheetKey), findsOneWidget);
        expect(find.text('New loan'), findsOneWidget);
        expect(
          find.text('Add it once. Cove tracks every EMI to the last one.'),
          findsOneWidget,
        );

        // Phase 5 (`V3.5d`) `PAID FROM` & `+ Add account` are enabled while `Keep ₹... in Bank` stays off the sheet:
        expect(find.text('PAID FROM'), findsOneWidget);
        expect(find.text('+ Add account'), findsOneWidget);
        expect(find.textContaining('Keep ₹', findRichText: true), findsNothing);

        // Enter Car loan, ₹18,465, SBI:
        await tester.enterText(
          find.byKey(V3LoanSheet.nameInputKey),
          'Car loan',
        );
        await tester.enterText(
          find.byKey(V3LoanSheet.amountInputKey),
          '18465',
        );
        await tester.enterText(
          find.byKey(V3LoanSheet.lenderInputKey),
          'SBI',
        );
        await tester.pump();

        // Pick Due on -> 10th (`486:21617`):
        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.dueOnRowKey));
        await tester.tap(find.byKey(V3LoanSheet.dueOnRowKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3LoanDueOnPickerSheet.sheetKey), findsOneWidget);
        expect(find.text('Which day of the month?'), findsOneWidget);
        await tester.tap(find.byKey(V3LoanDueOnPickerSheet.dayKey(10)));
        await tester.pump();
        expect(
          find.text(
            'Repeats on the 10th. Next one is Tue 10 Nov.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        await tester.tap(find.byKey(V3LoanDueOnPickerSheet.doneButtonKey));
        await tester.pumpAndSettle();
        expect(
          find.text('10th of every month', findRichText: true),
          findsOneWidget,
        );

        // Select Auto-debit & You:
        await _scrollSheetTo(
          tester,
          find.byKey(V3LoanSheet.howAutoDebitChipKey),
        );
        await tester.tap(find.byKey(V3LoanSheet.howAutoDebitChipKey));
        await tester.pump();
        await tester.tap(
          find.byKey(V3LoanSheet.whoPaysChipKey(CommitmentWhoPays.you)),
        );
        await tester.pump();

        // Select 60 months & 15 EMIs already paid (`486:21484`):
        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.tenureChipKey(60)));
        await tester.tap(find.byKey(V3LoanSheet.tenureChipKey(60)));
        await tester.pump();
        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.paidChipKey(15)));
        await tester.tap(find.byKey(V3LoanSheet.paidChipKey(15)));
        await tester.pump();

        // Verify derived First EMI = Aug 2025, LAST EMI = Jul 2030,
        // LEFT TO PAY = ₹8,30,925, "15 paid · 45 left", and
        // "Loan-free in Aug 2030, not Aug 2029." (`486:21585`, `486:21593`)!
        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.summaryCardKey));
        expect(find.text('Aug 2025', findRichText: true), findsOneWidget);
        expect(find.text('Jul 2030', findRichText: true), findsOneWidget);
        expect(find.text('₹8,30,925', findRichText: true), findsOneWidget);
        expect(
          find.text('15 paid · 45 left', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text(
            'Loan-free in Aug 2030, not Aug 2029.',
            findRichText: true,
          ),
          findsOneWidget,
        );

        // Share of pay (`486:23626`): `27% → 31%`, calm line:
        expect(
          find.byKey(V3LoanSheet.shareOfPaySectionKey),
          findsOneWidget,
        );
        expect(find.text('27% → 31%', findRichText: true), findsOneWidget);
        expect(
          find.text(
            'This takes loans to 31% of your pay. Calm under 40%.',
            findRichText: true,
          ),
          findsOneWidget,
        );

        // Fill optional Loan amount (₹9,50,000), Interest rate (8.9%), Loan account (7781):
        await _scrollSheetTo(
          tester,
          find.byKey(V3LoanSheet.optionalLoanAmountRowKey),
        );
        await tester.tap(find.byKey(V3LoanSheet.optionalLoanAmountRowKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3LoanAmountFieldSheet.inputKey),
          '950000',
        );
        await tester.pump();
        await tester.tap(find.byKey(V3LoanAmountFieldSheet.saveButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('₹9,50,000', findRichText: true), findsOneWidget);

        await tester.tap(find.byKey(V3LoanSheet.optionalInterestRowKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3LoanInterestSheet.rateInputKey),
          '8.9',
        );
        await tester.pump();
        await tester.tap(find.byKey(V3LoanInterestSheet.saveButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('8.9% a year', findRichText: true), findsOneWidget);

        await tester.tap(find.byKey(V3LoanSheet.optionalLoanAccountRowKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3LoanTextFieldSheet.inputKey),
          '7781',
        );
        await tester.pump();
        await tester.tap(find.byKey(V3LoanTextFieldSheet.saveButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('••7781', findRichText: true), findsOneWidget);

        // Save loan:
        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.saveButtonKey));
        await tester.tap(find.byKey(V3LoanSheet.saveButtonKey));
        await tester.pumpAndSettle();

        expect(savedId, isNotNull);
        final savedRow = await harness.db.getSubscriptionById(savedId!);
        expect(savedRow, isNotNull);
        expect(savedRow!.kind, 'loan');
        expect(savedRow.loanType, 'bank');
        expect(savedRow.name, 'Car loan');
        expect(savedRow.lender, 'SBI');
        expect(savedRow.amount, 18465.0);
        expect(savedRow.dueDay, 10);
        expect(savedRow.markedHow, 'auto');
        expect(savedRow.whoPays, 'you');
        expect(savedRow.totalInstallments, 60);
        expect(savedRow.paidInstallments, 15);
        expect(savedRow.firstEmiMonth, '2025-08');
        expect(savedRow.loanAmount, 950000.0);
        expect(savedRow.interestKind, 'rate');
        expect(savedRow.interestRate, 8.9);
        expect(savedRow.loanAccountLast4, '7781');
        expect(savedRow.accountRef, isNull);

        // 15 inferred payment records (`2025-08-10` .. `2026-10-10`):
        final inferredRows =
            await harness.db.getCommitmentPayments(savedId!);
        expect(inferredRows, hasLength(15));
        expect(
          inferredRows.every((p) => p.source == 'inferred' && p.state == 'paid'),
          isTrue,
        );
        expect(inferredRows.first.dueOn, '2025-08-10');
        expect(inferredRows.last.dueOn, '2026-10-10');

        // Strictly ONE outbox event (`subscription_added`):
        final outboxAfter =
            await harness.db.select(harness.db.localOutboxEvents).get();
        expect(outboxAfter, hasLength(1));
        expect(outboxAfter.single.eventType, 'subscription_added');

        // Post-save toast ("Car loan added to Loans") + JUST ADDED badge (`486:21703`):
        expect(find.text('Car loan added to Loans'), findsOneWidget);
        expect(
          find.byKey(V3AllLoansPage.justAddedBadgeKey(savedId!)),
          findsOneWidget,
        );

        // Undo deletes the loan & payments, tombstones it, and clears JUST ADDED:
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        expect(await harness.db.getSubscriptionById(savedId!), isNull);
        expect(await harness.db.getCommitmentPayments(savedId!), isEmpty);
        expect(await harness.db.isTombstoned(savedId!), isTrue);
        expect(container.read(v3JustAddedLoanIdProvider), isNull);
      });

      await _teardownLiveApp(tester, harness, container);
    });
  });

  // ===========================================================================
  // 2. CARD EMI & MERCHANT EMI TYPES, FIRST EMI PRECEDENCE & SHARE OF PAY
  // ===========================================================================
  group('2. Card EMI, Merchant EMI, First EMI <-> paid sync & share-of-pay', () {
    testWidgets(
        'Card EMI forces I pay it with card-bill note, saves Bought for / No-cost / Order number; Merchant EMI saves custom tenure & custom paid',
        (tester) async {
      final harness = await _LiveLoansHarness.create(seedCommitments: false);
      late ProviderContainer container;

      await withClock(Clock.fixed(harness.seed.now), () async {
        container = await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1200),
          home: const V3LoansPage(),
        );

        // 1. Open Card EMI from Day-one step 2 (`Add card EMIs`):
        await tester.tap(find.byKey(V3LoansPage.dayOneStepKey(2)));
        await tester.pumpAndSettle();
        expect(find.byKey(V3LoanSheet.sheetKey), findsOneWidget);

        // Switch to Auto-debit is disabled on Card EMI; `I pay it` is selected + style line shown!
        final autoChip = tester.widget<V3Chip>(
          find.byKey(V3LoanSheet.howAutoDebitChipKey),
        );
        final manualChip = tester.widget<V3Chip>(
          find.byKey(V3LoanSheet.howManualChipKey),
        );
        expect(autoChip.onSelected, isNull);
        expect(manualChip.selected, isTrue);
        expect(find.byKey(V3LoanSheet.cardEmiHowNoteKey), findsOneWidget);

        await tester.enterText(
          find.byKey(V3LoanSheet.nameInputKey),
          'MacBook EMI',
        );
        await tester.enterText(
          find.byKey(V3LoanSheet.amountInputKey),
          '8500',
        );
        await tester.enterText(
          find.byKey(V3LoanSheet.lenderInputKey),
          'HDFC card',
        );
        await tester.pump();
        expect(
          find.text(
            'On your HDFC bill, every 5th. You pay it, then tick it.',
            findRichText: true,
          ),
          findsOneWidget,
        );

        // Optional block shows Card EMI fields (`Bought for`, `Interest rate`, `Order number`):
        await _scrollSheetTo(
          tester,
          find.byKey(V3LoanSheet.optionalBoughtForRowKey),
        );
        expect(
          find.byKey(V3LoanSheet.optionalBoughtForRowKey),
          findsOneWidget,
        );
        expect(
          find.byKey(V3LoanSheet.optionalOrderNumberRowKey),
          findsOneWidget,
        );
        expect(
          find.byKey(V3LoanSheet.optionalLoanAccountRowKey),
          findsNothing,
        );

        await tester.tap(find.byKey(V3LoanSheet.optionalBoughtForRowKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3LoanAmountFieldSheet.inputKey),
          '102000',
        );
        await tester.pump();
        await tester.tap(find.byKey(V3LoanAmountFieldSheet.saveButtonKey));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3LoanSheet.optionalInterestRowKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3LoanInterestSheet.noCostModeChipKey));
        await tester.pump();
        await tester.tap(find.byKey(V3LoanInterestSheet.saveButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('No-cost'), findsOneWidget);

        await tester.tap(find.byKey(V3LoanSheet.optionalOrderNumberRowKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3LoanTextFieldSheet.inputKey),
          '404-9988',
        );
        await tester.pump();
        await tester.tap(find.byKey(V3LoanTextFieldSheet.saveButtonKey));
        await tester.pumpAndSettle();

        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.saveButtonKey));
        await tester.tap(find.byKey(V3LoanSheet.saveButtonKey));
        await tester.pumpAndSettle();

        final subsAfterCard =
            await harness.db.select(harness.db.localSubscriptions).get();
        expect(subsAfterCard, hasLength(1));
        final cardRow = subsAfterCard.single;
        expect(cardRow.loanType, 'card_emi');
        expect(cardRow.markedHow, 'manual');
        expect(cardRow.lender, 'HDFC card');
        expect(cardRow.boughtFor, 102000.0);
        expect(cardRow.interestKind, 'no_cost');
        expect(cardRow.interestRate, isNull);
        expect(cardRow.orderNumber, '404-9988');

        // 2. Open `+` on Loans page -> add Merchant EMI with custom tenure (18) & First EMI picker:
        await tester.tap(find.byKey(V3LoansPage.headerAddButtonKey));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(V3LoanSheet.amountInputKey),
          '4200',
        );
        await tester.tap(
          find.byKey(V3LoanSheet.typeChipKey(CommitmentLoanType.merchantEmi)),
        );
        await tester.pump();
        await tester.enterText(
          find.byKey(V3LoanSheet.lenderInputKey),
          'Bajaj Finserv',
        );
        await tester.pump();

        // Custom tenure `Other` -> `18` months:
        await _scrollSheetTo(
          tester,
          find.byKey(V3LoanSheet.tenureOtherChipKey),
        );
        await tester.tap(find.byKey(V3LoanSheet.tenureOtherChipKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3LoanSheet.tenureCustomInputKey),
          '18',
        );
        await tester.pump();

        // Pick First EMI via month picker -> `Jun 2026` (5 due dates passed on 5th by 15 Oct 2026: Jun, Jul, Aug, Sep, Oct -> 5 paid!):
        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.firstEmiRowKey));
        await tester.tap(find.byKey(V3LoanSheet.firstEmiRowKey));
        await tester.pumpAndSettle();
        expect(
          find.byKey(V3LoanFirstEmiPickerSheet.sheetKey),
          findsOneWidget,
        );
        await tester.tap(find.byKey(V3LoanFirstEmiPickerSheet.monthChipKey(6)));
        await tester.pump();
        await tester.tap(find.byKey(V3LoanFirstEmiPickerSheet.doneButtonKey));
        await tester.pumpAndSettle();

        expect(find.text('Jun 2026', findRichText: true), findsOneWidget);
        expect(
          find.text('5 paid · 13 left', findRichText: true),
          findsOneWidget,
        );

        // Leave NAME blank -> defaults to lender ('Bajaj Finserv'):
        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.saveButtonKey));
        await tester.tap(find.byKey(V3LoanSheet.saveButtonKey));
        await tester.pumpAndSettle();

        final allSubs =
            await harness.db.select(harness.db.localSubscriptions).get();
        expect(allSubs, hasLength(2));
        final merchRow =
            allSubs.firstWhere((s) => s.loanType == 'merchant_emi');
        expect(merchRow.name, 'Bajaj Finserv');
        expect(merchRow.totalInstallments, 18);
        expect(merchRow.paidInstallments, 5);
        expect(merchRow.firstEmiMonth, '2026-06');
        final merchPayments =
            await harness.db.getCommitmentPayments(merchRow.id);
        expect(merchPayments, hasLength(5));
      });

      await _teardownLiveApp(tester, harness, container);
    });

    testWidgets(
        'Share of pay renders past-40% burnt warning (> 40%) and hides completely when regularPay is zero',
        (tester) async {
      // 1. With regularPay (`₹5,10,000` in `today()`), adding `₹90,000` EMI crosses 40% (`27% → 45%`):
      final richHarness = await _LiveLoansHarness.create(
        seedCommitments: true,
        seedIncomes: true,
      );
      final richContainer = await _pumpLiveApp(
        tester,
        harness: richHarness,
        size: const Size(393, 1800),
        home: const Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: V3LoanSheet(
              initialDraft: V3AddLoanDraft(
                name: 'Home loan',
                rawAmount: '90000',
              ),
            ),
          ),
        ),
      );
      await _scrollSheetTo(
        tester,
        find.byKey(V3LoanSheet.shareOfPaySectionKey),
      );
      expect(find.byKey(V3LoanSheet.shareOfPaySectionKey), findsOneWidget);
      expect(find.text('27% → 45%', findRichText: true), findsOneWidget);
      expect(
        find.text(
          'This takes loans to 45% of your pay. '
          'Lenders get careful past 40%. Worth a second look.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      await _teardownLiveApp(tester, richHarness, richContainer);

      // 2. Without regularPay (`seedIncomes: false`), `LOANS, SHARE OF YOUR PAY` is completely absent:
      final noPayHarness = await _LiveLoansHarness.create(
        seedCommitments: true,
        seedIncomes: false,
      );
      final noPayContainer = await _pumpLiveApp(
        tester,
        harness: noPayHarness,
        size: const Size(393, 1800),
        home: const Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: V3LoanSheet(
              initialDraft: V3AddLoanDraft(
                name: 'Home loan',
                rawAmount: '95000',
              ),
            ),
          ),
        ),
      );
      expect(find.byKey(V3LoanSheet.shareOfPaySectionKey), findsNothing);
      expect(find.text('LOANS, SHARE OF YOUR PAY'), findsNothing);
      await _teardownLiveApp(tester, noPayHarness, noPayContainer);
    });
  });

  // ===========================================================================
  // 3. VALIDATION, LAST-4 ACCOUNT GUARD & DISCARD CONFIRMATION (`V3.4h` item 6)
  // ===========================================================================
  group('3. Validation (amount, tenure 1..360, paid <= tenure, last-4) & Discard',
      () {
    testWidgets(
        'enforces amount > 0, tenure 1..360, paid <= tenure, Last day dueDay, rejects >4 account digits, and prompts Discard this?',
        (tester) async {
      final harness = await _LiveLoansHarness.create(seedCommitments: false);
      final container = await _pumpLiveApp(
        tester,
        harness: harness,
        size: const Size(393, 1100),
        home: const V3LoansPage(),
      );

      // 1. Untouched sheet closes without asking "Discard this?":
      await tester.tap(find.byKey(V3LoansPage.dayOneStepKey(1)));
      await tester.pumpAndSettle();
      expect(find.byKey(V3LoanSheet.sheetKey), findsOneWidget);

      // Save is disabled when amount is empty (`0`):
      await _scrollSheetTo(tester, find.byKey(V3LoanSheet.saveButtonKey));
      expect(
        tester
            .widget<V3Button>(find.byKey(V3LoanSheet.saveButtonKey))
            .onPressed,
        isNull,
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('DISCARD THIS?'), findsNothing);
      expect(find.byKey(V3LoanSheet.sheetKey), findsNothing);

      // 2. Open again, type inputs, verify validation errors & Discard prompt:
      await tester.tap(find.byKey(V3LoansPage.dayOneStepKey(1)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(V3LoanSheet.amountInputKey), '12000');
      await tester.pump();

      // Tenure out of range (`0` and `1000` > 360):
      await _scrollSheetTo(tester, find.byKey(V3LoanSheet.tenureOtherChipKey));
      await tester.tap(find.byKey(V3LoanSheet.tenureOtherChipKey));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(V3LoanSheet.tenureCustomInputKey),
        '1000',
      );
      await tester.pump();
      expect(find.byKey(V3LoanSheet.tenureErrorKey), findsOneWidget);
      expect(find.text('Enter 1 to 360 months.', findRichText: true), findsOneWidget);
      await _scrollSheetTo(tester, find.byKey(V3LoanSheet.saveButtonKey));
      expect(
        tester
            .widget<V3Button>(find.byKey(V3LoanSheet.saveButtonKey))
            .onPressed,
        isNull,
      );

      // Set valid tenure `24`, then set paid > tenure (`30`):
      await _scrollSheetTo(
        tester,
        find.byKey(V3LoanSheet.tenureCustomInputKey),
      );
      await tester.enterText(
        find.byKey(V3LoanSheet.tenureCustomInputKey),
        '24',
      );
      await tester.pump();
      expect(find.byKey(V3LoanSheet.tenureErrorKey), findsNothing);

      await _scrollSheetTo(tester, find.byKey(V3LoanSheet.paidOtherChipKey));
      await tester.tap(find.byKey(V3LoanSheet.paidOtherChipKey));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(V3LoanSheet.paidCustomInputKey),
        '30',
      );
      await tester.pump();
      expect(find.byKey(V3LoanSheet.paidErrorKey), findsOneWidget);
      expect(
        find.text('Paid EMIs can’t exceed 24.', findRichText: true),
        findsOneWidget,
      );

      // Fix paid to `6`:
      await tester.enterText(
        find.byKey(V3LoanSheet.paidCustomInputKey),
        '6',
      );
      await tester.pump();
      expect(find.byKey(V3LoanSheet.paidErrorKey), findsNothing);

      // Pick `Last day` in Due on picker:
      await _scrollSheetTo(tester, find.byKey(V3LoanSheet.dueOnRowKey));
      await tester.tap(find.byKey(V3LoanSheet.dueOnRowKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3LoanDueOnPickerSheet.lastDayButtonKey));
      await tester.pump();
      await tester.tap(find.byKey(V3LoanDueOnPickerSheet.doneButtonKey));
      await tester.pumpAndSettle();
      expect(find.text('Last day of every month'), findsOneWidget);

      // Loan account rejects >4 digits (`123456`):
      await _scrollSheetTo(
        tester,
        find.byKey(V3LoanSheet.optionalLoanAccountRowKey),
      );
      await tester.tap(find.byKey(V3LoanSheet.optionalLoanAccountRowKey));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(V3LoanTextFieldSheet.inputKey),
        '123456',
      );
      await tester.pump();
      expect(find.byKey(V3LoanTextFieldSheet.errorKey), findsOneWidget);
      expect(
        tester
            .widget<V3Button>(find.byKey(V3LoanTextFieldSheet.saveButtonKey))
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byKey(V3LoanTextFieldSheet.inputKey),
        '4421',
      );
      await tester.pump();
      await tester.tap(find.byKey(V3LoanTextFieldSheet.saveButtonKey));
      await tester.pumpAndSettle();
      expect(find.text('••4421', findRichText: true), findsOneWidget);

      // Closing dirty sheet prompts "Discard this?":
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('DISCARD THIS?'), findsOneWidget);

      // "Keep editing" keeps sheet open:
      await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3LoanSheet.sheetKey), findsOneWidget);

      // "Discard" closes without saving:
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3LoanSheet.sheetKey), findsNothing);
      expect(
        await harness.db.select(harness.db.localSubscriptions).get(),
        isEmpty,
      );

      await _teardownLiveApp(tester, harness, container);
    });
  });

  // ===========================================================================
  // 4. EDIT LOAN, RECONCILE INFERRED PAYMENTS, CLOSE IT EARLY & DELETE + UNDO
  // ===========================================================================
  group('4. Edit loan, Close it early, and Delete (with & without paid history) + Undo',
      () {
    testWidgets(
        'edits loan & reconciles inferred payments with Undo, triggers Close it early, asks before deleting paid history, and restores on Undo',
        (tester) async {
      final harness = await _LiveLoansHarness.create(
        fixture: V3CommitmentFixtures.carLoanAutoDebit(),
        seedCommitments: true,
      );
      late ProviderContainer container;
      await withClock(Clock.fixed(harness.seed.now), () async {
        container = await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 2100),
          home: loanSheetHost('e_car'),
        );

        // 1. The pencil turns the loan's sheet into Edit loan (V3.14d):
        await tester.tap(find.byKey(V3LoanView.editButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3LoanSheet.sheetKey), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
          'Edit loan',
        );
        expect(find.text('Changes count from the next EMI.'), findsOneWidget);
        expect(find.byKey(V3LoanSheet.saveButtonKey), findsNothing);
        expect(find.byKey(V3LoanSheet.closeEarlyButtonKey), findsNothing);
        expect(find.text('Delete this loan'), findsOneWidget);

        // Change amount to ₹19,000 and EMIs already paid from 15 down to 6:
        await tester.enterText(
          find.byKey(V3LoanSheet.amountInputKey),
          '19000',
        );
        await tester.pump();
        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.paidChipKey(6)));
        await tester.tap(find.byKey(V3LoanSheet.paidChipKey(6)));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3ItemSheet.saveKey));
        await tester.pumpAndSettle();

        // Save lands on the view with "Saved changes".
        expect(find.byKey(V3LoanView.pageKey), findsOneWidget);
        expect(find.byKey(V3LoanSheet.sheetKey), findsNothing);
        expect(find.text('Saved changes'), findsOneWidget);
        final updatedSub = await harness.db.getSubscriptionById('e_car');
        expect(updatedSub!.amount, 19000.0);
        expect(updatedSub.paidInstallments, 6);
        final paymentsAfterEdit =
            await harness.db.getCommitmentPayments('e_car');
        expect(paymentsAfterEdit, hasLength(6));
        expect(
          await harness.db.select(harness.db.localOutboxEvents).get(),
          hasLength(1),
        );

        // Undo restores `amount = 18465` and all `15` paid history rows!
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        final restoredSub = await harness.db.getSubscriptionById('e_car');
        expect(restoredSub!.amount, 18465.0);
        expect(restoredSub.paidInstallments, 15);
        expect(
          await harness.db.getCommitmentPayments('e_car'),
          hasLength(15),
        );

        // 2. "Close it early" is on the view: it pre-picks `e_car` and opens
        // the Close early page over the sheet; Back lands on the loan.
        await tester.ensureVisible(find.byKey(V3LoanView.closeEarlyLinkKey));
        await tester.tap(find.byKey(V3LoanView.closeEarlyLinkKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3CloseEarlyPage), findsOneWidget);
        expect(
          container.read(v3CloseEarlyPickedIdsProvider),
          equals(<String>{'e_car'}),
        );
        Navigator.of(tester.element(find.byType(V3CloseEarlyPage))).pop();
        await tester.pumpAndSettle();
        expect(find.byKey(V3LoanView.pageKey), findsOneWidget);

        // 3. "Delete this loan" on a loan WITH paid history (`15` paid) asks first!
        await tester.tap(find.byKey(V3LoanView.editButtonKey));
        await tester.pumpAndSettle();
        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.deleteButtonKey));
        await tester.tap(find.byKey(V3LoanSheet.deleteButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(V3DeleteLoanConfirmSheet.sheetKey), findsOneWidget);
        expect(find.byType(V3ConfirmPopup), findsOneWidget);
        expect(find.text('DELETE THIS LOAN?'), findsOneWidget);
        expect(
          find.text(
            'Removes Car loan and its 15 paid EMIs from Loans.',
            findRichText: true,
          ),
          findsOneWidget,
        );

        // "Keep it" keeps the loan:
        await tester.tap(find.byKey(V3DeleteLoanConfirmSheet.keepButtonKey));
        await tester.pumpAndSettle();
        expect(await harness.db.getSubscriptionById('e_car'), isNotNull);

        // Confirm "Delete" -> tombstones & deletes, shows Undo toast, and Undo restores everything!
        await tester.tap(find.byKey(V3LoanSheet.deleteButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(V3DeleteLoanConfirmSheet.confirmButtonKey),
        );
        await tester.pumpAndSettle();

        expect(await harness.db.getSubscriptionById('e_car'), isNull);
        expect(await harness.db.getCommitmentPayments('e_car'), isEmpty);
        expect(await harness.db.isTombstoned('e_car'), isTrue);
        expect(find.text('Car loan deleted'), findsOneWidget);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        expect(await harness.db.isTombstoned('e_car'), isFalse);
        expect(await harness.db.getSubscriptionById('e_car'), isNotNull);
        expect(
          await harness.db.getCommitmentPayments('e_car'),
          hasLength(15),
        );
      });

      await _teardownLiveApp(tester, harness, container);
    });

    testWidgets(
        'deleting a loan with 0 paid history asks once without the payments warning, and private loans never write to outbox',
        (tester) async {
      final harness = await _LiveLoansHarness.create(seedCommitments: false);
      late ProviderContainer container;

      await withClock(Clock.fixed(harness.seed.now), () async {
        container = await _pumpLiveApp(
          tester,
          harness: harness,
          size: const Size(393, 1200),
          home: const V3LoansPage(),
        );

        // 1. Add a private loan (`isPrivate: true`, `0` paid):
        final ctx = tester.element(find.byType(V3LoansPage));
        String? privId;
        openAddLoan(
          ctx,
          isPrivate: true,
          initialDraft: const V3AddLoanDraft(
            name: 'Private Gold Loan',
            rawAmount: '6000',
            lender: 'Muthoot',
            paidInstallments: 0,
            tenure: 12,
          ),
        ).then((id) => privId = id);
        await tester.pumpAndSettle();

        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.saveButtonKey));
        await tester.tap(find.byKey(V3LoanSheet.saveButtonKey));
        await tester.pumpAndSettle();

        expect(privId, isNotNull);
        expect(
          (await harness.db.getSubscriptionById(privId!))!.isPrivate,
          isTrue,
        );
        // Zero outbox events on private add:
        expect(
          await harness.db.select(harness.db.localOutboxEvents).get(),
          isEmpty,
        );

        // 2. Edit private loan -> still zero outbox events:
        openEditLoan(ctx, privId!);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3LoanSheet.amountInputKey),
          '6500',
        );
        await tester.pump();
        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.saveButtonKey));
        await tester.tap(find.byKey(V3LoanSheet.saveButtonKey));
        await tester.pumpAndSettle();

        expect(
          (await harness.db.getSubscriptionById(privId!))!.amount,
          6500.0,
        );
        expect(
          await harness.db.select(harness.db.localOutboxEvents).get(),
          isEmpty,
        );

        // 3. Delete private loan with 0 paid history -> deletes immediately (no confirm sheet) & 0 outbox events:
        openEditLoan(ctx, privId!);
        await tester.pumpAndSettle();
        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.deleteButtonKey));
        await tester.tap(find.byKey(V3LoanSheet.deleteButtonKey));
        await tester.pumpAndSettle();

        // V3.14b: no paid history still asks once (NO-FRAME confirm), with
        // no payments warning.
        expect(find.byKey(V3DeleteLoanConfirmSheet.sheetKey), findsNothing);
        expect(find.byKey(V3DeleteKind.loan.popupKey), findsOneWidget);
        await tester.tap(find.byKey(V3DeleteKind.loan.yesKey));
        await tester.pumpAndSettle();
        expect(await harness.db.getSubscriptionById(privId!), isNull);
        expect(
          await harness.db.select(harness.db.localOutboxEvents).get(),
          isEmpty,
        );
      });

      await _teardownLiveApp(tester, harness, container);
    });
  });

  // ===========================================================================
  // 5. V2 FLAG-OFF COMPATIBILITY & ACCESSIBILITY AT 200% TEXT SCALE
  // ===========================================================================
  group('5. v2 flag-off compatibility & 200% text scale across 320 / 411 / 840dp',
      () {
    testWidgets(
        'with v3ShellProvider off, Money Day-one still opens the v3 New loan sheet and v2 EMI creation + EmiTrackerScreen work unchanged',
        (tester) async {
      final harness = await _LiveLoansHarness.create(
        fixture: V3CommitmentFixtures.dayOne(),
        seedCommitments: false,
        seedIncomes: false,
      );
      final container = await _pumpLiveApp(
        tester,
        harness: harness,
        v3Enabled: false,
        size: const Size(393, 950),
        home: const V3MoneyPage(),
      );

      // Tapping "Add your loans" opens the v3 sheet whatever the flag says (V3.4k item 3):
      await tester.tap(find.byKey(V3MoneyPage.dayOneStepKey(3)));
      await tester.pumpAndSettle();
      expect(find.byType(AddFlow), findsNothing);
      expect(find.byKey(V3LoanSheet.sheetKey), findsOneWidget);

      // Tear down and mount legacy EmiTrackerScreen, creating a v2 EMI via SubscriptionController:
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final emiContainer = await _pumpLiveApp(
        tester,
        harness: harness,
        v3Enabled: false,
        home: const EmiTrackerScreen(),
      );
      final v2Ctrl = emiContainer.read(subscriptionControllerProvider);
      await v2Ctrl.createSubscription(
        name: 'Legacy Bike EMI',
        amount: 5400,
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 11, 10),
        endDate: DateTime(2028, 10, 10),
        category: 'Loan',
        financedThrough: 'Hero FinCorp',
        totalInstallments: 24,
        paidInstallments: 0,
        isPrivate: false,
      );
      await tester.pumpAndSettle();

      final legacyRows =
          await harness.db.select(harness.db.localSubscriptions).get();
      expect(legacyRows, hasLength(1));
      expect(legacyRows.single.name, 'Legacy Bike EMI');
      expect(legacyRows.single.totalInstallments, 24);
      expect(find.text('Legacy Bike EMI'), findsOneWidget);

      container.dispose();
      await _teardownLiveApp(tester, harness, emiContainer);
    });

    testWidgets(
        'Add, Due on picker, First EMI picker, and Edit sheets render with zero overflow, zero clipped text, and >= 44x44dp tap targets at 2.0x text scale across 320 / 411 / 840dp',
        (tester) async {
      final harness = await _LiveLoansHarness.create(
        fixture: V3CommitmentFixtures.carLoanAutoDebit(),
        seedCommitments: true,
      );
      final carLoan =
          harness.seed.subscriptions.firstWhere((s) => s.id == 'e_car');

      for (final width in <double>[320, 411, 840]) {
        final container = await _pumpLiveApp(
          tester,
          harness: harness,
          size: Size(width, 1200),
          textScale: 2.0,
          boldText: true,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: V3LoanSheet(existingSubscription: carLoan),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        _expectNoClippedParagraphs(tester);

        await _scrollSheetTo(tester, find.byKey(V3LoanSheet.deleteButtonKey));
        expect(tester.takeException(), isNull);
        _expectNoClippedParagraphs(tester);

        for (final key in <Key>[
          V3LoanSheet.saveButtonKey,
          V3LoanSheet.closeEarlyButtonKey,
          V3LoanSheet.deleteButtonKey,
        ]) {
          final sz = tester.getSize(find.byKey(key));
          expect(sz.width, greaterThanOrEqualTo(44.0));
          expect(sz.height, greaterThanOrEqualTo(44.0));
        }

        // Also check V3LoanDueOnPickerSheet at 2.0x text scale:
        final dueContainer = await _pumpLiveApp(
          tester,
          harness: harness,
          size: Size(width, 1200),
          textScale: 2.0,
          boldText: true,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: V3LoanDueOnPickerSheet(
                initialDay: 10,
                today: harness.seed.now,
                onDone: (_) {},
                onCancel: () {},
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        _expectNoClippedParagraphs(tester);
        final day10Size = tester.getSize(
          find.byKey(V3LoanDueOnPickerSheet.dayKey(10)),
        );
        expect(day10Size.width, greaterThanOrEqualTo(44.0));
        expect(day10Size.height, greaterThanOrEqualTo(44.0));

        container.dispose();
        dueContainer.dispose();
      }

      await _teardownLiveApp(tester, harness);
    });
  });
}
