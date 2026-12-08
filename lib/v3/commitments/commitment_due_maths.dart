import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../core/utils/cove_currency_formatter.dart';
import '../../features/subscriptions/commitment_models.dart';
import '../../sync/db/app_database.dart';
import '../money/money_maths.dart';
import '../spends/spend_maths.dart';
import 'commitment_backfill.dart';
import 'commitment_data.dart';

const List<String> _kShortWeekdays = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Returns the 3-letter weekday name (`'Mon'..'Sun'`) for [date].
String shortCommitmentWeekday(DateTime date) =>
    _kShortWeekdays[(date.weekday - 1).clamp(0, 6)];

/// Aligns [dt] into the same zone as [now] (applying [timeZoneOffset] when supplied).
DateTime alignCommitmentDateZone(
  DateTime dt, {
  required DateTime now,
  Duration? timeZoneOffset,
}) {
  if (timeZoneOffset != null) {
    return dt.toUtc().add(timeZoneOffset);
  }
  return now.isUtc ? dt.toUtc() : dt.toLocal();
}

/// Resolves the calendar midnight `DateTime(y, m, d)` of [now] in its effective zone.
DateTime resolveCommitmentToday(
  DateTime now, {
  Duration? timeZoneOffset,
}) {
  final zoned =
      (timeZoneOffset != null && now.isUtc) ? now.add(timeZoneOffset) : now;
  return DateTime(zoned.year, zoned.month, zoned.day);
}

/// DST-safe signed calendar-day distance `(to - from)`.
int commitmentCalendarDaysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

/// Due/missed classification bucket produced by [evaluateCommitmentsDueAndMissed]
/// (`V3.4b` item 7).
enum CommitmentDueBucket {
  /// `'manual'` ("by-you") bill, subscription, or EMI whose due date is strictly
  /// before today (`dueDate < today`) and has no `'paid'` or `'skipped'` record.
  missed,

  /// `'auto'` bill, subscription, or auto-debit loan whose due date is on or
  /// before today (`dueDate <= today`) and has no payment record yet — what
  /// [markDueAutoPayments] will mark today.
  autoDue,

  /// `'manual'` commitment due today (`dueDate == today`), not yet marked paid.
  dueToday,

  /// Unpaid commitment due tomorrow (`dueDate == tomorrow`, including across
  /// 28/29/30/31-day month boundaries such as `28 Feb -> 1 Mar` or `31 Oct -> 1 Nov`).
  dueTomorrow,

  /// Unpaid commitment due after tomorrow (`dueDate > tomorrow`).
  dueUpcoming,
}

/// Single evaluated due, missed, or auto-due occurrence of a bill, subscription,
/// or loan EMI (`V3.4b` item 7).
@immutable
class CommitmentEvaluatedItem {
  final LocalSubscription subscription;
  final CommitmentKind kind;
  final CommitmentMarkedHow markedHow;
  final CommitmentWhoPays whoPays;
  final CommitmentDueBucket bucket;

  /// Canonical `'YYYY-MM'` cycle month of this occurrence.
  final String month;

  /// Canonical `'YYYY-MM-DD'` due date key.
  final String dueOn;

  /// Calendar due date at midnight.
  final DateTime dueDate;

  /// Signed calendar days from `today` (`< 0` past due, `0` today, `1` tomorrow).
  final int daysFromToday;

  /// Scheduled rupee amount for this occurrence (paise-rounded).
  final double amount;

  /// Existing payment record when one exists (e.g. an explicit `'missed'` row).
  final LocalCommitmentPayment? payment;

  const CommitmentEvaluatedItem({
    required this.subscription,
    required this.kind,
    required this.markedHow,
    required this.whoPays,
    required this.bucket,
    required this.month,
    required this.dueOn,
    required this.dueDate,
    required this.daysFromToday,
    required this.amount,
    this.payment,
  });

  bool get isMissed => bucket == CommitmentDueBucket.missed;
  bool get isAutoDue => bucket == CommitmentDueBucket.autoDue;
  bool get isDueToday => bucket == CommitmentDueBucket.dueToday;
  bool get isDueTomorrow => bucket == CommitmentDueBucket.dueTomorrow;
  bool get isDueUpcoming => bucket == CommitmentDueBucket.dueUpcoming;

  bool get isBill => kind == CommitmentKind.bill;
  bool get isSubscription => kind == CommitmentKind.subscription;
  bool get isBillOrSubscription =>
      kind == CommitmentKind.bill || kind == CommitmentKind.subscription;
  bool get isLoan => kind == CommitmentKind.loan;

  /// Relative day phrase (`'today'`, `'tomorrow'`, or `'<d> <Mon>'`, e.g. `'25 Oct'`).
  String get relativeWhenLabel {
    if (daysFromToday == 0) return 'today';
    if (daysFromToday == 1) return 'tomorrow';
    return '${dueDate.day} ${shortSpendMonthName(dueDate.month)}';
  }

  /// Weekday + date label (`'Sun 25 Oct'`, `'Thu 22 Oct'`).
  String get weekdayDateLabel =>
      '${shortCommitmentWeekday(dueDate)} ${dueDate.day} '
      '${shortSpendMonthName(dueDate.month)}';

  /// `true` when due today, tomorrow, or missed (highlighted in `burnt`).
  bool get isUrgent => daysFromToday <= 1;

  /// Reminder copy for the day before a by-you bill or EMI (`04-states-and-reminders.md`:
  /// `"Car insurance is due tomorrow · ₹3,600"`).
  String formatDayBeforeReminder({String currencySymbol = '₹'}) =>
      '${subscription.name} is due tomorrow · '
      '$currencySymbol${formatCoveAmount(amount)}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommitmentEvaluatedItem &&
          subscription.id == other.subscription.id &&
          kind == other.kind &&
          markedHow == other.markedHow &&
          whoPays == other.whoPays &&
          bucket == other.bucket &&
          month == other.month &&
          dueOn == other.dueOn &&
          dueDate == other.dueDate &&
          daysFromToday == other.daysFromToday &&
          areSameMoneyAmounts(amount, other.amount) &&
          payment == other.payment;

  @override
  int get hashCode => Object.hash(
        subscription.id,
        kind,
        markedHow,
        whoPays,
        bucket,
        month,
        dueOn,
        dueDate,
        daysFromToday,
        moneyAmountInPaise(amount),
        payment,
      );
}

/// Complete missed, due-today, due-tomorrow, due-upcoming, and auto-due snapshot
/// shared across Home's missed-payment card, the Bills page, the Loans page,
/// reminders, and [markDueAutoPayments] (`V3.4b` items 7 & 8).
@immutable
class CommitmentsDueSnapshot {
  final DateTime today;

  /// Missed `'manual'` ("by-you") commitments (one entry per slipped commitment,
  /// using its oldest unpaid missed cycle), ordered **oldest `dueDate` first**.
  final List<CommitmentEvaluatedItem> missedItems;

  /// Every individual missed `'manual'` cycle (including multiple missed months
  /// on the same commitment if the app was unopened across months), oldest first.
  final List<CommitmentEvaluatedItem> allMissedCycles;

  /// Every `'auto'` cycle with `dueDate <= today` and no payment record yet —
  /// ordered chronologically (`dueOn` ascending) for [markDueAutoPayments].
  final List<CommitmentEvaluatedItem> autoDueItems;

  /// `'manual'` commitments due today (`dueDate == today`).
  final List<CommitmentEvaluatedItem> dueTodayItems;

  /// Unpaid commitments due tomorrow (`dueDate == tomorrow`).
  final List<CommitmentEvaluatedItem> dueTomorrowItems;

  /// Unpaid commitments due strictly after tomorrow (`dueDate > tomorrow`, next
  /// upcoming occurrence per commitment), ordered soonest `dueDate` first.
  final List<CommitmentEvaluatedItem> dueUpcomingItems;

  CommitmentsDueSnapshot({
    required this.today,
    required List<CommitmentEvaluatedItem> missedItems,
    required List<CommitmentEvaluatedItem> allMissedCycles,
    required List<CommitmentEvaluatedItem> autoDueItems,
    required List<CommitmentEvaluatedItem> dueTodayItems,
    required List<CommitmentEvaluatedItem> dueTomorrowItems,
    required List<CommitmentEvaluatedItem> dueUpcomingItems,
  })  : missedItems = List<CommitmentEvaluatedItem>.unmodifiable(missedItems),
        allMissedCycles =
            List<CommitmentEvaluatedItem>.unmodifiable(allMissedCycles),
        autoDueItems = List<CommitmentEvaluatedItem>.unmodifiable(autoDueItems),
        dueTodayItems =
            List<CommitmentEvaluatedItem>.unmodifiable(dueTodayItems),
        dueTomorrowItems =
            List<CommitmentEvaluatedItem>.unmodifiable(dueTomorrowItems),
        dueUpcomingItems =
            List<CommitmentEvaluatedItem>.unmodifiable(dueUpcomingItems);

  /// Oldest missed commitment across both bills and loans (`null` when none).
  CommitmentEvaluatedItem? get oldestMissed =>
      missedItems.isEmpty ? null : missedItems.first;

  /// Total count of slipped commitments (`>= 0`).
  int get missedCount => missedItems.length;

  /// Additional slipped commitments beyond [oldestMissed].
  int get additionalMissedCount => math.max(0, missedItems.length - 1);

  /// Missed bills & subscriptions only, ordered oldest first.
  List<CommitmentEvaluatedItem> get missedBills => missedItems
      .where((i) => i.isBillOrSubscription)
      .toList(growable: false);

  CommitmentEvaluatedItem? get oldestMissedBill =>
      missedBills.isEmpty ? null : missedBills.first;

  int get missedBillCount => missedBills.length;

  /// Missed loans only, ordered oldest first.
  List<CommitmentEvaluatedItem> get missedLoans =>
      missedItems.where((i) => i.isLoan).toList(growable: false);

  CommitmentEvaluatedItem? get oldestMissedLoan =>
      missedLoans.isEmpty ? null : missedLoans.first;

  int get missedLoanCount => missedLoans.length;

  /// All unpaid non-auto items due on or after today (`dueToday + dueTomorrow + dueUpcoming`),
  /// ordered soonest `dueDate` first.
  List<CommitmentEvaluatedItem> get allDueFromToday {
    final combined = <CommitmentEvaluatedItem>[
      ...dueTodayItems,
      ...dueTomorrowItems,
      ...dueUpcomingItems,
    ]..sort(_compareDueSoonestFirst);
    return List<CommitmentEvaluatedItem>.unmodifiable(combined);
  }

  /// By-you (`'manual'`) items due tomorrow — candidates for the day-before
  /// reminder (`04-states-and-reminders.md`: *"Day before a by-you bill or EMI"*).
  List<CommitmentEvaluatedItem> get byYouDueTomorrowForReminders =>
      dueTomorrowItems
          .where((i) => i.markedHow == CommitmentMarkedHow.manual)
          .toList(growable: false);

  /// By-you (`'manual'`) items due today and still unmarked — candidates for the
  /// 7 PM due-day reminder (`04-states-and-reminders.md`: *"Due day, still not ticked, 7 PM"*).
  List<CommitmentEvaluatedItem> get byYouDueTodayForEveningReminders =>
      dueTodayItems
          .where((i) => i.markedHow == CommitmentMarkedHow.manual)
          .toList(growable: false);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommitmentsDueSnapshot &&
          today == other.today &&
          listEquals(missedItems, other.missedItems) &&
          listEquals(allMissedCycles, other.allMissedCycles) &&
          listEquals(autoDueItems, other.autoDueItems) &&
          listEquals(dueTodayItems, other.dueTodayItems) &&
          listEquals(dueTomorrowItems, other.dueTomorrowItems) &&
          listEquals(dueUpcomingItems, other.dueUpcomingItems);

  @override
  int get hashCode => Object.hash(
        today,
        Object.hashAll(missedItems),
        Object.hashAll(allMissedCycles),
        Object.hashAll(autoDueItems),
        Object.hashAll(dueTodayItems),
        Object.hashAll(dueTomorrowItems),
        Object.hashAll(dueUpcomingItems),
      );
}

int _compareMissedOldestFirst(
  CommitmentEvaluatedItem a,
  CommitmentEvaluatedItem b,
) {
  final dueCmp = a.dueDate.compareTo(b.dueDate);
  if (dueCmp != 0) return dueCmp;
  final createdCmp =
      a.subscription.createdAt.compareTo(b.subscription.createdAt);
  if (createdCmp != 0) return createdCmp;
  return a.subscription.id.compareTo(b.subscription.id);
}

int _compareDueSoonestFirst(
  CommitmentEvaluatedItem a,
  CommitmentEvaluatedItem b,
) {
  final dueCmp = a.dueDate.compareTo(b.dueDate);
  if (dueCmp != 0) return dueCmp;
  final amtCmp =
      moneyAmountInPaise(b.amount).compareTo(moneyAmountInPaise(a.amount));
  if (amtCmp != 0) return amtCmp;
  return a.subscription.id.compareTo(b.subscription.id);
}

/// Synthesizes inferred paid [LocalCommitmentPayment] records in memory for a
/// loan whose `paidInstallments > 0` has not yet been materialized into
/// `LocalCommitmentPayments` (e.g. legacy un-backfilled rows in tests), so all
/// reading rules treat prior paid installments identically.
List<LocalCommitmentPayment> effectivePaymentsForLoan({
  required LocalSubscription subscription,
  required List<LocalCommitmentPayment> explicitPayments,
  DateTime? now,
  Duration? timeZoneOffset,
}) {
  final paidCount = subscription.paidInstallments ?? 0;
  if (paidCount <= 0) return explicitPayments;

  final existingMonths = <String>{
    for (final p in explicitPayments)
      if (p.dueOn.length >= 7) p.dueOn.substring(0, 7),
  };

  final cycleMonths = getBillingCycleMonths(subscription.billingCycle);
  final zonedBilling = now != null
      ? alignCommitmentDateZone(
          subscription.nextBillingDate,
          now: now,
          timeZoneOffset: timeZoneOffset,
        )
      : subscription.nextBillingDate.toLocal();
  final billingMonth = formatCommitmentMonthKey(zonedBilling);
  final dueDay = (subscription.dueDay ?? zonedBilling.day).clamp(1, 31);

  final String startMonth;
  if (subscription.firstEmiMonth != null &&
      isValidCommitmentMonthKey(subscription.firstEmiMonth!)) {
    startMonth = subscription.firstEmiMonth!;
  } else {
    startMonth = addCommitmentMonths(billingMonth, -paidCount * cycleMonths);
  }

  final nextKey = formatCommitmentDateKey(zonedBilling);
  final merged = <LocalCommitmentPayment>[...explicitPayments];
  for (var i = 0; i < paidCount; i++) {
    final m = addCommitmentMonths(startMonth, i * cycleMonths);
    if (existingMonths.contains(m)) continue;
    final dueOn = resolveCommitmentDueDateKey(month: m, dueDay: dueDay);
    if (subscription.firstEmiMonth == null && dueOn.compareTo(nextKey) >= 0) {
      continue;
    }
    merged.add(
      LocalCommitmentPayment(
        id: 'mem_inferred_${subscription.id}_$dueOn',
        subscriptionId: subscription.id,
        dueOn: dueOn,
        state: CommitmentPaymentState.paid.wireValue,
        paidOn: dueOn,
        amount: subscription.amount,
        source: CommitmentPaymentSource.inferred.wireValue,
        markedBy: subscription.createdBy,
        markedAt: subscription.createdAt,
      ),
    );
  }
  return merged;
}

/// Evaluates the single commitment [subscription] as of [now] (`V3.4b` item 7),
/// returning its active unpaid/missed/auto occurrences (empty when inactive,
/// closed, finished, or a savings commitment).
List<CommitmentEvaluatedItem> evaluateSingleCommitmentDue({
  required LocalSubscription subscription,
  required DateTime now,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  Duration? timeZoneOffset,
  CommitmentWhoPays? viewerRole,
  bool onlyMissedWhenPayableByViewer = false,
  String? homeCreatorId,
}) {
  if (!subscription.isActive ||
      subscription.closedAt != null ||
      CommitmentClosedHow.tryFromWire(subscription.closedHow) != null) {
    return const <CommitmentEvaluatedItem>[];
  }

  final kind = resolveEffectiveCommitmentKind(
    subscription,
    homeCreatorId: homeCreatorId,
  );
  if (kind == null) {
    // Savings / SIP commitments never count as bills or loans.
    return const <CommitmentEvaluatedItem>[];
  }

  final today = resolveCommitmentToday(now, timeZoneOffset: timeZoneOffset);
  final markedHow = resolveEffectiveMarkedHow(subscription);
  final whoPays = resolveEffectiveWhoPays(
    subscription,
    homeCreatorId: homeCreatorId,
  );
  if (viewerRole != null &&
      !onlyMissedWhenPayableByViewer &&
      !isCommitmentPayableByRole(
        subscription: subscription,
        viewerRole: viewerRole,
        homeCreatorId: homeCreatorId,
      )) {
    return const <CommitmentEvaluatedItem>[];
  }

  final subPayments = payments
      .where((p) => p.subscriptionId == subscription.id)
      .toList(growable: false);
  final cleanAmount = paiseToRupees(moneyAmountInPaise(subscription.amount));
  final results = <CommitmentEvaluatedItem>[];

  CommitmentEvaluatedItem? classifyResolution(CommitmentMonthResolution res) {
    if (!res.isActive || res.isPaid || res.isSkipped || res.dueOn == null) {
      return null;
    }
    final dueDate = parseCommitmentDateKey(res.dueOn!);
    final diff = commitmentCalendarDaysBetween(today, dueDate);
    final effAmount =
        paiseToRupees(moneyAmountInPaise(res.scheduledAmount ?? cleanAmount));

    if (res.isAutoDue) {
      return CommitmentEvaluatedItem(
        subscription: subscription,
        kind: kind,
        markedHow: markedHow,
        whoPays: whoPays,
        bucket: CommitmentDueBucket.autoDue,
        month: res.month,
        dueOn: res.dueOn!,
        dueDate: dueDate,
        daysFromToday: diff,
        amount: effAmount,
        payment: res.payment,
      );
    }

    if (res.isMissed) {
      return CommitmentEvaluatedItem(
        subscription: subscription,
        kind: kind,
        markedHow: markedHow,
        whoPays: whoPays,
        bucket: CommitmentDueBucket.missed,
        month: res.month,
        dueOn: res.dueOn!,
        dueDate: dueDate,
        daysFromToday: diff,
        amount: effAmount,
        payment: res.payment,
      );
    }

    if (diff < 0) {
      // Past due manual item belonging solely to the other household member when
      // `onlyMissedWhenPayableByViewer` is enabled.
      return null;
    }

    final CommitmentDueBucket bucket;
    if (diff == 0) {
      bucket = markedHow == CommitmentMarkedHow.auto
          ? CommitmentDueBucket.autoDue
          : CommitmentDueBucket.dueToday;
    } else if (diff == 1) {
      bucket = CommitmentDueBucket.dueTomorrow;
    } else {
      bucket = CommitmentDueBucket.dueUpcoming;
    }

    return CommitmentEvaluatedItem(
      subscription: subscription,
      kind: kind,
      markedHow: markedHow,
      whoPays: whoPays,
      bucket: bucket,
      month: res.month,
      dueOn: res.dueOn!,
      dueDate: dueDate,
      daysFromToday: diff,
      amount: effAmount,
      payment: res.payment,
    );
  }

  if (kind == CommitmentKind.loan) {
    final effPayments = effectivePaymentsForLoan(
      subscription: subscription,
      explicitPayments: subPayments,
      now: now,
      timeZoneOffset: timeZoneOffset,
    );
    final zonedSub = _withZonedNextBilling(
      subscription,
      now: now,
      timeZoneOffset: timeZoneOffset,
    );
    final sched = resolveSubscriptionLoanSchedule(
      zonedSub,
      today: today,
      payments: effPayments,
    );
    if (sched == null) {
      return const <CommitmentEvaluatedItem>[];
    }

    final cycleMonths = getBillingCycleMonths(subscription.billingCycle);

    // A month whose every record is paid or skipped can never be due or missed
    // (the month resolver would answer paid or skipped for it), so the walk
    // skips it without resolving it. With 60 months of paid history on 40
    // loans this takes the Loans page from ~500 ms to a few.
    final settledMonths = <String>{};
    final unsettledMonths = <String>{};
    for (final p in effPayments) {
      if (p.dueOn.length < 7) continue;
      final month = p.dueOn.substring(0, 7);
      final state = CommitmentPaymentState.tryFromWire(p.state);
      if (state == CommitmentPaymentState.paid ||
          state == CommitmentPaymentState.skipped) {
        settledMonths.add(month);
      } else {
        unsettledMonths.add(month);
      }
    }

    var foundFuture = false;
    // Through the end as skipped months (`V3.16b`) moved it.
    final monthCount =
        commitmentMonthDifference(sched.firstEmiMonth, sched.endMonth) ~/
                math.max(1, cycleMonths) +
            1;
    for (var i = 0; i < monthCount; i++) {
      final m = addCommitmentMonths(sched.firstEmiMonth, i * cycleMonths);
      if (settledMonths.contains(m) && !unsettledMonths.contains(m)) continue;
      final res = resolveCommitmentPaymentForMonth(
        subscription: zonedSub,
        month: m,
        today: today,
        payments: effPayments,
        viewerRole: viewerRole,
        onlyMissedWhenPayableByViewer: onlyMissedWhenPayableByViewer,
        homeCreatorId: homeCreatorId,
      );
      final item = classifyResolution(res);
      if (item == null) continue;
      results.add(item);
      if (item.daysFromToday >= 0 && !item.isAutoDue) {
        foundFuture = true;
        break;
      }
      if (foundFuture) break;
    }
    return List<CommitmentEvaluatedItem>.unmodifiable(results);
  }

  // Bill or subscription:
  final zonedSub = _withZonedNextBilling(
    subscription,
    now: now,
    timeZoneOffset: timeZoneOffset,
  );
  final nextBillingDay = DateTime(
    zonedSub.nextBillingDate.year,
    zonedSub.nextBillingDate.month,
    zonedSub.nextBillingDate.day,
  );
  final nextMonth = formatCommitmentMonthKey(nextBillingDay);
  final todayMonth = formatCommitmentMonthKey(today);
  final startMonth =
      nextMonth.compareTo(todayMonth) < 0 ? nextMonth : todayMonth;
  final monthsBehind = commitmentMonthDifference(startMonth, todayMonth);
  final maxSteps = (monthsBehind > 0 ? monthsBehind : 0) + 14;

  // Walk month by month from `startMonth` through `todayMonth` plus up to 14
  // months ahead so multi-month offline gaps, annual bills, and end-of-month
  // boundaries (`28 Feb -> 1 Mar`, `31 Oct -> 1 Nov`) resolve accurately.
  for (var step = 0; step <= maxSteps; step++) {
    final m = addCommitmentMonths(startMonth, step);
    final res = resolveCommitmentPaymentForMonth(
      subscription: zonedSub,
      month: m,
      today: today,
      payments: subPayments,
      viewerRole: viewerRole,
      onlyMissedWhenPayableByViewer: onlyMissedWhenPayableByViewer,
      homeCreatorId: homeCreatorId,
    );
    final item = classifyResolution(res);
    if (item == null) continue;
    results.add(item);
    if (item.daysFromToday >= 0 && !item.isAutoDue) {
      break;
    }
  }

  return List<CommitmentEvaluatedItem>.unmodifiable(results);
}

LocalSubscription _withZonedNextBilling(
  LocalSubscription sub, {
  required DateTime now,
  Duration? timeZoneOffset,
}) {
  final zoned = alignCommitmentDateZone(
    sub.nextBillingDate,
    now: now,
    timeZoneOffset: timeZoneOffset,
  );
  final localNormalized = DateTime(zoned.year, zoned.month, zoned.day);
  if (sub.nextBillingDate == localNormalized) return sub;
  return sub.copyWith(nextBillingDate: localNormalized);
}

/// Shared evaluation function (`V3.4b` item 7) called by Home's missed-payment
/// card, the Bills page, the Loans page, Reminders, and [markDueAutoPayments]:
///
/// - Computes `dueUpcoming`, `dueTomorrow`, `dueToday`, `missed` (`by-you`,
///   past due, not marked), and `autoDue` (`what auto will mark today`).
/// - Orders `missedItems` **oldest `dueDate` first** with the total slipped count.
/// - Never includes savings commitments.
CommitmentsDueSnapshot evaluateCommitmentsDueAndMissed({
  required Iterable<LocalSubscription> subscriptions,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  required DateTime now,
  Duration? timeZoneOffset,
  CommitmentWhoPays? viewerRole,
  bool onlyMissedWhenPayableByViewer = false,
  String? homeCreatorId,
}) {
  final today = resolveCommitmentToday(now, timeZoneOffset: timeZoneOffset);
  final paymentList = payments is List<LocalCommitmentPayment>
      ? payments
      : payments.toList(growable: false);

  final missedByCommitment = <CommitmentEvaluatedItem>[];
  final allMissedCycles = <CommitmentEvaluatedItem>[];
  final autoDueItems = <CommitmentEvaluatedItem>[];
  final dueTodayItems = <CommitmentEvaluatedItem>[];
  final dueTomorrowItems = <CommitmentEvaluatedItem>[];
  final dueUpcomingItems = <CommitmentEvaluatedItem>[];

  for (final sub in subscriptions) {
    final evaluated = evaluateSingleCommitmentDue(
      subscription: sub,
      now: now,
      payments: paymentList,
      timeZoneOffset: timeZoneOffset,
      viewerRole: viewerRole,
      onlyMissedWhenPayableByViewer: onlyMissedWhenPayableByViewer,
      homeCreatorId: homeCreatorId,
    );
    if (evaluated.isEmpty) continue;

    CommitmentEvaluatedItem? oldestMissedForSub;
    for (final item in evaluated) {
      switch (item.bucket) {
        case CommitmentDueBucket.missed:
          allMissedCycles.add(item);
          if (oldestMissedForSub == null ||
              item.dueDate.isBefore(oldestMissedForSub.dueDate)) {
            oldestMissedForSub = item;
          }
        case CommitmentDueBucket.autoDue:
          autoDueItems.add(item);
        case CommitmentDueBucket.dueToday:
          dueTodayItems.add(item);
        case CommitmentDueBucket.dueTomorrow:
          dueTomorrowItems.add(item);
        case CommitmentDueBucket.dueUpcoming:
          dueUpcomingItems.add(item);
      }
    }
    if (oldestMissedForSub != null) {
      missedByCommitment.add(oldestMissedForSub);
    }
  }

  missedByCommitment.sort(_compareMissedOldestFirst);
  allMissedCycles.sort(_compareMissedOldestFirst);
  autoDueItems.sort((a, b) {
    final dueCmp = a.dueOn.compareTo(b.dueOn);
    return dueCmp != 0
        ? dueCmp
        : a.subscription.id.compareTo(b.subscription.id);
  });
  dueTodayItems.sort(_compareDueSoonestFirst);
  dueTomorrowItems.sort(_compareDueSoonestFirst);
  dueUpcomingItems.sort(_compareDueSoonestFirst);

  return CommitmentsDueSnapshot(
    today: today,
    missedItems: missedByCommitment,
    allMissedCycles: allMissedCycles,
    autoDueItems: autoDueItems,
    dueTodayItems: dueTodayItems,
    dueTomorrowItems: dueTomorrowItems,
    dueUpcomingItems: dueUpcomingItems,
  );
}

// =============================================================================
// AUTO MARKING RESULT MODELS (`V3.4b` item 8)
// =============================================================================

/// One payment record written by [markDueAutoPayments] (`V3.4b` item 8).
@immutable
class AutoMarkedPaymentItem {
  final String subscriptionId;
  final String name;
  final CommitmentKind kind;

  /// Scheduled due date `'YYYY-MM-DD'`.
  final String dueOn;

  /// Backdated payment date (`== dueOn`).
  final String paidOn;

  final double amount;
  final String? paymentId;

  /// `true` when this auto-marked installment completed the final EMI of a loan.
  final bool didFinishLoan;

  const AutoMarkedPaymentItem({
    required this.subscriptionId,
    required this.name,
    required this.kind,
    required this.dueOn,
    required this.paidOn,
    required this.amount,
    this.paymentId,
    this.didFinishLoan = false,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AutoMarkedPaymentItem &&
          subscriptionId == other.subscriptionId &&
          name == other.name &&
          kind == other.kind &&
          dueOn == other.dueOn &&
          paidOn == other.paidOn &&
          areSameMoneyAmounts(amount, other.amount) &&
          paymentId == other.paymentId &&
          didFinishLoan == other.didFinishLoan;

  @override
  int get hashCode => Object.hash(
        subscriptionId,
        name,
        kind,
        dueOn,
        paidOn,
        moneyAmountInPaise(amount),
        paymentId,
        didFinishLoan,
      );
}

/// Summary returned by [markDueAutoPayments] so the v3 shell can display a
/// `3.2 s` Undo toast (`"Marked 2 as paid · Undo"`, `V3.4b` item 8 & `V3.4i` item 3).
@immutable
class AutoMarkResult {
  final List<AutoMarkedPaymentItem> markedItems;
  final Future<void> Function() onUndo;

  AutoMarkResult({
    required List<AutoMarkedPaymentItem> markedItems,
    required this.onUndo,
  }) : markedItems = List<AutoMarkedPaymentItem>.unmodifiable(markedItems);

  const AutoMarkResult.empty()
      : markedItems = const <AutoMarkedPaymentItem>[],
        onUndo = _noopAsync;

  static Future<void> _noopAsync() async {}

  bool get didMarkAny => markedItems.isNotEmpty;

  int get markedCount => markedItems.length;

  /// Total rupee amount marked across [markedItems].
  double get totalAmount {
    var paise = 0;
    for (final item in markedItems) {
      paise += moneyAmountInPaise(item.amount);
    }
    return paiseToRupees(paise);
  }

  /// Toast message matching `V3.4i` item 3 (`"Marked 2 as paid"`, or
  /// `"Marked <Name> as paid"` when a single commitment was marked).
  String get toastMessage {
    if (markedItems.isEmpty) return '';
    if (markedItems.length == 1) {
      return 'Marked ${markedItems.first.name} as paid';
    }
    return 'Marked ${markedItems.length} as paid';
  }

  /// Count-always toast message (`"Marked N as paid"`).
  String get countToastMessage =>
      markedItems.isEmpty ? '' : 'Marked ${markedItems.length} as paid';

  /// Reverses all auto-marked records, `nextBillingDate` advances, and
  /// `paidInstallments` increments in reverse order.
  Future<void> undo() => onUndo();
}

/// Top-level entry point (`V3.4b` item 8): writes backdated `'auto'` payment
/// records for every active auto bill, auto subscription, and auto-debit loan
/// whose due date has arrived or passed (`dueOn <= today`) and has no record yet.
///
/// Idempotent: calling again for the same [now] writes nothing and returns an
/// empty [AutoMarkResult].
Future<AutoMarkResult> markDueAutoPayments(
  DateTime now, {
  required CommitmentsController controller,
  String? homeIdOverride,
  Duration? timeZoneOffset,
  Set<String> pendingDeleteIds = const <String>{},
}) {
  return controller.markDueAutoPayments(
    now,
    homeIdOverride: homeIdOverride,
    timeZoneOffset: timeZoneOffset,
    pendingDeleteIds: pendingDeleteIds,
  );
}
