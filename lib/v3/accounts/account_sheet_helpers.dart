import 'package:flutter/foundation.dart' show immutable;

import '../../sync/db/app_database.dart';
import 'account_maths.dart';

/// Default card statement day (`12`, matching `486:34073` `"statement on the 12th"`).
const int kDefaultNewCardStatementDay = 12;

/// Household member attribution on the Add / Edit account sheet (`V3.5b` item 2:
/// `"Whose (You / Ancy)"`).
enum V3AccountWhose {
  you,
  partner,
}

/// Optional pre-populated draft for `V3AccountSheet` in Add mode (used by golden
/// fixtures and deterministic widget tests; `openAddAccount` leaves [nickname]
/// and [last4] empty by default so closing an untouched sheet does not prompt
/// `"Discard this?"`).
@immutable
class V3AddAccountDraft {
  final String nickname;
  final String last4;
  final V3AccountWhose? whose;
  final int statementDay;
  final int? dueDay;
  final int topUpDay;

  const V3AddAccountDraft({
    this.nickname = '',
    this.last4 = '',
    this.whose,
    this.statementDay = kDefaultNewCardStatementDay,
    this.dueDay,
    this.topUpDay = kDefaultBankTopUpDay,
  });
}

/// Default uppercase label for [V3AccountChips] per [AccountChipPlace]
/// (`V3.5b` item 1: `"PAID WITH"`, `"PAID FROM"`, `"GOES INTO"`, `"CARD"`).
String defaultAccountChipsLabelForPlace(AccountChipPlace place) {
  return switch (place) {
    AccountChipPlace.spend ||
    AccountChipPlace.manualBill ||
    AccountChipPlace.autoBill =>
      'PAID WITH',
    AccountChipPlace.bankLoan || AccountChipPlace.saving => 'PAID FROM',
    AccountChipPlace.cardEmi => 'CARD',
    AccountChipPlace.income => 'GOES INTO',
  };
}

/// Default [AccountKind] pre-selected when opening `"Add account"` from
/// [V3AccountChips] for [place].
AccountKind defaultAddAccountKindForPlace(AccountChipPlace place) {
  return switch (place) {
    AccountChipPlace.spend || AccountChipPlace.cardEmi => AccountKind.card,
    AccountChipPlace.autoBill ||
    AccountChipPlace.manualBill ||
    AccountChipPlace.bankLoan ||
    AccountChipPlace.income ||
    AccountChipPlace.saving =>
      AccountKind.bank,
  };
}

/// Placeholder hint for the `NICKNAME` input per [AccountKind].
String accountNicknameHintForKind(AccountKind kind) =>
    kind == AccountKind.card ? 'HDFC Regalia' : 'Bank';

/// Placeholder hint for the `LAST 4 DIGITS` input per [AccountKind].
String accountLast4HintForKind(AccountKind kind) =>
    kind == AccountKind.card ? '4521' : '7781';

/// Validation result for the `Last 4 digits` field (`V3.5b` item 2 & Rule 7).
@immutable
class AccountLast4FieldEvaluation {
  final String trimmed;
  final bool isValid;
  final String? errorText;

  /// `true` when the error should be shown immediately while typing (e.g. >4
  /// digits or non-numeric characters) rather than waiting for blur/submit.
  final bool showImmediately;

  const AccountLast4FieldEvaluation({
    required this.trimmed,
    required this.isValid,
    this.errorText,
    this.showImmediately = false,
  });
}

final RegExp _asciiDigitsOnlyPattern = RegExp(r'^\d+$');

/// Pure validation rule for the `"Last 4 digits"` field (`V3.5b` item 2:
/// *"numeric, exactly four, anything longer is not accepted and says why"*):
/// - Rejects anything longer than 4 characters immediately without truncating
///   and explains why (`"Last 4 digits only. Cove never stores full card or account numbers."`).
/// - Rejects non-ASCII-digit characters immediately (`"Last 4 digits must be numbers only, 0 to 9."`).
/// - Rejects 1..3 digits (`"Enter all 4 digits."`, shown on blur or submit).
/// - Accepts strictly 4 ASCII digits (`0000`..`9999`).
AccountLast4FieldEvaluation evaluateAccountLast4Field(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return const AccountLast4FieldEvaluation(
      trimmed: '',
      isValid: false,
      errorText: 'Enter the last 4 digits.',
      showImmediately: false,
    );
  }

  final strippedDigitsOnly = trimmed.replaceAll(RegExp(r'[\s\-·•*]'), '');
  if (strippedDigitsOnly.length > 4 &&
      _asciiDigitsOnlyPattern.hasMatch(strippedDigitsOnly)) {
    return AccountLast4FieldEvaluation(
      trimmed: trimmed,
      isValid: false,
      errorText:
          'Last 4 digits only. Cove never stores full card or account numbers.',
      showImmediately: true,
    );
  }

  if (!_asciiDigitsOnlyPattern.hasMatch(trimmed)) {
    return AccountLast4FieldEvaluation(
      trimmed: trimmed,
      isValid: false,
      errorText: 'Last 4 digits must be numbers only, 0 to 9.',
      showImmediately: true,
    );
  }

  if (trimmed.length > 4) {
    return AccountLast4FieldEvaluation(
      trimmed: trimmed,
      isValid: false,
      errorText:
          'Last 4 digits only. Cove never stores full card or account numbers.',
      showImmediately: true,
    );
  }

  if (trimmed.length < 4) {
    return AccountLast4FieldEvaluation(
      trimmed: trimmed,
      isValid: false,
      errorText: 'Enter all 4 digits.',
      showImmediately: false,
    );
  }

  return AccountLast4FieldEvaluation(
    trimmed: trimmed,
    isValid: true,
  );
}

/// Complete form validation snapshot for `V3AccountSheet`.
@immutable
class AccountFormValidation {
  final String cleanNickname;
  final AccountLast4FieldEvaluation last4Eval;
  final String? nicknameError;
  final bool isValid;

  const AccountFormValidation({
    required this.cleanNickname,
    required this.last4Eval,
    this.nicknameError,
    required this.isValid,
  });
}

/// Evaluates the full Add / Edit account form.
AccountFormValidation evaluateAccountForm({
  required AccountKind kind,
  required String rawNickname,
  required String rawLast4,
  required int statementDay,
  required int? dueDay,
  required int topUpDay,
}) {
  final cleanNickname =
      rawNickname.trim().replaceAll(RegExp(r'\s+'), ' ');
  final nicknameError =
      cleanNickname.isEmpty ? 'Enter a nickname.' : null;
  final last4Eval = evaluateAccountLast4Field(rawLast4);

  final scheduleValid = kind == AccountKind.card
      ? (isValidCardStatementDay(statementDay) && isValidCardDueDay(dueDay))
      : isValidBankTopUpDay(topUpDay);

  return AccountFormValidation(
    cleanNickname: cleanNickname,
    last4Eval: last4Eval,
    nicknameError: nicknameError,
    isValid: nicknameError == null && last4Eval.isValid && scheduleValid,
  );
}

/// Formats a monthly day (`1..31`, or `0` for `"Last day"`) for row readouts on
/// `V3AccountSheet` (`"12th of every month"`, `"Last day of every month"`).
String formatAccountEveryMonthDayValue(int day) {
  if (day == kCardStatementLastDay) {
    return 'Last day of every month';
  }
  return '${formatAccountDayOrdinal(day)} of every month';
}

const List<String> _kAccountShortWeekdays = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Short weekday + date (`"Thu 12 Nov"`).
String formatAccountShortWeekdayDate(DateTime date) {
  final wd = _kAccountShortWeekdays[(date.weekday - 1).clamp(0, 6)];
  return '$wd ${date.day} ${shortAccountMonthName(date.month)}';
}

/// Live caption inside the card `"Statement day"` picker (`V3.5b` item 2).
String formatCardStatementDayPickerCaption({
  required int statementDay,
  required DateTime today,
}) {
  final schedule = computeCardNextStatement(
    statementDay: statementDay,
    today: today,
  );
  final nextStr = formatAccountShortWeekdayDate(schedule.nextStatementDate);
  if (statementDay == kCardStatementLastDay) {
    return 'Statement closes on the last day. Next one is $nextStr.';
  }
  return 'Statement closes on the ${formatAccountDayOrdinal(statementDay)}. '
      'Next one is $nextStr.';
}

/// Live caption inside the card optional `"Payment due day"` picker (`V3.5b`
/// item 2).
String formatCardDueDayPickerCaption({
  required int statementDay,
  required int dueDay,
  required DateTime today,
}) {
  final schedule = computeCardNextStatement(
    statementDay: statementDay,
    dueDay: dueDay,
    today: today,
  );
  final nextStr = formatAccountShortWeekdayDate(schedule.payByDate);
  if (dueDay == kCardStatementLastDay) {
    return 'Bill due on the last day. Next pay-by date is $nextStr.';
  }
  return 'Bill due on the ${formatAccountDayOrdinal(dueDay)}. '
      'Next pay-by date is $nextStr.';
}

/// Live caption inside the bank `"Top up reminder on"` picker (`V3.5b` item 2).
String formatBankTopUpDayPickerCaption({
  required int topUpDay,
  required DateTime today,
}) {
  final clamped = topUpDay.clamp(1, 31);
  final todayDate = DateTime(today.year, today.month, today.day);
  final thisMonthDay = resolveCardStatementDayInMonth(
    year: todayDate.year,
    month: todayDate.month,
    statementDay: clamped,
  );
  final thisMonthDate = DateTime(todayDate.year, todayDate.month, thisMonthDay);
  final DateTime nextReminder;
  if (!thisMonthDate.isBefore(todayDate)) {
    nextReminder = thisMonthDate;
  } else {
    final nextAnchor = DateTime.utc(todayDate.year, todayDate.month + 1, 1);
    final nextMonthDay = resolveCardStatementDayInMonth(
      year: nextAnchor.year,
      month: nextAnchor.month,
      statementDay: clamped,
    );
    nextReminder = DateTime(nextAnchor.year, nextAnchor.month, nextMonthDay);
  }
  final nextStr = formatAccountShortWeekdayDate(nextReminder);
  return 'Reminds you on the ${formatAccountDayOrdinal(clamped)}. '
      'Next reminder is $nextStr.';
}

/// Helper line rendered beneath the schedule rows on `V3AccountSheet` (`V3.5b`
/// item 2 & `486:34200`).
String formatAccountSheetScheduleNote({
  required AccountKind kind,
  required int statementDay,
  required int? dueDay,
  required int topUpDay,
  required DateTime today,
}) {
  if (kind == AccountKind.bank) {
    return 'Cove can’t see the balance. '
        'It reminds you to top up on the ${formatAccountDayOrdinal(topUpDay.clamp(1, 31))}.';
  }

  final schedule = computeCardNextStatement(
    statementDay: statementDay,
    dueDay: dueDay,
    today: today,
  );
  if (schedule.isDueDayInferred) {
    return 'Next statement ${schedule.nextStatementShortLabel} · '
        '${schedule.payByLabel} ($kInferredCardDueOffsetDays days after statement).';
  }
  return 'Next statement ${schedule.nextStatementShortLabel} · '
      '${schedule.payByLabel}.';
}

/// Post-save toast copy for a newly added bank account or card (`3.2 s`, Undo).
String formatAccountAddedToastMessage({
  required String nickname,
  required String last4,
}) {
  final label = formatAccountDisplayLabel(nickname: nickname, last4: last4);
  return '$label added';
}

/// Toast copy after editing an account (`3.2 s`, Undo).
const String kAccountEditedToastMessage = 'Changes saved';

/// Toast copy after stopping tracking (`3.2 s`, Undo).
String formatAccountStoppedToastMessage(LocalAccount account) {
  final label = formatAccountDisplayLabel(
    nickname: account.nickname,
    last4: account.last4,
  );
  return 'Stopped tracking $label';
}

/// Toast copy after resuming tracking (`3.2 s`, Undo).
String formatAccountResumedToastMessage(LocalAccount account) {
  final label = formatAccountDisplayLabel(
    nickname: account.nickname,
    last4: account.last4,
  );
  return 'Tracking $label again';
}

/// Toast copy after deleting an unlinked account (`3.2 s`, Undo).
String formatAccountDeletedToastMessage(LocalAccount account) {
  final label = formatAccountDisplayLabel(
    nickname: account.nickname,
    last4: account.last4,
  );
  return '$label deleted';
}

/// Toast copy after confirming `"Link them"` on `V3EmiLinkOfferSheet`.
String formatEmiLinkOfferToastMessage({
  required int count,
  required String cardNickname,
}) {
  final cleanName =
      cardNickname.trim().isNotEmpty ? cardNickname.trim() : 'card';
  final word = count == 1 ? 'EMI' : 'EMIs';
  return 'Linked $count $word to $cleanName';
}

/// Summarises what links to an account when delete is blocked and `"Stop
/// tracking"` is offered instead (`V3.5a` item 3 & `V3.5b` item 2).
String formatAccountLinkedRecordsSummary({
  required String displayLabel,
  required AccountLinkCounts counts,
}) {
  final parts = <String>[];
  if (counts.spendCount > 0) {
    parts.add(
      '${counts.spendCount} ${counts.spendCount == 1 ? 'spend' : 'spends'}',
    );
  }
  if (counts.billCount > 0) {
    parts.add(
      '${counts.billCount} ${counts.billCount == 1 ? 'bill' : 'bills'}',
    );
  }
  if (counts.loanCount > 0) {
    parts.add(
      '${counts.loanCount} ${counts.loanCount == 1 ? 'EMI' : 'EMIs'}',
    );
  }
  if (counts.incomeCount > 0) {
    parts.add(
      '${counts.incomeCount} ${counts.incomeCount == 1 ? 'income' : 'incomes'}',
    );
  }
  if (counts.savingsCount > 0) {
    parts.add(
      '${counts.savingsCount} ${counts.savingsCount == 1 ? 'saving' : 'savings'}',
    );
  }

  final String joined;
  if (parts.isEmpty) {
    joined = 'your records';
  } else if (parts.length == 1) {
    joined = parts.single;
  } else if (parts.length == 2) {
    joined = '${parts[0]} and ${parts[1]}';
  } else {
    joined =
        '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';
  }

  return '$displayLabel is linked to $joined, so Cove keeps it for past months. '
      'Stop tracking to hide it from new picks.';
}
