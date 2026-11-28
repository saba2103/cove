import 'package:flutter/foundation.dart' show immutable;

import '../../core/utils/cove_currency_formatter.dart';
import '../bills/bill_sheet_helpers.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/loans_maths.dart';
import '../money/money_maths.dart';

/// Preset tenure chips (`486:23450` & `486:21484`: `12, 24, 36, 48, 60 months`).
const List<int> kV3LoanTenurePresets = <int>[12, 24, 36, 48, 60];

/// Preset `"EMIS ALREADY PAID"` chips (`486:23450`: `0, 3, 6, 12, 15`).
const List<int> kV3LoanPaidPresets = <int>[0, 3, 6, 12, 15];

/// Toast message after saving edits on a loan (`V3.4h` item 3).
const String kV3LoanEditedToastMessage = 'Changes saved';

/// Tracks whether `EMIS ALREADY PAID` or `First EMI` was edited most recently
/// (`V3.4h` item 1 `"either typed or derived from EMIs already paid, one wins"`).
///
/// Whichever field the user edits most recently is authoritative and derives
/// the companion field live.
enum V3LoanScheduleAuthority {
  emisAlreadyPaid,
  firstEmiMonth,
}

/// Placeholder hint for the `NAME` field per [CommitmentLoanType] (`money.js:290`).
String loanNameHintForType(CommitmentLoanType type) {
  return switch (type) {
    CommitmentLoanType.bank => 'Car loan',
    CommitmentLoanType.cardEmi => 'iPhone EMI',
    CommitmentLoanType.merchantEmi => 'Sofa EMI',
  };
}

/// Placeholder hint for the `LENDER` field per [CommitmentLoanType] (`money.js:293`).
String loanLenderHintForType(CommitmentLoanType type) {
  return switch (type) {
    CommitmentLoanType.bank => 'SBI',
    CommitmentLoanType.cardEmi => 'HDFC card',
    CommitmentLoanType.merchantEmi => 'Bajaj Finserv',
  };
}

/// Formats the `Due on` row value on `V3LoanSheet` (`486:21484` `"10th of every month"`,
/// `486:23450` `"5th of every month"`).
String formatLoanDueOnEveryMonthValue({
  required int dueDay,
  bool lastDay = false,
}) {
  if (lastDay) {
    return 'Last day of every month';
  }
  return '${formatBillOrdinal(dueDay)} of every month';
}

/// Resolves the canonical `'YYYY-MM'` `firstEmiMonth` from [paidCount] and
/// `(dueDay, lastDay)` relative to [today]:
/// `firstEmiMonth = nextUnpaidMonth - paidCount months`.
String deriveFirstEmiMonthFromPaidCount({
  required int paidCount,
  required int dueDay,
  bool lastDay = false,
  required DateTime today,
}) {
  final nextDue = CommitmentsController.computeInitialNextBillingDate(
    anchorLocal: today,
    dueDay: dueDay.clamp(1, 31),
    billingCycle: 'monthly',
    lastDay: lastDay,
  );
  final nextMonthKey = formatCommitmentMonthKey(nextDue);
  return addCommitmentMonths(nextMonthKey, -paidCount.clamp(0, 360));
}

/// Resolves `paidInstallments` (`0..totalInstallments`) from an explicit
/// `'YYYY-MM'` [firstEmiMonth] relative to [today] (`03-rules-and-maths.md`:
/// scheduled months in `[firstEmiMonth .. endMonth]` whose due day has passed).
int derivePaidCountFromFirstEmiMonth({
  required String firstEmiMonth,
  required int totalInstallments,
  required int dueDay,
  bool lastDay = false,
  required DateTime today,
}) {
  final clampedTotal = totalInstallments.clamp(1, 360);
  final schedule = computeLoanEmiSchedule(
    firstEmiMonth: firstEmiMonth,
    totalInstallments: clampedTotal,
    dueDay: dueDay.clamp(1, 31),
    lastDay: lastDay,
    today: today,
  );
  return schedule.paidInstallments;
}

/// Formats the post-save toast for a newly added loan (`money.js:314`:
/// `"<Name> added to Loans"`).
String formatLoanAddedToastMessage(String resolvedName) {
  final clean = resolvedName.trim().isNotEmpty ? resolvedName.trim() : 'Loan';
  return '$clean added to Loans';
}

/// Formats the post-delete toast (`"<Name> deleted"`).
String formatLoanDeletedToastMessage(String name) {
  final clean = name.trim().isNotEmpty ? name.trim() : 'Loan';
  return '$clean deleted';
}

/// Formats an optional rupee value (`Loan amount` / `Bought for`) for display
/// on the `OPTIONAL` rows (`"₹10,00,000"` or `null` -> `"Add"`).
String? formatLoanOptionalCurrencyValue(
  double? value, {
  String currencySymbol = '₹',
}) {
  if (value == null || !value.isFinite || value <= 0) return null;
  return formatCoveCurrency(value, currencySymbol, compact: false);
}

/// Live preview figures rendered in the `"LAST EMI / LEFT TO PAY"` card
/// (`486:21585`), the `"Loan-free in ..."` shift line (`486:21593`), and the
/// `"LOANS, SHARE OF YOUR PAY"` section (`486:23626`).
@immutable
class V3LoanLivePreview {
  final String firstEmiMonth;
  final String endMonth;
  final String loanFreeMonth;

  /// `"Jul 2030"` (`486:21585`).
  final String lastEmiLabel;

  /// `emi × leftCount` (`₹8,30,925` in `486:21585`).
  final double leftToPay;

  final int paidCount;
  final int leftCount;

  /// `"15 paid · 45 left"` (`486:21585`).
  final String progressLine;

  /// `"Loan-free in Aug 2030, not Aug 2029."` (`486:21593`), shown when adding
  /// or editing this loan moves the household's `loanFreeMonth`; `null` when
  /// unchanged or when there were no prior running loans.
  final String? loanFreeShiftLine;

  /// `"27% → 31%"` share-of-pay transition (`486:23626`), or `null` when the
  /// household has no regular pay (`regularPay <= 0`, `V3.3b`).
  final LoanShareOfPayTransition? shareOfPayTransition;

  const V3LoanLivePreview({
    required this.firstEmiMonth,
    required this.endMonth,
    required this.loanFreeMonth,
    required this.lastEmiLabel,
    required this.leftToPay,
    required this.paidCount,
    required this.leftCount,
    required this.progressLine,
    required this.loanFreeShiftLine,
    required this.shareOfPayTransition,
  });
}

/// Computes [V3LoanLivePreview] purely from current form state and household
/// context.
V3LoanLivePreview computeV3LoanLivePreview({
  required double? parsedAmount,
  required int effectiveTenure,
  required int effectivePaid,
  required String firstEmiMonth,
  required List<LoanSummaryItem> existingRunningLoans,
  String? editingLoanId,
  required double? regularPay,
}) {
  final safeTenure = effectiveTenure.clamp(1, 360);
  final safePaid = effectivePaid.clamp(0, safeTenure);
  final leftCount = safeTenure - safePaid;
  final endMonth = addCommitmentMonths(firstEmiMonth, safeTenure - 1);
  final candidateLoanFree = addCommitmentMonths(endMonth, 1);

  final validAmt =
      (parsedAmount != null && parsedAmount.isFinite && parsedAmount > 0)
          ? parsedAmount
          : 0.0;
  final leftToPay =
      paiseToRupees(moneyAmountInPaise(validAmt) * leftCount);

  String? maxLoanFreeOf(Iterable<LoanSummaryItem> items) {
    String? latest;
    for (final item in items) {
      if (item.leftInstallments <= 0 || item.isClosed) continue;
      if (latest == null || item.loanFreeMonth.compareTo(latest) > 0) {
        latest = item.loanFreeMonth;
      }
    }
    return latest;
  }

  final otherLoans = existingRunningLoans
      .where((l) => l.subscription.id != editingLoanId && !l.isClosed)
      .toList(growable: false);

  final beforeLoanFree = editingLoanId != null
      ? maxLoanFreeOf(existingRunningLoans)
      : maxLoanFreeOf(otherLoans);

  String? afterLoanFree = maxLoanFreeOf(otherLoans);
  if (leftCount > 0) {
    if (afterLoanFree == null ||
        candidateLoanFree.compareTo(afterLoanFree) > 0) {
      afterLoanFree = candidateLoanFree;
    }
  }

  String? shiftLine;
  if (beforeLoanFree != null &&
      afterLoanFree != null &&
      afterLoanFree != beforeLoanFree) {
    shiftLine =
        'Loan-free in ${formatLoanMonthFullYear(afterLoanFree)}, '
        'not ${formatLoanMonthFullYear(beforeLoanFree)}.';
  }

  LoanShareOfPayTransition? shareTransition;
  final payPaise = regularPay == null ? 0 : moneyAmountInPaise(regularPay);
  if (payPaise > 0) {
    var otherEmisPaise = 0;
    for (final item in otherLoans) {
      if (item.leftInstallments > 0) {
        otherEmisPaise += moneyAmountInPaise(item.installmentAmount);
      }
    }
    final deltaEmi = leftCount > 0 ? validAmt : 0.0;
    shareTransition = computePendingLoanShareOfPay(
      currentMonthlyEmis: paiseToRupees(otherEmisPaise),
      deltaMonthlyEmi: deltaEmi,
      regularPay: regularPay,
    );
  }

  return V3LoanLivePreview(
    firstEmiMonth: firstEmiMonth,
    endMonth: endMonth,
    loanFreeMonth: candidateLoanFree,
    lastEmiLabel: formatLoanMonthFullYear(endMonth),
    leftToPay: leftToPay,
    paidCount: safePaid,
    leftCount: leftCount,
    progressLine: '$safePaid paid · $leftCount left',
    loanFreeShiftLine: shiftLine,
    shareOfPayTransition: shareTransition,
  );
}

/// Validation result for `V3LoanSheet` (`V3.4h` item 6).
@immutable
class V3LoanFormValidation {
  final double? parsedAmount;
  final String resolvedName;
  final String? cleanLender;
  final int? parsedTenure;
  final int? parsedPaid;
  final int? parsedDueDay;
  final int clampedRemindDays;
  final String? cleanLast4;
  final String? tenureError;
  final String? paidError;
  final String? last4Error;

  const V3LoanFormValidation({
    required this.parsedAmount,
    required this.resolvedName,
    required this.cleanLender,
    required this.parsedTenure,
    required this.parsedPaid,
    required this.parsedDueDay,
    required this.clampedRemindDays,
    required this.cleanLast4,
    this.tenureError,
    this.paidError,
    this.last4Error,
  });

  bool get isValid =>
      parsedAmount != null &&
      parsedAmount! > 0 &&
      resolvedName.isNotEmpty &&
      parsedTenure != null &&
      parsedTenure! >= 1 &&
      parsedTenure! <= 360 &&
      parsedPaid != null &&
      parsedPaid! >= 0 &&
      parsedPaid! <= parsedTenure! &&
      parsedDueDay != null &&
      parsedDueDay! >= 1 &&
      parsedDueDay! <= 31 &&
      tenureError == null &&
      paidError == null &&
      last4Error == null;
}

/// Pure validator for `V3LoanSheet` (`V3.4h` item 6:
/// amount `> 0`; tenure `1..360`; paid `0..tenure`; dueDay `1..31`;
/// `loanAccountLast4` `<= 4` digits only).
V3LoanFormValidation validateV3LoanForm({
  required String rawAmount,
  required String rawName,
  required String rawLender,
  required CommitmentLoanType loanType,
  required bool isCustomTenure,
  required int presetTenure,
  required String rawCustomTenure,
  required bool isCustomPaid,
  required int presetPaid,
  required String rawCustomPaid,
  required int dueDay,
  required bool lastDay,
  required int remindDaysBefore,
  String? rawLoanAccountLast4,
}) {
  final cleanedAmt = rawAmount.replaceAll(',', '').replaceAll('₹', '').trim();
  final parsedAmt = double.tryParse(cleanedAmt);
  final validAmount =
      (parsedAmt != null && parsedAmt.isFinite && parsedAmt > 0)
          ? parsedAmt
          : null;

  final trimmedLender = rawLender.trim();
  final cleanLender = trimmedLender.isNotEmpty ? trimmedLender : null;
  final trimmedName = rawName.trim();
  final resolvedName = trimmedName.isNotEmpty
      ? trimmedName
      : (cleanLender ?? formatLoanTypeSingular(loanType));

  int? resolvedTenure;
  String? tenureError;
  if (isCustomTenure) {
    final trimmedT = rawCustomTenure.trim();
    if (trimmedT.isEmpty) {
      resolvedTenure = null;
    } else {
      final parsedT = int.tryParse(trimmedT);
      if (parsedT == null || parsedT < 1 || parsedT > 360) {
        resolvedTenure = null;
        tenureError = 'Enter 1 to 360 months.';
      } else {
        resolvedTenure = parsedT;
      }
    }
  } else {
    if (presetTenure >= 1 && presetTenure <= 360) {
      resolvedTenure = presetTenure;
    } else {
      tenureError = 'Enter 1 to 360 months.';
    }
  }

  final effectiveMaxPaid = resolvedTenure ?? 360;
  int? resolvedPaid;
  String? paidError;
  if (isCustomPaid) {
    final trimmedP = rawCustomPaid.trim();
    if (trimmedP.isEmpty) {
      resolvedPaid = null;
    } else {
      final parsedP = int.tryParse(trimmedP);
      if (parsedP == null || parsedP < 0) {
        resolvedPaid = null;
        paidError = 'Enter 0 or more EMIs.';
      } else if (resolvedTenure != null && parsedP > resolvedTenure) {
        resolvedPaid = null;
        paidError = 'Paid EMIs can’t exceed $effectiveMaxPaid.';
      } else {
        resolvedPaid = parsedP;
      }
    }
  } else {
    if (presetPaid < 0) {
      paidError = 'Enter 0 or more EMIs.';
    } else if (resolvedTenure != null && presetPaid > resolvedTenure) {
      paidError = 'Paid EMIs can’t exceed $effectiveMaxPaid.';
    } else {
      resolvedPaid = presetPaid;
    }
  }

  final effectiveDueDay = lastDay ? kCommitmentLastDayOfMonth : dueDay;
  final validDueDay =
      isValidCommitmentDueDay(effectiveDueDay) ? effectiveDueDay : null;

  String? cleanLast4;
  String? last4Error;
  if (rawLoanAccountLast4 != null && rawLoanAccountLast4.trim().isNotEmpty) {
    try {
      cleanLast4 = sanitizeLoanAccountLast4(rawLoanAccountLast4);
    } on ArgumentError {
      last4Error = 'Last 4 digits only. No account numbers. Ever.';
    }
  }

  return V3LoanFormValidation(
    parsedAmount: validAmount,
    resolvedName: resolvedName,
    cleanLender: cleanLender,
    parsedTenure: resolvedTenure,
    parsedPaid: resolvedPaid,
    parsedDueDay: validDueDay,
    clampedRemindDays: remindDaysBefore.clamp(0, 7),
    cleanLast4: cleanLast4,
    tenureError: tenureError,
    paidError: paidError,
    last4Error: last4Error,
  );
}
