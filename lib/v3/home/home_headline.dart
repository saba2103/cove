import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase, ProviderListenable;

import '../../features/auth/auth_controller.dart';
import '../../features/habits/habit_schedule.dart';
import '../../features/profile/user_profile_controller.dart';
import '../../features/routines/routine_controller.dart';
import '../../features/routines/routine_models.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/commitment_due_maths.dart';
import '../income/income_data.dart';
import '../money/money_maths.dart';
import '../money/money_providers.dart';
import '../reports/report_data.dart';
import '../reports/report_maths.dart';
import '../spends/budget_months.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../savings/saving_providers.dart' show v3MissedSavingItemsProvider;
import 'v3_home_missed_stack_data.dart' show oneMissedSavingPerSip;
import '../time/free_together.dart';
import '../time/time_format.dart' show formatClock, formatClock24;
import '../privacy/share_providers.dart' show v3UnsharedIdsProvider;
import '../time/time_occurrences.dart';
import '../time/time_page_providers.dart' show v3TimeSourcesProvider;
import 'v3_home_time.dart' show homeTimeOccurrencesOn;
import 'home_today.dart';
export 'home_today.dart' show homeTimeZoneOffsetProvider, homeTodayProvider;
import 'home_headline_copy.dart';

export '../time/free_together.dart' show BusySpan, FreeWindow;
export 'home_headline_copy.dart';

/// Two-line Home headline `(line1, line2)` (`486:11536`).
typedef HomeHeadline = (String line1, String line2);

/// Named-getter accessors on [HomeHeadline] alongside positional `$1` / `$2`
/// destructuring (`final (line1, line2) = composeHomeHeadline(s, now);`).
extension HomeHeadlineX on HomeHeadline {
  String get line1 => $1;
  String get line2 => $2;
}

/// Default day of the month (`1..28`) on which a new budget/payday cycle begins.
const int kDefaultMonthStartDay = 1;

/// Earliest clock minute (`06:00`) considered for "free together".
const int kFreeTogetherDayStartMinutes = kFreeDayStartMinute;

/// Latest clock minute (`23:00`) considered for "free together" when there is
/// no "Lights out" routine.
const int kFreeTogetherDayEndMinutes = kFreeDayEndMinute;

/// Minimum window length; the one constant lives in `free_together.dart`.
const int kFreeTogetherMinWindowMinutes = kFreeTogetherMinMinutes;

/// Minute step the shown window start is rounded up to.
const int kFreeTogetherRoundingMinutes = kFreeStartRoundingMinutes;

/// Half-open busy span on today's local day (see [BusySpan]).
typedef HomeBusyInterval = BusySpan;

/// One "free together" window (see [FreeWindow]).
typedef FreeTogetherWindow = FreeWindow;

/// Formats minutes from midnight (`0..1439`) as `h:mm` (12-hour, no `AM`/`PM`).
String formatHeadlineClockTime(int minutesFromMidnight) => FreeWindow(
      rawStartMinutes: minutesFromMidnight,
      rawEndMinutes: minutesFromMidnight,
      displayStartMinutes: minutesFromMidnight,
    ).formattedStart;

/// Free-together windows on [now]'s day from `max(now, 06:00)` to
/// [dayEndMinutes], through the shared rule in `free_together.dart`.
List<FreeTogetherWindow> computeFreeTogetherWindows({
  required DateTime now,
  required List<HomeBusyInterval> busyIntervals,
  int minWindowMinutes = kFreeTogetherMinWindowMinutes,
  int dayEndMinutes = kFreeTogetherDayEndMinutes,
}) =>
    freeWindowsBetween(
      fromMinute: math.max(kFreeTogetherDayStartMinutes, minuteCeilOf(now)),
      endMinute: dayEndMinutes,
      busy: busyIntervals,
      minMinutes: minWindowMinutes,
    );

/// Pure input snapshot consumed by [composeHomeHeadline].
///
/// Built from existing Drift/Riverpod records via [HomeSignals.fromRecords] in
/// production (`homeSignalsProvider`), or constructed directly in unit tests.
@immutable
class HomeSignals {
  /// Active EMIs whose due date is strictly before today and not marked paid.
  final int slippedEmiCount;

  /// Active non-EMI commitments (bills/subscriptions) whose due date is
  /// strictly before today and not marked paid.
  final int slippedPaymentCount;

  /// By-you savings whose day passed with no put in, skip or tick (`V3.12k`:
  /// Home's missed stack holds them too, so the headline counts them).
  final int slippedSavingCount;

  /// Day of the month (`1..28`) on which a new budget cycle starts.
  final int monthStartDay;

  /// Active monthly spend budget (`null` or `<= 0` when unset).
  final double? monthlyBudget;

  /// Non-transfer expenses logged in the active budget cycle.
  final double monthlySpent;

  /// Optional explicit override for over-budget state in table-driven tests.
  final bool? isOverBudgetOverride;

  /// Optional explicit override for afternoon spend-pace state in tests.
  final bool? isSpendAheadOfPaceOverride;

  /// True when the home has zero records of any kind yet (and no budget set).
  final bool isDayOne;

  /// Display name (first name preferred) of the viewer for Day one greeting.
  final String userName;

  /// Timed calendar events and scheduled routines of either person today.
  final List<HomeBusyInterval> busyIntervalsToday;

  /// Where today's free time ends: "Lights out" start, or `23:00`.
  final int freeDayEndMinutes;

  /// Names of daily habits not yet checked in today, in display order.
  final List<String> remainingDailyHabitNames;

  /// Count of daily habits already checked in today (distinguishes `all habits
  /// done` from `zero habits`).
  final int completedDailyHabitCount;

  /// Optional real-data month-end report status (`true` when the completed
  /// previous month has an unseen report for the current viewer).
  final bool? hasUnseenMonthReport;

  /// Optional real-data payday status (`true` when a household monthly salary
  /// lands today).
  final bool? isPaydayToday;

  /// Optional real-data unplanned monthly pay (`PayPlan.noJobYet` when regular
  /// monthly pay exists, `null` when no regular monthly pay is configured).
  final double? noJobYetAmount;

  const HomeSignals({
    this.slippedEmiCount = 0,
    this.slippedPaymentCount = 0,
    this.slippedSavingCount = 0,
    this.monthStartDay = kDefaultMonthStartDay,
    this.monthlyBudget,
    this.monthlySpent = 0.0,
    this.isOverBudgetOverride,
    this.isSpendAheadOfPaceOverride,
    this.isDayOne = false,
    this.userName = '',
    this.busyIntervalsToday = const <HomeBusyInterval>[],
    this.freeDayEndMinutes = kFreeTogetherDayEndMinutes,
    this.remainingDailyHabitNames = const <String>[],
    this.completedDailyHabitCount = 0,
    this.hasUnseenMonthReport,
    this.isPaydayToday,
    this.noJobYetAmount,
  });

  int get totalSlippedCount =>
      slippedEmiCount + slippedPaymentCount + slippedSavingCount;

  int get totalDailyHabitCount =>
      remainingDailyHabitNames.length + completedDailyHabitCount;

  /// Whether spending has crossed [monthlyBudget] in the active cycle.
  bool get isOverBudget {
    if (isOverBudgetOverride != null) return isOverBudgetOverride!;
    final budget = monthlyBudget;
    return budget != null && budget > 0 && monthlySpent > budget;
  }

  /// Start date (at `00:00`) of the active budget cycle containing [now].
  DateTime cycleStartFor(DateTime now) {
    final safeStartDay = monthStartDay.clamp(1, 28);
    if (now.day >= safeStartDay) {
      return DateTime(now.year, now.month, safeStartDay);
    }
    return DateTime(now.year, now.month - 1, safeStartDay);
  }

  /// Exclusive end date (at `00:00`) of the active budget cycle containing [now].
  DateTime cycleEndFor(DateTime now) {
    final start = cycleStartFor(now);
    return DateTime(start.year, start.month + 1, start.day);
  }

  /// Whether [monthlySpent] exceeds the pro-rata share of [monthlyBudget]
  /// elapsed through [now]'s day (`spent > budget * elapsedDays / daysInCycle`).
  bool isSpendAheadOfPaceAt(DateTime now) {
    if (isSpendAheadOfPaceOverride != null) {
      return isSpendAheadOfPaceOverride!;
    }
    final budget = monthlyBudget;
    if (budget == null || budget <= 0) return false;

    final start = cycleStartFor(now);
    final end = cycleEndFor(now);
    final today = DateTime(now.year, now.month, now.day);
    final totalDays = math.max(1, end.difference(start).inDays);
    final elapsedDays = (today.difference(start).inDays + 1).clamp(1, totalDays);
    final allowedSoFar = budget * elapsedDays / totalDays;
    return monthlySpent > allowedSoFar;
  }

  /// Derives [HomeSignals] purely from existing Cove records at [now].
  ///
  /// When [timeZoneOffset] is supplied, timestamps are projected into that
  /// fixed UTC offset (`dt.toUtc().add(timeZoneOffset)`), and [now] itself is
  /// interpreted in that same zone if passed in UTC. Otherwise timestamps are
  /// aligned to [now]'s `isUtc` mode (`toUtc()` vs `toLocal()`).
  factory HomeSignals.fromRecords({
    required DateTime now,
    Duration? timeZoneOffset,
    int monthStartDay = kDefaultMonthStartDay,
    String userName = '',
    String? currentUserId,
    double? monthlyBudget,
    List<LocalSubscription> subscriptions = const <LocalSubscription>[],
    List<LocalCommitmentPayment> commitmentPayments =
        const <LocalCommitmentPayment>[],
    CommitmentWhoPays? viewerCommitmentRole,
    bool onlyMissedWhenPayableByViewer = false,
    String? homeCreatorId,
    int missedSavingCount = 0,
    List<LocalExpense> expenses = const <LocalExpense>[],
    List<LocalHabit> habits = const <LocalHabit>[],
    List<LocalHabitCheckin> habitCheckins = const <LocalHabitCheckin>[],
    List<LocalCalendarEvent> calendarEvents = const <LocalCalendarEvent>[],
    List<Routine> routines = const <Routine>[],
    List<RoutineEvent> routineEvents = const <RoutineEvent>[],
    List<LocalListItem> listItems = const <LocalListItem>[],
    List<LocalIncome> incomes = const <LocalIncome>[],
    List<TimeOccurrence>? timeOccurrencesToday,
    bool? isDayOneOverride,
    bool? hasUnseenMonthReport,
    bool? isPaydayToday,
    double? noJobYetAmount,
  }) {
    DateTime alignZone(DateTime dt) {
      if (timeZoneOffset != null) {
        return dt.toUtc().add(timeZoneOffset);
      }
      return now.isUtc ? dt.toUtc() : dt.toLocal();
    }

    final zonedNow = timeZoneOffset != null && now.isUtc
        ? now.add(timeZoneOffset)
        : now;
    final today = DateTime(zonedNow.year, zonedNow.month, zonedNow.day);
    final todayKey = _formatIsoDate(today);

    // 1. Slipped commitments / EMIs (shared due/missed rule: only `'manual'`
    //    unpaid items strictly before today; `'auto'` items and savings never
    //    count as missed).
    final dueSnapshot = evaluateCommitmentsDueAndMissed(
      subscriptions: subscriptions,
      payments: commitmentPayments,
      now: now,
      timeZoneOffset: timeZoneOffset,
      viewerRole: viewerCommitmentRole,
      onlyMissedWhenPayableByViewer: onlyMissedWhenPayableByViewer,
      homeCreatorId: homeCreatorId,
    );
    final slippedEmis = dueSnapshot.missedLoanCount;
    final slippedPayments = dueSnapshot.missedBillCount;

    // 2. Monthly budget & spend pace in the active cycle.
    final safeStartDay = monthStartDay.clamp(1, 28);
    final cycleStart = today.day >= safeStartDay
        ? DateTime(today.year, today.month, safeStartDay)
        : DateTime(today.year, today.month - 1, safeStartDay);
    final cycleEnd = DateTime(
      cycleStart.year,
      cycleStart.month + 1,
      cycleStart.day,
    );

    var spentPaise = 0;
    for (final exp in expenses) {
      if (!isDayToDaySpend(exp)) continue;
      final expZoned = alignZone(exp.expenseDate);
      final expDay = DateTime(expZoned.year, expZoned.month, expZoned.day);
      if (!expDay.isBefore(cycleStart) && expDay.isBefore(cycleEnd)) {
        spentPaise += spendAmountInPaise(exp.amount);
      }
    }
    final spentThisCycle = spentPaise / 100.0;

    // 3. Daily habits & today's check-ins (`03-rules-and-maths.md` § Habits:
    // "Left today counts daily habits only").
    final nonArchivedDailyHabits = habits.where((h) {
      if (h.isArchived) return false;
      final sched = HabitSchedule.parse(
        h.cadence,
        targetDays: h.targetDaysPerWeek,
      );
      return sched.frequency == 'daily';
    }).toList(growable: false);

    final relevantHabits = (currentUserId != null && currentUserId.isNotEmpty)
        ? () {
            final mine = nonArchivedDailyHabits
                .where((h) => h.createdBy == currentUserId)
                .toList(growable: false);
            return mine.isNotEmpty ? mine : nonArchivedDailyHabits;
          }()
        : nonArchivedDailyHabits;

    final remainingHabits = <String>[];
    var completedHabits = 0;
    for (final habit in relevantHabits) {
      final isDone = habitCheckins.any(
        (c) =>
            c.habitId == habit.id &&
            c.checkinDate == todayKey &&
            !c.memberId.startsWith('ack:') &&
            (currentUserId == null ||
                currentUserId.isEmpty ||
                habit.createdBy != currentUserId ||
                c.memberId == currentUserId),
      );
      if (isDone) {
        completedHabits++;
      } else {
        remainingHabits.add(habit.name);
      }
    }

    // 4. Busy spans today from plans and routines of both people, through the
    // shared Time maths (`V3.7b`). Times are already in the headline's zone.
    DateTime wall(DateTime dt) => DateTime.utc(
          dt.year,
          dt.month,
          dt.day,
          dt.hour,
          dt.minute,
          dt.second,
        );
    final routineById = <String, Routine>{for (final r in routines) r.id: r};
    final day = civilDate(today);
    // V3.7m: from the v3 rows (skips, "Just tonight" owners) when given.
    final occurrences = timeOccurrencesToday ?? occurrencesForDay(
      day: day,
      zone: const CoveTimeZone.fixed(Duration.zero),
      plans: <PlanInput>[
        for (final e in calendarEvents)
          PlanInput(
            id: e.id,
            title: e.title,
            start: wall(alignZone(e.startTime)),
            end: wall(alignZone(e.endTime)),
            owner: e.owner ?? kOwnerBoth,
            isAllDay: e.isAllDay,
            repeat: planRepeatOf(e.recurrence),
            days: parseWeekdays(e.daysJson),
          ),
      ],
      routines: <RoutineInput>[
        for (final ev in routineEvents)
          if (routineById[ev.routineId] case final Routine parent)
            RoutineInput(
              id: ev.id,
              title: ev.title,
              startMinute: ev.startMinutes,
              endMinute: ev.endMinutes,
              owner: ev.owner,
              frequency: RoutineFrequency.days,
              days: parent.days,
            ),
      ],
    );
    final busy = busySpansOn(day, occurrences);
    final freeDayEnd =
        lightsOutStartOn(day, occurrences) ?? kFreeTogetherDayEndMinutes;

    // 5. Day one: true only when no records of any kind exist yet and no budget is set
    // (or when onboarding steps on Day-one Home are still in progress).
    final hasAnyRecord = subscriptions.isNotEmpty ||
        expenses.isNotEmpty ||
        incomes.isNotEmpty ||
        habits.isNotEmpty ||
        habitCheckins.isNotEmpty ||
        calendarEvents.isNotEmpty ||
        routineEvents.isNotEmpty ||
        listItems.isNotEmpty ||
        (monthlyBudget != null && monthlyBudget > 0);

    return HomeSignals(
      slippedEmiCount: slippedEmis,
      slippedPaymentCount: slippedPayments,
      slippedSavingCount: missedSavingCount,
      monthStartDay: safeStartDay,
      monthlyBudget: monthlyBudget,
      monthlySpent: spentThisCycle,
      isDayOne: isDayOneOverride ?? !hasAnyRecord,
      userName: userName,
      busyIntervalsToday: busy,
      freeDayEndMinutes: freeDayEnd,
      remainingDailyHabitNames: remainingHabits,
      completedDailyHabitCount: completedHabits,
      hasUnseenMonthReport: hasUnseenMonthReport,
      isPaydayToday: isPaydayToday,
      noJobYetAmount: noJobYetAmount,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HomeSignals &&
          slippedEmiCount == other.slippedEmiCount &&
          slippedPaymentCount == other.slippedPaymentCount &&
          slippedSavingCount == other.slippedSavingCount &&
          monthStartDay == other.monthStartDay &&
          monthlyBudget == other.monthlyBudget &&
          monthlySpent == other.monthlySpent &&
          isOverBudgetOverride == other.isOverBudgetOverride &&
          isSpendAheadOfPaceOverride == other.isSpendAheadOfPaceOverride &&
          isDayOne == other.isDayOne &&
          userName == other.userName &&
          listEquals(busyIntervalsToday, other.busyIntervalsToday) &&
          freeDayEndMinutes == other.freeDayEndMinutes &&
          listEquals(
            remainingDailyHabitNames,
            other.remainingDailyHabitNames,
          ) &&
          completedDailyHabitCount == other.completedDailyHabitCount &&
          hasUnseenMonthReport == other.hasUnseenMonthReport &&
          isPaydayToday == other.isPaydayToday &&
          noJobYetAmount == other.noJobYetAmount;

  @override
  int get hashCode => Object.hash(
        slippedEmiCount,
        slippedPaymentCount,
        slippedSavingCount,
        monthStartDay,
        monthlyBudget,
        monthlySpent,
        isOverBudgetOverride,
        isSpendAheadOfPaceOverride,
        isDayOne,
        userName,
        Object.hashAll(busyIntervalsToday),
        freeDayEndMinutes,
        Object.hashAll(remainingDailyHabitNames),
        completedDailyHabitCount,
        hasUnseenMonthReport,
        isPaydayToday,
        noJobYetAmount,
      );
}

String _formatIsoDate(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Composes the two-line Home headline `(line1, line2)` from [s] and [now]
/// (`486:11536` `Home · the headline through the day`).
///
/// Priority order (first match wins):
/// 1. A payment slipped (commitment/EMI due date passed and unpaid).
/// 2. Day one (no records of any kind yet — beats payday because with no
///    records there is nothing to plan).
/// 3. Payday / the 1st of the month (`now.day == s.monthStartDay`).
/// 4. Over budget this month.
/// 5. By the clock (`now`'s wall-clock hour/minute):
///    - Morning (`05:00`–`11:59`): free together window -> falls back to
///      Afternoon spend pace when no `>= 30m` free window exists today.
///    - Afternoon (`12:00`–`16:59`): spends on track vs running ahead.
///    - Evening (`17:00`–`21:59`): free at `<time>` -> falls back to Night
///      when no `>= 30m` free window remains before `23:00`.
///    - Night (`22:00`–`04:59`): habits left vs all done for today.
HomeHeadline composeHomeHeadline(
  HomeSignals s,
  DateTime now, {
  bool use24Hour = false,
}) {
  // 1. A payment slipped.
  final totalSlipped = s.totalSlippedCount;
  if (totalSlipped > 0) {
    // V3.12k: one names what slipped; two or more count "payments".
    if (totalSlipped == 1) {
      final line1 = s.slippedEmiCount == 1
          ? HomeHeadlineCopy.oneEmiSlippedLine1
          : s.slippedSavingCount == 1
              ? HomeHeadlineCopy.oneSavingSlippedLine1
              : HomeHeadlineCopy.oneBillSlippedLine1;
      return (line1, HomeHeadlineCopy.paymentSlippedLine2);
    }
    return (
      HomeHeadlineCopy.manyPaymentsSlippedLine1(totalSlipped),
      HomeHeadlineCopy.paymentsSlippedLine2,
    );
  }

  // 2. Day one (beats payday and over budget: with no records there is nothing to plan).
  if (s.isDayOne) {
    return (
      HomeHeadlineCopy.dayOneLine1(s.userName),
      HomeHeadlineCopy.dayOneLine2,
    );
  }

  // 3. Payday & month-end (`486:11536`, `486:11744`, `486:11813`, `V3.3h` Part 2c):
  //    - Active on the 1st / cycle start when a monthly report is ready or pay
  //      still has unplanned money (or before income rows are configured).
  //    - Also active on any custom salary payday when `noJobYet > 0`.
  final safeStartDay = s.monthStartDay.clamp(1, 28);
  final hasUnplannedPay = s.noJobYetAmount == null
      ? null
      : moneyAmountInPaise(s.noJobYetAmount!) > 0;
  final isCycleStartDay = now.day == safeStartDay;
  final reportReadyToday = isCycleStartDay && (s.hasUnseenMonthReport ?? false);
  final paydayUnplannedToday = (s.isPaydayToday ?? false) &&
      (hasUnplannedPay ?? true);
  final cycleStartFreshToday = isCycleStartDay &&
      (s.hasUnseenMonthReport == null &&
              s.isPaydayToday == null &&
              s.noJobYetAmount == null ||
          hasUnplannedPay != false);
  if (reportReadyToday || paydayUnplannedToday || cycleStartFreshToday) {
    return (HomeHeadlineCopy.paydayLine1, HomeHeadlineCopy.paydayLine2);
  }

  // 4. Over budget this month.
  if (s.isOverBudget) {
    final cycleMonth = s.cycleStartFor(now).month;
    return (
      HomeHeadlineCopy.overBudgetLine1(HomeHeadlineCopy.monthName(cycleMonth)),
      HomeHeadlineCopy.overBudgetLine2,
    );
  }

  // 5. By the clock.
  final hour = now.hour;

  // 5a. Morning: 05:00 – 11:59.
  if (hour >= 5 && hour < 12) {
    final end = _insideWindowEnd(s, now, use24Hour);
    if (end != null) {
      return (
        HomeHeadlineCopy.morningLine1,
        HomeHeadlineCopy.morningInsideLine2(end),
      );
    }
    final windows = computeFreeTogetherWindows(
      now: now,
      busyIntervals: s.busyIntervalsToday,
      dayEndMinutes: s.freeDayEndMinutes,
    );
    if (windows.isNotEmpty) {
      return (
        HomeHeadlineCopy.morningLine1,
        HomeHeadlineCopy.morningLine2(windows.first.formattedStart),
      );
    }
    // Fallback when morning has no >= 30m free window: next rule (Afternoon).
    return _composeAfternoonHeadline(s, now);
  }

  // 5b. Afternoon: 12:00 – 16:59.
  if (hour >= 12 && hour < 17) {
    return _composeAfternoonHeadline(s, now);
  }

  // 5c. Evening: 17:00 – 21:59.
  if (hour >= 17 && hour < 22) {
    final end = _insideWindowEnd(s, now, use24Hour);
    if (end != null) {
      return (
        HomeHeadlineCopy.eveningInsideLine1(end),
        HomeHeadlineCopy.eveningLine2,
      );
    }
    final windows = computeFreeTogetherWindows(
      now: now,
      busyIntervals: s.busyIntervalsToday,
      dayEndMinutes: s.freeDayEndMinutes,
    );
    if (windows.isNotEmpty) {
      return (
        HomeHeadlineCopy.eveningLine1(windows.first.formattedStart),
        HomeHeadlineCopy.eveningLine2,
      );
    }
    // Fallback when evening has no >= 30m free window left: next rule (Night).
    return _composeNightHeadline(s);
  }

  // 5d. Night: 22:00 – 04:59.
  return _composeNightHeadline(s);
}

/// V3.21y (PROPOSED 3): when [now] is inside a free window, its end as the
/// Free together widget writes it ("7:40 AM", "17:00"); else null. The
/// window is the widget's: today's windows counted from 06:00, so one that
/// has begun keeps its real length.
String? _insideWindowEnd(HomeSignals s, DateTime now, bool use24Hour) {
  final nowSeconds = (now.hour * 60 + now.minute) * 60 + now.second;
  for (final w in freeWindowsBetween(
    fromMinute: kFreeTogetherDayStartMinutes,
    endMinute: s.freeDayEndMinutes,
    busy: s.busyIntervalsToday,
  )) {
    if (w.rawStartMinutes * 60 > nowSeconds) return null;
    if (w.rawEndMinutes * 60 > nowSeconds) {
      return use24Hour
          ? formatClock24(w.rawEndMinutes)
          : formatClock(w.rawEndMinutes);
    }
  }
  return null;
}

HomeHeadline _composeAfternoonHeadline(HomeSignals s, DateTime now) {
  if (s.isSpendAheadOfPaceAt(now)) {
    return (
      HomeHeadlineCopy.afternoonAheadLine1,
      HomeHeadlineCopy.afternoonAheadLine2,
    );
  }
  return (
    HomeHeadlineCopy.afternoonOnTrackLine1,
    HomeHeadlineCopy.afternoonOnTrackLine2,
  );
}

HomeHeadline _composeNightHeadline(HomeSignals s) {
  final remaining = s.remainingDailyHabitNames;
  if (remaining.isEmpty) {
    return (
      HomeHeadlineCopy.allHabitsDoneLine1,
      HomeHeadlineCopy.allHabitsDoneLine2,
    );
  }
  final line1 = remaining.length == 1
      ? HomeHeadlineCopy.oneHabitLeftLine1
      : HomeHeadlineCopy.manyHabitsLeftLine1(remaining.length);
  return (line1, HomeHeadlineCopy.habitLeftLine2(remaining.first));
}

// --- Riverpod Providers (Existing Data Only) ---

/// Constant provider for "Month starts on" (defaulting to day `1` for now).
final monthStartsOnProvider = Provider<int>((ref) => kDefaultMonthStartDay);

/// The app's "now". Rebuilds only when [homeTodayProvider]'s date changes
/// (midnight, or the app returning on a new day), so every page that reads
/// it moves to the new day together and nothing rebuilds otherwise.
final homeClockNowProvider = Provider<DateTime>((ref) {
  ref.watch(homeTodayProvider);
  return homeWallNow(ref.watch(homeTimeZoneOffsetProvider));
});

/// The moment of an action (an edit, its sync stamp, a sheet's default).
///
/// Call it at the moment of the action: `ref.homeNow()` (or
/// `container.homeNow()`, `homeNowFrom(read)`). While [homeClockNowProvider]
/// follows the live clock this is the real time now, refreshing "today"
/// first if the date moved; when a scope pins [homeClockNowProvider] (tests,
/// previews) it returns the pinned value. It reads through the caller's own
/// ref, so a nested scope's pin is seen.
DateTime homeNowFrom(
  T Function<T>(ProviderListenable<T> provider) read, {
  bool Function(ProviderBase<Object?> provider)? exists,
}) {
  final offset = read(homeTimeZoneOffsetProvider);
  var seen = read(homeClockNowProvider);
  // The real moment, in the same form (UTC or local) as the day value.
  DateTime liveLike() {
    final live = homeWallNow(offset);
    return offset == null && seen.isUtc ? live.toUtc() : live;
  }

  if (!_homeSameDay(seen, liveLike()) && (exists?.call(homeTodayProvider) ?? false)) {
    read(homeTodayProvider.notifier).refresh();
    seen = read(homeClockNowProvider);
  }
  final live = liveLike();
  return _homeSameDay(seen, live) ? live : seen;
}

extension HomeNowWidgetRef on WidgetRef {
  /// See [homeNowFrom].
  DateTime homeNow() => homeNowFrom(read, exists: exists);
}

extension HomeNowRef on Ref {
  /// See [homeNowFrom].
  DateTime homeNow() => homeNowFrom(read, exists: exists);
}

extension HomeNowContainer on ProviderContainer {
  /// See [homeNowFrom].
  DateTime homeNow() => homeNowFrom(read, exists: exists);
}

bool _homeSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Assembles [HomeSignals] reactively from existing Cove streams and providers.
final homeSignalsProvider = Provider<HomeSignals>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final timeZoneOffset = ref.watch(homeTimeZoneOffsetProvider);
  final monthStartDay = ref.watch(monthStartsOnProvider);
  final monthlyBudget = ref.watch(v3CurrentMonthBudgetProvider).effectiveTotal;

  final authUser = ref.watch(authProvider).value;
  final userProfile = ref.watch(userProfileProvider);
  final rawName = userProfile.displayName.trim().isNotEmpty
      ? userProfile.displayName.trim()
      : (authUser?.displayName?.trim() ?? '');
  final firstName = rawName.isEmpty ? '' : rawName.split(RegExp(r'\s+')).first;

  final pendingCommitments = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.commitment),
  );
  final pendingExpenses = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.expense),
  );
  final pendingHabits = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.habit),
  );
  final pendingEvents = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.event),
  );
  final pendingRoutineEvents = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.routineEvent),
  );
  final pendingListItems = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.listItem),
  );

  final subscriptions =
      (ref.watch(activeHomeSubscriptionsProvider).value ??
              const <LocalSubscription>[])
          .where((s) => !pendingCommitments.contains(s.id))
          .toList(growable: false);
  final optimisticExpenses = ref.watch(v3OptimisticEditedExpensesProvider);
  // Together leaves out spends that never left this phone (`V3.20g`).
  final unshared = ref.watch(v3UnsharedIdsProvider);
  final expenses =
      (ref.watch(activeHomeExpensesProvider).value ?? const <LocalExpense>[])
          .where(
            (e) => !pendingExpenses.contains(e.id) && !unshared.contains(e.id),
          )
          .map((raw) {
            final opt = optimisticExpenses[raw.id];
            return (opt != null && raw == opt.previous) ? opt.updated : raw;
          })
          .toList(growable: false);
  final habits =
      (ref.watch(activeHomeHabitsProvider).value ?? const <LocalHabit>[])
          .where((h) => !pendingHabits.contains(h.id))
          .toList(growable: false);
  final checkins = ref.watch(activeHomeAllHabitCheckinsProvider).value ??
      const <LocalHabitCheckin>[];
  final calendarEvents =
      (ref.watch(activeHomeCalendarEventsProvider).value ??
              const <LocalCalendarEvent>[])
          .where((e) => !pendingEvents.contains(e.id))
          .toList(growable: false);
  final routines =
      ref.watch(activeHomeRoutinesProvider).value ?? const <Routine>[];
  final routineEvents =
      (ref.watch(activeHomeAllRoutineEventsProvider).value ??
              const <RoutineEvent>[])
          .where((e) => !pendingRoutineEvents.contains(e.id))
          .toList(growable: false);
  final listItems =
      (ref.watch(activeHomeAllListItemsProvider).value ??
              const <LocalListItem>[])
          .where((i) => !pendingListItems.contains(i.id))
          .toList(growable: false);
  final incomes = ref.watch(v3FilteredIncomesProvider);
  final timeSources = ref.watch(v3TimeSourcesProvider).value;
  final timeOccurrences = timeSources == null
      ? null
      : homeTimeOccurrencesOn(
          sources: timeSources,
          day: civilDate(now),
          zone: timeZoneOffset == null
              ? CoveTimeZone.device
              : CoveTimeZone.fixed(timeZoneOffset),
          hiddenPlanIds: pendingEvents,
          hiddenRoutineEventIds: pendingRoutineEvents,
        );

  final hasOtherRecords = subscriptions.isNotEmpty ||
      expenses.isNotEmpty ||
      habits.isNotEmpty ||
      checkins.isNotEmpty ||
      routineEvents.isNotEmpty ||
      listItems.isNotEmpty ||
      (monthlyBudget != null && monthlyBudget > 0);
  // The same exit rule as [V3HomeDayOneState.showDayOneBody] (V3.20d: the
  // partner no longer counts).
  final isDayOneOnboarding = !hasOtherRecords &&
      !(incomes.isNotEmpty && calendarEvents.isNotEmpty);

  final zonedNow =
      timeZoneOffset != null && now.isUtc ? now.add(timeZoneOffset) : now;
  final currentMonthKey = formatIncomeMonthKey(zonedNow);
  final payPlan = ref.watch(v3PayPlanForMonthProvider(currentMonthKey));
  final payday = ref.watch(v3PaydayProvider);

  final viewerUserId = authUser?.id ?? 'local_user';
  final moneyDateMarks = ref.watch(v3EffectiveMoneyDateMarksProvider);
  final budgetRows = ref.watch(v3EffectiveBudgetMonthsProvider);
  final incomeAmounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final incomeReceipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];
  final home = ref.watch(activeHomeProvider).value;
  final unseenReportMonth = reportToOpenOnce(
    now: now,
    userId: viewerUserId,
    moneyDateMarks: moneyDateMarks,
    dismissedLaterMonths: const <String>{},
    expenses: expenses.where(isDayToDaySpend).toList(growable: false),
    budgetRows: budgetRows,
    incomes: incomes,
    incomeAmounts: incomeAmounts,
    incomeReceipts: incomeReceipts,
    subscriptions: subscriptions,
    homeCreatedAt: home?.createdAt,
    timeZoneOffset: timeZoneOffset,
  );

  // Bills, loans and the missed-payment count always read the v17 records and
  // payments (`V3.4k` item 2); there is no v2-only read left on Home.
  final commitmentPayments =
      (ref.watch(activeHomeCommitmentPaymentsProvider).value ??
              const <LocalCommitmentPayment>[])
          .where((p) => !pendingCommitments.contains(p.subscriptionId))
          .toList(growable: false);
  final homeCreatorId = home?.createdBy;
  final CommitmentWhoPays viewerCommitmentRole = (authUser?.id != null &&
          homeCreatorId != null &&
          homeCreatorId.isNotEmpty &&
          authUser!.id != homeCreatorId)
      ? CommitmentWhoPays.ancy
      : CommitmentWhoPays.you;

  return HomeSignals.fromRecords(
    now: now,
    timeZoneOffset: timeZoneOffset,
    monthStartDay: monthStartDay,
    userName: firstName,
    currentUserId: authUser?.id,
    monthlyBudget: monthlyBudget,
    subscriptions: subscriptions,
    commitmentPayments: commitmentPayments,
    viewerCommitmentRole: viewerCommitmentRole,
    onlyMissedWhenPayableByViewer: true,
    homeCreatorId: homeCreatorId,
    missedSavingCount:
        oneMissedSavingPerSip(ref.watch(v3MissedSavingItemsProvider)).length,
    expenses: expenses,
    habits: habits,
    habitCheckins: checkins,
    calendarEvents: calendarEvents,
    routines: routines,
    routineEvents: routineEvents,
    listItems: listItems,
    incomes: incomes,
    timeOccurrencesToday: timeOccurrences,
    isDayOneOverride: isDayOneOnboarding ? true : false,
    hasUnseenMonthReport: unseenReportMonth != null,
    isPaydayToday: payday.isToday,
    noJobYetAmount: payPlan.hasRegularPay ? payPlan.noJobYet : null,
  );
});

/// Composes the active [HomeHeadline] from [homeSignalsProvider] and
/// [homeClockNowProvider].
final homeHeadlineProvider = Provider<HomeHeadline>((ref) {
  final signals = ref.watch(homeSignalsProvider);
  final now = ref.watch(homeClockNowProvider);
  return composeHomeHeadline(signals, now);
});

/// [homeHeadlineProvider] for a phone set to the 24-hour clock (V3.21y).
final homeHeadline24HourProvider = Provider<HomeHeadline>((ref) {
  final signals = ref.watch(homeSignalsProvider);
  final now = ref.watch(homeClockNowProvider);
  return composeHomeHeadline(signals, now, use24Hour: true);
});
