import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/notifications/notification_controller.dart';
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
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/money/money_sources.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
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

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

class _RecordingNotificationSink implements LocalNotificationSink {
  @override
  Future<void> show(RenderedNotification notification) async {}

  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async {}

  @override
  Future<void> cancel({required int id, String? tag}) async {}

  @override
  Future<void> cancelAll() async {}
}

List<Override> _liveDbOverrides({
  required AppDatabase db,
  required _InMemoryHomeKeyStore keyStore,
  required SodiumCryptoService crypto,
  required NotificationService notifService,
  required V3CommitmentFixture seed,
  List<MoneyGoalSummary> goals = const <MoneyGoalSummary>[],
}) {
  return <Override>[
    appDatabaseProvider.overrideWithValue(db),
    homeKeyStoreProvider.overrideWithValue(keyStore),
    sodiumCryptoServiceProvider.overrideWithValue(crypto),
    notificationServiceProvider.overrideWithValue(notifService),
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
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    listControllerProvider.overrideWithValue(_NoopListController()),
    if (goals.isNotEmpty) v3SavingsGoalsProvider.overrideWithValue(goals),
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

Future<void> _pumpWithFixture(
  WidgetTester tester, {
  required V3CommitmentFixture fixture,
  required Widget home,
  Set<String>? closeEarlyPickedIds,
  LoanPlanStrategy? planStrategy,
  List<MoneyGoalSummary> goals = const <MoneyGoalSummary>[],
  Size size = const Size(393, 3000),
  double textScale = 1.0,
  bool boldText = false,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final scaler = TextScaler.linear(textScale);
  await withClock(Clock.fixed(fixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: <Override>[
          ...fixture.providerOverrides(
            closeEarlyPickedIds: closeEarlyPickedIds,
            loanPlanStrategy: planStrategy,
            savingsGoals: goals,
          ),
        ],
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
          home: V3ToastHost(autoDismiss: false, child: home),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

void _assertZeroClippedParagraphs(WidgetTester tester, {required String tag}) {
  final clipped = <String>[];
  for (final ro in tester.allRenderObjects) {
    if (ro is RenderParagraph && ro.didExceedMaxLines) {
      clipped.add(ro.text.toPlainText());
    }
  }
  expect(clipped, isEmpty, reason: '$tag clipped paragraphs: $clipped');
}

LoanFreeCelebrationData _freeData({required bool hasGoals}) {
  return LoanFreeCelebrationData(
    milestoneKey: 'test_loan_free',
    closedMonth: '2029-08',
    totalLoansPaidOff: 19,
    totalMonthlyFreed: 139310,
    halfMonthlyAmount: 69655,
    fiveYearProjectionAmount: 5118030,
    hasGoals: hasGoals,
    hasPartner: true,
    partnerName: 'Ancy',
  );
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
    V3LoanEarlyPayoffAmountsNotifier.resetTestState();
  });

  group('Close early maths (V3.4b step 6) as ticks change', () {
    test('0 -> 1 -> 3 -> all picked recomputes every figure', () {
      final fixture = V3CommitmentFixtures.today();
      final overview = fixture.loansOverview();
      final running = overview.runningLoans;
      expect(running.length, 19);

      final none = computeCloseEarlySummary(
        runningLoans: running,
        pickedLoanIds: const <String>{},
      );
      expect(none.pickedCount, 0);
      expect(none.moreInHandPerMonth, 0);
      expect(none.cardCapsHeader, 'IF YOU CLOSE NOTHING');

      final one = computeCloseEarlySummary(
        runningLoans: running,
        pickedLoanIds: const <String>{'e7'},
      );
      expect(one.moreInHandPerMonth, 5000);
      expect(one.cardCapsHeader, 'IF YOU CLOSE THIS 1');
      expect(one.markClosedButtonLabel, 'Mark 1 as closed');

      final three = computeCloseEarlySummary(
        runningLoans: running,
        pickedLoanIds: V3CommitmentFixture.defaultCloseEarlyPickedIds,
      );
      expect(three.moreInHandPerMonth, 12000);
      expect(three.overNextYear, 144000);
      expect(three.cardCapsHeader, 'IF YOU CLOSE THESE 3');
      expect(three.markClosedButtonLabel, 'Mark 3 as closed');
      expect(three.remainingMonthlyEmis, closeTo(127310, 0.01));

      final all = computeCloseEarlySummary(
        runningLoans: running,
        pickedLoanIds: running.map((l) => l.subscription.id).toSet(),
      );
      expect(all.pickedCount, 19);
      expect(all.moreInHandPerMonth, closeTo(overview.monthlyEmis, 0.01));
      expect(all.toCloseNow, closeTo(overview.leftToPay, 0.01));
    });

    test('rolled EMI copy and notice strings are exact', () {
      final notice = JustClosedLoansNotice(
        closedIds: const <String>['e7', 'e9', 'e13'],
        closedNames: const <String>['iPhone EMI', 'Sofa EMI', 'Watch EMI'],
        freedMonthlyAmount: 12000,
        closedOn: DateTime(2026, 10, 21),
      );
      expect(notice.title, '3 loans closed');
      expect(
        notice.body,
        'iPhone, Sofa and Watch are off your list. ₹12,000 more stays with you every month from November.',
      );
      expect(
        formatCloseEarlyNextMonthLine(
          closedOn: DateTime(2026, 10, 21),
          freedMonthlyAmount: 12000,
        ),
        'From November, ₹12,000 more stays with you every month.',
      );
    });

    test('next-loan suggestion follows the V3.4e plan choice', () {
      final fixture = V3CommitmentFixtures.withAllLoanInterestRates(
        V3CommitmentFixtures.today(),
      );
      final running = fixture.loansOverview().runningLoans;
      final closing = running.where((l) => l.subscription.id == 'e10').toList();
      final remaining =
          running.where((l) => l.subscription.id != 'e10').toList();
      final smallest = computeLoanClosedCelebrationData(
        closedLoans: closing,
        remainingRunningLoans: remaining,
        closedMonth: '2026-12',
        planStrategy: LoanPlanStrategy.smallestFirst,
      )!;
      final costliest = computeLoanClosedCelebrationData(
        closedLoans: closing,
        remainingRunningLoans: remaining,
        closedMonth: '2026-12',
        planStrategy: LoanPlanStrategy.costliestFirst,
      )!;
      // Smallest first picks the lowest left to pay, costliest first the
      // highest interest rate; the fixture gives them different loans.
      final smallestLoan = remaining.reduce(
        (a, b) => a.leftToPay <= b.leftToPay ? a : b,
      );
      expect(smallest.nextLoanId, smallestLoan.subscription.id);
      final topRate = remaining.reduce(
        (a, b) => (a.effectiveInterestRate ?? 0) >= (b.effectiveInterestRate ?? 0)
            ? a
            : b,
      );
      expect(costliest.nextLoanId, topRate.subscription.id);
    });

    test('Loan closed copy for several-at-once uses the biggest freed EMI', () {
      final fixture = V3CommitmentFixtures.today();
      final running = fixture.loansOverview().runningLoans;
      final picked = running
          .where(
            (l) => V3CommitmentFixture.defaultCloseEarlyPickedIds.contains(
              l.subscription.id,
            ),
          )
          .toList();
      final remaining = running
          .where(
            (l) => !V3CommitmentFixture.defaultCloseEarlyPickedIds.contains(
              l.subscription.id,
            ),
          )
          .toList();
      final data = computeLoanClosedCelebrationData(
        closedLoans: picked,
        remainingRunningLoans: remaining,
        closedMonth: '2026-12',
        planStrategy: LoanPlanStrategy.smallestFirst,
      )!;
      expect(data.closedLoanName, 'iPhone EMI');
      expect(data.title, 'iPhone EMI is done');
      expect(data.remainingLoanCount, 16);
      expect(data.remainingLoansLabel, '16 loans left');
      expect(data.allBatchClosedIds.toSet(), {'e7', 'e9', 'e13'});
      expect(data.batchFreedMonthlyEmi, 12000);
      expect(data.eyebrow, 'LOAN CLOSED · DEC ’26');
    });
  });

  group('V3CloseEarlyPage (486:19439)', () {
    testWidgets(
        'renders the copy, live summary and ticks recompute figures with the button disabled at zero',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpWithFixture(
        tester,
        fixture: fixture,
        home: const V3CloseEarlyPage(),
        closeEarlyPickedIds: V3CommitmentFixture.defaultCloseEarlyPickedIds,
      );

      expect(find.text('Close early'), findsOneWidget);
      expect(
        find.text('Tick what you could pay off. Cove shows what it frees up.'),
        findsOneWidget,
      );
      expect(find.text('IF YOU CLOSE THESE 3', findRichText: true),
          findsOneWidget);
      expect(find.text('more in hand every month'), findsOneWidget);
      expect(find.text('OVER THE NEXT YEAR'), findsOneWidget);
      expect(find.text('TO CLOSE THEM NOW'), findsOneWidget);
      expect(
        find.text(
          'That’s what’s left on them. Your lender’s payoff figure is often a little lower.',
        ),
        findsOneWidget,
      );
      expect(find.text('By who'), findsOneWidget);
      expect(find.text('Ends first'), findsOneWidget);
      expect(find.text('Biggest'), findsOneWidget);
      expect(
        find.text('Do this once you’ve paid them off. Cove takes them off your loans.'),
        findsOneWidget,
      );

      CoveAmount hero() => tester.widget<CoveAmount>(
            find.byKey(V3CloseEarlyPage.heroAmountKey),
          );
      expect(hero().amount, 12000);
      expect(hero().color, V3Colors.goodText);
      expect(
        tester
            .widget<CoveAmount>(find.byKey(V3CloseEarlyPage.overNextYearAmountKey))
            .amount,
        144000,
      );

      // Untick Watch EMI (e13) -> 9,000.
      await tester.tap(find.byKey(V3CloseEarlyPage.loanRowKey('e13')));
      await tester.pumpAndSettle();
      expect(hero().amount, 9000);
      expect(find.text('Mark 2 as closed', findRichText: true), findsOneWidget);

      // Untick the rest -> nothing picked, button disabled.
      await tester.tap(find.byKey(V3CloseEarlyPage.loanRowKey('e7')));
      await tester.tap(find.byKey(V3CloseEarlyPage.loanRowKey('e9')));
      await tester.pumpAndSettle();
      expect(hero().amount, 0);
      expect(find.text('IF YOU CLOSE NOTHING', findRichText: true),
          findsOneWidget);
      final button = tester.widget<V3Button>(
        find.byKey(V3CloseEarlyPage.markClosedButtonKey),
      );
      expect(button.onPressed, isNull);

      // Tick Fridge EMI -> 4,999 and the monthly line turns green.
      await tester.tap(find.byKey(V3CloseEarlyPage.loanRowKey('e8')));
      await tester.pumpAndSettle();
      expect(hero().amount, 4999);
      final monthly = tester.widget<V3InlineMonoText>(
        find.byKey(V3CloseEarlyPage.loanMonthlyLabelKey('e8')),
      );
      expect(monthly.proseStyle.color, V3Colors.goodTextOnBg);
    });

    testWidgets('All loans hands off with nothing ticked, a loan page hands off with that loan ticked',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpWithFixture(
        tester,
        fixture: fixture,
        home: const V3AllLoansPage(isDebugBuildOverride: false),
        closeEarlyPickedIds: const <String>{'e1'},
      );
      await tester.tap(find.byKey(V3AllLoansPage.closeEarlyButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3CloseEarlyPage), findsOneWidget);
      expect(find.text('IF YOU CLOSE NOTHING', findRichText: true),
          findsOneWidget);

      await _pumpWithFixture(
        tester,
        fixture: fixture,
        home: const V3LoanPage(subscriptionId: 'e7'),
      );
      await tester.tap(find.byKey(V3LoanPage.closeEarlyLinkKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3CloseEarlyPage), findsOneWidget);
      expect(find.text('IF YOU CLOSE THIS 1', findRichText: true),
          findsOneWidget);
      expect(
        tester
            .widget<CoveAmount>(find.byKey(V3CloseEarlyPage.heroAmountKey))
            .amount,
        5000,
      );
    });

    testWidgets('sheet defaults to left to pay, edits the total live, omits Paid from, and guards discard',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpWithFixture(
        tester,
        fixture: fixture,
        home: const V3CloseEarlyPage(),
        closeEarlyPickedIds: V3CommitmentFixture.defaultCloseEarlyPickedIds,
      );
      await tester.tap(find.byKey(V3CloseEarlyPage.markClosedButtonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(V3MarkLoansClosedSheet.sheetKey), findsOneWidget);
      expect(find.text('MARK AS CLOSED'), findsOneWidget);
      expect(
        find.text(
          'What you paid to close these 3. Change it if the final amount was different.',
        ),
        findsOneWidget,
      );
      // 15 * 5,000 + 22 * 4,000 + 15 * 3,000 = 2,08,000.
      expect(
        tester
            .widget<CoveAmount>(find.byKey(V3MarkLoansClosedSheet.totalAmountKey))
            .amount,
        208000,
      );
      expect(find.text('Closed on'), findsOneWidget);
      expect(find.text('Today, 21 Oct'), findsOneWidget);
      expect(find.textContaining('Paid from'), findsNothing);
      expect(find.text('Mark closed'), findsOneWidget);
      expect(find.text('Not yet'), findsOneWidget);
      expect(
        find.text('From November, ₹12,000 more stays with you every month.'),
        findsOneWidget,
      );

      // Edit one payoff figure -> total follows live.
      await tester.tap(find.byKey(V3MarkLoansClosedSheet.totalAmountRowKey));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(V3MarkLoansClosedSheet.loanAmountInputKey('e7')),
        '70000',
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CoveAmount>(find.byKey(V3MarkLoansClosedSheet.totalAmountKey))
            .amount,
        203000,
      );

      // Dirty dismiss asks first.
      await tester.tap(find.byKey(V3MarkLoansClosedSheet.scrimKey));
      await tester.pumpAndSettle();
      expect(find.text('Discard this?'), findsOneWidget);
    });
  });

  group('Celebration pages (486:21137, 486:23646)', () {
    testWidgets('Loan closed page is silent, shows the card, and Keep it free leaves the plan untouched',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      final running = fixture.loansOverview().runningLoans;
      final ac = running.firstWhere((l) => l.subscription.id == 'e10');
      final data = computeLoanClosedCelebrationData(
        closedLoans: <LoanSummaryItem>[ac],
        remainingRunningLoans:
            running.where((l) => l.subscription.id != 'e10').toList(),
        closedMonth: '2026-12',
        planStrategy: LoanPlanStrategy.smallestFirst,
      )!;
      await _pumpWithFixture(
        tester,
        fixture: fixture,
        home: V3LoanClosedCelebrationPage(data: data),
      );
      expect(find.text('LOAN CLOSED · DEC ’26', findRichText: true),
          findsOneWidget);
      expect(find.text('AC instalment is done', findRichText: true),
          findsOneWidget);
      expect(find.text('Put it on the next loan?'), findsOneWidget);
      expect(find.textContaining('Same money, one loan fewer.', findRichText: true),
          findsOneWidget);
      expect(find.text('Keep it free'), findsOneWidget);
      expect(find.text('18 loans left', findRichText: true), findsOneWidget);
      // No illustration artwork (slot 486:21142 left out).
      expect(find.byType(Image), findsNothing);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(V3LoanClosedCelebrationPage)),
      );
      await tester.tap(find.byKey(V3LoanClosedCelebrationPage.putItOnButtonKey));
      await tester.pumpAndSettle();
      // Plan setting only: it rolled the freed EMI, nothing else.
      expect(container.read(v3LoanPlanRolledClosedEmiProvider), 3974);
    });

    testWidgets('Loan-free page omits Give it a job without goals and shows it with goals',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      final noGoals = _freeData(hasGoals: false);
      await _pumpWithFixture(
        tester,
        fixture: fixture,
        home: V3LoanFreeCelebrationPage(data: noGoals),
      );
      expect(find.text('LOAN-FREE · AUG 2029', findRichText: true),
          findsOneWidget);
      expect(find.text('You’re loan-free', findRichText: true), findsOneWidget);
      expect(find.byKey(V3LoanFreeCelebrationPage.giveItAJobCardKey),
          findsNothing);
      expect(find.text('Give it a job'), findsNothing);
      expect(find.text('Ancy sees this too.'), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      final withGoals = _freeData(hasGoals: true);
      await _pumpWithFixture(
        tester,
        fixture: fixture,
        home: V3LoanFreeCelebrationPage(data: withGoals),
      );
      expect(find.byKey(V3LoanFreeCelebrationPage.giveItAJobCardKey),
          findsOneWidget);
      expect(find.text('Save half'), findsOneWidget);
      expect(find.text('Decide on payday'), findsOneWidget);
    });
  });

  group('Live SQLite: closing early writes through V3.4a and every screen agrees',
      () {
    testWidgets(
        'close 3 together: records, one celebration, All loans card, numbers agree, Undo, once only',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final seed = V3CommitmentFixtures.today();
      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
      await _seedDatabase(db, keyStore, crypto, seed);
      final notifService = NotificationService(
        appDatabase: db,
        notificationSink: _RecordingNotificationSink(),
        getCurrencySymbol: () => '₹',
      );
      addTearDown(notifService.dispose);

      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 5200) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final paymentsBefore =
          (await db.select(db.localCommitmentPayments).get()).length;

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
                  child: V3AllLoansPage(isDebugBuildOverride: false),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final container = ProviderScope.containerOf(
            tester.element(find.byType(V3AllLoansPage)),
          );
          expect(find.text('19 RUNNING'), findsOneWidget);
          expect(
            container.read(v3LoansOverviewProvider).monthlyEmis,
            closeTo(139310, 0.01),
          );

          await tester.tap(find.byKey(V3AllLoansPage.closeEarlyButtonKey));
          await tester.pumpAndSettle();
          for (final id in const ['e7', 'e9', 'e13']) {
            await tester.tap(find.byKey(V3CloseEarlyPage.loanRowKey(id)));
            await tester.pumpAndSettle();
          }
          expect(find.text('Mark 3 as closed', findRichText: true),
              findsOneWidget);

          await tester.tap(find.byKey(V3CloseEarlyPage.markClosedButtonKey));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3MarkLoansClosedSheet.confirmButtonKey));
          await tester.pumpAndSettle();

          // One celebration page for the biggest freed EMI (iPhone EMI).
          expect(find.byType(V3LoanClosedCelebrationPage), findsOneWidget);
          expect(find.text('iPhone EMI is done', findRichText: true),
              findsOneWidget);
          expect(find.text('16 loans left', findRichText: true),
              findsOneWidget);

          // Records: closedAt + closedHow 'early', inactive, no skipped-month rows.
          for (final id in const ['e7', 'e9', 'e13']) {
            final sub = (await db.getSubscriptionById(id))!;
            expect(sub.closedHow, 'early', reason: id);
            expect(sub.isActive, isFalse, reason: id);
            expect(sub.closedAt, isNotNull, reason: id);
          }
          expect(
            (await db.select(db.localCommitmentPayments).get()).length,
            paymentsBefore,
          );

          await tester.tap(find.byKey(V3LoanClosedCelebrationPage.keepItFreeButtonKey));
          await tester.pumpAndSettle();
          expect(find.byType(V3LoanClosedCelebrationPage), findsNothing);

          // All loans updated immediately, with the card and the Undo toast.
          expect(find.byType(V3AllLoansPage), findsOneWidget);
          expect(find.text('16 RUNNING'), findsOneWidget);
          expect(find.byKey(V3AllLoansPage.justClosedCardKey), findsOneWidget);
          expect(find.text('3 loans closed', findRichText: true),
              findsWidgets);
          expect(find.text('Closed · 3', findRichText: true), findsOneWidget);

          // Every screen reads the same numbers (Home, Money, Loans, All loans).
          final overview = container.read(v3LoansOverviewProvider);
          final subs = await db.getSubscriptions(seed.home.id,
              currentUserId: seed.authUser.id);
          final home = computeV3ActiveLoansSummary(
            subscriptions: subs,
            now: seed.now,
          )!;
          final money = container.read(v3CurrentMonthLoansProvider);
          expect(overview.activeLoanCount, 16);
          expect(home.activeLoanCount, 16);
          expect(overview.monthlyEmis, closeTo(127310, 0.01));
          expect(home.monthlyAmount, closeTo(overview.monthlyEmis, 0.01));
          expect(money.emisPerMonth, closeTo(overview.monthlyEmis, 0.01));
          expect(home.remainingAmount, closeTo(overview.leftToPay, 0.01));
          final hero = tester.widget<CoveAmount>(
            find.byKey(V3AllLoansPage.heroAmountKey),
          );
          expect(hero.amount, closeTo(overview.monthlyEmis, 0.01));

          // Once only: closing the same ids again shows nothing.
          final shown = await V3LoanCelebrationPresenter.presentAfterLoanClose(
            context: tester.element(find.byType(V3AllLoansPage)),
            container: container,
            closedLoanIds: const <String>['e7', 'e9', 'e13'],
          );
          expect(shown, isFalse);

          // Undo from the card reopens all three.
          await tester.tap(find.byKey(V3AllLoansPage.justClosedUndoButtonKey));
          await tester.pumpAndSettle();
          for (final id in const ['e7', 'e9', 'e13']) {
            final sub = (await db.getSubscriptionById(id))!;
            expect(sub.isActive, isTrue, reason: id);
            expect(sub.closedHow, isNull, reason: id);
          }
          expect(find.text('19 RUNNING'), findsOneWidget);
        });
      } finally {
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      }
    });

    testWidgets('closing the last running loan shows Loan-free once, and Reopen works the same day only',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final seed = V3CommitmentFixtures.loanOnLastEmi();
      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
      await _seedDatabase(db, keyStore, crypto, seed);
      final notifService = NotificationService(
        appDatabase: db,
        notificationSink: _RecordingNotificationSink(),
        getCurrencySymbol: () => '₹',
      );
      addTearDown(notifService.dispose);

      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 2600) * 2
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

          await tester.tap(find.byKey(V3LoanPage.closeEarlyLinkKey));
          await tester.pumpAndSettle();
          expect(find.text('IF YOU CLOSE THIS 1', findRichText: true),
              findsOneWidget);
          await tester.tap(find.byKey(V3CloseEarlyPage.markClosedButtonKey));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3MarkLoansClosedSheet.confirmButtonKey));
          await tester.pumpAndSettle();

          // Last running loan: Loan-free, never Loan closed.
          expect(find.byType(V3LoanFreeCelebrationPage), findsOneWidget);
          expect(find.byType(V3LoanClosedCelebrationPage), findsNothing);
          expect(find.byKey(V3LoanFreeCelebrationPage.giveItAJobCardKey),
              findsNothing);
          await tester.tap(find.byKey(V3LoanFreeCelebrationPage.backButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('Closed · closed early'), findsOneWidget);
          expect(find.byKey(V3LoanPage.reopenButtonKey), findsOneWidget);
          await tester.tap(find.byKey(V3LoanPage.reopenButtonKey));
          await tester.pumpAndSettle();
          final reopened = (await db.getSubscriptionById('e_last_emi'))!;
          expect(reopened.isActive, isTrue);
          expect(reopened.closedHow, isNull);
          expect(reopened.closedAt, isNull);
          expect(find.byKey(V3LoanPage.reopenButtonKey), findsNothing);
        });
      } finally {
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      }
    });

    testWidgets('Reopen is hidden once the close day has passed', (tester) async {
      final fixture = V3CommitmentFixtures.loanClosedEarly();
      final closed = fixture.subscriptions.firstWhere((s) => s.id == 'e7');
      expect(
        canReopenLoanClosedEarlyOnSameDay(
          subscription: closed,
          now: fixture.now,
        ),
        isTrue,
      );
      expect(
        canReopenLoanClosedEarlyOnSameDay(
          subscription: closed,
          now: fixture.now.add(const Duration(days: 1)),
        ),
        isFalse,
      );
      await _pumpWithFixture(
        tester,
        fixture: fixture,
        home: const V3LoanPage(subscriptionId: 'e7'),
      );
      expect(find.byKey(V3LoanPage.reopenButtonKey), findsOneWidget);
    });
  });

  group('Text at 200% and tap targets', () {
    testWidgets('Close early, sheet, Loan closed and Loan-free reflow at 200% with zero clipping',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      final running = fixture.loansOverview().runningLoans;
      for (final width in <double>[320, 411, 840]) {
        await _pumpWithFixture(
          tester,
          fixture: fixture,
          home: const V3CloseEarlyPage(),
          closeEarlyPickedIds: V3CommitmentFixture.defaultCloseEarlyPickedIds,
          size: Size(width, 12000),
          textScale: 2.0,
          boldText: true,
        );
        _assertZeroClippedParagraphs(tester, tag: 'close early @$width');
        expect(tester.takeException(), isNull);

        // Every row and the button meet 44dp.
        for (final id in const ['e1', 'e7', 'e19']) {
          final size = tester.getSize(find.byKey(V3CloseEarlyPage.loanRowKey(id)));
          expect(size.height, greaterThanOrEqualTo(44), reason: '$id @$width');
        }
        final btn = tester.getSize(find.byKey(V3CloseEarlyPage.markClosedButtonKey));
        expect(btn.height, greaterThanOrEqualTo(44));

        await tester.tap(find.byKey(V3CloseEarlyPage.markClosedButtonKey));
        await tester.pumpAndSettle();
        _assertZeroClippedParagraphs(tester, tag: 'sheet @$width');
        expect(tester.takeException(), isNull);

        final closedData = computeLoanClosedCelebrationData(
          closedLoans: running.where((l) => l.subscription.id == 'e10'),
          remainingRunningLoans:
              running.where((l) => l.subscription.id != 'e10'),
          closedMonth: '2026-12',
          planStrategy: LoanPlanStrategy.smallestFirst,
        )!;
        await _pumpWithFixture(
          tester,
          fixture: fixture,
          home: V3LoanClosedCelebrationPage(data: closedData),
          size: Size(width, 1400),
          textScale: 2.0,
          boldText: true,
        );
        _assertZeroClippedParagraphs(tester, tag: 'closed @$width');
        expect(tester.takeException(), isNull);

        final freeData = _freeData(hasGoals: true);
        await _pumpWithFixture(
          tester,
          fixture: fixture,
          home: V3LoanFreeCelebrationPage(data: freeData),
          size: Size(width, 1400),
          textScale: 2.0,
          boldText: true,
        );
        _assertZeroClippedParagraphs(tester, tag: 'free @$width');
        expect(tester.takeException(), isNull);
      }
    });
  });
}
