import 'dart:math' as math;
import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../../v3/home/home_headline.dart' show monthStartsOnProvider;
import '../activity/activity_formatter.dart';
import '../activity/activity_models.dart';
import '../auth/auth_controller.dart';
import '../habits/habit_streak_calculator.dart';
import '../profile/partner_profile_controller.dart';
import '../profile/preferences_controller.dart';
import '../profile/user_profile_controller.dart';
import '../routines/routine_controller.dart';
import '../routines/routine_models.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'today_models.dart';

final todayDataProvider = Provider<TodayData>((ref) {
  final homeId = ref.watch(activeHomeIdProvider);
  if (homeId == null) return TodayData.empty();

  final user = ref.watch(authProvider).value;
  final currentUserId = user?.id ?? '';
  final userProfile = ref.watch(userProfileProvider);
  final effectiveUserName = userProfile.displayName.trim().isNotEmpty
      ? userProfile.displayName.trim()
      : (user?.displayName?.trim().isNotEmpty == true
          ? user!.displayName!.trim()
          : '');
  final firstName = effectiveUserName.split(' ').firstOrNull ?? '';

  final partnerProfile = ref.watch(partnerProfileProvider);
  final partnerName = partnerProfile.displayName;
  final hasPartner = ref.watch(activeHomeHasPartnerProvider);
  final currency = ref.watch(currencyPreferenceProvider);

  final now = clock.now().toLocal();
  final startOfToday = DateTime(now.year, now.month, now.day);
  final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59);
  final todayString = DateFormat('yyyy-MM-dd').format(now);

  final pendingEventIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.event));
  final pendingCommitmentIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.commitment));
  final pendingHabitIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.habit));
  final pendingListItemIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.listItem));
  final pendingExpenseIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.expense));
  final pendingRoutineEventIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.routineEvent));
  final monthStartDay = ref.watch(monthStartsOnProvider);

  final calendarEvents =
      (ref.watch(activeHomeCalendarEventsProvider).value ?? [])
          .where((e) => !pendingEventIds.contains(e.id))
          .toList(growable: false);
  final routines = ref.watch(activeHomeRoutinesProvider).value ?? const <Routine>[];
  final routineEvents =
      (ref.watch(activeHomeAllRoutineEventsProvider).value ??
              const <RoutineEvent>[])
          .where((e) => !pendingRoutineEventIds.contains(e.id))
          .toList(growable: false);
  final subscriptions =
      (ref.watch(activeHomeSubscriptionsProvider).value ?? [])
          .where((s) => !pendingCommitmentIds.contains(s.id))
          .toList(growable: false);
  final habits = (ref.watch(activeHomeHabitsProvider).value ?? [])
      .where((h) => !pendingHabitIds.contains(h.id))
      .toList(growable: false);
  final allCheckins = ref.watch(activeHomeAllHabitCheckinsProvider).value ?? [];
  final lists = ref.watch(activeHomeListsProvider).value ?? [];
  final allListItems = (ref.watch(activeHomeAllListItemsProvider).value ?? [])
      .where((i) => !pendingListItemIds.contains(i.id))
      .toList(growable: false);
  final expenses = (ref.watch(activeHomeExpensesProvider).value ?? [])
      .where((e) => !pendingExpenseIds.contains(e.id))
      .toList(growable: false);

  // --- 1. Today's Events, Routines & Renewals ---
  final events = <TodayEventItem>[];
  final todayPlans = <TodayEventItem>[];

  for (final ev in calendarEvents) {
    final evStart = ev.startTime.toLocal();
    final evEnd = ev.endTime.toLocal();
    final rec = ev.recurrence?.toLowerCase().trim();
    final hasRecurrence = rec != null && rec.isNotEmpty && rec != 'none';

    DateTime? matchedStart;
    DateTime? matchedEnd;

    if (!hasRecurrence) {
      final fallsOnToday = (evStart.isAfter(startOfToday.subtract(const Duration(seconds: 1))) &&
              evStart.isBefore(endOfToday.add(const Duration(seconds: 1)))) ||
          (evStart.isBefore(startOfToday) && evEnd.isAfter(startOfToday));
      if (fallsOnToday) {
        matchedStart = evStart;
        matchedEnd = evEnd;
      }
    } else {
      final duration = evEnd.difference(evStart);
      var cursor = evStart;
      var safety = 0;
      final yesterday = DateTime(now.year, now.month, now.day - 1);
      while (DateTime(cursor.year, cursor.month, cursor.day).isBefore(yesterday) &&
          safety < 1000) {
        safety++;
        cursor = _advanceTodayRecurring(cursor, rec);
      }
      safety = 0;
      while (!DateTime(cursor.year, cursor.month, cursor.day).isAfter(startOfToday) &&
          safety < 1000) {
        safety++;
        final candEnd = cursor.add(duration);
        final fallsOnToday = (cursor.isAfter(startOfToday.subtract(const Duration(seconds: 1))) &&
                cursor.isBefore(endOfToday.add(const Duration(seconds: 1)))) ||
            (cursor.isBefore(startOfToday) && candEnd.isAfter(startOfToday));
        if (fallsOnToday) {
          matchedStart = cursor;
          matchedEnd = candEnd;
          break;
        }
        cursor = _advanceTodayRecurring(cursor, rec);
      }
    }

    if (matchedStart != null && matchedEnd != null) {
      final timeStr = ev.isAllDay ? 'All Day' : DateFormat('h:mm a').format(matchedStart);
      final item = TodayEventItem(
        id: ev.id,
        title: ev.title,
        startTime: matchedStart,
        endTime: matchedEnd,
        isAllDay: ev.isAllDay,
        location: ev.location,
        subtitle: ev.location?.isNotEmpty == true ? '$timeStr · ${ev.location}' : timeStr,
        isSubscription: false,
        owner: ev.owner ?? 'both',
      );
      events.add(item);
      todayPlans.add(item);
    }
  }

  final routineById = <String, Routine>{for (final r in routines) r.id: r};
  final todayWeekday = startOfToday.weekday;
  for (final rev in routineEvents) {
    final parent = routineById[rev.routineId];
    if (parent == null || !parent.days.contains(todayWeekday)) continue;
    final startMin = rev.startMinutes.clamp(0, 1439);
    final endMin = rev.endMinutes.clamp(0, 1439);
    final rStart = DateTime(
      now.year,
      now.month,
      now.day,
      startMin ~/ 60,
      startMin % 60,
    );
    final rEnd = endMin > startMin
        ? DateTime(now.year, now.month, now.day, endMin ~/ 60, endMin % 60)
        : DateTime(now.year, now.month, now.day + 1, endMin ~/ 60, endMin % 60);
    todayPlans.add(TodayEventItem(
      id: rev.id,
      title: rev.title,
      startTime: rStart,
      endTime: rEnd,
      isAllDay: false,
      isSubscription: false,
      isRoutine: true,
      subtitle: RoutineEvent.formatMinutes(startMin),
      owner: rev.owner,
    ));
  }

  todayPlans.sort((a, b) {
    if (a.isAllDay && !b.isAllDay) return 1;
    if (!a.isAllDay && b.isAllDay) return -1;
    return a.startTime.compareTo(b.startTime);
  });

  for (final sub in subscriptions) {
    if (sub.isActive && !sub.isPrivate) {
      final billing = sub.nextBillingDate.toLocal();
      if (billing.year == now.year && billing.month == now.month && billing.day == now.day) {
        final amt = '${currency.symbol}${formatCoveAmount(sub.amount)}';
        events.add(TodayEventItem(
          id: sub.id,
          title: sub.name,
          startTime: startOfToday,
          isAllDay: true,
          isSubscription: true,
          amountFormatted: amt,
          subtitle: 'Commitment renewal · $amt',
        ));
      }
    }
  }

  events.sort((a, b) {
    if (a.isAllDay && !b.isAllDay) return -1;
    if (!a.isAllDay && b.isAllDay) return 1;
    return a.startTime.compareTo(b.startTime);
  });

  // --- 2. Today's Habits ---
  final todayHabits = <TodayHabitItem>[];
  for (final h in habits) {
    if (h.isArchived) continue;

    final userChecked = allCheckins.any((c) =>
        c.habitId == h.id &&
        c.memberId == currentUserId &&
        c.checkinDate == todayString);

    final partnerChecked = allCheckins.any((c) =>
        c.habitId == h.id &&
        c.memberId != currentUserId &&
        c.checkinDate == todayString);

    final streak = HabitStreakCalculator.calculate(
      habit: h,
      checkins: allCheckins,
      referenceDate: now,
      currentUserId: h.createdBy,
    );

    final isPrivate = h.targetDaysPerWeek < 0;

    todayHabits.add(TodayHabitItem(
      habit: h,
      habitId: h.id,
      habitName: h.name,
      userCheckedInToday: userChecked,
      partnerCheckedInToday: partnerChecked,
      partnerAcknowledged: false,
      streak: streak.currentStreak,
      isPrivate: isPrivate,
      isOwnedByCurrentUser: h.createdBy == currentUserId,
    ));
  }

  // --- 3. Focus Tasks from Lists ---
  final focusTasks = <TodayListItem>[];
  final validLists = lists.where((l) => !l.isArchived).toList();
  final validListIds = validLists.map((l) => l.id).toSet();
  final listMap = {for (final l in validLists) l.id: l.name};

  // Strictly filter out any tasks whose parent list was deleted or archived
  final uncompletedItems = allListItems
      .where((i) => !i.isCompleted && validListIds.contains(i.listId))
      .toList();
  for (final item in uncompletedItems.take(5)) {
    focusTasks.add(TodayListItem(
      item: item,
      id: item.id,
      title: item.title,
      listId: item.listId,
      listName: listMap[item.listId] ?? 'List',
      isCompleted: item.isCompleted,
    ));
  }

  // --- 4. Lists Summary (Pills) ---
  final listsSummary = <TodayListSummary>[];
  for (final list in validLists) {
    final openCount = allListItems.where((i) => i.listId == list.id && !i.isCompleted).length;
    listsSummary.add(TodayListSummary(
      listId: list.id,
      name: list.name,
      openCount: openCount,
    ));
  }

  // --- 5. Today's & Month's Expenses ---
  final todayExpensesList = <TodayExpenseItem>[];
  double spendTotal = 0.0;
  double monthSpendTotal = 0.0;
  double nonTransferCycleTotal = 0.0;

  final safeStartDay = monthStartDay.clamp(1, 28);
  final cycleStart = startOfToday.day >= safeStartDay
      ? DateTime(now.year, now.month, safeStartDay)
      : DateTime(now.year, now.month - 1, safeStartDay);
  final cycleEnd = DateTime(cycleStart.year, cycleStart.month + 1, cycleStart.day);

  for (final exp in expenses) {
    final expDate = exp.expenseDate.toLocal();
    final expDay = DateTime(expDate.year, expDate.month, expDate.day);
    if (expDate.year == now.year && expDate.month == now.month) {
      monthSpendTotal += exp.amount;
    }
    if (!exp.isTransfer &&
        !expDay.isBefore(cycleStart) &&
        expDay.isBefore(cycleEnd)) {
      nonTransferCycleTotal += exp.amount;
    }
    if (expDate.year == now.year && expDate.month == now.month && expDate.day == now.day) {
      final isMine = exp.paidBy == currentUserId;
      final payer = isMine ? 'You' : partnerName;
      spendTotal += exp.amount;

      todayExpensesList.add(TodayExpenseItem(
        id: exp.id,
        title: exp.title,
        amount: exp.amount,
        category: exp.category ?? 'General',
        paymentMethod: exp.paymentMethod,
        payerName: payer,
        isCurrentUser: isMine,
        expenseDate: expDate,
      ));
    }
  }

  todayExpensesList.sort((a, b) => b.expenseDate.compareTo(a.expenseDate));

  final eventsOnlyCount = events.where((e) => !e.isSubscription).length;

  // --- 6. Serene Morning Quote ---
  final quotes = const [
    'Two lives. One calm habit.',
    'A quiet start, a steady step together.',
    'Clear minds, light hearts, one day at a time.',
    'Today is an open canvas for the two of you.',
    'Gentle mornings create peaceful days.',
    'Shared moments weave our sanctuary.',
    'Breathe in ease. Step into today with joy.',
  ];
  final quoteIndex = now.day % quotes.length;

  return TodayData(
    events: events,
    eventsOnlyCount: eventsOnlyCount,
    todayPlans: todayPlans,
    habits: todayHabits,
    focusTasks: focusTasks,
    openTasksCount: uncompletedItems.length,
    listsSummary: listsSummary,
    todayExpenses: todayExpensesList,
    todaySpendTotal: spendTotal,
    sharedMonthExpensesTotal: monthSpendTotal,
    nonTransferMonthSpendTotal: nonTransferCycleTotal,
    userName: firstName,
    partnerName: partnerName,
    hasPartner: hasPartner,
    morningQuote: quotes[quoteIndex],
  );
});

DateTime _advanceTodayRecurring(DateTime current, String recurrence) {
  switch (recurrence) {
    case 'daily':
      return DateTime(
        current.year,
        current.month,
        current.day + 1,
        current.hour,
        current.minute,
        current.second,
      );
    case 'weekly':
      return DateTime(
        current.year,
        current.month,
        current.day + 7,
        current.hour,
        current.minute,
        current.second,
      );
    case 'biweekly':
    case 'bi-weekly':
      return DateTime(
        current.year,
        current.month,
        current.day + 14,
        current.hour,
        current.minute,
        current.second,
      );
    case 'monthly':
      final nextMonth = current.month == 12 ? 1 : current.month + 1;
      final nextYear = current.month == 12 ? current.year + 1 : current.year;
      final maxDay = DateTime(nextYear, nextMonth + 1, 0).day;
      return DateTime(
        nextYear,
        nextMonth,
        math.min(current.day, maxDay),
        current.hour,
        current.minute,
        current.second,
      );
    case 'yearly':
    case 'annual':
      final nextYear = current.year + 1;
      final maxDay = DateTime(nextYear, current.month + 1, 0).day;
      return DateTime(
        nextYear,
        current.month,
        math.min(current.day, maxDay),
        current.hour,
        current.minute,
        current.second,
      );
    default:
      return DateTime(
        current.year,
        current.month,
        current.day + 7,
        current.hour,
        current.minute,
        current.second,
      );
  }
}

final todayRecentActivityProvider =
    StreamProvider<List<FormattedActivityItem>>((ref) {
  final homeId = ref.watch(activeHomeIdProvider);
  if (homeId == null) return Stream.value([]);
  final db = ref.watch(appDatabaseProvider);
  final user = ref.watch(authProvider).value;
  final partnerName = ref.watch(partnerProfileProvider).displayName;
  final currency = ref.watch(currencyPreferenceProvider);
  // V3.13b: spends show their day only in v3; v2 (flag off) is unchanged.
  final spendDayOnly = ref.watch(v3ShellProvider);

  return db
      .watchActivityEvents(
        homeId,
        currentUserId: user?.id,
        limit: 3,
      )
      .map((rows) {
        return rows.map((r) {
          return ActivityFormatter.format(
            rawEvent: r,
            currentUserId: user?.id,
            partnerName: partnerName,
            preferredCurrencySymbol: currency.symbol,
            spendDayOnly: spendDayOnly,
          );
        }).toList();
      });
});
