import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import '../shell/v3_shell_flag.dart';
import '../spends/budget_months.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import 'home_headline_copy.dart';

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

/// Earliest clock minute (`06:00` = `360`) considered for "free together".
const int kFreeTogetherDayStartMinutes = 6 * 60;

/// Latest clock minute (`23:00` = `1380`) considered for "free together".
const int kFreeTogetherDayEndMinutes = 23 * 60;

/// Minimum contiguous uncovered duration (in minutes) required for a gap to
/// count as a "free together" window (`03-rules-and-maths.md` suggests `30`).
const int kFreeTogetherMinWindowMinutes = 30;

/// Minute-grid step (`5` minutes) to which the displayed free-window start time
/// is rounded up.
const int kFreeTogetherRoundingMinutes = 5;

/// Half-open busy span `[startMinutes, endMinutes)` in minutes from midnight
/// (`0..1440`) on `now`'s local calendar day.
@immutable
class HomeBusyInterval {
  final int startMinutes;
  final int endMinutes;

  const HomeBusyInterval({
    required this.startMinutes,
    required this.endMinutes,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HomeBusyInterval &&
          startMinutes == other.startMinutes &&
          endMinutes == other.endMinutes;

  @override
  int get hashCode => Object.hash(startMinutes, endMinutes);
}

/// Computed "free together" availability between `max(now, 06:00)` and `23:00`.
@immutable
class FreeTogetherWindow {
  /// Raw start minute (`0..1380`) of the qualifying uncovered gap.
  final int rawStartMinutes;

  /// Raw end minute (`0..1380`) of the qualifying uncovered gap.
  final int rawEndMinutes;

  /// Display start minute rounded up to the next 5-minute mark.
  final int displayStartMinutes;

  const FreeTogetherWindow({
    required this.rawStartMinutes,
    required this.rawEndMinutes,
    required this.displayStartMinutes,
  });

  int get durationMinutes => rawEndMinutes - rawStartMinutes;

  /// Formats [displayStartMinutes] on a 12-hour clock without `AM`/`PM`
  /// (`"7:30"`, `"6:00"`, `"12:05"`), matching Figma `486:11562` and `486:11574`.
  String get formattedStart => formatHeadlineClockTime(displayStartMinutes);
}

/// Formats minutes from midnight (`0..1439`) as `h:mm` (12-hour, no `AM`/`PM`).
String formatHeadlineClockTime(int minutesFromMidnight) {
  final normalized = ((minutesFromMidnight % 1440) + 1440) % 1440;
  final hour24 = normalized ~/ 60;
  final minute = normalized % 60;
  final hour12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
  final minStr = minute.toString().padLeft(2, '0');
  return '$hour12:$minStr';
}

/// Computes all qualifying "free together" windows (`>= 30` minutes) between
/// `max(now, 06:00)` and `23:00` on [now]'s calendar day that are uncovered by
/// any interval in [busyIntervals].
List<FreeTogetherWindow> computeFreeTogetherWindows({
  required DateTime now,
  required List<HomeBusyInterval> busyIntervals,
  int minWindowMinutes = kFreeTogetherMinWindowMinutes,
}) {
  final hasSubMinute =
      now.second > 0 || now.millisecond > 0 || now.microsecond > 0;
  final nowCeilingMinutes =
      now.hour * 60 + now.minute + (hasSubMinute ? 1 : 0);
  final floorMin = math.max(kFreeTogetherDayStartMinutes, nowCeilingMinutes);
  if (floorMin >= kFreeTogetherDayEndMinutes) {
    return const <FreeTogetherWindow>[];
  }

  final clipped = <HomeBusyInterval>[];
  for (final span in busyIntervals) {
    final s = span.startMinutes.clamp(floorMin, kFreeTogetherDayEndMinutes);
    final e = span.endMinutes.clamp(floorMin, kFreeTogetherDayEndMinutes);
    if (e > s) {
      clipped.add(HomeBusyInterval(startMinutes: s, endMinutes: e));
    }
  }
  clipped.sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

  final merged = <HomeBusyInterval>[];
  for (final span in clipped) {
    if (merged.isEmpty || span.startMinutes > merged.last.endMinutes) {
      merged.add(span);
    } else if (span.endMinutes > merged.last.endMinutes) {
      merged[merged.length - 1] = HomeBusyInterval(
        startMinutes: merged.last.startMinutes,
        endMinutes: span.endMinutes,
      );
    }
  }

  final windows = <FreeTogetherWindow>[];
  var cursor = floorMin;

  void addGap(int start, int end) {
    if (end - start < minWindowMinutes) return;
    final roundedStart = ((start + kFreeTogetherRoundingMinutes - 1) ~/
            kFreeTogetherRoundingMinutes) *
        kFreeTogetherRoundingMinutes;
    windows.add(
      FreeTogetherWindow(
        rawStartMinutes: start,
        rawEndMinutes: end,
        displayStartMinutes: roundedStart,
      ),
    );
  }

  for (final busy in merged) {
    if (busy.startMinutes > cursor) {
      addGap(cursor, busy.startMinutes);
    }
    cursor = math.max(cursor, busy.endMinutes);
  }
  if (cursor < kFreeTogetherDayEndMinutes) {
    addGap(cursor, kFreeTogetherDayEndMinutes);
  }

  return windows;
}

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
    this.monthStartDay = kDefaultMonthStartDay,
    this.monthlyBudget,
    this.monthlySpent = 0.0,
    this.isOverBudgetOverride,
    this.isSpendAheadOfPaceOverride,
    this.isDayOne = false,
    this.userName = '',
    this.busyIntervalsToday = const <HomeBusyInterval>[],
    this.remainingDailyHabitNames = const <String>[],
    this.completedDailyHabitCount = 0,
    this.hasUnseenMonthReport,
    this.isPaydayToday,
    this.noJobYetAmount,
  });

  int get totalSlippedCount => slippedEmiCount + slippedPaymentCount;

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
    List<LocalExpense> expenses = const <LocalExpense>[],
    List<LocalHabit> habits = const <LocalHabit>[],
    List<LocalHabitCheckin> habitCheckins = const <LocalHabitCheckin>[],
    List<LocalCalendarEvent> calendarEvents = const <LocalCalendarEvent>[],
    List<Routine> routines = const <Routine>[],
    List<RoutineEvent> routineEvents = const <RoutineEvent>[],
    List<LocalListItem> listItems = const <LocalListItem>[],
    List<LocalIncome> incomes = const <LocalIncome>[],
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
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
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

    // 4. Busy intervals today from timed calendar events + routines of both people.
    final busy = <HomeBusyInterval>[];

    for (final event in calendarEvents) {
      if (event.isAllDay) continue;
      final startZoned = alignZone(event.startTime);
      final endZoned = alignZone(event.endTime);
      final rec = event.recurrence?.toLowerCase().trim();
      final hasRecurrence = rec != null && rec.isNotEmpty && rec != 'none';

      if (!hasRecurrence) {
        _addClippedDateTimeSpan(busy, today, tomorrow, startZoned, endZoned);
      } else {
        final duration = endZoned.difference(startZoned);
        var cursor = startZoned;
        var safety = 0;
        final yesterday = DateTime(today.year, today.month, today.day - 1);
        while (DateTime(cursor.year, cursor.month, cursor.day)
                .isBefore(yesterday) &&
            safety < 1000) {
          safety++;
          cursor = _advanceRecurringEvent(cursor, rec);
        }
        safety = 0;
        while (!DateTime(cursor.year, cursor.month, cursor.day)
                .isAfter(today) &&
            safety < 1000) {
          safety++;
          _addClippedDateTimeSpan(
            busy,
            today,
            tomorrow,
            cursor,
            cursor.add(duration),
          );
          cursor = _advanceRecurringEvent(cursor, rec);
        }
      }
    }

    final routineById = <String, Routine>{for (final r in routines) r.id: r};
    final todayWeekday = today.weekday;
    final yesterdayWeekday =
        DateTime(today.year, today.month, today.day - 1).weekday;

    for (final ev in routineEvents) {
      final parent = routineById[ev.routineId];
      if (parent == null) continue;
      final startMin = ev.startMinutes.clamp(0, 1440);
      final endMin = ev.endMinutes.clamp(0, 1440);

      if (endMin >= startMin) {
        if (parent.days.contains(todayWeekday) && endMin > startMin) {
          busy.add(
            HomeBusyInterval(startMinutes: startMin, endMinutes: endMin),
          );
        }
      } else {
        // Overnight routine wrapping past midnight (e.g. 22:30 -> 06:30).
        if (parent.days.contains(todayWeekday) && startMin < 1440) {
          busy.add(
            HomeBusyInterval(startMinutes: startMin, endMinutes: 1440),
          );
        }
        if (parent.days.contains(yesterdayWeekday) && endMin > 0) {
          busy.add(
            HomeBusyInterval(startMinutes: 0, endMinutes: endMin),
          );
        }
      }
    }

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
      monthStartDay: safeStartDay,
      monthlyBudget: monthlyBudget,
      monthlySpent: spentThisCycle,
      isDayOne: isDayOneOverride ?? !hasAnyRecord,
      userName: userName,
      busyIntervalsToday: busy,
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
          monthStartDay == other.monthStartDay &&
          monthlyBudget == other.monthlyBudget &&
          monthlySpent == other.monthlySpent &&
          isOverBudgetOverride == other.isOverBudgetOverride &&
          isSpendAheadOfPaceOverride == other.isSpendAheadOfPaceOverride &&
          isDayOne == other.isDayOne &&
          userName == other.userName &&
          listEquals(busyIntervalsToday, other.busyIntervalsToday) &&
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
        monthStartDay,
        monthlyBudget,
        monthlySpent,
        isOverBudgetOverride,
        isSpendAheadOfPaceOverride,
        isDayOne,
        userName,
        Object.hashAll(busyIntervalsToday),
        Object.hashAll(remainingDailyHabitNames),
        completedDailyHabitCount,
        hasUnseenMonthReport,
        isPaydayToday,
        noJobYetAmount,
      );
}

void _addClippedDateTimeSpan(
  List<HomeBusyInterval> target,
  DateTime todayStart,
  DateTime tomorrowStart,
  DateTime evStart,
  DateTime evEnd,
) {
  if (!evEnd.isAfter(todayStart) || !evStart.isBefore(tomorrowStart)) {
    return;
  }
  final clippedStart = evStart.isBefore(todayStart) ? todayStart : evStart;
  final clippedEnd = evEnd.isAfter(tomorrowStart) ? tomorrowStart : evEnd;
  final startMin = clippedStart.difference(todayStart).inMinutes.clamp(0, 1440);
  final endDiffSeconds = clippedEnd.difference(todayStart).inSeconds;
  final endMin = ((endDiffSeconds + 59) ~/ 60).clamp(0, 1440);
  if (endMin > startMin) {
    target.add(HomeBusyInterval(startMinutes: startMin, endMinutes: endMin));
  }
}

DateTime _advanceRecurringEvent(DateTime current, String recurrence) {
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
      final day = math.min(current.day, maxDay);
      return DateTime(
        nextYear,
        nextMonth,
        day,
        current.hour,
        current.minute,
        current.second,
      );
    case 'yearly':
    case 'annual':
      final nextYear = current.year + 1;
      final maxDay = DateTime(nextYear, current.month + 1, 0).day;
      final day = math.min(current.day, maxDay);
      return DateTime(
        nextYear,
        current.month,
        day,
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
HomeHeadline composeHomeHeadline(HomeSignals s, DateTime now) {
  // 1. A payment slipped.
  final totalSlipped = s.totalSlippedCount;
  if (totalSlipped > 0) {
    final String line1;
    if (totalSlipped == 1) {
      line1 = s.slippedEmiCount == 1
          ? HomeHeadlineCopy.oneEmiSlippedLine1
          : HomeHeadlineCopy.onePaymentSlippedLine1;
    } else if (s.slippedPaymentCount == 0) {
      line1 = HomeHeadlineCopy.manyEmisSlippedLine1(totalSlipped);
    } else {
      line1 = HomeHeadlineCopy.manyPaymentsSlippedLine1(totalSlipped);
    }
    return (line1, HomeHeadlineCopy.paymentSlippedLine2);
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
    final windows = computeFreeTogetherWindows(
      now: now,
      busyIntervals: s.busyIntervalsToday,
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
    final windows = computeFreeTogetherWindows(
      now: now,
      busyIntervals: s.busyIntervalsToday,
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

/// Optional timezone offset override for deterministic multi-timezone tests.
final homeTimeZoneOffsetProvider = Provider<Duration?>((ref) => null);

/// Reads the current wall-clock [DateTime] from `package:clock`'s `clock.now()`.
final homeClockNowProvider = Provider<DateTime>((ref) {
  final offset = ref.watch(homeTimeZoneOffsetProvider);
  final raw = clock.now();
  if (offset != null) {
    return raw.toUtc().add(offset);
  }
  return raw.toLocal();
});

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
  final expenses =
      (ref.watch(activeHomeExpensesProvider).value ?? const <LocalExpense>[])
          .where((e) => !pendingExpenses.contains(e.id))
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
  final hasPartner = ref.watch(activeHomeHasPartnerProvider);

  final hasOtherRecords = subscriptions.isNotEmpty ||
      expenses.isNotEmpty ||
      habits.isNotEmpty ||
      checkins.isNotEmpty ||
      routineEvents.isNotEmpty ||
      listItems.isNotEmpty ||
      (monthlyBudget != null && monthlyBudget > 0);
  final isDayOneOnboarding = !hasOtherRecords &&
      !(incomes.isNotEmpty && hasPartner && calendarEvents.isNotEmpty);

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

  final useV3 = ref.watch(v3ShellProvider);
  final commitmentPayments = useV3
      ? (ref.watch(activeHomeCommitmentPaymentsProvider).value ??
              const <LocalCommitmentPayment>[])
          .where((p) => !pendingCommitments.contains(p.subscriptionId))
          .toList(growable: false)
      : const <LocalCommitmentPayment>[];
  final homeCreatorId = home?.createdBy;
  final CommitmentWhoPays? viewerCommitmentRole = useV3
      ? ((authUser?.id != null &&
              homeCreatorId != null &&
              homeCreatorId.isNotEmpty &&
              authUser!.id != homeCreatorId)
          ? CommitmentWhoPays.ancy
          : CommitmentWhoPays.you)
      : null;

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
    onlyMissedWhenPayableByViewer: useV3,
    homeCreatorId: homeCreatorId,
    expenses: expenses,
    habits: habits,
    habitCheckins: checkins,
    calendarEvents: calendarEvents,
    routines: routines,
    routineEvents: routineEvents,
    listItems: listItems,
    incomes: incomes,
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
