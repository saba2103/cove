import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/expenses/monthly_budget_controller.dart';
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
import '../widgets/v3_avatar_stack.dart';
import 'home_headline.dart';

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

/// Aggregated Home widget data assembled from existing Cove providers.
@immutable
class V3HomeData {
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;
  final HomeHeadline headline;
  final V3SpentWidgetData spent;
  final V3BillsWidgetData bills;
  final V3NextPlanWidgetData nextPlan;
  final V3TodoWidgetData todo;

  const V3HomeData({
    required this.viewer,
    this.partner,
    required this.headline,
    required this.spent,
    required this.bills,
    required this.nextPlan,
    required this.todo,
  });

  List<V3AvatarPerson> get headerPeople => <V3AvatarPerson>[
        viewer,
        ?partner,
      ];

  String get headerNamesLabel =>
      partner != null ? '${viewer.name} & ${partner!.name}' : viewer.name;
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
  final totalPaid = paidThisMonthAmount > 0
      ? paidThisMonthAmount
      : activeBills.fold<double>(
          0.0,
          (sum, s) => sum + s.amount / getBillingCycleMonths(s.billingCycle),
        );

  return V3BillsWidgetData(
    state: V3BillsState.allPaid,
    leftAmount: 0.0,
    totalMonthAmount: totalPaid,
    monthName: monthName,
    dueDate: earliestUpcoming.nextBillingDate.toLocal(),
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
  final headline = ref.watch(homeHeadlineProvider);
  final todayData = ref.watch(todayDataProvider);
  final monthlyBudget = ref.watch(monthlyBudgetProvider);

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
  final subscriptions =
      (ref.watch(activeHomeSubscriptionsProvider).value ??
              const <LocalSubscription>[])
          .where((s) => !pendingCommitmentIds.contains(s.id))
          .toList(growable: false);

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
    spent: spentData,
    bills: billsData,
    nextPlan: V3NextPlanWidgetData(
      now: now,
      nextPlan: nextPlanItem,
    ),
    todo: V3TodoWidgetData(
      openCount: todayData.openTasksCount,
      items: todoEntries,
      primaryListId: todayData.listsSummary.firstOrNull?.listId,
      anchorDate: now,
    ),
  );
});
