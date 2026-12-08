import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../accounts/account_maths.dart';
import '../bills/bill_sheet_helpers.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/loans_maths.dart';
import '../spends/spend_maths.dart';

const List<String> _kFullMonthNames = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Payment styles supported by [V3LoanView] (`V3.4g`):
/// 1. [bankAutoDebit] — bank or merchant loan marked automatically on due day (`486:19272`).
/// 2. [paidByYou] — bank or merchant loan paid and ticked manually (`486:18995`).
/// 3. [cardEmi] — credit card EMI billed on the card statement (`486:19145`).
enum V3LoanPaymentStyle {
  bankAutoDebit,
  paidByYou,
  cardEmi,
}

/// Resolves the [V3LoanPaymentStyle] for a loan.
V3LoanPaymentStyle resolveLoanPaymentStyle({
  required CommitmentLoanType loanType,
  required CommitmentMarkedHow markedHow,
}) {
  if (loanType == CommitmentLoanType.cardEmi) {
    return V3LoanPaymentStyle.cardEmi;
  }
  return markedHow == CommitmentMarkedHow.auto
      ? V3LoanPaymentStyle.bankAutoDebit
      : V3LoanPaymentStyle.paidByYou;
}

/// Extracts the clean card brand from a card-EMI [lender] or card nickname
/// (`'Amex card' -> 'Amex'`, `'HDFC card' -> 'HDFC'`,
/// `'HDFC Regalia' -> 'HDFC Regalia'`, `null -> 'card'`),
/// used in `"On your Amex bill, every 18th. You pay it, then tick it."`
/// (`486:19162`) and `"Pay your Amex bill by then."` (`486:19212`).
String extractLoanCardBrand(String? lender) {
  final trimmed = lender?.trim() ?? '';
  if (trimmed.isEmpty) return 'card';
  final withoutMask = trimmed
      .replaceFirst(RegExp(r'\s*(?:··|••)\s*\d{4}$'), '')
      .trim();
  final stripped = withoutMask
      .replaceFirst(
        RegExp(r'\s+cards?$', caseSensitive: false),
        '',
      )
      .trim();
  return stripped.isNotEmpty ? stripped : 'card';
}

bool _lenderMatchesLinkedCardBrand(String lender, LocalAccount card) {
  final lenderBrand = extractLoanCardBrand(lender).toLowerCase();
  final cardBrand = extractLoanCardBrand(card.nickname).toLowerCase();
  if (lenderBrand.isEmpty || cardBrand.isEmpty) return false;
  return cardBrand.contains(lenderBrand) || lenderBrand.contains(cardBrand);
}

/// Formats the header subtitle under the loan name (`486:19281` `"SBI · Car"`,
/// `486:19004` `"Cred · Wedding"`, `486:19154` `"Amex card · Card EMI"`,
/// `money.js:218` `"HDFC · Bank loan"`).
///
/// For Card EMIs linked to a [LocalAccount] card (`V3.5d` item 2), keeps
/// `loan.lender` when it already names the linked card brand (`"Amex card · Card EMI"`),
/// and uses the linked card's clean nickname when `lender` is empty or belonged
/// to a previously unlinked brand (`"HDFC Regalia · Card EMI"`).
String formatLoanHeaderSubtitle(
  LoanSummaryItem loan, {
  LocalAccount? linkedAccount,
}) {
  final rawCat = loan.subscription.category?.trim();
  final hasSpecificKind = rawCat != null &&
      rawCat.isNotEmpty &&
      rawCat.toLowerCase() != 'loan';
  final kindLabel = hasSpecificKind ? rawCat : loan.loanTypeLabel;
  final cleanLender = loan.lender?.trim();

  if (loan.loanType == CommitmentLoanType.cardEmi &&
      linkedAccount != null &&
      AccountKind.tryFromWire(linkedAccount.kind) == AccountKind.card) {
    if (cleanLender != null &&
        cleanLender.isNotEmpty &&
        _lenderMatchesLinkedCardBrand(cleanLender, linkedAccount)) {
      return '$cleanLender · $kindLabel';
    }
    final cleanNick = linkedAccount.nickname
        .trim()
        .replaceFirst(RegExp(r'\s*(?:··|••)\s*\d{4}$'), '')
        .trim();
    if (cleanNick.isNotEmpty) {
      return '$cleanNick · $kindLabel';
    }
  }

  if (cleanLender != null && cleanLender.isNotEmpty) {
    return '$cleanLender · $kindLabel';
  }
  return kindLabel;
}

/// Formats the active payment style line beneath the hero EMI figure
/// (`V3.4g` item 1 & `V3.5d` item 2; Figma `486:19289`, `486:19012`,
/// `486:19162`, `money.js:214`):
/// - [V3LoanPaymentStyle.bankAutoDebit]:
///   `"On the 10th. Cove marks it paid that day."`
/// - [V3LoanPaymentStyle.paidByYou]:
///   `"On the 25th. You pay it, then tick it."`
/// - [V3LoanPaymentStyle.cardEmi]:
///   `"On your Amex bill, every 18th. You pay it, then tick it."` (naming the
///   linked card's nickname and real `statementDay` when [linkedCard] is set,
///   and falling back to [lender] + [dueDay] when unlinked).
String formatLoanHeroStyleLine({
  required V3LoanPaymentStyle style,
  required int dueDay,
  bool lastDay = false,
  String? lender,
  LocalAccount? linkedCard,
}) {
  final ord = formatBillOrdinal(dueDay, lastDay: lastDay);
  switch (style) {
    case V3LoanPaymentStyle.bankAutoDebit:
      final dayPhrase = lastDay ? 'the last day' : 'the $ord';
      return 'On $dayPhrase. Cove marks it paid that day.';
    case V3LoanPaymentStyle.paidByYou:
      final dayPhrase = lastDay ? 'the last day' : 'the $ord';
      return 'On $dayPhrase. You pay it, then tick it.';
    case V3LoanPaymentStyle.cardEmi:
      if (linkedCard != null &&
          AccountKind.tryFromWire(linkedCard.kind) == AccountKind.card) {
        final brand = extractLoanCardBrand(linkedCard.nickname);
        final stmtDay = linkedCard.statementDay;
        final String everyPhrase;
        if (stmtDay != null) {
          everyPhrase = stmtDay == kCardStatementLastDay
              ? 'every last day'
              : 'every ${formatBillOrdinal(stmtDay.clamp(1, 31))}';
        } else {
          everyPhrase = lastDay ? 'every last day' : 'every $ord';
        }
        return 'On your $brand bill, $everyPhrase. You pay it, then tick it.';
      }
      final brand = extractLoanCardBrand(lender);
      final everyPhrase = lastDay ? 'every last day' : 'every $ord';
      return 'On your $brand bill, $everyPhrase. You pay it, then tick it.';
  }
}

/// Formats the green read-only status line for a closed loan (`V3.4g` item 6:
/// *"closed loans show 'Closed' in green with how (paid off, closed early)"*).
String formatClosedLoanStatusLine(CommitmentClosedHow? closedHow) {
  if (closedHow == CommitmentClosedHow.early) {
    return 'Closed · closed early';
  }
  return 'Closed · paid off';
}

/// Formats the right-aligned countdown readout on `"Next EMI"` (`486:19368`
/// `"In 20 days"`, `486:19079` `"In 4 days"`).
String formatNextEmiCountdown(int daysFromToday) {
  if (daysFromToday <= 0) return 'Today';
  if (daysFromToday == 1) return 'Tomorrow';
  return 'In $daysFromToday days';
}

/// Formats the `"Pays from"` detail row value (`V3.4g` item 4 & `V3.5d` item 2:
/// shows `"Bank ··7781, auto-debit"` / `"Bank ··7781, by you"` when a bank
/// account is set, and the style text `"Auto-debit"` / `"By you"` /
/// `"Card bill, by you"` when not).
String formatLoanPaysFromValue(
  V3LoanPaymentStyle style, {
  LocalAccount? linkedAccount,
}) {
  final hasBank = linkedAccount != null &&
      AccountKind.tryFromWire(linkedAccount.kind) == AccountKind.bank;
  final bankLabel = hasBank
      ? formatAccountDisplayLabel(
          nickname: linkedAccount.nickname,
          last4: linkedAccount.last4,
        )
      : null;
  return switch (style) {
    V3LoanPaymentStyle.bankAutoDebit =>
      bankLabel != null ? '$bankLabel, auto-debit' : 'Auto-debit',
    V3LoanPaymentStyle.paidByYou =>
      bankLabel != null ? '$bankLabel, by you' : 'By you',
    V3LoanPaymentStyle.cardEmi => 'Card bill, by you',
  };
}

/// Formats a positive annual interest percentage with clean decimals (`10`,
/// `9.5`, `13.5`, `8.75`) without currency `.00` padding.
String formatCleanInterestPercent(double rate) {
  final hundredths = (rate.abs() * 100.0 + 0.5 + 1e-9).floor();
  final whole = hundredths ~/ 100;
  final rem = hundredths % 100;
  if (rem == 0) return '$whole';
  if (rem % 10 == 0) return '$whole.${rem ~/ 10}';
  final twoDigits = rem < 10 ? '0$rem' : '$rem';
  return '$whole.$twoDigits';
}

/// Formats an optional loan interest rate (`No-cost`, `9.5% a year`, or `null` -> `Add`).
String? formatLoanInterestValue({
  required bool isNoCost,
  required double? interestRate,
}) {
  if (isNoCost) return 'No-cost';
  if (interestRate != null && interestRate.isFinite && interestRate > 0) {
    return '${formatCleanInterestPercent(interestRate)}% a year';
  }
  return null;
}

/// Identifiers for editable rows inside the `"Details"` section (`V3.4g` item 4).
enum V3LoanDetailRowId {
  lender,
  card,
  paysFrom,
  whoPays,
  remindMe,
  loanAccount,
  loanAmount,
  interestRate,
  boughtFor,
  interest,
  orderNumber,
}

/// Single row model in the `"Details"` section (`486:19398`, `486:19235`).
@immutable
class V3LoanDetailRowSpec {
  final V3LoanDetailRowId id;
  final String label;

  /// Current formatted value, or `null` when empty (`"Add"` when editable).
  final String? value;

  /// Whether digits / `₹` inside [value] should render in `SpaceMonoCove`.
  final bool useInlineMono;

  /// `true` when the loan is closed (`V3.4g` item 6 read-only mode).
  final bool isReadOnly;

  const V3LoanDetailRowSpec({
    required this.id,
    required this.label,
    required this.value,
    required this.useInlineMono,
    this.isReadOnly = false,
  });

  bool get hasValue => value != null && value!.trim().isNotEmpty;

  String get displayValue => hasValue ? value!.trim() : 'Add';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3LoanDetailRowSpec &&
          id == other.id &&
          label == other.label &&
          value == other.value &&
          useInlineMono == other.useInlineMono &&
          isReadOnly == other.isReadOnly;

  @override
  int get hashCode => Object.hash(id, label, value, useInlineMono, isReadOnly);
}

/// Computed `"Next EMI"` section model (`486:19367`, `486:19078`, `486:19204`,
/// `486:21314`).
@immutable
class V3LoanNextEmiData {
  final String dueOn;
  final DateTime dueDate;
  final int daysFromToday;

  /// `"In 20 days"` / `"Tomorrow"` / `"Today"`.
  final String countdownLabel;

  /// `"Tue 10 Nov"` / `"Sun 25 Oct"` / `"Wed 18 Nov"`.
  final String dateLabel;

  /// `"Reminder on Sun 8 Nov"` (`dueDate - remindDaysBefore`).
  final String reminderLabel;

  /// Payment reminder line (`V3.5d` item 3):
  /// - Auto-debit bank/merchant loan with a linked bank account (`486:19272`):
  ///   `"Keep it in Bank ··7781 by then."` (`null` when unlinked).
  /// - Card EMI (`486:19212`):
  ///   `"Pay your Amex bill by then."` (using the linked card's nickname when
  ///   linked, or `lender` when unlinked).
  /// - Bank/merchant loan paid by you (`486:18995`): `null`.
  final String? styleLine;

  const V3LoanNextEmiData({
    required this.dueOn,
    required this.dueDate,
    required this.daysFromToday,
    required this.countdownLabel,
    required this.dateLabel,
    required this.reminderLabel,
    this.styleLine,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3LoanNextEmiData &&
          dueOn == other.dueOn &&
          dueDate == other.dueDate &&
          daysFromToday == other.daysFromToday &&
          countdownLabel == other.countdownLabel &&
          dateLabel == other.dateLabel &&
          reminderLabel == other.reminderLabel &&
          styleLine == other.styleLine;

  @override
  int get hashCode => Object.hash(
        dueOn,
        dueDate,
        daysFromToday,
        countdownLabel,
        dateLabel,
        reminderLabel,
        styleLine,
      );
}

/// Single installment entry in `"Paid"` and `"All N EMIs"` (`486:19378`,
/// `486:21324`), ordered newest `dueOn` first.
@immutable
class V3LoanHistoryRow {
  final String month;
  final String dueOn;
  final DateTime dueDate;
  final bool isMissed;
  final double scheduledAmount;
  final double? paidAmount;

  const V3LoanHistoryRow({
    required this.month,
    required this.dueOn,
    required this.dueDate,
    required this.isMissed,
    required this.scheduledAmount,
    this.paidAmount,
  });

  /// Short row date (`"10 Oct"` on the 3-row preview; `"10 Aug 2025"` on the
  /// full list when the year differs from [referenceYear]).
  String formatDateLabel({int? referenceYear}) {
    final base = '${dueDate.day} ${shortSpendMonthName(dueDate.month)}';
    if (referenceYear != null && dueDate.year != referenceYear) {
      return '$base ${dueDate.year}';
    }
    return base;
  }

  /// `"Paid"` (green) or `"Missed"` (burnt).
  String get statusLabel => isMissed ? 'Missed' : 'Paid';

  bool get hasCustomPaidAmount =>
      !isMissed &&
      paidAmount != null &&
      (paidAmount! - scheduledAmount).abs() >= 0.01;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3LoanHistoryRow &&
          month == other.month &&
          dueOn == other.dueOn &&
          dueDate == other.dueDate &&
          isMissed == other.isMissed &&
          scheduledAmount == other.scheduledAmount &&
          paidAmount == other.paidAmount;

  @override
  int get hashCode => Object.hash(
        month,
        dueOn,
        dueDate,
        isMissed,
        scheduledAmount,
        paidAmount,
      );
}

/// Complete worked-out view data for [V3LoanView] (`V3.4g`).
@immutable
class V3LoanPageViewData {
  final LoanSummaryItem loan;
  final LocalAccount? linkedAccount;
  final V3LoanPaymentStyle paymentStyle;
  final DateTime today;
  final String currencySymbol;

  /// `"SBI · Car"`, `"Cred · Wedding"`, `"Amex card · Card EMI"`.
  final String headerSubtitle;

  /// Active style line or closed status line beneath the hero EMI.
  final String heroSubline;

  /// `"AUG 2025"` and `"JUL 2030"`.
  final String startMonthCaps;
  final String endMonthCaps;

  /// Tick counts for the EMI progress bar (`good` paid, `burnt` missed, `ghost` left).
  final int totalTicks;
  final int paidTicks;
  final int missedTicks;

  /// Oldest missed EMI payable by the viewer (`486:21230`), or `null` when none.
  final CommitmentEvaluatedItem? missedItem;
  final int additionalMissedCount;
  final String? missedCardTitle;
  final String? missedCardSubline;

  /// Upcoming next EMI (`null` when the loan is closed or has no future cycles).
  final V3LoanNextEmiData? nextEmi;

  /// Complete paid + missed history ordered **newest `dueOn` first**.
  final List<V3LoanHistoryRow> historyRows;

  /// Up to `3` newest rows shown directly on [V3LoanView].
  final List<V3LoanHistoryRow> previewHistoryRows;

  /// `"All 15 EMIs"` when `historyRows.length > 3` (`null` otherwise).
  final String? allEmisLinkLabel;

  /// Rows inside `"Details"` (`7` rows when active; populated rows read-only when closed).
  final List<V3LoanDetailRowSpec> detailRows;

  /// This month's EMI while it is still to pay and no missed card shows
  /// (`V3.16b`): Mark as paid and Skip this month act on it. Null when it is
  /// paid, marked by the app, skipped, or not due this month.
  final String? actionDueOn;

  /// `"Skipped for December. The last EMI moves out a month."` while this
  /// month's EMI is skipped (`V3.16b`, PROPOSED, NO-FRAME).
  final String? skippedLine;

  V3LoanPageViewData({
    this.actionDueOn,
    this.skippedLine,
    required this.loan,
    this.linkedAccount,
    required this.paymentStyle,
    required this.today,
    required this.currencySymbol,
    required this.headerSubtitle,
    required this.heroSubline,
    required this.startMonthCaps,
    required this.endMonthCaps,
    required this.totalTicks,
    required this.paidTicks,
    required this.missedTicks,
    required this.missedItem,
    required this.additionalMissedCount,
    required this.missedCardTitle,
    required this.missedCardSubline,
    required this.nextEmi,
    required List<V3LoanHistoryRow> historyRows,
    required List<V3LoanHistoryRow> previewHistoryRows,
    required this.allEmisLinkLabel,
    required List<V3LoanDetailRowSpec> detailRows,
  })  : historyRows = List<V3LoanHistoryRow>.unmodifiable(historyRows),
        previewHistoryRows =
            List<V3LoanHistoryRow>.unmodifiable(previewHistoryRows),
        detailRows = List<V3LoanDetailRowSpec>.unmodifiable(detailRows);

  bool get isClosed => loan.isClosed;
  bool get hasMissedCard => !isClosed && missedItem != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3LoanPageViewData &&
          loan == other.loan &&
          linkedAccount == other.linkedAccount &&
          paymentStyle == other.paymentStyle &&
          today == other.today &&
          currencySymbol == other.currencySymbol &&
          headerSubtitle == other.headerSubtitle &&
          heroSubline == other.heroSubline &&
          startMonthCaps == other.startMonthCaps &&
          endMonthCaps == other.endMonthCaps &&
          totalTicks == other.totalTicks &&
          paidTicks == other.paidTicks &&
          missedTicks == other.missedTicks &&
          missedItem == other.missedItem &&
          additionalMissedCount == other.additionalMissedCount &&
          nextEmi == other.nextEmi &&
          listEquals(historyRows, other.historyRows) &&
          allEmisLinkLabel == other.allEmisLinkLabel &&
          actionDueOn == other.actionDueOn &&
          skippedLine == other.skippedLine &&
          listEquals(detailRows, other.detailRows);

  @override
  int get hashCode => Object.hash(
        loan,
        linkedAccount,
        paymentStyle,
        today,
        currencySymbol,
        headerSubtitle,
        heroSubline,
        startMonthCaps,
        endMonthCaps,
        totalTicks,
        paidTicks,
        missedTicks,
        missedItem,
        additionalMissedCount,
        nextEmi,
        Object.hashAll(historyRows),
        allEmisLinkLabel,
        Object.hashAll(detailRows),
        actionDueOn,
        skippedLine,
      );
}

/// `"Skipped for December. The last EMI moves out a month."` (`V3.16b`,
/// PROPOSED, NO-FRAME).
String formatLoanSkippedLine(String monthKey) =>
    'Skipped for ${fullSpendMonthName(parseCommitmentMonthKey(monthKey).month)}. '
    'The last EMI moves out a month.';

/// Computes the complete [V3LoanPageViewData] for [subscription] (`V3.4g` &
/// `V3.5d` items 2–3), returning `null` if [subscription] is not a loan.
V3LoanPageViewData? computeLoanPageViewData({
  required LocalSubscription subscription,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  Iterable<LocalAccount> accounts = const <LocalAccount>[],
  required DateTime now,
  CommitmentWhoPays viewerRole = CommitmentWhoPays.you,
  String partnerName = 'Ancy',
  bool hasPartner = true,
  Duration? timeZoneOffset,
  String? homeCreatorId,
  String currencySymbol = '₹',
}) {
  final loan = computeLoanSummaryItem(
    subscription: subscription,
    payments: payments,
    now: now,
    timeZoneOffset: timeZoneOffset,
    homeCreatorId: homeCreatorId,
  );
  if (loan == null) return null;

  final today = resolveCommitmentToday(now, timeZoneOffset: timeZoneOffset);
  final style = resolveLoanPaymentStyle(
    loanType: loan.loanType,
    markedHow: loan.markedHow,
  );

  LocalAccount? linkedAccount;
  final rawAccRef = subscription.accountRef?.trim();
  if (rawAccRef != null && rawAccRef.isNotEmpty) {
    final expectedKind = style == V3LoanPaymentStyle.cardEmi
        ? AccountKind.card
        : AccountKind.bank;
    for (final acc in accounts) {
      if (acc.id == rawAccRef &&
          AccountKind.tryFromWire(acc.kind) == expectedKind) {
        linkedAccount = acc;
        break;
      }
    }
  }

  final headerSubtitle = formatLoanHeaderSubtitle(
    loan,
    linkedAccount: linkedAccount,
  );

  final heroSubline = loan.isClosed
      ? formatClosedLoanStatusLine(loan.closedHow)
      : formatLoanHeroStyleLine(
          style: style,
          dueDay: loan.dueDay,
          lender: loan.lender,
          linkedCard:
              style == V3LoanPaymentStyle.cardEmi ? linkedAccount : null,
        );

  final startMonthCaps = formatLoanMonthFullYear(loan.firstEmiMonth).toUpperCase();
  final endMonthCaps = formatLoanMonthFullYear(loan.endMonth).toUpperCase();

  final subPayments = payments
      .where((p) => p.subscriptionId == subscription.id)
      .toList(growable: false);
  final effPayments = effectivePaymentsForLoan(
    subscription: subscription,
    explicitPayments: subPayments,
    now: now,
    timeZoneOffset: timeZoneOffset,
  );

  // Evaluate all missed and upcoming cycles on this loan:
  final evaluatedAll = loan.isClosed
      ? const <CommitmentEvaluatedItem>[]
      : evaluateSingleCommitmentDue(
          subscription: subscription,
          now: now,
          payments: subPayments,
          timeZoneOffset: timeZoneOffset,
          homeCreatorId: homeCreatorId,
        );

  final allMissedForLoan = evaluatedAll
      .where((item) => item.isMissed)
      .toList(growable: false);

  final payableByViewer = isCommitmentPayableByRole(
    subscription: subscription,
    viewerRole: viewerRole,
    homeCreatorId: homeCreatorId,
  );
  final CommitmentEvaluatedItem? missedCardItem =
      (payableByViewer && allMissedForLoan.isNotEmpty)
          ? allMissedForLoan.first
          : null;
  final additionalMissed =
      missedCardItem == null ? 0 : math.max(0, allMissedForLoan.length - 1);

  String? missedCardTitle;
  String? missedCardSubline;
  if (missedCardItem != null) {
    final parsedMonth = parseCommitmentMonthKey(missedCardItem.month);
    final monthFull = _kFullMonthNames[(parsedMonth.month - 1).clamp(0, 11)];
    final amtFormatted = formatCoveCurrency(
      missedCardItem.amount,
      currencySymbol,
      compact: false,
    );
    missedCardTitle = 'Missed $amtFormatted for $monthFull';
    missedCardSubline =
        'Due ${missedCardItem.weekdayDateLabel}. Pay it today, then mark it paid.';
  }

  // Resolve Next EMI (`daysFromToday >= 0`, matching `486:21314` where Missed Oct
  // is on top while Next EMI shows `Wed 25 Nov` / `In 30 days`):
  V3LoanNextEmiData? nextEmi;
  if (!loan.isClosed && loan.leftInstallments > 0) {
    final upcomingEval = evaluatedAll
        .where((item) => !item.isMissed && !item.isAutoDue)
        .firstOrNull;
    DateTime? candidateDate = upcomingEval?.dueDate;
    String? candidateDueOn = upcomingEval?.dueOn;

    if (candidateDate == null && allMissedForLoan.isEmpty && loan.nextDueDate != null) {
      candidateDate = loan.nextDueDate;
      candidateDueOn = formatCommitmentDateKey(candidateDate!);
    }

    if (candidateDate != null && candidateDueOn != null) {
      final daysUntil = commitmentCalendarDaysBetween(today, candidateDate);
      final remindDays = (subscription.remindDaysBefore ?? 2).clamp(0, 7);
      final reminderDate = DateTime(
        candidateDate.year,
        candidateDate.month,
        candidateDate.day - remindDays,
      );
      final String? nextStyleLine;
      switch (style) {
        case V3LoanPaymentStyle.bankAutoDebit:
          nextStyleLine = linkedAccount != null
              ? 'Keep it in ${formatAccountDisplayLabel(nickname: linkedAccount.nickname, last4: linkedAccount.last4)} by then.'
              : null;
        case V3LoanPaymentStyle.paidByYou:
          nextStyleLine = null;
        case V3LoanPaymentStyle.cardEmi:
          final cardName = linkedAccount != null
              ? extractLoanCardBrand(linkedAccount.nickname)
              : extractLoanCardBrand(loan.lender);
          nextStyleLine = 'Pay your $cardName bill by then.';
      }

      nextEmi = V3LoanNextEmiData(
        dueOn: candidateDueOn,
        dueDate: candidateDate,
        daysFromToday: daysUntil,
        countdownLabel: formatNextEmiCountdown(daysUntil),
        dateLabel: formatBillShortWeekdayDate(candidateDate),
        reminderLabel:
            'Reminder on ${formatBillShortWeekdayDate(reminderDate)}',
        styleLine: nextStyleLine,
      );
    }
  }

  // Build deduplicated history rows (`paid` + `missed`), newest `dueOn` first:
  final byMonth = <String, V3LoanHistoryRow>{};
  final paymentByMonth = <String, LocalCommitmentPayment>{};
  for (final p in effPayments) {
    if (p.dueOn.length < 7) continue;
    final mKey = p.dueOn.substring(0, 7);
    final prev = paymentByMonth[mKey];
    if (prev == null ||
        shouldIncomingCommitmentWin(
          existingUpdatedAt: prev.markedAt,
          existingUpdatedBy: prev.markedBy,
          incomingUpdatedAt: p.markedAt,
          incomingUpdatedBy: p.markedBy ?? '',
        )) {
      paymentByMonth[mKey] = p;
    }
  }

  for (final entry in paymentByMonth.entries) {
    final p = entry.value;
    final pState = CommitmentPaymentState.tryFromWire(p.state);
    if (pState == CommitmentPaymentState.paid) {
      final d = parseCommitmentDateKey(p.dueOn);
      byMonth[entry.key] = V3LoanHistoryRow(
        month: entry.key,
        dueOn: p.dueOn,
        dueDate: d,
        isMissed: false,
        scheduledAmount: loan.installmentAmount,
        paidAmount: p.amount,
      );
    } else if (pState == CommitmentPaymentState.missed && !loan.isClosed) {
      final d = parseCommitmentDateKey(p.dueOn);
      byMonth[entry.key] = V3LoanHistoryRow(
        month: entry.key,
        dueOn: p.dueOn,
        dueDate: d,
        isMissed: true,
        scheduledAmount: loan.installmentAmount,
      );
    }
  }

  // Include evaluated missed cycles (`25 Oct · Missed`):
  for (final missed in allMissedForLoan) {
    byMonth[missed.month] = V3LoanHistoryRow(
      month: missed.month,
      dueOn: missed.dueOn,
      dueDate: missed.dueDate,
      isMissed: true,
      scheduledAmount: loan.installmentAmount,
    );
  }

  // Include auto-marked or paid-off scheduled installments without explicit rows:
  final todayKey = formatCommitmentDateKey(today);
  if (loan.closedHow == CommitmentClosedHow.paidOff ||
      loan.markedHow == CommitmentMarkedHow.auto) {
    for (var i = 0; i < loan.totalInstallments; i++) {
      final m = loan.installmentMonthAt(i);
      if (byMonth.containsKey(m)) continue;
      final skippedInMonth =
          paymentByMonth[m]?.state == CommitmentPaymentState.skipped.wireValue;
      if (skippedInMonth) continue;
      final dueOn = resolveCommitmentDueDateKey(month: m, dueDay: loan.dueDay);
      final includePaidOff = loan.closedHow == CommitmentClosedHow.paidOff;
      final includeAutoPast =
          !loan.isClosed &&
          loan.markedHow == CommitmentMarkedHow.auto &&
          todayKey.compareTo(dueOn) >= 0;
      if (includePaidOff || includeAutoPast) {
        byMonth[m] = V3LoanHistoryRow(
          month: m,
          dueOn: dueOn,
          dueDate: parseCommitmentDateKey(dueOn),
          isMissed: false,
          scheduledAmount: loan.installmentAmount,
          paidAmount: loan.installmentAmount,
        );
      }
    }
  }

  final historyRows = byMonth.values.toList()
    ..sort((a, b) => b.dueOn.compareTo(a.dueOn));
  final previewRows = historyRows.length <= 3
      ? historyRows
      : historyRows.sublist(0, 3);

  String? allEmisLinkLabel;
  if (historyRows.length > 3) {
    final displayCount =
        loan.paidInstallments > 0 ? loan.paidInstallments : historyRows.length;
    allEmisLinkLabel =
        'All $displayCount ${displayCount == 1 ? 'EMI' : 'EMIs'}';
  }

  // Build `Details` rows (`V3.4g` item 4 & item 6):
  final isReadOnly = loan.isClosed;
  // `loan.whoPays` is the household's; the row says it from the viewer's side
  // (`V3.15a`).
  final viewerWho = whoPaysForViewerRole(loan.whoPays, viewerRole);
  final customSplit = customSplitForViewerRole(
    CommitmentCustomSplit.tryDecode(subscription.splitJson),
    viewerRole,
  );
  final whoPaysLabel = formatBillWhoPaysValue(
    whoPays: viewerWho,
    partnerName: partnerName,
    amount: loan.installmentAmount,
    customSplit: customSplit,
    hasPartner: hasPartner,
    currencySymbol: currencySymbol,
  );
  final remindLabel = formatBillRemindMeLabel(
    subscription.remindDaysBefore ?? 2,
  );
  final paysFromLabel = formatLoanPaysFromValue(
    style,
    linkedAccount: linkedAccount,
  );
  final interestVal = formatLoanInterestValue(
    isNoCost: loan.isNoCost,
    interestRate: subscription.interestRate,
  );

  final candidateRows = <V3LoanDetailRowSpec>[];
  if (style == V3LoanPaymentStyle.cardEmi) {
    final boughtForVal =
        (subscription.boughtFor != null &&
                subscription.boughtFor!.isFinite &&
                subscription.boughtFor! > 0)
            ? formatCoveCurrency(
                subscription.boughtFor!,
                currencySymbol,
                compact: false,
              )
            : null;
    final cleanOrder = subscription.orderNumber?.trim();
    final orderVal =
        (cleanOrder != null && cleanOrder.isNotEmpty) ? cleanOrder : null;
    final cardRowValue = linkedAccount != null
        ? formatAccountDisplayLabel(
            nickname: linkedAccount.nickname,
            last4: linkedAccount.last4,
          )
        : loan.lender;

    candidateRows.addAll(<V3LoanDetailRowSpec>[
      V3LoanDetailRowSpec(
        id: V3LoanDetailRowId.card,
        label: 'Card',
        value: cardRowValue,
        useInlineMono: linkedAccount != null ||
            (loan.lender != null && RegExp(r'\d').hasMatch(loan.lender!)),
        isReadOnly: isReadOnly,
      ),
      V3LoanDetailRowSpec(
        id: V3LoanDetailRowId.paysFrom,
        label: 'Pays from',
        value: paysFromLabel,
        useInlineMono: false,
        isReadOnly: isReadOnly,
      ),
      V3LoanDetailRowSpec(
        id: V3LoanDetailRowId.whoPays,
        label: 'Who pays',
        value: whoPaysLabel,
        useInlineMono: loan.whoPays == CommitmentWhoPays.both,
        isReadOnly: isReadOnly,
      ),
      if (!isReadOnly)
        V3LoanDetailRowSpec(
          id: V3LoanDetailRowId.remindMe,
          label: 'Remind me',
          value: remindLabel,
          useInlineMono: (subscription.remindDaysBefore ?? 2) >= 1,
          isReadOnly: isReadOnly,
        ),
      V3LoanDetailRowSpec(
        id: V3LoanDetailRowId.boughtFor,
        label: 'Bought for',
        value: boughtForVal,
        useInlineMono: true,
        isReadOnly: isReadOnly,
      ),
      V3LoanDetailRowSpec(
        id: V3LoanDetailRowId.interest,
        label: 'Interest',
        value: interestVal,
        useInlineMono: !loan.isNoCost && interestVal != null,
        isReadOnly: isReadOnly,
      ),
      V3LoanDetailRowSpec(
        id: V3LoanDetailRowId.orderNumber,
        label: 'Order number',
        value: orderVal,
        useInlineMono: true,
        isReadOnly: isReadOnly,
      ),
    ]);
  } else {
    final cleanLast4 = subscription.loanAccountLast4?.trim();
    final last4Val = (cleanLast4 != null && cleanLast4.isNotEmpty)
        ? '••$cleanLast4'
        : null;
    final loanAmtVal =
        (subscription.loanAmount != null &&
                subscription.loanAmount!.isFinite &&
                subscription.loanAmount! > 0)
            ? formatCoveCurrency(
                subscription.loanAmount!,
                currencySymbol,
                compact: false,
              )
            : null;

    candidateRows.addAll(<V3LoanDetailRowSpec>[
      V3LoanDetailRowSpec(
        id: V3LoanDetailRowId.lender,
        label: 'Lender',
        value: loan.lender,
        useInlineMono: false,
        isReadOnly: isReadOnly,
      ),
      V3LoanDetailRowSpec(
        id: V3LoanDetailRowId.paysFrom,
        label: 'Pays from',
        value: paysFromLabel,
        useInlineMono: linkedAccount != null,
        isReadOnly: isReadOnly,
      ),
      V3LoanDetailRowSpec(
        id: V3LoanDetailRowId.whoPays,
        label: 'Who pays',
        value: whoPaysLabel,
        useInlineMono: loan.whoPays == CommitmentWhoPays.both,
        isReadOnly: isReadOnly,
      ),
      if (!isReadOnly)
        V3LoanDetailRowSpec(
          id: V3LoanDetailRowId.remindMe,
          label: 'Remind me',
          value: remindLabel,
          useInlineMono: (subscription.remindDaysBefore ?? 2) >= 1,
          isReadOnly: isReadOnly,
        ),
      V3LoanDetailRowSpec(
        id: V3LoanDetailRowId.loanAccount,
        label: 'Loan account',
        value: last4Val,
        useInlineMono: true,
        isReadOnly: isReadOnly,
      ),
      V3LoanDetailRowSpec(
        id: V3LoanDetailRowId.loanAmount,
        label: 'Loan amount',
        value: loanAmtVal,
        useInlineMono: true,
        isReadOnly: isReadOnly,
      ),
      V3LoanDetailRowSpec(
        id: V3LoanDetailRowId.interestRate,
        label: 'Interest rate',
        value: interestVal,
        useInlineMono: !loan.isNoCost && interestVal != null,
        isReadOnly: isReadOnly,
      ),
    ]);
  }

  // On closed (read-only) loans, omit unset optional `"Add"` rows so nothing
  // invites editing on a finished loan.
  final detailRows = isReadOnly
      ? candidateRows.where((r) => r.hasValue).toList(growable: false)
      : candidateRows;

  final totalTicks = math.max(1, loan.totalInstallments);
  final paidTicks = loan.paidInstallments.clamp(0, totalTicks).toInt();
  final missedTicks = loan.isClosed
      ? 0
      : allMissedForLoan.length
          .clamp(0, math.max(0, totalTicks - paidTicks))
          .toInt();

  // This month's EMI (`V3.16b`): still to pay (the sheet's Mark as paid and
  // Skip this month), or skipped (the quiet line under the amount).
  String? actionDueOn;
  String? skippedLine;
  if (!loan.isClosed) {
    final todayMonth = formatCommitmentMonthKey(today);
    final thisMonth = resolveCommitmentPaymentForMonth(
      subscription: subscription,
      month: todayMonth,
      today: today,
      payments: effPayments,
      homeCreatorId: homeCreatorId,
    );
    if (thisMonth.isSkipped) {
      skippedLine = formatLoanSkippedLine(todayMonth);
    } else if (thisMonth.isDue &&
        missedCardItem == null &&
        thisMonth.dueOn != null) {
      actionDueOn = thisMonth.dueOn;
    }
  }

  return V3LoanPageViewData(
    actionDueOn: actionDueOn,
    skippedLine: skippedLine,
    loan: loan,
    linkedAccount: linkedAccount,
    paymentStyle: style,
    today: today,
    currencySymbol: currencySymbol,
    headerSubtitle: headerSubtitle,
    heroSubline: heroSubline,
    startMonthCaps: startMonthCaps,
    endMonthCaps: endMonthCaps,
    totalTicks: totalTicks,
    paidTicks: paidTicks,
    missedTicks: missedTicks,
    missedItem: missedCardItem,
    additionalMissedCount: additionalMissed,
    missedCardTitle: missedCardTitle,
    missedCardSubline: missedCardSubline,
    nextEmi: nextEmi,
    historyRows: historyRows,
    previewHistoryRows: previewRows,
    allEmisLinkLabel: allEmisLinkLabel,
    detailRows: detailRows,
  );
}
