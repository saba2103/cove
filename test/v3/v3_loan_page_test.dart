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
        // A fresh tree per pump so the item sheet opens again.
        key: UniqueKey(),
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
          home: home ?? loanSheetHost(subscriptionId),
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

      expect(find.byKey(V3ItemSheet.closeKey), findsOneWidget);
      expect(find.byKey(V3LoanView.editButtonKey), findsOneWidget);
      // V3.14d: the pencil replaces the Edit pill.
      expect(find.bySemanticsLabel('Edit Loan'), findsOneWidget);
      expect(find.text('Car loan', findRichText: true), findsOneWidget);
      expect(find.text('SBI · Car', findRichText: true), findsOneWidget);

      expect(find.text('EVERY MONTH'), findsOneWidget);
      expect(find.text('15 OF 60 PAID', findRichText: true), findsOneWidget);
      final heroAmt =
          tester.widget<CoveAmount>(find.byKey(V3LoanView.heroAmountKey));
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
          tester.widget<V3LoanEmiTickBar>(find.byKey(V3LoanView.tickBarKey));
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
      expect(find.text('Edit anytime'), findsNothing);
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
      expect(find.text('Not added'), findsNWidgets(2));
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
      expect(find.text('Not added'), findsNWidgets(3));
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
      expect(find.text('Not added'), findsOneWidget);
    });
  });

  group('V3LoanAllEmisPage — "All N EMIs" full history list (#3)', () {
    testWidgets(
        'tapping "All 15 EMIs" opens full newest-first list over the sheet and pops back cleanly',
        (tester) async {
      final fixture = V3CommitmentFixtures.carLoanAutoDebit();
      await _pumpLoanPage(
        tester,
        fixture: fixture,
        subscriptionId: 'e_car',
      );

      await tester.tap(find.byKey(V3LoanView.allEmisLinkKey));
      await tester.pumpAndSettle();

      expect(find.byType(V3LoanAllEmisPage), findsOneWidget);
      expect(find.byType(V3Nav), findsNothing);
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
      expect(find.byType(V3LoanView), findsOneWidget);
    });
  });

  group('V3.14d — Details are read only on the loan view (change 27)', () {
    testWidgets(
        'no chevrons, no "Edit anytime", empty fields read "Not added", and a tap edits nothing',
        (tester) async {
      final fixture = V3CommitmentFixtures.carLoanAutoDebit();
      await _pumpLoanPage(
        tester,
        fixture: fixture,
        subscriptionId: 'e_car',
      );

      expect(find.text('Edit anytime'), findsNothing);
      final details = find.byKey(V3LoanView.detailsSectionKey);
      expect(
        find.descendant(
          of: details,
          matching: find.byWidgetPredicate(
            (w) => w is V3Icon && w.icon == V3IconKey.chevronRight,
          ),
        ),
        findsNothing,
      );
      await tester.tap(
        find.byKey(V3LoanView.detailRowKey(V3LoanDetailRowId.lender)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3LoanTextFieldSheet.inputKey), findsNothing);
      expect(find.byKey(V3LoanView.pageKey), findsOneWidget);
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
                home: V3ToastHost(
                  autoDismiss: false,
                  child: loanSheetHost('e1'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(V3LoanView.missedCardKey), findsOneWidget);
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
              tester.widget<V3LoanEmiTickBar>(find.byKey(V3LoanView.tickBarKey));
          expect(tickBefore.paidCount, 14);
          expect(tickBefore.missedCount, 1);

          final missedLabel = tester.widget<Text>(find.text('Missed'));
          expect(missedLabel.style?.color, V3Colors.burnt);

          // 1. Remind me tonight -> schedules 21:00 notification:
          await tester.tap(find.byKey(V3LoanView.missedRemindTonightButtonKey));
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
          await tester.tap(find.byKey(V3LoanView.missedMarkPaidButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);

          await tester.tap(find.byKey(V3DidYouPaySheet.yesButtonKey));
          await tester.pumpAndSettle();

          expect(find.byKey(V3LoanView.missedCardKey), findsNothing);
          expect(find.text('15 OF 48 PAID', findRichText: true), findsOneWidget);
          expect(find.text('Missed'), findsNothing);
          expect(find.text('₹8,31,633', findRichText: true), findsOneWidget);
          expect(find.text('₹3,78,015', findRichText: true), findsOneWidget);
          expect(find.textContaining('Saved.'), findsOneWidget);

          // 3. Undo -> restores missed card, 14 OF 48 PAID, and burnt Missed row:
          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();

          expect(find.byKey(V3LoanView.missedCardKey), findsOneWidget);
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
                home: V3ToastHost(
                  autoDismiss: false,
                  child: loanSheetHost('e_last_emi'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('11 OF 12 PAID', findRichText: true), findsOneWidget);
          expect(find.text('Tomorrow', findRichText: true), findsOneWidget);
          expect(find.byKey(V3LoanView.editButtonKey), findsOneWidget);

          // Mark 12th EMI paid via "Paid already? Mark it paid" -> opens Did you pay sheet:
          await tester.tap(find.byKey(V3LoanView.markPaidEarlyLinkKey));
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
          expect(find.byKey(V3LoanView.editButtonKey), findsNothing);
          expect(find.byKey(V3LoanView.nextEmiSectionKey), findsNothing);
          expect(find.text('Edit anytime'), findsNothing);
          expect(find.byKey(V3LoanView.closeEarlyLinkKey), findsNothing);
          expect(find.text('Add'), findsNothing);

          // Tapping Lender row on closed loan does not open an editor sheet:
          await tester.tap(
            find.byKey(V3LoanView.detailRowKey(V3LoanDetailRowId.lender)),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(V3LoanTextFieldSheet.sheetKey), findsNothing);

          // Undo reopens back to 11 OF 12 PAID!
          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();
          expect(find.text('11 OF 12 PAID', findRichText: true), findsOneWidget);
          expect(find.byKey(V3LoanView.editButtonKey), findsOneWidget);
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
      expect(find.byKey(V3LoanView.editButtonKey), findsNothing);
      expect(find.byKey(V3LoanView.nextEmiSectionKey), findsNothing);
      expect(find.byKey(V3LoanView.closeEarlyLinkKey), findsNothing);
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
      expect(find.byKey(V3LoanView.allEmisLinkKey), findsNothing);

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
          V3ItemSheet.closeKey,
          V3LoanView.editButtonKey,
          V3LoanView.missedMarkPaidButtonKey,
          V3LoanView.missedRemindTonightButtonKey,
          V3LoanView.markPaidEarlyLinkKey,
          V3LoanView.allEmisLinkKey,
          V3LoanView.closeEarlyLinkKey,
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

        var rootNode = tester.getSemantics(find.byKey(V3LoanView.pageKey));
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

        // V3.14d: the sheet's pencil and close come first; no nav bar.
        final editIdx = indexMatching('Edit');
        final backIdx = labels.indexOf('Close');
        final missedIdx = indexMatching('Missed ₹25,201 for October');
        final heroIdx = indexMatching('Every month ₹25,201');
        final nextEmiIdx = indexMatching('Wed 25 Nov');
        final paidRowIdx = indexMatching('25 Sep, Paid');
        final detailsIdx = indexMatching('Lender, Cred');
        final closeEarlyIdx = indexMatching('Close it early');
        expect(editIdx, greaterThanOrEqualTo(0));
        expect(backIdx, greaterThan(editIdx));
        expect(missedIdx, greaterThan(backIdx));
        expect(heroIdx, greaterThan(missedIdx));
        expect(nextEmiIdx, greaterThan(heroIdx));
        expect(paidRowIdx, greaterThan(nextEmiIdx));
        expect(detailsIdx, greaterThan(paidRowIdx));
        expect(closeEarlyIdx, greaterThan(detailsIdx));
      } finally {
        handle.dispose();
      }
    });
  });
}
