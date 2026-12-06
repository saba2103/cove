import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, kIsWeb, listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/habits/habit_schedule.dart';
import '../../features/habits/habit_streak_calculator.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/user_profile_controller.dart';
import '../../features/routines/routine_controller.dart';
import '../../features/routines/routine_models.dart';
import '../../features/today/today_controller.dart';
import '../../features/today/today_models.dart';
import '../more/todo_data.dart' show buildTodoListViews, todoOwnerPeople;
import '../more/todo_providers.dart' show v3TodoListsProvider;
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../charts/v3_week_dots.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/commitment_sources.dart';
import '../income/income_data.dart';
import '../money/money_maths.dart';
import '../money/money_providers.dart';
import '../reports/report_data.dart';
import '../reports/report_maths.dart';
import '../savings/saving_maths.dart' show V3ComingUpSipItem;
import '../spends/budget_months.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../time/time_occurrences.dart' show CoveTimeZone;
import '../time/time_page_providers.dart';
import '../widgets/v3_avatar_stack.dart';
import 'home_headline.dart';
import 'home_widget_registry.dart';
import 'v3_home_savings_data.dart';
import 'v3_home_layout_controller.dart';
import 'v3_home_money_left_data.dart';
import 'v3_home_more_widgets_data.dart';
import 'v3_home_time_widgets_data.dart';
import 'v3_home_photo_controller.dart';
import 'v3_home_time.dart';

bool _sameAvatarPerson(V3AvatarPerson? a, V3AvatarPerson? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null) return false;
  return a.name == b.name &&
      a.avatarUrl == b.avatarUrl &&
      a.imageProvider == b.imageProvider;
}

bool _sameAvatarPeople(List<V3AvatarPerson> a, List<V3AvatarPerson> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!_sameAvatarPerson(a[i], b[i])) return false;
  }
  return true;
}

int _hashAvatarPerson(V3AvatarPerson? p) =>
    p == null ? 0 : Object.hash(p.name, p.avatarUrl, p.imageProvider);

int _hashAvatarPeople(List<V3AvatarPerson> people) =>
    Object.hashAll(people.map(_hashAvatarPerson));

/// Immutable input model for `Widget/Spent` (`486:11051`, `486:11478`).
@immutable
class V3SpentWidgetData {
  /// Day-to-day spends logged in the active budget month (transfers and
  /// bill/EMI mirrors excluded, the same set as the Spends page).
  final double spent;

  /// Active monthly spend budget (`null` or `<= 0` when unset).
  final double? budget;

  /// Spent more than the pro-rata share of [budget] so far this month
  /// (`MonthSpendTotals.isAheadOfProRataPace`). Draws the number in burnt
  /// only while not over budget (change 01).
  final bool isAheadOfPace;

  const V3SpentWidgetData({
    required this.spent,
    this.budget,
    this.isAheadOfPace = false,
  });

  bool get hasBudget => budget != null && budget! > 0;

  /// Signed `budget - spent` in paise, the same rule as
  /// `computeMonthSpendTotals` (`leftPaise < 0` is over budget), so Home and
  /// Spends always agree.
  int get _leftPaise => spendAmountInPaise(budget! - spent);

  /// Day-to-day spends are more than the budget (change 01). Exactly on
  /// budget is not over.
  bool get isOverBudget => hasBudget && _leftPaise < 0;

  /// How far over the budget (`0.0` when not over).
  double get overBy => isOverBudget ? -_leftPaise / 100.0 : 0.0;

  double get filledShare => hasBudget ? (spent / budget!).clamp(0.0, 1.0) : 0.0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3SpentWidgetData &&
          other.spent == spent &&
          other.budget == budget &&
          other.isAheadOfPace == isAheadOfPace);

  @override
  int get hashCode => Object.hash(spent, budget, isAheadOfPace);
}

/// Visual state variants of `Widget/Bills` (`486:11196`).
enum V3BillsState {
  /// Next unpaid commitment in the current month (`486:11197`).
  toPay,

  /// Single bill just marked paid (`486:11209`).
  paid,

  /// Every bill for the current month is paid (`486:11221`, `486:11727`).
  allPaid,

  /// Active bills exist in later months, with nothing due or paid in this month.
  nothingDue,

  /// Upcoming bills preview at the tail of the month (`486:11243`).
  upcoming,

  /// Household has not added any bill commitments yet.
  empty,
}

/// Immutable input model for `Widget/Bills` (`486:11196`, `486:11479`, `486:11727`).
@immutable
class V3BillsWidgetData {
  final V3BillsState state;

  /// Remaining unpaid bill amount for the month (`₹X` in `"₹X left of ₹Y"`).
  final double leftAmount;

  /// Total bill amount for the month (`₹Y` in `"₹X left of ₹Y"` or `"₹Y paid for <Month>"`).
  final double totalMonthAmount;

  /// Full month name for `All paid!` (`"October"`).
  final String monthName;

  /// Next unpaid commitment (when [state] is [V3BillsState.toPay] or [V3BillsState.paid]).
  final LocalSubscription? nextCommitment;

  /// Display due date of [nextCommitment] or next upcoming commitment (`Nothing due till 2 Nov`).
  final DateTime? dueDate;

  /// Total count of bills and first bill name for [V3BillsState.upcoming].
  final int upcomingBillCount;
  final String? firstUpcomingBillName;

  const V3BillsWidgetData({
    required this.state,
    this.leftAmount = 0.0,
    this.totalMonthAmount = 0.0,
    this.monthName = '',
    this.nextCommitment,
    this.dueDate,
    this.upcomingBillCount = 0,
    this.firstUpcomingBillName,
  });

  const V3BillsWidgetData.empty({this.monthName = ''})
      : state = V3BillsState.empty,
        leftAmount = 0.0,
        totalMonthAmount = 0.0,
        nextCommitment = null,
        dueDate = null,
        upcomingBillCount = 0,
        firstUpcomingBillName = null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3BillsWidgetData &&
          other.state == state &&
          other.leftAmount == leftAmount &&
          other.totalMonthAmount == totalMonthAmount &&
          other.monthName == monthName &&
          other.nextCommitment == nextCommitment &&
          other.dueDate == dueDate &&
          other.upcomingBillCount == upcomingBillCount &&
          other.firstUpcomingBillName == firstUpcomingBillName);

  @override
  int get hashCode => Object.hash(
        state,
        leftAmount,
        totalMonthAmount,
        monthName,
        nextCommitment,
        dueDate,
        upcomingBillCount,
        firstUpcomingBillName,
      );
}

/// Single resolved plan occurrence for `Widget/Next plan` (`486:11061`, `486:11480`).
@immutable
class V3PlanItem {
  final String id;
  final String title;
  final DateTime startTime;
  final DateTime? endTime;
  final bool isAllDay;
  final List<V3AvatarPerson> people;

  const V3PlanItem({
    required this.id,
    required this.title,
    required this.startTime,
    this.endTime,
    this.isAllDay = false,
    required this.people,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3PlanItem &&
          other.id == id &&
          other.title == title &&
          other.startTime == startTime &&
          other.endTime == endTime &&
          other.isAllDay == isAllDay &&
          _sameAvatarPeople(other.people, people));

  @override
  int get hashCode => Object.hash(
        id,
        title,
        startTime,
        endTime,
        isAllDay,
        _hashAvatarPeople(people),
      );
}

/// Immutable input model for `Widget/Next plan` (`486:11061`, `486:11480`).
@immutable
class V3NextPlanWidgetData {
  final DateTime now;
  final V3PlanItem? nextPlan;

  const V3NextPlanWidgetData({
    required this.now,
    this.nextPlan,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3NextPlanWidgetData &&
          other.now == now &&
          other.nextPlan == nextPlan);

  @override
  int get hashCode => Object.hash(now, nextPlan);
}

/// Single open task entry rendered inside `Widget/To-do (wide)` (`486:11172`, `486:11523`).
@immutable
class V3TodoItemEntry {
  final String id;
  final String title;
  final String listId;
  final String listName;
  final List<V3AvatarPerson> people;

  const V3TodoItemEntry({
    required this.id,
    required this.title,
    required this.listId,
    required this.listName,
    required this.people,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3TodoItemEntry &&
          other.id == id &&
          other.title == title &&
          other.listId == listId &&
          other.listName == listName &&
          _sameAvatarPeople(other.people, people));

  @override
  int get hashCode => Object.hash(
        id,
        title,
        listId,
        listName,
        _hashAvatarPeople(people),
      );
}

/// Immutable input model for `Widget/To-do (wide)` (`486:11172`, `486:11523`).
@immutable
class V3TodoWidgetData {
  final int openCount;
  final List<V3TodoItemEntry> items;

  const V3TodoWidgetData({
    required this.openCount,
    required this.items,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3TodoWidgetData &&
          other.openCount == openCount &&
          listEquals(other.items, items));

  @override
  int get hashCode => Object.hash(openCount, Object.hashAll(items));
}

/// Single habit option entry for `Widget/Habits` and `Sheet · Show the streak for`
/// (`486:11283`, `486:11868`).
@immutable
class V3HabitOptionItem {
  final String id;
  final String name;
  final int streak;
  final bool isDoneToday;
  final bool isDueToday;
  final bool isWeekly;
  final int? targetPerWeek;
  final String frequencyLabel;
  final bool canCheckIn;
  final LocalHabit? localHabit;

  const V3HabitOptionItem({
    required this.id,
    required this.name,
    required this.streak,
    required this.isDoneToday,
    required this.isDueToday,
    this.isWeekly = false,
    this.targetPerWeek,
    this.frequencyLabel = 'Every day',
    this.canCheckIn = false,
    this.localHabit,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3HabitOptionItem &&
          other.id == id &&
          other.name == name &&
          other.streak == streak &&
          other.isDoneToday == isDoneToday &&
          other.isDueToday == isDueToday &&
          other.isWeekly == isWeekly &&
          other.targetPerWeek == targetPerWeek &&
          other.frequencyLabel == frequencyLabel &&
          other.canCheckIn == canCheckIn &&
          other.localHabit == localHabit);

  @override
  int get hashCode => Object.hash(
        id,
        name,
        streak,
        isDoneToday,
        isDueToday,
        isWeekly,
        targetPerWeek,
        frequencyLabel,
        canCheckIn,
        localHabit,
      );
}

/// Immutable input model for `Widget/Habits` (`486:11283`).
@immutable
class V3HabitWidgetData {
  final DateTime now;
  final List<V3HabitOptionItem> habits;
  final V3HabitOptionItem? selectedHabit;
  final List<V3WeekDotState> weekStates;

  const V3HabitWidgetData({
    required this.now,
    this.habits = const <V3HabitOptionItem>[],
    this.selectedHabit,
    this.weekStates = const <V3WeekDotState>[
      V3WeekDotState.empty,
      V3WeekDotState.empty,
      V3WeekDotState.today,
      V3WeekDotState.empty,
      V3WeekDotState.empty,
      V3WeekDotState.empty,
      V3WeekDotState.empty,
    ],
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3HabitWidgetData &&
          other.now == now &&
          listEquals(other.habits, habits) &&
          other.selectedHabit == selectedHabit &&
          listEquals(other.weekStates, weekStates));

  @override
  int get hashCode => Object.hash(
        now,
        Object.hashAll(habits),
        selectedHabit,
        Object.hashAll(weekStates),
      );
}

/// Immutable input model for `Widget/Loan-free` (`486:11123`).
@immutable
class V3LoanFreeWidgetData {
  /// Remaining instalment amount across active EMIs (`₹X` in `"₹X left"`).
  final double remainingAmount;

  /// Total instalment amount across active EMIs (`₹Y` in `"of ₹Y"`).
  final double totalAmount;

  /// Month and year of the final EMI instalment (`"Aug ’29"`).
  final DateTime lastInstalmentMonth;

  /// Descending balance periods fed into [V3Candles.onBurnt].
  final List<num> candleCounts;

  /// Number of leading periods already paid (`paidCount` in [V3Candles.onBurnt]).
  final int paidCandleCount;

  const V3LoanFreeWidgetData({
    required this.remainingAmount,
    required this.totalAmount,
    required this.lastInstalmentMonth,
    required this.candleCounts,
    required this.paidCandleCount,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3LoanFreeWidgetData &&
          other.remainingAmount == remainingAmount &&
          other.totalAmount == totalAmount &&
          other.lastInstalmentMonth == lastInstalmentMonth &&
          listEquals(other.candleCounts, candleCounts) &&
          other.paidCandleCount == paidCandleCount);

  @override
  int get hashCode => Object.hash(
        remainingAmount,
        totalAmount,
        lastInstalmentMonth,
        Object.hashAll(candleCounts),
        paidCandleCount,
      );
}

/// Per-person chosen habit ID for Home's `Habit` widget (`V3.1d`; moves into
/// `LocalHomeLayouts.layoutJson` options in `V3.1e`).
class SelectedHomeHabitIdNotifier extends Notifier<String?> {
  static const String prefKeyPrefix = 'v3_home_habit_pick_';
  static final Map<String, String> cachedSelections = <String, String>{};

  static void resetTestState() {
    cachedSelections.clear();
  }

  static String _scopeKey(String? homeId, String? userId) {
    final h = (homeId ?? 'default').replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final u = (userId ?? 'viewer').replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${h}_$u';
  }

  @override
  String? build() {
    final homeId = ref.watch(activeHomeIdProvider);
    final userId = ref.watch(authProvider).value?.id;
    final scope = _scopeKey(homeId, userId);
    final cached = cachedSelections[scope];
    if (cached != null) return cached;
    _hydrate(scope);
    return null;
  }

  Future<void> _hydrate(String scope) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('$prefKeyPrefix$scope');
      if (saved == null || saved.isEmpty) return;
      cachedSelections[scope] = saved;
      final currentScope = _scopeKey(
        ref.read(activeHomeIdProvider),
        ref.read(authProvider).value?.id,
      );
      if (currentScope == scope && state != saved) {
        state = saved;
      }
    } catch (_) {}
  }

  Future<void> selectHabit(String? habitId) async {
    final scope = _scopeKey(
      ref.read(activeHomeIdProvider),
      ref.read(authProvider).value?.id,
    );
    if (habitId == null || habitId.isEmpty) {
      cachedSelections.remove(scope);
      state = null;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('$prefKeyPrefix$scope');
      } catch (_) {}
      return;
    }
    cachedSelections[scope] = habitId;
    state = habitId;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$prefKeyPrefix$scope', habitId);
    } catch (_) {}
  }
}

final selectedHomeHabitIdProvider =
    NotifierProvider<SelectedHomeHabitIdNotifier, String?>(
  SelectedHomeHabitIdNotifier.new,
);

/// Immutable input model for `V3MissedPaymentCard` (`486:11689`).
@immutable
class V3MissedPaymentCardData {
  /// Oldest unpaid commitment whose due date is strictly before today.
  final LocalSubscription oldestCommitment;

  /// Zoned due date of [oldestCommitment].
  final DateTime dueDate;

  /// Total number of slipped commitments (`>= 1`).
  final int totalCount;

  const V3MissedPaymentCardData({
    required this.oldestCommitment,
    required this.dueDate,
    this.totalCount = 1,
  });

  /// Extra slipped commitments beyond [oldestCommitment] (`0` when single).
  int get additionalCount => math.max(0, totalCount - 1);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3MissedPaymentCardData &&
          other.oldestCommitment == oldestCommitment &&
          other.dueDate == dueDate &&
          other.totalCount == totalCount);

  @override
  int get hashCode => Object.hash(oldestCommitment, dueDate, totalCount);
}

/// Immutable input model for `V3MonthReportReadyCard` (`486:11757`).
@immutable
class V3MonthReportReadyCardData {
  /// Canonical `'YYYY-MM'` month key of the ready report (`'2026-10'`).
  final String month;

  /// Full month name (`'October'`).
  final String monthName;

  const V3MonthReportReadyCardData({
    required this.month,
    required this.monthName,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3MonthReportReadyCardData &&
          other.month == month &&
          other.monthName == monthName);

  @override
  int get hashCode => Object.hash(month, monthName);
}

/// Immutable input model for `V3PaydayGiveItAJobCard` (`486:11826`).
@immutable
class V3PaydayGiveItAJobCardData {
  /// Canonical `'YYYY-MM'` month key (`'2026-11'`).
  final String month;

  /// Unplanned regular monthly pay (`PayPlan.noJobYet`, `> 0`).
  final double unplannedAmount;

  const V3PaydayGiveItAJobCardData({
    required this.month,
    required this.unplannedAmount,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3PaydayGiveItAJobCardData &&
          other.month == month &&
          areSameMoneyAmounts(other.unplannedAmount, unplannedAmount));

  @override
  int get hashCode => Object.hash(month, moneyAmountInPaise(unplannedAmount));
}

/// Day-one onboarding checklist state on `V3Home` (`486:35617`, `V3.3h` Part 2d).
@immutable
class V3HomeDayOneState {
  final bool hasIncome;
  final bool hasPartner;
  final bool hasPlan;
  final bool hasOtherRecords;
  final String partnerDisplayName;

  /// A monthly budget is set: the "Set a monthly budget" step is done
  /// (V3.12h). A budget also counts in [hasOtherRecords], so the exit rule
  /// below is unchanged.
  final bool hasBudget;

  const V3HomeDayOneState({
    required this.hasIncome,
    required this.hasPartner,
    required this.hasPlan,
    required this.hasOtherRecords,
    this.partnerDisplayName = 'Partner',
    this.hasBudget = false,
  });

  /// `true` while the home has no non-onboarding records and at least one of
  /// income, partner and plan is still missing (unchanged in V3.12h).
  bool get showDayOneBody =>
      !hasOtherRecords && !(hasIncome && hasPartner && hasPlan);

  /// Title for step `02` (`"Invite Ancy"` when a custom partner name exists,
  /// `"Invite your partner"` when generic).
  String get inviteTitle {
    final trimmed = partnerDisplayName.trim();
    if (trimmed.isNotEmpty &&
        trimmed.toLowerCase() != 'partner' &&
        trimmed.toLowerCase() != 'you') {
      return 'Invite $trimmed';
    }
    return 'Invite your partner';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3HomeDayOneState &&
          other.hasIncome == hasIncome &&
          other.hasPartner == hasPartner &&
          other.hasPlan == hasPlan &&
          other.hasOtherRecords == hasOtherRecords &&
          other.hasBudget == hasBudget &&
          other.partnerDisplayName == partnerDisplayName);

  @override
  int get hashCode => Object.hash(
        hasIncome,
        hasPartner,
        hasPlan,
        hasOtherRecords,
        partnerDisplayName,
        hasBudget,
      );
}

/// Household viewer + partner identity resolved for Home's header and avatar
/// badges.
@immutable
class V3HomeHeaderData {
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;
  final String? currentUserId;
  final String? partnerUserId;

  const V3HomeHeaderData({
    required this.viewer,
    this.partner,
    this.currentUserId,
    this.partnerUserId,
  });

  List<V3AvatarPerson> get people => <V3AvatarPerson>[
        viewer,
        ?partner,
      ];

  String get namesLabel =>
      partner != null ? '${viewer.name} and ${partner!.name}' : viewer.name;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3HomeHeaderData &&
          _sameAvatarPerson(other.viewer, viewer) &&
          _sameAvatarPerson(other.partner, partner) &&
          other.currentUserId == currentUserId &&
          other.partnerUserId == partnerUserId);

  @override
  int get hashCode => Object.hash(
        _hashAvatarPerson(viewer),
        _hashAvatarPerson(partner),
        currentUserId,
        partnerUserId,
      );
}

/// Aggregated Home widget data assembled from existing Cove providers.
@immutable
class V3HomeData {
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;
  final HomeHeadline headline;
  final V3MissedPaymentCardData? missedPayment;
  final V3MonthReportReadyCardData? monthReportReady;
  final V3PaydayGiveItAJobCardData? paydayGiveItAJob;
  final V3SpentWidgetData spent;
  final V3BillsWidgetData bills;
  final V3NextPlanWidgetData nextPlan;
  final V3HabitWidgetData habit;
  final V3TodoWidgetData todo;
  final V3LoanFreeWidgetData? loanFree;
  final V3HomePhotoState photo;

  /// Home `Savings` widget (`V3.6i`); `null` with no savings records.
  final V3SavingsWidgetData? savings;

  /// Home `Goal` widget (`V3.6i`); `null` with no open goal.
  final V3GoalWidgetData? goals;

  /// Home `Big days` widget (`V3.7m`); `null` with no big day ahead.
  final V3BigDaysWidgetData? bigDays;

  /// Home `Mood` widget (`V3.12i`). Snapshot only (tests, goldens): when
  /// `null` the widget reads `v3MoodWidgetDataProvider` itself, so Home's
  /// snapshot never holds the mood and paper streams open.
  final V3MoodWidgetData? mood;

  /// Home `Documents` widget (`V3.12i`); as [mood], with
  /// `v3DocumentsWidgetDataProvider`.
  final V3DocumentsWidgetData? documents;

  /// Home `Routines` and `Free together` widgets (`V3.12j`); as [mood],
  /// with `v3RoutinesWidgetDataProvider` / `v3FreeTogetherWidgetDataProvider`.
  final V3RoutinesWidgetData? routines;
  final V3FreeTogetherWidgetData? freeTogether;

  /// Home `Money left` widget (`V3.12p`). Live [v3HomeDataProvider] fills it
  /// (`Add a widget` offers Money left only with income); when `null` the
  /// widget reads `v3MoneyLeftWidgetDataProvider` itself.
  final V3MoneyLeftWidgetData? moneyLeft;

  /// First missed by-you SIP (`V3.6f`), the second top card in rule 5 order.
  final V3ComingUpSipItem? missedSaving;
  final bool isDayOne;
  final bool isEditing;

  V3HomeData({
    required this.viewer,
    this.partner,
    required this.headline,
    this.missedPayment,
    this.monthReportReady,
    this.paydayGiveItAJob,
    required this.spent,
    required this.bills,
    required this.nextPlan,
    V3HabitWidgetData? habit,
    required this.todo,
    this.loanFree,
    this.photo = const V3HomePhotoState(),
    this.savings,
    this.goals,
    this.bigDays,
    this.mood,
    this.documents,
    this.routines,
    this.freeTogether,
    this.moneyLeft,
    this.missedSaving,
    this.isDayOne = false,
    this.isEditing = false,
  }) : habit = habit ?? V3HabitWidgetData(now: nextPlan.now);

  List<V3AvatarPerson> get headerPeople => <V3AvatarPerson>[
        viewer,
        ?partner,
      ];

  String get headerNamesLabel =>
      partner != null ? '${viewer.name} and ${partner!.name}' : viewer.name;

  V3HomeData copyWith({
    V3AvatarPerson? viewer,
    V3AvatarPerson? partner,
    HomeHeadline? headline,
    V3MissedPaymentCardData? missedPayment,
    bool clearMissedPayment = false,
    V3MonthReportReadyCardData? monthReportReady,
    bool clearMonthReportReady = false,
    V3PaydayGiveItAJobCardData? paydayGiveItAJob,
    bool clearPaydayGiveItAJob = false,
    V3SpentWidgetData? spent,
    V3BillsWidgetData? bills,
    V3NextPlanWidgetData? nextPlan,
    V3HabitWidgetData? habit,
    V3TodoWidgetData? todo,
    V3LoanFreeWidgetData? loanFree,
    V3HomePhotoState? photo,
    V3SavingsWidgetData? savings,
    V3GoalWidgetData? goals,
    V3BigDaysWidgetData? bigDays,
    V3MoodWidgetData? mood,
    V3DocumentsWidgetData? documents,
    V3RoutinesWidgetData? routines,
    V3FreeTogetherWidgetData? freeTogether,
    V3MoneyLeftWidgetData? moneyLeft,
    V3ComingUpSipItem? missedSaving,
    bool clearMissedSaving = false,
    bool? isDayOne,
    bool? isEditing,
  }) {
    return V3HomeData(
      viewer: viewer ?? this.viewer,
      partner: partner ?? this.partner,
      headline: headline ?? this.headline,
      missedPayment: clearMissedPayment
          ? null
          : (missedPayment ?? this.missedPayment),
      monthReportReady: clearMonthReportReady
          ? null
          : (monthReportReady ?? this.monthReportReady),
      paydayGiveItAJob: clearPaydayGiveItAJob
          ? null
          : (paydayGiveItAJob ?? this.paydayGiveItAJob),
      spent: spent ?? this.spent,
      bills: bills ?? this.bills,
      nextPlan: nextPlan ?? this.nextPlan,
      habit: habit ?? this.habit,
      todo: todo ?? this.todo,
      loanFree: loanFree ?? this.loanFree,
      photo: photo ?? this.photo,
      savings: savings ?? this.savings,
      goals: goals ?? this.goals,
      bigDays: bigDays ?? this.bigDays,
      mood: mood ?? this.mood,
      documents: documents ?? this.documents,
      routines: routines ?? this.routines,
      freeTogether: freeTogether ?? this.freeTogether,
      moneyLeft: moneyLeft ?? this.moneyLeft,
      missedSaving:
          clearMissedSaving ? null : (missedSaving ?? this.missedSaving),
      isDayOne: isDayOne ?? this.isDayOne,
      isEditing: isEditing ?? this.isEditing,
    );
  }
}

/// Resolves viewer/partner [V3AvatarPerson] avatars for an `owner` or `createdBy` token.
List<V3AvatarPerson> resolveV3OwnerPeople({
  required String? rawOwner,
  String? fallbackCreatorId,
  required String? currentUserId,
  required String? partnerUserId,
  required V3AvatarPerson viewer,
  required V3AvatarPerson? partner,
}) {
  if (partner == null) {
    return <V3AvatarPerson>[viewer];
  }

  final normalized = rawOwner?.trim().toLowerCase();
  if (normalized == 'both' || normalized == 'either') {
    return <V3AvatarPerson>[viewer, partner];
  }
  if (normalized != null && normalized.isNotEmpty) {
    if (normalized == 'me' ||
        normalized == 'you' ||
        (currentUserId != null &&
            currentUserId.isNotEmpty &&
            normalized == currentUserId.toLowerCase()) ||
        normalized == viewer.name.trim().toLowerCase()) {
      return <V3AvatarPerson>[viewer];
    }
    if (normalized == 'partner' ||
        (partnerUserId != null &&
            partnerUserId.isNotEmpty &&
            normalized == partnerUserId.toLowerCase()) ||
        normalized == partner.name.trim().toLowerCase()) {
      return <V3AvatarPerson>[partner];
    }
  }

  final creator = fallbackCreatorId?.trim();
  if (creator != null && creator.isNotEmpty) {
    if (currentUserId != null &&
        currentUserId.isNotEmpty &&
        creator == currentUserId) {
      return <V3AvatarPerson>[viewer];
    }
    return <V3AvatarPerson>[partner];
  }

  return <V3AvatarPerson>[viewer];
}

/// Computes [V3MissedPaymentCardData] via the shared due/missed evaluator
/// ([evaluateCommitmentsDueAndMissed], `V3.4b` item 7) so Home's missed card,
/// Bills, Loans, and Reminders all share the exact same rule:
/// - Only `'manual'` ("by-you") unpaid commitments strictly past their due date
///   count as missed; `'auto'` commitments and savings/SIP rows never trigger a
///   false missed-payment card.
/// - Ordered oldest missed first, with [V3MissedPaymentCardData.totalCount]
///   carrying the total missed count.
V3MissedPaymentCardData? computeV3MissedPaymentCardData({
  required List<LocalSubscription> subscriptions,
  required DateTime now,
  Duration? timeZoneOffset,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  CommitmentWhoPays? viewerRole,
  bool onlyMissedWhenPayableByViewer = false,
  String? homeCreatorId,
}) {
  final snapshot = evaluateCommitmentsDueAndMissed(
    subscriptions: subscriptions,
    payments: payments,
    now: now,
    timeZoneOffset: timeZoneOffset,
    viewerRole: viewerRole,
    onlyMissedWhenPayableByViewer: onlyMissedWhenPayableByViewer,
    homeCreatorId: homeCreatorId,
  );
  final oldest = snapshot.oldestMissed;
  if (oldest == null) return null;

  final alignedNext = alignCommitmentDateZone(
    oldest.subscription.nextBillingDate,
    now: now,
    timeZoneOffset: timeZoneOffset,
  );
  final matchesNextDay = alignedNext.year == oldest.dueDate.year &&
      alignedNext.month == oldest.dueDate.month &&
      alignedNext.day == oldest.dueDate.day;

  return V3MissedPaymentCardData(
    oldestCommitment: oldest.subscription,
    dueDate: matchesNextDay ? alignedNext : oldest.dueDate,
    totalCount: snapshot.missedCount,
  );
}

/// Computes [V3HabitWidgetData] using the existing [HabitStreakCalculator]
/// check-in and streak rules (unchanged).
V3HabitWidgetData computeV3HabitWidgetData({
  required List<LocalHabit> habits,
  required List<LocalHabitCheckin> allCheckins,
  required DateTime now,
  String? currentUserId,
  String? preferredHabitId,
}) {
  final nonArchived = habits.where((h) => !h.isArchived).toList(growable: false);
  final userHabits = (currentUserId != null && currentUserId.isNotEmpty)
      ? () {
          final mine = nonArchived
              .where((h) => h.createdBy == currentUserId)
              .toList(growable: false);
          return mine.isNotEmpty ? mine : nonArchived;
        }()
      : nonArchived;

  List<V3WeekDotState> buildWeekDotsFor(Set<String> checkedDates) {
    final todayIndex = now.weekday - 1;
    final monday = DateTime(now.year, now.month, now.day - todayIndex);
    return List<V3WeekDotState>.generate(7, (i) {
      final date = DateTime(monday.year, monday.month, monday.day + i);
      final key = HabitStreakCalculator.formatDate(date);
      if (checkedDates.contains(key)) {
        return V3WeekDotState.ticked;
      }
      if (i == todayIndex) {
        return V3WeekDotState.today;
      }
      return V3WeekDotState.empty;
    });
  }

  if (userHabits.isEmpty) {
    return V3HabitWidgetData(
      now: now,
      habits: const <V3HabitOptionItem>[],
      selectedHabit: null,
      weekStates: buildWeekDotsFor(const <String>{}),
    );
  }

  final checkinsByHabitId = <String, List<LocalHabitCheckin>>{};
  for (final c in allCheckins) {
    (checkinsByHabitId[c.habitId] ??= <LocalHabitCheckin>[]).add(c);
  }

  final optionItems = <V3HabitOptionItem>[];
  final checkedDatesMap = <String, Set<String>>{};

  for (final h in userHabits) {
    final habitCheckins =
        checkinsByHabitId[h.id] ?? const <LocalHabitCheckin>[];
    final streakResult = HabitStreakCalculator.calculate(
      habit: h,
      checkins: habitCheckins,
      referenceDate: now,
      currentUserId: h.createdBy,
    );
    final schedule = HabitSchedule.parse(
      h.cadence,
      targetDays: h.targetDaysPerWeek,
    );
    final isWeekly = h.cadence.toLowerCase().startsWith('weekly');
    final absTarget = h.targetDaysPerWeek.abs().clamp(1, 7);
    final int? targetPerWeek = schedule.frequency == 'daily'
        ? null
        : (schedule.daysOfWeek.isNotEmpty && schedule.daysOfWeek.length < 7
            ? schedule.daysOfWeek.length
            : absTarget);
    final freqLabel = schedule.frequency == 'daily'
        ? 'Every day'
        : '${targetPerWeek ?? absTarget} a week';

    final validDates = habitCheckins
        .where((c) => !c.memberId.startsWith('ack:'))
        .map((c) => c.checkinDate)
        .toSet();
    checkedDatesMap[h.id] = validDates;

    final canCheckIn = currentUserId == null ||
        currentUserId.isEmpty ||
        h.createdBy == currentUserId;

    optionItems.add(
      V3HabitOptionItem(
        id: h.id,
        name: h.name,
        streak: streakResult.currentStreak,
        isDoneToday: streakResult.isCheckedToday,
        isDueToday: schedule.isDueOn(now),
        isWeekly: isWeekly,
        targetPerWeek: targetPerWeek,
        frequencyLabel: freqLabel,
        canCheckIn: canCheckIn,
        localHabit: h,
      ),
    );
  }

  V3HabitOptionItem? selected;
  if (preferredHabitId != null && preferredHabitId.isNotEmpty) {
    for (final item in optionItems) {
      if (item.id == preferredHabitId) {
        selected = item;
        break;
      }
    }
  }
  // Default: the first due habit (preferring one not yet done today).
  selected ??= optionItems
      .where((item) => item.isDueToday && !item.isDoneToday)
      .firstOrNull;
  selected ??= optionItems.where((item) => item.isDueToday).firstOrNull;
  selected ??= optionItems.first;

  return V3HabitWidgetData(
    now: now,
    habits: optionItems,
    selectedHabit: selected,
    weekStates: buildWeekDotsFor(
      checkedDatesMap[selected.id] ?? const <String>{},
    ),
  );
}

/// Selects the next relevant plan today from [todayPlans] at [now].
V3PlanItem? selectNextPlanToday({
  required List<TodayEventItem> todayPlans,
  required DateTime now,
  required String? currentUserId,
  required String? partnerUserId,
  required V3AvatarPerson viewer,
  required V3AvatarPerson? partner,
}) {
  final timedUpcoming = <TodayEventItem>[];
  final timedOngoing = <TodayEventItem>[];
  final allDay = <TodayEventItem>[];

  for (final plan in todayPlans) {
    if (plan.isSubscription) continue;
    if (plan.isAllDay) {
      allDay.add(plan);
      continue;
    }
    final effectiveEnd =
        plan.endTime ?? plan.startTime.add(const Duration(minutes: 30));
    if (!effectiveEnd.isAfter(now)) continue;
    if (!plan.startTime.isBefore(now)) {
      timedUpcoming.add(plan);
    } else {
      timedOngoing.add(plan);
    }
  }

  timedUpcoming.sort((a, b) => a.startTime.compareTo(b.startTime));
  timedOngoing.sort((a, b) => a.startTime.compareTo(b.startTime));

  final chosen = timedUpcoming.firstOrNull ??
      timedOngoing.firstOrNull ??
      allDay.firstOrNull;
  if (chosen == null) return null;

  return V3PlanItem(
    id: chosen.id,
    title: chosen.title,
    startTime: chosen.startTime,
    endTime: chosen.endTime,
    isAllDay: chosen.isAllDay,
    people: resolveV3OwnerPeople(
      rawOwner: chosen.owner,
      currentUserId: currentUserId,
      partnerUserId: partnerUserId,
      viewer: viewer,
      partner: partner,
    ),
  );
}

/// Per-section provider resolving household avatars and names for Home's header.
final v3HomeHeaderProvider = Provider<V3HomeHeaderData>((ref) {
  final userProfile = ref.watch(userProfileProvider);
  final authUser = ref.watch(authProvider).value;
  final hasPartner = ref.watch(activeHomeHasPartnerProvider);
  final partnerProfile = ref.watch(partnerProfileProvider);

  final customName = userProfile.displayName.trim();
  final authName = authUser?.displayName?.trim();
  final myName = customName.isNotEmpty
      ? customName
      : (authName != null && authName.isNotEmpty ? authName : 'You');
  final rawPartnerName = partnerProfile.displayName.trim();
  final showPartner = hasPartner && rawPartnerName.isNotEmpty;

  final viewer = V3AvatarPerson(
    name: myName,
    avatarUrl: userProfile.avatarUrl,
  );
  final partner = showPartner
      ? V3AvatarPerson(
          name: rawPartnerName,
          avatarUrl: partnerProfile.avatarUrl,
        )
      : null;

  return V3HomeHeaderData(
    viewer: viewer,
    partner: partner,
    currentUserId: authUser?.id,
    partnerUserId: partnerProfile.userId,
  );
});

/// Filtered active-home commitments excluding in-flight pending deletes,
/// shared by Home widgets and Money's `LocalSubscriptions` sources (`V3.3b`).
final v3FilteredSubscriptionsProvider = Provider<List<LocalSubscription>>((ref) {
  final pendingCommitmentIds = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.commitment),
  );
  return (ref.watch(activeHomeSubscriptionsProvider).value ??
          const <LocalSubscription>[])
      .where((s) => !pendingCommitmentIds.contains(s.id))
      .toList(growable: false);
});

/// Per-section provider reporting whether the home is in Day-one empty state.
final v3HomeIsDayOneProvider = Provider<bool>((ref) {
  return ref.watch(v3HomeDayOneStateProvider.select((s) => s.showDayOneBody));
});

/// Onboarding step completion state for Day-one Home (`486:35617`).
final v3HomeDayOneStateProvider = Provider<V3HomeDayOneState>((ref) {
  final incomes = ref.watch(v3FilteredIncomesProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final hasPartner =
      ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
  final partnerProfile = ref.watch(partnerProfileProvider);

  final pendingEvents = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.event),
  );
  final calendarEvents =
      (ref.watch(activeHomeCalendarEventsProvider).value ??
              const <LocalCalendarEvent>[])
          .where((e) => !pendingEvents.contains(e.id))
          .toList(growable: false);

  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final expenses = ref.watch(v3AllDayToDaySpendsProvider);
  final pendingHabits = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.habit),
  );
  final habits =
      (ref.watch(activeHomeHabitsProvider).value ?? const <LocalHabit>[])
          .where((h) => !pendingHabits.contains(h.id))
          .toList(growable: false);
  final checkins = ref.watch(activeHomeAllHabitCheckinsProvider).value ??
      const <LocalHabitCheckin>[];
  final pendingRoutineEvents = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.routineEvent),
  );
  final routineEvents =
      (ref.watch(activeHomeAllRoutineEventsProvider).value ??
              const <RoutineEvent>[])
          .where((e) => !pendingRoutineEvents.contains(e.id))
          .toList(growable: false);
  final pendingListItems = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.listItem),
  );
  final listItems =
      (ref.watch(activeHomeAllListItemsProvider).value ??
              const <LocalListItem>[])
          .where((i) => !pendingListItems.contains(i.id))
          .toList(growable: false);
  final monthlyBudget = ref.watch(v3CurrentMonthBudgetProvider).effectiveTotal;

  final hasBudget = monthlyBudget != null && monthlyBudget > 0;
  final hasOtherRecords = subscriptions.isNotEmpty ||
      expenses.isNotEmpty ||
      habits.isNotEmpty ||
      checkins.isNotEmpty ||
      routineEvents.isNotEmpty ||
      listItems.isNotEmpty ||
      hasBudget;

  return V3HomeDayOneState(
    hasIncome: incomes.isNotEmpty,
    hasPartner: hasPartner,
    hasPlan: calendarEvents.isNotEmpty,
    hasOtherRecords: hasOtherRecords,
    partnerDisplayName: partnerProfile.displayName,
    hasBudget: hasBudget,
  );
});

/// Device-local per-`(homeId, userId)` set of `'YYYY-MM'` months whose Home
/// `"<Month> report is ready"` card was dismissed via `"Later"` (`486:11757`).
class V3HomeReportCardDismissedNotifier extends Notifier<Set<String>> {
  static const String _kPrefPrefix = 'v3_home_report_card_later_';
  static final Map<String, Set<String>> _memoryCache = <String, Set<String>>{};

  static void resetTestState() {
    _memoryCache.clear();
  }

  static String _scopeKey(String homeId, String userId) => '$homeId|$userId';

  String _currentScopeKey() {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final userId = ref.read(authProvider).value?.id ?? 'local_user';
    return _scopeKey(homeId, userId);
  }

  @override
  Set<String> build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final userId = ref.watch(authProvider.select((a) => a.value?.id)) ??
        'local_user';
    final scope = _scopeKey(homeId, userId);
    final cached = _memoryCache[scope];
    ensureHydrated();
    return cached != null ? Set<String>.unmodifiable(cached) : const <String>{};
  }

  Future<Set<String>> ensureHydrated() async {
    final scope = _currentScopeKey();
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('$_kPrefPrefix$scope');
      final merged = <String>{
        ...?_memoryCache[scope],
        if (list != null) ...list.where(isValidBudgetMonthKey),
      };
      _memoryCache[scope] = merged;
      if (ref.mounted &&
          (merged.length != state.length || !state.containsAll(merged))) {
        state = Set<String>.unmodifiable(merged);
      }
      return Set<String>.unmodifiable(merged);
    } catch (_) {
      return state;
    }
  }

  Future<void> dismiss(String month) async {
    if (!isValidBudgetMonthKey(month)) return;
    final scope = _currentScopeKey();
    final next = <String>{
      ...?_memoryCache[scope],
      ...state,
      month,
    };
    _memoryCache[scope] = next;
    state = Set<String>.unmodifiable(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = next.toList()..sort();
      await prefs.setStringList('$_kPrefPrefix$scope', sorted);
    } catch (_) {}
  }

  Future<void> undoDismiss(String month) async {
    if (!isValidBudgetMonthKey(month)) return;
    final scope = _currentScopeKey();
    final next = <String>{
      for (final m in <String>{...?_memoryCache[scope], ...state})
        if (m != month) m,
    };
    _memoryCache[scope] = next;
    state = Set<String>.unmodifiable(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = next.toList()..sort();
      await prefs.setStringList('$_kPrefPrefix$scope', sorted);
    } catch (_) {}
  }
}

final v3HomeReportCardDismissedMonthsProvider =
    NotifierProvider<V3HomeReportCardDismissedNotifier, Set<String>>(
  V3HomeReportCardDismissedNotifier.new,
);

/// Device-local per-`(homeId, userId)` set of `'YYYY-MM'` months whose Home
/// payday `"Give it a job"` card was dismissed via `"Later"` (`486:11826`).
class V3HomePaydayCardDismissedNotifier extends Notifier<Set<String>> {
  static const String _kPrefPrefix = 'v3_home_payday_card_later_';
  static final Map<String, Set<String>> _memoryCache = <String, Set<String>>{};

  static void resetTestState() {
    _memoryCache.clear();
  }

  static String _scopeKey(String homeId, String userId) => '$homeId|$userId';

  String _currentScopeKey() {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final userId = ref.read(authProvider).value?.id ?? 'local_user';
    return _scopeKey(homeId, userId);
  }

  @override
  Set<String> build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final userId = ref.watch(authProvider.select((a) => a.value?.id)) ??
        'local_user';
    final scope = _scopeKey(homeId, userId);
    final cached = _memoryCache[scope];
    ensureHydrated();
    return cached != null ? Set<String>.unmodifiable(cached) : const <String>{};
  }

  Future<Set<String>> ensureHydrated() async {
    final scope = _currentScopeKey();
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('$_kPrefPrefix$scope');
      final merged = <String>{
        ...?_memoryCache[scope],
        if (list != null) ...list.where(isValidBudgetMonthKey),
      };
      _memoryCache[scope] = merged;
      if (ref.mounted &&
          (merged.length != state.length || !state.containsAll(merged))) {
        state = Set<String>.unmodifiable(merged);
      }
      return Set<String>.unmodifiable(merged);
    } catch (_) {
      return state;
    }
  }

  Future<void> dismiss(String month) async {
    if (!isValidBudgetMonthKey(month)) return;
    final scope = _currentScopeKey();
    final next = <String>{
      ...?_memoryCache[scope],
      ...state,
      month,
    };
    _memoryCache[scope] = next;
    state = Set<String>.unmodifiable(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = next.toList()..sort();
      await prefs.setStringList('$_kPrefPrefix$scope', sorted);
    } catch (_) {}
  }

  Future<void> undoDismiss(String month) async {
    if (!isValidBudgetMonthKey(month)) return;
    final scope = _currentScopeKey();
    final next = <String>{
      for (final m in <String>{...?_memoryCache[scope], ...state})
        if (m != month) m,
    };
    _memoryCache[scope] = next;
    state = Set<String>.unmodifiable(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = next.toList()..sort();
      await prefs.setStringList('$_kPrefPrefix$scope', sorted);
    } catch (_) {}
  }
}

final v3HomePaydayCardDismissedMonthsProvider =
    NotifierProvider<V3HomePaydayCardDismissedNotifier, Set<String>>(
  V3HomePaydayCardDismissedNotifier.new,
);

/// Per-section provider for the pinned `"<Month> report is ready"` Home card
/// (`486:11757`, `V3.3h` Part 2a). Active during the month-end window
/// (`day <= 7`, matching `V3SpendsPage`); gone once marked seen in
/// `LocalMoneyDateMarks` or dismissed via `"Later"` on Home.
final v3HomeMonthReportReadyProvider =
    Provider<V3MonthReportReadyCardData?>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final zonedNow = (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
  if (zonedNow.day > 7) return null;
  final userId = ref.watch(authProvider.select((a) => a.value?.id)) ??
      ref.watch(v3HomeHeaderProvider.select((h) => h.currentUserId)) ??
      'local_user';

  final moneyDateMarks = ref.watch(v3EffectiveMoneyDateMarksProvider);
  final homeDismissed = ref.watch(v3HomeReportCardDismissedMonthsProvider);
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final budgetRows = ref.watch(v3EffectiveBudgetMonthsProvider);
  final incomes = ref.watch(v3FilteredIncomesProvider);
  final incomeAmounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final incomeReceipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final home = ref.watch(activeHomeProvider).value;

  final readyMonth = reportToOpenOnce(
    now: now,
    userId: userId,
    moneyDateMarks: moneyDateMarks,
    dismissedLaterMonths: homeDismissed,
    expenses: allSpends,
    budgetRows: budgetRows,
    incomes: incomes,
    incomeAmounts: incomeAmounts,
    incomeReceipts: incomeReceipts,
    subscriptions: subscriptions,
    homeCreatedAt: home?.createdAt,
    timeZoneOffset: tzOffset,
  );
  if (readyMonth == null) return null;
  final parsed = parseIncomeMonthKey(readyMonth);
  return V3MonthReportReadyCardData(
    month: readyMonth,
    monthName: fullSpendMonthName(parsed.month),
  );
});

/// Per-section provider for the pinned payday `"Give it a job"` Home card
/// (`486:11826`, `V3.3h` Part 2b). Active only when household goals exist,
/// it is payday / cycle start day, regular pay has unplanned money (`noJobYet > 0`),
/// and this month has not been allocated or dismissed on Home.
final v3HomePaydayGiveItAJobProvider =
    Provider<V3PaydayGiveItAJobCardData?>((ref) {
  final hasGoals = ref.watch(v3HasSavingsGoalsProvider);
  if (!hasGoals) return null;

  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final zonedNow = (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
  final safeStartDay = ref.watch(monthStartsOnProvider).clamp(1, 28);
  final payday = ref.watch(v3PaydayProvider);
  final isPaydayOrCycleStart = payday.isToday || zonedNow.day == safeStartDay;
  if (!isPaydayOrCycleStart) return null;

  // V3.10c: on the pay day of a salary paid for the month after, the card is
  // for that month (28 Nov opens December's plan).
  final currentMonth = payday.isToday
      ? (payday.countsForMonth ?? formatIncomeMonthKey(zonedNow))
      : formatIncomeMonthKey(zonedNow);

  final dismissed = ref.watch(v3HomePaydayCardDismissedMonthsProvider);
  if (dismissed.contains(currentMonth)) return null;

  final allocations = ref.watch(v3FilteredPayAllocationsProvider);
  final alreadyAllocatedThisMonth = allocations.any(
    (a) =>
        a.month == currentMonth &&
        PayAllocationStatus.fromWire(a.status) == PayAllocationStatus.active &&
        moneyAmountInPaise(a.amountPerMonth) > 0,
  );
  if (alreadyAllocatedThisMonth) return null;

  final payPlan = ref.watch(v3PayPlanForMonthProvider(currentMonth));
  if (!payPlan.hasRegularPay || !payPlan.hasUnplannedPay) return null;

  return V3PaydayGiveItAJobCardData(
    month: currentMonth,
    unplannedAmount: payPlan.noJobYet,
  );
});

/// Per-section provider for the pinned Missed-payment state card (`V3.1b` rule 1
/// & `V3.4b` item 7).
final v3HomeMissedPaymentProvider = Provider<V3MissedPaymentCardData?>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final timeZoneOffset = ref.watch(homeTimeZoneOffsetProvider);
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final viewerRole = ref.watch(v3ViewerCommitmentRoleProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
  return computeV3MissedPaymentCardData(
    subscriptions: subscriptions,
    now: now,
    timeZoneOffset: timeZoneOffset,
    payments: payments,
    viewerRole: viewerRole,
    onlyMissedWhenPayableByViewer: true,
    homeCreatorId: homeCreatorId,
  );
});

/// Per-widget provider for `Widget/Spent` (`HomeWidgetKind.spent`).
///
/// Shares the exact `V3.2b` current-month calculation ([v3CurrentMonthSpendTotalsProvider])
/// when the cycle starts on the 1st (`monthStartsOnProvider == 1`) so Home's
/// `Spent` widget and Spends always agree on both spent and budget (`V3.2k` item 3).
final v3SpentWidgetDataProvider = Provider<V3SpentWidgetData>((ref) {
  final monthStartDay = ref.watch(monthStartsOnProvider);
  if (monthStartDay == 1) {
    final totals = ref.watch(v3CurrentMonthSpendTotalsProvider);
    return V3SpentWidgetData(
      spent: totals.spent,
      budget: totals.hasBudget ? totals.budget : null,
      isAheadOfPace: totals.isAheadOfProRataPace,
    );
  }
  final signals = ref.watch(homeSignalsProvider);
  final monthlyBudget = signals.monthlyBudget;
  return V3SpentWidgetData(
    spent: signals.monthlySpent,
    budget: (monthlyBudget != null && monthlyBudget > 0) ? monthlyBudget : null,
    isAheadOfPace: signals.isSpendAheadOfPaceAt(
      ref.watch(homeClockNowProvider),
    ),
  );
});

/// Per-widget provider for `Widget/Bills` (`HomeWidgetKind.bills`).
///
/// Reads schema-v17 commitments + [LocalCommitmentPayment] records (`V3.4b`
/// item 1, `V3.4k` item 2) so Home, Money, and Bills agree on every figure.
final v3BillsWidgetDataProvider = Provider<V3BillsWidgetData>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
  return computeV3HomeBillsFromV17(
    subscriptions: subscriptions,
    payments: payments,
    now: now,
    timeZoneOffset: tzOffset,
    homeCreatorId: homeCreatorId,
  );
});

/// Per-widget provider for `Widget/Next plan` (`HomeWidgetKind.nextPlan`).
///
/// Uses value equality on [V3NextPlanWidgetData] so unrelated changes in
/// `todayDataProvider` (such as expenses or tasks) do not notify listeners.
final v3NextPlanWidgetDataProvider = Provider<V3NextPlanWidgetData>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final sources = ref.watch(v3TimeSourcesProvider).value;
  if (sources != null) {
    // V3.7m: the same rows and maths as the Time pages.
    return V3NextPlanWidgetData(
      now: now,
      nextPlan: homeNextPlanToday(
        sources: sources,
        people: ref.watch(v3TimePeopleProvider),
        wallNow: now,
        zone: ref.watch(v3HomeTimeZoneProvider),
        viewer: header.viewer,
        partner: header.partner,
        hiddenPlanIds: ref.watch(
          pendingDeleteIdsProvider(PendingDeleteKind.event),
        ),
      ),
    );
  }
  // Until the Time rows load: the v2 today list.
  final todayPlans = ref.watch(todayDataProvider.select((t) => t.todayPlans));
  final nextPlanItem = selectNextPlanToday(
    todayPlans: todayPlans,
    now: now,
    currentUserId: header.currentUserId,
    partnerUserId: header.partnerUserId,
    viewer: header.viewer,
    partner: header.partner,
  );
  return V3NextPlanWidgetData(
    now: now,
    nextPlan: nextPlanItem,
  );
});

/// Per-widget provider for `Widget/Habits` (`HomeWidgetKind.habit`).
///
/// Rebuilds only when habits, habit check-ins, selected habit ID, or the Home
/// clock change.
final v3HabitWidgetDataProvider = Provider<V3HabitWidgetData>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final currentUserId = ref.watch(authProvider.select((a) => a.value?.id));
  final layoutHabitId = ref.watch(
    v3HomeLayoutProvider.select((l) => l.selectedHabitId),
  );
  final legacyHabitId = ref.watch(selectedHomeHabitIdProvider);
  final selectedHabitId = layoutHabitId ?? legacyHabitId;
  final pendingHabitIds = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.habit),
  );
  final habits =
      (ref.watch(activeHomeHabitsProvider).value ?? const <LocalHabit>[])
          .where((h) => !pendingHabitIds.contains(h.id))
          .toList(growable: false);
  final sources = ref.watch(v3TimeSourcesProvider).value;
  if (sources != null) {
    // V3.7m: the habit maths of the Habits page (rest days, pauses, weeks).
    return computeV3HabitWidgetDataFromTime(
      sources: sources,
      people: ref.watch(v3TimePeopleProvider),
      wallNow: now,
      preferredHabitId: selectedHabitId,
      hiddenHabitIds: pendingHabitIds,
    );
  }
  final allCheckins = ref.watch(activeHomeAllHabitCheckinsProvider).value ??
      const <LocalHabitCheckin>[];

  return computeV3HabitWidgetData(
    habits: habits,
    allCheckins: allCheckins,
    now: now,
    currentUserId: currentUserId,
    preferredHabitId: selectedHabitId,
  );
});

/// The home's zone for Time maths on Home.
final v3HomeTimeZoneProvider = Provider<CoveTimeZone>((ref) {
  final offset = ref.watch(homeTimeZoneOffsetProvider);
  return offset == null ? CoveTimeZone.device : CoveTimeZone.fixed(offset);
});

/// Per-widget provider for `Widget/Big days` (`HomeWidgetKind.bigDays`,
/// Figma 486:11485, `V3.7m`); null with no big day ahead, which hides it.
final v3BigDaysWidgetDataProvider = Provider<V3BigDaysWidgetData?>((ref) {
  final sources = ref.watch(v3TimeSourcesProvider).value;
  if (sources == null) return null;
  return homeNextBigDay(
    sources: sources,
    today: ref.watch(homeClockNowProvider),
    zone: ref.watch(v3HomeTimeZoneProvider),
    hiddenPlanIds: ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.event)),
  );
});

/// Per-widget provider for `Widget/To-do` (`HomeWidgetKind.todo`).
///
/// Uses value equality on [V3TodoWidgetData] so unrelated changes in
/// `todayDataProvider` (such as expenses or plans) do not notify listeners.
final v3TodoWidgetDataProvider = Provider<V3TodoWidgetData>((ref) {
  final header = ref.watch(v3HomeHeaderProvider);
  final lists = ref.watch(v3TodoListsProvider).value ?? const <LocalList>[];
  final items =
      ref.watch(activeHomeAllListItemsProvider).value ??
      const <LocalListItem>[];
  final views = buildTodoListViews(lists, items);
  final open = [
    for (final v in views)
      for (final i in v.open) (item: i, list: v.list),
  ];
  return V3TodoWidgetData(
    openCount: open.length,
    items: [
      for (final o in open.take(2))
        V3TodoItemEntry(
          id: o.item.id,
          title: o.item.title,
          listId: o.list.id,
          listName: o.list.name,
          people: todoOwnerPeople(
            owner: o.item.owner,
            viewerId: header.currentUserId ?? '',
            partnerId: header.partnerUserId,
            viewer: header.viewer,
            partner: header.partner,
          ),
        ),
    ],
  );
});

/// Per-widget provider for `Widget/Loan-free` (`HomeWidgetKind.loanFree`).
///
/// Reads schema-v17 loan commitments + [LocalCommitmentPayment] records
/// (`V3.4b` item 1, `V3.4k` item 2) so Home, Money, and Loans agree on every
/// figure.
final v3LoanFreeWidgetDataProvider = Provider<V3LoanFreeWidgetData?>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
  return computeV3HomeLoanFreeFromV17(
    subscriptions: subscriptions,
    payments: payments,
    now: now,
    timeZoneOffset: tzOffset,
    homeCreatorId: homeCreatorId,
  );
});

/// Value-equal wrapper around an ordered list of [HomeWidgetKind]s so
/// [V3HomeGrid] never rebuilds when non-order layout options (such as
/// `habitId`) update.
@immutable
class V3OrderedKindList {
  final List<HomeWidgetKind> kinds;

  const V3OrderedKindList(this.kinds);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3OrderedKindList && listEquals(other.kinds, kinds));

  @override
  int get hashCode => Object.hashAll(kinds);
}

/// Emits the person's ordered [HomeWidgetKind] list, notifying listeners only
/// when the sequence of kinds itself changes.
final v3HomeOrderedKindsProvider = Provider<V3OrderedKindList>((ref) {
  final layout = ref.watch(v3HomeLayoutProvider);
  return V3OrderedKindList(layout.orderedKinds);
});

/// Per-widget availability provider used by [V3HomeGrid] so grid layout only
/// rebuilds when a widget's availability boolean flips (e.g. `loanFree`), never
/// when individual widget figures change.
final v3HomeWidgetAvailableProvider =
    Provider.family<bool, HomeWidgetKind>((ref, kind) {
  switch (kind) {
    case HomeWidgetKind.spent:
    case HomeWidgetKind.bills:
    case HomeWidgetKind.nextPlan:
    case HomeWidgetKind.habit:
    case HomeWidgetKind.todo:
    case HomeWidgetKind.photo:
      return true;
    case HomeWidgetKind.loanFree:
      return ref.watch(v3LoanFreeWidgetDataProvider.select((d) => d != null));
    case HomeWidgetKind.goal:
      return ref.watch(v3GoalWidgetDataProvider.select((d) => d != null));
    case HomeWidgetKind.savings:
      return ref.watch(v3SavingsWidgetDataProvider.select((d) => d != null));
    case HomeWidgetKind.bigDays:
      return ref.watch(v3BigDaysWidgetDataProvider.select((d) => d != null));
    case HomeWidgetKind.mood:
      return true;
    case HomeWidgetKind.documents:
      return !kIsWeb;
    case HomeWidgetKind.routines:
    case HomeWidgetKind.freeTogether:
      return true;
    case HomeWidgetKind.moneyLeft:
      return true;
  }
});

/// Reactive provider composing all Home widget data from the fine-grained
/// per-widget providers.
///
/// Live [V3Home] and [V3HomeGrid] watch the individual per-widget providers
/// directly so updating one widget's records never rebuilds the whole grid;
/// [v3HomeDataProvider] remains available for sheets (`V3AddWidgetSheet`) and
/// snapshot callers.
final v3HomeDataProvider = Provider<V3HomeData>((ref) {
  final header = ref.watch(v3HomeHeaderProvider);
  final headline = ref.watch(homeHeadlineProvider);
  final missedPayment = ref.watch(v3HomeMissedPaymentProvider);
  final monthReportReady = ref.watch(v3HomeMonthReportReadyProvider);
  final paydayGiveItAJob = ref.watch(v3HomePaydayGiveItAJobProvider);
  final spent = ref.watch(v3SpentWidgetDataProvider);
  final bills = ref.watch(v3BillsWidgetDataProvider);
  final nextPlan = ref.watch(v3NextPlanWidgetDataProvider);
  final habit = ref.watch(v3HabitWidgetDataProvider);
  final todo = ref.watch(v3TodoWidgetDataProvider);
  final loanFree = ref.watch(v3LoanFreeWidgetDataProvider);
  final photoState = ref.watch(v3HomePhotoProvider);
  final savings = ref.watch(v3SavingsWidgetDataProvider);
  final goals = ref.watch(v3GoalWidgetDataProvider);
  final bigDays = ref.watch(v3BigDaysWidgetDataProvider);
  final moneyLeft = ref.watch(v3MoneyLeftWidgetDataProvider);
  final missedSaving = ref.watch(v3HomeMissedSavingProvider);
  final isDayOne = ref.watch(v3HomeIsDayOneProvider);
  final isEditing = ref.watch(v3HomeEditingProvider);

  return V3HomeData(
    viewer: header.viewer,
    partner: header.partner,
    headline: headline,
    missedPayment: missedPayment,
    monthReportReady: monthReportReady,
    paydayGiveItAJob: paydayGiveItAJob,
    spent: spent,
    bills: bills,
    nextPlan: nextPlan,
    habit: habit,
    todo: todo,
    loanFree: loanFree,
    photo: photoState,
    savings: savings,
    goals: goals,
    bigDays: bigDays,
    moneyLeft: moneyLeft,
    missedSaving: missedSaving,
    isDayOne: isDayOne,
    isEditing: isEditing,
  );
});
