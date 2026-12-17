import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/auth/auth_controller.dart';
import '../../sync/db/app_database.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_fixtures.dart';
import '../money/money_sources.dart';
import '../widgets/v3_avatar_stack.dart';
import 'account_maths.dart';

/// All 11 deterministic account scenarios required by `V3.5a` item 6 & Rule 5:
/// - Five canonical household states: [today] (the household in the frames),
///   [dayOne], [missedPayment], [overBudget], [monthEnd].
/// - Six account-specific states: [none], [oneCardOnly], [oneBankOnly],
///   [cardWithNoSpendsYet] (`"Nothing yet"`), [statementIn], [statementNotIn].
enum V3AccountScenario {
  today,
  dayOne,
  missedPayment,
  overBudget,
  monthEnd,
  none,
  oneCardOnly,
  oneBankOnly,
  cardWithNoSpendsYet,
  statementIn,
  statementNotIn,
}

/// Complete schema-v18 deterministic fixture dataset for Accounts, Cards,
/// Statement Checks, Spends, Commitments, and Incomes (`V3.5a` item 6).
@immutable
class V3AccountFixture {
  static const String homeId = V3CommitmentFixture.homeId;
  static const String viewerUserId = V3CommitmentFixture.viewerUserId;
  static const String partnerUserId = V3CommitmentFixture.partnerUserId;

  static const String bank7781Id = 'bank_7781';
  static const String bank2290Id = 'bank_2290';
  static const String cardRegaliaId = 'k1';
  static const String cardAmexId = 'k2';
  static const String cardSbiId = 'k3';
  static const String cardAmazonIciciId = 'k4';
  static const String cardMillenniaId = 'k5';
  static const String cardIndusIndId = 'k6';
  static const String cardFutureStmtId = 'k_future_stmt';

  final V3AccountScenario scenario;
  final V3CommitmentFixture base;
  final List<LocalAccount> accounts;
  final List<LocalStatementCheck> statementChecks;
  final List<LocalExpense> expenses;
  final List<LocalSubscription> subscriptions;
  final List<LocalCommitmentPayment> payments;
  final List<LocalIncome> incomes;
  final List<LocalIncomeAmount> incomeAmounts;
  final List<LocalIncomeReceipt> incomeReceipts;

  V3AccountFixture({
    required this.scenario,
    required this.base,
    required List<LocalAccount> accounts,
    required List<LocalStatementCheck> statementChecks,
    required List<LocalExpense> expenses,
    required List<LocalSubscription> subscriptions,
    required List<LocalCommitmentPayment> payments,
    required List<LocalIncome> incomes,
    required List<LocalIncomeAmount> incomeAmounts,
    required List<LocalIncomeReceipt> incomeReceipts,
  })  : accounts = List<LocalAccount>.unmodifiable(accounts),
        statementChecks =
            List<LocalStatementCheck>.unmodifiable(statementChecks),
        expenses = List<LocalExpense>.unmodifiable(expenses),
        subscriptions = List<LocalSubscription>.unmodifiable(subscriptions),
        payments = List<LocalCommitmentPayment>.unmodifiable(payments),
        incomes = List<LocalIncome>.unmodifiable(incomes),
        incomeAmounts = List<LocalIncomeAmount>.unmodifiable(incomeAmounts),
        incomeReceipts = List<LocalIncomeReceipt>.unmodifiable(incomeReceipts);

  DateTime get now => base.now;
  String get activeMonth => base.activeMonth;
  LocalHome get home => base.home;
  CoveUser get authUser => base.authUser;
  bool get hasPartner => base.hasPartner;
  V3AvatarPerson get viewerAvatar => base.viewerAvatar;
  V3AvatarPerson? get partnerAvatar => base.partnerAvatar;

  LocalAccount? accountById(String id) {
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// Self-contained Riverpod [Override]s for isolated unit, widget, and golden
  /// tests across `V3.5a`..`V3.5g`.
  List<Override> providerOverrides({
    bool v3ShellEnabled = true,
    String? selectedMonth,
    List<MoneyGoalSummary> savingsGoals = const <MoneyGoalSummary>[],
    Set<String> pendingDeleteAccountIds = const <String>{},
    Set<String> pendingDeleteExpenseIds = const <String>{},
    Set<String> pendingDeleteCommitmentIds = const <String>{},
  }) {
    final adaptedBase = V3CommitmentFixture(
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
      expenses: pendingDeleteExpenseIds.isEmpty
          ? expenses
          : expenses
              .where((e) => !pendingDeleteExpenseIds.contains(e.id))
              .toList(growable: false),
      subscriptions: subscriptions,
      payments: payments,
      incomes: incomes,
      incomeAmounts: incomeAmounts,
      incomeReceipts: incomeReceipts,
    );

    return adaptedBase.providerOverrides(
      v3ShellEnabled: v3ShellEnabled,
      selectedMonth: selectedMonth,
      savingsGoals: savingsGoals,
      accounts: accounts,
      statementChecks: statementChecks,
      pendingDeleteExpenseIds: pendingDeleteExpenseIds,
      pendingDeleteCommitmentIds: pendingDeleteCommitmentIds,
      pendingDeleteAccountIds: pendingDeleteAccountIds,
    );
  }
}

/// Deterministic fixture factory for schema v18 accounts & cards (`V3.5a`
/// item 6 & Rule 5).
abstract final class V3AccountFixtures {
  static V3AccountFixture forScenario(V3AccountScenario scenario) {
    return switch (scenario) {
      V3AccountScenario.today => today(),
      V3AccountScenario.dayOne => dayOne(),
      V3AccountScenario.missedPayment => missedPayment(),
      V3AccountScenario.overBudget => overBudget(),
      V3AccountScenario.monthEnd => monthEnd(),
      V3AccountScenario.none => none(),
      V3AccountScenario.oneCardOnly => oneCardOnly(),
      V3AccountScenario.oneBankOnly => oneBankOnly(),
      V3AccountScenario.cardWithNoSpendsYet => cardWithNoSpendsYet(),
      V3AccountScenario.statementIn => statementIn(),
      V3AccountScenario.statementNotIn => statementNotIn(),
    };
  }

  /// The five canonical household states required on every v3 page (`Rule 5`).
  static List<V3AccountFixture> allFiveStates() => <V3AccountFixture>[
        today(),
        dayOne(),
        missedPayment(),
        overBudget(),
        monthEnd(),
      ];

  /// All 11 account fixtures required by `V3.5a` item 6.
  static List<V3AccountFixture> allFixtures() =>
      V3AccountScenario.values.map(forScenario).toList(growable: false);

  /// Alias for [today]: the household in frames `486:33983`, `486:34073`,
  /// `486:34128`, and `486:34200` on `Wed 21 Oct 2026`:
  /// - `2` bank accounts: `Bank ··7781` (`You`) and `Bank ··2290` (`Ancy's`).
  /// - `6` credit cards: `HDFC Regalia ··4821` (`₹17,039`, `Statement 12 Nov`),
  ///   `Amex ··1009` (`₹8,000`), `SBI card ··7342` (`₹4,247`),
  ///   `Amazon Pay ICICI ··5518` (`₹7,515`), `HDFC Millennia ··2207` (`₹2,499`),
  ///   `IndusInd ··6631` (`₹0` `"Nothing yet"`), summing to `₹39,300` so far.
  /// - `19` rows in `LocalSubscriptions` linked to `Bank ··7781`: `17` non-SIP
  ///   auto-debits (`5` bank loans `₹56,380` + `7` bills `₹28,734` + `5`
  ///   subscriptions `₹4,345` = `₹89,459`) plus `2` auto-debit SIPs (`sav_1
  ///   ₹15,000`, `sav_2 ₹10,000` on day `25`, counted in `"Keep in here"` since
  ///   `V3.6i` item 6): `19` auto-debits, `₹1,14,459`, `15` dark days, plus
  ///   `1` auto-debit (`e17`
  ///   `Education loan ₹16,511`) on Ancy's `Bank ··2290`.
  /// - `HDFC Regalia` `12 Oct` statement (`13 Sep to 12 Oct`) has no check
  ///   recorded -> `isStatementIn == true` (`₹26,872`, `11 spends and 2 EMIs.`).
  static V3AccountFixture household() => today();

  /// 1. **Today / Household** (`Wed 21 Oct 2026, 18:30`).
  static V3AccountFixture today() {
    return _buildPopulatedHousehold(
      scenario: V3AccountScenario.today,
      base: V3CommitmentFixtures.today(),
    );
  }

  /// 2. **Day one** (`Mon 1 Jun 2026, 09:12`): brand-new household with zero
  /// accounts, spends, commitments, or incomes.
  static V3AccountFixture dayOne({bool hasPartner = false}) {
    final base = V3CommitmentFixtures.dayOne(hasPartner: hasPartner);
    return V3AccountFixture(
      scenario: V3AccountScenario.dayOne,
      base: base,
      accounts: const <LocalAccount>[],
      statementChecks: const <LocalStatementCheck>[],
      expenses: base.expenses,
      subscriptions: base.subscriptions,
      payments: base.payments,
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
  }

  /// 3. **Missed a payment** (`Mon 26 Oct 2026, 09:40`): `Wedding loan` slipped
  /// on `25 Oct`; card spends include `22..26 Oct` items (`l1`, `l4`, `l5`,
  /// `l6`, `l10`).
  static V3AccountFixture missedPayment() {
    return _buildPopulatedHousehold(
      scenario: V3AccountScenario.missedPayment,
      base: V3CommitmentFixtures.missedPayment(),
    );
  }

  /// 4. **Over budget** (`Fri 30 Oct 2026, 20:05`): full October spends
  /// (`₹52,340` of `₹50,000`).
  static V3AccountFixture overBudget() {
    return _buildPopulatedHousehold(
      scenario: V3AccountScenario.overBudget,
      base: V3CommitmentFixtures.overBudget(),
    );
  }

  /// 5. **Month end** (`Sun 1 Nov 2026, 10:20`): first day of November (`1 Nov`
  /// planning month for `Bank ··7781` before `1 Nov` passes -> `'2026-11'`).
  static V3AccountFixture monthEnd() {
    return _buildPopulatedHousehold(
      scenario: V3AccountScenario.monthEnd,
      base: V3CommitmentFixtures.monthEnd(),
    );
  }

  /// 6. **None** (`V3.5a` item 6): active household with spends, commitments,
  /// and incomes, and **zero** accounts (`every record keeps accountRef == null`).
  static V3AccountFixture none() {
    final base = V3CommitmentFixtures.today();
    return V3AccountFixture(
      scenario: V3AccountScenario.none,
      base: base,
      accounts: const <LocalAccount>[],
      statementChecks: const <LocalStatementCheck>[],
      expenses: base.expenses,
      subscriptions: base.subscriptions,
      payments: base.payments,
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
  }

  /// 7. **One card only** (`V3.5a` item 6): household tracks only `HDFC Regalia`
  /// (`··4821`), zero bank accounts.
  static V3AccountFixture oneCardOnly() {
    final full = today();
    final regalia = full.accountById(V3AccountFixture.cardRegaliaId)!;
    final keptExpenses = full.expenses
        .map(
          (e) => e.accountRef == regalia.id
              ? e
              : e.copyWith(accountRef: const Value<String?>(null)),
        )
        .toList(growable: false);
    final keptSubs = full.subscriptions
        .map(
          (s) => s.accountRef == regalia.id
              ? s
              : s.copyWith(accountRef: const Value<String?>(null)),
        )
        .toList(growable: false);
    final keptIncomes = full.incomes
        .map((i) => i.copyWith(accountRef: const Value<String?>(null)))
        .toList(growable: false);

    return V3AccountFixture(
      scenario: V3AccountScenario.oneCardOnly,
      base: full.base,
      accounts: <LocalAccount>[regalia],
      statementChecks: const <LocalStatementCheck>[],
      expenses: keptExpenses,
      subscriptions: keptSubs,
      payments: full.payments,
      incomes: keptIncomes,
      incomeAmounts: full.incomeAmounts,
      incomeReceipts: full.incomeReceipts,
    );
  }

  /// 8. **One bank only** (`V3.5a` item 6): household tracks only `Bank ··7781`
  /// (`19` auto-debits with the two SIPs = `₹1,14,459` + salary `i1`), zero cards.
  static V3AccountFixture oneBankOnly() {
    final full = today();
    final bank = full.accountById(V3AccountFixture.bank7781Id)!;
    final keptExpenses = full.expenses
        .map(
          (e) => e.accountRef == bank.id
              ? e
              : e.copyWith(accountRef: const Value<String?>(null)),
        )
        .toList(growable: false);
    final keptSubs = full.subscriptions
        .map(
          (s) => s.accountRef == bank.id
              ? s
              : s.copyWith(accountRef: const Value<String?>(null)),
        )
        .toList(growable: false);
    final keptIncomes = full.incomes
        .map(
          (i) => i.accountRef == bank.id
              ? i
              : i.copyWith(accountRef: const Value<String?>(null)),
        )
        .toList(growable: false);

    return V3AccountFixture(
      scenario: V3AccountScenario.oneBankOnly,
      base: full.base,
      accounts: <LocalAccount>[bank],
      statementChecks: const <LocalStatementCheck>[],
      expenses: keptExpenses,
      subscriptions: keptSubs,
      payments: full.payments,
      incomes: keptIncomes,
      incomeAmounts: full.incomeAmounts,
      incomeReceipts: full.incomeReceipts,
    );
  }

  /// V3.19e (change 09): four passbooks and six cards. The two banks of
  /// [today] carry their banks' names (`HDFC Bank ··7781`, `ICICI Bank ··2290`)
  /// and Saba adds `SBI ··4410` and `Kotak ··6015`, neither with auto-debits.
  /// The data has no joint accounts yet, so Kotak is Saba's.
  static V3AccountFixture passbooks() {
    final full = today();
    LocalAccount extra(String id, String nickname, String last4) => full
        .accountById(V3AccountFixture.bank7781Id)!
        .copyWith(id: id, nickname: nickname, last4: last4);
    final accounts = <LocalAccount>[
      for (final a in full.accounts)
        if (a.id == V3AccountFixture.bank7781Id)
          a.copyWith(nickname: 'HDFC Bank')
        else if (a.id == V3AccountFixture.bank2290Id)
          a.copyWith(nickname: 'ICICI Bank')
        else
          a,
      extra('acc_bank_4410', 'SBI', '4410'),
      extra('acc_bank_6015', 'Kotak', '6015'),
    ];
    return V3AccountFixture(
      scenario: V3AccountScenario.today,
      base: full.base,
      accounts: accounts,
      statementChecks: full.statementChecks,
      expenses: full.expenses,
      subscriptions: full.subscriptions,
      payments: full.payments,
      incomes: full.incomes,
      incomeAmounts: full.incomeAmounts,
      incomeReceipts: full.incomeReceipts,
    );
  }

  /// V3.21r: [passbooks] with the schema v25 fields set as the prototype's
  /// demo accounts (`wave2.js` `ACCTS`): HDFC ··7781 Savings "Salary lands
  /// here", ICICI ··2290 Salary, SBI ··4410 none, Kotak ··6015 **joint**
  /// Savings "For the home".
  static V3AccountFixture passbooksWithFields() {
    final full = passbooks();
    final accounts = <LocalAccount>[
      for (final a in full.accounts)
        switch (a.id) {
          V3AccountFixture.bank7781Id => a.copyWith(
            accountType: const Value<String?>('savings'),
            accountNote: const Value<String?>('Salary lands here'),
          ),
          V3AccountFixture.bank2290Id => a.copyWith(
            accountType: const Value<String?>('salary'),
          ),
          'acc_bank_6015' => a.copyWith(
            accountType: const Value<String?>('savings'),
            accountNote: const Value<String?>('For the home'),
            isJoint: const Value<bool?>(true),
          ),
          _ => a,
        },
    ];
    return V3AccountFixture(
      scenario: V3AccountScenario.today,
      base: full.base,
      accounts: accounts,
      statementChecks: full.statementChecks,
      expenses: full.expenses,
      subscriptions: full.subscriptions,
      payments: full.payments,
      incomes: full.incomes,
      incomeAmounts: full.incomeAmounts,
      incomeReceipts: full.incomeReceipts,
    );
  }

  /// 9. **Card with no spends yet (`"Nothing yet"`)** (`V3.5a` item 6): single
  /// card (`IndusInd ··6631`, `statementDay: 20`, `dueDay: 9`) with zero linked
  /// spends and zero linked EMIs in its current `21 Oct .. 20 Nov` cycle
  /// (`isNothingYet == true`).
  static V3AccountFixture cardWithNoSpendsYet() {
    final full = today();
    final indusInd = full.accountById(V3AccountFixture.cardIndusIndId)!;
    final check20Oct = full.statementChecks
        .where((c) => c.accountId == indusInd.id)
        .toList(growable: false);
    final unlinkedExpenses = full.expenses
        .map((e) => e.copyWith(accountRef: const Value<String?>(null)))
        .toList(growable: false);
    final unlinkedSubs = full.subscriptions
        .map((s) => s.copyWith(accountRef: const Value<String?>(null)))
        .toList(growable: false);
    final unlinkedIncomes = full.incomes
        .map((i) => i.copyWith(accountRef: const Value<String?>(null)))
        .toList(growable: false);

    return V3AccountFixture(
      scenario: V3AccountScenario.cardWithNoSpendsYet,
      base: full.base,
      accounts: <LocalAccount>[indusInd],
      statementChecks: check20Oct,
      expenses: unlinkedExpenses,
      subscriptions: unlinkedSubs,
      payments: full.payments,
      incomes: unlinkedIncomes,
      incomeAmounts: full.incomeAmounts,
      incomeReceipts: full.incomeReceipts,
    );
  }

  /// 10. **Statement that is in** (`V3.5a` item 6 & `486:34128`): `HDFC Regalia`
  /// (`··4821`, `statementDay: 12`) on `21 Oct 2026` with **no** check recorded
  /// for `2026-10-12` (`isStatementIn == true`, `13 Sep to 12 Oct`, `₹26,872`,
  /// `11 spends and 2 EMIs.`).
  static V3AccountFixture statementIn() {
    final single = oneCardOnly();
    return V3AccountFixture(
      scenario: V3AccountScenario.statementIn,
      base: single.base,
      accounts: single.accounts,
      statementChecks: const <LocalStatementCheck>[],
      expenses: single.expenses,
      subscriptions: single.subscriptions,
      payments: single.payments,
      incomes: single.incomes,
      incomeAmounts: single.incomeAmounts,
      incomeReceipts: single.incomeReceipts,
    );
  }

  /// 11. **Statement that is NOT in** (`V3.5a` item 6): includes both reasons a
  /// card statement is not `"in"` on `21 Oct 2026`:
  /// - `HDFC Regalia ··4821` (`statementDay: 12`): `2026-10-12` already checked
  ///   with `result == 'matches'`.
  /// - `Axis Atlas ··9012` (`statementDay: 28`, created `15 Oct 2026`): its
  ///   first statement day (`28 Oct`) has **not come yet**.
  static V3AccountFixture statementNotIn() {
    final single = oneCardOnly();
    final regalia = single.accounts.single;
    final checkedRegalia = LocalStatementCheck(
      id: 'sc_k1_2026-10-12',
      accountId: regalia.id,
      statementOn: '2026-10-12',
      cycleFrom: '2026-09-13',
      cycleTo: '2026-10-12',
      coveTotal: 26872.0,
      spendCount: 11,
      emiCount: 2,
      result: StatementCheckResult.matches.wireValue,
      checkedAt: DateTime.utc(2026, 10, 14, 18, 0),
      checkedBy: V3AccountFixture.viewerUserId,
    );
    final futureCard = LocalAccount(
      id: V3AccountFixture.cardFutureStmtId,
      homeId: V3AccountFixture.homeId,
      kind: AccountKind.card.wireValue,
      nickname: 'Axis Atlas',
      last4: '9012',
      ownerUserId: V3AccountFixture.viewerUserId,
      statementDay: 28,
      dueDay: 17,
      topUpDay: kDefaultBankTopUpDay,
      createdAt: DateTime.utc(2026, 10, 15, 10, 0),
      createdBy: V3AccountFixture.viewerUserId,
      updatedAt: DateTime.utc(2026, 10, 15, 10, 0),
      closedAt: null,
    );

    return V3AccountFixture(
      scenario: V3AccountScenario.statementNotIn,
      base: single.base,
      accounts: <LocalAccount>[regalia, futureCard],
      statementChecks: <LocalStatementCheck>[checkedRegalia],
      expenses: single.expenses,
      subscriptions: single.subscriptions,
      payments: single.payments,
      incomes: single.incomes,
      incomeAmounts: single.incomeAmounts,
      incomeReceipts: single.incomeReceipts,
    );
  }

  /// 12. **Stopped accounts** (`V3.5e` item 6): household with active banks and
  /// cards plus a stopped bank (`Bank ··2290`) and a stopped card (`SBI card ··7342`).
  static V3AccountFixture stoppedAccounts() {
    final full = today();
    final closedUtc = DateTime.utc(2026, 10, 20, 12, 0);
    final updatedAccounts = full.accounts.map((acc) {
      if (acc.id == V3AccountFixture.bank2290Id ||
          acc.id == V3AccountFixture.cardSbiId) {
        return acc.copyWith(
          closedAt: Value<DateTime?>(closedUtc),
          updatedAt: closedUtc,
        );
      }
      return acc;
    }).toList(growable: false);

    return V3AccountFixture(
      scenario: V3AccountScenario.today,
      base: full.base,
      accounts: updatedAccounts,
      statementChecks: full.statementChecks,
      expenses: full.expenses,
      subscriptions: full.subscriptions,
      payments: full.payments,
      incomes: full.incomes,
      incomeAmounts: full.incomeAmounts,
      incomeReceipts: full.incomeReceipts,
    );
  }

  /// 13. **Bank without income** (`V3.5e` items 1 & 3): `Bank ··7781` has its
  /// `19` auto-debits (`₹1,14,459`) and zero linked incomes (`isCovered == false`),
  /// exercising the neutral hero subline on `Accounts and cards` and omitting
  /// the salary subtitle on `Bank ··7781`.
  static V3AccountFixture bankWithoutIncome() {
    final full = today();
    final unlinkedIncomes = full.incomes
        .map((i) => i.copyWith(accountRef: const Value<String?>(null)))
        .toList(growable: false);

    return V3AccountFixture(
      scenario: V3AccountScenario.today,
      base: full.base,
      accounts: full.accounts,
      statementChecks: full.statementChecks,
      expenses: full.expenses,
      subscriptions: full.subscriptions,
      payments: full.payments,
      incomes: unlinkedIncomes,
      incomeAmounts: full.incomeAmounts,
      incomeReceipts: full.incomeReceipts,
    );
  }

  /// 14. **Bank without auto-debits** (`V3.5e` item 1): active bank accounts
  /// with zero linked auto-debits, omitting the `"KEEP IN <BANK>"` hero block
  /// on `Accounts and cards`.
  static V3AccountFixture bankWithoutAutoDebits() {
    final full = today();
    final updatedSubs = full.subscriptions.map((sub) {
      if (sub.accountRef == V3AccountFixture.bank7781Id ||
          sub.accountRef == V3AccountFixture.bank2290Id) {
        return sub.copyWith(accountRef: const Value<String?>(null));
      }
      return sub;
    }).toList(growable: false);

    return V3AccountFixture(
      scenario: V3AccountScenario.today,
      base: full.base,
      accounts: full.accounts,
      statementChecks: full.statementChecks,
      expenses: full.expenses,
      subscriptions: updatedSubs,
      payments: full.payments,
      incomes: full.incomes,
      incomeAmounts: full.incomeAmounts,
      incomeReceipts: full.incomeReceipts,
    );
  }

  /// 15. **Heavy performance fixture** (`V3.5e` item 7 & `V3.5g` items 5–6):
  /// `15` accounts and cards (`5` bank accounts + `10` cards), `400` spends
  /// inside `HDFC Regalia`'s active `13 Oct .. 12 Nov` cycle, `60` card EMIs
  /// linked to `HDFC Regalia`, and configurable [bankAutoDebits] (`19` by
  /// default; `25` or `40` for `V3.5g` responsive & benchmark suites) on
  /// `Bank ··7781`.
  static V3AccountFixture heavyPerformance({int bankAutoDebits = 19}) {
    final full = today();
    final createdUtc = DateTime.utc(2026, 6, 1, 9, 0);

    final accounts = <LocalAccount>[
      ...full.accounts,
      // Add 3 more banks (total 5 banks) and 4 more cards (total 10 cards) = 15 total:
      for (var i = 3; i <= 5; i++)
        LocalAccount(
          id: 'perf_bank_$i',
          homeId: V3AccountFixture.homeId,
          kind: AccountKind.bank.wireValue,
          nickname: 'Bank $i',
          last4: (7000 + i).toString(),
          ownerUserId: i.isEven
              ? V3AccountFixture.partnerUserId
              : V3AccountFixture.viewerUserId,
          statementDay: null,
          dueDay: null,
          topUpDay: kDefaultBankTopUpDay,
          createdAt: createdUtc,
          createdBy: V3AccountFixture.viewerUserId,
          updatedAt: createdUtc,
          closedAt: null,
        ),
      for (var i = 7; i <= 10; i++)
        LocalAccount(
          id: 'perf_card_$i',
          homeId: V3AccountFixture.homeId,
          kind: AccountKind.card.wireValue,
          nickname: 'Card $i',
          last4: (4000 + i).toString(),
          ownerUserId: i.isEven
              ? V3AccountFixture.partnerUserId
              : V3AccountFixture.viewerUserId,
          statementDay: (i + 5).clamp(1, 28),
          dueDay: ((i + 25) % 28) + 1,
          topUpDay: kDefaultBankTopUpDay,
          createdAt: createdUtc,
          createdBy: V3AccountFixture.viewerUserId,
          updatedAt: createdUtc,
          closedAt: null,
        ),
    ];

    const categories = <String>[
      'Eating out',
      'Groceries',
      'Home',
      'Fuel',
      'Health',
      'Gifts',
    ];
    final extraSpends = List<LocalExpense>.generate(400, (index) {
      final day = 13 + (index % 9); // 13..21 Oct inside `13 Oct .. 12 Nov` cycle
      final hour = 8 + (index % 12);
      final minute = index % 60;
      final dt = DateTime(2026, 10, day, hour, minute);
      return LocalExpense(
        id: 'perf_spend_${index + 1}',
        homeId: V3AccountFixture.homeId,
        title: 'Perf spend ${index + 1}',
        amount: 150.0 + (index % 50) * 10.0,
        currency: 'INR',
        paidBy: index.isEven
            ? V3AccountFixture.viewerUserId
            : V3AccountFixture.partnerUserId,
        splitRatio: 0.5,
        expenseDate: dt,
        category: categories[index % categories.length],
        paymentMethod: 'card',
        accountRef: V3AccountFixture.cardRegaliaId,
        isTransfer: false,
        createdAt: dt,
      );
    }, growable: false);

    // Replace existing k1 card EMIs with 60 deterministic card EMIs on k1:
    final nonK1EmiSubs = full.subscriptions
        .where(
          (s) => !(s.accountRef == V3AccountFixture.cardRegaliaId &&
              s.kind == CommitmentKind.loan.wireValue),
        )
        .toList(growable: false);

    final perfCardEmis = List<LocalSubscription>.generate(60, (index) {
      return LocalSubscription(
        id: 'perf_card_emi_${index + 1}',
        homeId: V3AccountFixture.homeId,
        name: 'Appliance EMI ${index + 1}',
        amount: 999.0 + (index % 20) * 100.0,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 11, 12),
        category: 'Loan',
        isActive: true,
        isPrivate: false,
        createdBy: V3AccountFixture.viewerUserId,
        createdAt: DateTime.utc(2026, 5, 1),
        paidBy: V3AccountFixture.viewerUserId,
        financedThrough: 'HDFC Regalia',
        totalInstallments: 12,
        paidInstallments: 5,
        kind: CommitmentKind.loan.wireValue,
        loanType: CommitmentLoanType.cardEmi.wireValue,
        lender: 'HDFC Regalia',
        dueDay: 12,
        markedHow: CommitmentMarkedHow.manual.wireValue,
        whoPays: CommitmentWhoPays.you.wireValue,
        remindDaysBefore: 2,
        firstEmiMonth: '2026-06',
        accountRef: V3AccountFixture.cardRegaliaId,
      );
    }, growable: false);

    // Today's Bank ··7781 has 19 auto-debits (17 bills/loans + 2 SIPs, V3.6i).
    final extraBankCount = (bankAutoDebits - 19).clamp(0, 200);
    final extraBankSubs = List<LocalSubscription>.generate(
      extraBankCount,
      (index) {
        final dueDay = (index % 28) + 1;
        final isSub = index.isOdd;
        return LocalSubscription(
          id: 'perf_bank_debit_${index + 1}',
          homeId: V3AccountFixture.homeId,
          name: isSub
              ? 'Auto subscription ${index + 1}'
              : 'Auto utility ${index + 1}',
          amount: 450.0 + (index % 15) * 125.0,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 11, dueDay),
          category: isSub ? 'Software' : 'Home',
          isActive: true,
          isPrivate: false,
          createdBy: V3AccountFixture.viewerUserId,
          createdAt: createdUtc,
          paidBy: V3AccountFixture.viewerUserId,
          kind: isSub
              ? CommitmentKind.subscription.wireValue
              : CommitmentKind.bill.wireValue,
          dueDay: dueDay,
          markedHow: CommitmentMarkedHow.auto.wireValue,
          whoPays: CommitmentWhoPays.both.wireValue,
          remindDaysBefore: 2,
          accountRef: V3AccountFixture.bank7781Id,
        );
      },
      growable: false,
    );

    final nonK1CycleExpenses = full.expenses
        .where((e) => e.accountRef != V3AccountFixture.cardRegaliaId)
        .toList(growable: false);

    return V3AccountFixture(
      scenario: V3AccountScenario.today,
      base: full.base,
      accounts: accounts,
      statementChecks: full.statementChecks,
      expenses: <LocalExpense>[...nonK1CycleExpenses, ...extraSpends],
      subscriptions: <LocalSubscription>[
        ...nonK1EmiSubs,
        ...perfCardEmis,
        ...extraBankSubs,
      ],
      payments: full.payments,
      incomes: full.incomes,
      incomeAmounts: full.incomeAmounts,
      incomeReceipts: full.incomeReceipts,
    );
  }

  /// 16. **Bank with [count] auto-debits** (`V3.5g` items 5 & 6: `25` for
  /// responsive scroll verification, `40` for profile/desktop frame timing).
  static V3AccountFixture bankWithAutoDebits(int count) {
    final full = today();
    final createdUtc = DateTime.utc(2026, 6, 1, 9, 0);
    // Today's Bank ··7781 has 19 auto-debits (17 bills/loans + 2 SIPs, V3.6i).
    final extraCount = (count - 19).clamp(0, 200);
    final extraSubs = List<LocalSubscription>.generate(
      extraCount,
      (index) {
        final dueDay = (index % 28) + 1;
        final isLoan = index % 3 == 0;
        final isSub = index % 3 == 1;
        return LocalSubscription(
          id: 'extra_auto_debit_${index + 1}',
          homeId: V3AccountFixture.homeId,
          name: isLoan
              ? 'Appliance loan ${index + 1}'
              : (isSub
                    ? 'Cloud backup ${index + 1}'
                    : 'Utility bill ${index + 1}'),
          amount: 600.0 + (index % 12) * 250.0,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 11, dueDay),
          category: isLoan ? 'Loan' : (isSub ? 'Cloud' : 'Home'),
          isActive: true,
          isPrivate: false,
          createdBy: V3AccountFixture.viewerUserId,
          createdAt: createdUtc,
          paidBy: V3AccountFixture.viewerUserId,
          financedThrough: isLoan ? 'HDFC' : null,
          totalInstallments: isLoan ? 24 : null,
          paidInstallments: isLoan ? 6 : null,
          kind: isLoan
              ? CommitmentKind.loan.wireValue
              : (isSub
                    ? CommitmentKind.subscription.wireValue
                    : CommitmentKind.bill.wireValue),
          loanType: isLoan ? CommitmentLoanType.bank.wireValue : null,
          lender: isLoan ? 'HDFC' : null,
          dueDay: dueDay,
          markedHow: CommitmentMarkedHow.auto.wireValue,
          whoPays: CommitmentWhoPays.both.wireValue,
          remindDaysBefore: 2,
          firstEmiMonth: isLoan ? '2026-05' : null,
          accountRef: V3AccountFixture.bank7781Id,
        );
      },
      growable: false,
    );

    return V3AccountFixture(
      scenario: V3AccountScenario.today,
      base: full.base,
      accounts: full.accounts,
      statementChecks: full.statementChecks,
      expenses: full.expenses,
      subscriptions: <LocalSubscription>[...full.subscriptions, ...extraSubs],
      payments: full.payments,
      incomes: full.incomes,
      incomeAmounts: full.incomeAmounts,
      incomeReceipts: full.incomeReceipts,
    );
  }

  // ---------------------------------------------------------------------------
  // INTERNAL HOUSEHOLD BUILDER
  // ---------------------------------------------------------------------------

  static V3AccountFixture _buildPopulatedHousehold({
    required V3AccountScenario scenario,
    required V3CommitmentFixture base,
  }) {
    final createdUtc = DateTime.utc(2026, 6, 1, 9, 0);
    final accounts = <LocalAccount>[
      // 2 Bank accounts (`486:33983` & `486:34200`):
      LocalAccount(
        id: V3AccountFixture.bank7781Id,
        homeId: V3AccountFixture.homeId,
        kind: AccountKind.bank.wireValue,
        nickname: 'Bank',
        last4: '7781',
        ownerUserId: V3AccountFixture.viewerUserId,
        statementDay: null,
        dueDay: null,
        topUpDay: kDefaultBankTopUpDay,
        createdAt: createdUtc,
        createdBy: V3AccountFixture.viewerUserId,
        updatedAt: createdUtc,
        closedAt: null,
      ),
      LocalAccount(
        id: V3AccountFixture.bank2290Id,
        homeId: V3AccountFixture.homeId,
        kind: AccountKind.bank.wireValue,
        nickname: 'Bank',
        last4: '2290',
        ownerUserId: V3AccountFixture.partnerUserId,
        statementDay: null,
        dueDay: null,
        topUpDay: kDefaultBankTopUpDay,
        createdAt: createdUtc,
        createdBy: V3AccountFixture.partnerUserId,
        updatedAt: createdUtc,
        closedAt: null,
      ),
      // 6 Credit cards (`486:33983` & `486:34073`):
      LocalAccount(
        id: V3AccountFixture.cardRegaliaId,
        homeId: V3AccountFixture.homeId,
        kind: AccountKind.card.wireValue,
        nickname: 'HDFC Regalia',
        last4: '4821',
        ownerUserId: V3AccountFixture.viewerUserId,
        statementDay: 12,
        dueDay: 2,
        topUpDay: kDefaultBankTopUpDay,
        createdAt: createdUtc,
        createdBy: V3AccountFixture.viewerUserId,
        updatedAt: createdUtc,
        closedAt: null,
      ),
      LocalAccount(
        id: V3AccountFixture.cardAmexId,
        homeId: V3AccountFixture.homeId,
        kind: AccountKind.card.wireValue,
        nickname: 'Amex',
        last4: '1009',
        ownerUserId: V3AccountFixture.viewerUserId,
        statementDay: 18,
        dueDay: 7,
        topUpDay: kDefaultBankTopUpDay,
        createdAt: createdUtc,
        createdBy: V3AccountFixture.viewerUserId,
        updatedAt: createdUtc,
        closedAt: null,
      ),
      LocalAccount(
        id: V3AccountFixture.cardSbiId,
        homeId: V3AccountFixture.homeId,
        kind: AccountKind.card.wireValue,
        nickname: 'SBI card',
        last4: '7342',
        ownerUserId: V3AccountFixture.viewerUserId,
        statementDay: 15,
        dueDay: 4,
        topUpDay: kDefaultBankTopUpDay,
        createdAt: createdUtc,
        createdBy: V3AccountFixture.viewerUserId,
        updatedAt: createdUtc,
        closedAt: null,
      ),
      LocalAccount(
        id: V3AccountFixture.cardAmazonIciciId,
        homeId: V3AccountFixture.homeId,
        kind: AccountKind.card.wireValue,
        nickname: 'Amazon Pay ICICI',
        last4: '5518',
        ownerUserId: V3AccountFixture.partnerUserId,
        statementDay: 8,
        dueDay: 26,
        topUpDay: kDefaultBankTopUpDay,
        createdAt: createdUtc,
        createdBy: V3AccountFixture.partnerUserId,
        updatedAt: createdUtc,
        closedAt: null,
      ),
      LocalAccount(
        id: V3AccountFixture.cardMillenniaId,
        homeId: V3AccountFixture.homeId,
        kind: AccountKind.card.wireValue,
        nickname: 'HDFC Millennia',
        last4: '2207',
        ownerUserId: V3AccountFixture.partnerUserId,
        statementDay: 5,
        dueDay: 25,
        topUpDay: kDefaultBankTopUpDay,
        createdAt: createdUtc,
        createdBy: V3AccountFixture.partnerUserId,
        updatedAt: createdUtc,
        closedAt: null,
      ),
      LocalAccount(
        id: V3AccountFixture.cardIndusIndId,
        homeId: V3AccountFixture.homeId,
        kind: AccountKind.card.wireValue,
        nickname: 'IndusInd',
        last4: '6631',
        ownerUserId: V3AccountFixture.partnerUserId,
        statementDay: 20,
        dueDay: 9,
        topUpDay: kDefaultBankTopUpDay,
        createdAt: createdUtc,
        createdBy: V3AccountFixture.partnerUserId,
        updatedAt: createdUtc,
        closedAt: null,
      ),
    ];

    // Map commitment IDs to their linked account/card:
    // - 17 bill/loan auto-debits + 2 auto-debit SIPs (`sav_1`, `sav_2`) = 19 rows on `bank_7781`
    // - `e17` (`Education loan`, Ancy) = 1 row on `bank_2290`
    // - 8 card EMIs across `k1..k5`
    const subscriptionAccountLinks = <String, String>{
      // Bank ··7781 auto bank loans (`5` = ₹56,380):
      'e2': V3AccountFixture.bank7781Id,
      'e3': V3AccountFixture.bank7781Id,
      'e4': V3AccountFixture.bank7781Id,
      'e5': V3AccountFixture.bank7781Id,
      'e6': V3AccountFixture.bank7781Id,
      // Bank ··7781 auto bills (`7` = ₹28,734):
      'u2': V3AccountFixture.bank7781Id,
      'u3': V3AccountFixture.bank7781Id,
      'u10': V3AccountFixture.bank7781Id,
      'u16': V3AccountFixture.bank7781Id,
      'u17': V3AccountFixture.bank7781Id,
      'u21': V3AccountFixture.bank7781Id,
      'u22': V3AccountFixture.bank7781Id,
      // Bank ··7781 auto subscriptions (`5` = ₹4,345):
      'u11': V3AccountFixture.bank7781Id,
      'u13': V3AccountFixture.bank7781Id,
      'u15': V3AccountFixture.bank7781Id,
      'u18': V3AccountFixture.bank7781Id,
      'u19': V3AccountFixture.bank7781Id,
      // Bank ··7781 auto-debit SIPs (`2` = ₹25,000, in "Keep in here" since V3.6i):
      'sav_1': V3AccountFixture.bank7781Id,
      'sav_2': V3AccountFixture.bank7781Id,
      // Bank ··2290 (Ancy's) auto bank loan (`1` = ₹16,511):
      'e17': V3AccountFixture.bank2290Id,
      // Card EMIs:
      'e8': V3AccountFixture.cardRegaliaId,
      'e11': V3AccountFixture.cardRegaliaId,
      'e7': V3AccountFixture.cardAmexId,
      'e13': V3AccountFixture.cardAmexId,
      'e12': V3AccountFixture.cardSbiId,
      'e16': V3AccountFixture.cardSbiId,
      'e18': V3AccountFixture.cardAmazonIciciId,
      'e19': V3AccountFixture.cardMillenniaId,
    };

    final linkedSubscriptions = base.subscriptions.map((sub) {
      final refId = subscriptionAccountLinks[sub.id];
      if (refId == null) return sub;
      if (sub.id == 'sav_1' || sub.id == 'sav_2') {
        return sub.copyWith(
          accountRef: Value<String?>(refId),
          markedHow: Value<String?>(CommitmentMarkedHow.auto.wireValue),
          dueDay: const Value<int?>(25),
        );
      }
      return sub.copyWith(accountRef: Value<String?>(refId));
    }).toList(growable: false);

    // Link salaries to their respective bank accounts (`Goes into`):
    final linkedIncomes = base.incomes.map((inc) {
      if (inc.id == 'i1') {
        return inc.copyWith(
          accountRef: const Value<String?>(V3AccountFixture.bank7781Id),
        );
      }
      if (inc.id == 'i2') {
        return inc.copyWith(
          accountRef: const Value<String?>(V3AccountFixture.bank2290Id),
        );
      }
      return inc;
    }).toList(growable: false);

    // Link October spends + split September `13..30 Sep` spends so September
    // preserves its exact ₹46,180 (`You ₹21,342`, `Ancy ₹24,838`, `Namdhari's ₹842`)
    // AND `HDFC Regalia` `13 Sep .. 12 Oct` totals `₹26,872` (`11 spends and 2 EMIs.`):
    const octoberExpenseLinks = <String, String>{
      // HDFC Regalia `1..12 Oct` (`5` spends = ₹11,470):
      's5': V3AccountFixture.cardRegaliaId,
      's9': V3AccountFixture.cardRegaliaId,
      's10': V3AccountFixture.cardRegaliaId,
      's12': V3AccountFixture.cardRegaliaId,
      's19': V3AccountFixture.cardRegaliaId,
      // HDFC Regalia `13..21 Oct` (`4` spends = ₹8,291; + ₹8,748 EMIs = ₹17,039):
      's24': V3AccountFixture.cardRegaliaId,
      's25': V3AccountFixture.cardRegaliaId,
      's35': V3AccountFixture.cardRegaliaId,
      's37': V3AccountFixture.cardRegaliaId,
      // Late-Oct spends (`22..30 Oct` in missedPayment/overBudget/monthEnd):
      'l1': V3AccountFixture.cardRegaliaId,
      'l6': V3AccountFixture.cardRegaliaId,
      'l18': V3AccountFixture.cardRegaliaId,
      'l4': V3AccountFixture.cardAmazonIciciId,
      'l5': V3AccountFixture.cardAmazonIciciId,
      'l10': V3AccountFixture.cardMillenniaId,
      // Amazon Pay ICICI `9 Oct .. 8 Nov` (`3` spends = ₹1,315; + ₹6,200 EMI = ₹7,515):
      's16': V3AccountFixture.cardAmazonIciciId,
      's21': V3AccountFixture.cardAmazonIciciId,
      's36': V3AccountFixture.cardAmazonIciciId,
      // Blinkit on 19 Oct (`₹570`) on HDFC Millennia's previous or current? Wait:
      // `k5` (`HDFC Millennia`) has `₹2,499` (`e19` only) in `6 Oct .. 5 Nov`, so
      // `s34` (`19 Oct`) stays unlinked (`paymentMethod: 'card'`, `accountRef: null`)!
      // IndusInd `21 Sep .. 20 Oct` (`s33` on `19 Oct`, ₹1,680) -> current `21 Oct .. 20 Nov` is ₹0 ("Nothing yet")!
      's33': V3AccountFixture.cardIndusIndId,
      // Bank ··7781 bank transfers:
      's18': V3AccountFixture.bank7781Id,
      's38': V3AccountFixture.bank7781Id,
    };

    final linkedExpenses = <LocalExpense>[];
    for (final exp in base.expenses) {
      if (exp.id == 'sep_5') {
        // Split ₹2,900 (13 Sep, Ancy, Gifts) into ₹1,600 (k1) + ₹900 (k1) + ₹400 (upi) = ₹2,900:
        linkedExpenses.addAll(<LocalExpense>[
          _splitSepExpense(
            template: exp,
            id: 'sep_5a',
            day: 13,
            title: 'Ganesh Chaturthi gifts',
            amount: 1600,
            paymentMethod: 'card',
            accountRef: V3AccountFixture.cardRegaliaId,
          ),
          _splitSepExpense(
            template: exp,
            id: 'sep_5b',
            day: 14,
            title: 'Flowers and sweets',
            amount: 900,
            paymentMethod: 'card',
            accountRef: V3AccountFixture.cardRegaliaId,
          ),
          _splitSepExpense(
            template: exp,
            id: 'sep_5c',
            day: 14,
            title: 'Gift wrap',
            amount: 400,
            paymentMethod: 'upi',
            accountRef: null,
          ),
        ]);
      } else if (exp.id == 'sep_7') {
        // Split ₹5,900 (18 Sep, You, Home) into ₹1,140 (k1) + ₹4,760 (upi) = ₹5,900:
        linkedExpenses.addAll(<LocalExpense>[
          _splitSepExpense(
            template: exp,
            id: 'sep_7a',
            day: 18,
            title: 'Curtains',
            amount: 1140,
            paymentMethod: 'card',
            accountRef: V3AccountFixture.cardRegaliaId,
          ),
          _splitSepExpense(
            template: exp,
            id: 'sep_7b',
            day: 18,
            title: 'Home supplies',
            amount: 4760,
            paymentMethod: 'upi',
            accountRef: null,
          ),
        ]);
      } else if (exp.id == 'sep_8') {
        // Split ₹4,300 (20 Sep, You, Fuel) into ₹1,294 (k1) + ₹3,006 (upi) = ₹4,300:
        linkedExpenses.addAll(<LocalExpense>[
          _splitSepExpense(
            template: exp,
            id: 'sep_8a',
            day: 20,
            title: 'Petrol',
            amount: 1294,
            paymentMethod: 'card',
            accountRef: V3AccountFixture.cardRegaliaId,
          ),
          _splitSepExpense(
            template: exp,
            id: 'sep_8b',
            day: 20,
            title: 'Cab rides',
            amount: 3006,
            paymentMethod: 'upi',
            accountRef: null,
          ),
        ]);
      } else if (exp.id == 'sep_10') {
        // Split ₹3,120 (25 Sep, Ancy, Eating out) into ₹820 (k1) + ₹900 (k1) + ₹1,400 (upi) = ₹3,120:
        linkedExpenses.addAll(<LocalExpense>[
          _splitSepExpense(
            template: exp,
            id: 'sep_10a',
            day: 24,
            title: 'Truffles, dinner',
            amount: 820,
            paymentMethod: 'card',
            accountRef: V3AccountFixture.cardRegaliaId,
          ),
          _splitSepExpense(
            template: exp,
            id: 'sep_10b',
            day: 25,
            title: 'Brik Oven',
            amount: 900,
            paymentMethod: 'card',
            accountRef: V3AccountFixture.cardRegaliaId,
          ),
          _splitSepExpense(
            template: exp,
            id: 'sep_10c',
            day: 26,
            title: 'Weekend brunch',
            amount: 1400,
            paymentMethod: 'upi',
            accountRef: null,
          ),
        ]);
      } else {
        final refId = octoberExpenseLinks[exp.id];
        linkedExpenses.add(
          refId != null
              ? exp.copyWith(accountRef: Value<String?>(refId))
              : exp,
        );
      }
    }

    // Recorded October statement checks for k2..k6 (`k1` HDFC Regalia `12 Oct`
    // intentionally has NO check recorded so `isStatementIn == true`!):
    final checks = <LocalStatementCheck>[
      LocalStatementCheck(
        id: 'sc_k5_2026-10-05',
        accountId: V3AccountFixture.cardMillenniaId,
        statementOn: '2026-10-05',
        cycleFrom: '2026-09-06',
        cycleTo: '2026-10-05',
        coveTotal: 2499.0,
        spendCount: 0,
        emiCount: 1,
        result: StatementCheckResult.matches.wireValue,
        checkedAt: DateTime.utc(2026, 10, 6, 18, 0),
        checkedBy: V3AccountFixture.partnerUserId,
      ),
      LocalStatementCheck(
        id: 'sc_k4_2026-10-08',
        accountId: V3AccountFixture.cardAmazonIciciId,
        statementOn: '2026-10-08',
        cycleFrom: '2026-09-09',
        cycleTo: '2026-10-08',
        coveTotal: 6200.0,
        spendCount: 0,
        emiCount: 1,
        result: StatementCheckResult.matches.wireValue,
        checkedAt: DateTime.utc(2026, 10, 9, 18, 0),
        checkedBy: V3AccountFixture.partnerUserId,
      ),
      LocalStatementCheck(
        id: 'sc_k3_2026-10-15',
        accountId: V3AccountFixture.cardSbiId,
        statementOn: '2026-10-15',
        cycleFrom: '2026-09-16',
        cycleTo: '2026-10-15',
        coveTotal: 4247.0,
        spendCount: 0,
        emiCount: 2,
        result: StatementCheckResult.matches.wireValue,
        checkedAt: DateTime.utc(2026, 10, 16, 18, 0),
        checkedBy: V3AccountFixture.viewerUserId,
      ),
      LocalStatementCheck(
        id: 'sc_k2_2026-10-18',
        accountId: V3AccountFixture.cardAmexId,
        statementOn: '2026-10-18',
        cycleFrom: '2026-09-19',
        cycleTo: '2026-10-18',
        coveTotal: 8000.0,
        spendCount: 0,
        emiCount: 2,
        result: StatementCheckResult.matches.wireValue,
        checkedAt: DateTime.utc(2026, 10, 19, 18, 0),
        checkedBy: V3AccountFixture.viewerUserId,
      ),
      LocalStatementCheck(
        id: 'sc_k6_2026-10-20',
        accountId: V3AccountFixture.cardIndusIndId,
        statementOn: '2026-10-20',
        cycleFrom: '2026-09-21',
        cycleTo: '2026-10-20',
        coveTotal: 1680.0,
        spendCount: 1,
        emiCount: 0,
        result: StatementCheckResult.matches.wireValue,
        checkedAt: DateTime.utc(2026, 10, 20, 20, 0),
        checkedBy: V3AccountFixture.partnerUserId,
      ),
    ];

    return V3AccountFixture(
      scenario: scenario,
      base: base,
      accounts: accounts,
      statementChecks: checks,
      expenses: linkedExpenses,
      subscriptions: linkedSubscriptions,
      payments: base.payments,
      incomes: linkedIncomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
  }

  static LocalExpense _splitSepExpense({
    required LocalExpense template,
    required String id,
    required int day,
    required String title,
    required double amount,
    required String paymentMethod,
    required String? accountRef,
  }) {
    final dt = DateTime(
      2026,
      9,
      day,
      template.expenseDate.hour,
      template.expenseDate.minute,
    );
    return LocalExpense(
      id: id,
      homeId: template.homeId,
      title: title,
      amount: amount,
      currency: template.currency,
      paidBy: template.paidBy,
      splitRatio: template.splitRatio,
      expenseDate: dt,
      category: template.category,
      paymentMethod: paymentMethod,
      accountRef: accountRef,
      isTransfer: false,
      createdAt: dt,
    );
  }
}
