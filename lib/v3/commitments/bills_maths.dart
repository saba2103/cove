import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals, mapEquals;

import '../../core/utils/cove_currency_formatter.dart';
import '../../features/subscriptions/commitment_models.dart';
import '../../sync/db/app_database.dart';
import '../money/money_maths.dart';
import '../spends/spend_maths.dart';
import 'commitment_backfill.dart';
import 'commitment_data.dart';
import 'commitment_due_maths.dart';
import 'view_share.dart';

int _roundDivPaise(int numeratorPaise, int divisor) {
  if (divisor <= 1 || numeratorPaise == 0) return numeratorPaise;
  final absNum = numeratorPaise.abs();
  final rounded = ((absNum / divisor) + 0.5 + 1e-11).floor();
  return numeratorPaise < 0 ? -rounded : rounded;
}

/// Filter tabs on the Bills page (`486:16726` & `V3.4b` item 2).
enum BillsTabFilter {
  all('All'),
  monthlyBills('Monthly bills'),
  subscriptions('Subscriptions');

  final String label;
  const BillsTabFilter(this.label);
}

/// Counts displayed on the three Bills filter chips (`486:16736`:
/// `"All 22"`, `"Monthly bills 17"`, `"Subscriptions 5"`).
@immutable
class BillsTabCounts {
  /// Active recurring monthly bills + subscriptions (`22` in `486:16726`).
  final int all;

  /// Active monthly bills (`kind == 'bill'` with `cycleMonths < 12`; `17` in `486:16726`).
  final int monthlyBills;

  /// Active subscriptions (`kind == 'subscription'`; `5` in `486:16726`).
  final int subscriptions;

  /// Active annual bills/subscriptions tracked in `"Yearly, set aside monthly"` (`3` in `486:16726`).
  final int yearlyBills;

  const BillsTabCounts({
    required this.all,
    required this.monthlyBills,
    required this.subscriptions,
    this.yearlyBills = 0,
  });

  const BillsTabCounts.zero()
      : all = 0,
        monthlyBills = 0,
        subscriptions = 0,
        yearlyBills = 0;

  int countFor(BillsTabFilter tab) {
    switch (tab) {
      case BillsTabFilter.all:
        return all;
      case BillsTabFilter.monthlyBills:
        return monthlyBills;
      case BillsTabFilter.subscriptions:
        return subscriptions;
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BillsTabCounts &&
          all == other.all &&
          monthlyBills == other.monthlyBills &&
          subscriptions == other.subscriptions &&
          yearlyBills == other.yearlyBills;

  @override
  int get hashCode =>
      Object.hash(all, monthlyBills, subscriptions, yearlyBills);
}

// =============================================================================
// SUBSCRIPTION PRICE CHANGE & "STILL USING?" (`V3.4b` item 3)
// =============================================================================

/// Price-change metadata when a subscription's `amount` differs from its stored
/// `lastAmount` (`V3.4b` item 3 & `wave1.js:199, 205`).
@immutable
class SubscriptionPriceChange {
  final String subscriptionId;
  final double previousAmount;
  final double currentAmount;

  /// Signed delta `currentAmount - previousAmount`.
  final double deltaAmount;

  const SubscriptionPriceChange({
    required this.subscriptionId,
    required this.previousAmount,
    required this.currentAmount,
    required this.deltaAmount,
  });

  double get absDeltaAmount => deltaAmount.abs();
  bool get didIncrease => moneyAmountInPaise(deltaAmount) > 0;
  bool get didDecrease => moneyAmountInPaise(deltaAmount) < 0;

  /// Inline subtitle phrase (`"up ₹150 from ₹499"` / `"down ₹100 from ₹499"`).
  String formatInlineLabel({String currencySymbol = '₹'}) {
    final verb = didIncrease ? 'up' : 'down';
    return '$verb $currencySymbol${formatCoveAmount(absDeltaAmount)} '
        'from $currencySymbol${formatCoveAmount(previousAmount)}';
  }

  /// Detail-sheet value (`"Up ₹150 from ₹499"` / `"Down ₹100 from ₹499"`).
  String formatDetailLabel({String currencySymbol = '₹'}) {
    final verb = didIncrease ? 'Up' : 'Down';
    return '$verb $currencySymbol${formatCoveAmount(absDeltaAmount)} '
        'from $currencySymbol${formatCoveAmount(previousAmount)}';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SubscriptionPriceChange &&
          subscriptionId == other.subscriptionId &&
          areSameMoneyAmounts(previousAmount, other.previousAmount) &&
          areSameMoneyAmounts(currentAmount, other.currentAmount) &&
          areSameMoneyAmounts(deltaAmount, other.deltaAmount);

  @override
  int get hashCode => Object.hash(
        subscriptionId,
        moneyAmountInPaise(previousAmount),
        moneyAmountInPaise(currentAmount),
        moneyAmountInPaise(deltaAmount),
      );
}

/// Pure rule (`V3.4b` item 3): returns a [SubscriptionPriceChange] when
/// [subscription] is an active `'subscription'` whose `lastAmount` is set and
/// differs from `amount` in paise (`null` otherwise).
SubscriptionPriceChange? computeSubscriptionPriceChange(
  LocalSubscription subscription, {
  String? homeCreatorId,
}) {
  final kind = resolveEffectiveCommitmentKind(
    subscription,
    homeCreatorId: homeCreatorId,
  );
  if (kind != CommitmentKind.subscription) return null;
  final prev = subscription.lastAmount;
  if (prev == null || !prev.isFinite || prev <= 0) return null;
  final prevPaise = moneyAmountInPaise(prev);
  final curPaise = moneyAmountInPaise(subscription.amount);
  if (prevPaise == curPaise) return null;

  return SubscriptionPriceChange(
    subscriptionId: subscription.id,
    previousAmount: paiseToRupees(prevPaise),
    currentAmount: paiseToRupees(curPaise),
    deltaAmount: paiseToRupees(curPaise - prevPaise),
  );
}

/// Single `"Still using <Name>?"` subscription check card (`486:16752`,
/// `V3.4b` item 3: every 3 months from `lastCheckedAt`, at most one card at a time).
@immutable
class SubscriptionStillUsingNudge {
  final LocalSubscription subscription;
  final double amount;
  final bool isYearly;
  final DateTime lastCheckedAt;
  final DateTime dueForCheckOn;

  const SubscriptionStillUsingNudge({
    required this.subscription,
    required this.amount,
    required this.isYearly,
    required this.lastCheckedAt,
    required this.dueForCheckOn,
  });

  String get titleLabel => 'Still using ${subscription.name}?';

  String get lastCheckedMonthName => fullSpendMonthName(lastCheckedAt.month);

  /// Frame `486:16754`: `"₹2,999 a month. Last checked in July. One tap, every three months."`
  String formatBodyLabel({String currencySymbol = '₹'}) {
    final cadence = isYearly ? 'a year' : 'a month';
    return '$currencySymbol${formatCoveAmount(amount)} $cadence. '
        'Last checked in $lastCheckedMonthName. One tap, every three months.';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SubscriptionStillUsingNudge &&
          subscription.id == other.subscription.id &&
          areSameMoneyAmounts(amount, other.amount) &&
          isYearly == other.isYearly &&
          lastCheckedAt == other.lastCheckedAt &&
          dueForCheckOn == other.dueForCheckOn;

  @override
  int get hashCode => Object.hash(
        subscription.id,
        moneyAmountInPaise(amount),
        isYearly,
        lastCheckedAt,
        dueForCheckOn,
      );
}

/// Computes the calendar date `3` months after [anchorDate], clamping days
/// `29..31` to the target month's real end day (`Nov 30 + 3 months -> Feb 28/29`).
DateTime computeNextStillUsingCheckDate(DateTime anchorDate) {
  final startMonth = formatCommitmentMonthKey(anchorDate);
  final targetMonth = addCommitmentMonths(startMonth, 3);
  return resolveCommitmentDueDate(
    month: targetMonth,
    dueDay: anchorDate.day.clamp(1, 31),
  );
}

/// Pure rule (`V3.4b` item 3): selects **at most one** active subscription
/// whose `"Still using?"` check is due (`today >= lastCheckedAt + 3 months`).
///
/// - Suppressed (`null`) when [hasHigherPriorityNudge] is `true` (such as an
///   active missed-payment card, per `04-states-and-reminders.md` one-nudge rule).
/// - When multiple subscriptions are due, picks the oldest `lastCheckedAt`
///   first, tie-breaking by highest monthly-equivalent amount descending, then `id`.
SubscriptionStillUsingNudge? computeStillUsingSubscriptionNudge({
  required Iterable<LocalSubscription> subscriptions,
  required DateTime now,
  Duration? timeZoneOffset,
  bool hasHigherPriorityNudge = false,
  String? homeCreatorId,
}) {
  if (hasHigherPriorityNudge) return null;

  final today = resolveCommitmentToday(now, timeZoneOffset: timeZoneOffset);
  final candidates = <({
    SubscriptionStillUsingNudge nudge,
    int monthlyEquivalentPaise,
  })>[];

  for (final sub in subscriptions) {
    if (!sub.isActive ||
        sub.closedAt != null ||
        CommitmentClosedHow.tryFromWire(sub.closedHow) != null) {
      continue;
    }
    final kind = resolveEffectiveCommitmentKind(
      sub,
      homeCreatorId: homeCreatorId,
    );
    if (kind != CommitmentKind.subscription) continue;

    final rawAnchor = sub.lastCheckedAt ?? sub.createdAt;
    final zonedAnchor = alignCommitmentDateZone(
      rawAnchor,
      now: now,
      timeZoneOffset: timeZoneOffset,
    );
    final anchorDay = DateTime(
      zonedAnchor.year,
      zonedAnchor.month,
      zonedAnchor.day,
    );
    final checkDueDate = computeNextStillUsingCheckDate(anchorDay);
    if (today.isBefore(checkDueDate)) continue;

    final cycleMonths = getBillingCycleMonths(sub.billingCycle);
    final amtPaise = moneyAmountInPaise(sub.amount);
    final monthlyEqPaise = _roundDivPaise(amtPaise, cycleMonths);

    candidates.add((
      nudge: SubscriptionStillUsingNudge(
        subscription: sub,
        amount: paiseToRupees(amtPaise),
        isYearly: cycleMonths == 12,
        lastCheckedAt: anchorDay,
        dueForCheckOn: checkDueDate,
      ),
      monthlyEquivalentPaise: monthlyEqPaise,
    ));
  }

  if (candidates.isEmpty) return null;

  candidates.sort((a, b) {
    final dateCmp = a.nudge.lastCheckedAt.compareTo(b.nudge.lastCheckedAt);
    if (dateCmp != 0) return dateCmp;
    final amtCmp =
        b.monthlyEquivalentPaise.compareTo(a.monthlyEquivalentPaise);
    if (amtCmp != 0) return amtCmp;
    return a.nudge.subscription.id.compareTo(b.nudge.subscription.id);
  });

  return candidates.first.nudge;
}

// =============================================================================
// YEARLY BILLS SET ASIDE (`486:16794`, `V3.4b` item 2)
// =============================================================================

/// Single annual bill or annual subscription row inside `"Yearly, set aside monthly"`
/// (`486:16801`, `V3.4b` item 2).
@immutable
class YearlyBillSetAsideItem {
  final LocalSubscription subscription;
  final CommitmentKind kind;

  /// Full yearly renewal amount (`₹18,000`).
  final double yearlyAmount;

  /// Monthly set-aside (`yearlyAmount / 12`, rounded half-up to paise; `₹1,500`).
  final double monthlySetAside;

  /// Renewal month (`1..12`, e.g. `3` for March).
  final int readyByMonth;

  /// 3-letter renewal month (`'Mar'`).
  final String readyByShortMonth;

  /// Canonical `'YYYY-MM'` of the next renewal (`'2027-03'`).
  final String nextRenewalMonth;

  /// Months elapsed in the current 12-month set-aside cycle (`0..12`).
  final int monthsElapsed;

  /// Months still remaining until [nextRenewalMonth] (`0..12`).
  final int monthsRemaining;

  /// Amount set aside across [monthsElapsed] (`<= yearlyAmount`).
  final double setAsideSoFar;

  /// Progress fraction in `[0.0 .. 1.0]` (`setAsideSoFar / yearlyAmount`).
  final double progress;

  const YearlyBillSetAsideItem({
    required this.subscription,
    required this.kind,
    required this.yearlyAmount,
    required this.monthlySetAside,
    required this.readyByMonth,
    required this.readyByShortMonth,
    required this.nextRenewalMonth,
    required this.monthsElapsed,
    required this.monthsRemaining,
    required this.setAsideSoFar,
    required this.progress,
  });

  /// `"Ready by Mar"` (`486:16805`).
  String get readyByLabel => 'Ready by $readyByShortMonth';

  /// `"₹1,500 a month"` (`486:16804`).
  String formatMonthlyLabel({String currencySymbol = '₹'}) =>
      '$currencySymbol${formatCoveAmount(monthlySetAside)} a month';

  /// `true` when `progress >= 0.7` (`wave1.js:188` & `486:16805` green highlight).
  bool get isNearlyReady => progress >= 0.7 - 1e-9;

  /// `true` when due in the current month (`monthsRemaining == 0`).
  bool get isDueThisMonth => monthsRemaining == 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is YearlyBillSetAsideItem &&
          subscription.id == other.subscription.id &&
          kind == other.kind &&
          areSameMoneyAmounts(yearlyAmount, other.yearlyAmount) &&
          areSameMoneyAmounts(monthlySetAside, other.monthlySetAside) &&
          readyByMonth == other.readyByMonth &&
          nextRenewalMonth == other.nextRenewalMonth &&
          monthsElapsed == other.monthsElapsed &&
          monthsRemaining == other.monthsRemaining &&
          areSameMoneyAmounts(setAsideSoFar, other.setAsideSoFar) &&
          (progress - other.progress).abs() < 1e-9;

  @override
  int get hashCode => Object.hash(
        subscription.id,
        kind,
        moneyAmountInPaise(yearlyAmount),
        moneyAmountInPaise(monthlySetAside),
        readyByMonth,
        nextRenewalMonth,
        monthsElapsed,
        monthsRemaining,
        moneyAmountInPaise(setAsideSoFar),
      );
}

/// Section model for `"Yearly, set aside monthly"` (`486:16794`, `V3.4b` item 2).
@immutable
class YearlyBillsSetAsideSummary {
  /// Total monthly set-aside across all [items] (`₹4,250` in `486:16797`).
  final double totalMonthlySetAside;

  final List<YearlyBillSetAsideItem> items;

  YearlyBillsSetAsideSummary({
    required this.totalMonthlySetAside,
    required List<YearlyBillSetAsideItem> items,
  }) : items = List<YearlyBillSetAsideItem>.unmodifiable(items);

  const YearlyBillsSetAsideSummary.empty()
      : totalMonthlySetAside = 0.0,
        items = const <YearlyBillSetAsideItem>[];

  bool get hasItems => items.isNotEmpty;

  /// `"₹4,250 a month"` (`486:16797`).
  String formatTotalMonthlyLabel({String currencySymbol = '₹'}) =>
      '$currencySymbol${formatCoveAmount(totalMonthlySetAside)} a month';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is YearlyBillsSetAsideSummary &&
          areSameMoneyAmounts(
            totalMonthlySetAside,
            other.totalMonthlySetAside,
          ) &&
          listEquals(items, other.items);

  @override
  int get hashCode => Object.hash(
        moneyAmountInPaise(totalMonthlySetAside),
        Object.hashAll(items),
      );
}

/// Pure calculation of `"Yearly, set aside monthly"` (`V3.4b` item 2) for
/// `'YYYY-MM'` [month].
YearlyBillsSetAsideSummary computeYearlyBillsSetAside({
  required Iterable<LocalSubscription> subscriptions,
  required String month,
  DateTime? now,
  Duration? timeZoneOffset,
  bool includeYearlySubscriptions = true,
  String? homeCreatorId,
  V3CommitmentShare? share,
}) {
  parseCommitmentMonthKey(month);
  final items = <YearlyBillSetAsideItem>[];
  var sumMonthlyPaise = 0;

  for (final sub in subscriptions) {
    if (!sub.isActive ||
        sub.closedAt != null ||
        CommitmentClosedHow.tryFromWire(sub.closedHow) != null) {
      continue;
    }
    final kind = resolveEffectiveCommitmentKind(
      sub,
      homeCreatorId: homeCreatorId,
    );
    if (kind == null ||
        (kind != CommitmentKind.bill && kind != CommitmentKind.subscription)) {
      continue;
    }
    if (!includeYearlySubscriptions && kind == CommitmentKind.subscription) {
      continue;
    }
    final cycleMonths = getBillingCycleMonths(sub.billingCycle);
    if (cycleMonths != 12) continue;

    final zonedNext = now != null
        ? alignCommitmentDateZone(
            sub.nextBillingDate,
            now: now,
            timeZoneOffset: timeZoneOffset,
          )
        : sub.nextBillingDate.toLocal();
    final zonedCreated = now != null
        ? alignCommitmentDateZone(
            sub.createdAt,
            now: now,
            timeZoneOffset: timeZoneOffset,
          )
        : sub.createdAt.toLocal();

    final readyMonth = zonedNext.month.clamp(1, 12);
    final shortMonth = shortSpendMonthName(readyMonth);

    // Find the upcoming renewal month key `>= month` whose calendar month is `readyMonth`.
    final parsedViewed = parseCommitmentMonthKey(month);
    var renewalYear = parsedViewed.year;
    if (readyMonth < parsedViewed.month) {
      renewalYear += 1;
    } else if (readyMonth == parsedViewed.month) {
      final rawNextMonth = formatCommitmentMonthKey(zonedNext);
      if (rawNextMonth.compareTo(month) > 0) {
        renewalYear = zonedNext.year;
      }
    }
    final nextRenewalMonthKey =
        '${renewalYear.toString().padLeft(4, '0')}-'
        '${readyMonth.toString().padLeft(2, '0')}';

    final monthsUntil = commitmentMonthDifference(
      month,
      nextRenewalMonthKey,
    ).clamp(0, 12);

    int nominalElapsed;
    if (monthsUntil == 0) {
      nominalElapsed = 12;
    } else if (monthsUntil >= 12) {
      nominalElapsed = 1;
    } else {
      nominalElapsed = (12 - monthsUntil).clamp(0, 12);
    }

    final createdMonthKey = formatCommitmentMonthKey(zonedCreated);
    final monthsSinceCreated =
        (commitmentMonthDifference(createdMonthKey, month) + 1).clamp(0, 12);
    final elapsed = math.min(nominalElapsed, monthsSinceCreated);

    final viewPart = share?.call(sub, sub.amount);
    if (viewPart != null && !viewPart.shows) continue;
    final yearlyPaise = moneyAmountInPaise(viewPart?.amount ?? sub.amount);
    final monthlyPaise = _roundDivPaise(yearlyPaise, 12);
    final setAsidePaise = elapsed >= 12
        ? yearlyPaise
        : math.min(yearlyPaise, elapsed * monthlyPaise);
    final progress = yearlyPaise > 0
        ? (setAsidePaise / yearlyPaise).clamp(0.0, 1.0)
        : 0.0;

    sumMonthlyPaise += monthlyPaise;
    items.add(
      YearlyBillSetAsideItem(
        subscription: sub,
        kind: kind,
        yearlyAmount: paiseToRupees(yearlyPaise),
        monthlySetAside: paiseToRupees(monthlyPaise),
        readyByMonth: readyMonth,
        readyByShortMonth: shortMonth,
        nextRenewalMonth: nextRenewalMonthKey,
        monthsElapsed: elapsed,
        monthsRemaining: monthsUntil,
        setAsideSoFar: paiseToRupees(setAsidePaise),
        progress: progress,
      ),
    );
  }

  items.sort((a, b) {
    final remCmp = a.monthsRemaining.compareTo(b.monthsRemaining);
    if (remCmp != 0) return remCmp;
    final amtCmp = moneyAmountInPaise(b.yearlyAmount)
        .compareTo(moneyAmountInPaise(a.yearlyAmount));
    if (amtCmp != 0) return amtCmp;
    return a.subscription.id.compareTo(b.subscription.id);
  });

  return YearlyBillsSetAsideSummary(
    totalMonthlySetAside: paiseToRupees(sumMonthlyPaise),
    items: items,
  );
}

// =============================================================================
// BILLS MONTH ITEMS, DAY-DOT CALENDAR & OVERVIEW (`486:16726`, `V3.4b` item 2)
// =============================================================================

/// Resolved single bill or subscription row scheduled in a `'YYYY-MM'` month.
@immutable
class BillMonthItem {
  final LocalSubscription subscription;
  final CommitmentKind kind;
  final CommitmentMarkedHow markedHow;
  final CommitmentWhoPays whoPays;
  final CommitmentMonthResolution resolution;
  final DateTime dueDate;
  final int dueDayOfMonth;

  /// Effective rupee amount (`paidAmount` when paid, else `scheduledAmount`).
  final double amount;

  /// Optional price-change tag (`"up ₹150 from ₹499"`).
  final SubscriptionPriceChange? priceChange;

  /// The whole bill when [amount] is one person's part of a joint one
  /// (`V3.15d`: "Home · Half of ₹9,000"); null otherwise.
  final double? fullAmount;

  const BillMonthItem({
    required this.subscription,
    required this.kind,
    required this.markedHow,
    required this.whoPays,
    required this.resolution,
    required this.dueDate,
    required this.dueDayOfMonth,
    required this.amount,
    this.priceChange,
    this.fullAmount,
  });

  /// Whether this month's cycle is settled (`paid`, or `'auto'` on/past due day
  /// so auto items never falsely count as unpaid/missed before open-mark lands).
  bool get isPaid => resolution.isPaid || resolution.isAutoDue;

  bool get isMissed => resolution.isMissed;
  bool get isSkipped => resolution.isSkipped;
  bool get isUnpaid => !isPaid && !resolution.isSkipped;

  /// A joint row in a person's view says its part (`V3.15d`, change log 16):
  /// "Half of ₹9,000", or "60% of ₹9,000" for a legacy custom split. Null
  /// when the row is the whole bill.
  // NO-FRAME: the joint and legacy-split row lines in a person's view.
  String? get viewPartLabel {
    final full = fullAmount;
    if (full == null) return null;
    final fullPaise = moneyAmountInPaise(full);
    if (fullPaise <= 0) return null;
    final partPaise = moneyAmountInPaise(amount);
    final isHalf = (partPaise * 2 - fullPaise).abs() <= 1;
    final part = isHalf ? 'Half' : '${(partPaise * 100 / fullPaise).round()}%';
    return '$part of ₹${formatCoveAmount(full)}';
  }

  String get categoryLabel {
    final raw = subscription.category?.trim();
    if (raw != null && raw.isNotEmpty) return raw;
    return kind == CommitmentKind.subscription ? 'Subscription' : 'Home';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BillMonthItem &&
          subscription.id == other.subscription.id &&
          kind == other.kind &&
          markedHow == other.markedHow &&
          whoPays == other.whoPays &&
          resolution == other.resolution &&
          dueDate == other.dueDate &&
          dueDayOfMonth == other.dueDayOfMonth &&
          areSameMoneyAmounts(amount, other.amount) &&
          priceChange == other.priceChange &&
          fullAmount == other.fullAmount;

  @override
  int get hashCode => Object.hash(
        subscription.id,
        kind,
        markedHow,
        whoPays,
        resolution,
        dueDate,
        dueDayOfMonth,
        moneyAmountInPaise(amount),
        priceChange,
      );
}

/// Visual state of a single day cell in the Bills day-dot calendar (`486:16751`).
enum BillsCalendarDayState {
  /// One or more bills fell on this day and all of them are paid (filled dot).
  paid,

  /// Soonest unpaid bill day in the month (`22` in `486:16751`, burnt outline/fill).
  nextDue,

  /// Later unpaid bill day in the month after [nextDue].
  upcomingDue,

  /// Past-due unpaid `'manual'` bill day (`missed`).
  missedDue,

  /// Today (`isToday == true`) with no bill scheduled on this day.
  todayEmpty,

  /// Day with no bill scheduled (`!isToday`).
  empty,
}

/// One calendar day (`1..daysInMonth`) in [BillsCalendarData] (`V3.4b` item 2).
@immutable
class BillsCalendarDay {
  final int day;
  final DateTime date;

  /// `0..6` where `0 == Monday` and `6 == Sunday` (`M T W T F S S`).
  final int weekdayIndex;

  final bool isToday;
  final bool isPastOrToday;
  final bool isNextDueDay;
  final BillsCalendarDayState state;
  final List<BillMonthItem> bills;

  BillsCalendarDay({
    required this.day,
    required this.date,
    required this.weekdayIndex,
    required this.isToday,
    required this.isPastOrToday,
    required this.isNextDueDay,
    required this.state,
    required List<BillMonthItem> bills,
  }) : bills = List<BillMonthItem>.unmodifiable(bills);

  bool get hasBills => bills.isNotEmpty;
  bool get isPaidDay => state == BillsCalendarDayState.paid;
  bool get isDueDay =>
      state == BillsCalendarDayState.nextDue ||
      state == BillsCalendarDayState.upcomingDue ||
      state == BillsCalendarDayState.missedDue;
  bool get isEmptyDay => !hasBills;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BillsCalendarDay &&
          day == other.day &&
          date == other.date &&
          weekdayIndex == other.weekdayIndex &&
          isToday == other.isToday &&
          isPastOrToday == other.isPastOrToday &&
          isNextDueDay == other.isNextDueDay &&
          state == other.state &&
          listEquals(bills, other.bills);

  @override
  int get hashCode => Object.hash(
        day,
        date,
        weekdayIndex,
        isToday,
        isPastOrToday,
        isNextDueDay,
        state,
        Object.hashAll(bills),
      );
}

/// Complete day-dot calendar data for `'YYYY-MM'` [month] (`486:16751` &
/// `V3.4b` item 2: paid days, today, the due day, empty days across 28/29/30/31-day months).
@immutable
class BillsCalendarData {
  final String month;
  final int year;
  final int monthNumber;
  final int daysInMonth;

  /// Leading empty cells (`0..6`) before day `1` in Monday-first `M T W T F S S` order.
  final int leadingEmptySlots;

  /// Total 7-day grid rows (`4..6`).
  final int rowCount;

  /// `1..daysInMonth` when [month] is the current calendar month, else `null`.
  final int? todayDay;

  /// Day-of-month (`1..daysInMonth`) of the soonest unpaid bill, else `null`.
  final int? nextDueDay;

  final List<BillsCalendarDay> days;
  final int paidBillCount;
  final int unpaidBillCount;
  final int totalBillCount;

  BillsCalendarData({
    required this.month,
    required this.year,
    required this.monthNumber,
    required this.daysInMonth,
    required this.leadingEmptySlots,
    required this.rowCount,
    required this.todayDay,
    required this.nextDueDay,
    required List<BillsCalendarDay> days,
    required this.paidBillCount,
    required this.unpaidBillCount,
    required this.totalBillCount,
  }) : days = List<BillsCalendarDay>.unmodifiable(days);

  /// Paid days (`[2, 4, 5, 6, 7, 9, 10, 11, 12, 13, 14, 16, 19, 20]` in `486:16751`).
  List<int> get paidDayNumbers =>
      days.where((d) => d.isPaidDay).map((d) => d.day).toList(growable: false);

  /// Unpaid due days (`[22]` in `486:16751`).
  List<int> get dueDayNumbers =>
      days.where((d) => d.isDueDay).map((d) => d.day).toList(growable: false);

  /// Days with no bill (`empty` or `todayEmpty`).
  List<int> get emptyDayNumbers =>
      days.where((d) => d.isEmptyDay).map((d) => d.day).toList(growable: false);

  /// `"21 of 22 paid"` (`486:16751`).
  String get paidSummaryLabel => '$paidBillCount of $totalBillCount paid';

  /// `"1 of 22 to go"` (`486:16748`).
  String get toGoSummaryLabel => '$unpaidBillCount of $totalBillCount to go';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BillsCalendarData &&
          month == other.month &&
          daysInMonth == other.daysInMonth &&
          leadingEmptySlots == other.leadingEmptySlots &&
          rowCount == other.rowCount &&
          todayDay == other.todayDay &&
          nextDueDay == other.nextDueDay &&
          paidBillCount == other.paidBillCount &&
          unpaidBillCount == other.unpaidBillCount &&
          totalBillCount == other.totalBillCount &&
          listEquals(days, other.days);

  @override
  int get hashCode => Object.hash(
        month,
        daysInMonth,
        leadingEmptySlots,
        rowCount,
        todayDay,
        nextDueDay,
        paidBillCount,
        unpaidBillCount,
        totalBillCount,
        Object.hashAll(days),
      );
}

/// Computes [BillsCalendarData] for `'YYYY-MM'` [month] as of [today].
BillsCalendarData computeBillsCalendarData({
  required String month,
  required DateTime today,
  required Iterable<BillMonthItem> items,
}) {
  final parsed = parseCommitmentMonthKey(month);
  final dim = daysInCommitmentCalendarMonth(parsed.year, parsed.month);
  final firstOfMonth = DateTime(parsed.year, parsed.month, 1);
  final leading = (firstOfMonth.weekday - 1).clamp(0, 6);
  final rows = (leading + dim + 6) ~/ 7;

  final todayMonth = formatCommitmentMonthKey(today);
  final isCurrentMonth = month == todayMonth;
  final isPastMonth = month.compareTo(todayMonth) < 0;
  final todayDay = isCurrentMonth ? today.day.clamp(1, dim) : null;

  final byDay = <int, List<BillMonthItem>>{};
  var paidBills = 0;
  var unpaidBills = 0;
  int? nextDueDay;

  for (final item in items) {
    final d = item.dueDayOfMonth.clamp(1, dim);
    (byDay[d] ??= <BillMonthItem>[]).add(item);
    if (item.isPaid) {
      paidBills += 1;
    } else if (item.isUnpaid) {
      unpaidBills += 1;
      if (nextDueDay == null || d < nextDueDay) {
        nextDueDay = d;
      }
    }
  }

  final calendarDays = <BillsCalendarDay>[];
  for (var day = 1; day <= dim; day++) {
    final date = DateTime(parsed.year, parsed.month, day);
    final dayBills = byDay[day] ?? const <BillMonthItem>[];
    final isToday = todayDay == day;
    final isPastOrToday =
        isPastMonth || (isCurrentMonth && day <= today.day);
    final isNext = nextDueDay == day;

    final BillsCalendarDayState state;
    if (dayBills.isNotEmpty) {
      final hasUnpaid = dayBills.any((b) => b.isUnpaid);
      final hasMissed = dayBills.any((b) => b.isMissed);
      if (!hasUnpaid) {
        state = BillsCalendarDayState.paid;
      } else if (hasMissed) {
        state = BillsCalendarDayState.missedDue;
      } else if (isNext) {
        state = BillsCalendarDayState.nextDue;
      } else {
        state = BillsCalendarDayState.upcomingDue;
      }
    } else if (isToday) {
      state = BillsCalendarDayState.todayEmpty;
    } else {
      state = BillsCalendarDayState.empty;
    }

    calendarDays.add(
      BillsCalendarDay(
        day: day,
        date: date,
        weekdayIndex: (date.weekday - 1).clamp(0, 6),
        isToday: isToday,
        isPastOrToday: isPastOrToday,
        isNextDueDay: isNext,
        state: state,
        bills: dayBills,
      ),
    );
  }

  return BillsCalendarData(
    month: month,
    year: parsed.year,
    monthNumber: parsed.month,
    daysInMonth: dim,
    leadingEmptySlots: leading,
    rowCount: rows,
    todayDay: todayDay,
    nextDueDay: nextDueDay,
    days: calendarDays,
    paidBillCount: paidBills,
    unpaidBillCount: unpaidBills,
    totalBillCount: paidBills + unpaidBills,
  );
}

/// Dated group inside `"Still to go"` or `"Paid in <Month>"` (`486:16759`, `486:16767`).
@immutable
class BillDateGroup {
  final DateTime date;
  final int dayOfMonth;
  final bool isPaidGroup;
  final int daysFromToday;
  final double dayTotal;
  final List<BillMonthItem> items;

  BillDateGroup({
    required this.date,
    required this.dayOfMonth,
    required this.isPaidGroup,
    required this.daysFromToday,
    required this.dayTotal,
    required List<BillMonthItem> items,
  }) : items = List<BillMonthItem>.unmodifiable(items);

  /// Date prefix (`'22 OCT'`, `'20 OCT'`).
  String get dateCapsPrefix =>
      '$dayOfMonth ${shortSpendMonthName(date.month).toUpperCase()}';

  /// Trailing status word (`'PAID'`, `'MISSED'`, `'TODAY'`, `'TOMORROW'`, or
  /// `null`). A by-you bill past its day and not marked paid reads
  /// `'20 OCT · MISSED'` (`V3.12k`, prototype `wave1.js` day label).
  String? get statusCapsSuffix {
    if (isPaidGroup) return 'PAID';
    if (items.any((i) => i.isMissed)) return 'MISSED';
    if (daysFromToday == 0) return 'TODAY';
    if (daysFromToday == 1) return 'TOMORROW';
    return null;
  }

  /// Combined header (`'22 OCT · TOMORROW'`, `'20 OCT · PAID'`, `'25 OCT'`).
  String get headerLabel {
    final suffix = statusCapsSuffix;
    return suffix == null ? dateCapsPrefix : '$dateCapsPrefix · $suffix';
  }

  /// Show group sum on the right when `> 1` bill shares the same day (`486:16772`).
  bool get showDayTotal => items.length > 1;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BillDateGroup &&
          date == other.date &&
          dayOfMonth == other.dayOfMonth &&
          isPaidGroup == other.isPaidGroup &&
          daysFromToday == other.daysFromToday &&
          areSameMoneyAmounts(dayTotal, other.dayTotal) &&
          listEquals(items, other.items);

  @override
  int get hashCode => Object.hash(
        date,
        dayOfMonth,
        isPaidGroup,
        daysFromToday,
        moneyAmountInPaise(dayTotal),
        Object.hashAll(items),
      );
}

/// Complete monthly Bills calculation (`486:16726`, `V3.4b` items 2, 3 & 7).
@immutable
class BillsOverviewSummary {
  final String month;
  final String monthName;
  final String monthShort;
  final BillsTabFilter tab;

  /// Monthly run-rate across all active bills + subscriptions, counting yearly
  /// ones as `amount / 12` (`₹1,45,907` in `486:16735`, `03-rules-and-maths.md` line 51).
  final double billsPerMonth;

  /// Unpaid bills/subscriptions with a due date in [month] (`₹3,600` in `486:16749`).
  final double leftThisMonth;

  /// Amount paid so far in [month] (`₹1,42,307` in `486:16770`).
  final double paidSoFarThisMonth;

  /// Total scheduled/settled in [month] (`leftThisMonth + paidSoFarThisMonth`).
  final double totalThisMonth;

  final int toGoCount;
  final int paidCount;
  final int scheduledCount;

  /// Soonest unpaid bill in [month] (`Car insurance`, due `22 Oct`).
  final BillMonthItem? nextBill;

  /// Next upcoming bill date in a later month when all bills in [month] are paid (`2 Nov`).
  final DateTime? nextUpcomingDueDate;

  /// `"Car insurance, tomorrow"` / `"Car insurance, today"` / `"Car insurance, 25 Oct"` / `"All paid"`.
  final String nextBillLabel;

  /// `"Car insurance tomorrow, then October is done."` / `"Last one is ..."` / `"October is done."`
  final String heroSubline;

  final BillsCalendarData calendar;
  final BillsTabCounts tabCounts;
  final SubscriptionStillUsingNudge? stillUsingNudge;
  final Map<String, SubscriptionPriceChange> priceChanges;
  final List<BillDateGroup> stillToGoGroups;
  final List<BillDateGroup> paidGroups;
  final YearlyBillsSetAsideSummary yearlySetAside;

  /// The months skipped in [month] (`V3.16a`, change 21): "Skipped in
  /// October". Not in Left, paid or to go; earliest due first.
  final List<BillMonthItem> skippedItems;

  /// Sum of [skippedItems] (the section's right-hand figure).
  final double skippedTotal;

  BillsOverviewSummary({
    required this.month,
    required this.monthName,
    required this.monthShort,
    required this.tab,
    required this.billsPerMonth,
    required this.leftThisMonth,
    required this.paidSoFarThisMonth,
    required this.totalThisMonth,
    required this.toGoCount,
    required this.paidCount,
    required this.scheduledCount,
    required this.nextBill,
    required this.nextUpcomingDueDate,
    required this.nextBillLabel,
    required this.heroSubline,
    required this.calendar,
    required this.tabCounts,
    required this.stillUsingNudge,
    required Map<String, SubscriptionPriceChange> priceChanges,
    required List<BillDateGroup> stillToGoGroups,
    required List<BillDateGroup> paidGroups,
    required this.yearlySetAside,
    List<BillMonthItem> skippedItems = const <BillMonthItem>[],
    this.skippedTotal = 0.0,
  })  : skippedItems = List<BillMonthItem>.unmodifiable(skippedItems),
        priceChanges =
            Map<String, SubscriptionPriceChange>.unmodifiable(priceChanges),
        stillToGoGroups =
            List<BillDateGroup>.unmodifiable(stillToGoGroups),
        paidGroups = List<BillDateGroup>.unmodifiable(paidGroups);

  bool get hasAnyBills =>
      tabCounts.all > 0 || yearlySetAside.hasItems || scheduledCount > 0;

  bool get isAllPaidThisMonth =>
      scheduledCount > 0 && toGoCount == 0 && moneyAmountInPaise(leftThisMonth) == 0;

  /// `"1 of 22 to go"` (`486:16748`).
  String get toGoLabel => '$toGoCount of $scheduledCount to go';

  /// `"21 of 22 paid"` (`486:16751`).
  String get paidLabel => '$paidCount of $scheduledCount paid';

  /// `"₹1,45,907 a month"` (`486:16735`).
  String formatBillsPerMonthLabel({String currencySymbol = '₹'}) =>
      '$currencySymbol${formatCoveAmount(billsPerMonth)} a month';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BillsOverviewSummary &&
          month == other.month &&
          tab == other.tab &&
          areSameMoneyAmounts(billsPerMonth, other.billsPerMonth) &&
          areSameMoneyAmounts(leftThisMonth, other.leftThisMonth) &&
          areSameMoneyAmounts(paidSoFarThisMonth, other.paidSoFarThisMonth) &&
          areSameMoneyAmounts(totalThisMonth, other.totalThisMonth) &&
          toGoCount == other.toGoCount &&
          paidCount == other.paidCount &&
          scheduledCount == other.scheduledCount &&
          nextBill == other.nextBill &&
          nextUpcomingDueDate == other.nextUpcomingDueDate &&
          nextBillLabel == other.nextBillLabel &&
          heroSubline == other.heroSubline &&
          calendar == other.calendar &&
          tabCounts == other.tabCounts &&
          stillUsingNudge == other.stillUsingNudge &&
          mapEquals(priceChanges, other.priceChanges) &&
          listEquals(stillToGoGroups, other.stillToGoGroups) &&
          listEquals(paidGroups, other.paidGroups) &&
          listEquals(skippedItems, other.skippedItems) &&
          yearlySetAside == other.yearlySetAside;

  @override
  int get hashCode => Object.hash(
        month,
        tab,
        moneyAmountInPaise(billsPerMonth),
        moneyAmountInPaise(leftThisMonth),
        moneyAmountInPaise(paidSoFarThisMonth),
        moneyAmountInPaise(totalThisMonth),
        toGoCount,
        paidCount,
        scheduledCount,
        nextBill,
        nextUpcomingDueDate,
        nextBillLabel,
        heroSubline,
        calendar,
        tabCounts,
        stillUsingNudge,
        yearlySetAside,
      );
}

/// Pure calculation of [BillsOverviewSummary] for `'YYYY-MM'` [month] as of [now]
/// (`V3.4b` items 2 & 3).
BillsOverviewSummary computeBillsOverview({
  required Iterable<LocalSubscription> subscriptions,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  required String month,
  required DateTime now,
  BillsTabFilter tab = BillsTabFilter.all,
  Duration? timeZoneOffset,
  bool hasHigherPriorityNudge = false,
  String? homeCreatorId,
  V3CommitmentShare? share,
}) {
  final parsed = parseCommitmentMonthKey(month);
  final monthName = fullSpendMonthName(parsed.month);
  final monthShort = shortSpendMonthName(parsed.month);
  final today = resolveCommitmentToday(now, timeZoneOffset: timeZoneOffset);
  // A person's view (`V3.15d`): only the bills that person pays or shares.
  final subList = share == null
      ? (subscriptions is List<LocalSubscription>
          ? subscriptions
          : subscriptions.toList(growable: false))
      : subscriptions
          .where((s) => share(s, s.amount).shows)
          .toList(growable: false);
  final payList = payments is List<LocalCommitmentPayment>
      ? payments
      : payments.toList(growable: false);

  var billsPerMonthPaise = 0;
  var monthlyBillCount = 0;
  var subscriptionCount = 0;
  var yearlyBillCount = 0;

  final priceChanges = <String, SubscriptionPriceChange>{};
  final filteredScheduledItems = <BillMonthItem>[];
  final skippedItems = <BillMonthItem>[];
  DateTime? earliestFutureDueDate;

  for (final sub in subList) {
    if (!sub.isActive ||
        sub.closedAt != null ||
        CommitmentClosedHow.tryFromWire(sub.closedHow) != null) {
      continue;
    }
    final kind = resolveEffectiveCommitmentKind(
      sub,
      homeCreatorId: homeCreatorId,
    );
    if (kind == null ||
        (kind != CommitmentKind.bill && kind != CommitmentKind.subscription)) {
      // Loans and savings commitments never appear on Bills.
      continue;
    }

    final cycleMonths = getBillingCycleMonths(sub.billingCycle);
    final subPaise =
        moneyAmountInPaise(share?.call(sub, sub.amount).amount ?? sub.amount);
    billsPerMonthPaise += _roundDivPaise(subPaise, cycleMonths);

    if (kind == CommitmentKind.subscription) {
      subscriptionCount += 1;
      final pc = computeSubscriptionPriceChange(
        sub,
        homeCreatorId: homeCreatorId,
      );
      if (pc != null) {
        priceChanges[sub.id] = pc;
      }
      if (cycleMonths == 12) {
        yearlyBillCount += 1;
      }
    } else {
      if (cycleMonths == 12) {
        yearlyBillCount += 1;
      } else {
        monthlyBillCount += 1;
      }
    }

    final matchesTab = switch (tab) {
      BillsTabFilter.all => true,
      BillsTabFilter.monthlyBills => kind == CommitmentKind.bill,
      BillsTabFilter.subscriptions => kind == CommitmentKind.subscription,
    };
    if (!matchesTab) continue;

    final zonedNext = alignCommitmentDateZone(
      sub.nextBillingDate,
      now: now,
      timeZoneOffset: timeZoneOffset,
    );
    final normalizedSub = sub.copyWith(
      nextBillingDate: DateTime(zonedNext.year, zonedNext.month, zonedNext.day),
    );

    final res = resolveCommitmentPaymentForMonth(
      subscription: normalizedSub,
      month: month,
      today: today,
      payments: payList,
      homeCreatorId: homeCreatorId,
    );

    if (res.isActive && res.isSkipped && res.dueOn != null) {
      final dueDate = parseCommitmentDateKey(res.dueOn!);
      final scheduled = res.scheduledAmount ?? sub.amount;
      final viewPart = share?.call(sub, scheduled);
      skippedItems.add(
        BillMonthItem(
          subscription: sub,
          kind: kind,
          markedHow: resolveEffectiveMarkedHow(sub),
          whoPays: resolveEffectiveWhoPays(sub, homeCreatorId: homeCreatorId),
          resolution: res,
          dueDate: dueDate,
          dueDayOfMonth: dueDate.day,
          amount: paiseToRupees(
            moneyAmountInPaise(viewPart?.amount ?? scheduled),
          ),
          fullAmount: viewPart != null && viewPart.isPart
              ? paiseToRupees(moneyAmountInPaise(scheduled))
              : null,
        ),
      );
    }

    if (res.isActive && !res.isSkipped && res.dueOn != null) {
      final dueDate = parseCommitmentDateKey(res.dueOn!);
      final isSettled = res.isPaid || res.isAutoDue;
      final effAmount = isSettled
          ? (res.paidAmount ?? res.scheduledAmount ?? sub.amount)
          : (res.scheduledAmount ?? sub.amount);
      final viewPart = share?.call(sub, effAmount);
      filteredScheduledItems.add(
        BillMonthItem(
          subscription: sub,
          kind: kind,
          markedHow: resolveEffectiveMarkedHow(sub),
          whoPays: resolveEffectiveWhoPays(sub, homeCreatorId: homeCreatorId),
          resolution: res,
          dueDate: dueDate,
          dueDayOfMonth: dueDate.day,
          amount: paiseToRupees(
            moneyAmountInPaise(viewPart?.amount ?? effAmount),
          ),
          priceChange: priceChanges[sub.id],
          fullAmount: viewPart != null && viewPart.isPart
              ? paiseToRupees(moneyAmountInPaise(effAmount))
              : null,
        ),
      );
    }

    // Track the earliest due date strictly after `month` for all-paid / nothing-due readouts.
    for (var step = 1; step <= 13; step++) {
      final futureMonth = addCommitmentMonths(month, step);
      final futureDue = resolveSubscriptionDueDateForMonth(
        subscription: normalizedSub,
        month: futureMonth,
      );
      if (futureDue != null) {
        if (earliestFutureDueDate == null ||
            futureDue.isBefore(earliestFutureDueDate)) {
          earliestFutureDueDate = futureDue;
        }
        break;
      }
    }
  }

  final tabCounts = BillsTabCounts(
    all: monthlyBillCount + subscriptionCount,
    monthlyBills: monthlyBillCount,
    subscriptions: subscriptionCount,
    yearlyBills: yearlyBillCount,
  );

  final toGoItems = filteredScheduledItems
      .where((i) => i.isUnpaid)
      .toList(growable: false)
    ..sort((a, b) {
      final dayCmp = a.dueDate.compareTo(b.dueDate);
      if (dayCmp != 0) return dayCmp;
      final amtCmp =
          moneyAmountInPaise(b.amount).compareTo(moneyAmountInPaise(a.amount));
      if (amtCmp != 0) return amtCmp;
      return a.subscription.id.compareTo(b.subscription.id);
    });

  final paidItems = filteredScheduledItems
      .where((i) => i.isPaid)
      .toList(growable: false)
    ..sort((a, b) {
      final dayCmp = b.dueDate.compareTo(a.dueDate);
      if (dayCmp != 0) return dayCmp;
      final amtCmp =
          moneyAmountInPaise(b.amount).compareTo(moneyAmountInPaise(a.amount));
      if (amtCmp != 0) return amtCmp;
      return a.subscription.id.compareTo(b.subscription.id);
    });

  skippedItems.sort((a, b) {
    final dayCmp = a.dueDate.compareTo(b.dueDate);
    if (dayCmp != 0) return dayCmp;
    return a.subscription.id.compareTo(b.subscription.id);
  });
  var skippedPaise = 0;
  for (final item in skippedItems) {
    skippedPaise += moneyAmountInPaise(item.amount);
  }

  var leftPaise = 0;
  for (final item in toGoItems) {
    leftPaise += moneyAmountInPaise(item.amount);
  }
  var paidPaise = 0;
  for (final item in paidItems) {
    paidPaise += moneyAmountInPaise(item.amount);
  }

  final nextBill = toGoItems.firstOrNull;
  final String nextBillLabel;
  if (nextBill != null) {
    final diff = commitmentCalendarDaysBetween(today, nextBill.dueDate);
    final whenStr = diff == 0
        ? 'today'
        : diff == 1
            ? 'tomorrow'
            : '${nextBill.dueDate.day} ${shortSpendMonthName(nextBill.dueDate.month)}';
    nextBillLabel = '${nextBill.subscription.name}, $whenStr';
  } else if (paidItems.isNotEmpty) {
    nextBillLabel = 'All paid';
  } else {
    nextBillLabel = '';
  }

  final String heroSubline;
  if (toGoItems.length == 1) {
    final only = toGoItems.first;
    final diff = commitmentCalendarDaysBetween(today, only.dueDate);
    if (diff == 0) {
      heroSubline = '${only.subscription.name} today, then $monthName is done.';
    } else if (diff == 1) {
      heroSubline =
          '${only.subscription.name} tomorrow, then $monthName is done.';
    } else {
      final wd = shortCommitmentWeekday(only.dueDate);
      heroSubline =
          '${only.subscription.name} on $wd ${only.dueDate.day} $monthShort, '
          'then $monthName is done.';
    }
  } else if (toGoItems.length > 1) {
    final last = toGoItems.last;
    final wd = shortCommitmentWeekday(last.dueDate);
    heroSubline = 'Last one is $wd ${last.dueDate.day} $monthShort. '
        'Then $monthName is done.';
  } else {
    heroSubline = '$monthName is done.';
  }

  final calendar = computeBillsCalendarData(
    month: month,
    today: today,
    items: filteredScheduledItems,
  );

  List<BillDateGroup> groupByDay(
    List<BillMonthItem> list, {
    required bool paidGroup,
  }) {
    final grouped = <int, List<BillMonthItem>>{};
    final order = <int>[];
    for (final item in list) {
      final d = item.dueDayOfMonth;
      if (!grouped.containsKey(d)) {
        grouped[d] = <BillMonthItem>[];
        order.add(d);
      }
      grouped[d]!.add(item);
    }
    return <BillDateGroup>[
      for (final d in order)
        () {
          final bucket = grouped[d]!;
          final date = bucket.first.dueDate;
          var sumP = 0;
          for (final b in bucket) {
            sumP += moneyAmountInPaise(b.amount);
          }
          return BillDateGroup(
            date: date,
            dayOfMonth: d,
            isPaidGroup: paidGroup,
            daysFromToday: commitmentCalendarDaysBetween(today, date),
            dayTotal: paiseToRupees(sumP),
            items: bucket,
          );
        }(),
    ];
  }

  final hasMissedBill = toGoItems.any((i) => i.isMissed);
  final stillUsing = tab == BillsTabFilter.monthlyBills
      ? null
      : computeStillUsingSubscriptionNudge(
          subscriptions: subList,
          now: now,
          timeZoneOffset: timeZoneOffset,
          hasHigherPriorityNudge: hasHigherPriorityNudge || hasMissedBill,
          homeCreatorId: homeCreatorId,
        );

  final yearlySetAside = tab == BillsTabFilter.subscriptions
      ? const YearlyBillsSetAsideSummary.empty()
      : computeYearlyBillsSetAside(
          subscriptions: subList,
          month: month,
          now: now,
          timeZoneOffset: timeZoneOffset,
          includeYearlySubscriptions: tab == BillsTabFilter.all,
          homeCreatorId: homeCreatorId,
          share: share,
        );

  return BillsOverviewSummary(
    month: month,
    monthName: monthName,
    monthShort: monthShort,
    tab: tab,
    billsPerMonth: paiseToRupees(billsPerMonthPaise),
    leftThisMonth: paiseToRupees(leftPaise),
    paidSoFarThisMonth: paiseToRupees(paidPaise),
    totalThisMonth: paiseToRupees(leftPaise + paidPaise),
    toGoCount: toGoItems.length,
    paidCount: paidItems.length,
    scheduledCount: toGoItems.length + paidItems.length,
    nextBill: nextBill,
    nextUpcomingDueDate:
        toGoItems.isEmpty ? earliestFutureDueDate : null,
    nextBillLabel: nextBillLabel,
    heroSubline: heroSubline,
    calendar: calendar,
    tabCounts: tabCounts,
    stillUsingNudge: stillUsing,
    priceChanges: priceChanges,
    stillToGoGroups: groupByDay(toGoItems, paidGroup: false),
    paidGroups: groupByDay(paidItems, paidGroup: true),
    yearlySetAside: yearlySetAside,
    skippedItems: skippedItems,
    skippedTotal: paiseToRupees(skippedPaise),
  );
}
