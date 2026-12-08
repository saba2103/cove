import 'dart:typed_data';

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
import 'package:cove/v3/charts/v3_loans_payoff_curve.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show DebugSemanticsDumpOrder, RenderParagraph, SemanticsFlag, SemanticsNode;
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

Future<void> _pumpLoansPage(
  WidgetTester tester, {
  required V3CommitmentFixture fixture,
  List<Override> extraOverrides = const <Override>[],
  LoanPlanStrategy? loanPlanStrategy,
  int? loanExtraChip,
  Size size = const Size(393, 2200),
  double textScale = 1.0,
  bool boldText = false,
  Widget? home,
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
            loanPlanStrategy: loanPlanStrategy,
            loanExtraChip: loanExtraChip,
          ),
          ...extraOverrides,
        ],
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
            home: home ?? const V3LoansPage(),
          ),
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
  expect(
    clipped,
    isEmpty,
    reason: 'Expected zero clipped/ellipsed paragraphs in $tag, got: $clipped',
  );
}

List<String> _collectTraversalSemanticLabels(SemanticsNode root) {
  final labels = <String>[];
  void walk(SemanticsNode node) {
    if (node.isInvisible || node.flagsCollection.isHidden) return;
    final trimmed = node.label.trim();
    if (trimmed.isNotEmpty) {
      labels.add(trimmed);
    }
    for (final child in node.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      walk(child);
    }
  }

  walk(root);
  return labels;
}

V3CommitmentFixture _fixtureWithSingleSalary(
  V3CommitmentFixture base,
  double monthlySalary,
) {
  if (monthlySalary <= 0) {
    return V3CommitmentFixture(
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
      subscriptions: base.subscriptions,
      payments: base.payments,
      incomes: const <LocalIncome>[],
      incomeAmounts: const <LocalIncomeAmount>[],
      incomeReceipts: const <LocalIncomeReceipt>[],
    );
  }
  final firstIncome = base.incomes.first;
  final firstAmount = base.incomeAmounts
      .where((a) => a.incomeId == firstIncome.id)
      .first
      .copyWith(amount: monthlySalary);
  return V3CommitmentFixture(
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
    subscriptions: base.subscriptions,
    payments: base.payments,
    incomes: <LocalIncome>[firstIncome],
    incomeAmounts: <LocalIncomeAmount>[firstAmount],
    incomeReceipts: const <LocalIncomeReceipt>[],
  );
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
    V3SelectedLoanPlanStrategyNotifier.resetTestState();
  });

  group('V3LoansPage — Sections 1 to 7 from Today fixture (486:16857)', () {
    testWidgets(
        'renders header with +, LEFT TO PAY hero & curve, Share of your pay, LOAN-FREE IN, Your plan, Roll & extra chips, and Coming up',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpLoansPage(
        tester,
        fixture: fixture,
        size: const Size(393, 2400),
      );

      // 1. Header: "Loans" + round white + button, no month pill
      expect(find.text('Loans'), findsWidgets);
      expect(find.byKey(V3LoansPage.headerAddButtonKey), findsOneWidget);
      expect(find.byType(V3HeaderMonthPill), findsNothing);
      expect(find.byKey(V3LoansPage.missedLoanCardKey), findsNothing);

      // 2. White card "LEFT TO PAY": "All loans >", full hero amount, payoff curve, 3 stats
      expect(find.byKey(V3LoansPage.leftToPayCardKey), findsOneWidget);
      expect(find.text('LEFT TO PAY'), findsOneWidget);
      expect(find.byKey(V3LoansPage.allLoansButtonKey), findsOneWidget);
      expect(find.text('All loans'), findsOneWidget);

      final hero =
          tester.widget<CoveAmount>(find.byKey(V3LoansPage.heroAmountKey));
      expect(hero.amount, 2328098.0);
      expect(hero.compact, isFalse);
      expect(hero.color, V3Colors.ink);
      expect(find.text('₹23,28,098', findRichText: true), findsOneWidget);

      final curve = tester.widget<V3LoansPayoffCurve>(
        find.byKey(V3LoansPage.payoffCurveKey),
      );
      expect(curve.startLabel, 'Apr ’26');
      expect(curve.endLabel, 'Loan-free · Aug ’29');
      expect(curve.todayLabel, 'Today');
      expect(curve.todayIndex, 6);
      expect(curve.values.last, 0.0);
      expect(find.text('Apr ’26', findRichText: true), findsOneWidget);
      expect(
        find.text('Loan-free · Aug ’29', findRichText: true),
        findsOneWidget,
      );

      expect(find.text('Every month'), findsOneWidget);
      expect(find.text('₹1.39L', findRichText: true), findsOneWidget);
      expect(find.text('Paid back'), findsOneWidget);
      expect(find.text('47%'), findsOneWidget);
      expect(find.byKey(V3LoansPage.statLoansCountKey), findsOneWidget);
      expect(find.text('19'), findsOneWidget);

      // 3. Share of your pay (`27%`, `40%` marker, `0% / 40% / 60%` ticks, calm line)
      expect(find.byKey(V3LoansPage.shareOfPaySectionKey), findsOneWidget);
      expect(find.text('Share of your pay'), findsOneWidget);
      expect(find.text('27%'), findsOneWidget);
      expect(find.byKey(V3LoansPage.shareOfPayBarKey), findsOneWidget);
      expect(find.byKey(V3LoansPage.shareOfPayMarker40Key), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('40%'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
      expect(
        find.text('Under 40% is calm. You’re well under it.',
            findRichText: true),
        findsOneWidget,
      );

      // 4. LOAN-FREE IN (`Aug ’29`, `Wedding loan ends last. 34 EMIs to go.`)
      expect(find.byKey(V3LoansPage.loanFreeInSectionKey), findsOneWidget);
      expect(find.text('LOAN-FREE IN'), findsOneWidget);
      expect(find.byKey(V3LoansPage.loanFreeInReadoutKey), findsOneWidget);
      expect(find.text('Aug ’29', findRichText: true), findsOneWidget);
      expect(
        find.text('Wedding loan ends last. 34 EMIs to go.', findRichText: true),
        findsOneWidget,
      );

      // 5. Your plan (`Smallest first` selected, `Costliest first` disabled)
      expect(find.byKey(V3LoansPage.yourPlanSectionKey), findsOneWidget);
      expect(find.text('Your plan'), findsOneWidget);
      expect(find.byKey(V3LoansPage.smallestFirstCardKey), findsOneWidget);
      expect(find.text('Smallest first'), findsOneWidget);
      expect(
        find.text('AC instalment closes first, Dec ’26.', findRichText: true),
        findsOneWidget,
      );
      expect(find.byKey(V3LoansPage.costliestFirstCardKey), findsOneWidget);
      expect(find.text('Costliest first'), findsOneWidget);
      expect(
        find.text('Least interest. Add each loan’s rate to see it.',
            findRichText: true),
        findsOneWidget,
      );

      // 6. ROLL EACH CLOSED EMI INTO THE NEXT LOAN + PAY A BIT MORE chips
      expect(
        find.text('ROLL EACH CLOSED EMI INTO THE NEXT LOAN'),
        findsOneWidget,
      );
      expect(find.text('Mar ’28', findRichText: true), findsOneWidget);
      expect(
        find.text('17 months sooner', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Loan-free by then, paying the same ₹1.39L a month.',
            findRichText: true),
        findsOneWidget,
      );
      expect(find.text('PAY A BIT MORE'), findsOneWidget);
      for (final extra in kLoanPlanExtraOptions) {
        expect(find.byKey(V3LoansPage.extraChipKey(extra)), findsOneWidget);
      }
      expect(find.text('No extra'), findsOneWidget);
      expect(find.text('+₹2K', findRichText: true), findsOneWidget);
      expect(find.text('+₹5K', findRichText: true), findsOneWidget);
      expect(find.text('+₹10K', findRichText: true), findsOneWidget);

      // 7. Coming up (`22 OCT · TOMORROW` with `₹5,274`, `AC instalment`, `Merchant loan`, `25 OCT` `Wedding loan`)
      expect(find.byKey(V3LoansPage.comingUpSectionKey), findsOneWidget);
      expect(find.text('Coming up'), findsOneWidget);
      expect(
        find.text('22 OCT · TOMORROW', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('₹5,274', findRichText: true), findsOneWidget);
      expect(find.text('AC instalment'), findsOneWidget);
      expect(find.text('Merchant EMI · Bajaj Finserv'), findsOneWidget);
      expect(find.text('₹3,974', findRichText: true), findsOneWidget);
      expect(find.text('Merchant loan'), findsOneWidget);
      expect(find.text('Merchant EMI · Paytm'), findsOneWidget);
      expect(find.text('₹1,300', findRichText: true), findsOneWidget);

      expect(find.text('25 OCT', findRichText: true), findsOneWidget);
      expect(find.text('Wedding loan'), findsOneWidget);
      expect(find.text('Bank loan · Cred'), findsOneWidget);
      expect(find.text('₹25,201', findRichText: true), findsOneWidget);
    });
  });

  group('V3LoansPage — Share of your pay bands & zero regular pay (V3.4e #3)',
      () {
    testWidgets(
        'renders close-to-40%, past-40% (burnt bar), and Unknown when regular pay is zero',
        (tester) async {
      final base = V3CommitmentFixtures.today();

      // 1. Close to 40% (`1,39,310 / 3,90,000 = 36%`)
      await _pumpLoansPage(
        tester,
        fixture: _fixtureWithSingleSalary(base, 390000),
        size: const Size(393, 1800),
      );
      expect(find.text('36%'), findsOneWidget);
      expect(
        find.text('Under 40% is calm. You’re close to it.',
            findRichText: true),
        findsOneWidget,
      );

      // 2. Past 40% (`1,39,310 / 3,00,000 = 46%`, burnt bar + warning line)
      await _pumpLoansPage(
        tester,
        fixture: _fixtureWithSingleSalary(base, 300000),
        size: const Size(393, 1800),
      );
      expect(find.text('46%'), findsOneWidget);
      expect(
        find.text('Past 40%, lenders get careful. Worth slowing down.',
            findRichText: true),
        findsOneWidget,
      );

      // 3. Regular pay == 0 -> "Unknown", no status line crash or NaN
      await _pumpLoansPage(
        tester,
        fixture: _fixtureWithSingleSalary(base, 0),
        size: const Size(393, 1800),
      );
      expect(find.text('Unknown'), findsOneWidget);
    });
  });

  group(
      'V3LoansPage — Plan controls recomputation, Costliest first guard & preference, zero DB writes',
      () {
    testWidgets(
        'disables Costliest first when rates are missing; enables and persists preference when all running loans have rates',
        (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        // 1. Missing rates -> Costliest first disabled (`SemanticsFlag.isEnabled == false`)
        final missingRates = V3CommitmentFixtures.today();
        await _pumpLoansPage(
          tester,
          fixture: missingRates,
          size: const Size(393, 2200),
        );

        final costliestDisabledSemantics = tester
            .getSemantics(find.byKey(V3LoansPage.costliestFirstCardKey))
            .getSemanticsData();
        // ignore: deprecated_member_use
        expect(
          // ignore: deprecated_member_use
          costliestDisabledSemantics.hasFlag(SemanticsFlag.isEnabled),
          isFalse,
        );

        await tester.tap(find.byKey(V3LoansPage.costliestFirstCardKey));
        await tester.pumpAndSettle();

        final smallestSemantics = tester
            .getSemantics(find.byKey(V3LoansPage.smallestFirstCardKey))
            .getSemanticsData();
        // ignore: deprecated_member_use
        expect(smallestSemantics.hasFlag(SemanticsFlag.isChecked), isTrue);

        // 2. All loans rated -> Costliest first enabled, selectable, persisted in SharedPreferences
        final allRated = V3CommitmentFixtures.withAllLoanInterestRates(
          V3CommitmentFixtures.today(),
        );
        await _pumpLoansPage(
          tester,
          fixture: allRated,
          size: const Size(393, 2200),
        );

        final costliestEnabledSemantics = tester
            .getSemantics(find.byKey(V3LoansPage.costliestFirstCardKey))
            .getSemanticsData();
        // ignore: deprecated_member_use
        expect(
          // ignore: deprecated_member_use
          costliestEnabledSemantics.hasFlag(SemanticsFlag.isEnabled),
          isTrue,
        );

        await tester.tap(find.byKey(V3LoansPage.costliestFirstCardKey));
        await tester.pumpAndSettle();

        final afterTapCostliest = tester
            .getSemantics(find.byKey(V3LoansPage.costliestFirstCardKey))
            .getSemanticsData();
        // ignore: deprecated_member_use
        expect(afterTapCostliest.hasFlag(SemanticsFlag.isChecked), isTrue);

        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString(
            '${V3SelectedLoanPlanStrategyNotifier.prefKeyPrefix}${allRated.home.id}',
          ),
          equals(LoanPlanStrategy.costliestFirst.name),
        );

        // Clear in-memory cache and re-pump -> hydrates `costliestFirst` from SharedPreferences
        V3SelectedLoanPlanStrategyNotifier.resetTestState();
        await _pumpLoansPage(
          tester,
          fixture: allRated,
          size: const Size(393, 2200),
        );
        final rehydratedSemantics = tester
            .getSemantics(find.byKey(V3LoansPage.costliestFirstCardKey))
            .getSemanticsData();
        // ignore: deprecated_member_use
        expect(rehydratedSemantics.hasFlag(SemanticsFlag.isChecked), isTrue);
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets(
        'live SQLite: extra chips (+₹2K, +₹5K, +₹10K, No extra) recompute month and sooner count live while writing nothing to SQLite or outbox',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final seed = V3CommitmentFixtures.today();
      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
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

      final subsBefore = await db.select(db.localSubscriptions).get();
      final paysBefore = await db.select(db.localCommitmentPayments).get();
      final outboxBefore = await db.select(db.localOutboxEvents).get();

      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 2400) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      try {
        await withClock(Clock.fixed(seed.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: <Override>[
                appDatabaseProvider.overrideWithValue(db),
                homeKeyStoreProvider.overrideWithValue(keyStore),
                sodiumCryptoServiceProvider.overrideWithValue(crypto),
                homeClockNowProvider.overrideWithValue(seed.now),
                homeTimeZoneOffsetProvider.overrideWithValue(null),
                v3ShellProvider.overrideWith(() => _FixedShellFlag(true)),
                activeHomeIdProvider
                    .overrideWith(() => _FixedHomeId(seed.home.id)),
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
                expenseControllerProvider
                    .overrideWithValue(_NoopExpenseController()),
                listControllerProvider.overrideWithValue(_NoopListController()),
              ],
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildV3GoldenTheme(),
                home: const V3LoansPage(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Default `No extra`: `Mar ’28`, `17 months sooner`
          expect(find.text('Mar ’28', findRichText: true), findsOneWidget);
          expect(
            find.text('17 months sooner', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.text('Loan-free by then, paying the same ₹1.39L a month.',
                findRichText: true),
            findsOneWidget,
          );

          // Tap `+₹10K` -> recomputes live to `Feb ’28`, `18 months sooner`
          await tester.tap(find.byKey(V3LoansPage.extraChipKey(10000)));
          await tester.pumpAndSettle();

          expect(find.text('Feb ’28', findRichText: true), findsOneWidget);
          expect(
            find.text('18 months sooner', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.textContaining('+₹10K a month: loan-free', findRichText: true),
            findsOneWidget,
          );

          // Tap `+₹5K` -> updates live
          await tester.tap(find.byKey(V3LoansPage.extraChipKey(5000)));
          await tester.pumpAndSettle();
          expect(
            find.textContaining('+₹5K a month: loan-free', findRichText: true),
            findsOneWidget,
          );

          // Tap `No extra` -> returns to `Mar ’28`, `17 months sooner`
          await tester.tap(find.byKey(V3LoansPage.extraChipKey(0)));
          await tester.pumpAndSettle();
          expect(find.text('Mar ’28', findRichText: true), findsOneWidget);
          expect(
            find.text('Loan-free by then, paying the same ₹1.39L a month.',
                findRichText: true),
            findsOneWidget,
          );

          // Zero stored rows or outbox events touched!
          final subsAfter = await db.select(db.localSubscriptions).get();
          final paysAfter = await db.select(db.localCommitmentPayments).get();
          final outboxAfter = await db.select(db.localOutboxEvents).get();
          expect(subsAfter, equals(subsBefore));
          expect(paysAfter, equals(paysBefore));
          expect(outboxAfter, equals(outboxBefore));
        });
      } finally {
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      }
    });
  });

  group('V3LoansPage — Missed-EMI card both ways & one-nudge rule (V3.4e #8)',
      () {
    testWidgets(
        'live SQLite: "Mark it paid" writes payment via V3.4a with Undo, and "Remind me tonight" schedules 9 PM notification with toast',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final seed = V3CommitmentFixtures.missedPayment();
      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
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
              overrides: <Override>[
                appDatabaseProvider.overrideWithValue(db),
                homeKeyStoreProvider.overrideWithValue(keyStore),
                sodiumCryptoServiceProvider.overrideWithValue(crypto),
                notificationServiceProvider.overrideWithValue(notifService),
                homeClockNowProvider.overrideWithValue(seed.now),
                homeTimeZoneOffsetProvider.overrideWithValue(null),
                v3ShellProvider.overrideWith(() => _FixedShellFlag(true)),
                activeHomeIdProvider
                    .overrideWith(() => _FixedHomeId(seed.home.id)),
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
                expenseControllerProvider
                    .overrideWithValue(_NoopExpenseController()),
                listControllerProvider.overrideWithValue(_NoopListController()),
              ],
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildV3GoldenTheme(),
                home: const V3ToastHost(
                  autoDismiss: false,
                  child: V3LoansPage(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Verify exact missed-EMI card copy (`486:21387`)
          expect(find.byKey(V3LoansPage.missedLoanCardKey), findsOneWidget);
          expect(
            find.text('Missed ₹25,201 for Wedding loan', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.text('Due Sun 25 Oct. Pay it today, then mark it paid.',
                findRichText: true),
            findsOneWidget,
          );

          // 1. "Remind me tonight" -> schedules 21:00 notification + "Cove reminds you at 9 PM"
          await tester
              .tap(find.byKey(V3LoansPage.missedRemindTonightButtonKey));
          await tester.pumpAndSettle();

          expect(sink.scheduled, hasLength(1));
          expect(
            sink.scheduled.single.scheduledAt,
            equals(DateTime(2026, 10, 26, kMissedPaymentTonightReminderHour)),
          );
          expect(sink.scheduled.single.notification.title, 'Wedding loan');
          expect(
            find.text(composeMissedPaymentTonightToastMessage()),
            findsOneWidget,
          );

          // 2. "Mark it paid" -> opens Did you pay sheet, "Yes, I paid it" writes payment record, hides missed card, updates hero, shows Undo
          await tester.tap(find.byKey(V3LoansPage.missedMarkPaidButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);

          await tester.tap(find.byKey(V3DidYouPaySheet.yesButtonKey));
          await tester.pumpAndSettle();

          expect(find.byKey(V3LoansPage.missedLoanCardKey), findsNothing);
          expect(find.textContaining('Saved.'), findsOneWidget);
          expect(find.text('Undo'), findsOneWidget);

          final heroAfterPay =
              tester.widget<CoveAmount>(find.byKey(V3LoansPage.heroAmountKey));
          expect(heroAfterPay.amount, 2322824.0 - 25201.0);

          final weddingPayRows = await (db.select(db.localCommitmentPayments)
                ..where((t) => t.subscriptionId.equals('e1')))
              .get();
          expect(
            weddingPayRows.any((r) => r.dueOn == '2026-10-25'),
            isTrue,
          );

          // 3. Tap "Undo" -> reverses payment record and restores missed card!
          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();

          expect(find.byKey(V3LoansPage.missedLoanCardKey), findsOneWidget);
          expect(
            find.text('Missed ₹25,201 for Wedding loan', findRichText: true),
            findsOneWidget,
          );
          final heroAfterUndo =
              tester.widget<CoveAmount>(find.byKey(V3LoansPage.heroAmountKey));
          expect(heroAfterUndo.amount, 2322824.0);
        });
      } finally {
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(db.close);
      }
    });

    testWidgets(
        'enforces one nudge at a time: shows oldest missed by-you loan with +1 more, ignores auto-debit and partner-only missed loans',
        (tester) async {
      final missedBase = V3CommitmentFixtures.missedPayment();

      // 1. Two missed manual by-you loans (`AC instalment` due 22 Oct + `Wedding loan` due 25 Oct):
      // remove the 22 Oct payment for `e10` (`AC instalment`) and roll back its nextBillingDate.
      final twoMissedSubs = missedBase.subscriptions.map((s) {
        if (s.id == 'e10') {
          return s.copyWith(
            nextBillingDate: DateTime(2026, 10, 22),
            paidInstallments: const Value<int?>(9),
          );
        }
        return s;
      }).toList(growable: false);
      final twoMissedPayments = missedBase.payments
          .where((p) => !(p.subscriptionId == 'e10' && p.dueOn == '2026-10-22'))
          .toList(growable: false);
      final twoMissedFixture = V3CommitmentFixture(
        scenario: V3CommitmentScenario.missedPayment,
        now: missedBase.now,
        activeMonth: missedBase.activeMonth,
        home: missedBase.home,
        authUser: missedBase.authUser,
        viewerProfile: missedBase.viewerProfile,
        partnerProfile: missedBase.partnerProfile,
        hasPartner: missedBase.hasPartner,
        viewerAvatar: missedBase.viewerAvatar,
        partnerAvatar: missedBase.partnerAvatar,
        budgetRows: missedBase.budgetRows,
        expenses: missedBase.expenses,
        subscriptions: twoMissedSubs,
        payments: twoMissedPayments,
        incomes: missedBase.incomes,
        incomeAmounts: missedBase.incomeAmounts,
        incomeReceipts: missedBase.incomeReceipts,
      );

      await _pumpLoansPage(
        tester,
        fixture: twoMissedFixture,
        size: const Size(393, 1800),
      );
      // At most ONE missed card on top, showing the oldest (`AC instalment`, 22 Oct) + `· +1 more`
      expect(find.byKey(V3LoansPage.missedLoanCardKey), findsOneWidget);
      expect(
        find.text('Missed ₹3,974 for AC instalment · +1 more',
            findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Due Thu 22 Oct. Pay it today, then mark it paid.',
            findRichText: true),
        findsOneWidget,
      );

      // 2. Partner-only (`ancy`) or `auto` missed loan -> zero missed cards for `You`
      final partnerAndAutoSubs = missedBase.subscriptions.map((s) {
        if (s.id == 'e1') {
          // V3.15a: the payer's id decides, the word follows it.
          return s.copyWith(
            whoPays: Value<String?>(CommitmentWhoPays.ancy.wireValue),
            paidBy: const Value<String?>(V3CommitmentFixture.partnerUserId),
          );
        }
        if (s.id == 'e2') {
          // `Moneyview` is `auto`: even if nextBillingDate is in the past, it is auto, never a manual missed nudge!
          return s.copyWith(nextBillingDate: DateTime(2026, 10, 3));
        }
        return s;
      }).toList(growable: false);
      final partnerAndAutoFixture = V3CommitmentFixture(
        scenario: V3CommitmentScenario.missedPayment,
        now: missedBase.now,
        activeMonth: missedBase.activeMonth,
        home: missedBase.home,
        authUser: missedBase.authUser,
        viewerProfile: missedBase.viewerProfile,
        partnerProfile: missedBase.partnerProfile,
        hasPartner: missedBase.hasPartner,
        viewerAvatar: missedBase.viewerAvatar,
        partnerAvatar: missedBase.partnerAvatar,
        budgetRows: missedBase.budgetRows,
        expenses: missedBase.expenses,
        subscriptions: partnerAndAutoSubs,
        payments: missedBase.payments
            .where((p) => !(p.subscriptionId == 'e2' && p.dueOn == '2026-10-03'))
            .toList(growable: false),
        incomes: missedBase.incomes,
        incomeAmounts: missedBase.incomeAmounts,
        incomeReceipts: missedBase.incomeReceipts,
      );

      await _pumpLoansPage(
        tester,
        fixture: partnerAndAutoFixture,
        size: const Size(393, 1800),
      );
      expect(find.byKey(V3LoansPage.missedLoanCardKey), findsNothing);
    });
  });

  group(
      'V3LoansPage — Canonical five states & edge fixtures (Day one, Over budget, Month end, Last EMI, Closed early, Partner only)',
      () {
    testWidgets(
        'Day one (486:35826) & noLoans render exact handoff copy with the loans illustration',
        (tester) async {
      for (final fixture in <V3CommitmentFixture>[
        V3CommitmentFixtures.dayOne(),
        V3CommitmentFixtures.noLoans(),
      ]) {
        await _pumpLoansPage(
          tester,
          fixture: fixture,
          size: const Size(393, 950),
        );

        expect(find.text('Loans'), findsOneWidget);
        expect(find.byKey(V3LoansPage.headerAddButtonKey), findsNothing);
        expect(find.byKey(V3LoansPage.dayOneBodyKey), findsOneWidget);
        // V3.9b: the Day one picture is the loans illustration.
        expect(
          find.byWidgetPredicate((w) => w is V3Illustration && w.name == V3Art.loans),
          findsOneWidget,
        );

        expect(find.text('See the day you’re loan-free'), findsOneWidget);
        expect(
          find.text(
            'Add each loan once: the EMI and how many are left. Cove works out the rest.',
          ),
          findsOneWidget,
        );
        expect(find.text('START HERE'), findsOneWidget);
        expect(find.byKey(V3LoansPage.dayOneStepKey(1)), findsOneWidget);
        expect(find.text('Add a bank loan'), findsOneWidget);
        expect(find.text('Car, home, personal, education.'), findsOneWidget);
        expect(find.byKey(V3LoansPage.dayOneStepKey(2)), findsOneWidget);
        expect(find.text('Add a card EMI'), findsOneWidget);
        expect(find.text('Phones, laptops, no-cost EMIs.'), findsOneWidget);
        expect(find.text('No account numbers. Ever.'), findsOneWidget);
      }
    });

    testWidgets(
        'renders Over budget, Month end, Loan on last EMI ("1 EMI to go."), Loan closed early (16 loans), and Ancy’s loans only',
        (tester) async {
      // Over budget (`Fri 30 Oct 2026`): October EMIs all paid -> "Nothing else due in October."
      await _pumpLoansPage(
        tester,
        fixture: V3CommitmentFixtures.overBudget(),
        size: const Size(393, 2200),
      );
      expect(find.byKey(V3LoansPage.leftToPayCardKey), findsOneWidget);
      expect(find.text('Nothing else due in October.'), findsOneWidget);

      // Month end (`Sun 1 Nov 2026`): fresh November Coming up groups (`2 NOV · TOMORROW`)
      await _pumpLoansPage(
        tester,
        fixture: V3CommitmentFixtures.monthEnd(),
        size: const Size(393, 2400),
      );
      expect(find.text('2 NOV · TOMORROW', findRichText: true), findsOneWidget);

      // Loan on last EMI (`1` loan, singular `"1 EMI to go."`)
      await _pumpLoansPage(
        tester,
        fixture: V3CommitmentFixtures.loanOnLastEmi(),
        size: const Size(393, 2200),
      );
      expect(
        find.text('AC instalment ends last. 1 EMI to go.', findRichText: true),
        findsOneWidget,
      );

      // Loan closed early (`16` running loans, `₹21,20,098` left to pay)
      await _pumpLoansPage(
        tester,
        fixture: V3CommitmentFixtures.loanClosedEarly(),
        size: const Size(393, 2200),
      );
      final closedEarlyHero =
          tester.widget<CoveAmount>(find.byKey(V3LoansPage.heroAmountKey));
      expect(closedEarlyHero.amount, 2120098.0);
      expect(find.text('16'), findsOneWidget);

      // Ancy's loans only (`3` running loans, no missed card for viewer)
      await _pumpLoansPage(
        tester,
        fixture: V3CommitmentFixtures.ancysLoansOnly(),
        size: const Size(393, 2200),
      );
      expect(find.byKey(V3LoansPage.missedLoanCardKey), findsNothing);
      expect(find.text('3'), findsWidgets);
    });
  });

  group('V3LoansPage — Navigation & callbacks (+, All loans >, Coming up row, Day one)',
      () {
    testWidgets(
        'opens V3LoanSheet from + in both debug and release modes and invokes callbacks when supplied',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpLoansPage(
        tester,
        fixture: fixture,
        size: const Size(393, 2400),
      );

      // 1. Header `+` -> opens live V3LoanSheet (`V3.4h`) and closes cleanly when untouched
      await tester.tap(find.byKey(V3LoansPage.headerAddButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3LoanSheet.sheetKey), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(V3LoanSheet.sheetKey), findsNothing);

      // 2. "All loans >" -> pushes V3AllLoansPage (V3.4f) and pops back cleanly
      await tester.tap(find.byKey(V3LoansPage.allLoansButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3AllLoansPage), findsOneWidget);
      await tester.tap(find.byKey(V3AllLoansPage.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3AllLoansPage), findsNothing);

      // 3. Coming up row -> pushes V3LoanPage (V3.4g) and pops back cleanly
      await tester.tap(find.byKey(V3LoansPage.loanRowKey('e10')));
      await tester.pumpAndSettle();
      expect(find.byType(V3LoanView), findsOneWidget);
      await tester.tap(find.byKey(V3ItemSheet.closeKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3LoanView), findsNothing);

      // 4. Release mode (`isDebugBuildOverride: false`): live V3LoanSheet opens (not a debug stub)
      await _pumpLoansPage(
        tester,
        fixture: fixture,
        size: const Size(393, 2400),
        home: const V3LoansPage(isDebugBuildOverride: false),
      );
      await tester.tap(find.byKey(V3LoansPage.headerAddButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3LoanSheet.sheetKey), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(V3LoanSheet.sheetKey), findsNothing);

      // 5. Day-one step callbacks pass exact CommitmentLoanType (`bank` & `cardEmi`)
      final tappedKinds = <CommitmentLoanType>[];
      await _pumpLoansPage(
        tester,
        fixture: V3CommitmentFixtures.dayOne(),
        size: const Size(393, 950),
        home: V3LoansPage(onOpenAddLoan: tappedKinds.add),
      );
      await tester.tap(find.byKey(V3LoansPage.dayOneStepKey(1)));
      await tester.pump();
      await tester.tap(find.byKey(V3LoansPage.dayOneStepKey(2)));
      await tester.pump();
      expect(
        tappedKinds,
        equals(<CommitmentLoanType>[
          CommitmentLoanType.bank,
          CommitmentLoanType.cardEmi,
        ]),
      );
    });
  });

  group(
      'V3LoansPage — 200% text scaling, Bold Text, tap targets & screen-reader traversal order',
      () {
    testWidgets(
        'renders Today, Missed a payment, and Day one at 200% text scale + Bold Text across 320 / 411 / 840dp with zero overflow or clipped text',
        (tester) async {
      final scenarios = <(String, V3CommitmentFixture)>[
        ('today', V3CommitmentFixtures.today()),
        ('missed', V3CommitmentFixtures.missedPayment()),
        ('day_one', V3CommitmentFixtures.dayOne()),
      ];
      const widths = <double>[320, 411, 840];

      for (final (name, fixture) in scenarios) {
        for (final width in widths) {
          await _pumpLoansPage(
            tester,
            fixture: fixture,
            size: Size(width, 3600),
            textScale: 2.0,
            boldText: true,
          );
          expect(tester.takeException(), isNull);
          _assertZeroClippedParagraphs(
            tester,
            tag: '$name@${width.toInt()}dp@2.0x',
          );
        }
      }
    });

    testWidgets(
        'enforces >= 44x44dp tap targets and logical OrdinalSortKey screen-reader order',
        (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        final baseMissed = V3CommitmentFixtures.missedPayment();
        // Move `e15` (`Merchant loan`) to `28 Oct` so both the Missed card and a Coming up row render simultaneously.
        final withUpcomingSubs = baseMissed.subscriptions.map((s) {
          if (s.id == 'e15') {
            return s.copyWith(
              dueDay: const Value<int?>(28),
              nextBillingDate: DateTime(2026, 10, 28),
              paidInstallments: const Value<int?>(20),
            );
          }
          return s;
        }).toList(growable: false);
        final withUpcomingPayments = baseMissed.payments
            .where((p) => !(p.subscriptionId == 'e15' && p.dueOn.startsWith('2026-10')))
            .toList(growable: false);
        final fixture = V3CommitmentFixture(
          scenario: baseMissed.scenario,
          now: baseMissed.now,
          activeMonth: baseMissed.activeMonth,
          home: baseMissed.home,
          authUser: baseMissed.authUser,
          viewerProfile: baseMissed.viewerProfile,
          partnerProfile: baseMissed.partnerProfile,
          hasPartner: baseMissed.hasPartner,
          viewerAvatar: baseMissed.viewerAvatar,
          partnerAvatar: baseMissed.partnerAvatar,
          budgetRows: baseMissed.budgetRows,
          expenses: baseMissed.expenses,
          subscriptions: withUpcomingSubs,
          payments: withUpcomingPayments,
          incomes: baseMissed.incomes,
          incomeAmounts: baseMissed.incomeAmounts,
          incomeReceipts: baseMissed.incomeReceipts,
        );
        await _pumpLoansPage(
          tester,
          fixture: fixture,
          size: const Size(393, 2500),
        );

        // Verify >= 44x44dp tap targets across all interactive controls
        final interactiveFinders = <Finder>[
          find.byKey(V3LoansPage.headerAddButtonKey),
          find.byKey(V3LoansPage.missedMarkPaidButtonKey),
          find.byKey(V3LoansPage.missedRemindTonightButtonKey),
          find.byKey(V3LoansPage.allLoansButtonKey),
          find.byKey(V3LoansPage.smallestFirstCardKey),
          find.byKey(V3LoansPage.costliestFirstCardKey),
          for (final extra in kLoanPlanExtraOptions)
            find.byKey(V3LoansPage.extraChipKey(extra)),
          find.byKey(V3LoansPage.loanRowKey('e15')),
        ];
        for (final finder in interactiveFinders) {
          final size = tester.getSize(finder);
          expect(
            size.width,
            greaterThanOrEqualTo(44.0),
            reason: 'Width < 44dp for $finder ($size)',
          );
          expect(
            size.height,
            greaterThanOrEqualTo(44.0),
            reason: 'Height < 44dp for $finder ($size)',
          );
        }

        // Verify screen-reader traversal order (`OrdinalSortKey` 1..7 -> 20)
        var rootNode = tester.getSemantics(find.byKey(V3LoansPage.pageKey));
        while (rootNode.parent != null) {
          rootNode = rootNode.parent!;
        }
        final labels = _collectTraversalSemanticLabels(rootNode);

        int idxOf(String needle) =>
            labels.indexWhere((l) => l.contains(needle));

        final headerIdx = idxOf('Loans');
        final missedIdx = idxOf('Missed ₹25,201 for Wedding loan');
        final leftToPayIdx = idxOf('Left to pay, ₹');
        final shareIdx = idxOf('Share of your pay');
        final loanFreeIdx = idxOf('LOAN-FREE IN');
        final planIdx = idxOf('Your plan');
        final comingUpIdx = idxOf('Coming up');
        final navIdx = idxOf('Money');

        expect(headerIdx, greaterThanOrEqualTo(0));
        expect(missedIdx, greaterThan(headerIdx));
        expect(leftToPayIdx, greaterThan(missedIdx));
        expect(shareIdx, greaterThan(leftToPayIdx));
        expect(loanFreeIdx, greaterThan(shareIdx));
        expect(planIdx, greaterThan(loanFreeIdx));
        expect(comingUpIdx, greaterThan(planIdx));
        expect(navIdx, greaterThan(comingUpIdx));
      } finally {
        semanticsHandle.dispose();
      }
    });
  });
}
