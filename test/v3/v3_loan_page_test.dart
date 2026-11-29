import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/add/v3_add.dart' show V3DiscardConfirmSheet;
import 'package:cove/v3/bills/v3_bill_pickers.dart'
    show V3BillRemindMeSheet, V3BillWhoPaysSheet;
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show DebugSemanticsDumpOrder, RenderParagraph, SemanticsAction, SemanticsNode;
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

Future<void> _pumpLoanPage(
  WidgetTester tester, {
  required V3CommitmentFixture fixture,
  required String subscriptionId,
  Size size = const Size(393, 1800),
  double textScale = 1.0,
  bool boldText = false,
  Widget? home,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  await withClock(Clock.fixed(fixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: fixture.providerOverrides(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(textScale),
                boldText: boldText,
                disableAnimations: true,
              ),
              child: child!,
            );
          },
          home: home ?? V3LoanPage(subscriptionId: subscriptionId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

List<Override> _liveDbOverrides({
  required AppDatabase db,
  required _InMemoryHomeKeyStore keyStore,
  required SodiumCryptoService crypto,
  required NotificationService notifService,
  required V3CommitmentFixture seed,
}) {
  return <Override>[
    appDatabaseProvider.overrideWithValue(db),
    homeKeyStoreProvider.overrideWithValue(keyStore),
    sodiumCryptoServiceProvider.overrideWithValue(crypto),
    notificationServiceProvider.overrideWithValue(notifService),
    homeClockNowProvider.overrideWithValue(seed.now),
    homeTimeZoneOffsetProvider.overrideWithValue(null),
    v3ShellProvider.overrideWith(() => _FixedShellFlag(true)),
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
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    listControllerProvider.overrideWithValue(_NoopListController()),
  ];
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
}

List<SemanticsNode> _collectTraversalLeaves(SemanticsNode root) {
  final out = <SemanticsNode>[];
  void walk(SemanticsNode node) {
    final children =
        node.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder);
    if (children.isEmpty) {
      out.add(node);
      return;
    }
    for (final c in children) {
      walk(c);
    }
  }

  walk(root);
  return out;
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3LoanCelebrationPresenter.resetTestState();
    V3SeenLoanClosedIdsNotifier.resetTestState();
    V3SeenLoanFreeKeysNotifier.resetTestState();
  });

  group('V3LoanPage — Three payment styles & Phase 5 omissions (#1, #2, #4)', () {
    testWidgets(
        'Style 1: Bank auto-debit (486:19272 Car loan) renders exact header, hero, tick-bar, Next EMI, Paid, and Details without Phase 5 account text',
        (tester) async {
      final fixture = V3CommitmentFixtures.carLoanAutoDebit();
      await _pumpLoanPage(
        tester,
        fixture: fixture,
        subscriptionId: 'e_car',
      );

      expect(find.byKey(V3LoanPage.backButtonKey), findsOneWidget);
      expect(find.byKey(V3LoanPage.editButtonKey), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Car loan', findRichText: true), findsOneWidget);
      expect(find.text('SBI · Car', findRichText: true), findsOneWidget);

      expect(find.text('EVERY MONTH'), findsOneWidget);
      expect(find.text('15 OF 60 PAID', findRichText: true), findsOneWidget);
      final heroAmt =
          tester.widget<CoveAmount>(find.byKey(V3LoanPage.heroAmountKey));
      expect(heroAmt.amount, 18465);
      expect(heroAmt.compact, isFalse);
      expect(
        find.text(
          'On the 10th. Cove marks it paid that day.',
          findRichText: true,
        ),
        findsOneWidget,
      );

      final tickBar =
          tester.widget<V3LoanEmiTickBar>(find.byKey(V3LoanPage.tickBarKey));
      expect(tickBar.totalCount, 60);
      expect(tickBar.paidCount, 15);
      expect(tickBar.missedCount, 0);
      expect(find.text('AUG 2025'), findsOneWidget);
      expect(find.text('JUL 2030'), findsOneWidget);
      expect(find.text('LEFT TO PAY'), findsOneWidget);
      expect(find.text('₹8,30,925', findRichText: true), findsOneWidget);
      expect(find.text('Paid so far'), findsOneWidget);
      expect(find.text('₹2,76,975', findRichText: true), findsOneWidget);

      // Next EMI: Phase 5 `"Keep it in Bank ··7781 by then."` is omitted!
      expect(find.text('Next EMI'), findsOneWidget);
      expect(find.text('In 20 days', findRichText: true), findsOneWidget);
      expect(find.text('Tue 10 Nov', findRichText: true), findsOneWidget);
      expect(
        find.text('Reminder on Sun 8 Nov', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('Keep it in', findRichText: true), findsNothing);
      expect(find.textContaining('7781', findRichText: true), findsNothing);
      expect(find.text('Paid already? Mark it paid'), findsOneWidget);

      // Paid (3 newest rows + All 15 EMIs)
      expect(find.text('Paid'), findsWidgets);
      expect(find.text('Newest first'), findsOneWidget);
      expect(find.text('10 Oct', findRichText: true), findsOneWidget);
      expect(find.text('10 Sep', findRichText: true), findsOneWidget);
      expect(find.text('10 Aug', findRichText: true), findsOneWidget);
      expect(find.text('All 15 EMIs', findRichText: true), findsOneWidget);

      // Details (Edit anytime): Pays from shows `"Auto-debit"`, no Bank ··7781!
      expect(find.text('Details'), findsOneWidget);
      expect(find.text('Edit anytime'), findsOneWidget);
      expect(find.text('Lender'), findsOneWidget);
      expect(find.text('SBI'), findsOneWidget);
      expect(find.text('Pays from'), findsOneWidget);
      expect(find.text('Auto-debit'), findsOneWidget);
      expect(find.text('Who pays'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('Remind me'), findsOneWidget);
      expect(find.text('2 days before', findRichText: true), findsOneWidget);
      expect(find.text('Loan account'), findsOneWidget);
      expect(find.text('••3391', findRichText: true), findsOneWidget);
      expect(find.text('Loan amount'), findsOneWidget);
      expect(find.text('Interest rate'), findsOneWidget);
      expect(find.text('Add'), findsNWidgets(2));
      expect(find.text('Close it early'), findsOneWidget);
    });

    testWidgets(
        'Style 2: Bank paid by you (486:18995 Wedding loan) renders exact by-you wording and details',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpLoanPage(
        tester,
        fixture: fixture,
        subscriptionId: 'e1',
      );

      expect(find.text('Wedding loan', findRichText: true), findsOneWidget);
      expect(find.text('Cred · Wedding', findRichText: true), findsOneWidget);
      expect(find.text('14 OF 48 PAID', findRichText: true), findsOneWidget);
      expect(find.text('₹25,201', findRichText: true), findsOneWidget);
      expect(
        find.text('On the 25th. You pay it, then tick it.', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('AUG 2025'), findsOneWidget);
      expect(find.text('JUL 2029'), findsOneWidget);
      expect(find.text('₹8,56,834', findRichText: true), findsOneWidget);
      expect(find.text('₹3,52,814', findRichText: true), findsOneWidget);

      expect(find.text('In 4 days', findRichText: true), findsOneWidget);
      expect(find.text('Sun 25 Oct', findRichText: true), findsOneWidget);
      expect(
        find.text('Reminder on Fri 23 Oct', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('7781', findRichText: true), findsNothing);

      expect(find.text('25 Sep', findRichText: true), findsOneWidget);
      expect(find.text('25 Aug', findRichText: true), findsOneWidget);
      expect(find.text('25 Jul', findRichText: true), findsOneWidget);
      expect(find.text('All 14 EMIs', findRichText: true), findsOneWidget);

      expect(find.text('Cred'), findsOneWidget);
      expect(find.text('By you'), findsOneWidget);
      expect(find.text('Add'), findsNWidgets(3));
    });

    testWidgets(
        'Style 3: Card EMI (486:19145 iPhone EMI) keeps "Pay your Amex bill by then." and shows Card / Bought for / Interest (No-cost) / Order number without ••4521',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpLoanPage(
        tester,
        fixture: fixture,
        subscriptionId: 'e7',
      );

      expect(find.text('iPhone EMI', findRichText: true), findsOneWidget);
      expect(
        find.text('Amex card · Card EMI', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('9 OF 24 PAID', findRichText: true), findsOneWidget);
      expect(find.text('₹5,000', findRichText: true), findsOneWidget);
      expect(
        find.text(
          'On your Amex bill, every 18th. You pay it, then tick it.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('FEB 2026'), findsOneWidget);
      expect(find.text('JAN 2028'), findsOneWidget);
      expect(find.text('₹75,000', findRichText: true), findsOneWidget);
      expect(find.text('₹45,000', findRichText: true), findsOneWidget);

      expect(find.text('In 28 days', findRichText: true), findsOneWidget);
      expect(find.text('Wed 18 Nov', findRichText: true), findsOneWidget);
      expect(
        find.text('Reminder on Mon 16 Nov', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Pay your Amex bill by then.'), findsOneWidget);
      expect(find.textContaining('4521', findRichText: true), findsNothing);

      expect(find.text('18 Oct', findRichText: true), findsOneWidget);
      expect(find.text('18 Sep', findRichText: true), findsOneWidget);
      expect(find.text('18 Aug', findRichText: true), findsOneWidget);
      expect(find.text('All 9 EMIs', findRichText: true), findsOneWidget);

      expect(find.text('Card'), findsOneWidget);
      expect(find.text('Amex card'), findsOneWidget);
      expect(find.text('Card bill, by you'), findsOneWidget);
      expect(find.text('Bought for'), findsOneWidget);
      expect(find.text('₹1,20,000', findRichText: true), findsOneWidget);
      expect(find.text('Interest'), findsOneWidget);
      expect(find.text('No-cost'), findsOneWidget);
      expect(find.text('Order number'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
    });
  });

  group('V3LoanAllEmisPage — "All N EMIs" full history list (#3)', () {
    testWidgets(
        'tapping "All 15 EMIs" opens full newest-first list, keeps V3Nav visible, and pops back cleanly',
        (tester) async {
      final fixture = V3CommitmentFixtures.carLoanAutoDebit();
      await _pumpLoanPage(
        tester,
        fixture: fixture,
        subscriptionId: 'e_car',
      );

      await tester.tap(find.byKey(V3LoanPage.allEmisLinkKey));
      await tester.pumpAndSettle();

      expect(find.byType(V3LoanAllEmisPage), findsOneWidget);
      expect(find.byType(V3Nav), findsOneWidget);
      expect(find.text('15 of 60 paid', findRichText: true), findsOneWidget);
      expect(find.text('10 Oct', findRichText: true), findsOneWidget);
      expect(find.text('10 Jan', findRichText: true), findsOneWidget);

      // Scroll to bottom to verify 2025 year-disambiguated rows (`10 Aug 2025`):
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text('10 Aug 2025', findRichText: true), findsOneWidget);

      await tester.tap(find.byKey(V3LoanAllEmisPage.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3LoanAllEmisPage), findsNothing);
      expect(find.byType(V3LoanPage), findsOneWidget);
    });
  });

  group('V3LoanPage — Every Details row saves to SQLite, syncs to outbox & supports Undo (#4, #7)',
      () {
    testWidgets(
        'live SQLite: editing Lender, Pays from, Who pays, Remind me, Loan account (rejecting >4 digits), Loan amount, and Interest rate persists, syncs, and undoes',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final seed = V3CommitmentFixtures.carLoanAutoDebit();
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
        ..physicalSize = const Size(393, 2100) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      ProviderContainer? container;

      try {
        await withClock(Clock.fixed(seed.now), () async {
          container = ProviderContainer(
            overrides: _liveDbOverrides(
              db: db,
              keyStore: keyStore,
              crypto: crypto,
              notifService: notifService,
              seed: seed,
            ),
          );

          final closedPicked = <String>[];
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container!,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildV3GoldenTheme(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    disableAnimations: true,
                  ),
                  child: child!,
                ),
                home: V3ToastHost(
                  autoDismiss: false,
                  child: V3LoanPage(
                    subscriptionId: 'e_car',
                    onOpenCloseEarly: (l) => closedPicked.add(l.subscription.id),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          var outboxBefore = await (db.select(db.localOutboxEvents)).get();
          expect(outboxBefore, isEmpty);

          // 1. Lender (`SBI` -> `HDFC Bank`), plus verify "Discard this?" on dirty close:
          await tester.tap(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.lender)),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(V3LoanTextFieldSheet.inputKey),
            'Draft Lender',
          );
          await tester.pump();
          // Attempt back/dismiss -> prompts "Discard this?":
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.text('Discard this?'), findsOneWidget);
          await tester.tap(find.byKey(V3DiscardConfirmSheet.keepButtonKey));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(V3LoanTextFieldSheet.inputKey),
            'HDFC Bank',
          );
          await tester.pump();
          await tester.tap(find.byKey(V3LoanTextFieldSheet.saveButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('HDFC Bank · Car', findRichText: true), findsOneWidget);
          expect((await db.getSubscriptionById('e_car'))!.lender, 'HDFC Bank');
          final outbox1 = await (db.select(db.localOutboxEvents)).get();
          expect(outbox1.length, 1);

          // 2. Pays from (`Auto-debit` -> `I pay it` -> `"By you"`):
          await tester.tap(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.paysFrom)),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3LoanHowPaidSheet.manualChipKey));
          await tester.pump();
          await tester.tap(find.byKey(V3LoanHowPaidSheet.doneButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('By you'), findsOneWidget);
          expect(
            find.text(
              'On the 10th. You pay it, then tick it.',
              findRichText: true,
            ),
            findsOneWidget,
          );
          expect((await db.getSubscriptionById('e_car'))!.markedHow, 'manual');
          expect((await (db.select(db.localOutboxEvents)).get()).length, 2);

          // 3. Who pays (`You` -> `Ancy`):
          await tester.tap(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.whoPays)),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(V3BillWhoPaysSheet.whoChipKey(CommitmentWhoPays.ancy)),
          );
          await tester.pump();
          await tester.tap(find.byKey(V3BillWhoPaysSheet.doneButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('Ancy'), findsOneWidget);
          expect((await db.getSubscriptionById('e_car'))!.whoPays, 'ancy');
          expect((await (db.select(db.localOutboxEvents)).get()).length, 3);

          // 4. Remind me (`2 days before` -> `1 week before` updates Next EMI reminder to `Tue 3 Nov`):
          await tester.tap(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.remindMe)),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3BillRemindMeSheet.dayChipKey(7)));
          await tester.pump();
          await tester.tap(find.byKey(V3BillRemindMeSheet.doneButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('1 week before', findRichText: true), findsOneWidget);
          expect(
            find.text('Reminder on Tue 3 Nov', findRichText: true),
            findsOneWidget,
          );
          expect((await db.getSubscriptionById('e_car'))!.remindDaysBefore, 7);
          expect((await (db.select(db.localOutboxEvents)).get()).length, 4);

          // 5. Loan account (`> 4` digits rejected; `8842` saved as `••8842`):
          await tester.tap(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.loanAccount)),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(V3LoanTextFieldSheet.inputKey),
            '123456',
          );
          await tester.pump();
          expect(find.byKey(V3LoanTextFieldSheet.errorKey), findsOneWidget);
          final disabledSave = tester.widget<V3Button>(
            find.byKey(V3LoanTextFieldSheet.saveButtonKey),
          );
          expect(disabledSave.onPressed, isNull);

          await tester.enterText(
            find.byKey(V3LoanTextFieldSheet.inputKey),
            '8842',
          );
          await tester.pump();
          await tester.tap(find.byKey(V3LoanTextFieldSheet.saveButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('••8842', findRichText: true), findsOneWidget);
          expect(
            (await db.getSubscriptionById('e_car'))!.loanAccountLast4,
            '8842',
          );
          expect((await (db.select(db.localOutboxEvents)).get()).length, 5);

          // 6. Loan amount (`Add` -> `₹9,50,000`):
          await tester.tap(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.loanAmount)),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(V3LoanAmountFieldSheet.inputKey),
            '950000',
          );
          await tester.pump();
          await tester.tap(find.byKey(V3LoanAmountFieldSheet.saveButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('₹9,50,000', findRichText: true), findsOneWidget);
          expect((await db.getSubscriptionById('e_car'))!.loanAmount, 950000.0);
          expect((await (db.select(db.localOutboxEvents)).get()).length, 6);

          // 7. Interest rate (`Add` -> `8.75% a year`, then Undo reverts to `Add`):
          await tester.tap(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.interestRate)),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(V3LoanInterestSheet.rateInputKey),
            '8.75',
          );
          await tester.pump();
          await tester.tap(find.byKey(V3LoanInterestSheet.saveButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('8.75% a year', findRichText: true), findsOneWidget);
          expect((await db.getSubscriptionById('e_car'))!.interestRate, 8.75);
          expect((await (db.select(db.localOutboxEvents)).get()).length, 7);

          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();
          expect((await db.getSubscriptionById('e_car'))!.interestRate, isNull);

          // 8. "Close it early" pre-picks `e_car` in `v3CloseEarlyPickedIdsProvider`:
          await tester.tap(find.byKey(V3LoanPage.closeEarlyLinkKey));
          await tester.pump();
          expect(closedPicked, <String>['e_car']);
          expect(
            container!.read(v3CloseEarlyPickedIdsProvider),
            equals(<String>{'e_car'}),
          );
        });
      } finally {
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        container?.dispose();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      }
    });

    testWidgets(
        'live SQLite: Card EMI Details rows (Card, Bought for, Interest, Order number) save & sync, and private loans never write to outbox',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final base = V3CommitmentFixtures.today();
      final privateSubs = <LocalSubscription>[
        for (final s in base.subscriptions)
          if (s.id == 'e7') s.copyWith(isPrivate: true) else s,
      ];
      final seed = V3CommitmentFixture(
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
        budgetRows: base.budgetRows,
        expenses: base.expenses,
        subscriptions: privateSubs,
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
        ..physicalSize = const Size(393, 2100) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      try {
        await withClock(Clock.fixed(seed.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: _liveDbOverrides(
                db: db,
                keyStore: keyStore,
                crypto: crypto,
                notifService: notifService,
                seed: seed,
              ),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildV3GoldenTheme(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    disableAnimations: true,
                  ),
                  child: child!,
                ),
                home: const V3ToastHost(
                  autoDismiss: false,
                  child: V3LoanPage(subscriptionId: 'e7'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // 1. Card (`Amex card` -> `HDFC card` updates subtitle, hero line & Next EMI line):
          await tester.tap(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.card)),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(V3LoanTextFieldSheet.inputKey),
            'HDFC card',
          );
          await tester.pump();
          await tester.tap(find.byKey(V3LoanTextFieldSheet.saveButtonKey));
          await tester.pumpAndSettle();

          expect(
            find.text('HDFC card · Card EMI', findRichText: true),
            findsOneWidget,
          );
          expect(find.text('Pay your HDFC bill by then.'), findsOneWidget);

          // 2. Bought for (`₹1,20,000` -> `₹1,34,900`):
          await tester.tap(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.boughtFor)),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(V3LoanAmountFieldSheet.inputKey),
            '134900',
          );
          await tester.pump();
          await tester.tap(find.byKey(V3LoanAmountFieldSheet.saveButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('₹1,34,900', findRichText: true), findsOneWidget);

          // 3. Interest (`No-cost` -> `13.5% a year`):
          await tester.tap(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.interest)),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3LoanInterestSheet.rateModeChipKey));
          await tester.pump();
          await tester.enterText(
            find.byKey(V3LoanInterestSheet.rateInputKey),
            '13.5',
          );
          await tester.pump();
          await tester.tap(find.byKey(V3LoanInterestSheet.saveButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('13.5% a year', findRichText: true), findsOneWidget);

          // 4. Order number (`Add` -> `AMZ-90210`):
          await tester.tap(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.orderNumber)),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(V3LoanTextFieldSheet.inputKey),
            'AMZ-90210',
          );
          await tester.pump();
          await tester.tap(find.byKey(V3LoanTextFieldSheet.saveButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('AMZ-90210', findRichText: true), findsOneWidget);

          final updatedSub = await db.getSubscriptionById('e7');
          expect(updatedSub!.lender, 'HDFC card');
          expect(updatedSub.boughtFor, 134900.0);
          expect(updatedSub.interestRate, 13.5);
          expect(updatedSub.orderNumber, 'AMZ-90210');

          // Rule 7 privacy: private loan emits ZERO outbox events!
          expect(await (db.select(db.localOutboxEvents)).get(), isEmpty);
        });
      } finally {
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      }
    });
  });

  group('V3LoanPage — Missed state, "Mark it paid" & Undo (#2, #5, #7)', () {
    testWidgets(
        'live SQLite: Missed Wedding loan (486:21219) shows top card + burnt Missed row + burnt tick; Mark it paid and Undo update every figure, and Remind me tonight schedules 9 PM',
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
        ..physicalSize = const Size(393, 2200) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      try {
        await withClock(Clock.fixed(seed.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: _liveDbOverrides(
                db: db,
                keyStore: keyStore,
                crypto: crypto,
                notifService: notifService,
                seed: seed,
              ),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildV3GoldenTheme(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    disableAnimations: true,
                  ),
                  child: child!,
                ),
                home: const V3ToastHost(
                  autoDismiss: false,
                  child: V3LoanPage(subscriptionId: 'e1'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(V3LoanPage.missedCardKey), findsOneWidget);
          expect(
            find.text('Missed ₹25,201 for October', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.text(
              'Due Sun 25 Oct. Pay it today, then mark it paid.',
              findRichText: true,
            ),
            findsOneWidget,
          );
          expect(find.text('In 30 days', findRichText: true), findsOneWidget);
          expect(find.text('Wed 25 Nov', findRichText: true), findsOneWidget);

          final tickBefore =
              tester.widget<V3LoanEmiTickBar>(find.byKey(V3LoanPage.tickBarKey));
          expect(tickBefore.paidCount, 14);
          expect(tickBefore.missedCount, 1);

          final missedLabel = tester.widget<Text>(find.text('Missed'));
          expect(missedLabel.style?.color, V3Colors.burnt);

          // 1. Remind me tonight -> schedules 21:00 notification:
          await tester.tap(find.byKey(V3LoanPage.missedRemindTonightButtonKey));
          await tester.pumpAndSettle();
          expect(sink.scheduled, hasLength(1));
          expect(
            sink.scheduled.single.scheduledAt,
            DateTime(2026, 10, 26, kMissedPaymentTonightReminderHour),
          );
          expect(
            find.text(composeMissedPaymentTonightToastMessage()),
            findsOneWidget,
          );

          // 2. Mark it paid -> opens Did you pay sheet, "Yes, I paid it" clears missed card, updates 14 -> 15 OF 48 PAID, turns 25 Oct Paid:
          await tester.tap(find.byKey(V3LoanPage.missedMarkPaidButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);

          await tester.tap(find.byKey(V3DidYouPaySheet.yesButtonKey));
          await tester.pumpAndSettle();

          expect(find.byKey(V3LoanPage.missedCardKey), findsNothing);
          expect(find.text('15 OF 48 PAID', findRichText: true), findsOneWidget);
          expect(find.text('Missed'), findsNothing);
          expect(find.text('₹8,31,633', findRichText: true), findsOneWidget);
          expect(find.text('₹3,78,015', findRichText: true), findsOneWidget);
          expect(find.textContaining('Saved.'), findsOneWidget);

          // 3. Undo -> restores missed card, 14 OF 48 PAID, and burnt Missed row:
          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();

          expect(find.byKey(V3LoanPage.missedCardKey), findsOneWidget);
          expect(find.text('14 OF 48 PAID', findRichText: true), findsOneWidget);
          expect(find.text('Missed'), findsOneWidget);
        });
      } finally {
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      }
    });
  });

  group(
      'V3LoanPage — Last EMI, Closed loans (read-only), No first EMI & 5 Canonical States (#6, #7)',
      () {
    testWidgets(
        'live SQLite: loan on its last EMI marks paid into green read-only "Closed · paid off" state, and Undo reopens',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final seed = V3CommitmentFixtures.loanOnLastEmi();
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
        ..physicalSize = const Size(393, 1900) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      try {
        await withClock(Clock.fixed(seed.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: _liveDbOverrides(
                db: db,
                keyStore: keyStore,
                crypto: crypto,
                notifService: notifService,
                seed: seed,
              ),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildV3GoldenTheme(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    disableAnimations: true,
                  ),
                  child: child!,
                ),
                home: const V3ToastHost(
                  autoDismiss: false,
                  child: V3LoanPage(subscriptionId: 'e_last_emi'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('11 OF 12 PAID', findRichText: true), findsOneWidget);
          expect(find.text('Tomorrow', findRichText: true), findsOneWidget);
          expect(find.byKey(V3LoanPage.editButtonKey), findsOneWidget);

          // Mark 12th EMI paid via "Paid already? Mark it paid" -> opens Did you pay sheet:
          await tester.tap(find.byKey(V3LoanPage.markPaidEarlyLinkKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);

          await tester.tap(find.byKey(V3DidYouPaySheet.yesButtonKey));
          await tester.pumpAndSettle();

          // Last running loan paid off -> Loan-free celebration appears once (V3.4j):
          expect(find.byType(V3LoanFreeCelebrationPage), findsOneWidget);
          await tester.tap(find.byKey(V3LoanFreeCelebrationPage.backButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('12 OF 12 PAID', findRichText: true), findsOneWidget);
          expect(find.text('Closed · paid off'), findsOneWidget);
          final closedText = tester.widget<Text>(find.text('Closed · paid off'));
          expect(closedText.style?.color, V3Colors.goodTextOnBg);

          // Read-only checks: Edit pill, Next EMI, Edit anytime, and Close it early are hidden!
          expect(find.byKey(V3LoanPage.editButtonKey), findsNothing);
          expect(find.byKey(V3LoanPage.nextEmiSectionKey), findsNothing);
          expect(find.text('Edit anytime'), findsNothing);
          expect(find.byKey(V3LoanPage.closeEarlyLinkKey), findsNothing);
          expect(find.text('Add'), findsNothing);

          // Tapping Lender row on closed loan does not open an editor sheet:
          await tester.tap(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.lender)),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(V3LoanTextFieldSheet.sheetKey), findsNothing);

          // Undo reopens back to 11 OF 12 PAID!
          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();
          expect(find.text('11 OF 12 PAID', findRichText: true), findsOneWidget);
          expect(find.byKey(V3LoanPage.editButtonKey), findsOneWidget);
        });
      } finally {
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      }
    });

    testWidgets(
        'handles closed-early loans ("Closed · closed early", read-only), loans with no first EMI (0 paid & legacy null firstEmiMonth), and all 5 canonical states including Month end',
        (tester) async {
      // 1. Closed early (`e7` in `loanClosedEarly`):
      await _pumpLoanPage(
        tester,
        fixture: V3CommitmentFixtures.loanClosedEarly(),
        subscriptionId: 'e7',
      );
      expect(find.text('Closed · closed early'), findsOneWidget);
      final earlyText = tester.widget<Text>(find.text('Closed · closed early'));
      expect(earlyText.style?.color, V3Colors.goodTextOnBg);
      expect(find.byKey(V3LoanPage.editButtonKey), findsNothing);
      expect(find.byKey(V3LoanPage.nextEmiSectionKey), findsNothing);
      expect(find.byKey(V3LoanPage.closeEarlyLinkKey), findsNothing);
      expect(find.text('₹0', findRichText: true), findsOneWidget);

      // 2. Loan with no first EMI (`0` paid of `24`):
      final noFirst = V3CommitmentFixtures.loanWithNoFirstEmi();
      await _pumpLoanPage(
        tester,
        fixture: noFirst,
        subscriptionId: 'e_no_first_emi',
      );
      expect(find.text('0 OF 24 PAID', findRichText: true), findsOneWidget);
      expect(find.text('No EMIs paid yet.'), findsOneWidget);
      expect(find.byKey(V3LoanPage.allEmisLinkKey), findsNothing);

      // Legacy null `firstEmiMonth` with `6` paid of `18`:
      await _pumpLoanPage(
        tester,
        fixture: noFirst,
        subscriptionId: 'e_legacy_null_first',
      );
      expect(find.text('6 OF 18 PAID', findRichText: true), findsOneWidget);
      expect(find.text('All 6 EMIs', findRichText: true), findsOneWidget);

      // 3. All 5 canonical states (`Today`, `Day one`, `Missed a payment`, `Over budget`, `Month end`):
      for (final stateFixture in V3CommitmentFixtures.allFiveStates()) {
        await _pumpLoanPage(
          tester,
          fixture: stateFixture,
          subscriptionId: 'e1',
        );
        expect(tester.takeException(), isNull);
        if (stateFixture.scenario == V3CommitmentScenario.dayOne) {
          expect(find.text('Deleted'), findsOneWidget);
        } else if (stateFixture.scenario == V3CommitmentScenario.monthEnd) {
          // On Month end (Sun 1 Nov), Wedding loan's 25 Oct EMI is paid -> 15 OF 48 PAID, Next EMI in 24 days!
          expect(find.text('15 OF 48 PAID', findRichText: true), findsOneWidget);
          expect(find.text('In 24 days', findRichText: true), findsOneWidget);
          expect(find.text('25 Oct', findRichText: true), findsOneWidget);
        }
      }
    });
  });

  group(
      'V3LoanPage — 200% text scaling, Bold Text, tap targets & screen-reader order (#7)',
      () {
    testWidgets(
        'renders all 3 payment styles and Missed state at 200% text scale + Bold Text across 320 / 411 / 840dp with zero overflow or clipped text',
        (tester) async {
      final cases = <(V3CommitmentFixture, String)>[
        (V3CommitmentFixtures.carLoanAutoDebit(), 'e_car'),
        (V3CommitmentFixtures.today(), 'e1'),
        (V3CommitmentFixtures.today(), 'e7'),
        (V3CommitmentFixtures.missedPayment(), 'e1'),
      ];
      const widths = <double>[320.0, 411.0, 840.0];

      for (final (fixture, subId) in cases) {
        for (final w in widths) {
          await _pumpLoanPage(
            tester,
            fixture: fixture,
            subscriptionId: subId,
            size: Size(w, 2600),
            textScale: 2.0,
            boldText: true,
          );
          expect(
            tester.takeException(),
            isNull,
            reason: 'Unexpected overflow on $subId at width $w @ 2.0x',
          );

          final paragraphs =
              tester.renderObjectList<RenderParagraph>(find.byType(RichText));
          for (final p in paragraphs) {
            expect(
              p.didExceedMaxLines,
              isFalse,
              reason: 'Clipped text "${p.text.toPlainText()}" on $subId @ $w',
            );
          }
        }
      }
    });

    testWidgets(
        'enforces >= 44x44dp tap targets and logical top-to-bottom OrdinalSortKey screen-reader traversal order',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await _pumpLoanPage(
          tester,
          fixture: V3CommitmentFixtures.missedPayment(),
          subscriptionId: 'e1',
          size: const Size(393, 2300),
        );

        final interactiveKeys = <Key>[
          V3LoanPage.backButtonKey,
          V3LoanPage.editButtonKey,
          V3LoanPage.missedMarkPaidButtonKey,
          V3LoanPage.missedRemindTonightButtonKey,
          V3LoanPage.markPaidEarlyLinkKey,
          V3LoanPage.allEmisLinkKey,
          V3LoanPage.detailRowKey(V3LoanDetailRowId.lender),
          V3LoanPage.detailRowKey(V3LoanDetailRowId.paysFrom),
          V3LoanPage.detailRowKey(V3LoanDetailRowId.whoPays),
          V3LoanPage.detailRowKey(V3LoanDetailRowId.remindMe),
          V3LoanPage.detailRowKey(V3LoanDetailRowId.loanAccount),
          V3LoanPage.detailRowKey(V3LoanDetailRowId.loanAmount),
          V3LoanPage.detailRowKey(V3LoanDetailRowId.interestRate),
          V3LoanPage.closeEarlyLinkKey,
        ];

        for (final key in interactiveKeys) {
          final size = tester.getSize(find.byKey(key));
          expect(
            size.width,
            greaterThanOrEqualTo(44.0),
            reason: 'Tap target width < 44dp on $key ($size)',
          );
          expect(
            size.height,
            greaterThanOrEqualTo(44.0),
            reason: 'Tap target height < 44dp on $key ($size)',
          );
        }

        var rootNode = tester.getSemantics(find.byKey(V3LoanPage.pageKey));
        while (rootNode.parent != null) {
          rootNode = rootNode.parent!;
        }
        final leaves = _collectTraversalLeaves(rootNode)
            .where(
              (n) =>
                  n.label.isNotEmpty ||
                  n.getSemanticsData().hasAction(SemanticsAction.tap) ||
                  n.getSemanticsData().flagsCollection.isButton ||
                  n.getSemanticsData().flagsCollection.isSelected !=
                      Tristate.none,
            )
            .toList(growable: false);

        final labels = leaves.map((n) => n.label).toList(growable: false);
        int indexMatching(String substring) =>
            labels.indexWhere((l) => l.contains(substring));

        final backIdx = indexMatching('Back');
        final editIdx = indexMatching('Edit');
        final missedIdx = indexMatching('Missed ₹25,201 for October');
        final heroIdx = indexMatching('Every month ₹25,201');
        final nextEmiIdx = indexMatching('Wed 25 Nov');
        final paidRowIdx = indexMatching('25 Sep, Paid');
        final detailsIdx = indexMatching('Lender, Cred');
        final closeEarlyIdx = indexMatching('Close it early');
        final navIdx = indexMatching('Money');

        expect(backIdx, greaterThanOrEqualTo(0));
        expect(editIdx, greaterThan(backIdx));
        expect(missedIdx, greaterThan(editIdx));
        expect(heroIdx, greaterThan(missedIdx));
        expect(nextEmiIdx, greaterThan(heroIdx));
        expect(paidRowIdx, greaterThan(nextEmiIdx));
        expect(detailsIdx, greaterThan(paidRowIdx));
        expect(closeEarlyIdx, greaterThan(detailsIdx));
        expect(navIdx, greaterThan(closeEarlyIdx));
      } finally {
        handle.dispose();
      }
    });
  });
}
