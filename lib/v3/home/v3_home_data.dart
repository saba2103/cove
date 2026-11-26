import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/expenses/monthly_budget_controller.dart';
import '../../features/habits/habit_schedule.dart';
import '../../features/habits/habit_streak_calculator.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/user_profile_controller.dart';
import '../../features/subscriptions/commitment_models.dart';
import '../../features/subscriptions/subscription_controller.dart';
import '../../features/today/today_controller.dart';
import '../../features/today/today_models.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../charts/v3_week_dots.dart';
import '../widgets/v3_avatar_stack.dart';
import 'home_headline.dart';
import 'v3_home_layout_controller.dart';
import 'v3_home_photo_controller.dart';

/// Immutable input model for `Widget/Spent` (`486:11051`, `486:11478`).
@immutable
class V3SpentWidgetData {
  /// Non-transfer expenses logged in the active budget cycle.
  final double spent;

  /// Active monthly spend budget (`null` or `<= 0` when unset).
  final double? budget;

  const V3SpentWidgetData({
    required this.spent,
    this.budget,
  });

  bool get hasBudget => budget != null && budget! > 0;

  bool get isOverBudget => hasBudget && spent > budget!;

  double get filledShare =>
      hasBudget ? (spent / budget!).clamp(0.0, 1.0) : 0.0;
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
}

/// Immutable input model for `Widget/To-do (wide)` (`486:11172`, `486:11523`).
@immutable
class V3TodoWidgetData {
  final int openCount;
  final List<V3TodoItemEntry> items;
  final String? primaryListId;
  final DateTime? anchorDate;

  const V3TodoWidgetData({
    required this.openCount,
    required this.items,
    this.primaryListId,
    this.anchorDate,
  });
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
}

/// Immutable input model for `Widget/Loan-free` (`486:11123`).
@immutable
class V3LoanFreeWidgetData {
  /// Remaining instalment amount across active EMIs (`₹X` in `"₹X left"`).
  final double remainingAmount;

  /// Total instalment amount across active EMIs (`₹Y` in `"of ₹Y"`).
  final double totalAmount;

  /// Month and year of the final EMI instalment (`"Aug 2029"`).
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
}

/// Aggregated Home widget data assembled from existing Cove providers.
@immutable
class V3HomeData {
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;
  final HomeHeadline headline;
  final V3MissedPaymentCardData? missedPayment;
  final V3SpentWidgetData spent;
  final V3BillsWidgetData bills;
  final V3NextPlanWidgetData nextPlan;
  final V3HabitWidgetData habit;
  final V3TodoWidgetData todo;
  final V3LoanFreeWidgetData? loanFree;
  final V3HomePhotoState photo;
  final bool isDayOne;
  final bool isEditing;

  V3HomeData({
    required this.viewer,
    this.partner,
    required this.headline,
    this.missedPayment,
    required this.spent,
    required this.bills,
    required this.nextPlan,
    V3HabitWidgetData? habit,
    required this.todo,
    this.loanFree,
    this.photo = const V3HomePhotoState(),
    this.isDayOne = false,
    this.isEditing = false,
  }) : habit = habit ?? V3HabitWidgetData(now: nextPlan.now);

  List<V3AvatarPerson> get headerPeople => <V3AvatarPerson>[
        viewer,
        ?partner,
      ];

  String get headerNamesLabel =>
      partner != null ? '${viewer.name} & ${partner!.name}' : viewer.name;

  V3HomeData copyWith({
    V3AvatarPerson? viewer,
    V3AvatarPerson? partner,
    HomeHeadline? headline,
    V3MissedPaymentCardData? missedPayment,
    bool clearMissedPayment = false,
    V3SpentWidgetData? spent,
    V3BillsWidgetData? bills,
    V3NextPlanWidgetData? nextPlan,
    V3HabitWidgetData? habit,
    V3TodoWidgetData? todo,
    V3LoanFreeWidgetData? loanFree,
    V3HomePhotoState? photo,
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
      spent: spent ?? this.spent,
      bills: bills ?? this.bills,
      nextPlan: nextPlan ?? this.nextPlan,
      habit: habit ?? this.habit,
      todo: todo ?? this.todo,
      loanFree: loanFree ?? this.loanFree,
      photo: photo ?? this.photo,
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

/// Computes [V3BillsWidgetData] from active non-EMI, non-savings subscriptions.
V3BillsWidgetData computeV3BillsWidgetData({
  required List<LocalSubscription> subscriptions,
  required DateTime now,
}) {
  final monthName = HomeHeadlineCopy.monthName(now.month);
  final activeBills = subscriptions
      .where((s) => s.isActive && !s.isEmi && !isSavingsCommitment(s))
      .toList()
    ..sort((a, b) {
      final cmp = a.nextBillingDate.compareTo(b.nextBillingDate);
      if (cmp != 0) return cmp;
      return b.amount.compareTo(a.amount);
    });

  if (activeBills.isEmpty) {
    return V3BillsWidgetData.empty(monthName: monthName);
  }

  final nextMonthStart = DateTime(now.year, now.month + 1, 1);
  final monthAfterNextStart = DateTime(now.year, now.month + 2, 1);

  final dueThisMonth = <LocalSubscription>[];
  var paidThisMonthAmount = 0.0;

  for (final sub in activeBills) {
    final dueLocal = sub.nextBillingDate.toLocal();
    final dueDay = DateTime(dueLocal.year, dueLocal.month, dueLocal.day);
    if (dueDay.isBefore(nextMonthStart)) {
      dueThisMonth.add(sub);
    } else {
      final cycleMonths = getBillingCycleMonths(sub.billingCycle);
      if (cycleMonths == 1 && dueDay.isBefore(monthAfterNextStart)) {
        paidThisMonthAmount += sub.amount;
      }
    }
  }

  if (dueThisMonth.isNotEmpty) {
    final leftAmount =
        dueThisMonth.fold<double>(0.0, (sum, s) => sum + s.amount);
    final totalMonthAmount = leftAmount + paidThisMonthAmount;
    final next = dueThisMonth.first;
    return V3BillsWidgetData(
      state: V3BillsState.toPay,
      leftAmount: leftAmount,
      totalMonthAmount: totalMonthAmount,
      monthName: monthName,
      nextCommitment: next,
      dueDate: next.nextBillingDate.toLocal(),
    );
  }

  final earliestUpcoming = activeBills.first;
  if (paidThisMonthAmount <= 0) {
    return V3BillsWidgetData(
      state: V3BillsState.nothingDue,
      leftAmount: 0.0,
      totalMonthAmount: 0.0,
      monthName: monthName,
      dueDate: earliestUpcoming.nextBillingDate.toLocal(),
    );
  }

  return V3BillsWidgetData(
    state: V3BillsState.allPaid,
    leftAmount: 0.0,
    totalMonthAmount: paidThisMonthAmount,
    monthName: monthName,
    dueDate: earliestUpcoming.nextBillingDate.toLocal(),
  );
}

/// Computes [V3MissedPaymentCardData] when `V3.1b` rule 1 applies (at least one
/// active, unfinished commitment whose due date is strictly before today),
/// selecting the oldest due item and returning the total slipped count.
V3MissedPaymentCardData? computeV3MissedPaymentCardData({
  required List<LocalSubscription> subscriptions,
  required DateTime now,
  Duration? timeZoneOffset,
}) {
  DateTime alignZone(DateTime dt) {
    if (timeZoneOffset != null) {
      return dt.toUtc().add(timeZoneOffset);
    }
    return now.isUtc ? dt.toUtc() : dt.toLocal();
  }

  final zonedNow =
      timeZoneOffset != null && now.isUtc ? now.add(timeZoneOffset) : now;
  final today = DateTime(zonedNow.year, zonedNow.month, zonedNow.day);

  final slipped = <({LocalSubscription sub, DateTime dueDay, DateTime dueZoned})>[];
  for (final sub in subscriptions) {
    if (!sub.isActive || sub.isEmiFinished) continue;
    final dueZoned = alignZone(sub.nextBillingDate);
    final dueDay = DateTime(dueZoned.year, dueZoned.month, dueZoned.day);
    if (dueDay.isBefore(today)) {
      slipped.add((sub: sub, dueDay: dueDay, dueZoned: dueZoned));
    }
  }

  if (slipped.isEmpty) return null;

  slipped.sort((a, b) {
    final dueCmp = a.dueDay.compareTo(b.dueDay);
    if (dueCmp != 0) return dueCmp;
    final createdCmp = a.sub.createdAt.compareTo(b.sub.createdAt);
    if (createdCmp != 0) return createdCmp;
    return a.sub.id.compareTo(b.sub.id);
  });

  final oldest = slipped.first;
  return V3MissedPaymentCardData(
    oldestCommitment: oldest.sub,
    dueDate: oldest.dueZoned,
    totalCount: slipped.length,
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

/// Computes [V3LoanFreeWidgetData] from active EMI subscriptions, returning
/// `null` when the household has no active EMIs (`HomeWidgetKind.loanFree` is
/// hidden).
V3LoanFreeWidgetData? computeV3LoanFreeWidgetData({
  required List<LocalSubscription> subscriptions,
  required DateTime now,
}) {
  final activeEmis = subscriptions
      .where((s) => s.isActive && s.isEmi && !s.isEmiFinished)
      .toList(growable: false);
  if (activeEmis.isEmpty) return null;

  var remainingTotal = 0.0;
  var takenTotal = 0.0;
  DateTime? latestLastMonth;

  final emiSpecs = <({double amount, int paid, int rem, int total, int cycleMonths})>[];
  var maxPaidMonths = 0;
  var maxRemMonths = 0;

  for (final emi in activeEmis) {
    final prog = emi.emiProgress;
    final total = math.max(
      1,
      emi.totalInstallments ?? prog?.totalInstallments ?? 1,
    );
    final paid =
        (emi.paidInstallments ?? prog?.paidInstallments ?? 0).clamp(0, total);
    final rem = (total - paid).clamp(0, total);
    if (rem <= 0) continue;

    final cycleMonths = getBillingCycleMonths(emi.billingCycle);
    remainingTotal += emi.amount * rem;
    takenTotal += emi.amount * total;

    final DateTime lastMonth;
    if (emi.totalInstallments != null && emi.totalInstallments! > 0) {
      final nextLocal = emi.nextBillingDate.toLocal();
      lastMonth = DateTime(
        nextLocal.year,
        nextLocal.month + (rem - 1) * cycleMonths,
        1,
      );
    } else if (emi.endDate != null) {
      final endLocal = emi.endDate!.toLocal();
      lastMonth = DateTime(endLocal.year, endLocal.month, 1);
    } else {
      final nextLocal = emi.nextBillingDate.toLocal();
      lastMonth = DateTime(
        nextLocal.year,
        nextLocal.month + (rem - 1) * cycleMonths,
        1,
      );
    }

    if (latestLastMonth == null || lastMonth.isAfter(latestLastMonth)) {
      latestLastMonth = lastMonth;
    }

    final paidMonths = paid * cycleMonths;
    final remMonths = rem * cycleMonths;
    if (remMonths > maxRemMonths ||
        (remMonths == maxRemMonths && paidMonths > maxPaidMonths)) {
      maxRemMonths = remMonths;
      maxPaidMonths = paidMonths;
    }

    emiSpecs.add((
      amount: emi.amount,
      paid: paid,
      rem: rem,
      total: total,
      cycleMonths: cycleMonths,
    ));
  }

  if (emiSpecs.isEmpty || latestLastMonth == null) return null;

  final spanMonths = math.max(1, maxPaidMonths + maxRemMonths);
  final stepMonths = math.max(1, (spanMonths / 12).ceil());
  final periodCount = math.max(2, (spanMonths / stepMonths).ceil());
  final paidCandles = (maxPaidMonths ~/ stepMonths).clamp(0, periodCount - 1);

  final counts = List<num>.generate(periodCount, (i) {
    final monthOffset = i * stepMonths - maxPaidMonths;
    var balance = 0.0;
    for (final spec in emiSpecs) {
      final instOffset = monthOffset / spec.cycleMonths;
      final remAtStep =
          (spec.rem - instOffset).clamp(0.0, spec.total.toDouble());
      balance += spec.amount * remAtStep;
    }
    return balance;
  });

  return V3LoanFreeWidgetData(
    remainingAmount: remainingTotal,
    totalAmount: takenTotal,
    lastInstalmentMonth: latestLastMonth,
    candleCounts: counts,
    paidCandleCount: paidCandles,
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

/// Reactive provider composing all Home widget data from existing Cove providers.
final v3HomeDataProvider = Provider<V3HomeData>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final timeZoneOffset = ref.watch(homeTimeZoneOffsetProvider);
  final signals = ref.watch(homeSignalsProvider);
  final headline = ref.watch(homeHeadlineProvider);
  final todayData = ref.watch(todayDataProvider);
  final monthlyBudget = ref.watch(monthlyBudgetProvider);
  final layoutState = ref.watch(v3HomeLayoutProvider);
  final legacyHabitId = ref.watch(selectedHomeHabitIdProvider);
  final selectedHabitId = layoutState.selectedHabitId ?? legacyHabitId;
  final photoState = ref.watch(v3HomePhotoProvider);
  final isEditing = ref.watch(v3HomeEditingProvider);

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

  final pendingCommitmentIds = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.commitment),
  );
  final pendingHabitIds = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.habit),
  );

  final subscriptions =
      (ref.watch(activeHomeSubscriptionsProvider).value ??
              const <LocalSubscription>[])
          .where((s) => !pendingCommitmentIds.contains(s.id))
          .toList(growable: false);
  final habits =
      (ref.watch(activeHomeHabitsProvider).value ?? const <LocalHabit>[])
          .where((h) => !pendingHabitIds.contains(h.id))
          .toList(growable: false);
  final allCheckins = ref.watch(activeHomeAllHabitCheckinsProvider).value ??
      const <LocalHabitCheckin>[];

  final spentData = V3SpentWidgetData(
    spent: todayData.nonTransferMonthSpendTotal,
    budget: (monthlyBudget != null && monthlyBudget > 0) ? monthlyBudget : null,
  );

  final billsData = computeV3BillsWidgetData(
    subscriptions: subscriptions,
    now: now,
  );

  final nextPlanItem = selectNextPlanToday(
    todayPlans: todayData.todayPlans,
    now: now,
    currentUserId: authUser?.id,
    partnerUserId: partnerProfile.userId,
    viewer: viewer,
    partner: partner,
  );

  final habitData = computeV3HabitWidgetData(
    habits: habits,
    allCheckins: allCheckins,
    now: now,
    currentUserId: authUser?.id,
    preferredHabitId: selectedHabitId,
  );

  final loanFreeData = computeV3LoanFreeWidgetData(
    subscriptions: subscriptions,
    now: now,
  );

  final missedPaymentData = computeV3MissedPaymentCardData(
    subscriptions: subscriptions,
    now: now,
    timeZoneOffset: timeZoneOffset,
  );

  final todoEntries = todayData.focusTasks
      .where((t) => !t.isCompleted)
      .take(2)
      .map(
        (t) => V3TodoItemEntry(
          id: t.id,
          title: t.title,
          listId: t.listId,
          listName: t.listName,
          people: resolveV3OwnerPeople(
            rawOwner: t.item.owner,
            fallbackCreatorId: t.item.createdBy,
            currentUserId: authUser?.id,
            partnerUserId: partnerProfile.userId,
            viewer: viewer,
            partner: partner,
          ),
        ),
      )
      .toList(growable: false);

  return V3HomeData(
    viewer: viewer,
    partner: partner,
    headline: headline,
    missedPayment: missedPaymentData,
    spent: spentData,
    bills: billsData,
    nextPlan: V3NextPlanWidgetData(
      now: now,
      nextPlan: nextPlanItem,
    ),
    habit: habitData,
    todo: V3TodoWidgetData(
      openCount: todayData.openTasksCount,
      items: todoEntries,
      primaryListId: todayData.listsSummary.firstOrNull?.listId,
      anchorDate: now,
    ),
    loanFree: loanFreeData,
    photo: photoState,
    isDayOne: signals.isDayOne,
    isEditing: isEditing,
  );
});
