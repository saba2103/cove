// V3.6i item 2 — savings switched on across Income: the one-time sheet's
// "Put some aside?" goal chips, the payday "Give it a job" sheet's Savings
// row, the Income page actions, and the Edit salary raise card.
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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

class _NoopSubscriptionController extends Fake
    implements SubscriptionController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

/// Live in-memory SQLite harness: Income seeded from [V3MoneyFixtures.today]
/// plus (optionally) two real savings goals, so every write goes through the
/// real Income, pay-allocation and Savings repositories.
class _LiveHarness {
  final AppDatabase db;
  final V3MoneyFixture seed;
  final _InMemoryHomeKeyStore keyStore;
  final SodiumCryptoService crypto;

  _LiveHarness._(this.db, this.seed, this.keyStore, this.crypto);

  static const String emergencyGoalId = 'goal_ef';
  static const String goaGoalId = 'goal_goa';

  static Future<_LiveHarness> create({bool withGoals = true}) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    PendingDeleteService.resetBackgroundIsolateMarkForTest();

    final seed = V3MoneyFixtures.today();
    final db = AppDatabase(NativeDatabase.memory());
    final crypto = SodiumCryptoService();
    final keyStore = _InMemoryHomeKeyStore();
    await keyStore.saveKey(seed.home.id, crypto.generateHomeKey());

    await db.into(db.localHomes).insert(seed.home);
    for (final row in seed.budgetRows) {
      await db.into(db.localBudgetMonths).insert(row);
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
    if (withGoals) {
      await db.into(db.localSavingGoals).insert(
            LocalSavingGoal(
              id: emergencyGoalId,
              homeId: seed.home.id,
              name: 'Emergency fund',
              targetAmount: 300000,
              putInBy: 'both',
              isEmergencyFund: true,
              startedOn: '2026-01-15',
              createdAt: DateTime.utc(2026, 1, 15),
              createdBy: seed.authUser.id,
              updatedAt: DateTime.utc(2026, 1, 15),
            ),
          );
      await db.into(db.localSavingGoals).insert(
            LocalSavingGoal(
              id: goaGoalId,
              homeId: seed.home.id,
              name: 'Goa trip',
              targetAmount: 80000,
              targetMonth: '2027-05',
              putInBy: 'both',
              isEmergencyFund: false,
              startedOn: '2026-10-01',
              createdAt: DateTime.utc(2026, 10, 1),
              createdBy: seed.authUser.id,
              updatedAt: DateTime.utc(2026, 10, 1),
            ),
          );
    }
    return _LiveHarness._(db, seed, keyStore, crypto);
  }

  Future<void> dispose() => db.close();

  List<Override> overrides(DateTime now) => <Override>[
        appDatabaseProvider.overrideWithValue(db),
        homeKeyStoreProvider.overrideWithValue(keyStore),
        sodiumCryptoServiceProvider.overrideWithValue(crypto),
        homeClockNowProvider.overrideWithValue(now),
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
        subscriptionControllerProvider.overrideWithValue(
          _NoopSubscriptionController(),
        ),
        listControllerProvider.overrideWithValue(_NoopListController()),
      ];
}

Widget _launcher({
  required List<Override> overrides,
  required Widget Function(BuildContext ctx) builder,
  Size size = const Size(393, 1400),
}) {
  return ProviderScope(
    overrides: overrides,
    child: MediaQuery(
      data: MediaQueryData(size: size, disableAnimations: true),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        home: V3ToastHost(
          child: Scaffold(
            backgroundColor: V3Colors.bg,
            body: Builder(builder: builder),
          ),
        ),
      ),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required DateTime now,
  required List<Override> overrides,
  required Widget home,
  Size size = const Size(393, 1400),
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2.0
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          home: V3ToastHost(
            aboveNavBar: false,
            child: Scaffold(backgroundColor: V3Colors.bg, body: home),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

/// Disposes the tree inside fake time so drift's stream-close timers flush.
Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 10));
}

const V3AddIncomeDraft _riaDraft = V3AddIncomeDraft(
  name: 'Logo for Ria’s café',
  category: 'Freelance',
  source: 'Ria’s café',
  rawAmount: '40,000',
  whose: V3IncomeWhose.you,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    V3SavingCrossings.resetTestState();
  });

  group('V3.6i item 2 — pure copy and maths', () {
    test('raise card copy and the half-of-the-raise SIP draft (486:13026)', () {
      expect(formatRaiseCardTitle(20000), 'Your pay goes up ₹20K');
      expect(
        formatRaiseCardBody(
          raise: 20000,
          startsOn: DateTime.utc(2026, 11, 1),
          referenceYear: 2026,
        ),
        'Put half, ₹10K, into a SIP from 1 Nov? You won’t miss what you never had.',
      );
      // An odd raise rounds half to whole rupees.
      expect(raiseSaveHalfAmount(15001), 7501);
      expect(raiseSaveHalfAmount(0), 0);

      final draft = buildRaiseSaveHalfSipDraft(
        raise: 20000,
        startsOn: DateTime.utc(2026, 11, 1),
      );
      expect(draft.rawAmount, '10000');
      expect(draft.startsOn, '2026-11-01');
      expect(draft.dueDay, 1);
      // A payday after the 28th keeps the default SIP due day.
      expect(
        buildRaiseSaveHalfSipDraft(
          raise: 20000,
          startsOn: DateTime.utc(2026, 10, 30),
        ).dueDay,
        kDefaultSipDueDay,
      );
    });

    test('Savings subline: "SIPs on the 25th" when every SIP shares a day', () {
      final fixture = V3SavingsFixtures.today();
      final sips = fixture.resolvedSips;
      final days = <int>{
        for (final s in sips)
          if (s.isActive && s.isScheduledInMonth('2026-11')) s.dueDay,
      };
      final expected = days.length == 1
          ? 'SIPs on the ${formatIncomeOrdinal(days.single)}'
          : 'SIPs this month';
      expect(
        formatGiveItAJobSavingsSubline(month: '2026-11', sips: sips),
        expected,
      );
      expect(expected, 'SIPs on the 25th');
      expect(
        formatGiveItAJobSavingsSubline(
          month: '2026-11',
          sips: const <ResolvedSavingSip>[],
        ),
        'SIPs this month',
      );
    });
  });

  group('V3.6i item 2 — no goals: Income looks as it does today', () {
    testWidgets('one-time sheet has no "Put some aside?" chips', (tester) async {
      final fixture = V3MoneyFixtures.today();
      await _pump(
        tester,
        now: fixture.now,
        overrides: fixture.providerOverrides(),
        home: const V3AddIncomeSheet(
          initialKind: IncomeKind.oneTime,
          initialDraft: _riaDraft,
        ),
      );
      expect(find.byKey(V3AddIncomeSheet.putAsideHeaderKey), findsNothing);
      expect(find.text('No goal'), findsNothing);
      expect(
        find.text('Pick a goal and Cove adds a one-time saving for it too.'),
        findsNothing,
      );
    });

    testWidgets('Income page keeps "Change budget" as the only action',
        (tester) async {
      final fixture = V3IncomeFixtures.today();
      await _pump(
        tester,
        now: fixture.now,
        overrides: fixture.providerOverrides(),
        home: const V3IncomePage(),
        size: const Size(393, 1600),
      );
      expect(find.byKey(V3IncomePage.giveItAJobButtonKey), findsNothing);
      expect(find.byKey(V3IncomePage.changeBudgetButtonKey), findsOneWidget);
    });
  });

  group('V3.6i item 2 — with goals (V3.6a fixtures)', () {
    testWidgets(
        'one-time sheet shows the goal chips (486:12412), monthly does not',
        (tester) async {
      final fixture = V3SavingsFixtures.today();
      final goals = fixture.goalReadModels.where((g) => !g.isClosed).toList();
      expect(goals, isNotEmpty);
      await _pump(
        tester,
        now: fixture.now,
        overrides: fixture.providerOverrides(),
        home: const V3AddIncomeSheet(
          initialKind: IncomeKind.oneTime,
          initialDraft: _riaDraft,
        ),
      );
      expect(
        find.text('PUT SOME ASIDE? · OPTIONAL'),
        findsOneWidget,
      );
      for (final g in goals) {
        expect(find.byKey(V3AddIncomeSheet.goalChipKey(g.id)), findsOneWidget);
      }
      expect(find.byKey(V3AddIncomeSheet.noGoalChipKey), findsOneWidget);
      expect(find.byKey(V3AddIncomeSheet.newGoalChipKey), findsOneWidget);
      expect(
        find.text('Pick a goal and Cove adds a one-time saving for it too.'),
        findsOneWidget,
      );

      // Switching to Every month hides the chips.
      await tester.tap(find.text('Every month'));
      await tester.pumpAndSettle();
      expect(find.byKey(V3AddIncomeSheet.putAsideHeaderKey), findsNothing);
    });

    testWidgets(
        'Give it a job sheet: Savings row 01 with "SIPs on the 25th", then 02..04, figure equals V3.6b',
        (tester) async {
      final fixture = V3SavingsFixtures.today();
      const month = '2026-10';
      final saved = fixture.savingsSource
          .savingsForMonth(month: month, now: fixture.now)
          .savedThisMonth;
      expect(saved, greaterThan(0));
      final rows = buildGiveItAJobBreakdownRows(
        month: month,
        payPlan: computePayPlan(
          regularPay: 510000,
          bills: 145907,
          loans: 139310,
          spendBudget: 50000,
          savings: saved,
          extraAllocatedPerMonth: 0,
          hasSavingsData: true,
        ),
        savingsSnapshot: MoneySavingsSnapshot(
          savedThisMonth: saved,
          savedSoFar: 0,
        ),
        loansSnapshot: const MoneyLoansSnapshot.empty(month: month),
        billsSnapshot: const MoneyBillsSnapshot.empty(month: month),
        savingsSublineOverride: formatGiveItAJobSavingsSubline(
          month: month,
          sips: fixture.resolvedSips,
        ),
      );
      expect(
        rows.map((r) => '${r.stepNumber} ${r.title}').toList(),
        <String>['01 Savings', '02 Loans', '03 Bills', '04 Spend budget'],
      );
      expect(rows.first.subtitle, 'SIPs on the 25th');
      expect(rows.first.amount, saved);

      await _pump(
        tester,
        now: fixture.now,
        overrides: fixture.providerOverrides(),
        home: const V3GiveItAJobSheet(monthOverride: month),
      );
      expect(
        find.byKey(V3GiveItAJobSheet.breakdownRowKey('Savings')),
        findsOneWidget,
      );
      expect(find.text('SIPs on the 25th', findRichText: true), findsOneWidget);
      expect(
        find.text('₹${formatCoveAmount(saved)}', findRichText: true),
        findsWidgets,
      );
      expect(find.text('01', findRichText: true), findsOneWidget);
      expect(find.text('04', findRichText: true), findsOneWidget);
      for (final g in fixture.goalReadModels.where((g) => !g.isClosed)) {
        expect(
          find.byKey(V3GiveItAJobSheet.targetChipKey(g.id)),
          findsOneWidget,
        );
      }
    });

    testWidgets('Edit salary: raise card only when the pay goes up',
        (tester) async {
      final fixture = V3SavingsFixtures.today();
      final salary = fixture.accountBase.incomes.firstWhere((i) => i.id == 'i1');
      final amounts = fixture.accountBase.incomeAmounts
          .where((a) => a.incomeId == 'i1')
          .toList();
      await _pump(
        tester,
        now: fixture.now,
        overrides: fixture.providerOverrides(),
        home: V3EditSalarySheet(income: salary, existingAmounts: amounts),
      );
      expect(find.byKey(V3EditSalarySheet.raiseCardKey), findsNothing);

      await tester.enterText(
        find.byKey(V3EditSalarySheet.amountInputKey),
        '340000',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditSalarySheet.raiseCardKey), findsOneWidget);
      expect(
        find.text('Your pay goes up ₹20K', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text(
          'Put half, ₹10K, into a SIP from 1 Nov? You won’t miss what you never had.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('Yes, save half'), findsOneWidget);

      await tester.tap(find.byKey(V3EditSalarySheet.raiseToggleKey));
      await tester.pumpAndSettle();
      expect(find.text('Not this time'), findsOneWidget);

      // A cut in pay shows no card.
      await tester.enterText(
        find.byKey(V3EditSalarySheet.amountInputKey),
        '300000',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditSalarySheet.raiseCardKey), findsNothing);
    });
  });

  group('V3.6i item 2 — live writes', () {
    testWidgets(
        'one-time income with a goal writes goalRef, an allocation and a one-time saving; Undo reverses all three',
        (tester) async {
      await loadV3GoldenAssets(tester);
      var now = DateTime(2026, 10, 21, 18, 30);
      await withClock(Clock(() => now), () async {
        final h = (await tester.runAsync(_LiveHarness.create))!;
        addTearDown(h.dispose);
        String? savedId;
        await tester.pumpWidget(
          _launcher(
            overrides: h.overrides(now),
            builder: (ctx) => Center(
              child: ElevatedButton(
                key: const ValueKey('open'),
                onPressed: () async {
                  savedId = await V3AddIncomeSheet.show(
                    context: ctx,
                    initialKind: IncomeKind.oneTime,
                    initialDraft: _riaDraft,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('open')));
        await tester.pumpAndSettle();

        final chip =
            find.byKey(V3AddIncomeSheet.goalChipKey(_LiveHarness.goaGoalId));
        await Scrollable.ensureVisible(tester.element(chip));
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pumpAndSettle();
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3AddIncomeSheet.saveButtonKey)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AddIncomeSheet.saveButtonKey));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pumpAndSettle();

        expect(savedId, isNotNull);
        final homeId = h.seed.home.id;
        final income = (await tester.runAsync(() => h.db.getIncome(savedId!)))!;
        expect(income.goalRef, _LiveHarness.goaGoalId);
        expect(income.kind, 'one_time');

        final allocs =
            (await tester.runAsync(() => h.db.getPayAllocations(homeId)))!;
        expect(allocs, hasLength(1));
        expect(allocs.single.goalRef, _LiveHarness.goaGoalId);
        expect(allocs.single.month, '2026-10');
        expect(allocs.single.amountPerMonth, 40000);
        expect(allocs.single.label, 'Goa trip');
        // Recorded, but never counted as a monthly job for regular pay.
        expect(allocs.single.status, 'ended');
        expect(
          computeExtraAllocatedForMonth(month: '2026-11', allocations: allocs),
          0,
        );

        final entries =
            (await tester.runAsync(() => h.db.getSavingEntries(homeId)))!;
        expect(entries, hasLength(1));
        expect(entries.single.goalRef, _LiveHarness.goaGoalId);
        expect(entries.single.amount, 40000);
        expect(entries.single.source, 'one_time');
        expect(entries.single.onDate, '2026-10-21');

        now = now.add(const Duration(seconds: 1));
        await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pumpAndSettle();

        expect(await tester.runAsync(() => h.db.getIncome(savedId!)), isNull);
        expect(
          await tester.runAsync(() => h.db.getPayAllocations(homeId)),
          isEmpty,
        );
        expect(
          await tester.runAsync(() => h.db.getSavingEntries(homeId)),
          isEmpty,
        );
        await _unmount(tester);
      });
    });

    testWidgets(
        'raise with "Yes, save half" saves the salary, then opens the SIP sheet with ₹10,000; nothing is written for the SIP until it is saved',
        (tester) async {
      await loadV3GoldenAssets(tester);
      final now = DateTime(2026, 10, 21, 18, 30);
      await withClock(Clock.fixed(now), () async {
        final h = (await tester.runAsync(_LiveHarness.create))!;
        addTearDown(h.dispose);
        await tester.pumpWidget(
          _launcher(
            overrides: h.overrides(now),
            builder: (ctx) => Center(
              child: ElevatedButton(
                key: const ValueKey('open'),
                onPressed: () => openEditIncome(ctx, 'i1'),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('open')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(V3EditSalarySheet.amountInputKey),
          '340000',
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3EditSalarySheet.raiseCardKey), findsOneWidget);

        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3EditSalarySheet.saveButtonKey)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditSalarySheet.saveButtonKey));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pumpAndSettle();

        final amounts =
            (await tester.runAsync(() => h.db.getIncomeAmounts('i1')))!;
        expect(amounts.map((a) => a.amount), containsAll(<double>[340000]));

        // The SIP sheet is up with half the raise.
        expect(find.byKey(V3SavingSheet.sheetKey), findsOneWidget);
        expect(find.text('New SIP'), findsOneWidget);
        expect(find.text('10,000', findRichText: true), findsWidgets);

        final subs = (await tester.runAsync(
          () => h.db.getSubscriptions(h.seed.home.id),
        ))!;
        expect(subs, isEmpty);
        expect(
          await tester.runAsync(
            () => h.db.select(h.db.localSavingPlans).get(),
          ),
          isEmpty,
        );
        await _unmount(tester);
      });
    });

    testWidgets('raise with the switch off saves only the salary',
        (tester) async {
      await loadV3GoldenAssets(tester);
      final now = DateTime(2026, 10, 21, 18, 30);
      await withClock(Clock.fixed(now), () async {
        final h = (await tester.runAsync(_LiveHarness.create))!;
        addTearDown(h.dispose);
        await tester.pumpWidget(
          _launcher(
            overrides: h.overrides(now),
            builder: (ctx) => Center(
              child: ElevatedButton(
                key: const ValueKey('open'),
                onPressed: () => openEditIncome(ctx, 'i1'),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('open')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3EditSalarySheet.amountInputKey),
          '340000',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditSalarySheet.raiseToggleKey));
        await tester.pumpAndSettle();
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3EditSalarySheet.saveButtonKey)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditSalarySheet.saveButtonKey));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(V3SavingSheet.sheetKey), findsNothing);
        expect(find.byKey(V3EditSalarySheet.sheetKey), findsNothing);
        final amounts =
            (await tester.runAsync(() => h.db.getIncomeAmounts('i1')))!;
        expect(amounts.map((a) => a.amount), contains(340000.0));
        await _unmount(tester);
      });
    });
  });
}
