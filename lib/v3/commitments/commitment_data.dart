import 'dart:convert';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/utils/uuid_generator.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../features/subscriptions/commitment_models.dart';
import '../../features/subscriptions/subscription_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../home/home_headline.dart';
import 'commitment_backfill.dart';
import 'commitment_due_maths.dart';

const List<String> _kShortMonthNames = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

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

int _commitmentPaise(num amount) {
  final val = amount.toDouble();
  if (!val.isFinite || val == 0.0) return 0;
  final mag = (val.abs() * 100.0 + 0.5 + 1e-11).floor();
  return val < 0 ? -mag : mag;
}

bool _sameCommitmentAmount(double? a, double? b) {
  if (a == null && b == null) return true;
  if (a == null || b == null) return false;
  return _commitmentPaise(a) == _commitmentPaise(b);
}

/// Custom unequal split stored in `LocalSubscriptions.splitJson` when
/// `whoPays == 'both'` (`V3.4a` item 1: `"Both, ₹750 each" when not equal`).
@immutable
class CommitmentCustomSplit {
  final double youAmount;
  final double ancyAmount;

  const CommitmentCustomSplit({
    required this.youAmount,
    required this.ancyAmount,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'you': youAmount,
        'ancy': ancyAmount,
      };

  String encode() => jsonEncode(toJson());

  static CommitmentCustomSplit? tryDecode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final you = (decoded['you'] as num?)?.toDouble();
      final ancy = (decoded['ancy'] as num?)?.toDouble();
      if (you == null ||
          ancy == null ||
          !you.isFinite ||
          !ancy.isFinite ||
          you < 0 ||
          ancy < 0) {
        return null;
      }
      return CommitmentCustomSplit(youAmount: you, ancyAmount: ancy);
    } catch (_) {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommitmentCustomSplit &&
          _sameCommitmentAmount(youAmount, other.youAmount) &&
          _sameCommitmentAmount(ancyAmount, other.ancyAmount);

  @override
  int get hashCode => Object.hash(
        _commitmentPaise(youAmount),
        _commitmentPaise(ancyAmount),
      );
}

/// Validates an optional loan account last-4 string (`V3.4a` item 1 & Rule 7:
/// never store full card or loan account numbers; digits only, at most 4).
String? sanitizeLoanAccountLast4(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final unmasked = trimmed.replaceAll(RegExp(r'[•*\s\-]'), '');
  if (!RegExp(r'^\d{1,4}$').hasMatch(unmasked)) {
    throw ArgumentError.value(
      raw,
      'loanAccountLast4',
      'Loan account field accepts at most the last 4 digits (no full account numbers).',
    );
  }
  return unmasked;
}

/// Deterministic tombstone key in [LocalDeletedTombstones] for a deleted
/// `(subscriptionId, dueOn)` payment record (`V3.4a` item 5).
String commitmentPaymentTombstoneId(String subscriptionId, String dueOn) =>
    'commitment_payment:$subscriptionId:$dueOn';

/// Last-write-wins comparator for commitment and payment projections at SQLite
/// whole-second resolution (`V3.2a` / `V3.3a` / `V3.4a`):
/// - Newer second wins (`incomingSec > existingSec`).
/// - Same second + same author: sequential local edits / Undos apply (`true`).
/// - Same second + different authors: deterministic lexicographic tie-breaker
///   so paired phones converge to the exact same state regardless of arrival order.
bool shouldIncomingCommitmentWin({
  required DateTime? existingUpdatedAt,
  required String? existingUpdatedBy,
  required DateTime incomingUpdatedAt,
  required String incomingUpdatedBy,
}) {
  if (existingUpdatedAt == null) return true;
  final existingSec = existingUpdatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  final incomingSec = incomingUpdatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  if (incomingSec != existingSec) {
    return incomingSec > existingSec;
  }
  final cleanExistingBy = existingUpdatedBy ?? '';
  if (incomingUpdatedBy == cleanExistingBy) {
    return true;
  }
  return incomingUpdatedBy.compareTo(cleanExistingBy) >= 0;
}

/// Returns `true` when an existing tombstone at [tombstoneDeletedAt] is strictly
/// newer than [incomingUpdatedAt] and must block an out-of-order replay.
bool isCommitmentBlockedByTombstone({
  required DateTime tombstoneDeletedAt,
  required DateTime incomingUpdatedAt,
}) {
  final tombSec = tombstoneDeletedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  final incomingSec = incomingUpdatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  return tombSec > incomingSec;
}

/// Returns `true` when an incoming delete at [incomingDeletedAt] should apply
/// rather than losing to a newer write at [existingUpdatedAt].
bool shouldCommitmentDeleteApply({
  required DateTime? existingUpdatedAt,
  required DateTime incomingDeletedAt,
}) {
  if (existingUpdatedAt == null) return true;
  final existingSec = existingUpdatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  final deletedSec = incomingDeletedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  return deletedSec >= existingSec;
}

// =============================================================================
// PURE READING RULES (`V3.4a` item 3)
// =============================================================================

/// Resolves the effective [CommitmentKind] of [subscription], returning `null`
/// for savings / SIP commitments (Savings' SIPs, `V3.6a`) so they never appear as bills,
/// subscriptions, or loans.
CommitmentKind? resolveEffectiveCommitmentKind(
  LocalSubscription subscription, {
  String? homeCreatorId,
}) {
  final explicit = CommitmentKind.tryFromWire(subscription.kind);
  if (explicit != null) return explicit;
  if (isSavingsCommitment(subscription)) return null;
  final plan = classifyLegacySubscriptionForV17(
    LegacySubscriptionBackfillInput(
      id: subscription.id,
      homeId: subscription.homeId,
      name: subscription.name,
      amount: subscription.amount,
      billingCycle: subscription.billingCycle,
      nextBillingDate: subscription.nextBillingDate,
      category: subscription.category,
      isActive: subscription.isActive,
      isPrivate: subscription.isPrivate,
      createdBy: subscription.createdBy,
      createdAt: subscription.createdAt,
      endDate: subscription.endDate,
      paidBy: subscription.paidBy,
      financedThrough: subscription.financedThrough,
      totalInstallments: subscription.totalInstallments,
      paidInstallments: subscription.paidInstallments,
      homeCreatorId: homeCreatorId,
    ),
  );
  return plan.kind;
}

/// Resolves the effective [CommitmentLoanType] of a loan [subscription]
/// (`null` for non-loans).
CommitmentLoanType? resolveEffectiveLoanType(LocalSubscription subscription) {
  final kind = resolveEffectiveCommitmentKind(subscription);
  if (kind != CommitmentKind.loan) return null;
  return CommitmentLoanType.tryFromWire(subscription.loanType) ??
      inferLoanTypeFromFinancedThrough(
        subscription.lender ?? subscription.financedThrough,
      ).loanType;
}

/// Resolves the effective [CommitmentMarkedHow] of [subscription].
///
/// Card EMIs (`loanType == 'card_emi'`) ride on a card bill ticked by the user,
/// so when `markedHow` is unset they always resolve to [CommitmentMarkedHow.manual].
CommitmentMarkedHow resolveEffectiveMarkedHow(LocalSubscription subscription) {
  final explicit = CommitmentMarkedHow.tryFromWire(subscription.markedHow);
  if (explicit != null) return explicit;
  return CommitmentMarkedHow.manual;
}

/// Resolves the effective [CommitmentWhoPays] of [subscription].
/// Typed minutes a month a bill buys (`V3.7j`), or null when none or not a
/// positive number.
int? cleanTimeBoughtMinutes(int? minutes) =>
    (minutes == null || minutes <= 0) ? null : minutes;

///
/// The answer is the household's reading, where `you` is the home creator and
/// `ancy` the other person (the stored `who_pays` word means the same). Use
/// [resolveWhoPaysForViewer] for what one phone says.
CommitmentWhoPays resolveEffectiveWhoPays(
  LocalSubscription subscription, {
  String? homeCreatorId,
}) =>
    resolveWhoPaysForViewer(
      whoPays: subscription.whoPays,
      paidBy: subscription.paidBy,
      createdBy: subscription.createdBy,
      viewerId: homeCreatorId,
      homeCreatorId: homeCreatorId,
    );

const Set<String> _kWhoPaysBothTokens = <String>{
  'both',
  'split',
  '50/50',
  'split_50_50',
  'split (50/50)',
};

/// Legacy `paidBy` values that name the row's creator.
const Set<String> _kWhoPaysCreatorTokens = <String>{
  'me',
  'you',
  'local_user',
  'user_alex',
};

/// Legacy `paidBy` values that name the creator's partner.
const Set<String> _kWhoPaysPartnerTokens = <String>{
  'partner',
  'partner_user',
  'partner-user-sarah',
  'ancy',
  'taylor',
};

/// `true` when [raw] is a real user id, not empty and not a legacy word.
bool isRealCommitmentUserId(String? raw) {
  final clean = raw?.trim().toLowerCase() ?? '';
  return clean.isNotEmpty &&
      !_kWhoPaysBothTokens.contains(clean) &&
      !_kWhoPaysCreatorTokens.contains(clean) &&
      !_kWhoPaysPartnerTokens.contains(clean);
}

/// The other person: `you` <-> `ancy`, `both` stays.
CommitmentWhoPays swapWhoPays(CommitmentWhoPays who) => switch (who) {
      CommitmentWhoPays.you => CommitmentWhoPays.ancy,
      CommitmentWhoPays.ancy => CommitmentWhoPays.you,
      CommitmentWhoPays.both => CommitmentWhoPays.both,
    };

/// Turns a household reading (`you` = the home creator) into what the phone
/// of a viewer with [viewerRole] says (`you` = the viewer). The same call
/// turns a phone's reading back into the household's.
CommitmentWhoPays whoPaysForViewerRole(
  CommitmentWhoPays household,
  CommitmentWhoPays viewerRole,
) =>
    viewerRole == CommitmentWhoPays.ancy ? swapWhoPays(household) : household;

/// Turns a stored split (`you` = the home creator's amount) into the viewer's
/// (`you` = the viewer's amount), and back.
CommitmentCustomSplit? customSplitForViewerRole(
  CommitmentCustomSplit? split,
  CommitmentWhoPays viewerRole,
) =>
    (split == null || viewerRole != CommitmentWhoPays.ancy)
        ? split
        : CommitmentCustomSplit(
            youAmount: split.ancyAmount,
            ancyAmount: split.youAmount,
          );

/// The one rule (`V3.15a`): who pays a bill, subscription, loan or saving,
/// from the point of view of [viewerId]: `you` (the viewer), `ancy` (the other
/// person) or `both`.
///
/// 1. `both` / `'split'` / `'50/50'` -> both.
/// 2. A real user id in [paidBy] -> you when it is the viewer's id, else ancy.
/// 3. `'partner'`, `'partner_user'` -> you when the viewer did not create the
///    row ([createdBy]), else ancy.
/// 4. `'me'`, `'local_user'`, `'user_alex'` -> you when the viewer created the
///    row, else ancy.
/// 5. Only when none of those apply: the stored [whoPays] word, read as
///    "you = the home creator" (then the v2 inference).
///
/// The stored word is never trusted over a real id. Without a [viewerId] the
/// viewer is taken to be the home creator.
CommitmentWhoPays resolveWhoPaysForViewer({
  String? whoPays,
  String? paidBy,
  String? createdBy,
  String? viewerId,
  String? homeCreatorId,
}) {
  final pb = paidBy?.trim() ?? '';
  final lowerPb = pb.toLowerCase();
  final word = CommitmentWhoPays.tryFromWire(whoPays);
  if (word == CommitmentWhoPays.both || _kWhoPaysBothTokens.contains(lowerPb)) {
    return CommitmentWhoPays.both;
  }

  String? clean(String? id) {
    final c = id?.trim();
    return (c == null || c.isEmpty) ? null : c;
  }

  final creator = clean(homeCreatorId);
  final viewer = clean(viewerId) ?? creator;
  if (viewer != null) {
    if (isRealCommitmentUserId(pb)) {
      return pb == viewer ? CommitmentWhoPays.you : CommitmentWhoPays.ancy;
    }
    final rowCreator = clean(createdBy);
    if (isRealCommitmentUserId(rowCreator)) {
      final viewerMadeIt = rowCreator == viewer;
      if (_kWhoPaysPartnerTokens.contains(lowerPb)) {
        return viewerMadeIt ? CommitmentWhoPays.ancy : CommitmentWhoPays.you;
      }
      if (_kWhoPaysCreatorTokens.contains(lowerPb)) {
        return viewerMadeIt ? CommitmentWhoPays.you : CommitmentWhoPays.ancy;
      }
    }
  }

  final household = word ??
      inferWhoPaysFromLegacyFields(
        paidBy: paidBy,
        createdBy: createdBy,
        homeCreatorId: homeCreatorId,
      );
  final viewerIsCreator = viewer == null || creator == null || viewer == creator;
  return viewerIsCreator ? household : swapWhoPays(household);
}

/// The household word (`you` = the home creator) stored next to [paidBy] so
/// an older build reads it right. It is derived from the id, never the other
/// way round.
CommitmentWhoPays householdWhoPaysForPaidBy({
  required String paidBy,
  required String? createdBy,
  required String? homeCreatorId,
  required CommitmentWhoPays fallback,
}) =>
    resolveWhoPaysForViewer(
      whoPays: fallback.wireValue,
      paidBy: paidBy,
      createdBy: createdBy,
      viewerId: homeCreatorId,
      homeCreatorId: homeCreatorId,
    );

/// Returns `true` when [subscription] is payable by a viewer whose household
/// role is [viewerRole] (`'you'` or `'ancy'`). Shared (`'both'`) commitments
/// are payable by both members.
bool isCommitmentPayableByRole({
  required LocalSubscription subscription,
  required CommitmentWhoPays viewerRole,
  String? homeCreatorId,
}) {
  if (viewerRole == CommitmentWhoPays.both) return true;
  final who = resolveEffectiveWhoPays(
    subscription,
    homeCreatorId: homeCreatorId,
  );
  if (who == CommitmentWhoPays.both) return true;
  return who == viewerRole;
}

/// Pure reading rule (`V3.4a` item 3): returns a yearly bill or subscription's
/// renewal / ready-by month (`1..12`), or `null` when [subscription] is not an
/// annual bill or subscription (or is a savings commitment / loan).
int? resolveYearlyBillMonth(LocalSubscription subscription) {
  final kind = resolveEffectiveCommitmentKind(subscription);
  if (kind != CommitmentKind.bill && kind != CommitmentKind.subscription) {
    return null;
  }
  final cycleMonths = getBillingCycleMonths(subscription.billingCycle);
  if (cycleMonths != 12) return null;
  return subscription.nextBillingDate.toLocal().month;
}

/// Pure reading rule (`V3.4a` item 3): returns the 3-letter ready-by month
/// label (`'Jan'..'Dec'`, e.g. `'Mar'` for `"Ready by Mar"`) for an annual
/// bill or subscription, or `null` if not annual.
String? resolveYearlyBillReadyByShortMonth(LocalSubscription subscription) {
  final m = resolveYearlyBillMonth(subscription);
  if (m == null || m < 1 || m > 12) return null;
  return _kShortMonthNames[m - 1];
}

/// Returns the full ready-by month name (`'January'..'December'`) for an annual
/// bill or subscription, or `null` if not annual.
String? resolveYearlyBillReadyByMonthName(LocalSubscription subscription) {
  final m = resolveYearlyBillMonth(subscription);
  if (m == null || m < 1 || m > 12) return null;
  return _kFullMonthNames[m - 1];
}

/// Pure reading rule (`V3.4a` item 3): summary of a loan's EMI schedule
/// worked out from `firstEmiMonth` and `totalInstallments`.
@immutable
class LoanEmiScheduleSummary {
  /// Canonical `'YYYY-MM'` month of the first EMI (`'2025-08'`).
  final String firstEmiMonth;

  /// Canonical `'YYYY-MM'` month of the final EMI (`firstEmiMonth + total - 1`,
  /// `'2029-07'`).
  final String endMonth;

  /// Canonical `'YYYY-MM'` loan-free month (`endMonth + 1`, `'2029-08'`,
  /// `03-rules-and-maths.md`: `"the month after the latest end"`).
  final String loanFreeMonth;

  final int totalInstallments;
  final int paidInstallments;
  final int leftInstallments;

  /// Scheduled months marked `'skipped'` (`V3.16b`, PROPOSED): not paid, not
  /// an installment, so each one moves [endMonth] out by one cycle. Sorted.
  final List<String> skippedMonths;

  const LoanEmiScheduleSummary({
    required this.firstEmiMonth,
    required this.endMonth,
    required this.loanFreeMonth,
    required this.totalInstallments,
    required this.paidInstallments,
    required this.leftInstallments,
    this.skippedMonths = const <String>[],
  });

  bool get isFinished => leftInstallments <= 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LoanEmiScheduleSummary &&
          firstEmiMonth == other.firstEmiMonth &&
          endMonth == other.endMonth &&
          loanFreeMonth == other.loanFreeMonth &&
          totalInstallments == other.totalInstallments &&
          paidInstallments == other.paidInstallments &&
          leftInstallments == other.leftInstallments &&
          listEquals(skippedMonths, other.skippedMonths);

  @override
  int get hashCode => Object.hash(
        firstEmiMonth,
        endMonth,
        loanFreeMonth,
        totalInstallments,
        paidInstallments,
        leftInstallments,
        Object.hashAll(skippedMonths),
      );

  @override
  String toString() =>
      'LoanEmiScheduleSummary(first: $firstEmiMonth, end: $endMonth, '
      'loanFree: $loanFreeMonth, paid: $paidInstallments/$totalInstallments, '
      'left: $leftInstallments)';
}

/// Pure reading rule (`V3.4a` item 3 & `03-rules-and-maths.md` lines 70–75):
/// computes `paidInstallments`, `leftInstallments`, `endMonth`, and
/// `loanFreeMonth` from [firstEmiMonth] (`'YYYY-MM'`) and [totalInstallments]:
///
/// - `endMonth = firstEmiMonth + (totalInstallments - 1) * cycleMonths`.
/// - `loanFreeMonth = endMonth + 1 month`.
/// - When [closedHow] is [CommitmentClosedHow.paidOff], `paidInstallments == totalInstallments`
///   and `leftInstallments == 0`.
/// - When [payments] is `null` (pure schedule evaluation), counts scheduled
///   installment months in `[firstEmiMonth .. endMonth]` whose due date (`dueDay`
///   clamped to month end, or `lastDay: true`) is on or before [today]
///   (`03-rules-and-maths.md`: *"months from firstEmiMonth to now that have
///   passed their due day"*).
/// - When [payments] is supplied (record-backed evaluation), counts:
///   1. Every distinct `'YYYY-MM'` month with a `'paid'` [LocalCommitmentPayment]
///      row (including early-marked future months), PLUS
///   2. Any unrecorded scheduled month in `[firstEmiMonth .. endMonth]` where
///      `markedHow == CommitmentMarkedHow.auto` and `today >= dueOn` (an
///      unrecorded `'manual'` month past `dueOn` is `missed`, NOT paid).
LoanEmiScheduleSummary computeLoanEmiSchedule({
  required String firstEmiMonth,
  required int totalInstallments,
  int dueDay = 1,
  DateTime? today,
  CommitmentMarkedHow markedHow = CommitmentMarkedHow.auto,
  Iterable<LocalCommitmentPayment>? payments,
  String? subscriptionId,
  int cycleMonths = 1,
  bool lastDay = false,
  CommitmentClosedHow? closedHow,
}) {
  if (!isValidCommitmentMonthKey(firstEmiMonth)) {
    throw ArgumentError.value(
      firstEmiMonth,
      'firstEmiMonth',
      'Expected canonical YYYY-MM month key.',
    );
  }
  if (totalInstallments < 1) {
    throw ArgumentError.value(
      totalInstallments,
      'totalInstallments',
      'totalInstallments must be at least 1.',
    );
  }
  final stepMonths = math.max(1, cycleMonths);
  final endMonth = addCommitmentMonths(
    firstEmiMonth,
    (totalInstallments - 1) * stepMonths,
  );
  final loanFreeMonth = addCommitmentMonths(endMonth, 1);

  if (closedHow == CommitmentClosedHow.paidOff) {
    return LoanEmiScheduleSummary(
      firstEmiMonth: firstEmiMonth,
      endMonth: endMonth,
      loanFreeMonth: loanFreeMonth,
      totalInstallments: totalInstallments,
      paidInstallments: totalInstallments,
      leftInstallments: 0,
    );
  }

  final effectiveToday = today ?? clock.now();
  final todayKey = formatCommitmentDateKey(effectiveToday);

  if (payments == null) {
    var paid = 0;
    for (var i = 0; i < totalInstallments; i++) {
      final m = addCommitmentMonths(firstEmiMonth, i * stepMonths);
      final dueOn = resolveCommitmentDueDateKey(
        month: m,
        dueDay: dueDay,
        lastDay: lastDay,
      );
      if (todayKey.compareTo(dueOn) >= 0) {
        paid++;
      }
    }
    final clampedPaid = paid.clamp(0, totalInstallments);
    return LoanEmiScheduleSummary(
      firstEmiMonth: firstEmiMonth,
      endMonth: endMonth,
      loanFreeMonth: loanFreeMonth,
      totalInstallments: totalInstallments,
      paidInstallments: clampedPaid,
      leftInstallments: totalInstallments - clampedPaid,
    );
  }

  // Record-backed evaluation: deduplicate payment rows per month by LWW.
  final byMonth = <String, LocalCommitmentPayment>{};
  for (final p in payments) {
    if (subscriptionId != null && p.subscriptionId != subscriptionId) {
      continue;
    }
    if (p.dueOn.length < 7) continue;
    final mKey = p.dueOn.substring(0, 7);
    final prev = byMonth[mKey];
    if (prev == null ||
        shouldIncomingCommitmentWin(
          existingUpdatedAt: prev.markedAt,
          existingUpdatedBy: prev.markedBy,
          incomingUpdatedAt: p.markedAt,
          incomingUpdatedBy: p.markedBy ?? '',
        )) {
      byMonth[mKey] = p;
    }
  }

  final scheduledMonths = <String>{};
  final skippedMonths = <String>[];
  var paidCount = 0;

  // A skipped month (`V3.16b`) is not an installment: the walk steps over it,
  // so the remaining installments, the end and loan-free move out a cycle.
  var m = firstEmiMonth;
  var lastInstallmentMonth = firstEmiMonth;
  for (var i = 0; i < totalInstallments;) {
    final rec = byMonth[m];
    if (rec != null && rec.state == CommitmentPaymentState.skipped.wireValue) {
      scheduledMonths.add(m);
      skippedMonths.add(m);
      m = addCommitmentMonths(m, stepMonths);
      continue;
    }
    scheduledMonths.add(m);
    lastInstallmentMonth = m;
    final current = m;
    i++;
    m = addCommitmentMonths(m, stepMonths);
    if (rec != null) {
      if (rec.state == CommitmentPaymentState.paid.wireValue) {
        paidCount++;
      }
      continue;
    }
    if (markedHow == CommitmentMarkedHow.auto) {
      final dueOn = resolveCommitmentDueDateKey(
        month: current,
        dueDay: dueDay,
        lastDay: lastDay,
      );
      if (todayKey.compareTo(dueOn) >= 0) {
        paidCount++;
      }
    }
  }
  final walkedEnd = skippedMonths.isEmpty ? endMonth : lastInstallmentMonth;

  // Count any explicit `'paid'` rows recorded outside the nominal month keys
  // (e.g. off-cycle early payments).
  for (final entry in byMonth.entries) {
    if (!scheduledMonths.contains(entry.key) &&
        entry.value.state == CommitmentPaymentState.paid.wireValue) {
      paidCount++;
    }
  }

  final clampedPaid = paidCount.clamp(0, totalInstallments);
  return LoanEmiScheduleSummary(
    firstEmiMonth: firstEmiMonth,
    endMonth: walkedEnd,
    loanFreeMonth: addCommitmentMonths(walkedEnd, 1),
    totalInstallments: totalInstallments,
    paidInstallments: clampedPaid,
    leftInstallments: totalInstallments - clampedPaid,
    skippedMonths: List<String>.unmodifiable(skippedMonths),
  );
}

/// The `'YYYY-MM'` month of installment [index] (0-based) when the months in
/// [skippedMonths] are stepped over (`V3.16b`): each skip before it moves it
/// out by one cycle.
String loanInstallmentMonthAt({
  required String firstEmiMonth,
  required int index,
  int cycleMonths = 1,
  List<String> skippedMonths = const <String>[],
}) {
  final step = math.max(1, cycleMonths);
  if (skippedMonths.isEmpty) {
    return addCommitmentMonths(firstEmiMonth, index * step);
  }
  final skipped = skippedMonths.toSet();
  var m = firstEmiMonth;
  var i = 0;
  while (true) {
    if (!skipped.contains(m)) {
      if (i == index) return m;
      i++;
    }
    m = addCommitmentMonths(m, step);
  }
}

/// Resolves [LoanEmiScheduleSummary] for a loan [subscription], deriving
/// `firstEmiMonth` and `totalInstallments` from legacy columns if unset.
LoanEmiScheduleSummary? resolveSubscriptionLoanSchedule(
  LocalSubscription subscription, {
  required DateTime today,
  Iterable<LocalCommitmentPayment>? payments,
  bool lastDay = false,
}) {
  final kind = resolveEffectiveCommitmentKind(subscription);
  if (kind != CommitmentKind.loan) return null;

  final cycleMonths = getBillingCycleMonths(subscription.billingCycle);
  final int total;
  if (subscription.totalInstallments != null &&
      subscription.totalInstallments! > 0) {
    total = subscription.totalInstallments!;
  } else if (subscription.endDate != null) {
    total = calculateEmiProgress(
      startDate: subscription.createdAt,
      endDate: subscription.endDate!,
      billingCycle: subscription.billingCycle,
      now: today,
    ).totalInstallments;
  } else {
    total = 12;
  }

  final String firstMonth;
  if (subscription.firstEmiMonth != null &&
      isValidCommitmentMonthKey(subscription.firstEmiMonth!)) {
    firstMonth = subscription.firstEmiMonth!;
  } else {
    final paidCount = (subscription.paidInstallments ?? 0).clamp(0, total);
    final billingMonth =
        formatCommitmentMonthKey(subscription.nextBillingDate.toLocal());
    firstMonth = addCommitmentMonths(billingMonth, -paidCount * cycleMonths);
  }

  final dueDay =
      (subscription.dueDay ?? subscription.nextBillingDate.toLocal().day)
          .clamp(1, 31);
  final markedHow = resolveEffectiveMarkedHow(subscription);
  final closedHow = CommitmentClosedHow.tryFromWire(subscription.closedHow);

  return computeLoanEmiSchedule(
    firstEmiMonth: firstMonth,
    totalInstallments: total,
    dueDay: dueDay,
    today: today,
    markedHow: markedHow,
    payments: payments,
    subscriptionId: subscription.id,
    cycleMonths: cycleMonths,
    lastDay: lastDay,
    closedHow: closedHow,
  );
}

/// Resolves the `'YYYY-MM-DD'` due date key of [subscription] in `'YYYY-MM'`
/// [month], or `null` when [subscription] is a savings commitment or is not
/// scheduled in [month] (e.g. a yearly bill in another month, or a loan outside
/// `[firstEmiMonth .. endMonth]`).
///
/// [payments] lets a loan month past the scheduled end count when skipped
/// months (`V3.16b`) moved the end out.
String? resolveSubscriptionDueDateKeyForMonth({
  required LocalSubscription subscription,
  required String month,
  bool lastDay = false,
  Iterable<LocalCommitmentPayment>? payments,
}) {
  parseCommitmentMonthKey(month);
  final kind = resolveEffectiveCommitmentKind(subscription);
  if (kind == null) return null;

  final cycleMonths = getBillingCycleMonths(subscription.billingCycle);
  final billingLocal = subscription.nextBillingDate.toLocal();
  final dueDay = (subscription.dueDay ?? billingLocal.day).clamp(1, 31);

  if (kind == CommitmentKind.loan) {
    final sched = resolveSubscriptionLoanSchedule(
      subscription,
      today: billingLocal,
      lastDay: lastDay,
    );
    if (sched == null) return null;
    if (month.compareTo(sched.firstEmiMonth) < 0) return null;
    if (month.compareTo(sched.endMonth) > 0) {
      final skippedRows = payments
          ?.where(
            (p) =>
                p.subscriptionId == subscription.id &&
                p.state == CommitmentPaymentState.skipped.wireValue,
          )
          .toList(growable: false);
      if (skippedRows == null || skippedRows.isEmpty) return null;
      final moved = resolveSubscriptionLoanSchedule(
        subscription,
        today: billingLocal,
        lastDay: lastDay,
        payments: skippedRows,
      );
      if (moved == null || month.compareTo(moved.endMonth) > 0) return null;
    }
    if (cycleMonths > 1) {
      final diff = commitmentMonthDifference(sched.firstEmiMonth, month);
      if (diff % cycleMonths != 0) return null;
    }
    return resolveCommitmentDueDateKey(
      month: month,
      dueDay: dueDay,
      lastDay: lastDay,
    );
  }

  // Bill or subscription:
  if (cycleMonths == 12) {
    final yearlyMonth = resolveYearlyBillMonth(subscription);
    final parsed = parseCommitmentMonthKey(month);
    if (yearlyMonth != parsed.month) return null;
  } else if (cycleMonths > 1) {
    final anchorMonth = formatCommitmentMonthKey(billingLocal);
    final diff = commitmentMonthDifference(anchorMonth, month);
    if (diff % cycleMonths != 0) return null;
  }

  return resolveCommitmentDueDateKey(
    month: month,
    dueDay: dueDay,
    lastDay: lastDay,
  );
}

/// Resolves the calendar [DateTime] due date of [subscription] in `'YYYY-MM'`
/// [month], or `null` when not scheduled in [month].
DateTime? resolveSubscriptionDueDateForMonth({
  required LocalSubscription subscription,
  required String month,
  bool lastDay = false,
}) {
  final key = resolveSubscriptionDueDateKeyForMonth(
    subscription: subscription,
    month: month,
    lastDay: lastDay,
  );
  return key == null ? null : parseCommitmentDateKey(key);
}

/// Effective monthly payment status of a bill, subscription, or loan (`V3.4a`
/// item 3).
enum CommitmentMonthPaymentState {
  /// Not scheduled / not active in this month (savings commitment, yearly bill
  /// in another month, loan outside `[firstEmiMonth .. endMonth]`, or closed /
  /// cancelled before this month).
  inactive,

  /// Paid in this month (explicit `'paid'` row in [LocalCommitmentPayments],
  /// loan closed `'paid_off'`, or a bill already renewed past this cycle in v2).
  paid,

  /// Scheduled in this month and not yet past due (`today < dueOn` for `'auto'`,
  /// or `today <= dueOn` for `'manual'`).
  due,

  /// Due date strictly passed (`today > dueOn`) on a `'manual'` ("by-you")
  /// commitment with no `'paid'` or `'skipped'` payment record.
  missed,

  /// `'auto'` commitment whose due date has arrived or passed (`today >= dueOn`)
  /// with no payment record yet, so auto-marking should mark it paid.
  auto,

  /// Explicitly skipped for this month (`state == 'skipped'` in
  /// [LocalCommitmentPayments]).
  skipped,
}

/// Resolved monthly view of a single [LocalSubscription] (`V3.4a` item 3).
@immutable
class CommitmentMonthResolution {
  final String subscriptionId;
  final String month;
  final String? dueOn;
  final CommitmentMonthPaymentState state;
  final double? scheduledAmount;
  final double? paidAmount;
  final String? paidOn;
  final String? source;
  final LocalCommitmentPayment? payment;

  const CommitmentMonthResolution({
    required this.subscriptionId,
    required this.month,
    this.dueOn,
    required this.state,
    this.scheduledAmount,
    this.paidAmount,
    this.paidOn,
    this.source,
    this.payment,
  });

  const CommitmentMonthResolution.inactive({
    required String subscriptionId,
    required String month,
  }) : this(
          subscriptionId: subscriptionId,
          month: month,
          state: CommitmentMonthPaymentState.inactive,
        );

  bool get isActive => state != CommitmentMonthPaymentState.inactive;
  bool get isPaid => state == CommitmentMonthPaymentState.paid;
  bool get isDue => state == CommitmentMonthPaymentState.due;
  bool get isMissed => state == CommitmentMonthPaymentState.missed;
  bool get isAutoDue => state == CommitmentMonthPaymentState.auto;
  bool get isSkipped => state == CommitmentMonthPaymentState.skipped;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommitmentMonthResolution &&
          subscriptionId == other.subscriptionId &&
          month == other.month &&
          dueOn == other.dueOn &&
          state == other.state &&
          _sameCommitmentAmount(scheduledAmount, other.scheduledAmount) &&
          _sameCommitmentAmount(paidAmount, other.paidAmount) &&
          paidOn == other.paidOn &&
          source == other.source &&
          payment == other.payment;

  @override
  int get hashCode => Object.hash(
        subscriptionId,
        month,
        dueOn,
        state,
        scheduledAmount == null ? null : _commitmentPaise(scheduledAmount!),
        paidAmount == null ? null : _commitmentPaise(paidAmount!),
        paidOn,
        source,
        payment,
      );
}

/// Pure reading rule (`V3.4a` item 3): resolves whether [subscription]'s
/// payment in `'YYYY-MM'` [month] as of [today] is `paid`, `due`, `missed`,
/// `auto`, `skipped`, or `inactive`.
CommitmentMonthResolution resolveCommitmentPaymentForMonth({
  required LocalSubscription subscription,
  required String month,
  required DateTime today,
  Iterable<LocalCommitmentPayment> payments =
      const <LocalCommitmentPayment>[],
  bool lastDay = false,
  CommitmentWhoPays? viewerRole,
  bool onlyMissedWhenPayableByViewer = false,
  String? homeCreatorId,
}) {
  parseCommitmentMonthKey(month);
  final kind = resolveEffectiveCommitmentKind(
    subscription,
    homeCreatorId: homeCreatorId,
  );
  if (kind == null) {
    return CommitmentMonthResolution.inactive(
      subscriptionId: subscription.id,
      month: month,
    );
  }

  final scheduledDueOn = resolveSubscriptionDueDateKeyForMonth(
    subscription: subscription,
    month: month,
    lastDay: lastDay,
    payments: payments,
  );

  // Pick any explicit `LocalCommitmentPayment` row for `(subscription.id, month)`.
  LocalCommitmentPayment? matchingPayment;
  for (final p in payments) {
    if (p.subscriptionId != subscription.id) continue;
    final matchesMonth = (scheduledDueOn != null && p.dueOn == scheduledDueOn) ||
        p.dueOn.startsWith('$month-');
    if (!matchesMonth) continue;
    if (matchingPayment == null ||
        shouldIncomingCommitmentWin(
          existingUpdatedAt: matchingPayment.markedAt,
          existingUpdatedBy: matchingPayment.markedBy,
          incomingUpdatedAt: p.markedAt,
          incomingUpdatedBy: p.markedBy ?? '',
        )) {
      matchingPayment = p;
    }
  }

  if (matchingPayment != null) {
    final effDueOn = scheduledDueOn ?? matchingPayment.dueOn;
    final pState = CommitmentPaymentState.tryFromWire(matchingPayment.state);
    switch (pState) {
      case CommitmentPaymentState.paid:
        final actual = matchingPayment.amount ?? subscription.amount;
        return CommitmentMonthResolution(
          subscriptionId: subscription.id,
          month: month,
          dueOn: effDueOn,
          state: CommitmentMonthPaymentState.paid,
          scheduledAmount: subscription.amount,
          paidAmount: actual,
          paidOn: matchingPayment.paidOn ?? effDueOn,
          source: matchingPayment.source,
          payment: matchingPayment,
        );
      case CommitmentPaymentState.skipped:
        return CommitmentMonthResolution(
          subscriptionId: subscription.id,
          month: month,
          dueOn: effDueOn,
          state: CommitmentMonthPaymentState.skipped,
          scheduledAmount: subscription.amount,
          payment: matchingPayment,
        );
      case CommitmentPaymentState.missed:
        return CommitmentMonthResolution(
          subscriptionId: subscription.id,
          month: month,
          dueOn: effDueOn,
          state: CommitmentMonthPaymentState.missed,
          scheduledAmount: subscription.amount,
          payment: matchingPayment,
        );
      case null:
        break;
    }
  }

  if (scheduledDueOn == null) {
    return CommitmentMonthResolution.inactive(
      subscriptionId: subscription.id,
      month: month,
    );
  }

  // Closed / inactive handling when no explicit payment row exists in `month`:
  final closedHow = CommitmentClosedHow.tryFromWire(subscription.closedHow);
  if (closedHow == CommitmentClosedHow.paidOff && kind == CommitmentKind.loan) {
    return CommitmentMonthResolution(
      subscriptionId: subscription.id,
      month: month,
      dueOn: scheduledDueOn,
      state: CommitmentMonthPaymentState.paid,
      scheduledAmount: subscription.amount,
      paidAmount: subscription.amount,
      paidOn: scheduledDueOn,
      source: CommitmentPaymentSource.inferred.wireValue,
    );
  }
  if (closedHow == CommitmentClosedHow.early ||
      subscription.closedAt != null ||
      !subscription.isActive) {
    return CommitmentMonthResolution.inactive(
      subscriptionId: subscription.id,
      month: month,
    );
  }

  // For open-ended bills/subscriptions:
  // 1) Months strictly before creation when `nextBillingDate` starts in a later
  //    month (e.g. added 20 Oct for first due 5 Nov) are inactive in Oct.
  // 2) Months on/after creation whose `dueOn` is strictly before `nextBillingDate`
  //    were already renewed in v2 before schema v17 -> `paid`.
  if (kind != CommitmentKind.loan) {
    final nextBillingKey =
        formatCommitmentDateKey(subscription.nextBillingDate.toLocal());
    final createdKey =
        formatCommitmentDateKey(subscription.createdAt.toLocal());
    if (scheduledDueOn.compareTo(nextBillingKey) < 0) {
      if (scheduledDueOn.compareTo(createdKey) < 0) {
        return CommitmentMonthResolution.inactive(
          subscriptionId: subscription.id,
          month: month,
        );
      }
      return CommitmentMonthResolution(
        subscriptionId: subscription.id,
        month: month,
        dueOn: scheduledDueOn,
        state: CommitmentMonthPaymentState.paid,
        scheduledAmount: subscription.amount,
        paidAmount: subscription.amount,
        paidOn: scheduledDueOn,
        source: CommitmentPaymentSource.inferred.wireValue,
      );
    }
  }

  final todayKey = formatCommitmentDateKey(today);
  final markedHow = resolveEffectiveMarkedHow(subscription);

  if (markedHow == CommitmentMarkedHow.auto) {
    if (todayKey.compareTo(scheduledDueOn) >= 0) {
      return CommitmentMonthResolution(
        subscriptionId: subscription.id,
        month: month,
        dueOn: scheduledDueOn,
        state: CommitmentMonthPaymentState.auto,
        scheduledAmount: subscription.amount,
      );
    }
    return CommitmentMonthResolution(
      subscriptionId: subscription.id,
      month: month,
      dueOn: scheduledDueOn,
      state: CommitmentMonthPaymentState.due,
      scheduledAmount: subscription.amount,
    );
  }

  // `markedHow == manual` ("by-you"):
  if (todayKey.compareTo(scheduledDueOn) > 0) {
    if (onlyMissedWhenPayableByViewer &&
        viewerRole != null &&
        !isCommitmentPayableByRole(
          subscription: subscription,
          viewerRole: viewerRole,
          homeCreatorId: homeCreatorId,
        )) {
      return CommitmentMonthResolution(
        subscriptionId: subscription.id,
        month: month,
        dueOn: scheduledDueOn,
        state: CommitmentMonthPaymentState.due,
        scheduledAmount: subscription.amount,
      );
    }
    return CommitmentMonthResolution(
      subscriptionId: subscription.id,
      month: month,
      dueOn: scheduledDueOn,
      state: CommitmentMonthPaymentState.missed,
      scheduledAmount: subscription.amount,
    );
  }

  return CommitmentMonthResolution(
    subscriptionId: subscription.id,
    month: month,
    dueOn: scheduledDueOn,
    state: CommitmentMonthPaymentState.due,
    scheduledAmount: subscription.amount,
  );
}

// =============================================================================
// CUSTOM CATEGORIES & RIVERPOD PROVIDERS (`V3.4a`)
// =============================================================================

/// Builds the ordered category chip list for Bills or Subscriptions (`V3.4d`):
/// canonical categories first, followed by deduplicated custom categories.
List<String> buildCommitmentCategoryList({
  required CommitmentKind kind,
  Iterable<String> customCategories = const <String>[],
  Iterable<LocalSubscription> subscriptions = const <LocalSubscription>[],
}) {
  final canonical = kind == CommitmentKind.subscription
      ? kCanonicalSubscriptionCategories
      : kCanonicalBillCategories;
  final result = <String>[...canonical];
  final seenLower = <String>{for (final c in canonical) c.toLowerCase()};

  void addIfNew(String? raw) {
    if (raw == null) return;
    final clean = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) return;
    if (seenLower.add(clean.toLowerCase())) {
      result.add(clean);
    }
  }

  for (final c in customCategories) {
    addIfNew(c);
  }
  for (final s in subscriptions) {
    if (resolveEffectiveCommitmentKind(s) == kind) {
      addIfNew(s.category);
    }
  }
  return List<String>.unmodifiable(result);
}

class CustomBillCategoriesNotifier extends Notifier<List<String>> {
  static FlutterSecureStorage storage = const FlutterSecureStorage();
  static const String storageKey = 'cove_custom_bill_categories_v1';

  @override
  List<String> build() {
    _load();
    return const <String>[];
  }

  Future<void> _load() async {
    try {
      final raw = await storage.read(key: storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          state = List<String>.unmodifiable(
            decoded
                .map((e) => e.toString().trim())
                .where((s) => s.isNotEmpty),
          );
        }
      }
    } catch (_) {}
  }

  /// Replaces the whole list (`V3.10g`: category remove, rename, Undo).
  Future<void> replaceAll(List<String> next) async {
    state = List<String>.unmodifiable(next);
    try {
      await storage.write(key: storageKey, value: jsonEncode(next));
    } catch (_) {}
  }

  Future<String> addCategory(String rawCategory) async {
    final clean = rawCategory.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) return kCanonicalBillCategories.first;
    for (final c in kCanonicalBillCategories) {
      if (c.toLowerCase() == clean.toLowerCase()) return c;
    }
    for (final existing in state) {
      if (existing.toLowerCase() == clean.toLowerCase()) return existing;
    }
    final next = List<String>.unmodifiable(<String>[...state, clean]);
    state = next;
    try {
      await storage.write(key: storageKey, value: jsonEncode(next));
    } catch (_) {}
    return clean;
  }
}

class CustomSubscriptionCategoriesNotifier extends Notifier<List<String>> {
  static FlutterSecureStorage storage = const FlutterSecureStorage();
  static const String storageKey = 'cove_custom_subscription_categories_v1';

  @override
  List<String> build() {
    _load();
    return const <String>[];
  }

  Future<void> _load() async {
    try {
      final raw = await storage.read(key: storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          state = List<String>.unmodifiable(
            decoded
                .map((e) => e.toString().trim())
                .where((s) => s.isNotEmpty),
          );
        }
      }
    } catch (_) {}
  }

  /// Replaces the whole list (`V3.10g`: category remove, rename, Undo).
  Future<void> replaceAll(List<String> next) async {
    state = List<String>.unmodifiable(next);
    try {
      await storage.write(key: storageKey, value: jsonEncode(next));
    } catch (_) {}
  }

  Future<String> addCategory(String rawCategory) async {
    final clean = rawCategory.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) return kCanonicalSubscriptionCategories.first;
    for (final c in kCanonicalSubscriptionCategories) {
      if (c.toLowerCase() == clean.toLowerCase()) return c;
    }
    for (final existing in state) {
      if (existing.toLowerCase() == clean.toLowerCase()) return existing;
    }
    final next = List<String>.unmodifiable(<String>[...state, clean]);
    state = next;
    try {
      await storage.write(key: storageKey, value: jsonEncode(next));
    } catch (_) {}
    return clean;
  }
}

final customBillCategoriesProvider =
    NotifierProvider<CustomBillCategoriesNotifier, List<String>>(
  CustomBillCategoriesNotifier.new,
);

final customSubscriptionCategoriesProvider =
    NotifierProvider<CustomSubscriptionCategoriesNotifier, List<String>>(
  CustomSubscriptionCategoriesNotifier.new,
);

/// Streams all [LocalCommitmentPayment] rows visible to the current user in the
/// active home (shared commitments + the current user's own private commitments).
final activeHomeCommitmentPaymentsProvider =
    StreamProvider<List<LocalCommitmentPayment>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalCommitmentPayment>>.value(
      const <LocalCommitmentPayment>[],
    );
  }
  final currentUser = ref.watch(authProvider).value;
  final db = ref.watch(appDatabaseProvider);
  try {
    return db.watchCommitmentPaymentsForHome(
      activeId,
      currentUserId: currentUser?.id,
    );
  } on UnimplementedError {
    return Stream<List<LocalCommitmentPayment>>.value(
      const <LocalCommitmentPayment>[],
    );
  }
});

/// Resolves every active non-savings commitment's [CommitmentMonthResolution]
/// in `'YYYY-MM'` [month] for the active home.
final v3CommitmentResolutionsForMonthProvider =
    Provider.family<List<CommitmentMonthResolution>, String>((ref, month) {
  final subscriptions = ref.watch(activeHomeSubscriptionsProvider).value ??
      const <LocalSubscription>[];
  final payments = ref.watch(activeHomeCommitmentPaymentsProvider).value ??
      const <LocalCommitmentPayment>[];
  final pendingDeletedIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.commitment));
  final today = ref.watch(homeClockNowProvider);
  final home = ref.watch(activeHomeProvider).value;

  final resolved = <CommitmentMonthResolution>[];
  for (final sub in subscriptions) {
    if (pendingDeletedIds.contains(sub.id)) continue;
    final res = resolveCommitmentPaymentForMonth(
      subscription: sub,
      month: month,
      today: today,
      payments: payments,
      homeCreatorId: home?.createdBy,
    );
    if (res.isActive) {
      resolved.add(res);
    }
  }
  return List<CommitmentMonthResolution>.unmodifiable(resolved);
});

// =============================================================================
// WRITING & UNDO CONTROLLER (`V3.4a` item 4)
// =============================================================================

/// Result returned by every [CommitmentsController] write operation, carrying
/// the affected [subscriptionId], optional [paymentId], and a one-call [undo]
/// reversal (`3.2 s` toast Undo).
@immutable
class CommitmentMutationResult {
  final String subscriptionId;
  final String? paymentId;
  final String? dueOn;
  final Future<void> Function() onUndo;

  const CommitmentMutationResult({
    required this.subscriptionId,
    this.paymentId,
    this.dueOn,
    required this.onUndo,
  });

  /// Reverts this mutation locally (if private) or via the sync outbox (if shared).
  Future<void> undo() => onUndo();
}

/// Result of closing one or more loans early in a batch (`V3.4j` item 2).
class CloseEarlyBatchMutationResult {
  final List<String> closedSubscriptionIds;
  final Future<void> Function() onUndo;

  CloseEarlyBatchMutationResult({
    required List<String> closedSubscriptionIds,
    required this.onUndo,
  }) : closedSubscriptionIds =
            List<String>.unmodifiable(closedSubscriptionIds);

  int get count => closedSubscriptionIds.length;
  bool get didCloseAny => closedSubscriptionIds.isNotEmpty;

  Future<void> undo() => onUndo();
}

/// Pure rule (`V3.4j` item 2): returns `true` when [subscription] was closed
/// early (`closedHow == 'early'`) on the **same local calendar day** as [now],
/// enabling the `"Reopen"` action on the closed loan's page within that day.
bool canReopenLoanClosedEarlyOnSameDay({
  required LocalSubscription subscription,
  required DateTime now,
  Duration? timeZoneOffset,
}) {
  final how = CommitmentClosedHow.tryFromWire(subscription.closedHow);
  if (how != CommitmentClosedHow.early) return false;
  final closedAt = subscription.closedAt;
  if (closedAt == null) return false;

  final today = resolveCommitmentToday(now, timeZoneOffset: timeZoneOffset);
  final alignedClosed = alignCommitmentDateZone(
    closedAt,
    now: now,
    timeZoneOffset: timeZoneOffset,
  );
  final closedDay = DateTime(
    alignedClosed.year,
    alignedClosed.month,
    alignedClosed.day,
  );
  return closedDay == today;
}

/// Per-session cycle keys (`'${subscriptionId}_${dueOn}'`) whose auto-mark was
/// explicitly undone by the user via `"Marked N as paid · Undo"` so `V3Shell`
/// does not immediately re-mark them on the next rebuild.
class V3UndoneAutoPaymentKeysNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  void addAll(Iterable<String> keys) {
    final next = <String>{...state, ...keys};
    if (next.length != state.length) {
      state = Set<String>.unmodifiable(next);
    }
  }

  void clear() {
    if (state.isNotEmpty) state = const <String>{};
  }
}

final v3UndoneAutoPaymentKeysProvider =
    NotifierProvider<V3UndoneAutoPaymentKeysNotifier, Set<String>>(
  V3UndoneAutoPaymentKeysNotifier.new,
);

final commitmentsControllerProvider = Provider<CommitmentsController>((ref) {
  return CommitmentsController(ref);
});

/// Shared v17 write controller for Bills, Subscriptions, Loans, and per-month
/// [LocalCommitmentPayments] (`V3.4a` items 4 & 5).
///
/// v2's `SubscriptionController.renewOrPaySubscription` delegates directly to
/// [markCommitmentPaid] so both feature-flag modes write identical state.
class CommitmentsController {
  final Ref ref;
  final Map<String, DateTime> _lastEmittedUtcBySub = <String, DateTime>{};

  CommitmentsController(this.ref);

  AppDatabase get _db => ref.read(appDatabaseProvider);
  String? get _activeHomeId => ref.read(activeHomeIdProvider);
  CoveUser? get _currentUser => ref.read(authProvider).value;

  String _requireHomeId([String? fallbackHomeId]) {
    final homeId = _activeHomeId ?? fallbackHomeId;
    if (homeId == null || homeId.isEmpty) {
      throw StateError('No active home selected.');
    }
    return homeId;
  }

  String _resolveActorId() => _currentUser?.id ?? 'local_user';

  /// `LocalHomes.createdBy` for [homeId], or `null` when unknown (fake test
  /// databases).
  Future<String?> _homeCreatorIdFor(String homeId) async {
    try {
      final home = await (_db.select(_db.localHomes)
            ..where((t) => t.id.equals(homeId)))
          .getSingleOrNull();
      final id = home?.createdBy.trim();
      return (id == null || id.isEmpty) ? null : id;
    } catch (_) {
      return null;
    }
  }

  /// The id of the person [whoPays] names on the phone of [actorId] (`you` =
  /// the person holding the phone), or `'split'` for both (`V3.15a`).
  String _resolveLegacyPaidBy({
    required CommitmentWhoPays whoPays,
    required String actorId,
    String? homeCreatorId,
    String? rowCreatorId,
    String? explicitPaidBy,
  }) {
    if (explicitPaidBy != null && explicitPaidBy.trim().isNotEmpty) {
      return explicitPaidBy.trim();
    }
    switch (whoPays) {
      case CommitmentWhoPays.both:
        return 'split';
      case CommitmentWhoPays.you:
        return actorId;
      case CommitmentWhoPays.ancy:
        try {
          final partnerId = ref.read(partnerProfileProvider).userId?.trim();
          if (partnerId != null &&
              partnerId.isNotEmpty &&
              partnerId != actorId) {
            return partnerId;
          }
        } catch (_) {}
        // The other person of a non-creator is the home creator; on a row
        // the other person made, it is them.
        for (final other in <String?>[homeCreatorId, rowCreatorId]) {
          if (isRealCommitmentUserId(other) && other!.trim() != actorId) {
            return other.trim();
          }
        }
        return 'partner';
    }
  }

  /// The household word (`you` = the home creator) for a row whose payer is
  /// [paidBy], so an older build reads it right (`V3.15a`).
  CommitmentWhoPays _householdWord({
    required String paidBy,
    required String? createdBy,
    required String actorId,
    required String? homeCreatorId,
    required CommitmentWhoPays actorChoice,
  }) =>
      householdWhoPaysForPaidBy(
        paidBy: paidBy,
        createdBy: createdBy,
        homeCreatorId: homeCreatorId,
        fallback: _actorToHousehold(actorChoice, actorId, homeCreatorId),
      );

  CommitmentWhoPays _actorToHousehold(
    CommitmentWhoPays who,
    String actorId,
    String? homeCreatorId,
  ) =>
      (homeCreatorId == null || homeCreatorId == actorId)
          ? who
          : swapWhoPays(who);

  /// A split typed on the phone (`you` = the person holding it) stored as the
  /// household's (`you` = the home creator's amount). PROPOSED (V3.15a).
  CommitmentCustomSplit? _actorSplitToHousehold(
    CommitmentCustomSplit? split,
    String actorId,
    String? homeCreatorId,
  ) =>
      customSplitForViewerRole(
        split,
        _actorToHousehold(CommitmentWhoPays.you, actorId, homeCreatorId),
      );

  DateTime _monotonicTimestampAfter(
    DateTime? floorUtc, {
    DateTime? nowOverride,
    String? subscriptionId,
  }) {
    final candidate = (nowOverride ?? clock.now()).toUtc();
    DateTime? effectiveFloor = floorUtc?.toUtc();
    if (subscriptionId != null) {
      final lastForSub = _lastEmittedUtcBySub[subscriptionId];
      if (lastForSub != null &&
          (effectiveFloor == null || lastForSub.isAfter(effectiveFloor))) {
        effectiveFloor = lastForSub;
      }
    }
    if (effectiveFloor == null) return candidate;
    final floorSec = effectiveFloor.millisecondsSinceEpoch ~/ 1000;
    final candSec = candidate.millisecondsSinceEpoch ~/ 1000;
    if (candSec <= floorSec) {
      return DateTime.fromMillisecondsSinceEpoch(
        (floorSec + 1) * 1000,
        isUtc: true,
      );
    }
    return candidate;
  }

  /// Files a bill or subscription under [category] (`V3.10g`: a category
  /// removed or renamed on the Categories page). Only the category changes;
  /// a shared one travels as an ordinary `subscription_updated`.
  Future<void> setCommitmentCategory({
    required String id,
    required String? category,
  }) async {
    final existing = await _db.getSubscriptionById(id);
    if (existing == null || existing.category == category) return;
    await _applySubscriptionWrite(
      previous: existing,
      next: existing.copyWith(category: Value(category)),
      updatedAtUtc: _monotonicTimestampAfter(
        existing.createdAt,
        subscriptionId: id,
      ),
      actorId: _resolveActorId(),
    );
  }

  Future<void> _emitAndEnsureApplied({
    required String homeId,
    required String eventType,
    required Map<String, dynamic> payload,
    required DateTime timestampUtc,
    required String actorId,
    required Future<bool> Function() verifyApplied,
  }) async {
    final subId = (payload['id'] ?? payload['subscription_id']) as String?;
    if (subId != null && subId.isNotEmpty) {
      final prev = _lastEmittedUtcBySub[subId];
      if (prev == null || timestampUtc.isAfter(prev)) {
        _lastEmittedUtcBySub[subId] = timestampUtc.toUtc();
      }
    }
    final emit = ref.read(coveEmitActionProvider);
    await emit(
      eventType: eventType,
      payload: payload,
      targetHomeId: homeId,
    );

    if (!await verifyApplied()) {
      await ref.read(localStateStoreProvider).applyEvent(
            homeId: homeId,
            eventType: eventType,
            payload: payload,
            timestamp: timestampUtc,
            authorId: actorId,
          );
    }
  }

  /// Encodes a complete v2 + v17 `LocalSubscription` payload for
  /// `subscription_added` / `subscription_updated`.
  ///
  /// A v16 device reading this payload applies the legacy v2 keys cleanly and
  /// ignores the v17 keys without crashing.
  static Map<String, dynamic> encodeSubscriptionPayload({
    required LocalSubscription sub,
    required DateTime updatedAtUtc,
    required String updatedBy,
    List<Map<String, dynamic>> upsertedPayments =
        const <Map<String, dynamic>>[],
    List<String> deletedPaymentDueOns = const <String>[],
    bool restoredAfterDelete = false,
    bool accountRefCleared = false,
  }) {
    return <String, dynamic>{
      'id': sub.id,
      'home_id': sub.homeId,
      'name': sub.name,
      'amount': sub.amount,
      'currency': sub.currency,
      'billing_cycle': sub.billingCycle,
      'next_billing_date': sub.nextBillingDate.toIso8601String(),
      'category': sub.category,
      'is_active': sub.isActive,
      'is_private': sub.isPrivate,
      'created_by': sub.createdBy,
      'created_at': sub.createdAt.toUtc().toIso8601String(),
      'end_date': sub.endDate?.toIso8601String(),
      'paid_by': sub.paidBy,
      'financed_through': sub.financedThrough,
      'total_installments': sub.totalInstallments,
      'paid_installments': sub.paidInstallments,
      // Schema v17 nullable columns + schema v18 `account_ref`:
      'kind': sub.kind,
      'loan_type': sub.loanType,
      'lender': sub.lender,
      'due_day': sub.dueDay,
      'marked_how': sub.markedHow,
      'who_pays': sub.whoPays,
      'split_json': sub.splitJson,
      'remind_days_before': sub.remindDaysBefore,
      'first_emi_month': sub.firstEmiMonth,
      'loan_amount': sub.loanAmount,
      'interest_rate': sub.interestRate,
      'interest_kind': sub.interestKind,
      'bought_for': sub.boughtFor,
      'loan_account_last4': sub.loanAccountLast4,
      'order_number': sub.orderNumber,
      'last_checked_at': sub.lastCheckedAt?.toUtc().toIso8601String(),
      'last_amount': sub.lastAmount,
      'account_ref': sub.accountRef,
      if (sub.accountRef == null && accountRefCleared)
        'account_ref_cleared': true,
      'closed_at': sub.closedAt?.toUtc().toIso8601String(),
      'closed_how': sub.closedHow,
      // Schema v20 (`V3.7j`): about how many minutes a month the bill buys.
      'time_bought_minutes_per_month': sub.timeBoughtMinutesPerMonth,
      'updated_at': updatedAtUtc.toUtc().toIso8601String(),
      'updated_by': updatedBy,
      if (deletedPaymentDueOns.isNotEmpty)
        'deleted_payment_due_ons': deletedPaymentDueOns,
      if (upsertedPayments.isNotEmpty) 'upserted_payments': upsertedPayments,
      if (restoredAfterDelete) 'restored_after_delete': true,
    };
  }

  static Map<String, dynamic> encodePaymentPayload({
    required String id,
    required String homeId,
    required String subscriptionId,
    required String dueOn,
    required CommitmentPaymentState state,
    required String? paidOn,
    required double? amount,
    required CommitmentPaymentSource source,
    required String? markedBy,
    required DateTime markedAtUtc,
  }) {
    return <String, dynamic>{
      'id': id,
      'home_id': homeId,
      'subscription_id': subscriptionId,
      'due_on': dueOn,
      'state': state.wireValue,
      'paid_on': paidOn,
      'amount': amount,
      'source': source.wireValue,
      'marked_by': markedBy,
      'marked_at': markedAtUtc.toUtc().toIso8601String(),
    };
  }

  Future<void> _upsertPrivatePaymentRow(LocalCommitmentPayment row) async {
    final existing = await _db.getCommitmentPaymentByDueOn(
      row.subscriptionId,
      row.dueOn,
    );
    final effectiveId = existing?.id ?? row.id;
    await _db.into(_db.localCommitmentPayments).insertOnConflictUpdate(
          LocalCommitmentPaymentsCompanion.insert(
            id: effectiveId,
            subscriptionId: row.subscriptionId,
            dueOn: row.dueOn,
            state: row.state,
            paidOn: Value(row.paidOn),
            amount: Value(row.amount),
            source: row.source,
            markedBy: Value(row.markedBy),
            markedAt: row.markedAt,
          ),
        );
  }

  /// Computes the next `nextBillingDate` for `(dueDay, billingCycle)` relative
  /// to [anchorLocal].
  static DateTime computeInitialNextBillingDate({
    required int dueDay,
    required String billingCycle,
    required DateTime anchorLocal,
    int? annualMonth,
    bool lastDay = false,
  }) {
    final today = DateTime(anchorLocal.year, anchorLocal.month, anchorLocal.day);
    final cycleMonths = getBillingCycleMonths(billingCycle);
    if (cycleMonths == 12 && annualMonth != null) {
      var candidateYear = today.year;
      var day = resolveCommitmentDueDay(
        year: candidateYear,
        month: annualMonth,
        dueDay: dueDay,
        lastDay: lastDay,
      );
      var candidate = DateTime(candidateYear, annualMonth, day);
      if (candidate.isBefore(today)) {
        candidateYear += 1;
        day = resolveCommitmentDueDay(
          year: candidateYear,
          month: annualMonth,
          dueDay: dueDay,
          lastDay: lastDay,
        );
        candidate = DateTime(candidateYear, annualMonth, day);
      }
      return candidate;
    }

    final thisMonthDay = resolveCommitmentDueDay(
      year: today.year,
      month: today.month,
      dueDay: dueDay,
      lastDay: lastDay,
    );
    final thisMonthDate = DateTime(today.year, today.month, thisMonthDay);
    if (!thisMonthDate.isBefore(today)) {
      return thisMonthDate;
    }
    final nextMonthAnchor = DateTime(today.year, today.month + cycleMonths, 1);
    final nextMonthDay = resolveCommitmentDueDay(
      year: nextMonthAnchor.year,
      month: nextMonthAnchor.month,
      dueDay: dueDay,
      lastDay: lastDay,
    );
    return DateTime(nextMonthAnchor.year, nextMonthAnchor.month, nextMonthDay);
  }

  /// Advances [currentNextBillingDate] forward by one `billingCycle`, clamping
  /// `29..31` to the target month's real end day via [dueDay].
  static DateTime advanceNextBillingDate({
    required DateTime currentNextBillingDate,
    required String billingCycle,
    int? dueDay,
    bool lastDay = false,
  }) {
    final cycleMonths = getBillingCycleMonths(billingCycle);
    final currentLocal = currentNextBillingDate.toLocal();
    final targetMonthStart = DateTime(
      currentLocal.year,
      currentLocal.month + cycleMonths,
      1,
    );
    final effectiveDueDay = (dueDay ?? currentLocal.day).clamp(1, 31);
    final resolvedDay = resolveCommitmentDueDay(
      year: targetMonthStart.year,
      month: targetMonthStart.month,
      dueDay: effectiveDueDay,
      lastDay: lastDay,
    );
    return DateTime(
      targetMonthStart.year,
      targetMonthStart.month,
      resolvedDay,
    );
  }

  /// Adds a new bill, subscription, or loan (`V3.4a` item 4).
  ///
  /// - Validates `amount > 0`, `dueDay` in `1..31`, `remindDaysBefore` in `0..7`,
  ///   loan tenure `1..360`, `paidInstallments <= totalInstallments`, and
  ///   `loanAccountLast4` (`<= 4` digits).
  /// - Writes optional `accountRef` (`LocalAccounts.id`, schema v18) when linked,
  ///   or `null` when unlinked.
  /// - For loans with `paidInstallments > 0`, writes `N` inferred
  ///   [LocalCommitmentPayments] rows (`source = 'inferred'`).
  /// - Emits strictly **one** `subscription_added` outbox event when shared, or
  ///   writes strictly locally (`0` outbox events) when `isPrivate == true`.
  Future<CommitmentMutationResult> addCommitment({
    String? id,
    required CommitmentKind kind,
    String? name,
    required double amount,
    String? currency,
    String billingCycle = 'monthly',
    required int dueDay,
    bool lastDay = false,
    DateTime? nextBillingDate,
    int? annualRenewalMonth,
    String? category,
    CommitmentMarkedHow markedHow = CommitmentMarkedHow.manual,
    CommitmentWhoPays whoPays = CommitmentWhoPays.you,
    CommitmentCustomSplit? customSplit,
    int remindDaysBefore = 2,
    bool isPrivate = false,
    String? paidBy,
    String? accountRef,
    // Loan-specific optional fields:
    CommitmentLoanType? loanType,
    String? lender,
    int? totalInstallments,
    int? paidInstallments,
    String? firstEmiMonth,
    double? loanAmount,
    double? interestRate,
    CommitmentInterestKind? interestKind,
    double? boughtFor,
    String? loanAccountLast4,
    String? orderNumber,
    DateTime? lastCheckedAt,
    int? timeBoughtMinutesPerMonth,
    DateTime? nowOverride,
  }) async {
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Commitment amount must be greater than zero.',
      );
    }
    final normalizedDueDay = lastDay ? kCommitmentLastDayOfMonth : dueDay;
    if (!isValidCommitmentDueDay(normalizedDueDay)) {
      throw ArgumentError.value(
        dueDay,
        'dueDay',
        'dueDay must be between 1 and 31.',
      );
    }
    if (remindDaysBefore < 0 || remindDaysBefore > 7) {
      throw ArgumentError.value(
        remindDaysBefore,
        'remindDaysBefore',
        'remindDaysBefore must be between 0 and 7.',
      );
    }
    final cleanLast4 = sanitizeLoanAccountLast4(loanAccountLast4);

    final homeId = _requireHomeId();
    final actorId = _resolveActorId();
    final nowLocal = nowOverride ?? clock.now();
    final nowUtc = nowLocal.toUtc();
    final subId = (id != null && id.trim().isNotEmpty)
        ? id.trim()
        : generateCoveUuid();

    final String resolvedCurrency;
    if (currency != null && currency.trim().isNotEmpty) {
      resolvedCurrency = currency.trim();
    } else {
      String fallbackCurrency = 'INR';
      try {
        fallbackCurrency = ref.read(currencyPreferenceProvider).code;
      } catch (_) {}
      resolvedCurrency = fallbackCurrency;
    }

    CommitmentLoanType? resolvedLoanType;
    String? cleanLender;
    int? resolvedTotal;
    int? resolvedPaid;
    String? resolvedFirstEmiMonth;
    DateTime? resolvedEndDate;
    CommitmentMarkedHow effectiveMarkedHow = markedHow;
    String? cleanCategory = category?.trim();

    if (kind == CommitmentKind.loan) {
      resolvedLoanType = loanType ?? CommitmentLoanType.bank;
      if (resolvedLoanType == CommitmentLoanType.cardEmi) {
        effectiveMarkedHow = CommitmentMarkedHow.manual;
      }
      cleanLender =
          (lender != null && lender.trim().isNotEmpty) ? lender.trim() : null;
      final tenure = totalInstallments ?? 12;
      if (tenure < 1 || tenure > 360) {
        throw ArgumentError.value(
          totalInstallments,
          'totalInstallments',
          'Loan tenure must be between 1 and 360 months.',
        );
      }
      final paid = paidInstallments ?? 0;
      if (paid < 0 || paid > tenure) {
        throw ArgumentError.value(
          paidInstallments,
          'paidInstallments',
          'paidInstallments must be between 0 and tenure ($tenure).',
        );
      }
      resolvedTotal = tenure;
      resolvedPaid = paid;
      cleanCategory = (cleanCategory != null && cleanCategory.isNotEmpty)
          ? cleanCategory
          : 'Loan';
    } else if (kind == CommitmentKind.subscription) {
      cleanCategory = (cleanCategory != null && cleanCategory.isNotEmpty)
          ? cleanCategory
          : kCanonicalSubscriptionCategories.first;
      if (!kCanonicalSubscriptionCategories.any(
        (c) => c.toLowerCase() == cleanCategory!.toLowerCase(),
      )) {
        await ref
            .read(customSubscriptionCategoriesProvider.notifier)
            .addCategory(cleanCategory);
      }
    } else {
      cleanCategory = (cleanCategory != null && cleanCategory.isNotEmpty)
          ? cleanCategory
          : kCanonicalBillCategories.first;
      if (!kCanonicalBillCategories.any(
        (c) => c.toLowerCase() == cleanCategory!.toLowerCase(),
      )) {
        await ref
            .read(customBillCategoriesProvider.notifier)
            .addCategory(cleanCategory);
      }
    }

    final defaultName = kind == CommitmentKind.loan
        ? (cleanLender ?? 'Loan')
        : cleanCategory;
    final cleanName =
        (name != null && name.trim().isNotEmpty) ? name.trim() : defaultName;

    final cycleMonths = getBillingCycleMonths(billingCycle);
    DateTime resolvedNextBilling;
    if (kind == CommitmentKind.loan) {
      if (firstEmiMonth != null && isValidCommitmentMonthKey(firstEmiMonth)) {
        resolvedFirstEmiMonth = firstEmiMonth;
        if (nextBillingDate != null) {
          resolvedNextBilling = nextBillingDate;
        } else {
          final nextMonthKey = addCommitmentMonths(
            resolvedFirstEmiMonth,
            (resolvedPaid ?? 0) * cycleMonths,
          );
          resolvedNextBilling = resolveCommitmentDueDate(
            month: nextMonthKey,
            dueDay: normalizedDueDay,
            lastDay: lastDay,
          );
        }
      } else {
        resolvedNextBilling = nextBillingDate ??
            computeInitialNextBillingDate(
              dueDay: normalizedDueDay,
              billingCycle: billingCycle,
              anchorLocal: nowLocal,
              lastDay: lastDay,
            );
        final nextMonthKey =
            formatCommitmentMonthKey(resolvedNextBilling.toLocal());
        resolvedFirstEmiMonth = addCommitmentMonths(
          nextMonthKey,
          -(resolvedPaid ?? 0) * cycleMonths,
        );
      }
      final endMonthKey = addCommitmentMonths(
        resolvedFirstEmiMonth,
        (resolvedTotal! - 1) * cycleMonths,
      );
      resolvedEndDate = resolveCommitmentDueDate(
        month: endMonthKey,
        dueDay: normalizedDueDay,
        lastDay: lastDay,
      );
    } else {
      resolvedNextBilling = nextBillingDate ??
          computeInitialNextBillingDate(
            dueDay: normalizedDueDay,
            billingCycle: billingCycle,
            anchorLocal: nowLocal,
            annualMonth: annualRenewalMonth,
            lastDay: lastDay,
          );
    }

    final homeCreatorId = await _homeCreatorIdFor(homeId);
    final resolvedPaidBy = _resolveLegacyPaidBy(
      whoPays: whoPays,
      actorId: actorId,
      homeCreatorId: homeCreatorId,
      explicitPaidBy: paidBy,
    );
    final storedWho = _householdWord(
      paidBy: resolvedPaidBy,
      createdBy: actorId,
      actorId: actorId,
      homeCreatorId: homeCreatorId,
      actorChoice: whoPays,
    );
    final isLoanAlreadyPaidOff = kind == CommitmentKind.loan &&
        resolvedTotal != null &&
        resolvedPaid != null &&
        resolvedPaid >= resolvedTotal;

    final cleanOrder = (orderNumber != null && orderNumber.trim().isNotEmpty)
        ? orderNumber.trim()
        : null;
    final cleanSplitJson = storedWho == CommitmentWhoPays.both
        ? _actorSplitToHousehold(customSplit, actorId, homeCreatorId)?.encode()
        : null;
    final cleanAccountRef =
        (accountRef != null && accountRef.trim().isNotEmpty)
            ? accountRef.trim()
            : null;

    final subRow = LocalSubscription(
      id: subId,
      homeId: homeId,
      name: cleanName,
      amount: amount,
      currency: resolvedCurrency,
      billingCycle: billingCycle,
      nextBillingDate: resolvedNextBilling,
      category: cleanCategory,
      isActive: !isLoanAlreadyPaidOff,
      isPrivate: isPrivate,
      createdBy: actorId,
      createdAt: nowUtc,
      endDate: resolvedEndDate,
      paidBy: resolvedPaidBy,
      financedThrough: cleanLender,
      totalInstallments: resolvedTotal,
      paidInstallments: resolvedPaid,
      kind: kind.wireValue,
      loanType: resolvedLoanType?.wireValue,
      lender: cleanLender,
      dueDay: normalizedDueDay,
      markedHow: effectiveMarkedHow.wireValue,
      whoPays: storedWho.wireValue,
      splitJson: cleanSplitJson,
      remindDaysBefore: remindDaysBefore,
      firstEmiMonth: resolvedFirstEmiMonth,
      loanAmount: loanAmount,
      interestRate: interestRate,
      interestKind: interestKind?.wireValue,
      boughtFor: boughtFor,
      loanAccountLast4: cleanLast4,
      orderNumber: cleanOrder,
      lastCheckedAt: lastCheckedAt?.toUtc() ??
          (kind == CommitmentKind.subscription ? nowUtc : null),
      lastAmount: null,
      accountRef: cleanAccountRef,
      closedAt: isLoanAlreadyPaidOff ? nowUtc : null,
      closedHow:
          isLoanAlreadyPaidOff ? CommitmentClosedHow.paidOff.wireValue : null,
      timeBoughtMinutesPerMonth: cleanTimeBoughtMinutes(
        timeBoughtMinutesPerMonth,
      ),
    );

    final inferredSpecs = (kind == CommitmentKind.loan &&
            resolvedPaid != null &&
            resolvedPaid > 0 &&
            resolvedFirstEmiMonth != null)
        ? buildInferredLoanPayments(
            subscriptionId: subId,
            paidCount: resolvedPaid,
            dueDay: normalizedDueDay,
            amount: amount,
            markedAtUtc: nowUtc,
            markedBy: actorId,
            cycleMonths: cycleMonths,
            firstEmiMonthKey: resolvedFirstEmiMonth,
          )
        : const <InferredCommitmentPaymentSpec>[];

    if (isPrivate) {
      await _db.transaction(() async {
        await _db.into(_db.localSubscriptions).insertOnConflictUpdate(subRow);
        for (final spec in inferredSpecs) {
          await _db.into(_db.localCommitmentPayments).insertOnConflictUpdate(
                LocalCommitmentPaymentsCompanion.insert(
                  id: spec.id,
                  subscriptionId: spec.subscriptionId,
                  dueOn: spec.dueOn,
                  state: spec.state,
                  paidOn: Value(spec.paidOn),
                  amount: Value(spec.amount),
                  source: spec.source,
                  markedBy: Value(spec.markedBy),
                  markedAt: spec.markedAtUtc,
                ),
              );
        }
        await _db.recordActivityEvent(
          LocalActivityEventsCompanion.insert(
            id: 'subscription_added_${subId}_${nowUtc.millisecondsSinceEpoch}',
            homeId: homeId,
            actorId: actorId,
            eventType: CommitmentEventTypes.subscriptionAdded,
            payloadJson: jsonEncode(
              encodeSubscriptionPayload(
                sub: subRow,
                updatedAtUtc: nowUtc,
                updatedBy: actorId,
              ),
            ),
            createdAt: nowUtc,
            syncStatus: const Value('savedLocally'),
            isPrivate: const Value(true),
          ),
        );
      });
    } else {
      final upsertedPayments = <Map<String, dynamic>>[
        for (final spec in inferredSpecs)
          encodePaymentPayload(
            id: spec.id,
            homeId: homeId,
            subscriptionId: spec.subscriptionId,
            dueOn: spec.dueOn,
            state: CommitmentPaymentState.paid,
            paidOn: spec.paidOn,
            amount: spec.amount,
            source: CommitmentPaymentSource.inferred,
            markedBy: spec.markedBy,
            markedAtUtc: spec.markedAtUtc,
          ),
      ];
      final payload = encodeSubscriptionPayload(
        sub: subRow,
        updatedAtUtc: nowUtc,
        updatedBy: actorId,
        upsertedPayments: upsertedPayments,
      );
      await _emitAndEnsureApplied(
        homeId: homeId,
        eventType: CommitmentEventTypes.subscriptionAdded,
        payload: payload,
        timestampUtc: nowUtc,
        actorId: actorId,
        verifyApplied: () async =>
            (await _db.getSubscriptionById(subId)) != null,
      );
    }

    return CommitmentMutationResult(
      subscriptionId: subId,
      onUndo: () async {
        await deleteCommitment(
          id: subId,
          nowOverride: _monotonicTimestampAfter(nowUtc),
        );
      },
    );
  }

  /// Convenience wrapper for adding a monthly or yearly bill (`kind == 'bill'`).
  Future<CommitmentMutationResult> addBill({
    String? id,
    String? name,
    required double amount,
    String? currency,
    String billingCycle = 'monthly',
    required int dueDay,
    bool lastDay = false,
    DateTime? nextBillingDate,
    int? annualRenewalMonth,
    String category = 'Home',
    CommitmentMarkedHow markedHow = CommitmentMarkedHow.manual,
    CommitmentWhoPays whoPays = CommitmentWhoPays.you,
    CommitmentCustomSplit? customSplit,
    int remindDaysBefore = 2,
    bool isPrivate = false,
    String? accountRef,
    DateTime? nowOverride,
  }) =>
      addCommitment(
        id: id,
        kind: CommitmentKind.bill,
        name: name,
        amount: amount,
        currency: currency,
        billingCycle: billingCycle,
        dueDay: dueDay,
        lastDay: lastDay,
        nextBillingDate: nextBillingDate,
        annualRenewalMonth: annualRenewalMonth,
        category: category,
        markedHow: markedHow,
        whoPays: whoPays,
        customSplit: customSplit,
        remindDaysBefore: remindDaysBefore,
        isPrivate: isPrivate,
        accountRef: accountRef,
        nowOverride: nowOverride,
      );

  /// Convenience wrapper for adding a subscription (`kind == 'subscription'`).
  Future<CommitmentMutationResult> addSubscriptionCommitment({
    String? id,
    String? name,
    required double amount,
    String? currency,
    String billingCycle = 'monthly',
    required int dueDay,
    bool lastDay = false,
    DateTime? nextBillingDate,
    int? annualRenewalMonth,
    String category = 'Streaming',
    CommitmentMarkedHow markedHow = CommitmentMarkedHow.manual,
    CommitmentWhoPays whoPays = CommitmentWhoPays.you,
    CommitmentCustomSplit? customSplit,
    int remindDaysBefore = 2,
    bool isPrivate = false,
    String? accountRef,
    DateTime? lastCheckedAt,
    DateTime? nowOverride,
  }) =>
      addCommitment(
        id: id,
        kind: CommitmentKind.subscription,
        name: name,
        amount: amount,
        currency: currency,
        billingCycle: billingCycle,
        dueDay: dueDay,
        lastDay: lastDay,
        nextBillingDate: nextBillingDate,
        annualRenewalMonth: annualRenewalMonth,
        category: category,
        markedHow: markedHow,
        whoPays: whoPays,
        customSplit: customSplit,
        remindDaysBefore: remindDaysBefore,
        isPrivate: isPrivate,
        accountRef: accountRef,
        lastCheckedAt: lastCheckedAt,
        nowOverride: nowOverride,
      );

  /// Convenience wrapper for adding a loan / EMI (`kind == 'loan'`).
  Future<CommitmentMutationResult> addLoan({
    String? id,
    String? name,
    required CommitmentLoanType loanType,
    String? lender,
    required double amount,
    String? currency,
    required int dueDay,
    bool lastDay = false,
    DateTime? nextBillingDate,
    CommitmentMarkedHow markedHow = CommitmentMarkedHow.manual,
    CommitmentWhoPays whoPays = CommitmentWhoPays.you,
    CommitmentCustomSplit? customSplit,
    int remindDaysBefore = 2,
    required int totalInstallments,
    int paidInstallments = 0,
    String? firstEmiMonth,
    double? loanAmount,
    double? interestRate,
    CommitmentInterestKind? interestKind,
    double? boughtFor,
    String? loanAccountLast4,
    String? orderNumber,
    bool isPrivate = false,
    String? accountRef,
    DateTime? nowOverride,
  }) =>
      addCommitment(
        id: id,
        kind: CommitmentKind.loan,
        name: name,
        loanType: loanType,
        lender: lender,
        amount: amount,
        currency: currency,
        dueDay: dueDay,
        lastDay: lastDay,
        nextBillingDate: nextBillingDate,
        markedHow: markedHow,
        whoPays: whoPays,
        customSplit: customSplit,
        remindDaysBefore: remindDaysBefore,
        totalInstallments: totalInstallments,
        paidInstallments: paidInstallments,
        firstEmiMonth: firstEmiMonth,
        loanAmount: loanAmount,
        interestRate: interestRate,
        interestKind: interestKind,
        boughtFor: boughtFor,
        loanAccountLast4: loanAccountLast4,
        orderNumber: orderNumber,
        isPrivate: isPrivate,
        accountRef: accountRef,
        nowOverride: nowOverride,
      );

  /// Edits an existing bill, subscription, or loan (`V3.4a` item 4).
  ///
  /// **Subscription price-change rule**: When the commitment is a
  /// `'subscription'` and [amount] changes, writes the previous `amount` into
  /// `lastAmount` before updating `amount`.
  Future<CommitmentMutationResult> editCommitment({
    required String id,
    CommitmentKind? kind,
    String? name,
    double? amount,
    String? currency,
    String? billingCycle,
    int? dueDay,
    bool lastDay = false,
    DateTime? nextBillingDate,
    String? category,
    CommitmentMarkedHow? markedHow,
    CommitmentWhoPays? whoPays,
    CommitmentCustomSplit? customSplit,
    bool clearCustomSplit = false,
    int? remindDaysBefore,
    bool? isPrivate,
    String? paidBy,
    String? accountRef,
    bool clearAccountRef = false,
    CommitmentLoanType? loanType,
    String? lender,
    bool clearLender = false,
    int? totalInstallments,
    int? paidInstallments,
    String? firstEmiMonth,
    DateTime? endDate,
    double? loanAmount,
    bool clearLoanAmount = false,
    double? interestRate,
    bool clearInterestRate = false,
    CommitmentInterestKind? interestKind,
    bool clearInterestKind = false,
    double? boughtFor,
    bool clearBoughtFor = false,
    String? loanAccountLast4,
    bool clearLoanAccountLast4 = false,
    String? orderNumber,
    bool clearOrderNumber = false,
    DateTime? lastCheckedAt,
    bool clearLastAmount = false,
    bool reconcileInferredPayments = false,
    int? timeBoughtMinutesPerMonth,
    bool clearTimeBought = false,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getSubscriptionById(id);
    if (existing == null) {
      throw StateError('Commitment $id not found.');
    }
    final homeId = _requireHomeId(existing.homeId);
    final actorId = _resolveActorId();
    final nowUtc = _monotonicTimestampAfter(
      existing.createdAt,
      nowOverride: nowOverride,
      subscriptionId: id,
    );

    if (amount != null && (!amount.isFinite || amount <= 0)) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Commitment amount must be greater than zero.',
      );
    }
    final nextDueDay = lastDay
        ? kCommitmentLastDayOfMonth
        : (dueDay ?? existing.dueDay ?? existing.nextBillingDate.toLocal().day);
    if (!isValidCommitmentDueDay(nextDueDay)) {
      throw ArgumentError.value(
        dueDay,
        'dueDay',
        'dueDay must be between 1 and 31.',
      );
    }
    final nextRemind = remindDaysBefore ?? existing.remindDaysBefore;
    if (nextRemind != null && (nextRemind < 0 || nextRemind > 7)) {
      throw ArgumentError.value(
        remindDaysBefore,
        'remindDaysBefore',
        'remindDaysBefore must be between 0 and 7.',
      );
    }

    final String? nextLast4 = clearLoanAccountLast4
        ? null
        : (loanAccountLast4 != null
            ? sanitizeLoanAccountLast4(loanAccountLast4)
            : existing.loanAccountLast4);

    final effectiveKind =
        kind ?? resolveEffectiveCommitmentKind(existing);
    final nextAmount = amount ?? existing.amount;

    // V3.4a item 4: an amount change on a subscription writes `lastAmount` first!
    double? nextLastAmount = existing.lastAmount;
    if (clearLastAmount) {
      nextLastAmount = null;
    } else if (effectiveKind == CommitmentKind.subscription &&
        amount != null &&
        !_sameCommitmentAmount(amount, existing.amount)) {
      nextLastAmount = existing.amount;
    }

    final nextCycle = billingCycle ?? existing.billingCycle;
    final nextCategory = category != null
        ? (category.trim().isNotEmpty ? category.trim() : existing.category)
        : existing.category;
    final nextName = name != null
        ? (name.trim().isNotEmpty
            ? name.trim()
            : (nextCategory ?? existing.name))
        : existing.name;

    final nextLoanType = effectiveKind == CommitmentKind.loan
        ? (loanType?.wireValue ??
            existing.loanType ??
            CommitmentLoanType.bank.wireValue)
        : null;
    final nextLender = clearLender
        ? null
        : (lender != null
            ? (lender.trim().isNotEmpty ? lender.trim() : null)
            : existing.lender);
    final nextFinancedThrough = clearLender
        ? null
        : (lender != null ? nextLender : existing.financedThrough);

    CommitmentMarkedHow nextMarked = markedHow ??
        CommitmentMarkedHow.tryFromWire(existing.markedHow) ??
        CommitmentMarkedHow.manual;
    if (nextLoanType == CommitmentLoanType.cardEmi.wireValue &&
        markedHow == null) {
      nextMarked = CommitmentMarkedHow.manual;
    }

    // Who pays (`V3.15a`): [whoPays] is the phone's choice (`you` = the
    // person holding it); the id is stored, the word is derived from it.
    final homeCreatorId = await _homeCreatorIdFor(homeId);
    final existingWho =
        resolveEffectiveWhoPays(existing, homeCreatorId: homeCreatorId);
    final nextPaidBy = paidBy ??
        (whoPays != null
            ? _resolveLegacyPaidBy(
                whoPays: whoPays,
                actorId: actorId,
                homeCreatorId: homeCreatorId,
                rowCreatorId: existing.createdBy,
              )
            : (existing.paidBy ?? actorId));
    final nextWho = _householdWord(
      paidBy: nextPaidBy,
      createdBy: existing.createdBy,
      actorId: actorId,
      homeCreatorId: homeCreatorId,
      actorChoice: whoPays ??
          _actorToHousehold(existingWho, actorId, homeCreatorId),
    );
    final nextSplitJson = nextWho != CommitmentWhoPays.both || clearCustomSplit
        ? null
        : (customSplit != null
            ? _actorSplitToHousehold(customSplit, actorId, homeCreatorId)
                ?.encode()
            : existing.splitJson);

    final nextTotal = totalInstallments ?? existing.totalInstallments;
    final nextPaid = paidInstallments ?? existing.paidInstallments;
    if (nextTotal != null && (nextTotal < 1 || nextTotal > 360)) {
      throw ArgumentError.value(
        totalInstallments,
        'totalInstallments',
        'Loan tenure must be between 1 and 360 months.',
      );
    }
    if (nextTotal != null &&
        nextPaid != null &&
        (nextPaid < 0 || nextPaid > nextTotal)) {
      throw ArgumentError.value(
        paidInstallments,
        'paidInstallments',
        'paidInstallments must be between 0 and tenure ($nextTotal).',
      );
    }

    final nextFirstEmiMonth = firstEmiMonth ?? existing.firstEmiMonth;
    if (nextFirstEmiMonth != null &&
        !isValidCommitmentMonthKey(nextFirstEmiMonth)) {
      throw ArgumentError.value(
        firstEmiMonth,
        'firstEmiMonth',
        'Expected canonical YYYY-MM month key.',
      );
    }

    final cycleMonths = getBillingCycleMonths(nextCycle);
    DateTime resolvedNextBilling = nextBillingDate ?? existing.nextBillingDate;
    if (nextBillingDate == null &&
        effectiveKind == CommitmentKind.loan &&
        reconcileInferredPayments &&
        nextFirstEmiMonth != null &&
        nextPaid != null) {
      final nextMonthKey = addCommitmentMonths(
        nextFirstEmiMonth,
        nextPaid * cycleMonths,
      );
      resolvedNextBilling = resolveCommitmentDueDate(
        month: nextMonthKey,
        dueDay: nextDueDay,
        lastDay: lastDay,
      );
    } else if (nextBillingDate == null &&
        (dueDay != null || lastDay) &&
        dueDay != existing.dueDay) {
      final curLocal = existing.nextBillingDate.toLocal();
      final clamped = resolveCommitmentDueDay(
        year: curLocal.year,
        month: curLocal.month,
        dueDay: nextDueDay,
        lastDay: lastDay,
      );
      resolvedNextBilling = DateTime(curLocal.year, curLocal.month, clamped);
    }

    DateTime? resolvedEndDate = endDate ?? existing.endDate;
    if (effectiveKind == CommitmentKind.loan &&
        endDate == null &&
        nextFirstEmiMonth != null &&
        nextTotal != null) {
      final endMonthKey = addCommitmentMonths(
        nextFirstEmiMonth,
        (nextTotal - 1) * cycleMonths,
      );
      resolvedEndDate = resolveCommitmentDueDate(
        month: endMonthKey,
        dueDay: nextDueDay,
        lastDay: lastDay,
      );
    }

    var resolvedIsActive = existing.isActive;
    DateTime? resolvedClosedAt = existing.closedAt;
    String? resolvedClosedHow = existing.closedHow;
    if (effectiveKind == CommitmentKind.loan &&
        reconcileInferredPayments &&
        nextTotal != null &&
        nextPaid != null &&
        existing.closedHow != CommitmentClosedHow.early.wireValue) {
      if (nextPaid >= nextTotal) {
        resolvedIsActive = false;
        resolvedClosedAt = existing.closedAt ?? nowUtc;
        resolvedClosedHow = CommitmentClosedHow.paidOff.wireValue;
      } else if (existing.closedHow == CommitmentClosedHow.paidOff.wireValue) {
        resolvedIsActive = true;
        resolvedClosedAt = null;
        resolvedClosedHow = null;
      }
    }

    final nextIsPrivate = isPrivate ?? existing.isPrivate;

    List<LocalCommitmentPayment> snapshotPayments =
        const <LocalCommitmentPayment>[];
    List<LocalCommitmentPayment> reconciledTargetPayments =
        const <LocalCommitmentPayment>[];
    List<String> deletedPaymentDueOns = const <String>[];
    if (effectiveKind == CommitmentKind.loan &&
        reconcileInferredPayments &&
        nextFirstEmiMonth != null &&
        nextPaid != null) {
      snapshotPayments = await _db.getCommitmentPayments(id);
      final nonInferredMonths = <String>{
        for (final p in snapshotPayments)
          if (p.source != CommitmentPaymentSource.inferred.wireValue &&
              p.dueOn.length >= 7)
            p.dueOn.substring(0, 7),
      };
      final targetSpecs = buildInferredLoanPayments(
        subscriptionId: id,
        paidCount: nextPaid,
        dueDay: nextDueDay,
        amount: nextAmount,
        markedAtUtc: nowUtc,
        markedBy: actorId,
        cycleMonths: cycleMonths,
        firstEmiMonthKey: nextFirstEmiMonth,
      );
      reconciledTargetPayments = <LocalCommitmentPayment>[
        for (final spec in targetSpecs)
          if (!nonInferredMonths.contains(spec.dueOn.substring(0, 7)))
            LocalCommitmentPayment(
              id: spec.id,
              subscriptionId: spec.subscriptionId,
              dueOn: spec.dueOn,
              state: spec.state,
              paidOn: spec.paidOn,
              amount: spec.amount,
              source: spec.source,
              markedBy: spec.markedBy,
              markedAt: spec.markedAtUtc,
            ),
      ];
      final targetDueOns = <String>{
        for (final p in reconciledTargetPayments) p.dueOn,
      };
      deletedPaymentDueOns = <String>[
        for (final p in snapshotPayments)
          if (p.source == CommitmentPaymentSource.inferred.wireValue &&
              !targetDueOns.contains(p.dueOn))
            p.dueOn,
      ];
    }

    final updatedRow = LocalSubscription(
      id: existing.id,
      homeId: homeId,
      name: nextName,
      amount: nextAmount,
      currency: currency ?? existing.currency,
      billingCycle: nextCycle,
      nextBillingDate: resolvedNextBilling,
      category: nextCategory,
      isActive: resolvedIsActive,
      isPrivate: nextIsPrivate,
      createdBy: existing.createdBy,
      createdAt: existing.createdAt,
      endDate: resolvedEndDate,
      paidBy: nextPaidBy,
      financedThrough: nextFinancedThrough,
      totalInstallments: nextTotal,
      paidInstallments: nextPaid,
      kind: effectiveKind?.wireValue ?? existing.kind,
      loanType: nextLoanType,
      lender: nextLender,
      dueDay: nextDueDay,
      markedHow: nextMarked.wireValue,
      whoPays: nextWho.wireValue,
      splitJson: nextSplitJson,
      remindDaysBefore: nextRemind,
      firstEmiMonth: nextFirstEmiMonth,
      loanAmount:
          clearLoanAmount ? null : (loanAmount ?? existing.loanAmount),
      interestRate:
          clearInterestRate ? null : (interestRate ?? existing.interestRate),
      interestKind: clearInterestKind
          ? null
          : (interestKind != null
              ? interestKind.wireValue
              : existing.interestKind),
      boughtFor: clearBoughtFor ? null : (boughtFor ?? existing.boughtFor),
      loanAccountLast4: nextLast4,
      orderNumber: clearOrderNumber
          ? null
          : (orderNumber != null
              ? (orderNumber.trim().isNotEmpty ? orderNumber.trim() : null)
              : existing.orderNumber),
      lastCheckedAt: lastCheckedAt?.toUtc() ?? existing.lastCheckedAt,
      lastAmount: nextLastAmount,
      accountRef: clearAccountRef
          ? null
          : (accountRef != null
              ? (accountRef.trim().isNotEmpty ? accountRef.trim() : null)
              : existing.accountRef),
      closedAt: resolvedClosedAt,
      closedHow: resolvedClosedHow,
      // V3.7j: the hours a bill buys are kept unless typed again or cleared.
      timeBoughtMinutesPerMonth: clearTimeBought
          ? null
          : (cleanTimeBoughtMinutes(timeBoughtMinutesPerMonth) ??
                existing.timeBoughtMinutesPerMonth),
    );

    await _applySubscriptionWrite(
      previous: existing,
      next: updatedRow,
      updatedAtUtc: nowUtc,
      actorId: actorId,
      upsertedPayments: reconciledTargetPayments,
      deletedPaymentDueOns: deletedPaymentDueOns,
    );

    return CommitmentMutationResult(
      subscriptionId: id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc, subscriptionId: id);
        final undoActor = _resolveActorId();
        List<LocalCommitmentPayment> undoUpserts =
            const <LocalCommitmentPayment>[];
        List<String> undoDeletes = const <String>[];
        if (effectiveKind == CommitmentKind.loan && reconcileInferredPayments) {
          final snapshotDueOns = <String>{
            for (final p in snapshotPayments) p.dueOn,
          };
          undoDeletes = <String>[
            for (final p in reconciledTargetPayments)
              if (!snapshotDueOns.contains(p.dueOn)) p.dueOn,
          ];
          undoUpserts = <LocalCommitmentPayment>[
            for (final p in snapshotPayments)
              p.copyWith(markedAt: undoNow),
          ];
        }
        await _applySubscriptionWrite(
          previous: updatedRow,
          next: existing,
          updatedAtUtc: undoNow,
          actorId: undoActor,
          upsertedPayments: undoUpserts,
          deletedPaymentDueOns: undoDeletes,
        );
      },
    );
  }

  Future<void> _applySubscriptionWrite({
    required LocalSubscription previous,
    required LocalSubscription next,
    required DateTime updatedAtUtc,
    required String actorId,
    List<LocalCommitmentPayment> upsertedPayments =
        const <LocalCommitmentPayment>[],
    List<String> deletedPaymentDueOns = const <String>[],
  }) async {
    if (next.isPrivate) {
      // If transitioning from shared -> private, remove from partner's relay
      // first, then store strictly locally (clear local tombstone so private
      // row stays intact).
      if (!previous.isPrivate) {
        final emit = ref.read(coveEmitActionProvider);
        await emit(
          eventType: CommitmentEventTypes.subscriptionDeleted,
          targetHomeId: next.homeId,
          payload: <String, dynamic>{
            'id': next.id,
            'home_id': next.homeId,
          },
        );
        await _db.clearTombstone(next.id);
      }
      await _db.transaction(() async {
        await _db.into(_db.localSubscriptions).insertOnConflictUpdate(next);
        for (final dueOn in deletedPaymentDueOns) {
          await (_db.delete(_db.localCommitmentPayments)
                ..where(
                  (t) =>
                      t.subscriptionId.equals(next.id) &
                      t.dueOn.equals(dueOn),
                ))
              .go();
        }
        for (final row in upsertedPayments) {
          await _upsertPrivatePaymentRow(row);
        }
      });
      return;
    }

    final encodedPayments = <Map<String, dynamic>>[
      for (final p in upsertedPayments)
        encodePaymentPayload(
          id: p.id,
          homeId: next.homeId,
          subscriptionId: next.id,
          dueOn: p.dueOn,
          state: CommitmentPaymentState.tryFromWire(p.state) ??
              CommitmentPaymentState.paid,
          paidOn: p.paidOn,
          amount: p.amount,
          source: CommitmentPaymentSource.tryFromWire(p.source) ??
              CommitmentPaymentSource.inferred,
          markedBy: p.markedBy ?? actorId,
          markedAtUtc: updatedAtUtc,
        ),
    ];

    final payload = encodeSubscriptionPayload(
      sub: next,
      updatedAtUtc: updatedAtUtc,
      updatedBy: actorId,
      upsertedPayments: encodedPayments,
      deletedPaymentDueOns: deletedPaymentDueOns,
      accountRefCleared: previous.accountRef != null && next.accountRef == null,
    );
    await _emitAndEnsureApplied(
      homeId: next.homeId,
      eventType: CommitmentEventTypes.subscriptionUpdated,
      payload: payload,
      timestampUtc: updatedAtUtc,
      actorId: actorId,
      verifyApplied: () async {
        final row = await _db.getSubscriptionById(next.id);
        final rowCheckedSec = row?.lastCheckedAt == null
            ? null
            : row!.lastCheckedAt!.toUtc().millisecondsSinceEpoch ~/ 1000;
        final nextCheckedSec = next.lastCheckedAt == null
            ? null
            : next.lastCheckedAt!.toUtc().millisecondsSinceEpoch ~/ 1000;
        var paymentsOk = true;
        if (deletedPaymentDueOns.isNotEmpty) {
          for (final dueOn in deletedPaymentDueOns) {
            if (await _db.getCommitmentPaymentByDueOn(next.id, dueOn) != null) {
              paymentsOk = false;
              break;
            }
          }
        }
        if (paymentsOk && upsertedPayments.isNotEmpty) {
          for (final p in upsertedPayments) {
            if (await _db.getCommitmentPaymentByDueOn(next.id, p.dueOn) ==
                null) {
              paymentsOk = false;
              break;
            }
          }
        }
        return paymentsOk &&
            row != null &&
            row.name == next.name &&
            _sameCommitmentAmount(row.amount, next.amount) &&
            row.nextBillingDate == next.nextBillingDate &&
            row.totalInstallments == next.totalInstallments &&
            row.paidInstallments == next.paidInstallments &&
            row.firstEmiMonth == next.firstEmiMonth &&
            row.loanType == next.loanType &&
            row.lender == next.lender &&
            row.remindDaysBefore == next.remindDaysBefore &&
            row.loanAccountLast4 == next.loanAccountLast4 &&
            row.orderNumber == next.orderNumber &&
            _sameCommitmentAmount(row.loanAmount, next.loanAmount) &&
            _sameCommitmentAmount(row.boughtFor, next.boughtFor) &&
            row.isActive == next.isActive &&
            row.closedHow == next.closedHow &&
            row.dueDay == next.dueDay &&
            row.markedHow == next.markedHow &&
            row.whoPays == next.whoPays &&
            row.splitJson == next.splitJson &&
            row.interestKind == next.interestKind &&
            _sameCommitmentAmount(row.interestRate, next.interestRate) &&
            row.accountRef == next.accountRef &&
            rowCheckedSec == nextCheckedSec &&
            _sameCommitmentAmount(row.lastAmount, next.lastAmount);
      },
    );
  }

  /// Marks a bill, subscription, or loan installment as `'paid'` (`V3.4a` item 4).
  ///
  /// Both v3 screens and v2's `SubscriptionController.renewOrPaySubscription`
  /// call this single function so both flags produce the exact same state:
  /// 1. Writes a [LocalCommitmentPayments] row (`state = 'paid'`, actual `amount`
  ///    defaulting to `sub.amount`, `source = 'exact' | 'auto'`).
  /// 2. Advances `nextBillingDate` by one `billingCycle`.
  /// 3. Increments `paidInstallments` on loans/EMIs (completing with
  ///    `paidInstallments = total`, `isActive = false`, `closedAt`, and
  ///    `closedHow = 'paid_off'` when reaching `totalInstallments`).
  ///
  /// Calling `.undo()` on the returned [CommitmentMutationResult] (or calling
  /// [undoMarkCommitmentPaid]) reverses **all three**.
  Future<CommitmentMutationResult> markCommitmentPaid({
    required String id,
    String? dueOn,
    String? paidOn,
    double? amount,
    CommitmentPaymentSource source = CommitmentPaymentSource.exact,
    bool? isPrivateOverride,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getSubscriptionById(id);
    if (existing == null) {
      throw StateError('Commitment $id not found.');
    }
    if (amount != null && (!amount.isFinite || amount <= 0)) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Paid amount must be greater than zero.',
      );
    }
    if (dueOn != null && !isValidCommitmentDateKey(dueOn)) {
      throw ArgumentError.value(
        dueOn,
        'dueOn',
        'Expected valid dueOn date in YYYY-MM-DD format.',
      );
    }
    if (paidOn != null && !isValidCommitmentDateKey(paidOn)) {
      throw ArgumentError.value(
        paidOn,
        'paidOn',
        'Expected valid paidOn date in YYYY-MM-DD format.',
      );
    }

    final homeId = _requireHomeId(existing.homeId);
    final actorId = _resolveActorId();
    final nowLocal = nowOverride ?? clock.now();
    final nowUtc = nowLocal.toUtc();
    final effectiveIsPrivate = isPrivateOverride ?? existing.isPrivate;

    final currentNextLocal = existing.nextBillingDate.toLocal();
    final currentNextKey = formatCommitmentDateKey(currentNextLocal);
    final resolvedDueOn = dueOn ?? currentNextKey;
    final resolvedPaidOn = paidOn ?? formatCommitmentDateKey(nowLocal);
    final resolvedAmount = amount ?? existing.amount;

    final previousPayment = await _db.getCommitmentPaymentByDueOn(
      existing.id,
      resolvedDueOn,
    );
    final paymentId = previousPayment?.id ?? generateCoveUuid();
    final paymentMarkedAt = _monotonicTimestampAfter(
      previousPayment?.markedAt,
      nowOverride: nowUtc,
      subscriptionId: existing.id,
    );

    final shouldAdvanceNext = resolvedDueOn.compareTo(currentNextKey) >= 0;
    final advanceAnchor = resolvedDueOn.compareTo(currentNextKey) > 0
        ? parseCommitmentDateKey(resolvedDueOn)
        : existing.nextBillingDate;
    final advancedNext = shouldAdvanceNext
        ? advanceNextBillingDate(
            currentNextBillingDate: advanceAnchor,
            billingCycle: existing.billingCycle,
            dueDay: existing.dueDay,
          )
        : existing.nextBillingDate;

    final isEmi = existing.kind == CommitmentKind.loan.wireValue ||
        existing.endDate != null ||
        (existing.totalInstallments != null && existing.totalInstallments! > 0);
    int? newPaid = existing.paidInstallments;
    var newIsActive = existing.isActive;
    DateTime? newClosedAt = existing.closedAt;
    String? newClosedHow = existing.closedHow;

    if (isEmi) {
      final total = existing.totalInstallments ?? 12;
      final currentPaid = existing.paidInstallments ?? 0;
      newPaid = currentPaid + 1;
      if (newPaid >= total) {
        newPaid = total;
        newIsActive = false;
        newClosedAt = existing.closedAt ?? paymentMarkedAt;
        newClosedHow =
            existing.closedHow ?? CommitmentClosedHow.paidOff.wireValue;
      }
    }

    final nextSub = existing.copyWith(
      nextBillingDate: advancedNext,
      paidInstallments: Value(newPaid),
      isActive: newIsActive,
      isPrivate: effectiveIsPrivate,
      closedAt: Value(newClosedAt),
      closedHow: Value(newClosedHow),
    );

    final newPaymentRow = LocalCommitmentPayment(
      id: paymentId,
      subscriptionId: existing.id,
      dueOn: resolvedDueOn,
      state: CommitmentPaymentState.paid.wireValue,
      paidOn: resolvedPaidOn,
      amount: resolvedAmount,
      source: source.wireValue,
      markedBy: actorId,
      markedAt: paymentMarkedAt,
    );

    if (effectiveIsPrivate) {
      await _db.transaction(() async {
        await _db.into(_db.localSubscriptions).insertOnConflictUpdate(nextSub);
        await _upsertPrivatePaymentRow(newPaymentRow);
      });
    } else {
      final subPayload = encodeSubscriptionPayload(
        sub: nextSub,
        updatedAtUtc: paymentMarkedAt,
        updatedBy: actorId,
      );
      await _emitAndEnsureApplied(
        homeId: homeId,
        eventType: CommitmentEventTypes.subscriptionUpdated,
        payload: subPayload,
        timestampUtc: paymentMarkedAt,
        actorId: actorId,
        verifyApplied: () async {
          final s = await _db.getSubscriptionById(existing.id);
          return s != null &&
              s.nextBillingDate == advancedNext &&
              s.paidInstallments == newPaid &&
              s.isActive == newIsActive;
        },
      );

      final payPayload = encodePaymentPayload(
        id: paymentId,
        homeId: homeId,
        subscriptionId: existing.id,
        dueOn: resolvedDueOn,
        state: CommitmentPaymentState.paid,
        paidOn: resolvedPaidOn,
        amount: resolvedAmount,
        source: source,
        markedBy: actorId,
        markedAtUtc: paymentMarkedAt,
      );
      await _emitAndEnsureApplied(
        homeId: homeId,
        eventType: CommitmentEventTypes.paymentUpdated,
        payload: payPayload,
        timestampUtc: paymentMarkedAt,
        actorId: actorId,
        verifyApplied: () async {
          final p = await _db.getCommitmentPaymentByDueOn(
            existing.id,
            resolvedDueOn,
          );
          return p != null && p.state == CommitmentPaymentState.paid.wireValue;
        },
      );
    }

    return CommitmentMutationResult(
      subscriptionId: existing.id,
      paymentId: paymentId,
      dueOn: resolvedDueOn,
      onUndo: () => undoMarkCommitmentPaid(
        subscriptionBeforeMark: existing,
        dueOn: resolvedDueOn,
        previousPayment: previousPayment,
        floorUtc: paymentMarkedAt,
      ),
    );
  }

  /// Reverses [markCommitmentPaid] (`V3.4a` item 4: reverses all three —
  /// removes/restores the [LocalCommitmentPayments] row, restores
  /// `nextBillingDate`, and restores `paidInstallments` / `isActive` /
  /// `closedAt` / `closedHow`).
  Future<void> undoMarkCommitmentPaid({
    required LocalSubscription subscriptionBeforeMark,
    required String dueOn,
    LocalCommitmentPayment? previousPayment,
    DateTime? floorUtc,
    DateTime? nowOverride,
  }) async {
    final homeId = _requireHomeId(subscriptionBeforeMark.homeId);
    final actorId = _resolveActorId();
    final undoNow = _monotonicTimestampAfter(
      floorUtc ?? previousPayment?.markedAt,
      nowOverride: nowOverride,
      subscriptionId: subscriptionBeforeMark.id,
    );

    if (subscriptionBeforeMark.isPrivate) {
      await _db.transaction(() async {
        await _db
            .into(_db.localSubscriptions)
            .insertOnConflictUpdate(subscriptionBeforeMark);
        if (previousPayment != null) {
          await _upsertPrivatePaymentRow(previousPayment);
        } else {
          await (_db.delete(_db.localCommitmentPayments)
                ..where(
                  (t) =>
                      t.subscriptionId.equals(subscriptionBeforeMark.id) &
                      t.dueOn.equals(dueOn),
                ))
              .go();
        }
      });
      return;
    }

    final subPayload = encodeSubscriptionPayload(
      sub: subscriptionBeforeMark,
      updatedAtUtc: undoNow,
      updatedBy: actorId,
    );
    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: CommitmentEventTypes.subscriptionUpdated,
      payload: subPayload,
      timestampUtc: undoNow,
      actorId: actorId,
      verifyApplied: () async {
        final s = await _db.getSubscriptionById(subscriptionBeforeMark.id);
        return s != null &&
            s.nextBillingDate == subscriptionBeforeMark.nextBillingDate &&
            s.paidInstallments == subscriptionBeforeMark.paidInstallments &&
            s.isActive == subscriptionBeforeMark.isActive;
      },
    );

    if (previousPayment != null) {
      final restoreState =
          CommitmentPaymentState.tryFromWire(previousPayment.state) ??
              CommitmentPaymentState.missed;
      final restoreSource =
          CommitmentPaymentSource.tryFromWire(previousPayment.source) ??
              CommitmentPaymentSource.exact;
      final payPayload = encodePaymentPayload(
        id: previousPayment.id,
        homeId: homeId,
        subscriptionId: subscriptionBeforeMark.id,
        dueOn: dueOn,
        state: restoreState,
        paidOn: previousPayment.paidOn,
        amount: previousPayment.amount,
        source: restoreSource,
        markedBy: previousPayment.markedBy ?? actorId,
        markedAtUtc: undoNow,
      );
      await _emitAndEnsureApplied(
        homeId: homeId,
        eventType: CommitmentEventTypes.paymentUpdated,
        payload: payPayload,
        timestampUtc: undoNow,
        actorId: actorId,
        verifyApplied: () async =>
            (await _db.getCommitmentPaymentByDueOn(
              subscriptionBeforeMark.id,
              dueOn,
            ))
                ?.state ==
            restoreState.wireValue,
      );
    } else {
      final delPayload = <String, dynamic>{
        'home_id': homeId,
        'subscription_id': subscriptionBeforeMark.id,
        'due_on': dueOn,
        'deleted_at': undoNow.toIso8601String(),
        'updated_by': actorId,
      };
      await _emitAndEnsureApplied(
        homeId: homeId,
        eventType: CommitmentEventTypes.paymentDeleted,
        payload: delPayload,
        timestampUtc: undoNow,
        actorId: actorId,
        verifyApplied: () async =>
            (await _db.getCommitmentPaymentByDueOn(
              subscriptionBeforeMark.id,
              dueOn,
            )) ==
            null,
      );
    }
  }

  /// Marks a commitment month as `'skipped'` (`V3.4a` item 4).
  ///
  /// Writes a `'skipped'` row in [LocalCommitmentPayments] and advances
  /// `nextBillingDate` when skipping the current billing cycle without bumping
  /// `paidInstallments`. Calling `.undo()` reverses both.
  Future<CommitmentMutationResult> skipCommitmentMonth({
    required String id,
    String? month,
    String? dueOn,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getSubscriptionById(id);
    if (existing == null) {
      throw StateError('Commitment $id not found.');
    }
    final homeId = _requireHomeId(existing.homeId);
    final actorId = _resolveActorId();
    final nowLocal = nowOverride ?? clock.now();
    final nowUtc = nowLocal.toUtc();

    final currentNextKey =
        formatCommitmentDateKey(existing.nextBillingDate.toLocal());
    final String resolvedDueOn;
    if (dueOn != null) {
      if (!isValidCommitmentDateKey(dueOn)) {
        throw ArgumentError.value(
          dueOn,
          'dueOn',
          'Expected valid dueOn date in YYYY-MM-DD format.',
        );
      }
      resolvedDueOn = dueOn;
    } else if (month != null) {
      resolvedDueOn = resolveSubscriptionDueDateKeyForMonth(
            subscription: existing,
            month: month,
          ) ??
          resolveCommitmentDueDateKey(
            month: month,
            dueDay:
                (existing.dueDay ?? existing.nextBillingDate.toLocal().day)
                    .clamp(1, 31),
          );
    } else {
      resolvedDueOn = currentNextKey;
    }

    final previousPayment = await _db.getCommitmentPaymentByDueOn(
      existing.id,
      resolvedDueOn,
    );
    final paymentId = previousPayment?.id ?? generateCoveUuid();
    final markedAt = _monotonicTimestampAfter(
      previousPayment?.markedAt,
      nowOverride: nowUtc,
    );

    final shouldAdvanceNext = resolvedDueOn == currentNextKey;
    final nextSub = shouldAdvanceNext
        ? existing.copyWith(
            nextBillingDate: advanceNextBillingDate(
              currentNextBillingDate: existing.nextBillingDate,
              billingCycle: existing.billingCycle,
              dueDay: existing.dueDay,
            ),
          )
        : existing;

    final skippedRow = LocalCommitmentPayment(
      id: paymentId,
      subscriptionId: existing.id,
      dueOn: resolvedDueOn,
      state: CommitmentPaymentState.skipped.wireValue,
      paidOn: null,
      amount: null,
      source: CommitmentPaymentSource.exact.wireValue,
      markedBy: actorId,
      markedAt: markedAt,
    );

    if (existing.isPrivate) {
      await _db.transaction(() async {
        if (shouldAdvanceNext) {
          await _db.into(_db.localSubscriptions).insertOnConflictUpdate(nextSub);
        }
        await _upsertPrivatePaymentRow(skippedRow);
      });
    } else {
      if (shouldAdvanceNext) {
        await _emitAndEnsureApplied(
          homeId: homeId,
          eventType: CommitmentEventTypes.subscriptionUpdated,
          payload: encodeSubscriptionPayload(
            sub: nextSub,
            updatedAtUtc: markedAt,
            updatedBy: actorId,
          ),
          timestampUtc: markedAt,
          actorId: actorId,
          verifyApplied: () async =>
              (await _db.getSubscriptionById(existing.id))?.nextBillingDate ==
              nextSub.nextBillingDate,
        );
      }
      await _emitAndEnsureApplied(
        homeId: homeId,
        eventType: CommitmentEventTypes.paymentUpdated,
        payload: encodePaymentPayload(
          id: paymentId,
          homeId: homeId,
          subscriptionId: existing.id,
          dueOn: resolvedDueOn,
          state: CommitmentPaymentState.skipped,
          paidOn: null,
          amount: null,
          source: CommitmentPaymentSource.exact,
          markedBy: actorId,
          markedAtUtc: markedAt,
        ),
        timestampUtc: markedAt,
        actorId: actorId,
        verifyApplied: () async =>
            (await _db.getCommitmentPaymentByDueOn(
              existing.id,
              resolvedDueOn,
            ))
                ?.state ==
            CommitmentPaymentState.skipped.wireValue,
      );
    }

    return CommitmentMutationResult(
      subscriptionId: existing.id,
      paymentId: paymentId,
      dueOn: resolvedDueOn,
      onUndo: () => undoMarkCommitmentPaid(
        subscriptionBeforeMark: existing,
        dueOn: resolvedDueOn,
        previousPayment: previousPayment,
        floorUtc: markedAt,
      ),
    );
  }

  /// Takes back a skipped month later, from the `Skipped in <Month>` list
  /// (`V3.16a`), when the toast's own undo is gone.
  ///
  /// Moves `nextBillingDate` back to [dueOn] when it still sits one cycle
  /// after it (nothing was marked since), and removes the skipped row. If
  /// a later month was marked since, the next date stays and the month is
  /// written `'missed'`, so it never reads as paid.
  Future<void> undoSkipCommitmentMonth({
    required String id,
    required String dueOn,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getSubscriptionById(id);
    if (existing == null) {
      throw StateError('Commitment $id not found.');
    }
    final row = await _db.getCommitmentPaymentByDueOn(id, dueOn);
    if (row == null ||
        CommitmentPaymentState.tryFromWire(row.state) !=
            CommitmentPaymentState.skipped) {
      return;
    }
    final dueDate = parseCommitmentDateKey(dueOn);
    final oneOn = advanceNextBillingDate(
      currentNextBillingDate: dueDate,
      billingCycle: existing.billingCycle,
      dueDay: existing.dueDay,
    );
    final nextKey = formatCommitmentDateKey(existing.nextBillingDate.toLocal());
    final nowUtc = (nowOverride ?? clock.now()).toUtc();
    if (nextKey == formatCommitmentDateKey(oneOn)) {
      await undoMarkCommitmentPaid(
        subscriptionBeforeMark: existing.copyWith(nextBillingDate: dueDate),
        dueOn: dueOn,
        floorUtc: row.markedAt,
        nowOverride: nowUtc,
      );
      return;
    }
    await undoMarkCommitmentPaid(
      subscriptionBeforeMark: existing,
      dueOn: dueOn,
      previousPayment: dueOn.compareTo(nextKey) < 0
          ? row.copyWith(state: CommitmentPaymentState.missed.wireValue)
          : null,
      floorUtc: row.markedAt,
      nowOverride: nowUtc,
    );
  }

  /// Closes a loan (`'paid_off'` or `'early'`) or stops an active commitment
  /// (`V3.4a` item 4).
  ///
  /// - `CommitmentClosedHow.paidOff`: sets `isActive = false`, `closedAt`,
  ///   `closedHow = 'paid_off'`, and `paidInstallments = totalInstallments`.
  /// - `CommitmentClosedHow.early`: sets `isActive = false`, `closedAt`, and
  ///   `closedHow = 'early'`, writing **no** payment records for the remaining
  ///   skipped months and keeping paid history read-only (`V3.4j` item 2).
  Future<CommitmentMutationResult> closeCommitment({
    required String id,
    required CommitmentClosedHow how,
    bool? isPrivateOverride,
    int? totalInstallmentsOverride,
    DateTime? closedAtOverride,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getSubscriptionById(id);
    if (existing == null) {
      throw StateError('Commitment $id not found.');
    }
    final actorId = _resolveActorId();
    final nowUtc = _monotonicTimestampAfter(
      existing.closedAt ?? existing.createdAt,
      nowOverride: nowOverride,
      subscriptionId: id,
    );
    final effectiveClosedAt = (closedAtOverride ?? nowUtc).toUtc();

    final isLoan = existing.kind == CommitmentKind.loan.wireValue ||
        existing.endDate != null ||
        (existing.totalInstallments != null && existing.totalInstallments! > 0);
    final effectiveTotal = totalInstallmentsOverride ?? existing.totalInstallments;
    final int? nextPaid = (how == CommitmentClosedHow.paidOff && isLoan)
        ? (effectiveTotal ?? existing.paidInstallments ?? 12)
        : existing.paidInstallments;

    final closedRow = existing.copyWith(
      isActive: false,
      isPrivate: isPrivateOverride ?? existing.isPrivate,
      totalInstallments: Value(effectiveTotal),
      paidInstallments: Value(nextPaid),
      closedAt: Value(effectiveClosedAt),
      closedHow: Value(how.wireValue),
    );

    await _applySubscriptionWrite(
      previous: existing,
      next: closedRow,
      updatedAtUtc: nowUtc,
      actorId: actorId,
    );

    return CommitmentMutationResult(
      subscriptionId: id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc, subscriptionId: id);
        await _applySubscriptionWrite(
          previous: closedRow,
          next: existing,
          updatedAtUtc: undoNow,
          actorId: _resolveActorId(),
        );
      },
    );
  }

  /// Closes one or more loans early in one confirmed batch (`V3.4j` item 2),
  /// delegating each loan write to `V3.4a`'s [closeCommitment] with
  /// [CommitmentClosedHow.early]:
  /// - Sets `isActive = false`, `closedAt`, and `closedHow = 'early'` on each
  ///   loan (so v2 sees the loans as inactive).
  /// - Writes **no** payment records for the skipped future months and leaves
  ///   existing paid history untouched and read-only.
  /// - Returns a [CloseEarlyBatchMutationResult] whose `.undo()` reopens every
  ///   loan in reverse order.
  Future<CloseEarlyBatchMutationResult> closeLoansEarly({
    required List<String> ids,
    DateTime? closedAtOverride,
    DateTime? nowOverride,
  }) async {
    if (ids.isEmpty) {
      return CloseEarlyBatchMutationResult(
        closedSubscriptionIds: const <String>[],
        onUndo: () async {},
      );
    }

    final uniqueIds = <String>[];
    final seen = <String>{};
    for (final id in ids) {
      if (id.isNotEmpty && seen.add(id)) {
        uniqueIds.add(id);
      }
    }

    final mutations = <CommitmentMutationResult>[];
    for (final id in uniqueIds) {
      final mut = await closeCommitment(
        id: id,
        how: CommitmentClosedHow.early,
        closedAtOverride: closedAtOverride,
        nowOverride: nowOverride,
      );
      mutations.add(mut);
    }

    return CloseEarlyBatchMutationResult(
      closedSubscriptionIds: uniqueIds,
      onUndo: () async {
        for (var i = mutations.length - 1; i >= 0; i--) {
          await mutations[i].undo();
        }
      },
    );
  }

  /// Reopens a loan that was closed early on the same day (`V3.4j` item 2:
  /// *"from the closed loan's page 'Reopen' within the same day"*), restoring
  /// `isActive = true`, `closedAt = null`, and `closedHow = null` while keeping
  /// all existing payment records intact. Calling `.undo()` re-closes it.
  Future<CommitmentMutationResult> reopenClosedLoan({
    required String id,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getSubscriptionById(id);
    if (existing == null) {
      throw StateError('Commitment $id not found.');
    }
    final actorId = _resolveActorId();
    final nowUtc = _monotonicTimestampAfter(
      existing.closedAt ?? existing.createdAt,
      nowOverride: nowOverride,
      subscriptionId: id,
    );

    final reopenedRow = existing.copyWith(
      isActive: true,
      closedAt: const Value<DateTime?>(null),
      closedHow: const Value<String?>(null),
    );

    await _applySubscriptionWrite(
      previous: existing,
      next: reopenedRow,
      updatedAtUtc: nowUtc,
      actorId: actorId,
    );

    return CommitmentMutationResult(
      subscriptionId: id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc, subscriptionId: id);
        await _applySubscriptionWrite(
          previous: reopenedRow,
          next: existing,
          updatedAtUtc: undoNow,
          actorId: _resolveActorId(),
        );
      },
    );
  }

  /// Permanently deletes a commitment and its [LocalCommitmentPayments] rows,
  /// recording a deletion tombstone (`V3.4a` items 4 & 5).
  ///
  /// Private commitments (`isPrivate == true`) delete strictly locally and
  /// never emit to the outbox. Calling `.undo()` clears the tombstone and
  /// restores both the commitment and all its payment history.
  Future<CommitmentMutationResult> deleteCommitment({
    required String id,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getSubscriptionById(id);
    final homeId = _requireHomeId(existing?.homeId);
    final actorId = _resolveActorId();
    final deletedAtUtc = _monotonicTimestampAfter(
      existing?.closedAt ?? existing?.createdAt,
      nowOverride: nowOverride,
      subscriptionId: id,
    );

    final snapshotPayments = existing != null
        ? await _db.getCommitmentPayments(id)
        : const <LocalCommitmentPayment>[];
    final isPrivate = existing?.isPrivate ?? false;

    await _db.transaction(() async {
      await _db.recordTombstone(
        id,
        'subscription',
        deletedAt: deletedAtUtc,
      );
      if (isPrivate) {
        await _db.deletePetTagsForRecord('commitment', id);
      }
      await (_db.delete(_db.localCommitmentPayments)
            ..where((t) => t.subscriptionId.equals(id)))
          .go();
      await (_db.delete(_db.localSubscriptions)
            ..where((t) => t.id.equals(id)))
          .go();
    });

    if (!isPrivate) {
      await _emitAndEnsureApplied(
        homeId: homeId,
        eventType: CommitmentEventTypes.subscriptionDeleted,
        payload: <String, dynamic>{
          'id': id,
          'home_id': homeId,
          'deleted_at': deletedAtUtc.toIso8601String(),
          'updated_by': actorId,
        },
        timestampUtc: deletedAtUtc,
        actorId: actorId,
        verifyApplied: () async =>
            (await _db.getSubscriptionById(id)) == null &&
            await _db.isTombstoned(id),
      );
    }

    return CommitmentMutationResult(
      subscriptionId: id,
      onUndo: () async {
        if (existing == null) return;
        final undoNow = _monotonicTimestampAfter(deletedAtUtc);
        final undoActor = _resolveActorId();

        if (existing.isPrivate) {
          await _db.transaction(() async {
            await _db.clearTombstone(existing.id);
            await _db
                .into(_db.localSubscriptions)
                .insertOnConflictUpdate(existing);
            for (final p in snapshotPayments) {
              await _upsertPrivatePaymentRow(p);
            }
          });
          return;
        }

        final restoredPayments = <Map<String, dynamic>>[
          for (final p in snapshotPayments)
            encodePaymentPayload(
              id: p.id,
              homeId: existing.homeId,
              subscriptionId: existing.id,
              dueOn: p.dueOn,
              state: CommitmentPaymentState.tryFromWire(p.state) ??
                  CommitmentPaymentState.paid,
              paidOn: p.paidOn,
              amount: p.amount,
              source: CommitmentPaymentSource.tryFromWire(p.source) ??
                  CommitmentPaymentSource.exact,
              markedBy: p.markedBy,
              markedAtUtc: undoNow,
            ),
        ];

        final restorePayload = encodeSubscriptionPayload(
          sub: existing,
          updatedAtUtc: undoNow,
          updatedBy: undoActor,
          upsertedPayments: restoredPayments,
          restoredAfterDelete: true,
        );
        await _emitAndEnsureApplied(
          homeId: existing.homeId,
          eventType: CommitmentEventTypes.subscriptionAdded,
          payload: restorePayload,
          timestampUtc: undoNow,
          actorId: undoActor,
          verifyApplied: () async =>
              (await _db.getSubscriptionById(existing.id)) != null,
        );
      },
    );
  }

  /// Records `"Keep it"` on a `"Still using?"` subscription check card (`V3.4b`
  /// item 3 & `V3.4g` item 4), bumping `lastCheckedAt` to [nowOverride] (or
  /// `clock.now()`) so the check rests for another three months, with full Undo.
  Future<CommitmentMutationResult> keepSubscriptionChecked({
    required String id,
    DateTime? nowOverride,
  }) {
    final checkedAt = (nowOverride ?? clock.now()).toUtc();
    return editCommitment(
      id: id,
      lastCheckedAt: checkedAt,
      nowOverride: checkedAt,
    );
  }

  /// Auto-marking pass (`V3.4b` item 8 & `V3.4i` item 3): writes backdated
  /// `'paid'` records (`paidOn = dueOn`, `source = 'auto'`) for every active
  /// `'auto'` bill, subscription, and auto-debit loan whose scheduled due date
  /// has arrived or passed (`dueOn <= today`) and has no record yet.
  ///
  /// - **Idempotent**: calling again on the same day writes nothing and returns
  ///   [AutoMarkResult.empty].
  /// - **Multi-day / multi-month catch-up**: if the phone was not opened for
  ///   days or weeks, every elapsed unrecorded `'auto'` cycle up through `today`
  ///   is backdated to its real `dueOn` in chronological order, advancing
  ///   `nextBillingDate` and `paidInstallments` cleanly to the next future cycle.
  /// - **Undoable**: calling `.undo()` on the returned [AutoMarkResult] reverses
  ///   all written payment rows, `nextBillingDate` advances, and `paidInstallments`
  ///   increments in reverse order.
  Future<AutoMarkResult> markDueAutoPayments(
    DateTime now, {
    String? homeIdOverride,
    Duration? timeZoneOffset,
    Set<String> pendingDeleteIds = const <String>{},
  }) async {
    final homeId = homeIdOverride ?? _activeHomeId;
    if (homeId == null || homeId.isEmpty) {
      return AutoMarkResult.empty();
    }

    List<LocalSubscription> subscriptions;
    List<LocalCommitmentPayment> payments;
    String? homeCreatorId;
    try {
      final userId = _currentUser?.id;
      subscriptions = await _db.getSubscriptions(
        homeId,
        currentUserId: userId,
      );
      payments = await _db.getCommitmentPaymentsForHome(
        homeId,
        currentUserId: userId,
      );
      final homeRow = await (_db.select(_db.localHomes)
            ..where((t) => t.id.equals(homeId)))
          .getSingleOrNull();
      homeCreatorId = homeRow?.createdBy;
    } on UnimplementedError {
      // Lightweight `Fake` databases in isolated widget tests do not implement
      // SQLite queries; treat as a no-op.
      return AutoMarkResult.empty();
    }

    final filteredSubs = pendingDeleteIds.isEmpty
        ? subscriptions
        : subscriptions
            .where((s) => !pendingDeleteIds.contains(s.id))
            .toList(growable: false);
    if (filteredSubs.isEmpty) {
      return AutoMarkResult.empty();
    }

    final snapshot = evaluateCommitmentsDueAndMissed(
      subscriptions: filteredSubs,
      payments: payments,
      now: now,
      timeZoneOffset: timeZoneOffset,
      homeCreatorId: homeCreatorId,
    );
    if (snapshot.autoDueItems.isEmpty) {
      return AutoMarkResult.empty();
    }

    final markedItems = <AutoMarkedPaymentItem>[];
    final mutations = <CommitmentMutationResult>[];

    final undoneKeys = ref.read(v3UndoneAutoPaymentKeysProvider);
    for (final dueItem in snapshot.autoDueItems) {
      if (undoneKeys
          .contains('${dueItem.subscription.id}_${dueItem.dueOn}')) {
        continue;
      }
      final liveSub = await _db.getSubscriptionById(dueItem.subscription.id);
      if (liveSub == null ||
          !liveSub.isActive ||
          liveSub.closedAt != null ||
          CommitmentClosedHow.tryFromWire(liveSub.closedHow) != null) {
        continue;
      }
      final existingPayment = await _db.getCommitmentPaymentByDueOn(
        liveSub.id,
        dueItem.dueOn,
      );
      if (existingPayment != null) {
        // Already recorded (idempotent guard).
        continue;
      }

      final mutation = await markCommitmentPaid(
        id: liveSub.id,
        dueOn: dueItem.dueOn,
        paidOn: dueItem.dueOn,
        amount: dueItem.amount,
        source: CommitmentPaymentSource.auto,
        nowOverride: now,
      );
      final afterSub = await _db.getSubscriptionById(liveSub.id);
      final didFinish = afterSub != null &&
          afterSub.closedHow == CommitmentClosedHow.paidOff.wireValue;

      mutations.add(mutation);
      markedItems.add(
        AutoMarkedPaymentItem(
          subscriptionId: liveSub.id,
          name: liveSub.name,
          kind: dueItem.kind,
          dueOn: dueItem.dueOn,
          paidOn: dueItem.dueOn,
          amount: dueItem.amount,
          paymentId: mutation.paymentId,
          didFinishLoan: didFinish,
        ),
      );
    }

    if (markedItems.isEmpty) {
      return AutoMarkResult.empty();
    }

    return AutoMarkResult(
      markedItems: markedItems,
      onUndo: () async {
        for (var i = mutations.length - 1; i >= 0; i--) {
          await mutations[i].undo();
        }
      },
    );
  }
}
