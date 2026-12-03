import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;

/// Outbox / blind-relay event types for Cove v3 Commitments (`V3.4a`, schema v17).
abstract final class CommitmentEventTypes {
  static const String subscriptionAdded = 'subscription_added';
  static const String subscriptionUpdated = 'subscription_updated';
  static const String subscriptionCancelled = 'subscription_cancelled';
  static const String subscriptionReactivated = 'subscription_reactivated';
  static const String subscriptionDeleted = 'subscription_deleted';

  /// Upserts a `LocalCommitmentPayments` row for `(subscriptionId, dueOn)`.
  static const String paymentUpdated = 'commitment_payment_updated';

  /// Deletes and tombstones a `LocalCommitmentPayments` row for `(subscriptionId, dueOn)`.
  static const String paymentDeleted = 'commitment_payment_deleted';

  static const List<String> paymentEvents = <String>[
    paymentUpdated,
    paymentDeleted,
  ];

  /// Events replayed once when a `v16` (or earlier) device upgrades to `v17` so
  /// any v17 columns on `subscription_added` / `subscription_updated` and any
  /// ignored `commitment_payment_*` events converge immediately.
  static const List<String> v17CatchupEvents = <String>[
    subscriptionAdded,
    subscriptionUpdated,
    paymentUpdated,
    paymentDeleted,
  ];
}

/// Canonical `dueDay` value (`31`) representing the 31st / last day of shorter
/// months (`28` in Feb 2026, `29` in Feb 2028, `30` in Apr/Jun/Sep/Nov, `31`
/// in 31-day months).
const int kCommitmentLastDayOfMonth = 31;

/// Stored commitment kind (`LocalSubscriptions.kind`, schema v17).
///
/// Savings / SIP commitments (`isLegacySavingsCommitment`) keep `kind == null`
/// so they never appear as bills, subscriptions, or loans; Savings reads them
/// as SIPs (`V3.6a`).
enum CommitmentKind {
  bill('bill'),
  subscription('subscription'),
  loan('loan');

  final String wireValue;
  const CommitmentKind(this.wireValue);

  static CommitmentKind? tryFromWire(String? raw) {
    for (final k in CommitmentKind.values) {
      if (k.wireValue == raw) return k;
    }
    return null;
  }
}

/// Stored loan sub-type (`LocalSubscriptions.loanType`, schema v17).
enum CommitmentLoanType {
  bank('bank'),
  cardEmi('card_emi'),
  merchantEmi('merchant_emi');

  final String wireValue;
  const CommitmentLoanType(this.wireValue);

  static CommitmentLoanType? tryFromWire(String? raw) {
    for (final t in CommitmentLoanType.values) {
      if (t.wireValue == raw) return t;
    }
    return null;
  }
}

/// How a bill, subscription, or loan EMI is marked paid
/// (`LocalSubscriptions.markedHow`, schema v17).
enum CommitmentMarkedHow {
  auto('auto'),
  manual('manual');

  final String wireValue;
  const CommitmentMarkedHow(this.wireValue);

  static CommitmentMarkedHow? tryFromWire(String? raw) {
    for (final m in CommitmentMarkedHow.values) {
      if (m.wireValue == raw) return m;
    }
    return null;
  }

  static CommitmentMarkedHow fromWire(
    String? raw, {
    CommitmentMarkedHow fallback = CommitmentMarkedHow.manual,
  }) {
    return tryFromWire(raw) ?? fallback;
  }
}

/// Who pays a bill, subscription, or loan (`LocalSubscriptions.whoPays`,
/// schema v17).
enum CommitmentWhoPays {
  you('you'),
  ancy('ancy'),
  both('both');

  final String wireValue;
  const CommitmentWhoPays(this.wireValue);

  static CommitmentWhoPays? tryFromWire(String? raw) {
    for (final w in CommitmentWhoPays.values) {
      if (w.wireValue == raw) return w;
    }
    return null;
  }
}

/// Loan interest kind (`LocalSubscriptions.interestKind`, schema v17).
enum CommitmentInterestKind {
  rate('rate'),
  noCost('no_cost');

  final String wireValue;
  const CommitmentInterestKind(this.wireValue);

  static CommitmentInterestKind? tryFromWire(String? raw) {
    for (final k in CommitmentInterestKind.values) {
      if (k.wireValue == raw) return k;
    }
    return null;
  }
}

/// How a loan was closed (`LocalSubscriptions.closedHow`, schema v17).
enum CommitmentClosedHow {
  paidOff('paid_off'),
  early('early');

  final String wireValue;
  const CommitmentClosedHow(this.wireValue);

  static CommitmentClosedHow? tryFromWire(String? raw) {
    for (final h in CommitmentClosedHow.values) {
      if (h.wireValue == raw) return h;
    }
    return null;
  }
}

/// Stored state of a row in `LocalCommitmentPayments.state` (schema v17).
enum CommitmentPaymentState {
  paid('paid'),
  missed('missed'),
  skipped('skipped');

  final String wireValue;
  const CommitmentPaymentState(this.wireValue);

  static CommitmentPaymentState? tryFromWire(String? raw) {
    for (final s in CommitmentPaymentState.values) {
      if (s.wireValue == raw) return s;
    }
    return null;
  }
}

/// Provenance of a row in `LocalCommitmentPayments.source` (schema v17).
enum CommitmentPaymentSource {
  exact('exact'),
  inferred('inferred'),
  auto('auto');

  final String wireValue;
  const CommitmentPaymentSource(this.wireValue);

  static CommitmentPaymentSource? tryFromWire(String? raw) {
    for (final s in CommitmentPaymentSource.values) {
      if (s.wireValue == raw) return s;
    }
    return null;
  }
}

/// Canonical monthly bill categories in Figma `486:16384` order (excluding
/// placeholder `"Lyla & Cabo"` per `V3.4d` item 1).
const List<String> kCanonicalBillCategories = <String>[
  'Rent',
  'Home',
  'Internet',
  'Phone',
  'Car',
  'Insurance',
];

/// Canonical subscription categories in Figma `486:16481` order (`V3.4a`
/// decision 2 & `V3.4d` item 2).
const List<String> kCanonicalSubscriptionCategories = <String>[
  'Streaming',
  'Music',
  'Cloud',
  'Software',
  'Shopping',
  'Fitness',
];

final Set<String> _kLowerBillCategories = <String>{
  for (final c in kCanonicalBillCategories) c.toLowerCase(),
};

final Set<String> _kLowerSubscriptionCategories = <String>{
  for (final c in kCanonicalSubscriptionCategories) c.toLowerCase(),
};

final RegExp _commitmentMonthPattern = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$');
final RegExp _commitmentDatePattern =
    RegExp(r'^(\d{4})-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$');

/// Parses the number of months represented by a commitment `billingCycle`.
int parseCommitmentCycleMonths(String cycle) {
  final lower = cycle.toLowerCase().trim();
  if (lower == 'monthly' || lower == 'month') return 1;
  if (lower == 'annual' || lower == 'yearly' || lower == 'year') return 12;
  if (lower == 'quarterly') return 3;
  if (lower == 'biannual' || lower == 'semi-annual') return 6;
  final match = RegExp(r'\d+').firstMatch(lower);
  if (match != null) {
    final n = int.tryParse(match.group(0)!);
    if (n != null && n > 0) return n;
  }
  return 1;
}

/// Returns the number of calendar days (`28`, `29`, `30`, or `31`) in
/// `(year, month)`.
int daysInCommitmentCalendarMonth(int year, int month) =>
    DateTime.utc(year, month + 1, 0).day;

/// Returns `true` when [month] is a valid canonical `'YYYY-MM'` month key.
bool isValidCommitmentMonthKey(String month) =>
    _commitmentMonthPattern.hasMatch(month);

/// Formats [date] as a canonical `'YYYY-MM'` month key.
String formatCommitmentMonthKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}';

/// Parses a validated `'YYYY-MM'` [month] key into `(year, month)`.
({int year, int month}) parseCommitmentMonthKey(String month) {
  final match = _commitmentMonthPattern.firstMatch(month);
  if (match == null) {
    throw ArgumentError.value(
      month,
      'month',
      'Expected canonical YYYY-MM month key.',
    );
  }
  return (
    year: int.parse(match.group(1)!),
    month: int.parse(match.group(2)!),
  );
}

/// Shifts a canonical `'YYYY-MM'` [month] key by [deltaMonths] (positive or
/// negative) and returns the resulting `'YYYY-MM'` key.
String addCommitmentMonths(String month, int deltaMonths) {
  final parsed = parseCommitmentMonthKey(month);
  final shifted = DateTime.utc(parsed.year, parsed.month + deltaMonths, 1);
  return formatCommitmentMonthKey(shifted);
}

/// Returns the signed month distance `(b - a)` between two `'YYYY-MM'` keys.
int commitmentMonthDifference(String fromMonth, String toMonth) {
  final a = parseCommitmentMonthKey(fromMonth);
  final b = parseCommitmentMonthKey(toMonth);
  return (b.year - a.year) * 12 + (b.month - a.month);
}

/// Returns `true` when [date] is a valid real calendar date in `'YYYY-MM-DD'`.
bool isValidCommitmentDateKey(String date) {
  final match = _commitmentDatePattern.firstMatch(date);
  if (match == null) return false;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  return day <= daysInCommitmentCalendarMonth(year, month);
}

/// Formats [date] as a canonical `'YYYY-MM-DD'` calendar date key.
String formatCommitmentDateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Parses a validated `'YYYY-MM-DD'` [date] key into a local midnight [DateTime].
DateTime parseCommitmentDateKey(String date) {
  if (!isValidCommitmentDateKey(date)) {
    throw ArgumentError.value(
      date,
      'date',
      'Expected valid calendar date in YYYY-MM-DD format.',
    );
  }
  final parts = date.split('-');
  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

/// Returns `true` when [dueDay] is within the valid `1..31` range.
bool isValidCommitmentDueDay(int dueDay) => dueDay >= 1 && dueDay <= 31;

/// Pure reading rule (`V3.4a` item 3): resolves the effective due day (`1..31`)
/// of a bill or EMI for `(year, month)`.
///
/// - When [lastDay] is `true`, always returns the last calendar day of
///   `(year, month)` (`28` in Feb 2026, `29` in Feb 2028, `30` in April, `31`
///   in October).
/// - Otherwise validates `dueDay` in `1..31` and clamps `29..31` to the month's
///   real length (`dueDay == 31` resolves to `28` in Feb 2026, `29` in leap-year
///   Feb 2028, `30` in 30-day months, and `31` in 31-day months).
int resolveCommitmentDueDay({
  required int year,
  required int month,
  required int dueDay,
  bool lastDay = false,
}) {
  final dim = daysInCommitmentCalendarMonth(year, month);
  if (lastDay) return dim;
  if (!isValidCommitmentDueDay(dueDay)) {
    throw ArgumentError.value(
      dueDay,
      'dueDay',
      'Commitment dueDay must be between 1 and 31.',
    );
  }
  return math.min(dueDay, dim);
}

/// Pure reading rule (`V3.4a` item 3): resolves the canonical `'YYYY-MM-DD'`
/// due date string of a bill or EMI in `'YYYY-MM'` [month].
String resolveCommitmentDueDateKey({
  required String month,
  required int dueDay,
  bool lastDay = false,
}) {
  final parsed = parseCommitmentMonthKey(month);
  final day = resolveCommitmentDueDay(
    year: parsed.year,
    month: parsed.month,
    dueDay: dueDay,
    lastDay: lastDay,
  );
  return '$month-${day.toString().padLeft(2, '0')}';
}

/// Pure reading rule (`V3.4a` item 3): resolves the calendar [DateTime] due
/// date of a bill or EMI in `'YYYY-MM'` [month].
DateTime resolveCommitmentDueDate({
  required String month,
  required int dueDay,
  bool lastDay = false,
}) {
  final parsed = parseCommitmentMonthKey(month);
  final day = resolveCommitmentDueDay(
    year: parsed.year,
    month: parsed.month,
    dueDay: dueDay,
    lastDay: lastDay,
  );
  return DateTime(parsed.year, parsed.month, day);
}

// =============================================================================
// SCHEMA V17 NON-DESTRUCTIVE BACK-FILL RULES (`V3.4a` item 2 & Phase 4 Decisions)
// =============================================================================

/// Returns `true` when raw v2 subscription fields represent a savings / SIP
/// commitment (a SIP, read by Savings, `V3.6a`), matching `isSavingsCommitment` in
/// `subscription_controller.dart`.
bool isLegacySavingsCommitmentFields({
  required String name,
  String? category,
  DateTime? endDate,
  int? totalInstallments,
}) {
  final isEmi =
      endDate != null || (totalInstallments != null && totalInstallments > 0);
  if (isEmi) return false;
  final cat = (category ?? '').trim().toLowerCase();
  final lowerName = name.trim().toLowerCase();
  if (cat == 'savings' ||
      cat == 'sip' ||
      cat == 'investment' ||
      cat == 'investments' ||
      cat == 'mutual_funds' ||
      cat == 'gold_sip') {
    return true;
  }
  return lowerName.contains('sip') ||
      lowerName.contains('mutual fund') ||
      lowerName.contains('savings');
}

/// Inferred `loanType` result with provenance for audit reporting (`V3.4a` item 2).
@immutable
class InferredLoanTypeResult {
  final CommitmentLoanType loanType;
  final bool hadToGuess;
  final String? guessReason;

  const InferredLoanTypeResult({
    required this.loanType,
    required this.hadToGuess,
    this.guessReason,
  });
}

final RegExp _kExplicitCardWordPattern = RegExp(
  r'\b(cards?|credit\s*card)\b',
  caseSensitive: false,
);
final RegExp _kCardLinePattern = RegExp(
  r'\b(amex|american\s*express|regalia|infinia|millennia|sapphiro|coral|rubyx|emergent|diners|magnus|atlas|vistara)\b|icici\s+amazon\s+pay',
  caseSensitive: false,
);
final RegExp _kExplicitMerchantWordPattern = RegExp(
  r'\b(merchant|pay\s*later|bnpl)\b',
  caseSensitive: false,
);
final RegExp _kMerchantBrandPattern = RegExp(
  r'\b(pepperfry|bajaj\s+finserv|paytm|simpl|lazypay|zestmoney|axio|snapmint|flipkart|myntra|croma|reliance\s+digital|ikea|urban\s+ladder)\b',
  caseSensitive: false,
);
final RegExp _kExplicitBankInstitutionPattern = RegExp(
  r'\b(bank|sbi|hdfc|icici|axis|kotak|idfc|indusind|yes\s+bank|canara|bob|pnb|federal)\b',
  caseSensitive: false,
);

/// Infers `CommitmentLoanType` (`'bank' | 'card_emi' | 'merchant_emi'`) from
/// v2's `financedThrough` text per Phase 4 decision 3:
/// - Names a card -> `'card_emi'`
/// - Names a merchant / pay-later provider -> `'merchant_emi'`
/// - Otherwise -> `'bank'`
InferredLoanTypeResult inferLoanTypeFromFinancedThrough(String? financedThrough) {
  final raw = (financedThrough ?? '').trim();
  if (raw.isEmpty) {
    return const InferredLoanTypeResult(
      loanType: CommitmentLoanType.bank,
      hadToGuess: true,
      guessReason: 'financedThrough is empty; defaulted loanType to bank',
    );
  }

  if (_kExplicitCardWordPattern.hasMatch(raw)) {
    return const InferredLoanTypeResult(
      loanType: CommitmentLoanType.cardEmi,
      hadToGuess: false,
    );
  }
  if (_kCardLinePattern.hasMatch(raw) && !raw.toLowerCase().contains('bank')) {
    return InferredLoanTypeResult(
      loanType: CommitmentLoanType.cardEmi,
      hadToGuess: true,
      guessReason:
          "financedThrough '$raw' matched a card product name without saying 'card' -> inferred card_emi",
    );
  }

  if (_kExplicitMerchantWordPattern.hasMatch(raw)) {
    return const InferredLoanTypeResult(
      loanType: CommitmentLoanType.merchantEmi,
      hadToGuess: false,
    );
  }
  if (_kMerchantBrandPattern.hasMatch(raw)) {
    return InferredLoanTypeResult(
      loanType: CommitmentLoanType.merchantEmi,
      hadToGuess: false,
    );
  }

  if (_kExplicitBankInstitutionPattern.hasMatch(raw)) {
    return const InferredLoanTypeResult(
      loanType: CommitmentLoanType.bank,
      hadToGuess: false,
    );
  }

  return InferredLoanTypeResult(
    loanType: CommitmentLoanType.bank,
    hadToGuess: true,
    guessReason:
        "financedThrough '$raw' did not name a card or merchant -> defaulted loanType to bank",
  );
}

/// Infers `CommitmentWhoPays` (`'you' | 'ancy' | 'both'`) from v2 `paidBy` /
/// `createdBy` and optional `homeCreatorId`.
CommitmentWhoPays inferWhoPaysFromLegacyFields({
  String? paidBy,
  String? createdBy,
  String? homeCreatorId,
}) {
  final pb = (paidBy ?? '').trim();
  final lowerPb = pb.toLowerCase();
  if (lowerPb == 'split' ||
      lowerPb == '50/50' ||
      lowerPb == 'split_50_50' ||
      lowerPb == 'split (50/50)' ||
      lowerPb == 'both') {
    return CommitmentWhoPays.both;
  }
  if (lowerPb == 'partner' ||
      lowerPb == 'partner_user' ||
      lowerPb == 'partner-user-sarah' ||
      lowerPb == 'ancy' ||
      lowerPb == 'user_ancy' ||
      lowerPb == 'taylor') {
    return CommitmentWhoPays.ancy;
  }
  if (lowerPb == 'me' ||
      lowerPb == 'you' ||
      lowerPb == 'user_alex' ||
      lowerPb == 'user_saba' ||
      lowerPb == 'local_user') {
    return CommitmentWhoPays.you;
  }

  final cleanHomeCreator = homeCreatorId?.trim();
  final effectiveUserId =
      pb.isNotEmpty ? pb : (createdBy?.trim().isNotEmpty == true ? createdBy!.trim() : null);
  if (cleanHomeCreator != null &&
      cleanHomeCreator.isNotEmpty &&
      effectiveUserId != null &&
      effectiveUserId.isNotEmpty) {
    return effectiveUserId == cleanHomeCreator
        ? CommitmentWhoPays.you
        : CommitmentWhoPays.ancy;
  }

  return CommitmentWhoPays.you;
}

/// Specification of a single inferred `LocalCommitmentPayments` row written
/// during v17 migration (or when adding a loan with `"EMIs already paid"`).
@immutable
class InferredCommitmentPaymentSpec {
  final String id;
  final String subscriptionId;
  final String dueOn;
  final String state;
  final String paidOn;
  final double amount;
  final String source;
  final String? markedBy;
  final DateTime markedAtUtc;

  const InferredCommitmentPaymentSpec({
    required this.id,
    required this.subscriptionId,
    required this.dueOn,
    required this.state,
    required this.paidOn,
    required this.amount,
    required this.source,
    required this.markedBy,
    required this.markedAtUtc,
  });
}

/// Input snapshot of a legacy v2 `local_subscriptions` row for v17 back-fill.
@immutable
class LegacySubscriptionBackfillInput {
  final String id;
  final String homeId;
  final String name;
  final double amount;
  final String billingCycle;
  final DateTime nextBillingDate;
  final String? category;
  final bool isActive;
  final bool isPrivate;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime? endDate;
  final String? paidBy;
  final String? financedThrough;
  final int? totalInstallments;
  final int? paidInstallments;
  final String? homeCreatorId;

  const LegacySubscriptionBackfillInput({
    required this.id,
    required this.homeId,
    required this.name,
    required this.amount,
    required this.billingCycle,
    required this.nextBillingDate,
    this.category,
    required this.isActive,
    required this.isPrivate,
    this.createdBy,
    required this.createdAt,
    this.endDate,
    this.paidBy,
    this.financedThrough,
    this.totalInstallments,
    this.paidInstallments,
    this.homeCreatorId,
  });
}

/// Computed v17 back-fill values and audit metadata for one legacy row.
@immutable
class LegacySubscriptionBackfillPlan {
  final String id;
  final String name;

  /// `true` when the row is a savings / SIP commitment and must be left alone
  /// (`kind == null`, zero inferred payments).
  final bool isSavingsLeftAlone;

  final CommitmentKind? kind;
  final CommitmentLoanType? loanType;
  final String? lender;
  final int? dueDay;
  final CommitmentMarkedHow? markedHow;
  final CommitmentWhoPays? whoPays;
  final String? firstEmiMonth;
  final List<InferredCommitmentPaymentSpec> inferredPayments;

  /// Human-readable notes when an inferred rule had to guess on this row.
  final List<String> guessReasons;

  const LegacySubscriptionBackfillPlan({
    required this.id,
    required this.name,
    required this.isSavingsLeftAlone,
    this.kind,
    this.loanType,
    this.lender,
    this.dueDay,
    this.markedHow,
    this.whoPays,
    this.firstEmiMonth,
    this.inferredPayments = const <InferredCommitmentPaymentSpec>[],
    this.guessReasons = const <String>[],
  });

  bool get hadToGuess => guessReasons.isNotEmpty;
}

///Aggregate report of a v17 back-fill run (`V3.4a` items 2 & 7).
@immutable
class CommitmentBackfillAuditReport {
  final int totalRows;
  final int billCount;
  final int subscriptionCount;
  final int loanCount;
  final int savingsLeftAloneCount;
  final int bankLoanCount;
  final int cardEmiCount;
  final int merchantEmiCount;
  final int inferredPaymentCount;
  final List<LegacySubscriptionBackfillPlan> plans;
  final List<LegacySubscriptionBackfillPlan> guessedRows;

  const CommitmentBackfillAuditReport({
    required this.totalRows,
    required this.billCount,
    required this.subscriptionCount,
    required this.loanCount,
    required this.savingsLeftAloneCount,
    required this.bankLoanCount,
    required this.cardEmiCount,
    required this.merchantEmiCount,
    required this.inferredPaymentCount,
    required this.plans,
    required this.guessedRows,
  });
}

/// Builds deterministic inferred `LocalCommitmentPayments` specs for a loan's
/// prior `paidCount` installments before `nextBillingDate` (or starting at
/// `firstEmiMonth` when `anchorFirstEmiMonth` is supplied).
List<InferredCommitmentPaymentSpec> buildInferredLoanPayments({
  required String subscriptionId,
  required int paidCount,
  required int dueDay,
  required double amount,
  required DateTime markedAtUtc,
  String? markedBy,
  int cycleMonths = 1,
  String? nextBillingMonthKey,
  String? firstEmiMonthKey,
}) {
  if (paidCount <= 0) return const <InferredCommitmentPaymentSpec>[];
  final String startMonth;
  if (firstEmiMonthKey != null && isValidCommitmentMonthKey(firstEmiMonthKey)) {
    startMonth = firstEmiMonthKey;
  } else if (nextBillingMonthKey != null &&
      isValidCommitmentMonthKey(nextBillingMonthKey)) {
    startMonth = addCommitmentMonths(
      nextBillingMonthKey,
      -paidCount * cycleMonths,
    );
  } else {
    throw ArgumentError(
      'Either firstEmiMonthKey or nextBillingMonthKey must be provided.',
    );
  }

  final cleanMarkedBy =
      (markedBy != null && markedBy.trim().isNotEmpty) ? markedBy.trim() : null;
  final specs = <InferredCommitmentPaymentSpec>[];
  for (var i = 0; i < paidCount; i++) {
    final monthKey = addCommitmentMonths(startMonth, i * cycleMonths);
    final dueOn = resolveCommitmentDueDateKey(
      month: monthKey,
      dueDay: dueDay,
    );
    specs.add(
      InferredCommitmentPaymentSpec(
        id: 'inferred_${subscriptionId}_$dueOn',
        subscriptionId: subscriptionId,
        dueOn: dueOn,
        state: CommitmentPaymentState.paid.wireValue,
        paidOn: dueOn,
        amount: amount,
        source: CommitmentPaymentSource.inferred.wireValue,
        markedBy: cleanMarkedBy,
        markedAtUtc: markedAtUtc,
      ),
    );
  }
  return List<InferredCommitmentPaymentSpec>.unmodifiable(specs);
}

/// Pure v17 back-fill rule (`V3.4a` item 2 & Phase 4 decisions):
/// 1. Leaves savings / SIP commitments (`isLegacySavingsCommitmentFields`)
///    completely untouched (`isSavingsLeftAlone == true`, all v17 fields null).
/// 2. Classifies rows with `totalInstallments > 0` or `endDate != null` as
///    `kind = 'loan'`, infers `loanType` (`'bank' | 'card_emi' | 'merchant_emi'`)
///    and `lender` from `financedThrough`, computes `firstEmiMonth` from
///    `nextBillingDate` and `paidInstallments`, and generates `N` inferred
///    `'paid'` records (`source = 'inferred'`).
/// 3. Classifies remaining rows as `'subscription'` when `category` is one of
///    `Streaming, Music, Cloud, Software, Shopping, Fitness`, else `'bill'`.
/// 4. Sets `dueDay` from `nextBillingDate` and `markedHow = 'manual'` (since v2
///    stored no auto flag).
LegacySubscriptionBackfillPlan classifyLegacySubscriptionForV17(
  LegacySubscriptionBackfillInput row,
) {
  if (isLegacySavingsCommitmentFields(
    name: row.name,
    category: row.category,
    endDate: row.endDate,
    totalInstallments: row.totalInstallments,
  )) {
    return LegacySubscriptionBackfillPlan(
      id: row.id,
      name: row.name,
      isSavingsLeftAlone: true,
    );
  }

  final billingLocal = row.nextBillingDate.toLocal();
  final dueDay = billingLocal.day.clamp(1, 31);
  final whoPays = inferWhoPaysFromLegacyFields(
    paidBy: row.paidBy,
    createdBy: row.createdBy,
    homeCreatorId: row.homeCreatorId,
  );
  final guesses = <String>[];

  final isLoan = row.endDate != null ||
      (row.totalInstallments != null && row.totalInstallments! > 0);

  if (isLoan) {
    final inferredType = inferLoanTypeFromFinancedThrough(row.financedThrough);
    if (inferredType.hadToGuess && inferredType.guessReason != null) {
      guesses.add(inferredType.guessReason!);
    }

    final cleanLender = (row.financedThrough ?? '').trim();
    final cycleMonths = parseCommitmentCycleMonths(row.billingCycle);
    final paidCount =
        (row.paidInstallments != null && row.paidInstallments! > 0)
            ? row.paidInstallments!
            : 0;
    final billingMonthKey = formatCommitmentMonthKey(billingLocal);

    final String firstEmiMonth;
    if (row.paidInstallments == null &&
        row.totalInstallments != null &&
        row.totalInstallments! > 0 &&
        row.endDate != null) {
      final endMonthKey = formatCommitmentMonthKey(row.endDate!.toLocal());
      firstEmiMonth = addCommitmentMonths(
        endMonthKey,
        -(row.totalInstallments! - 1) * cycleMonths,
      );
      guesses.add(
        'paidInstallments was null; derived firstEmiMonth from endDate and totalInstallments',
      );
    } else {
      firstEmiMonth = addCommitmentMonths(
        billingMonthKey,
        -paidCount * cycleMonths,
      );
      if (row.paidInstallments == null) {
        guesses.add(
          'paidInstallments was null; defaulted paid count to 0 for firstEmiMonth',
        );
      }
    }

    final effectiveMarker = (row.paidBy != null && row.paidBy!.trim().isNotEmpty)
        ? row.paidBy!.trim()
        : row.createdBy;
    final inferredPayments = buildInferredLoanPayments(
      subscriptionId: row.id,
      paidCount: paidCount,
      dueDay: dueDay,
      amount: row.amount,
      markedAtUtc: row.createdAt.toUtc(),
      markedBy: effectiveMarker,
      cycleMonths: cycleMonths,
      nextBillingMonthKey: billingMonthKey,
    );

    return LegacySubscriptionBackfillPlan(
      id: row.id,
      name: row.name,
      isSavingsLeftAlone: false,
      kind: CommitmentKind.loan,
      loanType: inferredType.loanType,
      lender: cleanLender.isNotEmpty ? cleanLender : null,
      dueDay: dueDay,
      markedHow: CommitmentMarkedHow.manual,
      whoPays: whoPays,
      firstEmiMonth: firstEmiMonth,
      inferredPayments: inferredPayments,
      guessReasons: List<String>.unmodifiable(guesses),
    );
  }

  final rawCat = (row.category ?? '').trim();
  final lowerCat = rawCat.toLowerCase();
  final CommitmentKind kind;
  if (_kLowerSubscriptionCategories.contains(lowerCat)) {
    kind = CommitmentKind.subscription;
  } else {
    kind = CommitmentKind.bill;
    if (rawCat.isEmpty) {
      guesses.add("category is empty; defaulted kind to 'bill'");
    } else if (!_kLowerBillCategories.contains(lowerCat)) {
      guesses.add(
        "category '$rawCat' is outside the 6 canonical bill & 6 subscription categories -> defaulted kind to 'bill'",
      );
    }
  }

  return LegacySubscriptionBackfillPlan(
    id: row.id,
    name: row.name,
    isSavingsLeftAlone: false,
    kind: kind,
    loanType: null,
    lender: null,
    dueDay: dueDay,
    markedHow: CommitmentMarkedHow.manual,
    whoPays: whoPays,
    firstEmiMonth: null,
    inferredPayments: const <InferredCommitmentPaymentSpec>[],
    guessReasons: List<String>.unmodifiable(guesses),
  );
}

/// Evaluates [classifyLegacySubscriptionForV17] across [rows] and summarizes
/// counts per `kind`, per `loanType`, inferred payments, and any row where an
/// inferred rule had to guess.
CommitmentBackfillAuditReport auditLegacyCommitmentBackfill(
  Iterable<LegacySubscriptionBackfillInput> rows,
) {
  final plans = <LegacySubscriptionBackfillPlan>[];
  final guessed = <LegacySubscriptionBackfillPlan>[];
  var billCount = 0;
  var subscriptionCount = 0;
  var loanCount = 0;
  var savingsCount = 0;
  var bankCount = 0;
  var cardEmiCount = 0;
  var merchantEmiCount = 0;
  var inferredPaymentCount = 0;

  for (final row in rows) {
    final plan = classifyLegacySubscriptionForV17(row);
    plans.add(plan);
    if (plan.hadToGuess) {
      guessed.add(plan);
    }
    if (plan.isSavingsLeftAlone) {
      savingsCount++;
      continue;
    }
    switch (plan.kind) {
      case CommitmentKind.bill:
        billCount++;
      case CommitmentKind.subscription:
        subscriptionCount++;
      case CommitmentKind.loan:
        loanCount++;
        switch (plan.loanType) {
          case CommitmentLoanType.bank:
            bankCount++;
          case CommitmentLoanType.cardEmi:
            cardEmiCount++;
          case CommitmentLoanType.merchantEmi:
            merchantEmiCount++;
          case null:
            break;
        }
      case null:
        break;
    }
    inferredPaymentCount += plan.inferredPayments.length;
  }

  return CommitmentBackfillAuditReport(
    totalRows: plans.length,
    billCount: billCount,
    subscriptionCount: subscriptionCount,
    loanCount: loanCount,
    savingsLeftAloneCount: savingsCount,
    bankLoanCount: bankCount,
    cardEmiCount: cardEmiCount,
    merchantEmiCount: merchantEmiCount,
    inferredPaymentCount: inferredPaymentCount,
    plans: List<LegacySubscriptionBackfillPlan>.unmodifiable(plans),
    guessedRows: List<LegacySubscriptionBackfillPlan>.unmodifiable(guessed),
  );
}
