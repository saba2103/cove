import 'dart:typed_data';

import 'package:flutter/painting.dart' show ImageProvider, MemoryImage;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/auth/auth_controller.dart';
import '../../features/expenses/expense_controller.dart';
import '../../features/expenses/monthly_budget_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/user_profile_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_providers.dart';
import '../commitments/commitment_data.dart';
import '../home/home_headline.dart';
import '../income/income_data.dart';
import '../money/money_providers.dart';
import '../money/money_sources.dart';
import '../reports/report_data.dart';
import '../savings/saving_providers.dart';
import '../shell/v3_shell_flag.dart';
import '../widgets/v3_avatar_stack.dart';
import 'budget_months.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import '../view/partner_words.dart';

/// The five canonical household states required on every v3 page (`PROMPTS-V3-PHASE0-1.md`
/// rule 5 & `04-states-and-reminders.md`).
enum V3SpendScenario {
  /// Steady mid-month day (`Wed 21 Oct 2026`, `₹38,420` of `₹50,000`, on pace
  /// to run out `27 Oct`, `Eating out` `₹350` over its `₹4,000` budget).
  today,

  /// Brand-new home before any records or budgets exist (`Mon 1 Jun 2026`).
  dayOne,

  /// Slipped by-you EMI (`Mon 26 Oct 2026`, `Wedding loan` `₹25,201` due
  /// `25 Oct` unpaid; day-to-day spends `₹47,961` excluding bills & EMIs).
  missedPayment,

  /// Past the monthly spend budget (`Fri 30 Oct 2026`, `₹52,340` of `₹50,000`,
  /// `₹2,340` over budget, ran out `27 Oct`).
  overBudget,

  /// First day of the next month (`Sun 1 Nov 2026`, `₹0` spent in November with
  /// `₹50,000` carried forward, plus completed October `₹52,340` and September
  /// `₹46,180` budget-held history).
  monthEnd,
}

/// Deterministic 1x1 greyscale PNG bytes for offline test/fixture avatars
/// (never touches network URLs, per `ENGINEERING_PRACTICES.md` § 9.3).
final Uint8List kV3FixtureAvatarPngBytes = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG signature
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, // IHDR
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x00, 0x00, 0x00, 0x00, 0x3A, 0x7E, 0x9B, 0x55,
  0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, // IDAT
  0x78, 0x9C, 0x63, 0x68, 0x00, 0x00, 0x00, 0x82, 0x00, 0x81,
  0xD5, 0x8C, 0x67, 0xB8,
  0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, // IEND
  0xAE, 0x42, 0x60, 0x82,
]);

final ImageProvider<Object> kV3FixtureAvatarImage =
    MemoryImage(kV3FixtureAvatarPngBytes);

/// Complete deterministic fixture dataset for one [V3SpendScenario] (`V3.2b`
/// item 7), usable as pure inputs in unit tests and as Riverpod [Override]s in
/// widget and golden tests across `V3.2c`..`V3.2l`.
@immutable
class V3SpendFixture {
  static const String homeId = 'home_v3_fixture';
  static const String viewerUserId = 'user_saba';
  static const String partnerUserId = 'user_ancy';

  final V3SpendScenario scenario;
  final DateTime now;
  final String activeMonth;
  final LocalHome home;
  final CoveUser authUser;
  final UserProfileState viewerProfile;
  final PartnerProfileState partnerProfile;
  final bool hasPartner;
  final V3AvatarPerson viewerAvatar;
  final V3AvatarPerson? partnerAvatar;
  final List<LocalBudgetMonth> budgetRows;
  final List<LocalExpense> expenses;
  final List<LocalSubscription> subscriptions;

  V3SpendFixture({
    required this.scenario,
    required this.now,
    required this.activeMonth,
    required this.home,
    required this.authUser,
    required this.viewerProfile,
    required this.partnerProfile,
    this.hasPartner = true,
    required this.viewerAvatar,
    this.partnerAvatar,
    required List<LocalBudgetMonth> budgetRows,
    required List<LocalExpense> expenses,
    required List<LocalSubscription> subscriptions,
  })  : budgetRows = List<LocalBudgetMonth>.unmodifiable(budgetRows),
        expenses = List<LocalExpense>.unmodifiable(expenses),
        subscriptions = List<LocalSubscription>.unmodifiable(subscriptions);

  /// Resolves the [MonthBudget] for [month] (defaults to [activeMonth]) using
  /// the pure `V3.2a` reading rule.
  MonthBudget budgetForMonth([String? month]) {
    return resolveBudgetForMonth(
      month: month ?? activeMonth,
      rows: budgetRows,
      legacyMonthlyBudget: home.monthlyBudget,
    );
  }

  /// Computes the pure [V3MonthSpendSnapshot] for [month] (defaults to
  /// [activeMonth]).
  V3MonthSpendSnapshot snapshotForMonth([String? month]) {
    final targetMonth = month ?? activeMonth;
    final partnerName = partnerProfile.displayName.trim().isNotEmpty
        ? partnerProfile.displayName.trim()
        : kYourPartner;
    return V3MonthSpendSnapshot.compute(
      month: targetMonth,
      allExpenses: expenses,
      monthBudget: budgetForMonth(targetMonth),
      now: now,
      currentUserId: viewerUserId,
      viewerLabel: 'You',
      partnerLabel: partnerName,
      viewerProfileName: viewerProfile.displayName,
    );
  }

  /// Builds self-contained Riverpod [Override]s so `ProviderContainer` and
  /// `ProviderScope` tests never touch platform channels, network, or disk.
  List<Override> providerOverrides({
    String? selectedMonth,
    bool v3ShellEnabled = true,
    Set<String> pendingDeleteExpenseIds = const <String>{},
    List<String> customCategories = const <String>[],
  }) {
    return <Override>[
      homeClockNowProvider.overrideWithValue(now),
      homeTimeZoneOffsetProvider.overrideWithValue(null),
      v3ShellProvider.overrideWith(() => _FixedV3ShellFlag(v3ShellEnabled)),
      activeHomeIdProvider.overrideWith(() => _FixedActiveHomeId(home.id)),
      activeHomeProvider.overrideWithValue(AsyncData<LocalHome?>(home)),
      activeHomeHasPartnerProvider.overrideWith(
        () => _FixedHasPartner(hasPartner),
      ),
      authProvider.overrideWith(() => _FixedAuthNotifier(authUser)),
      userProfileProvider.overrideWith(
        () => _FixedUserProfileNotifier(viewerProfile),
      ),
      partnerProfileProvider.overrideWith(
        () => _FixedPartnerProfileNotifier(partnerProfile),
      ),
      monthlyBudgetProvider.overrideWith(
        () => _FixedMonthlyBudgetNotifier(home.monthlyBudget),
      ),
      customCategoriesProvider.overrideWith(
        () => _FixedCustomCategoriesNotifier(customCategories),
      ),
      activeHomeBudgetMonthsProvider.overrideWithValue(
        AsyncData<List<LocalBudgetMonth>>(budgetRows),
      ),
      activeHomeExpensesProvider.overrideWithValue(
        AsyncData<List<LocalExpense>>(
          pendingDeleteExpenseIds.isEmpty
              ? expenses
              : expenses
                  .where((e) => !pendingDeleteExpenseIds.contains(e.id))
                  .toList(growable: false),
        ),
      ),
      activeHomeSubscriptionsProvider.overrideWithValue(
        AsyncData<List<LocalSubscription>>(subscriptions),
      ),
      activeHomeCommitmentPaymentsProvider.overrideWithValue(
        const AsyncData<List<LocalCommitmentPayment>>(
          <LocalCommitmentPayment>[],
        ),
      ),
      activeHomeIncomesProvider.overrideWithValue(
        const AsyncData<List<LocalIncome>>(<LocalIncome>[]),
      ),
      activeHomeIncomeAmountsProvider.overrideWithValue(
        const AsyncData<List<LocalIncomeAmount>>(<LocalIncomeAmount>[]),
      ),
      activeHomeIncomeReceiptsProvider.overrideWithValue(
        const AsyncData<List<LocalIncomeReceipt>>(<LocalIncomeReceipt>[]),
      ),
      activeHomeMoneyDateMarksProvider.overrideWithValue(
        AsyncData<List<LocalMoneyDateMark>>(_defaultSeenMarksForScenario()),
      ),
      activeHomePayAllocationsProvider.overrideWithValue(
        const AsyncData<List<LocalPayAllocation>>(<LocalPayAllocation>[]),
      ),
      activeHomeAccountsProvider.overrideWithValue(
        const AsyncData<List<LocalAccount>>(<LocalAccount>[]),
      ),
      activeHomeStatementChecksProvider.overrideWithValue(
        const AsyncData<List<LocalStatementCheck>>(<LocalStatementCheck>[]),
      ),
      activeHomeSavingKindsProvider.overrideWithValue(
        const AsyncData<List<LocalSavingKind>>(<LocalSavingKind>[]),
      ),
      activeHomeSavingGoalsProvider.overrideWithValue(
        const AsyncData<List<LocalSavingGoal>>(<LocalSavingGoal>[]),
      ),
      activeHomeSavingPlansProvider.overrideWithValue(
        const AsyncData<List<LocalSavingPlan>>(<LocalSavingPlan>[]),
      ),
      activeHomeSavingEntriesProvider.overrideWithValue(
        const AsyncData<List<LocalSavingEntry>>(<LocalSavingEntry>[]),
      ),
      activeHomeSavingValuesProvider.overrideWithValue(
        const AsyncData<List<LocalSavingValue>>(<LocalSavingValue>[]),
      ),
      v3GoalLocalPhotoPathsProvider.overrideWithValue(
        const AsyncData<Map<String, String>>(<String, String>{}),
      ),
      v3MoneySavingsSourceProvider.overrideWithValue(
        const ZeroMoneySavingsSource(),
      ),
      v3SavingsGoalsProvider.overrideWithValue(const <MoneyGoalSummary>[]),
      pendingDeleteIdsProvider(PendingDeleteKind.income)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.expense)
          .overrideWithValue(pendingDeleteExpenseIds),
      pendingDeleteIdsProvider(PendingDeleteKind.commitment)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.payAllocation)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.account)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.savingGoal)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.savingEntry)
          .overrideWithValue(const <String>{}),
      if (selectedMonth != null)
        v3SelectedSpendMonthProvider.overrideWith(
          () => _FixedSelectedSpendMonthNotifier(selectedMonth),
        ),
    ];
  }

  List<LocalMoneyDateMark> _defaultSeenMarksForScenario() {
    if (scenario == V3SpendScenario.monthEnd ||
        scenario == V3SpendScenario.dayOne) {
      return const <LocalMoneyDateMark>[];
    }
    final currentMonth = formatBudgetMonthKey(now);
    if (currentMonth == '2026-10') {
      final seenTime = DateTime.utc(2026, 10, 1, 20, 0);
      return <LocalMoneyDateMark>[
        LocalMoneyDateMark(
          homeId: home.id,
          month: '2026-09',
          userId: viewerUserId,
          seenAt: seenTime,
        ),
        LocalMoneyDateMark(
          homeId: home.id,
          month: '2026-09',
          userId: partnerUserId,
          seenAt: seenTime,
        ),
      ];
    }
    return const <LocalMoneyDateMark>[];
  }
}

class _FixedV3ShellFlag extends V3ShellFlagNotifier {
  final bool enabled;
  _FixedV3ShellFlag(this.enabled);

  @override
  bool build() => enabled;
}

class _FixedActiveHomeId extends ActiveHomeNotifier {
  final String id;
  _FixedActiveHomeId(this.id);

  @override
  String? build() => id;
}

class _FixedHasPartner extends ActiveHomePartnerNotifier {
  final bool value;
  _FixedHasPartner(this.value);

  @override
  bool build() => value;
}

class _FixedAuthNotifier extends AuthNotifier {
  final CoveUser user;
  _FixedAuthNotifier(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
}

class _FixedUserProfileNotifier extends UserProfileNotifier {
  final UserProfileState initial;
  _FixedUserProfileNotifier(this.initial);

  @override
  UserProfileState build() => initial;
}

class _FixedPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _FixedPartnerProfileNotifier(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _FixedMonthlyBudgetNotifier extends MonthlyBudgetNotifier {
  final double? initial;
  _FixedMonthlyBudgetNotifier(this.initial);

  @override
  double? build() => initial;
}

class _FixedCustomCategoriesNotifier extends CustomCategoriesNotifier {
  final List<String> initial;
  _FixedCustomCategoriesNotifier(this.initial);

  @override
  List<String> build() => List<String>.unmodifiable(initial);
}

class _FixedSelectedSpendMonthNotifier extends V3SelectedSpendMonthNotifier {
  final String? initial;
  _FixedSelectedSpendMonthNotifier(this.initial);

  @override
  String? build() => initial;
}

/// Canonical five-state fixture factory for Cove v3 Spends & Add flows (`V3.2b`
/// item 7; matches `04-states-and-reminders.md` and `03-prototype/src/data.js`).
abstract final class V3SpendFixtures {
  static const Map<String, double> defaultOctoberCategoryBudgets =
      <String, double>{
    'Groceries': 12000,
    'Eating out': 4000,
    'Home': 6000,
    'Fuel': 5000,
    'Pets': 3000,
  };

  /// Builds the deterministic [V3SpendFixture] for [scenario].
  static V3SpendFixture forScenario(V3SpendScenario scenario) {
    switch (scenario) {
      case V3SpendScenario.today:
        return today();
      case V3SpendScenario.dayOne:
        return dayOne();
      case V3SpendScenario.missedPayment:
        return missedPayment();
      case V3SpendScenario.overBudget:
        return overBudget();
      case V3SpendScenario.monthEnd:
        return monthEnd();
    }
  }

  /// All five canonical state fixtures in spec order.
  static List<V3SpendFixture> allFiveStates() => <V3SpendFixture>[
        today(),
        dayOne(),
        missedPayment(),
        overBudget(),
        monthEnd(),
      ];

  /// 1. **Today** (`Wed 21 Oct 2026, 18:30`): `₹38,420` spent across `39` spends
  /// (`You ₹21,560 / 56%`, `Ancy ₹16,860 / 44%`), `₹50,000` budget, `₹11,580`
  /// left (`₹11.6K`), pace `₹1,830/day` (`₹1.8K`), keep-to `₹1,158/day` (`₹1.2K`),
  /// runs out `27 Oct`, `Eating out` `₹350` over `₹4,000`.
  static V3SpendFixture today({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
  }) {
    final now = DateTime(2026, 10, 21, 18, 30);
    return _buildPopulatedFixture(
      scenario: V3SpendScenario.today,
      now: now,
      activeMonth: '2026-10',
      viewerName: viewerName,
      partnerName: partnerName,
      monthlyBudget: 50000,
      budgetRows: <LocalBudgetMonth>[
        _budgetRow(
          month: '2026-09',
          total: 50000,
          categories: defaultOctoberCategoryBudgets,
          updatedAt: DateTime.utc(2026, 9, 1, 9, 0),
        ),
        _budgetRow(
          month: '2026-10',
          total: 50000,
          categories: defaultOctoberCategoryBudgets,
          updatedAt: DateTime.utc(2026, 10, 1, 9, 0),
        ),
      ],
      expenses: <LocalExpense>[
        ..._septemberHeldSpends(),
        ..._octoberBaseSpends(),
      ],
      subscriptions: _octoberSubscriptions(nowDay: 21, missedEmi: false),
    );
  }

  /// 2. **Day one** (`Mon 1 Jun 2026, 09:12`): brand-new household with zero
  /// spends, zero commitments, and no budget set yet.
  static V3SpendFixture dayOne({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
    bool hasPartner = false,
  }) {
    final now = DateTime(2026, 6, 1, 9, 12);
    return _buildPopulatedFixture(
      scenario: V3SpendScenario.dayOne,
      now: now,
      activeMonth: '2026-06',
      viewerName: viewerName,
      partnerName: partnerName,
      hasPartner: hasPartner,
      monthlyBudget: null,
      budgetRows: const <LocalBudgetMonth>[],
      expenses: const <LocalExpense>[],
      subscriptions: const <LocalSubscription>[],
    );
  }

  /// 3. **Missed a payment** (`Mon 26 Oct 2026, 09:40`): `Wedding loan` EMI
  /// (`₹25,201`, due `Sun 25 Oct`) slipped unpaid; day-to-day spends through
  /// `26 Oct` total `₹47,961` (`50` spends, excluding the EMI and all `22`
  /// paid bills).
  static V3SpendFixture missedPayment({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
  }) {
    final now = DateTime(2026, 10, 26, 9, 40);
    return _buildPopulatedFixture(
      scenario: V3SpendScenario.missedPayment,
      now: now,
      activeMonth: '2026-10',
      viewerName: viewerName,
      partnerName: partnerName,
      monthlyBudget: 50000,
      budgetRows: <LocalBudgetMonth>[
        _budgetRow(
          month: '2026-10',
          total: 50000,
          categories: defaultOctoberCategoryBudgets,
          updatedAt: DateTime.utc(2026, 10, 1, 9, 0),
        ),
      ],
      expenses: <LocalExpense>[
        ..._octoberBaseSpends(),
        ..._octoberLateSpends().where((e) => e.expenseDate.day <= 26),
      ],
      subscriptions: _octoberSubscriptions(nowDay: 26, missedEmi: true),
    );
  }

  /// 4. **Over budget** (`Fri 30 Oct 2026, 20:05`): `₹52,340` spent across `57`
  /// spends (`₹2,340` over `₹50,000` budget, ran out `27 Oct`, pace `₹1,745/day`
  /// / `₹1.7K`, `You ₹28,900 / 55%`, `Ancy ₹23,440 / 45%`).
  static V3SpendFixture overBudget({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
  }) {
    final now = DateTime(2026, 10, 30, 20, 5);
    return _buildPopulatedFixture(
      scenario: V3SpendScenario.overBudget,
      now: now,
      activeMonth: '2026-10',
      viewerName: viewerName,
      partnerName: partnerName,
      monthlyBudget: 50000,
      budgetRows: <LocalBudgetMonth>[
        _budgetRow(
          month: '2026-09',
          total: 50000,
          categories: defaultOctoberCategoryBudgets,
          updatedAt: DateTime.utc(2026, 9, 1, 9, 0),
        ),
        _budgetRow(
          month: '2026-10',
          total: 50000,
          categories: defaultOctoberCategoryBudgets,
          updatedAt: DateTime.utc(2026, 10, 1, 9, 0),
        ),
      ],
      expenses: <LocalExpense>[
        ..._septemberHeldSpends(),
        ..._octoberBaseSpends(),
        ..._octoberLateSpends(),
      ],
      subscriptions: _octoberSubscriptions(nowDay: 30, missedEmi: false),
    );
  }

  /// 5. **Month end** (`Sun 1 Nov 2026, 10:20`): fresh `November` (`₹0` spent
  /// on day `1/30`, `₹50,000` budget carried forward from October, `keepTo`
  /// `₹1,724/day`), with full completed `October` (`₹52,340`, over budget) and
  /// `September` (`₹46,180` of `₹50,000`, `₹3,820` left over — budget held)
  /// history present for reports and celebration checks.
  static V3SpendFixture monthEnd({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
  }) {
    final now = DateTime(2026, 11, 1, 10, 20);
    return _buildPopulatedFixture(
      scenario: V3SpendScenario.monthEnd,
      now: now,
      activeMonth: '2026-11',
      viewerName: viewerName,
      partnerName: partnerName,
      monthlyBudget: 50000,
      budgetRows: <LocalBudgetMonth>[
        _budgetRow(
          month: '2026-09',
          total: 50000,
          categories: defaultOctoberCategoryBudgets,
          updatedAt: DateTime.utc(2026, 9, 1, 9, 0),
        ),
        _budgetRow(
          month: '2026-10',
          total: 50000,
          categories: defaultOctoberCategoryBudgets,
          updatedAt: DateTime.utc(2026, 10, 1, 9, 0),
        ),
      ],
      expenses: <LocalExpense>[
        ..._septemberHeldSpends(),
        ..._octoberBaseSpends(),
        ..._octoberLateSpends(),
      ],
      subscriptions: _novemberSubscriptions(),
    );
  }

  static V3SpendFixture _buildPopulatedFixture({
    required V3SpendScenario scenario,
    required DateTime now,
    required String activeMonth,
    required String viewerName,
    required String partnerName,
    bool hasPartner = true,
    required double? monthlyBudget,
    required List<LocalBudgetMonth> budgetRows,
    required List<LocalExpense> expenses,
    required List<LocalSubscription> subscriptions,
  }) {
    final home = LocalHome(
      id: V3SpendFixture.homeId,
      name: 'Our home',
      createdAt: DateTime(2026, 6, 1, 9, 0),
      createdBy: V3SpendFixture.viewerUserId,
      currency: 'INR',
      monthlyBudget: monthlyBudget,
    );
    final authUser = CoveUser(
      id: V3SpendFixture.viewerUserId,
      email: 'saba@cove.local',
      displayName: viewerName,
    );
    final viewerProfile = UserProfileState(
      displayName: viewerName,
      email: 'saba@cove.local',
    );
    final partnerProfile = hasPartner
        ? PartnerProfileState(
            displayName: partnerName,
            userId: V3SpendFixture.partnerUserId,
          )
        : const PartnerProfileState();

    final viewerAvatar = V3AvatarPerson(
      name: viewerName,
      imageProvider: kV3FixtureAvatarImage,
    );
    final partnerAvatar = hasPartner
        ? V3AvatarPerson(
            name: partnerName,
            imageProvider: kV3FixtureAvatarImage,
          )
        : null;

    return V3SpendFixture(
      scenario: scenario,
      now: now,
      activeMonth: activeMonth,
      home: home,
      authUser: authUser,
      viewerProfile: viewerProfile,
      partnerProfile: partnerProfile,
      hasPartner: hasPartner,
      viewerAvatar: viewerAvatar,
      partnerAvatar: partnerAvatar,
      budgetRows: budgetRows,
      expenses: expenses,
      subscriptions: subscriptions,
    );
  }

  static LocalBudgetMonth _budgetRow({
    required String month,
    required double? total,
    required Map<String, double> categories,
    required DateTime updatedAt,
  }) {
    return LocalBudgetMonth(
      homeId: V3SpendFixture.homeId,
      month: month,
      total: total,
      categoryJson: encodeBudgetCategoryMap(categories),
      updatedAt: updatedAt,
      updatedBy: V3SpendFixture.viewerUserId,
    );
  }

  static LocalExpense _exp({
    required String id,
    required int year,
    required int month,
    required int day,
    required int hour,
    required int minute,
    required String title,
    required String category,
    required double amount,
    required bool byViewer,
    String paymentMethod = 'upi',
    String? notes,
  }) {
    final dt = DateTime(year, month, day, hour, minute);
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
      expenseDate: dt,
      category: catField,
      paymentMethod: paymentMethod,
      isTransfer: false,
      createdAt: dt,
    );
  }

  /// 39 October spends (`1..21 Oct 2026`, `SEED.spends`) totalling `₹38,420`:
  /// - `You`: `₹21,560` (`16` spends, `56%`)
  /// - `Ancy`: `₹16,860` (`23` spends, `44%`)
  static List<LocalExpense> _octoberBaseSpends() => <LocalExpense>[
        _exp(id: 's1', year: 2026, month: 10, day: 1, hour: 21, minute: 5, title: 'Swiggy, dinner', category: 'Eating out', amount: 520, byViewer: false, paymentMethod: 'upi'),
        _exp(id: 's2', year: 2026, month: 10, day: 1, hour: 9, minute: 50, title: 'Milk and eggs', category: 'Groceries', amount: 300, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 's3', year: 2026, month: 10, day: 2, hour: 10, minute: 40, title: 'Thick & Thin bakery', category: 'Eating out', amount: 340, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 's4', year: 2026, month: 10, day: 2, hour: 11, minute: 25, title: 'Cab to office', category: 'Fuel', amount: 300, byViewer: false, paymentMethod: 'upi'),
        _exp(id: 's5', year: 2026, month: 10, day: 3, hour: 12, minute: 10, title: 'Pet food top-up', category: 'Pets', amount: 720, byViewer: false, paymentMethod: 'card'),
        _exp(id: 's6', year: 2026, month: 10, day: 3, hour: 13, minute: 55, title: 'Vegetables', category: 'Groceries', amount: 400, byViewer: false, paymentMethod: 'cash'),
        _exp(id: 's7', year: 2026, month: 10, day: 4, hour: 14, minute: 45, title: 'Dry cleaning', category: 'Home', amount: 450, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 's8', year: 2026, month: 10, day: 5, hour: 17, minute: 35, title: 'Bulb and switch fix', category: 'Home', amount: 890, byViewer: false, paymentMethod: 'cash'),
        _exp(id: 's9', year: 2026, month: 10, day: 5, hour: 18, minute: 20, title: 'Lunch at Truffles', category: 'Eating out', amount: 600, byViewer: false, paymentMethod: 'card'),
        _exp(id: 's10', year: 2026, month: 10, day: 6, hour: 19, minute: 5, title: 'Blinkit, fruits', category: 'Groceries', amount: 460, byViewer: false, paymentMethod: 'card'),
        _exp(id: 's11', year: 2026, month: 10, day: 6, hour: 8, minute: 50, title: 'Auto', category: 'Fuel', amount: 300, byViewer: true, paymentMethod: 'cash'),
        _exp(id: 's12', year: 2026, month: 10, day: 7, hour: 22, minute: 15, title: 'Flight tickets to Chennai', category: 'Travel', amount: 9200, byViewer: true, paymentMethod: 'card'),
        _exp(id: 's13', year: 2026, month: 10, day: 8, hour: 9, minute: 25, title: 'Third Wave Coffee', category: 'Eating out', amount: 380, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 's14', year: 2026, month: 10, day: 8, hour: 10, minute: 10, title: 'Plants for the balcony', category: 'Home', amount: 600, byViewer: false, paymentMethod: 'upi'),
        _exp(id: 's15', year: 2026, month: 10, day: 9, hour: 11, minute: 55, title: "Cabo's vet check-up", category: 'Pets', amount: 530, byViewer: false, paymentMethod: 'upi'),
        _exp(id: 's16', year: 2026, month: 10, day: 10, hour: 12, minute: 45, title: 'Cushion covers', category: 'Home', amount: 780, byViewer: false, paymentMethod: 'card'),
        _exp(id: 's17', year: 2026, month: 10, day: 10, hour: 13, minute: 35, title: 'Vegetables', category: 'Groceries', amount: 400, byViewer: true, paymentMethod: 'cash'),
        _exp(id: 's18', year: 2026, month: 10, day: 11, hour: 10, minute: 40, title: 'Monthly stock-up', category: 'Groceries', amount: 2860, byViewer: false, paymentMethod: 'bank_transfer'),
        _exp(id: 's19', year: 2026, month: 10, day: 12, hour: 17, minute: 5, title: "Meghana's, dinner", category: 'Eating out', amount: 490, byViewer: true, paymentMethod: 'card'),
        _exp(id: 's20', year: 2026, month: 10, day: 12, hour: 18, minute: 50, title: 'Chai and snacks', category: 'Eating out', amount: 200, byViewer: false, paymentMethod: 'cash'),
        _exp(id: 's21', year: 2026, month: 10, day: 13, hour: 19, minute: 40, title: "Luca's fish food", category: 'Pets', amount: 250, byViewer: false, paymentMethod: 'card'),
        _exp(id: 's22', year: 2026, month: 10, day: 13, hour: 8, minute: 25, title: 'Cleaning supplies', category: 'Home', amount: 620, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 's23', year: 2026, month: 10, day: 14, hour: 8, minute: 10, title: 'Milk and bread', category: 'Groceries', amount: 404, byViewer: false, paymentMethod: 'upi'),
        _exp(id: 's24', year: 2026, month: 10, day: 14, hour: 20, minute: 50, title: 'Pizza night', category: 'Eating out', amount: 700, byViewer: false, paymentMethod: 'card'),
        _exp(id: 's25', year: 2026, month: 10, day: 15, hour: 18, minute: 10, title: 'Dentist, both of us', category: 'Health', amount: 4480, byViewer: true, paymentMethod: 'card'),
        _exp(id: 's26', year: 2026, month: 10, day: 16, hour: 11, minute: 35, title: "Lyla's grooming", category: 'Pets', amount: 524, byViewer: false, paymentMethod: 'upi'),
        _exp(id: 's27', year: 2026, month: 10, day: 16, hour: 12, minute: 20, title: 'Auto', category: 'Fuel', amount: 236, byViewer: true, paymentMethod: 'cash'),
        _exp(id: 's28', year: 2026, month: 10, day: 17, hour: 13, minute: 5, title: 'Kitchen towels and soap', category: 'Home', amount: 440, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 's29', year: 2026, month: 10, day: 17, hour: 14, minute: 50, title: 'Fruits and curd', category: 'Groceries', amount: 500, byViewer: false, paymentMethod: 'upi'),
        _exp(id: 's30', year: 2026, month: 10, day: 18, hour: 19, minute: 30, title: 'Momos', category: 'Eating out', amount: 500, byViewer: false, paymentMethod: 'upi'),
        _exp(id: 's31', year: 2026, month: 10, day: 18, hour: 18, minute: 25, title: 'Auto', category: 'Fuel', amount: 164, byViewer: true, paymentMethod: 'cash'),
        _exp(id: 's32', year: 2026, month: 10, day: 18, hour: 19, minute: 10, title: 'Bread', category: 'Groceries', amount: 96, byViewer: false, paymentMethod: 'cash'),
        _exp(id: 's33', year: 2026, month: 10, day: 19, hour: 8, minute: 55, title: 'Petrol', category: 'Fuel', amount: 1680, byViewer: false, paymentMethod: 'card'),
        _exp(id: 's34', year: 2026, month: 10, day: 19, hour: 8, minute: 45, title: 'Blinkit, milk and bread', category: 'Groceries', amount: 570, byViewer: false, paymentMethod: 'card'),
        _exp(id: 's35', year: 2026, month: 10, day: 20, hour: 21, minute: 40, title: 'Toit', category: 'Eating out', amount: 620, byViewer: true, paymentMethod: 'card', notes: 'Friday drinks with Ria'),
        _exp(id: 's36', year: 2026, month: 10, day: 20, hour: 10, minute: 20, title: "Luca's filter cartridge", category: 'Pets', amount: 285, byViewer: false, paymentMethod: 'card'),
        _exp(id: 's37', year: 2026, month: 10, day: 21, hour: 16, minute: 30, title: 'Diwali gifts for Amma, Appa', category: 'Gifts', amount: 2491, byViewer: false, paymentMethod: 'card', notes: 'Silk saree and a watch'),
        _exp(id: 's38', year: 2026, month: 10, day: 21, hour: 11, minute: 20, title: "Namdhari's, the big run", category: 'Groceries', amount: 2640, byViewer: true, paymentMethod: 'bank_transfer', notes: 'Diwali week stock-up'),
        _exp(id: 's39', year: 2026, month: 10, day: 21, hour: 11, minute: 5, title: 'Auto to the market', category: 'Fuel', amount: 500, byViewer: true, paymentMethod: 'cash'),
      ];

  /// 18 late-October spends (`22..30 Oct 2026`, `SEED.lateOct`) adding `₹13,920`
  /// so full October totals `₹52,340` (`₹2,340` over `₹50,000`, crossing on `27 Oct`).
  static List<LocalExpense> _octoberLateSpends() => <LocalExpense>[
        _exp(id: 'l1', year: 2026, month: 10, day: 22, hour: 11, minute: 25, title: 'Diwali lights', category: 'Home', amount: 1240, byViewer: true, paymentMethod: 'card'),
        _exp(id: 'l2', year: 2026, month: 10, day: 22, hour: 12, minute: 10, title: 'Lyla and Cabo, vet', category: 'Pets', amount: 891, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 'l3', year: 2026, month: 10, day: 22, hour: 13, minute: 55, title: 'Corner House, dessert', category: 'Eating out', amount: 420, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 'l4', year: 2026, month: 10, day: 23, hour: 14, minute: 45, title: "Riya's birthday gift", category: 'Gifts', amount: 1450, byViewer: false, paymentMethod: 'card'),
        _exp(id: 'l5', year: 2026, month: 10, day: 23, hour: 17, minute: 35, title: 'Blinkit, Diwali snacks', category: 'Groceries', amount: 671, byViewer: false, paymentMethod: 'card'),
        _exp(id: 'l6', year: 2026, month: 10, day: 24, hour: 18, minute: 20, title: 'Lunch with Amma and Appa', category: 'Eating out', amount: 1480, byViewer: false, paymentMethod: 'card'),
        _exp(id: 'l7', year: 2026, month: 10, day: 24, hour: 19, minute: 5, title: 'Cab to the airport', category: 'Fuel', amount: 730, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 'l8', year: 2026, month: 10, day: 25, hour: 21, minute: 5, title: 'Swiggy, dinner', category: 'Eating out', amount: 560, byViewer: false, paymentMethod: 'upi'),
        _exp(id: 'l9', year: 2026, month: 10, day: 25, hour: 8, minute: 40, title: 'Vegetables and fruit', category: 'Groceries', amount: 599, byViewer: true, paymentMethod: 'cash'),
        _exp(id: 'l10', year: 2026, month: 10, day: 26, hour: 9, minute: 25, title: 'Guest room bedsheets', category: 'Home', amount: 1100, byViewer: false, paymentMethod: 'card'),
        _exp(id: 'l11', year: 2026, month: 10, day: 26, hour: 10, minute: 10, title: 'Treats for Lyla and Cabo', category: 'Pets', amount: 400, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 'l12', year: 2026, month: 10, day: 27, hour: 11, minute: 55, title: "Namdhari's, top-up", category: 'Groceries', amount: 1180, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 'l13', year: 2026, month: 10, day: 27, hour: 12, minute: 45, title: 'Sweets for the neighbours', category: 'Gifts', amount: 659, byViewer: false, paymentMethod: 'cash'),
        _exp(id: 'l14', year: 2026, month: 10, day: 27, hour: 13, minute: 35, title: 'Third Wave Coffee', category: 'Eating out', amount: 380, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 'l15', year: 2026, month: 10, day: 28, hour: 14, minute: 20, title: 'Auto', category: 'Fuel', amount: 500, byViewer: true, paymentMethod: 'cash'),
        _exp(id: 'l16', year: 2026, month: 10, day: 29, hour: 17, minute: 5, title: 'Plumber, kitchen tap', category: 'Home', amount: 600, byViewer: true, paymentMethod: 'cash'),
        _exp(id: 'l17', year: 2026, month: 10, day: 29, hour: 18, minute: 50, title: 'Milk and eggs', category: 'Groceries', amount: 400, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 'l18', year: 2026, month: 10, day: 30, hour: 20, minute: 50, title: 'Pizza night', category: 'Eating out', amount: 660, byViewer: false, paymentMethod: 'card'),
      ];

  /// Completed September 2026 spends (`SEED.past[0]`) totalling `₹46,180`
  /// (`You ₹24,600`, `Ancy ₹21,580`; `₹3,820` under `₹50,000` -> Budget held
  /// celebration `486:15440`, plus `"Namdhari's"` at `₹842` for `"Last time ₹842"`).
  static List<LocalExpense> _septemberHeldSpends() => <LocalExpense>[
        _exp(id: 'sep_1', year: 2026, month: 9, day: 2, hour: 10, minute: 30, title: 'Monthly stock-up', category: 'Groceries', amount: 3100, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 'sep_2', year: 2026, month: 9, day: 6, hour: 18, minute: 15, title: 'Weekend groceries', category: 'Groceries', amount: 7458, byViewer: false, paymentMethod: 'upi'),
        _exp(id: 'sep_3', year: 2026, month: 9, day: 12, hour: 14, minute: 0, title: 'Goa trip stay', category: 'Travel', amount: 6800, byViewer: false, paymentMethod: 'card'),
        _exp(id: 'sep_4', year: 2026, month: 9, day: 12, hour: 19, minute: 20, title: 'Goa cabs and ferry', category: 'Travel', amount: 3100, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 'sep_5', year: 2026, month: 9, day: 13, hour: 16, minute: 45, title: 'Ganesh Chaturthi gifts', category: 'Gifts', amount: 2900, byViewer: false, paymentMethod: 'card'),
        _exp(id: 'sep_6', year: 2026, month: 9, day: 15, hour: 11, minute: 10, title: 'Festive sweets', category: 'Gifts', amount: 1700, byViewer: false, paymentMethod: 'upi'),
        _exp(id: 'sep_7', year: 2026, month: 9, day: 18, hour: 17, minute: 0, title: 'Home supplies and curtains', category: 'Home', amount: 5900, byViewer: true, paymentMethod: 'card'),
        _exp(id: 'sep_8', year: 2026, month: 9, day: 20, hour: 9, minute: 30, title: 'Petrol and cab rides', category: 'Fuel', amount: 4300, byViewer: true, paymentMethod: 'card'),
        _exp(id: 'sep_9', year: 2026, month: 9, day: 22, hour: 18, minute: 0, title: 'Pharmacy and check-up', category: 'Health', amount: 4100, byViewer: true, paymentMethod: 'upi'),
        _exp(id: 'sep_10', year: 2026, month: 9, day: 25, hour: 20, minute: 30, title: 'Dinners out', category: 'Eating out', amount: 3120, byViewer: false, paymentMethod: 'card'),
        _exp(id: 'sep_11', year: 2026, month: 9, day: 27, hour: 12, minute: 0, title: 'Lyla and Cabo food', category: 'Pets', amount: 2860, byViewer: false, paymentMethod: 'upi'),
        _exp(id: 'sep_12', year: 2026, month: 9, day: 29, hour: 19, minute: 10, title: "Namdhari's", category: 'Groceries', amount: 842, byViewer: true, paymentMethod: 'upi'),
      ];

  static LocalSubscription _sub({
    required String id,
    required String name,
    required double amount,
    required DateTime nextBillingDate,
    String category = 'Utilities',
    int? totalInstallments,
    int? paidInstallments,
  }) {
    return LocalSubscription(
      id: id,
      homeId: V3SpendFixture.homeId,
      name: name,
      amount: amount,
      currency: 'INR',
      billingCycle: 'monthly',
      nextBillingDate: nextBillingDate,
      category: category,
      isActive: true,
      isPrivate: false,
      totalInstallments: totalInstallments,
      paidInstallments: paidInstallments,
      createdBy: V3SpendFixture.viewerUserId,
      createdAt: DateTime(2026, 6, 1),
    );
  }

  /// Household bills (`₹1,45,907/month` across `22` items) + `Wedding loan` EMI
  /// (`₹25,201`), proving bills and EMIs never enter `MonthSpendTotals.spent`.
  static List<LocalSubscription> _octoberSubscriptions({
    required int nowDay,
    required bool missedEmi,
  }) {
    const bills = <(String, String, double, int, String)>[
      ('u1', 'Rent', 85000, 2, 'Rent'),
      ('u2', 'Car parking', 2500, 2, 'Car'),
      ('u3', "Lyla & Cabo's food", 6800, 4, 'Pets'),
      ('u4', 'Home Wi-Fi', 1178, 5, 'Internet'),
      ('u5', 'Dog walker', 4000, 6, 'Pets'),
      ('u6', 'Milk', 2700, 6, 'Home'),
      ('u7', 'Newspaper', 450, 6, 'Home'),
      ('u8', 'House help', 9000, 7, 'Home'),
      ('u9', 'Cook', 7500, 7, 'Home'),
      ('u10', 'Mobile plans', 1198, 9, 'Phone'),
      ('u11', 'Cult gym', 2999, 9, 'Fitness'),
      ('u12', 'Water cans', 600, 10, 'Home'),
      ('u13', 'Netflix', 649, 11, 'Streaming'),
      ('u14', 'Car wash', 900, 12, 'Car'),
      ('u15', 'iCloud', 219, 13, 'Cloud'),
      ('u16', 'Electricity', 5736, 14, 'Home'),
      ('u17', 'Piped gas', 900, 14, 'Home'),
      ('u18', 'Spotify', 179, 16, 'Music'),
      ('u19', 'YouTube Premium', 299, 19, 'Streaming'),
      ('u20', 'Laundry', 1500, 20, 'Home'),
      ('u21', 'Pet daycare', 8000, 20, 'Pets'),
      ('u22', 'Car insurance', 3600, 22, 'Insurance'),
    ];

    return <LocalSubscription>[
      for (final (id, name, amt, dueDay, cat) in bills)
        _sub(
          id: id,
          name: name,
          amount: amt,
          category: cat,
          nextBillingDate: dueDay <= nowDay
              ? DateTime(2026, 11, dueDay)
              : DateTime(2026, 10, dueDay),
        ),
      _sub(
        id: 'e1',
        name: 'Wedding loan',
        amount: 25201,
        category: 'EMI',
        nextBillingDate:
            missedEmi ? DateTime(2026, 10, 25) : DateTime(2026, 11, 25),
        totalInstallments: 48,
        paidInstallments: 14,
      ),
    ];
  }

  static List<LocalSubscription> _novemberSubscriptions() =>
      _octoberSubscriptions(nowDay: 0, missedEmi: false)
          .map(
            (s) => s.copyWith(
              nextBillingDate: DateTime(2026, 11, s.nextBillingDate.day),
            ),
          )
          .toList(growable: false);
}
