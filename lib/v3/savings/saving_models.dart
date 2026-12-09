import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;

import '../../core/utils/cove_currency_formatter.dart';
import '../../features/subscriptions/subscription_controller.dart';
import '../../sync/db/app_database.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../money/money_sources.dart';

// =============================================================================
// 1. BUILT-IN KINDS, ENUMS & VALIDATORS (`V3.6a` items 1 & 2)
// =============================================================================

/// Sentinel `kindKey` used only when a legacy savings commitment (`LocalSubscriptions`
/// with `isSavingsCommitment == true` and no `LocalSavingPlans` row yet) records
/// a SIP instalment before the user has opened and chosen a kind (`V3.6a` item 1).
const String kUnsetSavingKindKey = 'unset';

/// Subtitle shown for a legacy savings commitment before a `LocalSavingPlans`
/// row is written (`V3.6a` item 1).
const String kUnsetSipKindLabel = 'SIP, kind not set';

/// The nine fixed built-in saving kinds (`V3.6a` item 1) in canonical picker order.
enum BuiltInSavingKind {
  mutualFunds(
    key: 'mutual_funds',
    defaultName: 'Mutual funds',
    isRateBased: false,
    defaultRatePct: null,
    rampIndex: 1,
  ),
  indianStocks(
    key: 'indian_stocks',
    defaultName: 'Indian stocks',
    isRateBased: false,
    defaultRatePct: null,
    rampIndex: 2,
  ),
  internationalStocks(
    key: 'international_stocks',
    defaultName: 'International stocks',
    isRateBased: false,
    defaultRatePct: null,
    rampIndex: 6,
  ),
  gold(
    key: 'gold',
    defaultName: 'Gold',
    isRateBased: false,
    defaultRatePct: null,
    rampIndex: 7,
  ),
  silver(
    key: 'silver',
    defaultName: 'Silver',
    isRateBased: false,
    defaultRatePct: null,
    rampIndex: 8,
  ),
  crypto(
    key: 'crypto',
    defaultName: 'Crypto',
    isRateBased: false,
    defaultRatePct: null,
    rampIndex: 9,
  ),
  fixedDeposit(
    key: 'fixed_deposit',
    defaultName: 'Fixed deposit',
    isRateBased: true,
    defaultRatePct: 7.0,
    rampIndex: 4,
  ),
  ppf(
    key: 'ppf',
    defaultName: 'PPF',
    isRateBased: true,
    defaultRatePct: 7.1,
    rampIndex: 3,
  ),
  nps(
    key: 'nps',
    defaultName: 'NPS',
    isRateBased: false,
    defaultRatePct: null,
    rampIndex: 5,
  );

  final String key;
  final String defaultName;
  final bool isRateBased;
  final double? defaultRatePct;
  final int rampIndex;

  const BuiltInSavingKind({
    required this.key,
    required this.defaultName,
    required this.isRateBased,
    required this.defaultRatePct,
    required this.rampIndex,
  });

  static BuiltInSavingKind? tryFromKey(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim();
    for (final k in BuiltInSavingKind.values) {
      if (k.key == clean) return k;
    }
    return null;
  }

  static bool isBuiltInKey(String? raw) => tryFromKey(raw) != null;
}

/// Deterministic `LocalSavingKinds.id` when storing a household rate override
/// for one of the nine built-in kinds.
String builtInSavingKindRowId(String homeId, String kindKey) =>
    'saving_kind:$homeId:$kindKey';

/// Who puts money into a goal, SIP, or saving entry (`'both' | 'you' | 'ancy'`).
enum SavingPutInBy {
  both('both'),
  you('you'),
  ancy('ancy');

  final String wireValue;
  const SavingPutInBy(this.wireValue);

  static SavingPutInBy? tryFromWire(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim();
    for (final v in SavingPutInBy.values) {
      if (v.wireValue == clean) return v;
    }
    return null;
  }

  static SavingPutInBy fromWire(
    String? raw, {
    SavingPutInBy fallback = SavingPutInBy.both,
  }) =>
      tryFromWire(raw) ?? fallback;
}

/// Savings' stored words (`whoPutsIn`, `putInBy`) are the household's: `you`
/// is the home creator, `ancy` the other person. This turns one into what the
/// phone of a viewer with [viewerRole] says (`you` = the viewer), and back
/// (`V3.15a`).
SavingPutInBy savingPutInByForViewerRole(
  SavingPutInBy who,
  CommitmentWhoPays viewerRole,
) {
  if (viewerRole != CommitmentWhoPays.ancy) return who;
  return switch (who) {
    SavingPutInBy.you => SavingPutInBy.ancy,
    SavingPutInBy.ancy => SavingPutInBy.you,
    SavingPutInBy.both => SavingPutInBy.both,
  };
}

/// How a SIP instalment goes in (`'auto' | 'by_you'`, `LocalSavingPlans.howItGoesIn`).
enum SavingHowItGoesIn {
  auto('auto'),
  byYou('by_you');

  final String wireValue;
  const SavingHowItGoesIn(this.wireValue);

  static SavingHowItGoesIn? tryFromWire(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim();
    for (final v in SavingHowItGoesIn.values) {
      if (v.wireValue == clean) return v;
    }
    return null;
  }

  static SavingHowItGoesIn fromWire(
    String? raw, {
    SavingHowItGoesIn fallback = SavingHowItGoesIn.auto,
  }) =>
      tryFromWire(raw) ?? fallback;

  CommitmentMarkedHow get toCommitmentMarkedHow => this == SavingHowItGoesIn.auto
      ? CommitmentMarkedHow.auto
      : CommitmentMarkedHow.manual;
}

/// Provenance of a row in `LocalSavingEntries.source` (`V3.6a` item 1).
enum SavingEntrySource {
  sip('sip'),
  oneTime('one_time'),
  bringIn('bring_in'),
  used('used');

  final String wireValue;
  const SavingEntrySource(this.wireValue);

  static SavingEntrySource? tryFromWire(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim();
    for (final v in SavingEntrySource.values) {
      if (v.wireValue == clean) return v;
    }
    return null;
  }
}

// =============================================================================
// 2. PAISE-SAFE MONEY, FOLIO LAST-4 & DATE VALIDATION (`V3.6a` items 1 & 2)
// =============================================================================

final RegExp _exactFourDigitsFolioPattern = RegExp(r'^\d{4}$');
final RegExp _savingMonthPattern = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$');
final RegExp _savingDatePattern =
    RegExp(r'^(\d{4})-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$');

/// Converts a currency [amount] to signed integer paise using deterministic
/// round-half-up arithmetic.
int savingAmountInPaise(num amount) {
  final val = amount.toDouble();
  if (!val.isFinite || val == 0.0) return 0;
  final mag = (val.abs() * 100.0 + 0.5 + 1e-11).floor();
  return val < 0 ? -mag : mag;
}

/// Converts signed integer [paise] back to a clean rupee `double`.
double paiseToSavingRupees(int paise) => paise / 100.0;

/// The trigger rule (`V3.6h` item 4): a write crosses the line when put in
/// was below the amount before it and is at or above the amount after it.
/// A goal that already has its shown-on record ([alreadyShown], the synced
/// `reachedOn`) or is closed never crosses again.
bool savingGoalCrossesLine({
  required int targetPaise,
  required int beforePaise,
  required int afterPaise,
  bool alreadyShown = false,
  bool isClosed = false,
}) =>
    !alreadyShown &&
    !isClosed &&
    targetPaise > 0 &&
    beforePaise < targetPaise &&
    afterPaise >= targetPaise;

/// Strictly validates that [amount] is finite and strictly above zero (`>= 1`
/// paisa), returning the rounded paise-clean rupee `double` (`V3.6a` item 2:
/// *"Money is paise-safe like the rest of the app. Reject every amount that is
/// not above zero."*).
double requirePositiveSavingAmount(
  num? amount, {
  String fieldName = 'amount',
}) {
  if (amount == null || !amount.toDouble().isFinite) {
    throw ArgumentError.value(
      amount,
      fieldName,
      'Saving $fieldName must be a finite number above zero.',
    );
  }
  final paise = savingAmountInPaise(amount);
  if (paise <= 0) {
    throw ArgumentError.value(
      amount,
      fieldName,
      'Saving $fieldName must be strictly above zero.',
    );
  }
  return paiseToSavingRupees(paise);
}

/// Validates an optional positive rate percentage (`> 0` and `<= 100`).
double? sanitizeSavingRatePct(num? raw, {String fieldName = 'ratePct'}) {
  if (raw == null) return null;
  final val = raw.toDouble();
  if (!val.isFinite || val <= 0.0 || val > 100.0) {
    throw ArgumentError.value(
      raw,
      fieldName,
      'Saving $fieldName must be above 0 and at most 100.',
    );
  }
  return (val * 10000.0).round() / 10000.0;
}

/// Returns `true` when [raw] is strictly four ASCII digits (`0000`..`9999`),
/// matching `isValidAccountLast4` (`Rule 7` & `V3.6a` item 1).
bool isValidSavingFolioLast4(String? raw) {
  if (raw == null) return false;
  return _exactFourDigitsFolioPattern.hasMatch(raw.trim());
}

/// Sanitizes an optional folio string: returns `null` when [raw] is `null` or
/// blank, and requires strictly four ASCII digits (`0000`..`9999`) otherwise.
/// Rejects shorter, longer, masked, or non-numeric strings so full folio
/// numbers are never accepted, stored, or synced (`V3.6a` items 1 & 6).
String? sanitizeSavingFolioLast4(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (!_exactFourDigitsFolioPattern.hasMatch(trimmed)) {
    throw ArgumentError.value(
      '<redacted>',
      'folio',
      'Folio number must be strictly the last four digits (0-9). Cove never stores full folio or account numbers.',
    );
  }
  return trimmed;
}

/// Returns `true` when [month] is a canonical `'YYYY-MM'` month key.
bool isValidSavingMonthKey(String? month) =>
    month != null && _savingMonthPattern.hasMatch(month);

/// Validates and returns a canonical `'YYYY-MM'` [month] key.
String validateSavingMonthKey(String month, {String fieldName = 'month'}) {
  final clean = month.trim();
  if (!isValidSavingMonthKey(clean)) {
    throw ArgumentError.value(
      month,
      fieldName,
      'Expected canonical YYYY-MM month key.',
    );
  }
  return clean;
}

/// Returns `true` when [date] is a valid real calendar date in `'YYYY-MM-DD'`.
bool isValidSavingDateKey(String? date) {
  if (date == null) return false;
  final match = _savingDatePattern.hasMatch(date);
  if (!match) return false;
  return isValidCommitmentDateKey(date);
}

/// Validates and returns a canonical `'YYYY-MM-DD'` calendar [date] key.
String validateSavingDateKey(String date, {String fieldName = 'date'}) {
  final clean = date.trim();
  if (!isValidSavingDateKey(clean)) {
    throw ArgumentError.value(
      date,
      fieldName,
      'Expected valid calendar date in YYYY-MM-DD format.',
    );
  }
  return clean;
}

/// Formats [date] as `'YYYY-MM-DD'`.
String formatSavingDateKey(DateTime date) => formatCommitmentDateKey(date);

/// Formats [date] as `'YYYY-MM'`.
String formatSavingMonthKey(DateTime date) => formatCommitmentMonthKey(date);

// =============================================================================
// 3. RESOLVED KINDS & LEGACY-SIP READING RULE (`V3.6a` items 1 & 5)
// =============================================================================

/// Resolved saving kind combining the nine fixed built-in kinds with any
/// household `LocalSavingKinds` rate overrides and custom `"+ New"` kinds.
@immutable
class ResolvedSavingKind {
  final String key;
  final String name;
  final bool isBuiltIn;
  final bool isRateBased;
  final double? ratePct;
  final int rampIndex;
  final DateTime? archivedAt;
  final LocalSavingKind? row;

  const ResolvedSavingKind({
    required this.key,
    required this.name,
    required this.isBuiltIn,
    required this.isRateBased,
    required this.ratePct,
    required this.rampIndex,
    this.archivedAt,
    this.row,
  });

  bool get isArchived => archivedAt != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ResolvedSavingKind &&
          key == other.key &&
          name == other.name &&
          isBuiltIn == other.isBuiltIn &&
          isRateBased == other.isRateBased &&
          ratePct == other.ratePct &&
          rampIndex == other.rampIndex &&
          archivedAt == other.archivedAt;

  @override
  int get hashCode => Object.hash(
        key,
        name,
        isBuiltIn,
        isRateBased,
        ratePct,
        rampIndex,
        archivedAt,
      );
}

/// Resolves all active saving kinds for a home (`V3.6a` items 1 & 5):
/// 1. The nine built-in kinds in canonical picker order, merging any household
///    `ratePct` override stored in [rows].
/// 2. Any non-archived custom kinds (`!BuiltInSavingKind.isBuiltInKey(row.key)`)
///    in creation order (`includeArchived: true` retains archived custom kinds).
List<ResolvedSavingKind> resolveSavingKinds(
  Iterable<LocalSavingKind> rows, {
  bool includeArchived = false,
}) {
  final byKey = <String, LocalSavingKind>{
    for (final r in rows) r.key: r,
  };

  final result = <ResolvedSavingKind>[];
  for (final builtIn in BuiltInSavingKind.values) {
    final overrideRow = byKey[builtIn.key];
    final effectiveRate = overrideRow?.ratePct ?? builtIn.defaultRatePct;
    result.add(
      ResolvedSavingKind(
        key: builtIn.key,
        name: (overrideRow != null && overrideRow.name.trim().isNotEmpty)
            ? overrideRow.name.trim()
            : builtIn.defaultName,
        isBuiltIn: true,
        isRateBased: builtIn.isRateBased || effectiveRate != null,
        ratePct: effectiveRate,
        rampIndex: builtIn.rampIndex,
        archivedAt: null,
        row: overrideRow,
      ),
    );
  }

  var customIndex = 0;
  for (final row in rows) {
    if (BuiltInSavingKind.isBuiltInKey(row.key)) continue;
    if (!includeArchived && row.archivedAt != null) continue;
    final ramp = ((customIndex % 9) + 1);
    customIndex += 1;
    result.add(
      ResolvedSavingKind(
        key: row.key,
        name: row.name,
        isBuiltIn: false,
        isRateBased: row.ratePct != null && row.ratePct! > 0,
        ratePct: row.ratePct,
        rampIndex: ramp,
        archivedAt: row.archivedAt,
        row: row,
      ),
    );
  }

  return List<ResolvedSavingKind>.unmodifiable(result);
}

/// Resolves a single saving kind for [kindKey] (supporting built-ins, custom
/// kinds,archived custom kinds, and [kUnsetSavingKindKey]).
ResolvedSavingKind resolveSavingKindForKey(
  String? kindKey,
  Iterable<LocalSavingKind> rows,
) {
  final clean = (kindKey ?? '').trim();
  if (clean.isEmpty || clean == kUnsetSavingKindKey) {
    return const ResolvedSavingKind(
      key: kUnsetSavingKindKey,
      name: kUnsetSipKindLabel,
      isBuiltIn: false,
      isRateBased: false,
      ratePct: null,
      rampIndex: 1,
    );
  }
  final all = resolveSavingKinds(rows, includeArchived: true);
  for (final k in all) {
    if (k.key == clean) return k;
  }
  return ResolvedSavingKind(
    key: clean,
    name: clean,
    isBuiltIn: false,
    isRateBased: false,
    ratePct: null,
    rampIndex: 1,
  );
}

/// Pure read model for a SIP commitment (`LocalSubscriptions` row where
/// `isSavingsCommitment` is `true` + optional `LocalSavingPlans` detail row).
///
/// Implements the `V3.6a` item 1 reading rule:
/// - Pre-existing savings commitments (`sav_1`, `sav_2`, `sav_3` in the
///   fixture) have **no** `LocalSavingPlans` row until the person opens and
///   edits them.
/// - Until then, [hasPlan] is `false`, [isKindUnset] is `true`, [kindKey] is
///   `null`, [kindDisplayLabel] is `"SIP, kind not set"`, and the SIP still
///   counts in `"Saved from pay"` and `"Coming up"`.
@immutable
class ResolvedSavingSip {
  final LocalSubscription subscription;
  final LocalSavingPlan? plan;
  final String? kindKey;
  final String kindDisplayLabel;
  final String heldWith;
  final String? goalRef;
  final SavingHowItGoesIn howItGoesIn;
  final String startsOn;
  final String fundName;
  final String? folio;
  final SavingPutInBy whoPutsIn;
  final int dueDay;
  final String? accountRef;

  const ResolvedSavingSip({
    required this.subscription,
    required this.plan,
    required this.kindKey,
    required this.kindDisplayLabel,
    required this.heldWith,
    required this.goalRef,
    required this.howItGoesIn,
    required this.startsOn,
    required this.fundName,
    required this.folio,
    required this.whoPutsIn,
    required this.dueDay,
    required this.accountRef,
  });

  String get subscriptionId => subscription.id;
  String get name =>
      fundName.trim().isNotEmpty ? fundName.trim() : subscription.name;
  double get amount => subscription.amount;
  int get amountPaise => savingAmountInPaise(subscription.amount);
  bool get hasPlan => plan != null;
  bool get isKindUnset => plan == null;
  bool get isActive => subscription.isActive && subscription.closedAt == null;
  bool get isStopped => !subscription.isActive || subscription.closedAt != null;
  bool get isPrivate => subscription.isPrivate;
  bool get isAutoDebit => howItGoesIn == SavingHowItGoesIn.auto;

  /// Returns `true` when this SIP is scheduled to run in `'YYYY-MM'` [month]
  /// (has started on or before its due date in [month] and was not stopped
  /// before [month]).
  bool isScheduledInMonth(String month) {
    final dueOn = resolveCommitmentDueDateKey(month: month, dueDay: dueDay);
    if (startsOn.compareTo(dueOn) > 0) {
      return false;
    }
    if (!subscription.isActive && subscription.closedAt == null) {
      return false;
    }
    if (subscription.closedAt != null) {
      final closedLocal = subscription.closedAt!.toLocal();
      final closedDateKey = formatCommitmentDateKey(closedLocal);
      if (closedDateKey.compareTo(dueOn) < 0) {
        return false;
      }
    }
    final months = parseCommitmentCycleMonths(subscription.billingCycle);
    if (months == 12) {
      final parsed = parseCommitmentMonthKey(month);
      return subscription.nextBillingDate.toLocal().month == parsed.month;
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ResolvedSavingSip &&
          subscription == other.subscription &&
          plan == other.plan &&
          kindKey == other.kindKey &&
          kindDisplayLabel == other.kindDisplayLabel &&
          heldWith == other.heldWith &&
          goalRef == other.goalRef &&
          howItGoesIn == other.howItGoesIn &&
          startsOn == other.startsOn &&
          fundName == other.fundName &&
          folio == other.folio &&
          whoPutsIn == other.whoPutsIn &&
          dueDay == other.dueDay &&
          accountRef == other.accountRef;

  @override
  int get hashCode => Object.hash(
        subscription,
        plan,
        kindKey,
        kindDisplayLabel,
        heldWith,
        goalRef,
        howItGoesIn,
        startsOn,
        fundName,
        folio,
        whoPutsIn,
        dueDay,
        accountRef,
      );
}

/// Returns `true` when [subscription] is a savings / SIP commitment (kept out
/// of Bills, Subscriptions, and Loans).
bool isSavingSipSubscription(
  LocalSubscription subscription, {
  String? homeCreatorId,
}) {
  if (resolveEffectiveCommitmentKind(
        subscription,
        homeCreatorId: homeCreatorId,
      ) !=
      null) {
    return false;
  }
  return isSavingsCommitment(subscription);
}

/// Pure reading rule (`V3.6a` item 1): resolves a [LocalSubscription] savings
/// commitment and its optional [LocalSavingPlan] into a [ResolvedSavingSip], or
/// returns `null` if [subscription] is a bill, subscription, or loan.
ResolvedSavingSip? resolveSavingSip({
  required LocalSubscription subscription,
  required LocalSavingPlan? plan,
  Iterable<LocalSavingKind> kindRows = const <LocalSavingKind>[],
  String? homeCreatorId,
}) {
  if (plan == null &&
      !isSavingSipSubscription(subscription, homeCreatorId: homeCreatorId)) {
    return null;
  }
  // Even if a plan exists, never treat an explicit bill/subscription/loan as a SIP.
  if (CommitmentKind.tryFromWire(subscription.kind) != null) {
    return null;
  }

  final rawDueDay =
      subscription.dueDay ?? subscription.nextBillingDate.toLocal().day;
  final clampedDueDay = rawDueDay.clamp(1, 31);

  if (plan == null) {
    final legacyWho = resolveEffectiveWhoPays(
      subscription,
      homeCreatorId: homeCreatorId,
    );
    final mappedWho = switch (legacyWho) {
      CommitmentWhoPays.you => SavingPutInBy.you,
      CommitmentWhoPays.ancy => SavingPutInBy.ancy,
      CommitmentWhoPays.both => SavingPutInBy.both,
    };
    final legacyHow = subscription.markedHow == CommitmentMarkedHow.auto.wireValue
        ? SavingHowItGoesIn.auto
        : SavingHowItGoesIn.byYou;
    final createdLocal = subscription.createdAt.toLocal();
    return ResolvedSavingSip(
      subscription: subscription,
      plan: null,
      kindKey: null,
      kindDisplayLabel: kUnsetSipKindLabel,
      heldWith: (subscription.lender ?? subscription.financedThrough ?? '').trim(),
      goalRef: null,
      howItGoesIn: legacyHow,
      startsOn: formatCommitmentDateKey(createdLocal),
      fundName: '',
      folio: null,
      whoPutsIn: mappedWho,
      dueDay: clampedDueDay,
      accountRef: subscription.accountRef,
    );
  }

  final resolvedKind = resolveSavingKindForKey(plan.kindKey, kindRows);
  return ResolvedSavingSip(
    subscription: subscription,
    plan: plan,
    kindKey: plan.kindKey,
    kindDisplayLabel: resolvedKind.name,
    heldWith: plan.heldWith,
    goalRef: plan.goalRef,
    howItGoesIn: SavingHowItGoesIn.fromWire(plan.howItGoesIn),
    startsOn: plan.startsOn,
    fundName: plan.fundName,
    folio: plan.folio,
    whoPutsIn: SavingPutInBy.fromWire(plan.whoPutsIn),
    dueDay: clampedDueDay,
    accountRef: subscription.accountRef,
  );
}

/// Resolves all SIPs in [subscriptions] (both configured SIPs with a
/// `LocalSavingPlans` row and legacy savings commitments without one).
List<ResolvedSavingSip> resolveAllSavingSips({
  required Iterable<LocalSubscription> subscriptions,
  required Iterable<LocalSavingPlan> plans,
  Iterable<LocalSavingKind> kindRows = const <LocalSavingKind>[],
  String? homeCreatorId,
}) {
  final planBySubId = <String, LocalSavingPlan>{
    for (final p in plans) p.subscriptionId: p,
  };
  final result = <ResolvedSavingSip>[];
  for (final sub in subscriptions) {
    final resolved = resolveSavingSip(
      subscription: sub,
      plan: planBySubId[sub.id],
      kindRows: kindRows,
      homeCreatorId: homeCreatorId,
    );
    if (resolved != null) {
      result.add(resolved);
    }
  }
  return List<ResolvedSavingSip>.unmodifiable(result);
}

// =============================================================================
// 4. COMING UP, SAVED FROM PAY, HOLDINGS, GOALS & WHO PUT IN (`V3.6a` item 5)
// =============================================================================

/// Upcoming or due SIP item surfaced in `"Coming up"` (`V3.6a` items 1 & 5).
@immutable
class SavingUpcomingSipItem {
  final ResolvedSavingSip sip;
  final String dueOn; // 'YYYY-MM-DD'
  final int amountPaise;
  final String? goalName;
  final String subtitleKindLabel;
  final bool isPutIn;
  final bool isSkipped;
  final bool isMissed;

  const SavingUpcomingSipItem({
    required this.sip,
    required this.dueOn,
    required this.amountPaise,
    required this.goalName,
    required this.subtitleKindLabel,
    required this.isPutIn,
    required this.isSkipped,
    required this.isMissed,
  });

  double get amount => paiseToSavingRupees(amountPaise);
  bool get isKindUnset => sip.isKindUnset;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SavingUpcomingSipItem &&
          sip == other.sip &&
          dueOn == other.dueOn &&
          amountPaise == other.amountPaise &&
          goalName == other.goalName &&
          subtitleKindLabel == other.subtitleKindLabel &&
          isPutIn == other.isPutIn &&
          isSkipped == other.isSkipped &&
          isMissed == other.isMissed;

  @override
  int get hashCode => Object.hash(
        sip,
        dueOn,
        amountPaise,
        goalName,
        subtitleKindLabel,
        isPutIn,
        isSkipped,
        isMissed,
      );
}

/// Computes the next open/upcoming SIP instalment for each active SIP (this
/// month if still upcoming or missed; next active month if already put in or
/// skipped this month, or if `startsOn` is ahead), including unconfigured
/// legacy SIPs (`"SIP, kind not set"`, `V3.6a` item 1).
List<SavingUpcomingSipItem> computeUpcomingSipItems({
  required Iterable<ResolvedSavingSip> sips,
  required Iterable<LocalCommitmentPayment> payments,
  required Iterable<LocalSavingEntry> entries,
  required Iterable<LocalSavingGoal> goals,
  required DateTime now,
}) {
  final todayLocal = DateTime(now.year, now.month, now.day);
  final todayKey = formatCommitmentDateKey(todayLocal);
  final currentMonth = formatCommitmentMonthKey(todayLocal);
  final nextMonth = addCommitmentMonths(currentMonth, 1);

  final goalNameById = <String, String>{
    for (final g in goals) g.id: g.name,
  };
  final paymentByKey = <String, LocalCommitmentPayment>{
    for (final p in payments) '${p.subscriptionId}|${p.dueOn}': p,
  };
  final sipEntryByKey = <String, LocalSavingEntry>{
    for (final e in entries)
      if (e.subscriptionRef != null && e.dueOn != null)
        '${e.subscriptionRef}|${e.dueOn}': e,
  };

  final items = <SavingUpcomingSipItem>[];
  for (final sip in sips) {
    if (!sip.isActive) continue;

    SavingUpcomingSipItem? candidateForMonth(String month) {
      if (!sip.isScheduledInMonth(month)) return null;
      final dueOn = resolveCommitmentDueDateKey(month: month, dueDay: sip.dueDay);
      final key = '${sip.subscriptionId}|$dueOn';
      final payment = paymentByKey[key];
      final entry = sipEntryByKey[key];
      final isSkipped =
          payment?.state == CommitmentPaymentState.skipped.wireValue;
      final explicitPaid =
          payment?.state == CommitmentPaymentState.paid.wireValue ||
              (entry != null && savingAmountInPaise(entry.amount) > 0);
      final autoPaid = !isSkipped &&
          sip.isAutoDebit &&
          dueOn.compareTo(todayKey) <= 0 &&
          payment?.state != CommitmentPaymentState.missed.wireValue;
      final isPutIn = explicitPaid || autoPaid;
      final isMissed = !isPutIn &&
          !isSkipped &&
          !sip.isAutoDebit &&
          dueOn.compareTo(todayKey) < 0;

      final amtPaise = entry != null
          ? savingAmountInPaise(entry.amount)
          : (payment?.amount != null
              ? savingAmountInPaise(payment!.amount!)
              : sip.amountPaise);

      return SavingUpcomingSipItem(
        sip: sip,
        dueOn: dueOn,
        amountPaise: amtPaise,
        goalName: sip.goalRef != null ? goalNameById[sip.goalRef!] : null,
        subtitleKindLabel: sip.kindDisplayLabel,
        isPutIn: isPutIn,
        isSkipped: isSkipped,
        isMissed: isMissed,
      );
    }

    final current = candidateForMonth(currentMonth);
    if (current != null && !current.isPutIn && !current.isSkipped) {
      items.add(current);
      continue;
    }
    final next = candidateForMonth(nextMonth);
    if (next != null && !next.isPutIn && !next.isSkipped) {
      items.add(next);
      continue;
    }
    // If startsOn is beyond nextMonth, surface its first scheduled month.
    if (sip.startsOn.length >= 7) {
      final startMonth = sip.startsOn.substring(0, 7);
      if (isValidSavingMonthKey(startMonth) &&
          startMonth.compareTo(nextMonth) > 0) {
        final first = candidateForMonth(startMonth);
        if (first != null) items.add(first);
      }
    }
  }

  items.sort((a, b) {
    final cmpDate = a.dueOn.compareTo(b.dueOn);
    if (cmpDate != 0) return cmpDate;
    // Manual ("by_you") ticks before Auto on the same day (`486:24091`).
    if (a.sip.isAutoDebit != b.sip.isAutoDebit) {
      return a.sip.isAutoDebit ? 1 : -1;
    }
    return a.sip.subscriptionId.compareTo(b.sip.subscriptionId);
  });

  return List<SavingUpcomingSipItem>.unmodifiable(items);
}

/// Computes the monthly SIP savings figure in paise (`"Saved from pay"` &
/// Money's `"Saved"`, `V3.6a` items 1 & 5):
/// - Counts active SIPs scheduled in [month] (including unconfigured legacy
///   SIPs without a `LocalSavingPlans` row), using the recorded instalment
///   amount when put in, `0` when skipped, and the scheduled SIP amount while
///   active/upcoming in [month].
/// - Also includes any orphaned historical `'sip'` entries recorded in [month]
///   whose SIP was later stopped after paying that month's instalment.
/// - One-time savings, bring-ins, and goal-used entries never count in
///   `"Saved from pay"`.
int computeSavedFromPayMonthPaise({
  required String month,
  required Iterable<ResolvedSavingSip> sips,
  required Iterable<LocalCommitmentPayment> payments,
  required Iterable<LocalSavingEntry> entries,
}) {
  validateSavingMonthKey(month);

  final paymentByKey = <String, LocalCommitmentPayment>{
    for (final p in payments) '${p.subscriptionId}|${p.dueOn}': p,
  };
  final sipEntryByKey = <String, LocalSavingEntry>{
    for (final e in entries)
      if (e.source == SavingEntrySource.sip.wireValue &&
          e.subscriptionRef != null &&
          e.dueOn != null)
        '${e.subscriptionRef}|${e.dueOn}': e,
  };

  final countedSubIds = <String>{};
  var totalPaise = 0;

  for (final sip in sips) {
    final dueOn = resolveCommitmentDueDateKey(month: month, dueDay: sip.dueDay);
    final key = '${sip.subscriptionId}|$dueOn';
    final payment = paymentByKey[key];
    final entry = sipEntryByKey[key];

    if (payment?.state == CommitmentPaymentState.skipped.wireValue) {
      countedSubIds.add(sip.subscriptionId);
      continue;
    }
    if (entry != null && savingAmountInPaise(entry.amount) > 0) {
      totalPaise += savingAmountInPaise(entry.amount);
      countedSubIds.add(sip.subscriptionId);
      continue;
    }
    if (payment?.state == CommitmentPaymentState.paid.wireValue) {
      totalPaise += payment?.amount != null
          ? savingAmountInPaise(payment!.amount!)
          : sip.amountPaise;
      countedSubIds.add(sip.subscriptionId);
      continue;
    }
    if (sip.isScheduledInMonth(month)) {
      totalPaise += sip.amountPaise;
      countedSubIds.add(sip.subscriptionId);
    }
  }

  for (final entry in entries) {
    if (entry.source != SavingEntrySource.sip.wireValue) continue;
    final entryMonth =
        (entry.dueOn != null && entry.dueOn!.length >= 7)
            ? entry.dueOn!.substring(0, 7)
            : (entry.onDate.length >= 7 ? entry.onDate.substring(0, 7) : '');
    if (entryMonth != month) continue;
    if (entry.subscriptionRef != null &&
        countedSubIds.contains(entry.subscriptionRef)) {
      continue;
    }
    final paise = savingAmountInPaise(entry.amount);
    if (paise > 0) {
      totalPaise += paise;
    }
  }

  return totalPaise;
}

/// Computes the rate-compounded worth (in paise) of a rate-based saving kind
/// (`'ppf'`, `'fixed_deposit'`, or a custom rate kind) as of [asOfDateKey]
/// (`'YYYY-MM-DD'`), compounding monthly from each entry's `onDate` when no
/// newer typed value overrides it (`V3.6b` item 1).
///
/// Monthly compounding formula:
/// ```
/// r = (ratePct / 100) / 12
/// anniversaryDay(i) = min(d_i, daysInMonth(y_now, m_now))
/// months(i) = max(0, (y_now - y_i) * 12 + (m_now - m_i) - (d_now < anniversaryDay(i) ? 1 : 0))
/// worth = max(0, round(Σ A_i * (1 + r) ^ months(i)))
/// ```
int computeRateCompoundedWorthPaise({
  required Iterable<LocalSavingEntry> entries,
  required double ratePct,
  required String asOfDateKey,
}) {
  if (ratePct <= 0) {
    var net = 0;
    for (final e in entries) {
      if (e.onDate.compareTo(asOfDateKey) <= 0) {
        net += savingAmountInPaise(e.amount);
      }
    }
    return math.max(0, net);
  }

  final asOfDt = parseCommitmentDateKey(asOfDateKey);
  final daysInTargetMonth = DateTime(asOfDt.year, asOfDt.month + 1, 0).day;
  final monthlyRate = (ratePct / 100.0) / 12.0;
  var totalPaise = 0.0;

  for (final e in entries) {
    if (e.onDate.compareTo(asOfDateKey) > 0) continue;
    final entryDt = parseCommitmentDateKey(e.onDate);
    final rawMonthDiff =
        (asOfDt.year - entryDt.year) * 12 + (asOfDt.month - entryDt.month);
    final anniversaryDay = math.min(entryDt.day, daysInTargetMonth);
    final completedMonths = math.max(
      0,
      rawMonthDiff - (asOfDt.day < anniversaryDay ? 1 : 0),
    );
    final paise = savingAmountInPaise(e.amount);
    totalPaise += paise * math.pow(1.0 + monthlyRate, completedMonths);
  }

  final rounded = (totalPaise + 0.5).floor();
  return math.max(0, rounded);
}

/// Holding summary for a single saving kind (`Portfolio` tab & kind page,
/// `V3.6a` item 5).
@immutable
class V3HoldingByKind {
  final ResolvedSavingKind kind;
  final int grossPutInPaise;
  final int usedPaise;
  final int netPutInPaise;
  final int worthNowPaise;
  final int grownPaise;
  final double grownPct;
  final LocalSavingValue? latestTypedValue;
  final bool worthFallsBackToPutIn;
  final String heldWithSummary;
  final List<LocalSavingEntry> entries;
  final List<ResolvedSavingSip> activeSips;

  V3HoldingByKind({
    required this.kind,
    required this.grossPutInPaise,
    required this.usedPaise,
    required this.netPutInPaise,
    required this.worthNowPaise,
    required this.grownPaise,
    required this.grownPct,
    required this.latestTypedValue,
    required this.worthFallsBackToPutIn,
    required this.heldWithSummary,
    required List<LocalSavingEntry> entries,
    required List<ResolvedSavingSip> activeSips,
  })  : entries = List<LocalSavingEntry>.unmodifiable(entries),
        activeSips = List<ResolvedSavingSip>.unmodifiable(activeSips);

  String get kindKey => kind.key;
  String get name => kind.name;
  double get putIn => paiseToSavingRupees(netPutInPaise);
  double get worthNow => paiseToSavingRupees(worthNowPaise);
  double get grown => paiseToSavingRupees(grownPaise);
  bool get hasMoney => netPutInPaise > 0 || worthNowPaise > 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3HoldingByKind &&
          kind == other.kind &&
          grossPutInPaise == other.grossPutInPaise &&
          usedPaise == other.usedPaise &&
          netPutInPaise == other.netPutInPaise &&
          worthNowPaise == other.worthNowPaise &&
          grownPaise == other.grownPaise &&
          (grownPct - other.grownPct).abs() < 1e-6 &&
          latestTypedValue == other.latestTypedValue &&
          worthFallsBackToPutIn == other.worthFallsBackToPutIn &&
          heldWithSummary == other.heldWithSummary;

  @override
  int get hashCode => Object.hash(
        kind,
        grossPutInPaise,
        usedPaise,
        netPutInPaise,
        worthNowPaise,
        grownPaise,
        (grownPct * 1000).round(),
        latestTypedValue,
        worthFallsBackToPutIn,
        heldWithSummary,
      );
}

/// Computes per-kind holdings (`V3.6a` item 5 & `PROMPTS-V3-PHASE6.md`
/// Decisions):
/// - **Put in** = sum of positive entries minus used entries (`netPutInPaise`).
/// - **Worth now**:
///   1. If a typed `LocalSavingValue` snapshot exists on or before `today`:
///      `latestTypedValue.worth + entries strictly after latestTypedValue.asOn`
///      (clamped at `>= 0`).
///   2. Else if `kind.isRateBased` (`ratePct != null`): compounded monthly at
///      `ratePct` from each entry's `onDate`.
///   3. Else falls back to `netPutInPaise` (`worthFallsBackToPutIn = true`).
/// - Sorted by `worthNowPaise` descending (`Portfolio` order).
List<V3HoldingByKind> computeHoldingsByKind({
  required Iterable<LocalSavingKind> kindRows,
  required Iterable<LocalSavingEntry> entries,
  required Iterable<LocalSavingValue> values,
  required Iterable<ResolvedSavingSip> sips,
  required DateTime now,
  bool includeEmptyKinds = false,
}) {
  final todayKey = formatSavingDateKey(DateTime(now.year, now.month, now.day));
  final resolvedKinds = resolveSavingKinds(kindRows, includeArchived: true);
  final kindMap = <String, ResolvedSavingKind>{
    for (final k in resolvedKinds) k.key: k,
  };

  final entriesByKind = <String, List<LocalSavingEntry>>{};
  for (final e in entries) {
    if (e.onDate.compareTo(todayKey) > 0) continue;
    entriesByKind.putIfAbsent(e.kindKey, () => <LocalSavingEntry>[]).add(e);
    kindMap.putIfAbsent(
      e.kindKey,
      () => resolveSavingKindForKey(e.kindKey, kindRows),
    );
  }

  final valuesByKind = <String, List<LocalSavingValue>>{};
  for (final v in values) {
    if (v.asOn.compareTo(todayKey) > 0) continue;
    valuesByKind.putIfAbsent(v.kindKey, () => <LocalSavingValue>[]).add(v);
    kindMap.putIfAbsent(
      v.kindKey,
      () => resolveSavingKindForKey(v.kindKey, kindRows),
    );
  }

  final sipsByKind = <String, List<ResolvedSavingSip>>{};
  for (final s in sips) {
    if (!s.isActive || s.kindKey == null) continue;
    sipsByKind.putIfAbsent(s.kindKey!, () => <ResolvedSavingSip>[]).add(s);
  }

  final holdings = <V3HoldingByKind>[];
  for (final kind in kindMap.values) {
    if (kind.key == kUnsetSavingKindKey) continue;
    final kindEntries = entriesByKind[kind.key] ?? const <LocalSavingEntry>[];
    final kindValues = (valuesByKind[kind.key] ?? const <LocalSavingValue>[])
        .toList(growable: false)
      ..sort((a, b) {
        final cmpDate = b.asOn.compareTo(a.asOn);
        if (cmpDate != 0) return cmpDate;
        final cmpCreated = b.createdAt.compareTo(a.createdAt);
        if (cmpCreated != 0) return cmpCreated;
        return b.id.compareTo(a.id);
      });
    final kindSips = sipsByKind[kind.key] ?? const <ResolvedSavingSip>[];

    var grossPutPaise = 0;
    var usedPaise = 0;
    final heldWithSeen = <String>[];
    for (final e in kindEntries) {
      final p = savingAmountInPaise(e.amount);
      if (p >= 0) {
        grossPutPaise += p;
      } else {
        usedPaise += -p;
      }
      final hw = e.heldWith.trim();
      if (hw.isNotEmpty && !heldWithSeen.contains(hw)) {
        heldWithSeen.add(hw);
      }
    }
    for (final s in kindSips) {
      final hw = s.heldWith.trim();
      if (hw.isNotEmpty && !heldWithSeen.contains(hw)) {
        heldWithSeen.add(hw);
      }
    }

    final netPutPaise = math.max(0, grossPutPaise - usedPaise);
    final latestVal = kindValues.isNotEmpty ? kindValues.first : null;

    int worthNowPaise;
    var fallsBack = false;
    if (latestVal != null) {
      var deltaAfterPaise = 0;
      for (final e in kindEntries) {
        if (e.onDate.compareTo(latestVal.asOn) > 0) {
          deltaAfterPaise += savingAmountInPaise(e.amount);
        }
      }
      worthNowPaise =
          math.max(0, savingAmountInPaise(latestVal.worth) + deltaAfterPaise);
    } else if (kind.isRateBased && kind.ratePct != null && kind.ratePct! > 0) {
      worthNowPaise = computeRateCompoundedWorthPaise(
        entries: kindEntries,
        ratePct: kind.ratePct!,
        asOfDateKey: todayKey,
      );
    } else {
      worthNowPaise = netPutPaise;
      fallsBack = kindEntries.isNotEmpty;
    }

    if (!includeEmptyKinds && netPutPaise == 0 && worthNowPaise == 0) {
      continue;
    }

    final grownPaise = worthNowPaise - netPutPaise;
    final grownPct =
        netPutPaise > 0 ? (grownPaise / netPutPaise) * 100.0 : 0.0;

    holdings.add(
      V3HoldingByKind(
        kind: kind,
        grossPutInPaise: grossPutPaise,
        usedPaise: usedPaise,
        netPutInPaise: netPutPaise,
        worthNowPaise: worthNowPaise,
        grownPaise: grownPaise,
        grownPct: grownPct,
        latestTypedValue: latestVal,
        worthFallsBackToPutIn: fallsBack,
        heldWithSummary: heldWithSeen.join(', '),
        entries: kindEntries,
        activeSips: kindSips,
      ),
    );
  }

  holdings.sort((a, b) {
    final cmpWorth = b.worthNowPaise.compareTo(a.worthNowPaise);
    if (cmpWorth != 0) return cmpWorth;
    final cmpPut = b.netPutInPaise.compareTo(a.netPutInPaise);
    if (cmpPut != 0) return cmpPut;
    return a.kind.rampIndex.compareTo(b.kind.rampIndex);
  });

  return List<V3HoldingByKind>.unmodifiable(holdings);
}

/// Per-person contribution split (`You` vs `Ancy`, `'both'` split evenly in
/// paise, percentages via `largestRemainderShares` summing to `100`, `V3.6a`
/// item 5 & Rule 3).
@immutable
class V3WhoPutInBreakdown {
  final int youPaise;
  final int ancyPaise;
  final int totalPaise;
  final int youSharePct;
  final int ancySharePct;

  const V3WhoPutInBreakdown({
    required this.youPaise,
    required this.ancyPaise,
    required this.totalPaise,
    required this.youSharePct,
    required this.ancySharePct,
  });

  static const V3WhoPutInBreakdown zero = V3WhoPutInBreakdown(
    youPaise: 0,
    ancyPaise: 0,
    totalPaise: 0,
    youSharePct: 0,
    ancySharePct: 0,
  );

  double get youAmount => paiseToSavingRupees(youPaise);
  double get ancyAmount => paiseToSavingRupees(ancyPaise);
  double get totalAmount => paiseToSavingRupees(totalPaise);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3WhoPutInBreakdown &&
          youPaise == other.youPaise &&
          ancyPaise == other.ancyPaise &&
          totalPaise == other.totalPaise &&
          youSharePct == other.youSharePct &&
          ancySharePct == other.ancySharePct;

  @override
  int get hashCode => Object.hash(
        youPaise,
        ancyPaise,
        totalPaise,
        youSharePct,
        ancySharePct,
      );
}

/// The household's breakdown from the viewer's side: `you` is the viewer
/// (`V3.15a`).
extension V3WhoPutInBreakdownForViewer on V3WhoPutInBreakdown {
  V3WhoPutInBreakdown forViewerRole(CommitmentWhoPays viewerRole) =>
      viewerRole != CommitmentWhoPays.ancy
          ? this
          : V3WhoPutInBreakdown(
              youPaise: ancyPaise,
              ancyPaise: youPaise,
              totalPaise: totalPaise,
              youSharePct: ancySharePct,
              ancySharePct: youSharePct,
            );
}

/// Computes [V3WhoPutInBreakdown] across [entries] (filtering to [goalId] when
/// provided). `'both'` splits evenly (`half = paise ~/ 2`, remainder paisa to
/// `you` so `youPaise + ancyPaise == totalPaise`). When a negative `'used'`
/// entry references a goal, its withdrawal deducts proportionally from the
/// members who contributed to that goal so household `youPaise + ancyPaise`
/// always equals net put-in (`V3.6b` item 7).
V3WhoPutInBreakdown computeWhoPutInBreakdown({
  required Iterable<LocalSavingEntry> entries,
  String? goalId,
  DateTime? now,
}) {
  final todayKey = now != null
      ? formatSavingDateKey(DateTime(now.year, now.month, now.day))
      : null;

  final relevant = <LocalSavingEntry>[];
  final posGoalSplit = <String, (int, int)>{};

  for (final e in entries) {
    if (goalId != null && e.goalRef != goalId) continue;
    if (todayKey != null && e.onDate.compareTo(todayKey) > 0) continue;
    final p = savingAmountInPaise(e.amount);
    if (p == 0) continue;
    relevant.add(e);
    if (p > 0 && e.goalRef != null && e.goalRef!.isNotEmpty) {
      final prev = posGoalSplit[e.goalRef!] ?? (0, 0);
      final who = SavingPutInBy.fromWire(e.putInBy);
      switch (who) {
        case SavingPutInBy.you:
          posGoalSplit[e.goalRef!] = (prev.$1 + p, prev.$2);
        case SavingPutInBy.ancy:
          posGoalSplit[e.goalRef!] = (prev.$1, prev.$2 + p);
        case SavingPutInBy.both:
          final half = p ~/ 2;
          final rem = p - half * 2;
          posGoalSplit[e.goalRef!] = (prev.$1 + half + rem, prev.$2 + half);
      }
    }
  }

  var youPaise = 0;
  var ancyPaise = 0;

  for (final e in relevant) {
    final p = savingAmountInPaise(e.amount);
    if (p > 0) {
      final who = SavingPutInBy.fromWire(e.putInBy);
      switch (who) {
        case SavingPutInBy.you:
          youPaise += p;
        case SavingPutInBy.ancy:
          ancyPaise += p;
        case SavingPutInBy.both:
          final half = p ~/ 2;
          final rem = p - half * 2;
          youPaise += half + rem;
          ancyPaise += half;
      }
    } else if (p < 0) {
      final usedMag = -p;
      final gRef = e.goalRef;
      final gSplit =
          (gRef != null && gRef.isNotEmpty) ? posGoalSplit[gRef] : null;
      final gTotal = gSplit != null ? gSplit.$1 + gSplit.$2 : 0;
      if (gSplit != null && gTotal > 0) {
        final deductYou = (usedMag * gSplit.$1) ~/ gTotal;
        final deductAncy = usedMag - deductYou;
        youPaise -= deductYou;
        ancyPaise -= deductAncy;
      } else {
        final who = SavingPutInBy.fromWire(e.putInBy);
        switch (who) {
          case SavingPutInBy.you:
            youPaise -= usedMag;
          case SavingPutInBy.ancy:
            ancyPaise -= usedMag;
          case SavingPutInBy.both:
            final half = usedMag ~/ 2;
            final rem = usedMag - half * 2;
            youPaise -= half + rem;
            ancyPaise -= half;
        }
      }
    }
  }

  final netSum = youPaise + ancyPaise;
  if (netSum <= 0) return V3WhoPutInBreakdown.zero;

  int clampedYou = youPaise;
  int clampedAncy = ancyPaise;
  if (clampedYou < 0) {
    clampedAncy = math.max(0, clampedAncy + clampedYou);
    clampedYou = 0;
  } else if (clampedAncy < 0) {
    clampedYou = math.max(0, clampedYou + clampedAncy);
    clampedAncy = 0;
  }
  final total = clampedYou + clampedAncy;
  if (total <= 0) return V3WhoPutInBreakdown.zero;

  final shares = largestRemainderShares(<num>[clampedYou, clampedAncy]);
  return V3WhoPutInBreakdown(
    youPaise: clampedYou,
    ancyPaise: clampedAncy,
    totalPaise: total,
    youSharePct: shares[0],
    ancySharePct: shares[1],
  );
}

/// Rich read model for a single [LocalSavingGoal] (`Goals` tab, `One goal`
/// page, and `MoneyGoalSummary` adapter, `V3.6a` item 5).
@immutable
class V3GoalReadModel {
  final LocalSavingGoal goal;
  final int grossPutInPaise;
  final int usedPaise;
  final int netPutInPaise;
  final int targetPaise;
  final int leftToPutInPaise;
  final int progressPct;
  final int monthlySipPaise;
  final List<ResolvedSavingSip> linkedSips;
  final List<LocalSavingEntry> entries;
  final V3WhoPutInBreakdown whoPutIn;
  final String? localPhotoPath;

  V3GoalReadModel({
    required this.goal,
    required this.grossPutInPaise,
    required this.usedPaise,
    required this.netPutInPaise,
    required this.targetPaise,
    required this.leftToPutInPaise,
    required this.progressPct,
    required this.monthlySipPaise,
    required List<ResolvedSavingSip> linkedSips,
    required List<LocalSavingEntry> entries,
    required this.whoPutIn,
    this.localPhotoPath,
  })  : linkedSips = List<ResolvedSavingSip>.unmodifiable(linkedSips),
        entries = List<LocalSavingEntry>.unmodifiable(entries);

  String get id => goal.id;
  String get name => goal.name;
  bool get isEmergencyFund => goal.isEmergencyFund;
  bool get isClosed => goal.closedAt != null;
  bool get isUsed => goal.usedOn != null;
  bool get isReached =>
      goal.reachedOn != null ||
      (targetPaise > 0 &&
          (isUsed ? grossPutInPaise : netPutInPaise) >= targetPaise);

  double get savedAmount =>
      paiseToSavingRupees(isUsed ? grossPutInPaise : netPutInPaise);
  double get targetAmount => paiseToSavingRupees(targetPaise);
  double get leftToPutIn => paiseToSavingRupees(leftToPutInPaise);
  double get monthlySip => paiseToSavingRupees(monthlySipPaise);

  MoneyGoalSummary toMoneyGoalSummary() => MoneyGoalSummary(
        id: goal.id,
        name: goal.name,
        targetAmount: targetAmount,
        savedAmount: paiseToSavingRupees(netPutInPaise),
        monthlySip: monthlySip,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3GoalReadModel &&
          goal == other.goal &&
          grossPutInPaise == other.grossPutInPaise &&
          usedPaise == other.usedPaise &&
          netPutInPaise == other.netPutInPaise &&
          targetPaise == other.targetPaise &&
          leftToPutInPaise == other.leftToPutInPaise &&
          progressPct == other.progressPct &&
          monthlySipPaise == other.monthlySipPaise &&
          whoPutIn == other.whoPutIn &&
          localPhotoPath == other.localPhotoPath;

  @override
  int get hashCode => Object.hash(
        goal,
        grossPutInPaise,
        usedPaise,
        netPutInPaise,
        targetPaise,
        leftToPutInPaise,
        progressPct,
        monthlySipPaise,
        whoPutIn,
        localPhotoPath,
      );
}

/// Computes [V3GoalReadModel] items for [goals].
List<V3GoalReadModel> computeGoalReadModels({
  required Iterable<LocalSavingGoal> goals,
  required Iterable<LocalSavingEntry> entries,
  required Iterable<ResolvedSavingSip> sips,
  Map<String, String> localPhotoPathsByGoalId = const <String, String>{},
  DateTime? now,
  bool includeClosed = true,
}) {
  final todayKey = now != null
      ? formatSavingDateKey(DateTime(now.year, now.month, now.day))
      : null;

  final entriesByGoal = <String, List<LocalSavingEntry>>{};
  for (final e in entries) {
    final gRef = e.goalRef;
    if (gRef == null || gRef.isEmpty) continue;
    if (todayKey != null && e.onDate.compareTo(todayKey) > 0) continue;
    entriesByGoal.putIfAbsent(gRef, () => <LocalSavingEntry>[]).add(e);
  }

  final sipsByGoal = <String, List<ResolvedSavingSip>>{};
  for (final s in sips) {
    final gRef = s.goalRef;
    if (gRef == null || gRef.isEmpty) continue;
    sipsByGoal.putIfAbsent(gRef, () => <ResolvedSavingSip>[]).add(s);
  }

  final result = <V3GoalReadModel>[];
  for (final g in goals) {
    if (!includeClosed && g.closedAt != null) continue;
    final goalEntries = entriesByGoal[g.id] ?? const <LocalSavingEntry>[];
    final goalSips = sipsByGoal[g.id] ?? const <ResolvedSavingSip>[];

    var grossPaise = 0;
    var usedPaise = 0;
    for (final e in goalEntries) {
      final p = savingAmountInPaise(e.amount);
      if (p >= 0) {
        grossPaise += p;
      } else {
        usedPaise += -p;
      }
    }
    final netPaise = math.max(0, grossPaise - usedPaise);
    final targetPaise = savingAmountInPaise(g.targetAmount);
    final effectiveProgressBase = g.usedOn != null ? grossPaise : netPaise;
    final leftPaise = math.max(0, targetPaise - effectiveProgressBase);
    final pct = targetPaise > 0
        ? math.min(100, ((effectiveProgressBase / targetPaise) * 100.0).round())
        : 0;

    var monthlySipPaise = 0;
    for (final s in goalSips) {
      if (s.isActive) {
        monthlySipPaise += s.amountPaise;
      }
    }

    // For a reached/used goal, compute Who Put In over the positive put-in entries.
    final positiveGoalEntries = goalEntries
        .where((e) => savingAmountInPaise(e.amount) > 0)
        .toList(growable: false);

    result.add(
      V3GoalReadModel(
        goal: g,
        grossPutInPaise: grossPaise,
        usedPaise: usedPaise,
        netPutInPaise: netPaise,
        targetPaise: targetPaise,
        leftToPutInPaise: leftPaise,
        progressPct: pct,
        monthlySipPaise: monthlySipPaise,
        linkedSips: goalSips,
        entries: goalEntries,
        whoPutIn: computeWhoPutInBreakdown(entries: positiveGoalEntries),
        localPhotoPath: localPhotoPathsByGoalId[g.id],
      ),
    );
  }

  return List<V3GoalReadModel>.unmodifiable(result);
}

/// Real schema-v19 implementation of [MoneySavingsSource] (`V3.6a` item 5),
/// replacing [ZeroMoneySavingsSource] in `v3MoneySavingsSourceProvider` while
/// returning [MoneySavingsSnapshot.noData] when the home has zero savings
/// commitments, goals, entries, and values.
@immutable
class V3SavingsMoneySource implements MoneySavingsSource {
  final List<ResolvedSavingSip> sips;
  final List<LocalCommitmentPayment> payments;
  final List<LocalSavingGoal> goals;
  final List<LocalSavingKind> kindRows;
  final List<LocalSavingEntry> entries;
  final List<LocalSavingValue> values;

  V3SavingsMoneySource({
    required Iterable<ResolvedSavingSip> sips,
    required Iterable<LocalCommitmentPayment> payments,
    required Iterable<LocalSavingGoal> goals,
    required Iterable<LocalSavingKind> kindRows,
    required Iterable<LocalSavingEntry> entries,
    required Iterable<LocalSavingValue> values,
  })  : sips = List<ResolvedSavingSip>.unmodifiable(sips),
        payments = List<LocalCommitmentPayment>.unmodifiable(payments),
        goals = List<LocalSavingGoal>.unmodifiable(goals),
        kindRows = List<LocalSavingKind>.unmodifiable(kindRows),
        entries = List<LocalSavingEntry>.unmodifiable(entries),
        values = List<LocalSavingValue>.unmodifiable(values);

  bool get _hasAnySavingsRecords =>
      sips.any((s) => s.isActive) ||
      goals.any((g) => g.closedAt == null) ||
      entries.isNotEmpty ||
      values.isNotEmpty;

  @override
  MoneySavingsSnapshot savingsForMonth({
    required String month,
    required DateTime now,
  }) {
    validateSavingMonthKey(month);
    if (!_hasAnySavingsRecords) {
      return const MoneySavingsSnapshot.noData();
    }

    final savedMonthPaise = computeSavedFromPayMonthPaise(
      month: month,
      sips: sips,
      payments: payments,
      entries: entries,
    );

    final todayLocal = DateTime(now.year, now.month, now.day);
    final todayMonth = formatSavingMonthKey(todayLocal);
    final String cutoffKey;
    if (month.compareTo(todayMonth) < 0) {
      final parsed = parseCommitmentMonthKey(month);
      final lastDay = DateTime(parsed.year, parsed.month + 1, 0).day;
      cutoffKey = '$month-${lastDay.toString().padLeft(2, '0')}';
    } else {
      cutoffKey = formatSavingDateKey(todayLocal);
    }

    // `V3.6b` item 9: `"Saved so far" (put in)` — cumulative net put-in
    // (positive put-in entries minus `'used'` withdrawals) up to `cutoffKey`.
    var grossPutPaise = 0;
    var usedPaise = 0;
    for (final e in entries) {
      if (e.onDate.compareTo(cutoffKey) > 0) continue;
      final p = savingAmountInPaise(e.amount);
      if (p >= 0) {
        grossPutPaise += p;
      } else {
        usedPaise += -p;
      }
    }
    final netPutInPaise = math.max(0, grossPutPaise - usedPaise);

    return MoneySavingsSnapshot(
      savedThisMonth: paiseToSavingRupees(savedMonthPaise),
      savedSoFar: paiseToSavingRupees(netPutInPaise),
      hasData: true,
    );
  }
}

/// A holding's worth over time for the growth line under Worth now (V3.16h,
/// entry 77, `wave11.js` `holdingGrowth`; 692:30542). One point per worth you
/// typed (the newest on each date, oldest first, none after today), then worth
/// now when the last typed date is before today. Nothing is made up: a holding
/// with fewer than two points draws no line.
@immutable
class V3HoldingGrowth {
  /// Worth at each point, in paise, oldest first; the last is worth now.
  final List<int> worthPaise;

  /// What was put in, in paise (the dashed line).
  final int putInPaise;

  /// `'YYYY-MM'` of the first point, for the label under the line.
  final String? firstMonthKey;

  const V3HoldingGrowth({
    required this.worthPaise,
    required this.putInPaise,
    required this.firstMonthKey,
  });

  bool get hasLine => worthPaise.length >= 2;
}

V3HoldingGrowth computeHoldingGrowth({
  required V3HoldingByKind holding,
  required Iterable<LocalSavingValue> values,
  required DateTime now,
}) {
  final todayKey = formatSavingDateKey(DateTime(now.year, now.month, now.day));
  final byDate = <String, LocalSavingValue>{};
  for (final v in values) {
    if (v.kindKey != holding.kindKey) continue;
    if (v.asOn.compareTo(todayKey) > 0) continue;
    final had = byDate[v.asOn];
    if (had == null || v.createdAt.isAfter(had.createdAt)) byDate[v.asOn] = v;
  }
  final dates = byDate.keys.toList()..sort();
  final points = <int>[
    for (final d in dates) savingAmountInPaise(byDate[d]!.worth),
  ];
  if (points.isNotEmpty) {
    if (dates.last == todayKey) {
      points[points.length - 1] = holding.worthNowPaise;
    } else {
      points.add(holding.worthNowPaise);
    }
  }
  return V3HoldingGrowth(
    worthPaise: List<int>.unmodifiable(points),
    putInPaise: holding.netPutInPaise,
    firstMonthKey: dates.isEmpty ? null : dates.first.substring(0, 7),
  );
}
