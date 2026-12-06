import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_tokens.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/notifications/notification_models.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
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
import 'package:cove/v3/add/v3_add.dart' show V3DiscardConfirmSheet;
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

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

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

class _RecordingNotificationSink implements LocalNotificationSink {
  final List<RenderedNotification> shown = <RenderedNotification>[];
  final List<({RenderedNotification notification, DateTime scheduledAt})>
      scheduled = <({RenderedNotification notification, DateTime scheduledAt})>[];
  final List<({int id, String? tag})> cancelled = <({int id, String? tag})>[];

  @override
  Future<void> show(RenderedNotification notification) async {
    shown.add(notification);
  }

  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async {
    scheduled.add((notification: notification, scheduledAt: scheduledAt));
  }

  @override
  Future<void> cancel({required int id, String? tag}) async {
    cancelled.add((id: id, tag: tag));
  }

  @override
  Future<void> cancelAll() async {}
}

Future<void> _seedDatabase(
  AppDatabase db,
  _InMemoryHomeKeyStore keyStore,
  SodiumCryptoService crypto,
  V3CommitmentFixture seed,
) async {
  await keyStore.saveKey(seed.home.id, crypto.generateHomeKey());
  await db.into(db.localHomes).insert(seed.home);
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
  for (final exp in seed.expenses) {
    await db.into(db.localExpenses).insert(exp);
  }
  for (final b in seed.budgetRows) {
    await db.into(db.localBudgetMonths).insert(b);
  }
}

List<Override> _liveDbOverrides({
  required AppDatabase db,
  required _InMemoryHomeKeyStore keyStore,
  required SodiumCryptoService crypto,
  required NotificationService notifService,
  required V3CommitmentFixture seed,
  DateTime? nowOverride,
  bool v3Enabled = true,
  CoveUser? authUserOverride,
}) {
  return <Override>[
    appDatabaseProvider.overrideWithValue(db),
    homeKeyStoreProvider.overrideWithValue(keyStore),
    sodiumCryptoServiceProvider.overrideWithValue(crypto),
    notificationServiceProvider.overrideWithValue(notifService),
    homeClockNowProvider.overrideWithValue(nowOverride ?? seed.now),
    homeTimeZoneOffsetProvider.overrideWithValue(null),
    v3ShellProvider.overrideWith(() => _FixedShellFlag(v3Enabled)),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    activeHomeIdProvider.overrideWith(() => _FixedHomeId(seed.home.id)),
    activeHomeHasPartnerProvider.overrideWith(
      () => _FixedHasPartner(seed.hasPartner),
    ),
    authProvider
        .overrideWith(() => _FixedAuth(authUserOverride ?? seed.authUser)),
    userProfileProvider.overrideWith(
      () => _FixedUserProfile(seed.viewerProfile),
    ),
    partnerProfileProvider.overrideWith(
      () => _FixedPartnerProfile(seed.partnerProfile),
    ),
    monthlyBudgetProvider.overrideWith(
      () => _FixedMonthlyBudget(seed.home.monthlyBudget),
    ),
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    listControllerProvider.overrideWithValue(_NoopListController()),
  ];
}

Widget _buildTestApp({
  required List<Override> overrides,
  required Widget home,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildV3GoldenTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: V3ToastHost(
        autoDismiss: false,
        child: home,
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
    V3SelectedLoanPlanStrategyNotifier.resetTestState();
  });

  group('1. Did you pay ₹25,201? sheet (486:21167) & accessibility', () {
    testWidgets(
        'renders exact Figma 486:21167 copy, LAST 6 EMIS ticks + dashed OCT, green progress line, tap targets >= 48dp, contrast & 200% text scale',
        (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        final fixture = V3CommitmentFixtures.missedPayment();
        final weddingLoan =
            fixture.subscriptions.firstWhere((s) => s.id == 'e1');

        final computed = computeDidYouPaySheetData(
          subscription: weddingLoan,
          payments: fixture.payments,
          now: fixture.now,
        );
        expect(computed.formattedAmount, '₹25,201');
        expect(computed.subtitle, 'Wedding loan · was due Sun 25 Oct');
        expect(computed.stripHeaderCaps, 'LAST 6 EMIS');
        expect(computed.progressLine, '14 of 48 paid. This one makes it 15.');
        expect(
          computed.monthSlots.map((m) => m.monthCaps).toList(),
          equals(<String>['MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT']),
        );
        expect(
          computed.monthSlots.take(5).every(
                (m) => m.state == V3DidYouPayMonthState.paid,
              ),
          isTrue,
        );
        expect(
          computed.monthSlots.last.state,
          equals(V3DidYouPayMonthState.target),
        );

        await loadV3GoldenAssets(tester);
        tester.view
          ..physicalSize = const Size(393, 852) * 2
          ..devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);

        await withClock(Clock.fixed(fixture.now), () async {
          await tester.pumpWidget(
            _buildTestApp(
              overrides: fixture.providerOverrides(),
              home: Scaffold(
                backgroundColor: V3Colors.bg,
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: V3DidYouPaySheet(subscription: weddingLoan),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.text('Did you pay ₹25,201?', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.text('Wedding loan · was due Sun 25 Oct', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.text('LAST 6 EMIS', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.text(
              '14 of 48 paid. This one makes it 15.',
              findRichText: true,
            ),
            findsOneWidget,
          );
          expect(find.text('Yes, I paid it'), findsOneWidget);
          expect(find.text('Not yet'), findsOneWidget);
          expect(
            find.text('Not yet keeps it on top and reminds you tonight.'),
            findsOneWidget,
          );
          expect(find.text('Paid a different amount'), findsOneWidget);

          for (final key in <Key>[
            V3DidYouPaySheet.yesButtonKey,
            V3DidYouPaySheet.notYetButtonKey,
            V3DidYouPaySheet.differentAmountLinkKey,
          ]) {
            final sz = tester.getSize(find.byKey(key));
            expect(sz.width, greaterThanOrEqualTo(48.0), reason: '$key width');
            expect(
              sz.height,
              greaterThanOrEqualTo(48.0),
              reason: '$key height',
            );
          }

          await expectLater(tester, meetsGuideline(textContrastGuideline));

          // Re-render at 200% text scale: zero overflow, strip wraps cleanly.
          await tester.pumpWidget(
            _buildTestApp(
              overrides: fixture.providerOverrides(),
              textScale: 2.0,
              home: Scaffold(
                backgroundColor: V3Colors.bg,
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: V3DidYouPaySheet(subscription: weddingLoan),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byKey(V3DidYouPaySheet.yesButtonKey), findsOneWidget);
        });
      } finally {
        semanticsHandle.dispose();
      }
    });
  });

  group('2. Every mark-paid path marks once, Undo reverses everything, Not yet schedules once, and Different amount', () {
    testWidgets(
        'Home missed card, Loans missed card, Loan page (card + Missed row), Not yet once-gating, and Paid a different amount',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final seed = V3CommitmentFixtures.missedPayment();
      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
      await _seedDatabase(db, keyStore, crypto, seed);

      final sink = _RecordingNotificationSink();
      final notifService = NotificationService(
        appDatabase: db,
        notificationSink: sink,
        getCurrencySymbol: () => '₹',
      );
      addTearDown(notifService.dispose);

      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 1600) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      try {
        await withClock(Clock.fixed(seed.now), () async {
          final overrides = _liveDbOverrides(
            db: db,
            keyStore: keyStore,
            crypto: crypto,
            notifService: notifService,
            seed: seed,
          );

          // --- A. HOME MISSED CARD -> "Not yet" schedules strictly ONCE ---
          await tester.pumpWidget(
            _buildTestApp(
              overrides: overrides,
              home: const V3Home(),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(V3MissedStack.topCardKey), findsOneWidget);
          expect(
            find.text('Missed ₹25,201 for Wedding loan', findRichText: true),
            findsOneWidget,
          );

          await tester.tap(find.byKey(V3MissedStack.primaryButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);

          // Tap "Not yet" -> keeps card on top & schedules tonight reminder once
          await tester.tap(find.byKey(V3DidYouPaySheet.notYetButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DidYouPaySheet.sheetKey), findsNothing);
          expect(find.byKey(V3MissedStack.topCardKey), findsOneWidget);
          expect(sink.scheduled, hasLength(1));
          expect(
            sink.scheduled.single.scheduledAt,
            equals(DateTime(2026, 10, 26, kMissedPaymentTonightReminderHour)),
          );
          expect(
            find.text(composeMissedPaymentTonightToastMessage()),
            findsOneWidget,
          );

          // Re-open and tap "Not yet" a second time + tap "Remind me tonight" on card -> still scheduled ONCE!
          await tester.tap(find.byKey(V3MissedStack.primaryButtonKey));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3DidYouPaySheet.notYetButtonKey));
          await tester.pumpAndSettle();
          await tester
              .tap(find.byKey(V3MissedStack.secondaryButtonKey));
          await tester.pumpAndSettle();
          expect(sink.scheduled, hasLength(1));

          // --- B. HOME MISSED CARD -> "Yes, I paid it" (rapid double-tap marks strictly once) + Undo ---
          await tester.tap(find.byKey(V3MissedStack.primaryButtonKey));
          await tester.pumpAndSettle();
          final yesFinder = find.byKey(V3DidYouPaySheet.yesButtonKey);
          await tester.tap(yesFinder);
          await tester.tap(yesFinder, warnIfMissed: false);
          await tester.pumpAndSettle();

          // V3.12k: the EMI's card clears; the seed's missed savings stay.
          expect(
            find.text('Missed ₹25,201 for Wedding loan', findRichText: true),
            findsNothing,
          );
          expect(find.textContaining('Saved.'), findsOneWidget);
          final e1PayAfterHome = await db.getCommitmentPayments('e1');
          expect(
            e1PayAfterHome.where((p) => p.dueOn == '2026-10-25'),
            hasLength(1),
          );
          final e1SubAfterHome = await db.getSubscriptionById('e1');
          expect(e1SubAfterHome!.paidInstallments, 15);

          // Verify counts across Money, Loans, and LoanPage all reflect 15 paid:
          final container =
              ProviderScope.containerOf(tester.element(find.byType(V3Home)));
          expect(
            container.read(v3LoansOverviewProvider).leftToPay,
            equals(2322824.0 - 25201.0),
          );
          expect(
            container.read(v3HomeMissedPaymentProvider),
            isNull,
          );

          // Undo from Home toast -> reverses payment record, paid list, and counts everywhere!
          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();

          expect(find.byKey(V3MissedStack.topCardKey), findsOneWidget);
          expect(
            container
                .read(v3HomeMissedStackProvider)
                .where((i) => i.kind == V3MissedStackKind.emi)
                .map((i) => i.subscription!.id),
            <String>['e1'],
          );
          final e1PayAfterUndo = await db.getCommitmentPayments('e1');
          expect(
            e1PayAfterUndo.where((p) => p.dueOn == '2026-10-25'),
            isEmpty,
          );
          expect((await db.getSubscriptionById('e1'))!.paidInstallments, 14);
          expect(
            container.read(v3LoansOverviewProvider).leftToPay,
            equals(2322824.0),
          );

          // --- C. LOAN DETAIL PAGE: tap "Missed" row in Paid history & "Paid a different amount" ---
          await tester.pumpWidget(
            _buildTestApp(
              overrides: overrides,
              home: const V3LoanPage(subscriptionId: 'e1'),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(V3LoanPage.missedCardKey), findsOneWidget);
          expect(find.text('14 OF 48 PAID', findRichText: true), findsOneWidget);

          // Tap the burnt "Missed" row (`2026-10-25`) inside the Paid history list:
          await tester.tap(find.byKey(V3LoanPage.historyRowKey('2026-10-25')));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);

          // Tap "Paid a different amount" -> enter 26000 -> tap scrim -> verify "Discard this?" -> Keep editing
          await tester
              .tap(find.byKey(V3DidYouPaySheet.differentAmountLinkKey));
          await tester.pumpAndSettle();
          expect(
            find.byKey(V3DidYouPaySheet.differentAmountInputKey),
            findsOneWidget,
          );
          await tester.enterText(
            find.byKey(V3DidYouPaySheet.differentAmountInputKey),
            '26000',
          );
          await tester.pumpAndSettle();

          await tester.tapAt(const Offset(20, 20));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DiscardConfirmSheet.sheetKey), findsOneWidget);
          await tester.tap(find.byKey(V3DiscardConfirmSheet.keepButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);

          // Confirm "Yes, I paid it" with custom ₹26,000:
          await tester.tap(find.byKey(V3DidYouPaySheet.yesButtonKey));
          await tester.pumpAndSettle();

          // Payment record stores ₹26,000, while loan's EMI schedule stays ₹25,201 / 48 / 2025-08 / day 25!
          final customPayment =
              await db.getCommitmentPaymentByDueOn('e1', '2026-10-25');
          expect(customPayment, isNotNull);
          expect(customPayment!.amount, 26000.0);
          expect(customPayment.state, CommitmentPaymentState.paid.wireValue);

          final loanAfterCustom = await db.getSubscriptionById('e1');
          expect(loanAfterCustom!.amount, 25201.0);
          expect(loanAfterCustom.totalInstallments, 48);
          expect(loanAfterCustom.paidInstallments, 15);
          expect(loanAfterCustom.firstEmiMonth, '2025-08');
          expect(loanAfterCustom.dueDay, 25);
          expect(find.text('15 OF 48 PAID', findRichText: true), findsOneWidget);

          // Undo reverses custom payment record and restores 14 OF 48 PAID:
          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();
          expect(
            await db.getCommitmentPaymentByDueOn('e1', '2026-10-25'),
            isNull,
          );
          expect((await db.getSubscriptionById('e1'))!.paidInstallments, 14);
          expect(find.text('14 OF 48 PAID', findRichText: true), findsOneWidget);
        });
      } finally {
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      }
    });
  });

  group('3. Missed by-you bills on Home & Bills + Multi-missed + Auto marking on open', () {
    testWidgets(
        'missed by-you bill shows on Home and Bills, marks once via sheet + Undo reverses Paid list & counts; multi-missed shows oldest + count',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final base = V3CommitmentFixtures.missedPayment();
      // Add a missed by-you Car insurance bill due Tue 20 Oct (older than Wedding loan due Sun 25 Oct)
      // plus a partner-only missed bill (whoPays: ancy) and an auto bill (markedHow: auto) to prove exclusion.
      final carInsurance = LocalSubscription(
        id: 'b_car_ins',
        homeId: base.home.id,
        name: 'Car insurance',
        amount: 3600.0,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 10, 20),
        category: 'Insurance',
        isActive: true,
        isPrivate: false,
        kind: CommitmentKind.bill.wireValue,
        dueDay: 20,
        markedHow: CommitmentMarkedHow.manual.wireValue,
        whoPays: CommitmentWhoPays.you.wireValue,
        remindDaysBefore: 1,
        createdBy: base.authUser.id,
        createdAt: DateTime(2026, 1, 5),
      );
      final partnerMissedBill = LocalSubscription(
        id: 'b_ancy_missed',
        homeId: base.home.id,
        name: 'Studio subscription',
        amount: 999.0,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 10, 15),
        category: 'Work',
        isActive: true,
        isPrivate: false,
        kind: CommitmentKind.subscription.wireValue,
        dueDay: 15,
        markedHow: CommitmentMarkedHow.manual.wireValue,
        whoPays: CommitmentWhoPays.ancy.wireValue,
        remindDaysBefore: 1,
        createdBy: base.authUser.id,
        createdAt: DateTime(2026, 1, 5),
      );
      final autoBillPastDay = LocalSubscription(
        id: 'b_auto_wifi',
        homeId: base.home.id,
        name: 'Auto broadband',
        amount: 1499.0,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 10, 12),
        category: 'Internet & phone',
        isActive: true,
        isPrivate: false,
        kind: CommitmentKind.bill.wireValue,
        dueDay: 12,
        markedHow: CommitmentMarkedHow.auto.wireValue,
        whoPays: CommitmentWhoPays.you.wireValue,
        createdBy: base.authUser.id,
        createdAt: DateTime(2026, 1, 5),
      );

      final seed = V3CommitmentFixture(
        scenario: base.scenario,
        now: base.now, // Mon 26 Oct 2026
        activeMonth: base.activeMonth,
        home: base.home,
        authUser: base.authUser,
        viewerProfile: base.viewerProfile,
        partnerProfile: base.partnerProfile,
        hasPartner: base.hasPartner,
        viewerAvatar: base.viewerAvatar,
        partnerAvatar: base.partnerAvatar,
        budgetRows: base.budgetRows,
        expenses: base.expenses,
        subscriptions: <LocalSubscription>[
          ...base.subscriptions,
          carInsurance,
          partnerMissedBill,
          autoBillPastDay,
        ],
        payments: base.payments,
        incomes: base.incomes,
        incomeAmounts: base.incomeAmounts,
        incomeReceipts: base.incomeReceipts,
      );

      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
      await _seedDatabase(db, keyStore, crypto, seed);

      final sink = _RecordingNotificationSink();
      final notifService = NotificationService(
        appDatabase: db,
        notificationSink: sink,
        getCurrencySymbol: () => '₹',
      );
      addTearDown(notifService.dispose);

      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 1600) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      try {
        await withClock(Clock.fixed(seed.now), () async {
          final overrides = _liveDbOverrides(
            db: db,
            keyStore: keyStore,
            crypto: crypto,
            notifService: notifService,
            seed: seed,
          );

          // 1. On Home: a stack of the two missed by-you items (`Wedding loan`, then `Car insurance`)
          // (`Wedding loan`, 25 Oct); excludes `Studio subscription` (`ancy`) and `Auto broadband` (`auto`)!
          await tester.pumpWidget(
            _buildTestApp(
              overrides: overrides,
              home: const V3Home(),
            ),
          );
          await tester.pumpAndSettle();

          // V3.12k: a stack, the EMI on top, Car insurance under it.
          expect(
            find.text('Missed ₹25,201 for Wedding loan', findRichText: true),
            findsOneWidget,
          );
          expect(find.byKey(V3MissedStack.peek1Key), findsOneWidget);
          // Bills come last in the stack (after the seed's missed savings).
          final carInsurance =
              find.text('Missed ₹3,600 for Car insurance', findRichText: true);
          for (var k = 0; k < 8 && carInsurance.evaluate().isEmpty; k++) {
            await tester.tap(find.byKey(V3MissedStack.peekHitKey));
            await tester.pumpAndSettle();
          }
          expect(
            find.text('Missed ₹3,600 for Car insurance', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.text(
              'Due Tue 20 Oct. Pay it, then mark it paid.',
              findRichText: true,
            ),
            findsOneWidget,
          );

          // 2. On Bills page: shows `"Missed ₹3,600 for Car insurance"` (1 missed bill, excludes loan & partner & auto):
          await tester.pumpWidget(
            _buildTestApp(
              overrides: overrides,
              home: const V3BillsPage(),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(V3BillsPage.missedBillSlotKey), findsOneWidget);
          expect(
            find.text('Missed ₹3,600 for Car insurance', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.text(
              'Due Tue 20 Oct. Pay it today, then mark it paid.',
              findRichText: true,
            ),
            findsOneWidget,
          );

          final container = ProviderScope.containerOf(
            tester.element(find.byType(V3BillsPage)),
          );
          final leftBefore =
              container.read(v3CurrentBillsPageOverviewProvider).leftThisMonth;

          // Mark Car insurance paid via V3DidYouPaySheet on Bills page:
          await tester.tap(find.byKey(V3MissedPaymentCard.markPaidButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);
          expect(
            find.text('Did you pay ₹3,600?', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.text('Car insurance · was due Tue 20 Oct', findRichText: true),
            findsOneWidget,
          );
          // Non-loan bill omits loan-only "LAST 6 EMIS" strip:
          expect(find.byKey(V3DidYouPaySheet.last6HeaderKey), findsNothing);

          await tester.tap(find.byKey(V3DidYouPaySheet.yesButtonKey));
          await tester.pumpAndSettle();

          expect(find.byKey(V3BillsPage.missedBillSlotKey), findsNothing);
          expect(find.textContaining('Saved.'), findsOneWidget);
          expect(
            container.read(v3CurrentBillsPageOverviewProvider).leftThisMonth,
            equals(leftBefore - 3600.0),
          );
          expect(
            container
                .read(v3CurrentBillsPageOverviewProvider)
                .paidGroups
                .expand((g) => g.items)
                .any((r) => r.subscription.id == 'b_car_ins'),
            isTrue,
          );

          // Undo reverses record, Paid list, and Bills left count:
          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();
          expect(find.byKey(V3BillsPage.missedBillSlotKey), findsOneWidget);
          expect(
            container.read(v3CurrentBillsPageOverviewProvider).leftThisMonth,
            equals(leftBefore),
          );
          expect(
            await db.getCommitmentPaymentByDueOn('b_car_ins', '2026-10-20'),
            isNull,
          );
        });
      } finally {
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      }
    });

    testWidgets(
        'auto items never show as missed and are marked on V3Shell open with one toast ("Marked 2 as paid · Undo") the first time per day',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final base = V3CommitmentFixtures.dayOne();
      final openNow = DateTime(2026, 10, 21, 9, 30);

      final autoBill = LocalSubscription(
        id: 'auto_elec',
        homeId: base.home.id,
        name: 'Electricity',
        amount: 2180.0,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 10, 18),
        category: 'Electricity & gas',
        isActive: true,
        isPrivate: false,
        kind: CommitmentKind.bill.wireValue,
        dueDay: 18,
        markedHow: CommitmentMarkedHow.auto.wireValue,
        whoPays: CommitmentWhoPays.both.wireValue,
        createdBy: base.authUser.id,
        createdAt: DateTime(2026, 1, 1),
      );
      final autoLoan = LocalSubscription(
        id: 'auto_car_loan',
        homeId: base.home.id,
        name: 'Car loan',
        amount: 18400.0,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 10, 15),
        category: 'EMI',
        isActive: true,
        isPrivate: false,
        kind: CommitmentKind.loan.wireValue,
        loanType: CommitmentLoanType.bank.wireValue,
        dueDay: 15,
        totalInstallments: 36,
        paidInstallments: 10,
        firstEmiMonth: '2025-12',
        markedHow: CommitmentMarkedHow.auto.wireValue,
        whoPays: CommitmentWhoPays.you.wireValue,
        createdBy: base.authUser.id,
        createdAt: DateTime(2026, 1, 1),
      );

      final seed = V3CommitmentFixture(
        scenario: base.scenario,
        now: openNow,
        activeMonth: '2026-10',
        home: base.home.copyWith(createdAt: DateTime(2026, 10, 1)),
        authUser: base.authUser,
        viewerProfile: base.viewerProfile,
        partnerProfile: base.partnerProfile,
        hasPartner: base.hasPartner,
        viewerAvatar: base.viewerAvatar,
        partnerAvatar: base.partnerAvatar,
        budgetRows: base.budgetRows,
        expenses: base.expenses,
        subscriptions: <LocalSubscription>[autoBill, autoLoan],
        payments: const <LocalCommitmentPayment>[],
        incomes: base.incomes,
        incomeAmounts: base.incomeAmounts,
        incomeReceipts: base.incomeReceipts,
      );

      // Before open: neither auto item shows as missed on Home headline or missed card!
      final signalsBeforeOpen = HomeSignals.fromRecords(
        now: openNow,
        subscriptions: seed.subscriptions,
      );
      expect(signalsBeforeOpen.slippedEmiCount, 0);
      expect(signalsBeforeOpen.slippedPaymentCount, 0);
      expect(
        computeV3MissedPaymentCardData(
          subscriptions: seed.subscriptions,
          now: openNow,
        ),
        isNull,
      );

      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
      await _seedDatabase(db, keyStore, crypto, seed);

      final sink = _RecordingNotificationSink();
      final notifService = NotificationService(
        appDatabase: db,
        notificationSink: sink,
        getCurrencySymbol: () => '₹',
      );
      addTearDown(notifService.dispose);

      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 900) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      try {
        await withClock(Clock.fixed(openNow), () async {
          final overrides = _liveDbOverrides(
            db: db,
            keyStore: keyStore,
            crypto: crypto,
            notifService: notifService,
            seed: seed,
            nowOverride: openNow,
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: overrides,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildV3GoldenTheme(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    disableAnimations: true,
                  ),
                  child: child!,
                ),
                home: V3Shell(
                  selected: V3NavPlace.home,
                  onSelect: (_) {},
                  onAdd: () {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // 1. Both due auto items were backdated paid & single toast "Marked 2 as paid · Undo" shown:
          expect(find.text('Marked 2 as paid'), findsOneWidget);
          expect(find.text('Undo'), findsOneWidget);
          expect(find.byKey(V3MissedStack.topCardKey), findsNothing);

          final elecPaid =
              await db.getCommitmentPaymentByDueOn('auto_elec', '2026-10-18');
          final carPaid = await db.getCommitmentPaymentByDueOn(
            'auto_car_loan',
            '2026-10-15',
          );
          expect(elecPaid?.paidOn, '2026-10-18');
          expect(elecPaid?.source, CommitmentPaymentSource.auto.wireValue);
          expect(carPaid?.paidOn, '2026-10-15');
          expect((await db.getSubscriptionById('auto_car_loan'))!.paidInstallments, 11);

          // 2. Tap Undo -> reverses both auto-marked payments WITHOUT immediately re-marking them!
          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();

          expect(
            await db.getCommitmentPaymentByDueOn('auto_elec', '2026-10-18'),
            isNull,
          );
          expect(
            await db.getCommitmentPaymentByDueOn('auto_car_loan', '2026-10-15'),
            isNull,
          );
          expect(
            (await db.getSubscriptionById('auto_car_loan'))!.paidInstallments,
            10,
          );

          // 3. Second open on the same day with a newly due auto subscription -> marks silently, NO second toast!
          await db.into(db.localSubscriptions).insert(
                LocalSubscription(
                  id: 'auto_netflix',
                  homeId: base.home.id,
                  name: 'Netflix',
                  amount: 649.0,
                  currency: 'INR',
                  billingCycle: 'monthly',
                  nextBillingDate: DateTime(2026, 10, 21),
                  category: 'Streaming',
                  isActive: true,
                  isPrivate: false,
                  kind: CommitmentKind.subscription.wireValue,
                  dueDay: 21,
                  markedHow: CommitmentMarkedHow.auto.wireValue,
                  whoPays: CommitmentWhoPays.both.wireValue,
                  createdBy: base.authUser.id,
                  createdAt: DateTime(2026, 1, 1),
                ),
              );
          await tester.pumpAndSettle();

          expect(
            await db.getCommitmentPaymentByDueOn('auto_netflix', '2026-10-21'),
            isNotNull,
          );
          expect(find.text('Marked 1 as paid'), findsNothing);
        });
      } finally {
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      }
    });
  });

  group('4. Reminders copy, per-payer gating, Remind me days before & Settings gating', () {
    test(
        'notification_copy.dart: calm wording, Indian grouping, no "overdue", no long dashes, and 7 PM actions',
        () {
      // Advance reminder (1 day before -> tomorrow):
      final carInsTomorrow = composeCommitmentAdvanceReminder(
        name: 'Car insurance',
        amount: 3600,
        daysBefore: 1,
        homeName: 'Our Cove',
        homeId: 'home_1',
        subscriptionId: 'sub_car',
        dueOn: '2026-10-25',
      );
      expect(carInsTomorrow, isNotNull);
      expect(carInsTomorrow!.body, 'Car insurance is due tomorrow · ₹3,600');
      expect(carInsTomorrow.groupKey, NotificationModule.subscriptions);
      expect(carInsTomorrow.actions, isEmpty);

      // Advance reminder (3 days before & Indian lakh formatting):
      final emiIn3Days = composeCommitmentAdvanceReminder(
        name: 'Home loan',
        amount: 125201,
        daysBefore: 3,
        subscriptionId: 'sub_hl',
        dueOn: '2026-10-28',
      );
      expect(emiIn3Days!.body, 'Home loan is due in 3 days · ₹1,25,201');

      // On the day (`daysBefore == 0`) -> no advance reminder:
      expect(
        composeCommitmentAdvanceReminder(
          name: 'Rent',
          amount: 28000,
          daysBefore: 0,
        ),
        isNull,
      );

      // Due day at 7 PM (`"Did you pay the rent?"` + Mark it paid & Remind me tonight actions):
      final rentDueEvening = composeCommitmentDueTodayEveningReminder(
        name: 'Rent',
        homeId: 'home_1',
        subscriptionId: 'sub_rent',
        dueOn: '2026-10-05',
      );
      expect(rentDueEvening.body, 'Did you pay the rent?');
      expect(
        rentDueEvening.actions,
        equals(const <CoveNotificationAction>[
          CoveNotificationAction.markItPaid,
          CoveNotificationAction.remindMeTonight,
        ]),
      );

      final weddingDueEvening = composeCommitmentDueTodayEveningReminder(
        name: 'Wedding loan',
        subscriptionId: 'sub_wed',
        dueOn: '2026-10-25',
      );
      expect(weddingDueEvening.body, 'Did you pay Wedding loan?');

      // Calm voice check across all reminder copies:
      for (final c in <NotificationCopy>[
        carInsTomorrow,
        emiIn3Days,
        rentDueEvening,
        weddingDueEvening,
      ]) {
        final combined = '${c.title} ${c.body}'.toLowerCase();
        expect(combined.contains('overdue'), isFalse);
        expect(combined.contains('late'), isFalse);
        expect(c.body.contains('—'), isFalse);
        expect(c.body.contains('–'), isFalse);
      }
    });

    test(
        'per-payer gating (you / ancy / both), remindDaysBefore (0, 1, 3), auto exclusion, and Reminders settings turn-off',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const homeId = 'home_rem';
      await db.into(db.localHomes).insert(
            LocalHome(
              id: homeId,
              name: 'Our Cove',
              createdAt: DateTime(2026, 1, 1),
              createdBy: 'u_you',
              currency: 'INR',
            ),
          );

      final now = DateTime(2026, 10, 24, 8, 0); // Sat 24 Oct 08:00 AM

      LocalSubscription makeSub({
        required String id,
        required String name,
        required double amount,
        required int dueDay,
        required DateTime nextDue,
        required CommitmentWhoPays whoPays,
        CommitmentKind kind = CommitmentKind.bill,
        CommitmentMarkedHow markedHow = CommitmentMarkedHow.manual,
        int? remindDaysBefore = 1,
      }) {
        return LocalSubscription(
          id: id,
          homeId: homeId,
          name: name,
          amount: amount,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: nextDue,
          category: kind == CommitmentKind.loan ? 'EMI' : 'Utilities',
          isActive: true,
          isPrivate: false,
          kind: kind.wireValue,
          dueDay: dueDay,
          totalInstallments: kind == CommitmentKind.loan ? 24 : null,
          paidInstallments: kind == CommitmentKind.loan ? 4 : null,
          firstEmiMonth: kind == CommitmentKind.loan ? '2026-06' : null,
          markedHow: markedHow.wireValue,
          whoPays: whoPays.wireValue,
          remindDaysBefore: remindDaysBefore,
          createdBy: 'u_you',
          createdAt: DateTime(2026, 1, 1),
        );
      }

      final subYouTomorrow = makeSub(
        id: 's_you',
        name: 'Car insurance',
        amount: 3600,
        dueDay: 25,
        nextDue: DateTime(2026, 10, 25),
        whoPays: CommitmentWhoPays.you,
        remindDaysBefore: 1,
      );
      final subAncyTomorrow = makeSub(
        id: 's_ancy',
        name: 'Phone plan',
        amount: 799,
        dueDay: 25,
        nextDue: DateTime(2026, 10, 25),
        whoPays: CommitmentWhoPays.ancy,
        remindDaysBefore: 1,
      );
      final subSharedDueToday = makeSub(
        id: 's_both',
        name: 'Rent',
        amount: 28000,
        dueDay: 24,
        nextDue: DateTime(2026, 10, 24),
        whoPays: CommitmentWhoPays.both,
        remindDaysBefore: 0, // On the day only (7 PM)
      );
      final subCustom3Days = makeSub(
        id: 's_3days',
        name: 'Wedding loan',
        amount: 25201,
        dueDay: 27,
        nextDue: DateTime(2026, 10, 27),
        whoPays: CommitmentWhoPays.you,
        kind: CommitmentKind.loan,
        remindDaysBefore: 3, // 27 Oct - 3 days = 24 Oct @ 09:00!
      );
      final subAuto = makeSub(
        id: 's_auto',
        name: 'Electricity',
        amount: 2180,
        dueDay: 25,
        nextDue: DateTime(2026, 10, 25),
        whoPays: CommitmentWhoPays.you,
        markedHow: CommitmentMarkedHow.auto,
      );

      final allSubs = <LocalSubscription>[
        subYouTomorrow,
        subAncyTomorrow,
        subSharedDueToday,
        subCustom3Days,
        subAuto,
      ];
      for (final s in allSubs) {
        await db.into(db.localSubscriptions).insert(s);
      }

      // 1. Viewer = YOU: gets `s_you`, `s_both`, `s_3days`; NEVER `s_ancy` or `s_auto`!
      final youPlans = evaluateCommitmentRemindersForViewer(
        subscriptions: allSubs,
        now: now,
        viewerRole: CommitmentWhoPays.you,
        onlyFutureFromNow: true,
        homeCreatorId: 'u_you',
      );
      final youSubIds = youPlans.map((p) => p.subscription.id).toSet();
      expect(youSubIds, equals(<String>{'s_you', 's_both', 's_3days'}));
      expect(youSubIds.contains('s_ancy'), isFalse);
      expect(youSubIds.contains('s_auto'), isFalse);

      // Verify exact scheduled times & copy:
      final carAdvance = youPlans.firstWhere(
        (p) =>
            p.subscription.id == 's_you' &&
            p.reminderKind == CommitmentReminderKind.advance,
      );
      expect(carAdvance.scheduledAt, DateTime(2026, 10, 24, 9, 0));
      expect(carAdvance.copy.body, 'Car insurance is due tomorrow · ₹3,600');

      final wedAdvance = youPlans.firstWhere(
        (p) =>
            p.subscription.id == 's_3days' &&
            p.reminderKind == CommitmentReminderKind.advance,
      );
      expect(wedAdvance.scheduledAt, DateTime(2026, 10, 24, 9, 0));
      expect(wedAdvance.copy.body, 'Wedding loan is due in 3 days · ₹25,201');

      final rentEvening = youPlans.singleWhere(
        (p) => p.subscription.id == 's_both',
      );
      expect(rentEvening.reminderKind, CommitmentReminderKind.dueTodayEvening);
      expect(rentEvening.scheduledAt, DateTime(2026, 10, 24, 19, 0));
      expect(rentEvening.copy.body, 'Did you pay the rent?');
      expect(rentEvening.copy.actions, hasLength(2));

      // 2. Viewer = ANCY: gets `s_ancy` and `s_both`; NEVER `s_you`, `s_3days`, or `s_auto`!
      final ancyPlans = evaluateCommitmentRemindersForViewer(
        subscriptions: allSubs,
        now: now,
        viewerRole: CommitmentWhoPays.ancy,
        onlyFutureFromNow: true,
        homeCreatorId: 'u_you',
      );
      expect(
        ancyPlans.map((p) => p.subscription.id).toSet(),
        equals(<String>{'s_ancy', 's_both'}),
      );

      // 3. Pipeline & Settings gating via NotificationService:
      final sink = _RecordingNotificationSink();
      final service = NotificationService(
        appDatabase: db,
        notificationSink: sink,
        getCurrencySymbol: () => '₹',
      );
      addTearDown(service.dispose);

      final scheduled = await service.syncCommitmentReminders(
        subscriptions: allSubs,
        viewerRole: CommitmentWhoPays.you,
        now: now,
        homeCreatorId: 'u_you',
        homeId: homeId,
      );
      expect(scheduled, hasLength(youPlans.length));
      //Calm non-red accent colour:
      for (final r in scheduled) {
        expect(r.color, CoveTokens.light.accentFill);
      }

      // Turning off Check-in Reminders in RemindersScreen cancels all scheduled commitment reminders!
      await db.into(db.localCheckinReminders).insert(
            LocalCheckinRemindersCompanion.insert(
              id: 'rem_1',
              homeId: homeId,
              hour: 20,
              minute: 30,
              message: 'Evening check-in',
              isEnabled: const Value(false),
              createdAt: DateTime(2026, 1, 1),
            ),
          );
      final afterCheckinDisabled = await service.syncCommitmentReminders(
        subscriptions: allSubs,
        viewerRole: CommitmentWhoPays.you,
        now: now,
        homeCreatorId: 'u_you',
        homeId: homeId,
      );
      expect(afterCheckinDisabled, isEmpty);
      expect(sink.cancelled.length, greaterThanOrEqualTo(youPlans.length));

      // Also verify muteSubscriptions blocks scheduleMissedPaymentTonightReminder:
      await db.delete(db.localCheckinReminders).go();
      await service.savePreferences(
        const NotificationPreferences(muteSubscriptions: true),
      );
      final mutedTonight = await service.scheduleMissedPaymentTonightReminder(
        subscriptionId: 's_you',
        name: 'Car insurance',
        amount: 3600,
        homeId: homeId,
        now: now,
      );
      expect(mutedTonight, isNull);
    });
  });

  group('5. v2 legacy screens & mark-paid flow with v3ShellProvider OFF', () {
    testWidgets(
        'with v3ShellProvider false, SubscriptionsScreen, EmiTrackerScreen, and SubscriptionController.renewOrPaySubscription work untouched',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final seed = V3CommitmentFixtures.missedPayment();
      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
      await _seedDatabase(db, keyStore, crypto, seed);

      final sink = _RecordingNotificationSink();
      final notifService = NotificationService(
        appDatabase: db,
        notificationSink: sink,
        getCurrencySymbol: () => '₹',
      );
      addTearDown(notifService.dispose);

      try {
        await withClock(Clock.fixed(seed.now), () async {
          final overrides = _liveDbOverrides(
            db: db,
            keyStore: keyStore,
            crypto: crypto,
            notifService: notifService,
            seed: seed,
            v3Enabled: false,
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: overrides,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildV3GoldenTheme(),
                home: const SubscriptionsScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(SubscriptionsScreen), findsOneWidget);
          expect(find.byType(V3BillsPage), findsNothing);

          final container = ProviderScope.containerOf(
            tester.element(find.byType(SubscriptionsScreen)),
          );
          expect(container.read(v3ShellProvider), isFalse);

          // v2 mark-paid delegates to CommitmentsController & undo restores:
          final subCtrl = container.read(subscriptionControllerProvider);
          await subCtrl.renewOrPaySubscription('e1', isPrivate: false);
          expect((await db.getSubscriptionById('e1'))!.paidInstallments, 15);
          await subCtrl.undoLastRenewOrPay('e1');
          expect((await db.getSubscriptionById('e1'))!.paidInstallments, 14);

          await tester.pumpWidget(
            ProviderScope(
              overrides: overrides,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildV3GoldenTheme(),
                home: const EmiTrackerScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(EmiTrackerScreen), findsOneWidget);
          expect(find.byType(V3LoansPage), findsNothing);
        });
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      }
    });
  });
}
