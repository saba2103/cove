import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../core/utils/cove_currency_formatter.dart';
import '../../features/subscriptions/commitment_models.dart';
import '../../sync/db/app_database.dart';
import '../charts/v3_split_bars.dart';
import '../money/money_maths.dart';
import '../spends/spend_maths.dart';
import '../theme/v3_tokens.dart';
import 'commitment_backfill.dart';
import 'commitment_data.dart';
import 'commitment_due_maths.dart';
import 'view_share.dart';
import '../view/partner_words.dart';

/// Formats a canonical `'YYYY-MM'` month key as `'Aug ’29'` (`486:16857`).
String formatShortLoanMonthYear(String monthKey) {
  final parsed = parseCommitmentMonthKey(monthKey);
  final yy = (parsed.year % 100).toString().padLeft(2, '0');
  return '${shortSpendMonthName(parsed.month)} ’$yy';
}

/// Formats a canonical `'YYYY-MM'` month key as `'Aug 2029'` (`486:16944`).
String formatLoanMonthFullYear(String monthKey) {
  final parsed = parseCommitmentMonthKey(monthKey);
  return '${shortSpendMonthName(parsed.month)} ${parsed.year}';
}

/// Converts a `'YYYY-MM'` month key to `DateTime(year, month, 1)`.
DateTime commitmentMonthToDateTime(String monthKey) {
  final parsed = parseCommitmentMonthKey(monthKey);
  return DateTime(parsed.year, parsed.month, 1);
}

// =============================================================================
// SHARE OF YOUR PAY (`486:16870`, `wave1.js:42-45, 104-106`, `V3.4b` items 4 & 10)
// =============================================================================

/// Band of `Σ active EMIs / regularPay` (`03-rules-and-maths.md` line 76 &
/// `wave1.js` line 45).
enum LoanShareOfPayBand {
  /// Regular pay is `0` or unset — never divide by zero (`V3.4b` item 10).
  unknown,

  /// `0%..30%`: `"Under 40% is calm. You’re well under it."` (`486:16880`).
  wellUnder40,

  /// `31%..40%`: `"Under 40% is calm. You’re close to it."` (`wave1.js:45`).
  closeTo40,

  /// `> 40%`: `"Past 40%, lenders get careful. Worth slowing down."` (`wave1.js:45`).
  past40,
}

/// Computed loan-to-pay ratio (`486:16870`, `V3.4b` items 4, 6 & 10).
@immutable
class LoanShareOfPay {
  /// Active monthly EMIs (`₹1,39,310`).
  final double monthlyEmis;

  /// Household regular monthly pay from `V3.3b` (`₹5,10,000`; `0.0` when unknown).
  final double regularPay;

  /// `true` when [regularPay] is strictly positive (`> 0`).
  final bool isKnown;

  /// Exact ratio `monthlyEmis / regularPay`, or `null` when `!isKnown`.
  final double? ratio;

  /// Whole-number rounded percentage (`round(ratio * 100)`), or `null` when `!isKnown`.
  final int? percent;

  final LoanShareOfPayBand band;

  /// Status line from Figma `486:16880` and `wave1.js:45` (`null` when `!isKnown`).
  final String? statusLine;

  const LoanShareOfPay({
    required this.monthlyEmis,
    required this.regularPay,
    required this.isKnown,
    required this.ratio,
    required this.percent,
    required this.band,
    required this.statusLine,
  });

  const LoanShareOfPay.unknown({required this.monthlyEmis})
      : regularPay = 0.0,
        isKnown = false,
        ratio = null,
        percent = null,
        band = LoanShareOfPayBand.unknown,
        statusLine = null;

  /// `true` when known and `percent <= 40`.
  bool get isCalm => isKnown && percent != null && percent! <= 40;

  /// `true` when known and `percent > 40` (bar renders in `burnt`).
  bool get isPastThreshold => band == LoanShareOfPayBand.past40;

  /// Display readout (`'27%'`, or `'Unknown'` when `!isKnown`).
  String get percentOrUnknownLabel =>
      isKnown && percent != null ? '$percent%' : 'Unknown';

  /// Progress fraction against the `0%..60%` gauge track in `486:16874` (`40%` marker at `2/3`).
  double get barFillFractionOf60 =>
      isKnown && ratio != null ? (ratio! / 0.60).clamp(0.0, 1.0) : 0.0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanShareOfPay &&
          areSameMoneyAmounts(monthlyEmis, other.monthlyEmis) &&
          areSameMoneyAmounts(regularPay, other.regularPay) &&
          isKnown == other.isKnown &&
          percent == other.percent &&
          band == other.band &&
          statusLine == other.statusLine;

  @override
  int get hashCode => Object.hash(
        moneyAmountInPaise(monthlyEmis),
        moneyAmountInPaise(regularPay),
        isKnown,
        percent,
        band,
        statusLine,
      );
}

/// Pure calculation of [LoanShareOfPay] (`V3.4b` items 4 & 10).
///
/// When [regularPay] is `null`, `<= 0`, or non-finite, returns
/// [LoanShareOfPay.unknown] without ever dividing by zero.
LoanShareOfPay computeLoanShareOfPay({
  required double monthlyEmis,
  required double? regularPay,
}) {
  final emiPaise = math.max(0, moneyAmountInPaise(monthlyEmis));
  final cleanEmis = paiseToRupees(emiPaise);
  final payPaise = regularPay == null ? 0 : moneyAmountInPaise(regularPay);
  if (payPaise <= 0) {
    return LoanShareOfPay.unknown(monthlyEmis: cleanEmis);
  }

  final ratio = emiPaise / payPaise;
  final pct = (ratio * 100.0 + 0.5 + 1e-11).floor();
  final LoanShareOfPayBand band;
  final String line;
  if (pct <= 30) {
    band = LoanShareOfPayBand.wellUnder40;
    line = 'Under 40% is calm. You’re well under it.';
  } else if (pct <= 40) {
    band = LoanShareOfPayBand.closeTo40;
    line = 'Under 40% is calm. You’re close to it.';
  } else {
    band = LoanShareOfPayBand.past40;
    line = 'Past 40%, lenders get careful. Worth slowing down.';
  }

  return LoanShareOfPay(
    monthlyEmis: cleanEmis,
    regularPay: paiseToRupees(payPaise),
    isKnown: true,
    ratio: ratio,
    percent: pct,
    band: band,
    statusLine: line,
  );
}

/// Before/after share-of-pay pair used when previewing a new loan (`486:23450`
/// `"27% → 31%"`) or closing picked loans early (`V3.4b` item 6).
@immutable
class LoanShareOfPayTransition {
  final LoanShareOfPay before;
  final LoanShareOfPay after;

  const LoanShareOfPayTransition({
    required this.before,
    required this.after,
  });

  bool get isKnown => before.isKnown && after.isKnown;

  /// Helper copy for adding a new loan (`wave1.js:105` & `486:23450`).
  String? get addLoanHelperLine {
    if (!after.isKnown || after.percent == null) return null;
    final pct = after.percent!;
    if (pct <= 40) {
      return 'This takes loans to $pct% of your pay. Calm under 40%.';
    }
    return 'This takes loans to $pct% of your pay. '
        'Lenders get careful past 40%. Worth a second look.';
  }
}

LoanShareOfPayTransition computePendingLoanShareOfPay({
  required double currentMonthlyEmis,
  required double deltaMonthlyEmi,
  required double? regularPay,
}) {
  final nextEmis = math.max(
    0.0,
    paiseToRupees(
      moneyAmountInPaise(currentMonthlyEmis) +
          moneyAmountInPaise(deltaMonthlyEmi),
    ),
  );
  return LoanShareOfPayTransition(
    before: computeLoanShareOfPay(
      monthlyEmis: currentMonthlyEmis,
      regularPay: regularPay,
    ),
    after: computeLoanShareOfPay(
      monthlyEmis: nextEmis,
      regularPay: regularPay,
    ),
  );
}

// =============================================================================
// INDIVIDUAL LOAN SUMMARY (`V3.4b` item 4)
// =============================================================================

/// Display labels for [CommitmentLoanType] (`486:16944`, `486:16921`).
String formatLoanTypeSingular(CommitmentLoanType type) {
  switch (type) {
    case CommitmentLoanType.bank:
      return 'Bank loan';
    case CommitmentLoanType.cardEmi:
      return 'Card EMI';
    case CommitmentLoanType.merchantEmi:
      return 'Merchant EMI';
  }
}

String formatLoanTypePlural(CommitmentLoanType type) {
  switch (type) {
    case CommitmentLoanType.bank:
      return 'Bank loans';
    case CommitmentLoanType.cardEmi:
      return 'Card EMIs';
    case CommitmentLoanType.merchantEmi:
      return 'Merchant EMIs';
  }
}

/// Complete worked-out figures for a single loan (`V3.4b` item 4).
@immutable
class LoanSummaryItem {
  final LocalSubscription subscription;
  final CommitmentLoanType loanType;
  final CommitmentMarkedHow markedHow;
  final CommitmentWhoPays whoPays;
  final String? lender;
  final int dueDay;
  final int cycleMonths;

  /// Canonical `'YYYY-MM'` of installment `#1`.
  final String firstEmiMonth;

  /// Canonical `'YYYY-MM'` of the final installment (`firstEmiMonth + total - 1`).
  final String endMonth;

  /// Canonical `'YYYY-MM'` month after [endMonth] (`endMonth + 1`).
  final String loanFreeMonth;

  final int totalInstallments;
  final int paidInstallments;
  final int leftInstallments;

  /// Installment amount per cycle (`₹25,201`).
  final double installmentAmount;

  /// Monthly-equivalent EMI (`installmentAmount / cycleMonths`).
  final double monthlyEmi;

  /// `installmentAmount * leftInstallments` (no interest; `03-rules-and-maths.md` line 73).
  final double leftToPay;

  /// `installmentAmount * paidInstallments`.
  final double paidSoFar;

  /// `installmentAmount * totalInstallments`.
  final double totalPayable;

  /// Effective annual interest rate (`0.0` when `interestKind == 'no_cost'`,
  /// `null` when unset).
  final double? effectiveInterestRate;

  final bool isNoCost;
  final bool isClosed;
  final CommitmentClosedHow? closedHow;

  /// Next unpaid due date (`null` when finished/closed).
  final DateTime? nextDueDate;

  /// The whole instalment when the money figures are one person's part of a
  /// joint loan (`V3.15e`: "Home loan · Half of ₹9,000"); null otherwise.
  final double? fullInstallmentAmount;

  /// Months skipped on this loan (`V3.16b`): stepped over, so [endMonth] and
  /// [loanFreeMonth] sit one cycle later for each.
  final List<String> skippedMonths;

  const LoanSummaryItem({
    required this.subscription,
    required this.loanType,
    required this.markedHow,
    required this.whoPays,
    required this.lender,
    required this.dueDay,
    required this.cycleMonths,
    required this.firstEmiMonth,
    required this.endMonth,
    required this.loanFreeMonth,
    required this.totalInstallments,
    required this.paidInstallments,
    required this.leftInstallments,
    required this.installmentAmount,
    required this.monthlyEmi,
    required this.leftToPay,
    required this.paidSoFar,
    required this.totalPayable,
    required this.effectiveInterestRate,
    required this.isNoCost,
    required this.isClosed,
    required this.closedHow,
    required this.nextDueDate,
    this.fullInstallmentAmount,
    this.skippedMonths = const <String>[],
  });

  /// The month of installment [index] (0-based), skipped months stepped over.
  String installmentMonthAt(int index) => loanInstallmentMonthAt(
        firstEmiMonth: firstEmiMonth,
        index: index,
        cycleMonths: cycleMonths,
        skippedMonths: skippedMonths,
      );

  /// This loan as one view counts it (`V3.15e`): [part] gives that view's
  /// share of an amount, so the money figures are its part; null when the
  /// view does not show the loan. The schedule (months, EMIs left) is the
  /// loan's own.
  LoanSummaryItem? inView(V3CommitmentShare part) {
    final emi = part(subscription, installmentAmount);
    if (!emi.shows) return null;
    if (!emi.isPart) return this;
    double p(double v) => part(subscription, v).amount;
    return LoanSummaryItem(
      subscription: subscription,
      loanType: loanType,
      markedHow: markedHow,
      whoPays: whoPays,
      lender: lender,
      dueDay: dueDay,
      cycleMonths: cycleMonths,
      firstEmiMonth: firstEmiMonth,
      endMonth: endMonth,
      loanFreeMonth: loanFreeMonth,
      totalInstallments: totalInstallments,
      paidInstallments: paidInstallments,
      leftInstallments: leftInstallments,
      installmentAmount: emi.amount,
      monthlyEmi: p(monthlyEmi),
      leftToPay: p(leftToPay),
      paidSoFar: p(paidSoFar),
      totalPayable: p(totalPayable),
      effectiveInterestRate: effectiveInterestRate,
      isNoCost: isNoCost,
      isClosed: isClosed,
      closedHow: closedHow,
      nextDueDate: nextDueDate,
      fullInstallmentAmount: installmentAmount,
      skippedMonths: skippedMonths,
    );
  }

  /// A joint loan in a person's view says its part (`V3.15e`, change log 16):
  /// "Half of ₹9,000", or "60% of ₹9,000" for a legacy custom split. Null when
  /// the row is the whole loan.
  String? get viewPartLabel {
    final full = fullInstallmentAmount;
    if (full == null) return null;
    final fullPaise = moneyAmountInPaise(full);
    if (fullPaise <= 0) return null;
    final partPaise = moneyAmountInPaise(installmentAmount);
    final isHalf = (partPaise * 2 - fullPaise).abs() <= 1;
    final part = isHalf ? 'Half' : '${(partPaise * 100 / fullPaise).round()}%';
    return '$part of ₹${formatCoveAmount(full)}';
  }

  bool get isRunning => !isClosed && leftInstallments > 0;
  bool get hasInterestRate => effectiveInterestRate != null;

  double get paidBackFraction => totalPayable > 0
      ? (1.0 - leftToPay / totalPayable).clamp(0.0, 1.0)
      : 1.0;

  int get paidBackPercent =>
      (paidBackFraction * 100.0 + 0.5 + 1e-11).floor().clamp(0, 100);

  String get loanTypeLabel => formatLoanTypeSingular(loanType);

  /// `"Cred · Bank loan"` (`486:16944` All loans subtitle).
  String get lenderThenTypeSubtitle {
    final clean = lender?.trim();
    return (clean != null && clean.isNotEmpty)
        ? '$clean · $loanTypeLabel'
        : loanTypeLabel;
  }

  /// `"Merchant EMI · Bajaj Finserv"` (`486:16921` Loans overview Coming up subtitle).
  String get typeThenLenderSubtitle {
    final clean = lender?.trim();
    return (clean != null && clean.isNotEmpty)
        ? '$loanTypeLabel · $clean'
        : loanTypeLabel;
  }

  String get endMonthLabel => formatShortLoanMonthYear(endMonth);
  String get loanFreeMonthLabel => formatShortLoanMonthYear(loanFreeMonth);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanSummaryItem &&
          subscription.id == other.subscription.id &&
          loanType == other.loanType &&
          markedHow == other.markedHow &&
          whoPays == other.whoPays &&
          lender == other.lender &&
          dueDay == other.dueDay &&
          firstEmiMonth == other.firstEmiMonth &&
          endMonth == other.endMonth &&
          loanFreeMonth == other.loanFreeMonth &&
          listEquals(skippedMonths, other.skippedMonths) &&
          totalInstallments == other.totalInstallments &&
          paidInstallments == other.paidInstallments &&
          leftInstallments == other.leftInstallments &&
          areSameMoneyAmounts(installmentAmount, other.installmentAmount) &&
          areSameMoneyAmounts(leftToPay, other.leftToPay) &&
          effectiveInterestRate == other.effectiveInterestRate &&
          isNoCost == other.isNoCost &&
          isClosed == other.isClosed &&
          closedHow == other.closedHow &&
          nextDueDate == other.nextDueDate &&
          fullInstallmentAmount == other.fullInstallmentAmount;

  @override
  int get hashCode => Object.hash(
        subscription.id,
        loanType,
        markedHow,
        whoPays,
        lender,
        dueDay,
        firstEmiMonth,
        endMonth,
        loanFreeMonth,
        totalInstallments,
        paidInstallments,
        leftInstallments,
        moneyAmountInPaise(installmentAmount),
        moneyAmountInPaise(leftToPay),
        effectiveInterestRate,
        isNoCost,
        isClosed,
        closedHow,
        nextDueDate,
      );
}

/// Evaluates a single loan [subscription] into a [LoanSummaryItem], returning
/// `null` if [subscription] is not a loan (e.g. a bill, subscription, or savings
/// commitment).
LoanSummaryItem? computeLoanSummaryItem({
  required LocalSubscription subscription,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  required DateTime now,
  Duration? timeZoneOffset,
  String? homeCreatorId,
}) {
  final kind = resolveEffectiveCommitmentKind(
    subscription,
    homeCreatorId: homeCreatorId,
  );
  if (kind != CommitmentKind.loan) return null;

  final today = resolveCommitmentToday(now, timeZoneOffset: timeZoneOffset);
  final zonedBilling = alignCommitmentDateZone(
    subscription.nextBillingDate,
    now: now,
    timeZoneOffset: timeZoneOffset,
  );
  final normalizedBilling = DateTime(
    zonedBilling.year,
    zonedBilling.month,
    zonedBilling.day,
  );
  final normalizedSub =
      subscription.copyWith(nextBillingDate: normalizedBilling);

  final subPayments = payments
      .where((p) => p.subscriptionId == subscription.id)
      .toList(growable: false);

  final closedHow = CommitmentClosedHow.tryFromWire(subscription.closedHow);
  final isClosed =
      !subscription.isActive || subscription.closedAt != null || closedHow != null;

  final cycleMonths = getBillingCycleMonths(subscription.billingCycle);
  final dueDay = (subscription.dueDay ?? normalizedBilling.day).clamp(1, 31);
  final loanType =
      resolveEffectiveLoanType(subscription) ?? CommitmentLoanType.bank;
  final markedHow = resolveEffectiveMarkedHow(subscription);
  final whoPays = resolveEffectiveWhoPays(
    subscription,
    homeCreatorId: homeCreatorId,
  );
  final rawLender = (subscription.lender ?? subscription.financedThrough)?.trim();
  final cleanLender =
      (rawLender != null && rawLender.isNotEmpty) ? rawLender : null;

  // Legacy un-backfilled compatibility (`firstEmiMonth == null && subPayments.isEmpty`):
  // keeps the loan-free month and EMIs left exactly as the Phase 1–3 fixtures show them.
  final LoanEmiScheduleSummary schedule;
  if (subscription.firstEmiMonth == null && subPayments.isEmpty) {
    final prog = normalizedSub.emiProgress;
    final total = math.max(
      1,
      subscription.totalInstallments ?? prog?.totalInstallments ?? 1,
    );
    final paid = closedHow == CommitmentClosedHow.paidOff
        ? total
        : (subscription.paidInstallments ?? prog?.paidInstallments ?? 0)
            .clamp(0, total);
    final rem = (total - paid).clamp(0, total);

    // In legacy v2 fixtures (`V3MoneyFixtures`), `nextBillingDate + (rem - 1)`
    // represents `lastInstalmentMonth` / `loanFreeDate` (`Aug 2029`) directly,
    // the same on every day of the month.
    final nextMonthKey = formatCommitmentMonthKey(normalizedBilling);
    final legacyFreeMonth = rem > 0
        ? addCommitmentMonths(nextMonthKey, (rem - 1) * cycleMonths)
        : nextMonthKey;
    final legacyEndMonth = addCommitmentMonths(legacyFreeMonth, -1);
    final legacyFirstMonth =
        addCommitmentMonths(legacyEndMonth, -(total - 1) * cycleMonths);

    schedule = LoanEmiScheduleSummary(
      firstEmiMonth: legacyFirstMonth,
      endMonth: legacyEndMonth,
      loanFreeMonth: legacyFreeMonth,
      totalInstallments: total,
      paidInstallments: paid,
      leftInstallments: rem,
    );
  } else {
    final effPayments = effectivePaymentsForLoan(
      subscription: normalizedSub,
      explicitPayments: subPayments,
      now: now,
      timeZoneOffset: timeZoneOffset,
    );
    final resolved = resolveSubscriptionLoanSchedule(
      normalizedSub,
      today: today,
      payments: effPayments,
    );
    if (resolved == null) return null;
    schedule = resolved;
  }

  final emiPaise = moneyAmountInPaise(subscription.amount);
  final monthlyPaise = cycleMonths <= 1
      ? emiPaise
      : ((emiPaise / cycleMonths) + 0.5 + 1e-11).floor();

  final effectiveLeft = isClosed ? 0 : schedule.leftInstallments;
  final leftPaise = emiPaise * effectiveLeft;
  final paidPaise = emiPaise * schedule.paidInstallments;
  final totalPaise = emiPaise * schedule.totalInstallments;

  final interestKind =
      CommitmentInterestKind.tryFromWire(subscription.interestKind);
  final isNoCost = interestKind == CommitmentInterestKind.noCost;
  final double? effectiveRate;
  if (subscription.interestRate != null &&
      subscription.interestRate!.isFinite &&
      subscription.interestRate! >= 0) {
    effectiveRate = subscription.interestRate;
  } else if (isNoCost) {
    effectiveRate = 0.0;
  } else {
    effectiveRate = null;
  }

  DateTime? nextDueDate;
  if (!isClosed && effectiveLeft > 0) {
    final dueItems = evaluateSingleCommitmentDue(
      subscription: normalizedSub,
      now: now,
      payments: subPayments,
      timeZoneOffset: timeZoneOffset,
      homeCreatorId: homeCreatorId,
    );
    final unpaid = dueItems.where((d) => !d.isAutoDue).firstOrNull;
    if (unpaid != null) {
      nextDueDate = unpaid.dueDate;
    } else {
      final firstUnpaidIdx = schedule.paidInstallments.clamp(
        0,
        schedule.totalInstallments - 1,
      );
      final targetM = loanInstallmentMonthAt(
        firstEmiMonth: schedule.firstEmiMonth,
        index: firstUnpaidIdx,
        cycleMonths: cycleMonths,
        skippedMonths: schedule.skippedMonths,
      );
      nextDueDate = resolveCommitmentDueDate(month: targetM, dueDay: dueDay);
    }
  }

  return LoanSummaryItem(
    subscription: subscription,
    loanType: loanType,
    markedHow: markedHow,
    whoPays: whoPays,
    lender: cleanLender,
    dueDay: dueDay,
    cycleMonths: cycleMonths,
    firstEmiMonth: schedule.firstEmiMonth,
    endMonth: schedule.endMonth,
    loanFreeMonth: schedule.loanFreeMonth,
    totalInstallments: schedule.totalInstallments,
    paidInstallments: schedule.paidInstallments,
    leftInstallments: effectiveLeft,
    installmentAmount: paiseToRupees(emiPaise),
    monthlyEmi: paiseToRupees(monthlyPaise),
    leftToPay: paiseToRupees(leftPaise),
    paidSoFar: paiseToRupees(paidPaise),
    totalPayable: paiseToRupees(totalPaise),
    effectiveInterestRate: effectiveRate,
    isNoCost: isNoCost,
    isClosed: isClosed || effectiveLeft <= 0,
    closedHow: closedHow,
    nextDueDate: nextDueDate,
    skippedMonths: schedule.skippedMonths,
  );
}

// =============================================================================
// LEFT-TO-PAY CURVE POINTS (`486:16864`, `V3.4b` item 4)
// =============================================================================

/// Single monthly point along the left-to-pay payoff curve (`V3.4b` item 4:
/// monthly from the earliest `firstEmiMonth` to `loanFreeMonth`, `today` marked).
@immutable
class LoanPayoffCurvePoint {
  final int index;

  /// Canonical `'YYYY-MM'` month key.
  final String month;

  /// Remaining balance (`Σ emi × remainingInstallments`) at [month].
  final double balance;

  /// `true` on the point corresponding to the current month (`today`).
  final bool isToday;

  /// `true` on the final loan-free month (`balance == 0`).
  final bool isLoanFree;

  const LoanPayoffCurvePoint({
    required this.index,
    required this.month,
    required this.balance,
    required this.isToday,
    required this.isLoanFree,
  });

  String get shortMonthYearLabel => formatShortLoanMonthYear(month);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanPayoffCurvePoint &&
          index == other.index &&
          month == other.month &&
          areSameMoneyAmounts(balance, other.balance) &&
          isToday == other.isToday &&
          isLoanFree == other.isLoanFree;

  @override
  int get hashCode => Object.hash(
        index,
        month,
        moneyAmountInPaise(balance),
        isToday,
        isLoanFree,
      );
}

/// Complete monthly payoff curve model (`486:16864`, `V3.4b` item 4).
@immutable
class LoanPayoffCurveData {
  final String startMonth;
  final String todayMonth;
  final String loanFreeMonth;
  final int todayIndex;
  final double maxBalance;
  final double todayBalance;
  final List<LoanPayoffCurvePoint> points;

  LoanPayoffCurveData({
    required this.startMonth,
    required this.todayMonth,
    required this.loanFreeMonth,
    required this.todayIndex,
    required this.maxBalance,
    required this.todayBalance,
    required List<LoanPayoffCurvePoint> points,
  }) : points = List<LoanPayoffCurvePoint>.unmodifiable(points);

  const LoanPayoffCurveData.empty({required this.todayMonth})
      : startMonth = todayMonth,
        loanFreeMonth = todayMonth,
        todayIndex = 0,
        maxBalance = 0.0,
        todayBalance = 0.0,
        points = const <LoanPayoffCurvePoint>[];

  bool get hasPoints => points.isNotEmpty;

  /// `"Aug ’25"` / `"Apr ’26"` left foot label.
  String get startLabel => formatShortLoanMonthYear(startMonth);

  /// `"Loan-free · Aug ’29"` right foot label (`486:16864`).
  String get loanFreeFootLabel =>
      'Loan-free · ${formatShortLoanMonthYear(loanFreeMonth)}';

  /// Solid past segment up to and including [todayIndex].
  List<LoanPayoffCurvePoint> get pastPoints => points.isEmpty
      ? const <LoanPayoffCurvePoint>[]
      : points.sublist(0, (todayIndex + 1).clamp(0, points.length));

  /// Dotted future segment starting at [todayIndex] through [loanFreeMonth].
  List<LoanPayoffCurvePoint> get futurePoints => points.isEmpty
      ? const <LoanPayoffCurvePoint>[]
      : points.sublist(todayIndex.clamp(0, points.length - 1));

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanPayoffCurveData &&
          startMonth == other.startMonth &&
          todayMonth == other.todayMonth &&
          loanFreeMonth == other.loanFreeMonth &&
          todayIndex == other.todayIndex &&
          areSameMoneyAmounts(maxBalance, other.maxBalance) &&
          areSameMoneyAmounts(todayBalance, other.todayBalance) &&
          listEquals(points, other.points);

  @override
  int get hashCode => Object.hash(
        startMonth,
        todayMonth,
        loanFreeMonth,
        todayIndex,
        moneyAmountInPaise(maxBalance),
        moneyAmountInPaise(todayBalance),
        Object.hashAll(points),
      );
}

/// Computes the monthly left-to-pay curve from the earliest `firstEmiMonth`
/// across [runningLoans] to the household `loanFreeMonth`, marking [todayMonth]
/// (`V3.4b` item 4).
LoanPayoffCurveData computeLoanPayoffCurve({
  required List<LoanSummaryItem> runningLoans,
  required String todayMonth,
}) {
  parseCommitmentMonthKey(todayMonth);
  final active = runningLoans.where((l) => l.isRunning).toList(growable: false);
  if (active.isEmpty) {
    return LoanPayoffCurveData.empty(todayMonth: todayMonth);
  }

  var earliestStart = active.first.firstEmiMonth;
  var latestFree = active.first.loanFreeMonth;
  for (final loan in active) {
    if (loan.firstEmiMonth.compareTo(earliestStart) < 0) {
      earliestStart = loan.firstEmiMonth;
    }
    if (loan.loanFreeMonth.compareTo(latestFree) > 0) {
      latestFree = loan.loanFreeMonth;
    }
  }

  // Ensure `todayMonth` sits within `[startMonth .. loanFreeMonth]` even when
  // every loan starts in a future month.
  final startMonth =
      todayMonth.compareTo(earliestStart) < 0 ? todayMonth : earliestStart;
  final endFreeMonth =
      todayMonth.compareTo(latestFree) >= 0
          ? addCommitmentMonths(todayMonth, 1)
          : latestFree;

  final totalMonths = commitmentMonthDifference(startMonth, endFreeMonth);
  final todayIdx = commitmentMonthDifference(startMonth, todayMonth)
      .clamp(0, totalMonths);

  final points = <LoanPayoffCurvePoint>[];
  var maxBalPaise = 0;

  // Each loan's unpaid installment months, skipped months stepped over
  // (`V3.16b`), worked out once for the future months below.
  final unpaidMonthsByLoan = <LoanSummaryItem, List<String>>{
    for (final loan in active)
      loan: () {
        final firstUnpaidIdx = (loan.totalInstallments - loan.leftInstallments)
            .clamp(0, loan.totalInstallments);
        if (loan.skippedMonths.isEmpty) {
          return <String>[
            for (var k = firstUnpaidIdx; k < loan.totalInstallments; k++)
              addCommitmentMonths(loan.firstEmiMonth, k * loan.cycleMonths),
          ];
        }
        final all = <String>[];
        final skipped = loan.skippedMonths.toSet();
        var m = loan.firstEmiMonth;
        while (all.length < loan.totalInstallments) {
          if (!skipped.contains(m)) all.add(m);
          m = addCommitmentMonths(m, math.max(1, loan.cycleMonths));
        }
        return all.sublist(firstUnpaidIdx);
      }(),
  };

  for (var i = 0; i <= totalMonths; i++) {
    final m = addCommitmentMonths(startMonth, i);
    var sumPaise = 0;

    if (m == todayMonth) {
      for (final loan in active) {
        sumPaise += moneyAmountInPaise(loan.leftToPay);
      }
    } else if (m.compareTo(todayMonth) < 0) {
      // Past month `< todayMonth`: 0 before `loan.firstEmiMonth`, else
      // remaining installments at the start of month `m` (clamped `>= leftInstallments`).
      for (final loan in active) {
        if (m.compareTo(loan.firstEmiMonth) < 0) continue;
        final elapsedCycles = commitmentMonthDifference(loan.firstEmiMonth, m) ~/
            math.max(1, loan.cycleMonths);
        final remAtMonth = (loan.totalInstallments - elapsedCycles)
            .clamp(loan.leftInstallments, loan.totalInstallments);
        sumPaise += moneyAmountInPaise(loan.installmentAmount) * remAtMonth;
      }
    } else {
      // Future month `> todayMonth`: count unpaid scheduled installments falling
      // in `[m .. loan.endMonth]` (`0` once `m >= loan.loanFreeMonth`).
      for (final loan in active) {
        if (m.compareTo(loan.loanFreeMonth) >= 0) continue;
        var unpaidInOrAfterM = 0;
        for (final schedM in unpaidMonthsByLoan[loan]!) {
          if (schedM.compareTo(m) >= 0) {
            unpaidInOrAfterM += 1;
          }
        }
        sumPaise +=
            moneyAmountInPaise(loan.installmentAmount) * unpaidInOrAfterM;
      }
    }

    if (sumPaise > maxBalPaise) {
      maxBalPaise = sumPaise;
    }

    points.add(
      LoanPayoffCurvePoint(
        index: i,
        month: m,
        balance: paiseToRupees(sumPaise),
        isToday: i == todayIdx,
        isLoanFree: i == totalMonths,
      ),
    );
  }

  return LoanPayoffCurveData(
    startMonth: startMonth,
    todayMonth: todayMonth,
    loanFreeMonth: endFreeMonth,
    todayIndex: todayIdx,
    maxBalance: paiseToRupees(maxBalPaise),
    todayBalance: points[todayIdx].balance,
    points: points,
  );
}

// =============================================================================
// GROUPING, SORTING & TYPE TOTALS (`486:16944`, `V3.4b` item 4)
// =============================================================================

/// Sort / grouping modes on All loans & Close early (`486:17071`, `V3.4b` item 4).
enum LoanSortMode {
  byWho('By who'),
  endsFirst('Ends first'),
  biggest('Biggest');

  final String label;
  const LoanSortMode(this.label);
}

/// Sorts [loans] according to [mode] (`money.js:184` & `486:16944`).
List<LoanSummaryItem> sortLoanItems(
  Iterable<LoanSummaryItem> loans,
  LoanSortMode mode,
) {
  final list = loans.toList(growable: false);
  final indexed = <(int, LoanSummaryItem)>[
    for (var i = 0; i < list.length; i++) (i, list[i]),
  ];
  switch (mode) {
    case LoanSortMode.endsFirst:
      indexed.sort((a, b) {
        final leftCmp = a.$2.leftInstallments.compareTo(b.$2.leftInstallments);
        if (leftCmp != 0) return leftCmp;
        final endCmp = a.$2.endMonth.compareTo(b.$2.endMonth);
        if (endCmp != 0) return endCmp;
        final dueCmp = a.$2.dueDay.compareTo(b.$2.dueDay);
        if (dueCmp != 0) return dueCmp;
        return a.$1.compareTo(b.$1);
      });
    case LoanSortMode.biggest:
    case LoanSortMode.byWho:
      indexed.sort((a, b) {
        final amtCmp = moneyAmountInPaise(b.$2.monthlyEmi)
            .compareTo(moneyAmountInPaise(a.$2.monthlyEmi));
        if (amtCmp != 0) return amtCmp;
        final leftCmp = a.$2.leftInstallments.compareTo(b.$2.leftInstallments);
        if (leftCmp != 0) return leftCmp;
        return a.$1.compareTo(b.$1);
      });
  }
  return List<LoanSummaryItem>.unmodifiable(<LoanSummaryItem>[
    for (final entry in indexed) entry.$2,
  ]);
}

/// Per-person group for `LoanSortMode.byWho` (`"You · 16 · ₹1,14,100 a month"`,
/// `"Ancy · 3 · ₹25,210 a month"` on `486:16944`).
@immutable
class LoanPersonGroup {
  final CommitmentWhoPays who;
  final String label;
  final bool isViewer;
  final int count;
  final double monthlyTotal;
  final double leftToPayTotal;
  final List<LoanSummaryItem> loans;

  LoanPersonGroup({
    required this.who,
    required this.label,
    required this.isViewer,
    required this.count,
    required this.monthlyTotal,
    required this.leftToPayTotal,
    required List<LoanSummaryItem> loans,
  }) : loans = List<LoanSummaryItem>.unmodifiable(loans);

  /// `"You · 16"` / `"Ancy · 3"`.
  String get titleWithCount => '$label · $count';

  /// `"₹1,14,100 a month"` (`486:17080`).
  String formatMonthlyTotalLabel({String currencySymbol = '₹'}) =>
      '$currencySymbol${formatCoveAmount(monthlyTotal)} a month';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanPersonGroup &&
          who == other.who &&
          label == other.label &&
          isViewer == other.isViewer &&
          count == other.count &&
          areSameMoneyAmounts(monthlyTotal, other.monthlyTotal) &&
          areSameMoneyAmounts(leftToPayTotal, other.leftToPayTotal) &&
          listEquals(loans, other.loans);

  @override
  int get hashCode => Object.hash(
        who,
        label,
        isViewer,
        count,
        moneyAmountInPaise(monthlyTotal),
        moneyAmountInPaise(leftToPayTotal),
        Object.hashAll(loans),
      );
}

/// Groups [runningLoans] by payer (`You` first, then `<partnerLabel>`, plus
/// optional `Shared` if any loan has `whoPays == 'both'`). Empty groups are
/// omitted so `"Ancy's loans only"` renders solely Ancy's group (`V3.4f` item 6).
///
/// A loan's `whoPays` is the household's (`you` = the home creator); the group
/// labelled [viewerLabel] is the one of [viewerRole], so it is "You" only on
/// the viewer's phone (`V3.15a`).
List<LoanPersonGroup> groupLoansByWho(
  Iterable<LoanSummaryItem> runningLoans, {
  String viewerLabel = 'You',
  String partnerLabel = 'Ancy',
  CommitmentWhoPays viewerRole = CommitmentWhoPays.you,
}) {
  final sorted = sortLoanItems(runningLoans, LoanSortMode.byWho);
  final cleanPartner =
      partnerLabel.trim().isNotEmpty ? partnerLabel.trim() : kYourPartner;

  LoanPersonGroup? buildFor(
    CommitmentWhoPays target, {
    required String label,
    required bool isViewer,
  }) {
    final subset =
        sorted.where((l) => l.whoPays == target).toList(growable: false);
    if (subset.isEmpty) return null;
    var mPaise = 0;
    var leftPaise = 0;
    for (final l in subset) {
      mPaise += moneyAmountInPaise(l.monthlyEmi);
      leftPaise += moneyAmountInPaise(l.leftToPay);
    }
    return LoanPersonGroup(
      who: target,
      label: label,
      isViewer: isViewer,
      count: subset.length,
      monthlyTotal: paiseToRupees(mPaise),
      leftToPayTotal: paiseToRupees(leftPaise),
      loans: subset,
    );
  }

  return List<LoanPersonGroup>.unmodifiable(<LoanPersonGroup>[
    ?buildFor(
      whoPaysForViewerRole(CommitmentWhoPays.you, viewerRole),
      label: viewerLabel,
      isViewer: true,
    ),
    ?buildFor(
      whoPaysForViewerRole(CommitmentWhoPays.ancy, viewerRole),
      label: cleanPartner,
      isViewer: false,
    ),
    ?buildFor(CommitmentWhoPays.both, label: 'Both', isViewer: true),
  ]);
}

/// Per-type slice (`MERCHANT EMIS · 4`, `CARD EMIS · 8`, `BANK LOANS · 7` on `486:16960`).
@immutable
class LoanTypeTotal {
  final CommitmentLoanType type;
  final String label;
  final int count;
  final double monthlyTotal;
  final double leftToPayTotal;

  const LoanTypeTotal({
    required this.type,
    required this.label,
    required this.count,
    required this.monthlyTotal,
    required this.leftToPayTotal,
  });

  /// `"Merchant EMIs · 4"` (`V3SplitBars` renders `.toUpperCase()`).
  String get barLabel => '$label · $count';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanTypeTotal &&
          type == other.type &&
          label == other.label &&
          count == other.count &&
          areSameMoneyAmounts(monthlyTotal, other.monthlyTotal) &&
          areSameMoneyAmounts(leftToPayTotal, other.leftToPayTotal);

  @override
  int get hashCode => Object.hash(
        type,
        label,
        count,
        moneyAmountInPaise(monthlyTotal),
        moneyAmountInPaise(leftToPayTotal),
      );
}

/// Breakdown across `Merchant EMIs`, `Card EMIs`, and `Bank loans` for the
/// stacked bars on All loans (`486:16960`, `V3.4b` item 4).
@immutable
class LoanTypeBreakdown {
  final LoanTypeTotal merchantEmis;
  final LoanTypeTotal cardEmis;
  final LoanTypeTotal bankLoans;

  const LoanTypeBreakdown({
    required this.merchantEmis,
    required this.cardEmis,
    required this.bankLoans,
  });

  /// Ordered top-to-bottom matching Figma `486:16960`:
  /// `MERCHANT EMIS · 4` (`₹11.5K`), `CARD EMIS · 8` (`₹29.7K`), `BANK LOANS · 7` (`₹98.1K`).
  List<LoanTypeTotal> get inFrameOrder => <LoanTypeTotal>[
        merchantEmis,
        cardEmis,
        bankLoans,
      ];

  /// Non-zero slices mapped to [V3SplitBarItem] using passing `V3Colors` tokens.
  List<V3SplitBarItem> toSplitBarItems() {
    final candidates = <(LoanTypeTotal, Color, Color)>[
      (merchantEmis, V3Colors.midMark, V3Colors.graphite),
      (cardEmis, V3Colors.graphite, V3Colors.graphite),
      (bankLoans, V3Colors.ink, V3Colors.ink),
    ];
    return <V3SplitBarItem>[
      for (final (slice, barCol, amtCol) in candidates)
        if (slice.count > 0 && moneyAmountInPaise(slice.monthlyTotal) > 0)
          V3SplitBarItem(
            label: slice.barLabel,
            amount: slice.monthlyTotal,
            barColor: barCol,
            ruleColor: barCol,
            amountColor: amtCol,
            labelColor: V3Colors.graphite,
          ),
    ];
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanTypeBreakdown &&
          merchantEmis == other.merchantEmis &&
          cardEmis == other.cardEmis &&
          bankLoans == other.bankLoans;

  @override
  int get hashCode => Object.hash(merchantEmis, cardEmis, bankLoans);
}

LoanTypeBreakdown computeLoanTypeBreakdown(Iterable<LoanSummaryItem> loans) {
  LoanTypeTotal sumFor(CommitmentLoanType type) {
    var count = 0;
    var mPaise = 0;
    var leftPaise = 0;
    for (final loan in loans) {
      if (!loan.isRunning || loan.loanType != type) continue;
      count += 1;
      mPaise += moneyAmountInPaise(loan.monthlyEmi);
      leftPaise += moneyAmountInPaise(loan.leftToPay);
    }
    return LoanTypeTotal(
      type: type,
      label: formatLoanTypePlural(type),
      count: count,
      monthlyTotal: paiseToRupees(mPaise),
      leftToPayTotal: paiseToRupees(leftPaise),
    );
  }

  return LoanTypeBreakdown(
    merchantEmis: sumFor(CommitmentLoanType.merchantEmi),
    cardEmis: sumFor(CommitmentLoanType.cardEmi),
    bankLoans: sumFor(CommitmentLoanType.bank),
  );
}

// =============================================================================
// THE PLAN — PORT OF `loanPlan()` (`wave1.js:15-27`, `486:16881`, `V3.4b` item 5)
// =============================================================================

/// Extra monthly payoff chip options (`486:16900`: `No extra`, `+₹2K`, `+₹5K`, `+₹10K`).
const List<int> kLoanPlanExtraOptions = <int>[0, 2000, 5000, 10000];

/// Payoff ordering strategy (`486:16884`, `486:16888`, `V3.4b` item 5).
enum LoanPlanStrategy {
  /// Smallest balance (`emi * left`) first — works on every loan without rates.
  smallestFirst,

  /// Highest interest rate first — available **only** when every running loan
  /// has an interest rate (or `'no_cost'`).
  costliestFirst,
}

/// Record of when a loan finishes inside [computeLoanPlan] (`wave1.js:23`).
@immutable
class LoanPlanClosure {
  final String id;
  final String name;

  /// 1-based simulation step (`m == 1` is `anchorMonth`, e.g. `m == 3` -> `Dec ’26`).
  final int stepMonth;

  /// Canonical `'YYYY-MM'` month in which the loan's final payment falls (`anchorMonth + m - 1`).
  final String closedInMonth;

  /// Freed monthly EMI amount rolled into the pool when `roll == true`.
  final double monthlyEmi;

  const LoanPlanClosure({
    required this.id,
    required this.name,
    required this.stepMonth,
    required this.closedInMonth,
    required this.monthlyEmi,
  });

  /// `"Dec ’26"`.
  String get closedInShortLabel => formatShortLoanMonthYear(closedInMonth);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanPlanClosure &&
          id == other.id &&
          name == other.name &&
          stepMonth == other.stepMonth &&
          closedInMonth == other.closedInMonth &&
          areSameMoneyAmounts(monthlyEmi, other.monthlyEmi);

  @override
  int get hashCode => Object.hash(
        id,
        name,
        stepMonth,
        closedInMonth,
        moneyAmountInPaise(monthlyEmi),
      );
}

/// Single deterministic simulation result from [computeLoanPlan] (`V3.4b` item 5).
@immutable
class LoanPlanSimulation {
  final LoanPlanStrategy strategy;
  final bool roll;
  final double extraPerMonth;

  /// Total monthly steps until all loan balances hit `0` (`34` baseline, `17` rolled).
  final int months;

  /// Canonical `'YYYY-MM'` loan-free month (`anchorMonth + months`, e.g. `'2028-03'` = `Mar ’28`).
  final String loanFreeMonth;

  /// Ordered list of loans as they close during the simulation.
  final List<LoanPlanClosure> closes;

  LoanPlanSimulation({
    required this.strategy,
    required this.roll,
    required this.extraPerMonth,
    required this.months,
    required this.loanFreeMonth,
    required List<LoanPlanClosure> closes,
  }) : closes = List<LoanPlanClosure>.unmodifiable(closes);

  LoanPlanClosure? get firstClosed => closes.firstOrNull;

  /// `"Mar ’28"` (`486:16895`).
  String get loanFreeShortLabel => formatShortLoanMonthYear(loanFreeMonth);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanPlanSimulation &&
          strategy == other.strategy &&
          roll == other.roll &&
          areSameMoneyAmounts(extraPerMonth, other.extraPerMonth) &&
          months == other.months &&
          loanFreeMonth == other.loanFreeMonth &&
          listEquals(closes, other.closes);

  @override
  int get hashCode => Object.hash(
        strategy,
        roll,
        moneyAmountInPaise(extraPerMonth),
        months,
        loanFreeMonth,
        Object.hashAll(closes),
      );
}

class _SimLoanState {
  final String id;
  final String name;
  final int orderIndex;
  final int amtPaise;
  final double? rate;

  /// Months this loan's EMI is skipped (`V3.16b`): no EMI that month.
  final Set<String> skippedMonths;
  int balPaise;
  int? doneStep;

  _SimLoanState({
    required this.id,
    required this.name,
    required this.orderIndex,
    required this.amtPaise,
    required this.balPaise,
    required this.rate,
    required this.skippedMonths,
  });
}

/// Returns `true` when [runningLoans] is non-empty and **every** running loan
/// has an effective interest rate (`interestRate != null` or `interestKind == 'no_cost'`).
bool canUseCostliestFirstPlan(Iterable<LoanSummaryItem> runningLoans) {
  final active = runningLoans.where((l) => l.isRunning).toList(growable: false);
  if (active.isEmpty) return false;
  return active.every((l) => l.hasInterestRate);
}

/// Pure, deterministic port of `loanPlan()` from `wave1.js:15-27` (`V3.4b` item 5):
///
/// - Simulates month-by-month in integer paise so there is zero floating-point drift.
/// - Each step `m`:
///   1. Every loan with `bal > 0` pays `min(amt, bal)`.
///   2. `free = extra + (roll ? pool : 0)` is applied to remaining loans ordered
///      by [strategy] (`smallestFirst`: `bal` ascending; `costliestFirst`:
///      `effectiveInterestRate` descending, tie-breaking by `bal` ascending).
///   3. Any loan whose `bal` reached `0` records `done = m`, appends to `closes`,
///      and (when `roll == true`) adds its `amt` to `pool` for subsequent months!
/// - Throws [StateError] if `strategy == LoanPlanStrategy.costliestFirst` when
///   not every running loan has a rate (callers can inspect [canUseCostliestFirstPlan]
///   or use [computeLoanPlanComparison], which falls back safely).
LoanPlanSimulation computeLoanPlan({
  required Iterable<LoanSummaryItem> runningLoans,
  required String anchorMonth,
  double extra = 0.0,
  bool roll = false,
  LoanPlanStrategy strategy = LoanPlanStrategy.smallestFirst,
}) {
  parseCommitmentMonthKey(anchorMonth);
  final active = runningLoans.where((l) => l.isRunning).toList(growable: false);
  final cleanExtraPaise = math.max(0, moneyAmountInPaise(extra));

  if (active.isEmpty) {
    return LoanPlanSimulation(
      strategy: strategy,
      roll: roll,
      extraPerMonth: paiseToRupees(cleanExtraPaise),
      months: 0,
      loanFreeMonth: anchorMonth,
      closes: const <LoanPlanClosure>[],
    );
  }

  if (strategy == LoanPlanStrategy.costliestFirst &&
      !canUseCostliestFirstPlan(active)) {
    throw StateError(
      'Costliest first requires an interest rate on every running loan.',
    );
  }

  final states = <_SimLoanState>[];
  var maxLeft = 0;
  for (var i = 0; i < active.length; i++) {
    final e = active[i];
    final amtP = moneyAmountInPaise(e.monthlyEmi);
    final balP = moneyAmountInPaise(e.leftToPay);
    if (amtP <= 0 || balP <= 0) continue;
    if (e.leftInstallments > maxLeft) {
      maxLeft = e.leftInstallments;
    }
    states.add(
      _SimLoanState(
        id: e.subscription.id,
        name: e.subscription.name,
        orderIndex: i,
        amtPaise: amtP,
        balPaise: balP,
        rate: e.effectiveInterestRate,
        skippedMonths: e.skippedMonths.toSet(),
      ),
    );
  }

  if (states.isEmpty) {
    return LoanPlanSimulation(
      strategy: strategy,
      roll: roll,
      extraPerMonth: paiseToRupees(cleanExtraPaise),
      months: 0,
      loanFreeMonth: anchorMonth,
      closes: const <LoanPlanClosure>[],
    );
  }

  final maxSteps = math.max(600, maxLeft + 12);
  var m = 0;
  var poolPaise = 0;
  final closes = <LoanPlanClosure>[];

  while (states.any((x) => x.balPaise > 0) && m < maxSteps) {
    m += 1;
    final stepMonth = addCommitmentMonths(anchorMonth, m - 1);
    for (final x in states) {
      // A skipped EMI pays nothing that month, so the loan ends a month later.
      if (x.balPaise > 0 && !x.skippedMonths.contains(stepMonth)) {
        x.balPaise -= math.min(x.amtPaise, x.balPaise);
      }
    }

    var freePaise = cleanExtraPaise + (roll ? poolPaise : 0);
    if (freePaise > 0) {
      final remaining = states.where((x) => x.balPaise > 0).toList();
      remaining.sort((a, b) {
        if (strategy == LoanPlanStrategy.costliestFirst) {
          final rateA = a.rate ?? 0.0;
          final rateB = b.rate ?? 0.0;
          final rateCmp = rateB.compareTo(rateA);
          if (rateCmp != 0) return rateCmp;
        }
        final balCmp = a.balPaise.compareTo(b.balPaise);
        if (balCmp != 0) return balCmp;
        return a.orderIndex.compareTo(b.orderIndex);
      });

      for (final x in remaining) {
        if (freePaise <= 0) break;
        final take = math.min(freePaise, x.balPaise);
        x.balPaise -= take;
        freePaise -= take;
      }
    }

    for (final x in states) {
      if (x.balPaise <= 0 && x.doneStep == null) {
        x.doneStep = m;
        closes.add(
          LoanPlanClosure(
            id: x.id,
            name: x.name,
            stepMonth: m,
            closedInMonth: addCommitmentMonths(anchorMonth, m - 1),
            monthlyEmi: paiseToRupees(x.amtPaise),
          ),
        );
        if (roll) {
          poolPaise += x.amtPaise;
        }
      }
    }
  }

  return LoanPlanSimulation(
    strategy: strategy,
    roll: roll,
    extraPerMonth: paiseToRupees(cleanExtraPaise),
    months: m,
    loanFreeMonth: addCommitmentMonths(anchorMonth, m),
    closes: closes,
  );
}

/// Complete `"Get loan-free sooner"` + `"Pay a bit more"` view
/// model (`486:16881`, `wave1.js:35-58`, `V3.4b` item 5).
@immutable
class LoanPlanComparison {
  /// Requested strategy (`smallestFirst` or `costliestFirst`).
  final LoanPlanStrategy effectiveStrategy;

  /// `true` when every running loan has an interest rate, enabling `Costliest first`.
  final bool canUseCostliestFirst;

  /// Unrolled, zero-extra baseline (`34` months -> `Aug ’29`).
  final LoanPlanSimulation baseline;

  /// Rolled, zero-extra simulation (`17` months -> `Mar ’28`, `17 months sooner`).
  final LoanPlanSimulation rolledNoExtra;

  /// Rolled + [selectedExtra] simulation (`+₹2K`, `+₹5K`, `+₹10K`).
  final LoanPlanSimulation activePlan;

  /// Selected extra monthly payment (`0`, `2000`, `5000`, `10000`, ...).
  final double selectedExtra;

  /// Freed monthly EMI from already-closed loans rolled into the plan via
  /// `"Put it on <NextLoan>"` (`V3.4j` item 4; plan setting only, `0` default).
  final double rolledClosedEmi;

  /// Sum of active monthly EMIs (`₹1,39,310` -> `₹1.39L`).
  final double currentMonthlyEmis;

  /// The loan the extra goes into first (least left), when two or more loans
  /// run (change log 66).
  final LoanPlanExtraTarget? extraTarget;

  const LoanPlanComparison({
    required this.effectiveStrategy,
    required this.canUseCostliestFirst,
    required this.baseline,
    required this.rolledNoExtra,
    required this.activePlan,
    required this.selectedExtra,
    this.rolledClosedEmi = 0.0,
    required this.currentMonthlyEmis,
    this.extraTarget,
  });

  /// Months saved by rolling closed EMIs (`baseline.months - rolledNoExtra.months`, `17`).
  int get rolledMonthsSooner =>
      math.max(0, baseline.months - rolledNoExtra.months);

  /// Additional months saved by [selectedExtra] beyond rolling alone
  /// (`rolledNoExtra.months - activePlan.months`).
  int get extraAdditionalMonthsSooner =>
      math.max(0, rolledNoExtra.months - activePlan.months);

  /// `true` when rolling finished EMIs ends sooner than paying each loan alone
  /// (two or more loans ending apart). One loan has nothing to roll.
  bool get rollsSooner => rolledMonthsSooner > 0;

  /// `"17 months sooner"` (Get loan-free sooner, change log 17).
  String get rolledMonthsSoonerLabel =>
      '$rolledMonthsSooner ${rolledMonthsSooner == 1 ? 'month' : 'months'} sooner';

  /// Shown instead of the date when nothing rolls (`wave1.js` `loansPage`).
  static const String nothingToRollLine =
      'Pay a little more each month and it ends sooner.';

  /// `"When a loan ends, put its EMI into the next one. Same ₹1.39L a month."`
  String formatRolledSamePayLine({String currencySymbol = '₹'}) {
    final totalSamePay = currentMonthlyEmis + math.max(0.0, rolledClosedEmi);
    return 'When a loan ends, put its EMI into the next one. Same '
        '${formatCoveCurrency(totalSamePay, currencySymbol, compact: true)} a month.';
  }

  /// `"+₹2K a month: loan-free Jan ’28, 2 more months sooner."`, or, when the
  /// extra does not move the date, `"+₹5K a month: the last EMI still lands in
  /// Mar ’28."` (change log 66). Null with No extra.
  String? formatExtraImpactLine({String currencySymbol = '₹'}) {
    if (moneyAmountInPaise(selectedExtra) <= 0) return null;
    final extraShort = formatCoveCurrency(
      selectedExtra,
      currencySymbol,
      compact: true,
    );
    final more = extraAdditionalMonthsSooner;
    if (more == 0) {
      return '+$extraShort a month: the last EMI still lands in '
          '${activePlan.loanFreeShortLabel}.';
    }
    final unit = more == 1 ? 'month' : 'months';
    return '+$extraShort a month: loan-free ${activePlan.loanFreeShortLabel}, '
        '$more more $unit sooner.';
  }

  /// `"Put it into Merchant loan first, the least left (₹5,200). It ends in 1
  /// month instead of 4, then its EMI rolls into the next."` (change log 66).
  /// Null with No extra, or when there is no next loan to roll into.
  String? formatWhichLoanLine({String currencySymbol = '₹'}) {
    final t = extraTarget;
    if (t == null || moneyAmountInPaise(selectedExtra) <= 0) return null;
    final left = formatCoveCurrency(t.leftToPay, currencySymbol);
    final unit = t.monthsWithExtra == 1 ? 'month' : 'months';
    return 'Put it into ${t.name} first, the least left ($left). '
        'It ends in ${t.monthsWithExtra} $unit instead of '
        '${t.monthsWithoutExtra}, then its EMI rolls into the next.';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanPlanComparison &&
          effectiveStrategy == other.effectiveStrategy &&
          canUseCostliestFirst == other.canUseCostliestFirst &&
          baseline == other.baseline &&
          rolledNoExtra == other.rolledNoExtra &&
          activePlan == other.activePlan &&
          areSameMoneyAmounts(selectedExtra, other.selectedExtra) &&
          areSameMoneyAmounts(rolledClosedEmi, other.rolledClosedEmi) &&
          areSameMoneyAmounts(currentMonthlyEmis, other.currentMonthlyEmis) &&
          extraTarget == other.extraTarget;

  @override
  int get hashCode => Object.hash(
        effectiveStrategy,
        canUseCostliestFirst,
        baseline,
        rolledNoExtra,
        activePlan,
        moneyAmountInPaise(selectedExtra),
        moneyAmountInPaise(rolledClosedEmi),
        moneyAmountInPaise(currentMonthlyEmis),
        extraTarget,
      );
}

/// The loan with least left, where Pay a bit more goes first (change log 66).
@immutable
class LoanPlanExtraTarget {
  final String id;
  final String name;
  final double leftToPay;

  /// Months until it ends with no extra (the rolled plan).
  final int monthsWithoutExtra;

  /// Months until it ends with the picked extra.
  final int monthsWithExtra;

  const LoanPlanExtraTarget({
    required this.id,
    required this.name,
    required this.leftToPay,
    required this.monthsWithoutExtra,
    required this.monthsWithExtra,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanPlanExtraTarget &&
          id == other.id &&
          name == other.name &&
          areSameMoneyAmounts(leftToPay, other.leftToPay) &&
          monthsWithoutExtra == other.monthsWithoutExtra &&
          monthsWithExtra == other.monthsWithExtra;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        moneyAmountInPaise(leftToPay),
        monthsWithoutExtra,
        monthsWithExtra,
      );
}


/// Computes [LoanPlanComparison] (`V3.4b` item 5), falling back to
/// [LoanPlanStrategy.smallestFirst] whenever [preferredStrategy] is
/// [LoanPlanStrategy.costliestFirst] and not all running loans have a rate.
LoanPlanComparison computeLoanPlanComparison({
  required Iterable<LoanSummaryItem> runningLoans,
  required String anchorMonth,
  LoanPlanStrategy preferredStrategy = LoanPlanStrategy.smallestFirst,
  double selectedExtra = 0.0,
  double rolledClosedEmi = 0.0,
}) {
  final active = runningLoans.where((l) => l.isRunning).toList(growable: false);
  final costliestAvailable = canUseCostliestFirstPlan(active);
  final strategy =
      (preferredStrategy == LoanPlanStrategy.costliestFirst && costliestAvailable)
          ? LoanPlanStrategy.costliestFirst
          : LoanPlanStrategy.smallestFirst;

  var monthlyPaise = 0;
  for (final l in active) {
    monthlyPaise += moneyAmountInPaise(l.monthlyEmi);
  }

  final cleanRolled = math.max(0.0, rolledClosedEmi);
  final cleanExtra = math.max(0.0, selectedExtra);

  final baseline = computeLoanPlan(
    runningLoans: active,
    anchorMonth: anchorMonth,
    extra: 0.0,
    roll: false,
    strategy: strategy,
  );
  final rolled = computeLoanPlan(
    runningLoans: active,
    anchorMonth: anchorMonth,
    extra: cleanRolled,
    roll: true,
    strategy: strategy,
  );
  final withExtra = moneyAmountInPaise(cleanExtra) == 0
      ? rolled
      : computeLoanPlan(
          runningLoans: active,
          anchorMonth: anchorMonth,
          extra: cleanRolled + cleanExtra,
          roll: true,
          strategy: strategy,
        );

  LoanPlanExtraTarget? extraTarget;
  final payable = active
      .where((l) =>
          moneyAmountInPaise(l.monthlyEmi) > 0 &&
          moneyAmountInPaise(l.leftToPay) > 0)
      .toList(growable: false);
  if (payable.length > 1 && moneyAmountInPaise(cleanExtra) > 0) {
    // Least left first, the order the plan pays extra in (ties keep list order).
    var t = payable.first;
    for (final l in payable.skip(1)) {
      if (moneyAmountInPaise(l.leftToPay) < moneyAmountInPaise(t.leftToPay)) {
        t = l;
      }
    }
    int? closeStep(LoanPlanSimulation sim) => sim.closes
        .where((c) => c.id == t.subscription.id)
        .firstOrNull
        ?.stepMonth;
    final before = closeStep(rolled);
    final after = closeStep(withExtra);
    if (before != null && after != null) {
      extraTarget = LoanPlanExtraTarget(
        id: t.subscription.id,
        name: t.subscription.name,
        leftToPay: t.leftToPay,
        monthsWithoutExtra: before,
        monthsWithExtra: after,
      );
    }
  }

  return LoanPlanComparison(
    effectiveStrategy: strategy,
    canUseCostliestFirst: costliestAvailable,

    baseline: baseline,
    rolledNoExtra: rolled,
    activePlan: withExtra,
    selectedExtra: paiseToRupees(moneyAmountInPaise(cleanExtra)),
    rolledClosedEmi: paiseToRupees(moneyAmountInPaise(cleanRolled)),
    currentMonthlyEmis: paiseToRupees(monthlyPaise),
    extraTarget: extraTarget,
  );
}

// =============================================================================
// CLOSE EARLY MATHS (`486:19439`, `V3.4b` item 6)
// =============================================================================

/// Worked-out summary for a picked set of loans on Close early (`486:19439`,
/// `V3.4b` item 6).
@immutable
class CloseEarlySummary {
  final List<LoanSummaryItem> pickedLoans;
  final List<LoanSummaryItem> remainingLoans;

  /// Sum of monthly EMIs freed (`₹12,000` in `"₹12,000 more in hand every month"`).
  final double moreInHandPerMonth;

  /// Freed EMIs over the next 12 months (`₹1,44,000` in `"OVER THE NEXT
  /// YEAR"`): each loan's monthly EMI × `min(12, months left)` (`V3.16i`).
  final double overNextYear;

  /// The payoff across [pickedLoans] (`₹2,03,802` in `"TO CLOSE THEM NOW"`,
  /// change log 77): what's left on each loan without the interest still to
  /// come ([loanPayoffNow]).
  final double toCloseNow;

  /// Interest still to come on [pickedLoans] that closing now skips
  /// (`"INTEREST YOU SKIP"`, change log 77): `Σ (EMI × left − payoff)`.
  final double interestSkipped;

  /// Picked loans with a rate above 0 (they carry interest).
  final int pickedWithRateCount;

  /// Picked loans that are no-cost (or 0% a year): no interest to save.
  final int pickedNoCostCount;

  /// Picked loans with no rate added: they add no interest (never a guessed
  /// rate) and their payoff is what's left on them.
  final int pickedNoRateCount;

  /// Remaining monthly EMIs after closing [pickedLoans] (`₹1,27,310` on `486:19708`).
  final double remainingMonthlyEmis;

  /// Remaining left-to-pay balance after closing [pickedLoans] (`₹21,20,098` -> `₹21.2L`).
  final double remainingLeftToPay;

  /// New household loan-free `'YYYY-MM'` month after closing [pickedLoans] (`null` when loan-free now!).
  final String? newLoanFreeMonth;

  final LoanShareOfPay previousShareOfPay;
  final LoanShareOfPay newShareOfPay;

  CloseEarlySummary({
    required List<LoanSummaryItem> pickedLoans,
    required List<LoanSummaryItem> remainingLoans,
    required this.moreInHandPerMonth,
    required this.overNextYear,
    required this.toCloseNow,
    this.interestSkipped = 0.0,
    this.pickedWithRateCount = 0,
    this.pickedNoCostCount = 0,
    this.pickedNoRateCount = 0,
    required this.remainingMonthlyEmis,
    required this.remainingLeftToPay,
    required this.newLoanFreeMonth,
    required this.previousShareOfPay,
    required this.newShareOfPay,
  })  : pickedLoans = List<LoanSummaryItem>.unmodifiable(pickedLoans),
        remainingLoans = List<LoanSummaryItem>.unmodifiable(remainingLoans);

  int get pickedCount => pickedLoans.length;
  int get remainingCount => remainingLoans.length;
  bool get closesAllLoans => pickedCount > 0 && remainingLoans.isEmpty;

  /// `"IF YOU CLOSE THESE 3"` / `"IF YOU CLOSE THIS 1"` / `"IF YOU CLOSE NOTHING"`.
  String get cardCapsHeader {
    if (pickedCount == 0) return 'IF YOU CLOSE NOTHING';
    if (pickedCount == 1) return 'IF YOU CLOSE THIS 1';
    return 'IF YOU CLOSE THESE $pickedCount';
  }

  /// `"Mark 3 as closed"` (`486:19439`).
  String get markClosedButtonLabel => 'Mark $pickedCount as closed';

  /// The line under `"INTEREST YOU SKIP"` (change log 77, `wave11.js`).
  String get interestLine {
    const rates = ' Rates are what you added on each loan.';
    final noCost = pickedNoCostCount == 0
        ? ''
        : ' $pickedNoCostCount of these '
            '${pickedNoCostCount == 1 ? 'is a no-cost EMI' : 'are no-cost EMIs'}'
            ': no interest to save there.';
    // NO-FRAME: a picked loan with no rate added (PROPOSED, V3.16i).
    final noRate = pickedNoRateCount == 0
        ? ''
        : ' $pickedNoRateCount of these '
            '${pickedNoRateCount == 1 ? 'has' : 'have'}'
            ' no rate added: Cove counts no interest there.';
    if (pickedCount > 0 &&
        pickedWithRateCount == 0 &&
        pickedNoRateCount == 0) {
      return 'These are no-cost EMIs, so closing them saves no interest. '
          'It frees the money each month.$rates';
    }
    if (pickedCount > 0 && pickedWithRateCount == 0) {
      return '${'$noCost$noRate'.trimLeft()} It frees the money each month.'
          '$rates';
    }
    return 'Closing now pays what\'s left on the loan, not the interest still '
        'to come.$noCost$noRate$rates';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CloseEarlySummary &&
          listEquals(pickedLoans, other.pickedLoans) &&
          listEquals(remainingLoans, other.remainingLoans) &&
          areSameMoneyAmounts(moreInHandPerMonth, other.moreInHandPerMonth) &&
          areSameMoneyAmounts(overNextYear, other.overNextYear) &&
          areSameMoneyAmounts(toCloseNow, other.toCloseNow) &&
          areSameMoneyAmounts(interestSkipped, other.interestSkipped) &&
          pickedWithRateCount == other.pickedWithRateCount &&
          pickedNoCostCount == other.pickedNoCostCount &&
          pickedNoRateCount == other.pickedNoRateCount &&
          areSameMoneyAmounts(
            remainingMonthlyEmis,
            other.remainingMonthlyEmis,
          ) &&
          areSameMoneyAmounts(remainingLeftToPay, other.remainingLeftToPay) &&
          newLoanFreeMonth == other.newLoanFreeMonth &&
          previousShareOfPay == other.previousShareOfPay &&
          newShareOfPay == other.newShareOfPay;

  @override
  int get hashCode => Object.hash(
        Object.hashAll(pickedLoans),
        Object.hashAll(remainingLoans),
        moneyAmountInPaise(moreInHandPerMonth),
        moneyAmountInPaise(overNextYear),
        moneyAmountInPaise(toCloseNow),
        moneyAmountInPaise(interestSkipped),
        Object.hash(pickedWithRateCount, pickedNoCostCount, pickedNoRateCount),
        moneyAmountInPaise(remainingMonthlyEmis),
        moneyAmountInPaise(remainingLeftToPay),
        newLoanFreeMonth,
        previousShareOfPay,
        newShareOfPay,
      );
}

/// What it costs to close [loan] now (change log 77, `wave11.js`
/// `emiPrincipal`): the present value of the EMIs left at the loan's own
/// yearly rate, `P = A × (1 − (1 + i)^−n) / i`, where `A` is the instalment,
/// `n` the instalments left and `i = rate / 100 × cycleMonths / 12`. A no-cost
/// loan, a 0% loan, or a loan with no rate added pays what's left (`A × n`):
/// Cove never guesses a rate.
double loanPayoffNow(LoanSummaryItem loan) {
  final n = loan.leftInstallments;
  if (n <= 0) return 0.0;
  final left = paiseToRupees(moneyAmountInPaise(loan.installmentAmount) * n);
  final rate = loan.effectiveInterestRate;
  if (loan.isNoCost || rate == null || !rate.isFinite || rate <= 0) {
    return left;
  }
  final i = rate / 100.0 * loan.cycleMonths / 12.0;
  final p = loan.installmentAmount * (1 - math.pow(1 + i, -n)) / i;
  return math.min(left, p.roundToDouble());
}

/// Interest still to come on [loan] (`A × n − payoff`, change log 77).
double loanInterestLeft(LoanSummaryItem loan) =>
    paiseToRupees(
      moneyAmountInPaise(loan.installmentAmount) * loan.leftInstallments -
          moneyAmountInPaise(loanPayoffNow(loan)),
    );

/// Pure calculation of [CloseEarlySummary] (`V3.4b` item 6).
CloseEarlySummary computeCloseEarlySummary({
  required Iterable<LoanSummaryItem> runningLoans,
  required Set<String> pickedLoanIds,
  double? regularPay,
}) {
  final active = runningLoans.where((l) => l.isRunning).toList(growable: false);
  final picked = <LoanSummaryItem>[];
  final remaining = <LoanSummaryItem>[];

  var totalMonthlyPaise = 0;
  var pickedMonthlyPaise = 0;
  var pickedCloseNowPaise = 0;
  var pickedYearPaise = 0;
  var interestPaise = 0;
  var withRate = 0;
  var noCost = 0;
  var noRate = 0;
  var remMonthlyPaise = 0;
  var remLeftPaise = 0;
  String? newFreeMonth;

  for (final loan in active) {
    final mP = moneyAmountInPaise(loan.monthlyEmi);
    final lP = moneyAmountInPaise(loan.leftToPay);
    totalMonthlyPaise += mP;
    if (pickedLoanIds.contains(loan.subscription.id)) {
      picked.add(loan);
      pickedMonthlyPaise += mP;
      pickedCloseNowPaise += moneyAmountInPaise(loanPayoffNow(loan));
      interestPaise += moneyAmountInPaise(loanInterestLeft(loan));
      // Over the next year only the months still left are freed.
      final monthsLeft = loan.leftInstallments * loan.cycleMonths;
      pickedYearPaise += mP * math.min(12, monthsLeft);
      final rate = loan.effectiveInterestRate;
      if (loan.isNoCost || rate == 0.0) {
        noCost += 1;
      } else if (rate == null || !rate.isFinite || rate < 0) {
        noRate += 1;
      } else {
        withRate += 1;
      }
    } else {
      remaining.add(loan);
      remMonthlyPaise += mP;
      remLeftPaise += lP;
      if (newFreeMonth == null ||
          loan.loanFreeMonth.compareTo(newFreeMonth) > 0) {
        newFreeMonth = loan.loanFreeMonth;
      }
    }
  }

  final overYearPaise = pickedYearPaise;
  final prevShare = computeLoanShareOfPay(
    monthlyEmis: paiseToRupees(totalMonthlyPaise),
    regularPay: regularPay,
  );
  final nextShare = computeLoanShareOfPay(
    monthlyEmis: paiseToRupees(remMonthlyPaise),
    regularPay: regularPay,
  );

  return CloseEarlySummary(
    pickedLoans: picked,
    remainingLoans: remaining,
    moreInHandPerMonth: paiseToRupees(pickedMonthlyPaise),
    overNextYear: paiseToRupees(overYearPaise),
    toCloseNow: paiseToRupees(pickedCloseNowPaise),
    interestSkipped: paiseToRupees(interestPaise),
    pickedWithRateCount: withRate,
    pickedNoCostCount: noCost,
    pickedNoRateCount: noRate,
    remainingMonthlyEmis: paiseToRupees(remMonthlyPaise),
    remainingLeftToPay: paiseToRupees(remLeftPaise),
    newLoanFreeMonth: newFreeMonth,
    previousShareOfPay: prevShare,
    newShareOfPay: nextShare,
  );
}

// =============================================================================
// HOUSEHOLD LOANS OVERVIEW (`486:16857` & `486:16944`, `V3.4b` item 4)
// =============================================================================

/// Dated `"Coming up"` group on Loans overview (`486:16913`: `"22 OCT · TOMORROW · ₹5,274"`).
@immutable
class LoanComingUpGroup {
  final DateTime dueDate;
  final int daysFromToday;
  final double dayTotal;
  final List<LoanSummaryItem> loans;

  LoanComingUpGroup({
    required this.dueDate,
    required this.daysFromToday,
    required this.dayTotal,
    required List<LoanSummaryItem> loans,
  }) : loans = List<LoanSummaryItem>.unmodifiable(loans);

  String get headerLabel {
    final base =
        '${dueDate.day} ${shortSpendMonthName(dueDate.month).toUpperCase()}';
    if (daysFromToday == 0) return '$base · TODAY';
    if (daysFromToday == 1) return '$base · TOMORROW';
    return base;
  }

  bool get showDayTotal => loans.length > 1;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanComingUpGroup &&
          dueDate == other.dueDate &&
          daysFromToday == other.daysFromToday &&
          areSameMoneyAmounts(dayTotal, other.dayTotal) &&
          listEquals(loans, other.loans);

  @override
  int get hashCode => Object.hash(
        dueDate,
        daysFromToday,
        moneyAmountInPaise(dayTotal),
        Object.hashAll(loans),
      );
}

/// Complete household Loans calculation (`486:16857`, `486:16944`, `V3.4b` items 4 & 5).
@immutable
class LoansOverviewSummary {
  final String todayMonth;
  final List<LoanSummaryItem> runningLoans;
  final List<LoanSummaryItem> closedLoans;

  /// Count of active running loans (`19` in `486:16857`).
  final int activeLoanCount;

  /// Sum of active monthly EMIs (`₹1,39,310` -> `₹1.39L`).
  final double monthlyEmis;

  /// Sum of `emi * left` across active loans (`₹23,28,098` -> `₹23.3L`).
  final double leftToPay;

  /// Sum of `emi * total` across active loans (`₹43,92,507` -> `₹43.9L`).
  final double totalPayable;

  /// `totalPayable - leftToPay`.
  final double paidSoFar;

  /// `1 - leftToPay / totalPayable` (`0.46998...`).
  final double paidBackShare;

  /// Whole-number rounded percentage (`47` in `"Paid back 47%"`).
  final int paidBackPercent;

  /// Latest `endMonth` across active loans (`'2029-07'`, `null` when no loans).
  final String? latestEndMonth;

  /// Household loan-free `'YYYY-MM'` month (`latestEndMonth + 1`, `'2029-08'`, `null` when no loans).
  final String? loanFreeMonth;

  /// Active loan that finishes last (`Wedding loan`, `34` EMIs left).
  final LoanSummaryItem? lastEndingLoan;

  /// Remaining installments on [lastEndingLoan] (`34`).
  final int maxEmisLeft;

  final LoanShareOfPay shareOfPay;
  final LoanPayoffCurveData payoffCurve;
  final LoanTypeBreakdown typeBreakdown;
  final List<LoanPersonGroup> byWhoGroups;
  final List<LoanSummaryItem> sortedLoans;
  final LoanPlanComparison plan;
  final List<LoanComingUpGroup> comingUpGroups;
  final CommitmentEvaluatedItem? oldestMissedLoan;
  final int missedLoanCount;

  /// EMIs skipped in [todayMonth] (`V3.16b`): `"Skipped in December"` at the
  /// foot of Loans. Not counted as due or missed. Earliest due first.
  final List<LoanSkippedItem> skippedItems;

  /// Sum of [skippedItems] (the view's part of a joint loan).
  final double skippedTotal;

  LoansOverviewSummary({
    required this.todayMonth,
    required List<LoanSummaryItem> runningLoans,
    required List<LoanSummaryItem> closedLoans,
    required this.activeLoanCount,
    required this.monthlyEmis,
    required this.leftToPay,
    required this.totalPayable,
    required this.paidSoFar,
    required this.paidBackShare,
    required this.paidBackPercent,
    required this.latestEndMonth,
    required this.loanFreeMonth,
    required this.lastEndingLoan,
    required this.maxEmisLeft,
    required this.shareOfPay,
    required this.payoffCurve,
    required this.typeBreakdown,
    required List<LoanPersonGroup> byWhoGroups,
    required List<LoanSummaryItem> sortedLoans,
    required this.plan,
    required List<LoanComingUpGroup> comingUpGroups,
    required this.oldestMissedLoan,
    required this.missedLoanCount,
    List<LoanSkippedItem> skippedItems = const <LoanSkippedItem>[],
    this.skippedTotal = 0.0,
  })  : skippedItems = List<LoanSkippedItem>.unmodifiable(skippedItems),
        runningLoans = List<LoanSummaryItem>.unmodifiable(runningLoans),
        closedLoans = List<LoanSummaryItem>.unmodifiable(closedLoans),
        byWhoGroups = List<LoanPersonGroup>.unmodifiable(byWhoGroups),
        sortedLoans = List<LoanSummaryItem>.unmodifiable(sortedLoans),
        comingUpGroups = List<LoanComingUpGroup>.unmodifiable(comingUpGroups);

  bool get hasRunningLoans => runningLoans.isNotEmpty;

  /// The same overview with a different sort and a different plan (the
  /// strategy, the extra amount and the EMI rolled on from a closed loan).
  /// Everything else is kept, so a tap on a sort chip or on "Pay a bit more"
  /// does not work out every loan again (about 50 ms with 40 loans and five
  /// years of history, on a desktop).
  LoansOverviewSummary withSortAndPlan({
    required LoanSortMode sortMode,
    required LoanPlanStrategy planStrategy,
    required double selectedExtra,
    required double rolledClosedEmi,
  }) {
    return LoansOverviewSummary(
      todayMonth: todayMonth,
      runningLoans: runningLoans,
      closedLoans: closedLoans,
      activeLoanCount: activeLoanCount,
      monthlyEmis: monthlyEmis,
      leftToPay: leftToPay,
      totalPayable: totalPayable,
      paidSoFar: paidSoFar,
      paidBackShare: paidBackShare,
      paidBackPercent: paidBackPercent,
      latestEndMonth: latestEndMonth,
      loanFreeMonth: loanFreeMonth,
      lastEndingLoan: lastEndingLoan,
      maxEmisLeft: maxEmisLeft,
      shareOfPay: shareOfPay,
      payoffCurve: payoffCurve,
      typeBreakdown: typeBreakdown,
      byWhoGroups: byWhoGroups,
      sortedLoans: sortLoanItems(runningLoans, sortMode),
      plan: computeLoanPlanComparison(
        runningLoans: runningLoans,
        anchorMonth: todayMonth,
        preferredStrategy: planStrategy,
        selectedExtra: selectedExtra,
        rolledClosedEmi: rolledClosedEmi,
      ),
      comingUpGroups: comingUpGroups,
      oldestMissedLoan: oldestMissedLoan,
      missedLoanCount: missedLoanCount,
      skippedItems: skippedItems,
      skippedTotal: skippedTotal,
    );
  }

  DateTime? get loanFreeDate =>
      loanFreeMonth == null ? null : commitmentMonthToDateTime(loanFreeMonth!);

  /// `"Aug ’29"` (`486:16938`).
  String? get loanFreeShortLabel =>
      loanFreeMonth == null ? null : formatShortLoanMonthYear(loanFreeMonth!);

  /// `"Aug 2029"` (`486:16958`).
  String? get loanFreeFullYearLabel =>
      loanFreeMonth == null ? null : formatLoanMonthFullYear(loanFreeMonth!);

  /// `"Wedding loan ends last. 34 EMIs to go."` (`486:16939`).
  String? get endsLastSubtitle {
    final last = lastEndingLoan;
    if (last == null || last.leftInstallments <= 0) return null;
    final n = last.leftInstallments;
    final unit = n == 1 ? 'EMI' : 'EMIs';
    return '${last.subscription.name} ends last. $n $unit to go.';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoansOverviewSummary &&
          todayMonth == other.todayMonth &&
          activeLoanCount == other.activeLoanCount &&
          areSameMoneyAmounts(monthlyEmis, other.monthlyEmis) &&
          areSameMoneyAmounts(leftToPay, other.leftToPay) &&
          areSameMoneyAmounts(totalPayable, other.totalPayable) &&
          paidBackPercent == other.paidBackPercent &&
          loanFreeMonth == other.loanFreeMonth &&
          maxEmisLeft == other.maxEmisLeft &&
          shareOfPay == other.shareOfPay &&
          payoffCurve == other.payoffCurve &&
          typeBreakdown == other.typeBreakdown &&
          listEquals(byWhoGroups, other.byWhoGroups) &&
          listEquals(sortedLoans, other.sortedLoans) &&
          plan == other.plan &&
          listEquals(comingUpGroups, other.comingUpGroups) &&
          oldestMissedLoan == other.oldestMissedLoan &&
          missedLoanCount == other.missedLoanCount &&
          listEquals(skippedItems, other.skippedItems);

  @override
  int get hashCode => Object.hash(
        todayMonth,
        activeLoanCount,
        moneyAmountInPaise(monthlyEmis),
        moneyAmountInPaise(leftToPay),
        moneyAmountInPaise(totalPayable),
        paidBackPercent,
        loanFreeMonth,
        maxEmisLeft,
        shareOfPay,
        payoffCurve,
        typeBreakdown,
        plan,
        oldestMissedLoan,
        missedLoanCount,
      );
}

/// One EMI skipped in the month shown (`V3.16b`).
@immutable
class LoanSkippedItem {
  final LoanSummaryItem loan;
  final String dueOn;

  const LoanSkippedItem({required this.loan, required this.dueOn});

  DateTime get dueDate => parseCommitmentDateKey(dueOn);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanSkippedItem && loan == other.loan && dueOn == other.dueOn;

  @override
  int get hashCode => Object.hash(loan, dueOn);
}

/// Pure calculation of [LoansOverviewSummary] (`V3.4b` items 4, 5 & 7).
LoansOverviewSummary computeLoansOverview({
  required Iterable<LocalSubscription> subscriptions,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  required DateTime now,
  double? regularPay,
  LoanSortMode sortMode = LoanSortMode.byWho,
  LoanPlanStrategy planStrategy = LoanPlanStrategy.smallestFirst,
  double selectedExtra = 0.0,
  double rolledClosedEmi = 0.0,
  String viewerLabel = 'You',
  String partnerLabel = 'Ancy',
  CommitmentWhoPays viewerRole = CommitmentWhoPays.you,
  Duration? timeZoneOffset,
  String? homeCreatorId,
  V3CommitmentShare? share,
}) {
  final today = resolveCommitmentToday(now, timeZoneOffset: timeZoneOffset);
  final todayMonth = formatCommitmentMonthKey(today);
  final subList = subscriptions is List<LocalSubscription>
      ? subscriptions
      : subscriptions.toList(growable: false);
  final payList = payments is List<LocalCommitmentPayment>
      ? payments
      : payments.toList(growable: false);

  final running = <LoanSummaryItem>[];
  final closed = <LoanSummaryItem>[];

  // "Share of your pay" stays the household's in a person's view (`V3.15e`;
  // `V3.15g` replaces the block).
  var householdMonthlyPaise = 0;

  for (final sub in subList) {
    final whole = computeLoanSummaryItem(
      subscription: sub,
      payments: payList,
      now: now,
      timeZoneOffset: timeZoneOffset,
      homeCreatorId: homeCreatorId,
    );
    if (whole == null) continue;
    if (whole.isRunning) {
      householdMonthlyPaise += moneyAmountInPaise(whole.monthlyEmi);
    }
    // A person's view (`V3.15e`): their loans and their part of the joint
    // ones, so loan-free is that person's own date.
    final item = share == null ? whole : whole.inView(share);
    if (item == null) continue;
    if (item.isRunning) {
      running.add(item);
    } else {
      closed.add(item);
    }
  }

  var monthlyPaise = 0;
  var leftPaise = 0;
  var totalPaise = 0;
  var maxLeft = 0;
  String? latestEnd;
  String? latestFree;
  LoanSummaryItem? lastLoan;

  for (final loan in running) {
    monthlyPaise += moneyAmountInPaise(loan.monthlyEmi);
    leftPaise += moneyAmountInPaise(loan.leftToPay);
    totalPaise += moneyAmountInPaise(loan.totalPayable);
    if (loan.leftInstallments > maxLeft) {
      maxLeft = loan.leftInstallments;
    }
    if (latestFree == null ||
        loan.loanFreeMonth.compareTo(latestFree) > 0 ||
        (loan.loanFreeMonth == latestFree &&
            (lastLoan == null ||
                loan.leftInstallments > lastLoan.leftInstallments))) {
      latestEnd = loan.endMonth;
      latestFree = loan.loanFreeMonth;
      lastLoan = loan;
    }
  }

  final paidPaise = math.max(0, totalPaise - leftPaise);
  final paidShare =
      totalPaise > 0 ? (paidPaise / totalPaise).clamp(0.0, 1.0) : 0.0;
  final paidPct = totalPaise > 0
      ? (paidShare * 100.0 + 0.5 + 1e-11).floor().clamp(0, 100)
      : 0;

  final shareOfPay = computeLoanShareOfPay(
    monthlyEmis: paiseToRupees(share == null ? monthlyPaise : householdMonthlyPaise),
    regularPay: regularPay,
  );
  final curve = computeLoanPayoffCurve(
    runningLoans: running,
    todayMonth: todayMonth,
  );
  final typeBreakdown = computeLoanTypeBreakdown(running);
  final byWho = groupLoansByWho(
    running,
    viewerLabel: viewerLabel,
    partnerLabel: partnerLabel,
    viewerRole: viewerRole,
  );
  final sorted = sortLoanItems(running, sortMode);
  final plan = computeLoanPlanComparison(
    runningLoans: running,
    anchorMonth: todayMonth,
    preferredStrategy: planStrategy,
    selectedExtra: selectedExtra,
    rolledClosedEmi: rolledClosedEmi,
  );

  // Coming up in `todayMonth` + shared missed-loan evaluation (`V3.4b` item 7).
  final dueSnapshot = evaluateCommitmentsDueAndMissed(
    subscriptions: subList,
    payments: payList,
    now: now,
    timeZoneOffset: timeZoneOffset,
    homeCreatorId: homeCreatorId,
  );

  final bySubId = <String, LoanSummaryItem>{
    for (final l in running) l.subscription.id: l,
  };
  final comingUpByDay = <DateTime, List<LoanSummaryItem>>{};
  final dayOrder = <DateTime>[];

  for (final ev in dueSnapshot.allDueFromToday) {
    if (!ev.isLoan || ev.month != todayMonth) continue;
    final summary = bySubId[ev.subscription.id];
    if (summary == null) continue;
    if (!comingUpByDay.containsKey(ev.dueDate)) {
      comingUpByDay[ev.dueDate] = <LoanSummaryItem>[];
      dayOrder.add(ev.dueDate);
    }
    comingUpByDay[ev.dueDate]!.add(summary);
  }

  final comingUpGroups = <LoanComingUpGroup>[
    for (final date in dayOrder)
      () {
        final bucket = comingUpByDay[date]!;
        var sumP = 0;
        for (final l in bucket) {
          sumP += moneyAmountInPaise(l.installmentAmount);
        }
        return LoanComingUpGroup(
          dueDate: date,
          daysFromToday: commitmentCalendarDaysBetween(today, date),
          dayTotal: paiseToRupees(sumP),
          loans: bucket,
        );
      }(),
  ];

  // Skipped this month (`V3.16b`).
  final skippedItems = <LoanSkippedItem>[];
  var skippedPaise = 0;
  for (final loan in running) {
    final res = resolveCommitmentPaymentForMonth(
      subscription: loan.subscription,
      month: todayMonth,
      today: today,
      payments: payList,
      homeCreatorId: homeCreatorId,
    );
    if (!res.isSkipped || res.dueOn == null) continue;
    skippedItems.add(LoanSkippedItem(loan: loan, dueOn: res.dueOn!));
    skippedPaise += moneyAmountInPaise(loan.installmentAmount);
  }
  skippedItems.sort((a, b) {
    final c = a.dueOn.compareTo(b.dueOn);
    return c != 0 ? c : a.loan.subscription.id.compareTo(b.loan.subscription.id);
  });

  return LoansOverviewSummary(
    skippedItems: skippedItems,
    skippedTotal: paiseToRupees(skippedPaise),
    todayMonth: todayMonth,
    runningLoans: running,
    closedLoans: closed,
    activeLoanCount: running.length,
    monthlyEmis: paiseToRupees(monthlyPaise),
    leftToPay: paiseToRupees(leftPaise),
    totalPayable: paiseToRupees(totalPaise),
    paidSoFar: paiseToRupees(paidPaise),
    paidBackShare: paidShare,
    paidBackPercent: paidPct,
    latestEndMonth: latestEnd,
    loanFreeMonth: latestFree,
    lastEndingLoan: lastLoan,
    maxEmisLeft: maxLeft,
    shareOfPay: shareOfPay,
    payoffCurve: curve,
    typeBreakdown: typeBreakdown,
    byWhoGroups: byWho,
    sortedLoans: sorted,
    plan: plan,
    comingUpGroups: comingUpGroups,
    oldestMissedLoan: dueSnapshot.oldestMissedLoan,
    missedLoanCount: dueSnapshot.missedLoanCount,
  );
}

// =============================================================================
// CLOSE EARLY SHEET, AFTER-CLOSING CARD & CELEBRATIONS (`V3.4j`)
// =============================================================================

/// Formats `"From November, ₹12,000 more stays with you every month."`
/// (`Figma 486:19704` & `money.js:269`).
String formatCloseEarlyNextMonthLine({
  required DateTime closedOn,
  required double freedMonthlyAmount,
  String currencySymbol = '₹',
}) {
  final nextMonthKey = addCommitmentMonths(formatCommitmentMonthKey(closedOn), 1);
  final parsedNext = parseCommitmentMonthKey(nextMonthKey);
  final nextMonthFull = fullSpendMonthName(parsedNext.month);
  final formattedAmt = formatCoveCurrency(
    freedMonthlyAmount,
    currencySymbol,
    compact: false,
  );
  return 'From $nextMonthFull, $formattedAmt more stays with you every month.';
}

String _stripTrailingEmiSuffix(String rawName) {
  final trimmed = rawName.trim();
  final stripped = trimmed
      .replaceFirst(RegExp(r'\s+EMIs?$', caseSensitive: false), '')
      .trim();
  return stripped.isNotEmpty ? stripped : trimmed;
}

String _joinHumanLoanNames(List<String> names) {
  if (names.isEmpty) return '';
  if (names.length == 1) return names.single;
  if (names.length == 2) return '${names[0]} and ${names[1]}';
  if (names.length == 3) return '${names[0]}, ${names[1]} and ${names[2]}';
  final extra = names.length - 2;
  return '${names[0]}, ${names[1]} and $extra more';
}

/// Post-close confirmation card model on All loans (`Figma 486:19708` /
/// `486:19825` `"3 loans closed"` & `money.js:189`).
@immutable
class JustClosedLoansNotice {
  final List<String> closedIds;
  final List<String> closedNames;
  final double freedMonthlyAmount;
  final DateTime closedOn;
  final String currencySymbol;

  JustClosedLoansNotice({
    required List<String> closedIds,
    required List<String> closedNames,
    required this.freedMonthlyAmount,
    required this.closedOn,
    this.currencySymbol = '₹',
  })  : closedIds = List<String>.unmodifiable(closedIds),
        closedNames = List<String>.unmodifiable(closedNames);

  int get count => closedIds.length;

  /// `"3 loans closed"` / `"1 loan closed"` (`486:19832`).
  String get title => '$count ${count == 1 ? 'loan' : 'loans'} closed';

  /// `"iPhone, Sofa and Watch are off your list. ₹12,000 more stays with you every month from November."`
  /// (`486:19833`).
  String get body {
    final nextMonthKey =
        addCommitmentMonths(formatCommitmentMonthKey(closedOn), 1);
    final nextMonthFull =
        fullSpendMonthName(parseCommitmentMonthKey(nextMonthKey).month);
    final formattedAmt = formatCoveCurrency(
      freedMonthlyAmount,
      currencySymbol,
      compact: false,
    );
    if (closedNames.isEmpty) {
      return '$formattedAmt more stays with you every month from $nextMonthFull.';
    }
    if (closedNames.length == 1) {
      return '${closedNames.single} is off your list. '
          '$formattedAmt more stays with you every month from $nextMonthFull.';
    }
    final shortNames =
        closedNames.map(_stripTrailingEmiSuffix).toList(growable: false);
    final joined = _joinHumanLoanNames(shortNames);
    return '$joined are off your list. '
        '$formattedAmt more stays with you every month from $nextMonthFull.';
  }

  /// Short `3.2 s` toast copy (`"3 loans closed"` / `"iPhone EMI closed"`).
  String get toastMessage =>
      closedNames.length == 1 ? '${closedNames.single} closed' : title;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JustClosedLoansNotice &&
          listEquals(closedIds, other.closedIds) &&
          listEquals(closedNames, other.closedNames) &&
          areSameMoneyAmounts(freedMonthlyAmount, other.freedMonthlyAmount) &&
          closedOn == other.closedOn &&
          currencySymbol == other.currencySymbol;

  @override
  int get hashCode => Object.hash(
        Object.hashAll(closedIds),
        Object.hashAll(closedNames),
        moneyAmountInPaise(freedMonthlyAmount),
        closedOn,
        currencySymbol,
      );
}

/// Worked-out view data for the whole-page `"Loan closed"` celebration
/// (`V3.4j` item 4; Figma `486:21137` & `wave1.js:77-96`).
@immutable
class LoanClosedCelebrationData {
  /// Hero closed loan ID (when several loans close together, the one with the
  /// biggest freed monthly EMI).
  final String closedLoanId;

  final String closedLoanName;

  /// All loan IDs closed in this close action (`1` when single, `N` when batch)
  /// so marking seen marks the entire batch once (`V3.4j` item 4).
  final List<String> allBatchClosedIds;

  /// Canonical `'YYYY-MM'` month in which the loan closed (`'2026-12'`).
  final String closedMonth;

  final int paidInstallments;
  final int totalInstallments;

  /// Freed monthly EMI of the hero loan (`₹3,974` on `486:21147`).
  final double freedMonthlyEmi;

  /// Total monthly EMI freed across all loans closed in this action (equals
  /// [freedMonthlyEmi] when closing 1 loan; equals the batch sum when closing
  /// several together so `"Put it on <NextLoan>"` rolls the full freed amount).
  final double batchFreedMonthlyEmi;

  final String nextLoanId;
  final String nextLoanName;
  final int nextLoanMonthsSooner;
  final int remainingLoanCount;
  final String currencySymbol;

  LoanClosedCelebrationData({
    required this.closedLoanId,
    required this.closedLoanName,
    required List<String> allBatchClosedIds,
    required this.closedMonth,
    required this.paidInstallments,
    required this.totalInstallments,
    required this.freedMonthlyEmi,
    required this.batchFreedMonthlyEmi,
    required this.nextLoanId,
    required this.nextLoanName,
    required this.nextLoanMonthsSooner,
    required this.remainingLoanCount,
    this.currencySymbol = '₹',
  }) : allBatchClosedIds = List<String>.unmodifiable(allBatchClosedIds);

  /// `"LOAN CLOSED · DEC ’26"` (`486:21145`).
  String get eyebrow =>
      'LOAN CLOSED · ${formatShortLoanMonthYear(closedMonth).toUpperCase()}';

  /// `"AC instalment is done"` (`486:21146`).
  String get title => '$closedLoanName is done';

  /// `"12 of 12 EMIs paid. ₹3,974 a month is free now."` (`486:21147`).
  String get proofLine {
    final unit = totalInstallments == 1 ? 'EMI' : 'EMIs';
    final amt = formatCoveCurrency(
      freedMonthlyEmi,
      currencySymbol,
      compact: false,
    );
    return '$paidInstallments of $totalInstallments $unit paid. $amt a month is free now.';
  }

  /// `"Put it on the next loan?"` (`486:21149`).
  String get cardTitle => 'Put it on the next loan?';

  /// `"Merchant loan closes 3 months sooner. Same money, one loan fewer."` (`486:21150`).
  String get cardBody {
    final unit = nextLoanMonthsSooner == 1 ? 'month' : 'months';
    return '$nextLoanName closes $nextLoanMonthsSooner $unit sooner. '
        'Same money, one loan fewer.';
  }

  /// `"Put it on Merchant loan"` (`486:21152`).
  String get putItOnButtonLabel => 'Put it on $nextLoanName';

  /// `"Keep it free"` (`486:21154`).
  String get keepItFreeButtonLabel => 'Keep it free';

  /// `"18 loans left"` (`486:21155`).
  String get remainingLoansLabel =>
      '$remainingLoanCount ${remainingLoanCount == 1 ? 'loan' : 'loans'} left';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanClosedCelebrationData &&
          closedLoanId == other.closedLoanId &&
          closedLoanName == other.closedLoanName &&
          listEquals(allBatchClosedIds, other.allBatchClosedIds) &&
          closedMonth == other.closedMonth &&
          paidInstallments == other.paidInstallments &&
          totalInstallments == other.totalInstallments &&
          areSameMoneyAmounts(freedMonthlyEmi, other.freedMonthlyEmi) &&
          areSameMoneyAmounts(
            batchFreedMonthlyEmi,
            other.batchFreedMonthlyEmi,
          ) &&
          nextLoanId == other.nextLoanId &&
          nextLoanName == other.nextLoanName &&
          nextLoanMonthsSooner == other.nextLoanMonthsSooner &&
          remainingLoanCount == other.remainingLoanCount &&
          currencySymbol == other.currencySymbol;

  @override
  int get hashCode => Object.hash(
        closedLoanId,
        closedLoanName,
        Object.hashAll(allBatchClosedIds),
        closedMonth,
        paidInstallments,
        totalInstallments,
        moneyAmountInPaise(freedMonthlyEmi),
        moneyAmountInPaise(batchFreedMonthlyEmi),
        nextLoanId,
        nextLoanName,
        nextLoanMonthsSooner,
        remainingLoanCount,
        currencySymbol,
      );
}

/// Pure calculation of [LoanClosedCelebrationData] (`V3.4j` item 4):
/// - Returns `null` if [closedLoans] or [remainingRunningLoans] is empty
///   (`remainingRunningLoans.isEmpty` triggers [LoanFreeCelebrationData] instead).
/// - When several loans are closed together, selects the closed loan with the
///   **biggest freed monthly EMI** (`monthlyEmi` descending; tie-breaking by
///   `leftToPay` descending, then original order).
/// - Suggests [nextLoan] according to [planStrategy] (`Smallest first` by
///   `leftToPay` ascending; `Costliest first` by `effectiveInterestRate`
///   descending when every remaining running loan has a rate, else falling back
///   to `Smallest first`).
LoanClosedCelebrationData? computeLoanClosedCelebrationData({
  required Iterable<LoanSummaryItem> closedLoans,
  required Iterable<LoanSummaryItem> remainingRunningLoans,
  required String closedMonth,
  LoanPlanStrategy planStrategy = LoanPlanStrategy.smallestFirst,
  String currencySymbol = '₹',
}) {
  parseCommitmentMonthKey(closedMonth);
  final closedList = closedLoans.toList(growable: false);
  final remaining =
      remainingRunningLoans.where((l) => l.isRunning).toList(growable: false);
  if (closedList.isEmpty || remaining.isEmpty) {
    return null;
  }

  // Pick biggest freed monthly EMI (`V3.4j` item 4).
  var hero = closedList.first;
  var batchFreedPaise = 0;
  for (final c in closedList) {
    final cEmiP = moneyAmountInPaise(c.monthlyEmi);
    batchFreedPaise += cEmiP;
    final heroEmiP = moneyAmountInPaise(hero.monthlyEmi);
    if (cEmiP > heroEmiP ||
        (cEmiP == heroEmiP &&
            moneyAmountInPaise(c.leftToPay) >
                moneyAmountInPaise(hero.leftToPay))) {
      hero = c;
    }
  }

  final useCostliest = planStrategy == LoanPlanStrategy.costliestFirst &&
      canUseCostliestFirstPlan(remaining);
  final indexedRemaining = <(int, LoanSummaryItem)>[
    for (var i = 0; i < remaining.length; i++) (i, remaining[i]),
  ];
  indexedRemaining.sort((a, b) {
    if (useCostliest) {
      final rA = a.$2.effectiveInterestRate ?? 0.0;
      final rB = b.$2.effectiveInterestRate ?? 0.0;
      final rateCmp = rB.compareTo(rA);
      if (rateCmp != 0) return rateCmp;
    }
    final balCmp = moneyAmountInPaise(a.$2.leftToPay)
        .compareTo(moneyAmountInPaise(b.$2.leftToPay));
    if (balCmp != 0) return balCmp;
    return a.$1.compareTo(b.$1);
  });

  final nextLoan = indexedRemaining.first.$2;
  final nextBalPaise = moneyAmountInPaise(nextLoan.leftToPay);
  final nextEmiPaise = moneyAmountInPaise(nextLoan.monthlyEmi);
  final heroEmiPaise = moneyAmountInPaise(hero.monthlyEmi);
  final combinedPacePaise = nextEmiPaise + heroEmiPaise;
  final monthsWithRoll = combinedPacePaise > 0
      ? math.max(1, (nextBalPaise / combinedPacePaise).ceil())
      : nextLoan.leftInstallments;
  final sooner = math.max(1, nextLoan.leftInstallments - monthsWithRoll);

  final effectivePaid = hero.closedHow == CommitmentClosedHow.paidOff
      ? hero.totalInstallments
      : hero.paidInstallments.clamp(0, hero.totalInstallments);

  return LoanClosedCelebrationData(
    closedLoanId: hero.subscription.id,
    closedLoanName: hero.subscription.name,
    allBatchClosedIds: <String>[
      for (final c in closedList) c.subscription.id,
    ],
    closedMonth: closedMonth,
    paidInstallments: effectivePaid,
    totalInstallments: hero.totalInstallments,
    freedMonthlyEmi: hero.monthlyEmi,
    batchFreedMonthlyEmi: paiseToRupees(batchFreedPaise),
    nextLoanId: nextLoan.subscription.id,
    nextLoanName: nextLoan.subscription.name,
    nextLoanMonthsSooner: sooner,
    remainingLoanCount: remaining.length,
    currencySymbol: currencySymbol,
  );
}

/// Monthly compounding projection at `8%` annual rate (`03-rules-and-maths.md:88`
/// & `charts.js:266` `projection(w0, sip, months, rate = 0.08)`):
/// `round(w0 * (1 + r)^m + sip * (((1 + r)^m - 1) / r))`, where `r = annualRate / 12`.
double computeSavingsMonthlyCompounding({
  double initialWorth = 0.0,
  required double monthlySip,
  required int months,
  double annualRate = 0.08,
}) {
  if (months <= 0) return math.max(0.0, initialWorth);
  final w0 = math.max(0.0, initialWorth);
  final sip = math.max(0.0, monthlySip);
  if (annualRate <= 0) {
    return (w0 + sip * months).roundToDouble();
  }
  final r = annualRate / 12.0;
  final factor = math.pow(1.0 + r, months).toDouble();
  final raw = w0 * factor + sip * ((factor - 1.0) / r);
  return (raw + 0.5 + 1e-9).floorToDouble();
}

/// Worked-out view data for the whole-page `"Loan-free"` celebration
/// (`V3.4j` item 5; Figma `486:23646` & `wave3.js:6-11`).
@immutable
class LoanFreeCelebrationData {
  /// Deterministic key across the paid-off loans so the milestone is shown once.
  final String milestoneKey;

  /// Canonical `'YYYY-MM'` month in which the household became loan-free.
  final String closedMonth;

  /// Total count of paid-off / closed household loans (`19` on `486:23657`).
  final int totalLoansPaidOff;

  /// Total monthly EMIs freed across those loans (`₹1,39,310` on `486:23657`).
  final double totalMonthlyFreed;

  /// `round(totalMonthlyFreed / 2)` (`₹69,655` on `486:23660`).
  final double halfMonthlyAmount;

  /// 5-year (`60` months) `8%` compounding projection of [halfMonthlyAmount]
  /// (`₹51,18,030` -> `₹51.2L` on `486:23660`).
  final double fiveYearProjectionAmount;

  /// `true` when at least one savings goal exists (`v3HasSavingsGoalsProvider`,
  /// `V3.6i` item 5), showing the `"Give it a job"` card; `false` leaves the
  /// card out cleanly (`V3.4j` item 5).
  final bool hasGoals;

  final bool hasPartner;
  final String partnerName;
  final String currencySymbol;

  const LoanFreeCelebrationData({
    required this.milestoneKey,
    required this.closedMonth,
    required this.totalLoansPaidOff,
    required this.totalMonthlyFreed,
    required this.halfMonthlyAmount,
    required this.fiveYearProjectionAmount,
    required this.hasGoals,
    this.hasPartner = true,
    this.partnerName = 'Ancy',
    this.currencySymbol = '₹',
  });

  /// `"LOAN-FREE · AUG 2029"` (`486:23655`).
  String get eyebrow =>
      'LOAN-FREE · ${formatLoanMonthFullYear(closedMonth).toUpperCase()}';

  /// `"You’re loan-free"` (`486:23656`).
  String get title => 'You’re loan-free';

  /// `"All 19 loans paid off. ₹1,39,310 a month is yours again."` (`486:23657`).
  String get proofLine {
    final amt = formatCoveCurrency(
      totalMonthlyFreed,
      currencySymbol,
      compact: false,
    );
    if (totalLoansPaidOff <= 1) {
      return '1 loan paid off. $amt a month is yours again.';
    }
    return 'All $totalLoansPaidOff loans paid off. $amt a month is yours again.';
  }

  /// `"Give it a job"` (`486:23659`).
  String get cardTitle => 'Give it a job';

  /// `"Put half, ₹69,655, into savings. In five years that’s about ₹51.2L."` (`486:23660`).
  String get cardBody {
    final halfStr = formatCoveCurrency(
      halfMonthlyAmount,
      currencySymbol,
      compact: false,
    );
    final projShort = formatCoveCurrency(
      fiveYearProjectionAmount,
      currencySymbol,
      compact: true,
    );
    return 'Put half, $halfStr, into savings. In five years that’s about $projShort.';
  }

  /// `"Save half"` (`486:23662`).
  String get saveHalfButtonLabel => 'Save half';

  /// `"Decide on payday"` (`486:23664`).
  String get decideOnPaydayButtonLabel => 'Decide on payday';

  /// `"Ancy sees this too."` (`486:23665`; `null` when `!hasPartner`).
  String? get partnerFootnote {
    if (!hasPartner) return null;
    final clean = partnerName.trim().isNotEmpty ? partnerName.trim() : 'Ancy';
    return '$clean sees this too.';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanFreeCelebrationData &&
          milestoneKey == other.milestoneKey &&
          closedMonth == other.closedMonth &&
          totalLoansPaidOff == other.totalLoansPaidOff &&
          areSameMoneyAmounts(totalMonthlyFreed, other.totalMonthlyFreed) &&
          areSameMoneyAmounts(halfMonthlyAmount, other.halfMonthlyAmount) &&
          areSameMoneyAmounts(
            fiveYearProjectionAmount,
            other.fiveYearProjectionAmount,
          ) &&
          hasGoals == other.hasGoals &&
          hasPartner == other.hasPartner &&
          partnerName == other.partnerName &&
          currencySymbol == other.currencySymbol;

  @override
  int get hashCode => Object.hash(
        milestoneKey,
        closedMonth,
        totalLoansPaidOff,
        moneyAmountInPaise(totalMonthlyFreed),
        moneyAmountInPaise(halfMonthlyAmount),
        moneyAmountInPaise(fiveYearProjectionAmount),
        hasGoals,
        hasPartner,
        partnerName,
        currencySymbol,
      );
}

/// Pure calculation of [LoanFreeCelebrationData] (`V3.4j` item 5), returning
/// `null` if any running loan remains or if [allHouseholdLoans] is empty.
LoanFreeCelebrationData? computeLoanFreeCelebrationData({
  required Iterable<LoanSummaryItem> allHouseholdLoans,
  required String closedMonth,
  required bool hasGoals,
  bool hasPartner = true,
  String partnerName = 'Ancy',
  String currencySymbol = '₹',
}) {
  parseCommitmentMonthKey(closedMonth);
  final loans = allHouseholdLoans.toList(growable: false);
  if (loans.isEmpty || loans.any((l) => l.isRunning)) {
    return null;
  }

  var totalMonthlyPaise = 0;
  final ids = <String>[];
  for (final l in loans) {
    totalMonthlyPaise += moneyAmountInPaise(l.monthlyEmi);
    ids.add(l.subscription.id);
  }
  ids.sort();

  final totalMonthly = paiseToRupees(totalMonthlyPaise);
  final halfWholeRupees = ((totalMonthly / 2.0) + 0.5 + 1e-9).floorToDouble();
  final fiveYear = computeSavingsMonthlyCompounding(
    initialWorth: 0.0,
    monthlySip: halfWholeRupees,
    months: 60,
  );

  return LoanFreeCelebrationData(
    milestoneKey: ids.join(','),
    closedMonth: closedMonth,
    totalLoansPaidOff: loans.length,
    totalMonthlyFreed: totalMonthly,
    halfMonthlyAmount: halfWholeRupees,
    fiveYearProjectionAmount: fiveYear,
    hasGoals: hasGoals,
    hasPartner: hasPartner,
    partnerName: partnerName,
    currencySymbol: currencySymbol,
  );
}
