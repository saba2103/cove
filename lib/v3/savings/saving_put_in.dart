import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../commitments/commitment_backfill.dart';
import '../spends/spend_maths.dart' show fullSpendMonthName, shortSpendMonthName;
import 'saving_maths.dart';
import 'saving_models.dart';

// =============================================================================
// Did you put it in, the missed saving, update values (`V3.6f`; Figma
// `486:25433`, `486:25090`, `486:24632`, `486:25491`).
// =============================================================================

/// How far back the missed-saving card looks for a by-you SIP that slipped.
const int kMissedSavingLookbackMonths = 12;

/// Every by-you SIP instalment whose due date has passed with no put in, no
/// skip and no tick, oldest first (`V3.6f` item 2). Auto-debit SIPs never
/// appear: the Phase 4 rule marks them put in on their due day. The page shows
/// only the first; acting on it lets the next one take its place.
List<V3ComingUpSipItem> computeMissedSavingItems({
  required Iterable<ResolvedSavingSip> sips,
  required Iterable<LocalCommitmentPayment> payments,
  required Iterable<LocalSavingEntry> entries,
  required Iterable<LocalSavingGoal> goals,
  required DateTime now,
  int lookbackMonths = kMissedSavingLookbackMonths,
}) {
  final todayLocal = DateTime(now.year, now.month, now.day);
  final todayKey = formatSavingDateKey(todayLocal);
  final thisMonth = formatSavingMonthKey(todayLocal);
  final nextMonth = addCommitmentMonths(thisMonth, 1);
  final goalNameById = <String, String>{for (final g in goals) g.id: g.name};
  final closedGoalIds = <String>{
    for (final g in goals)
      if (g.closedAt != null) g.id,
  };
  final paymentByKey = <String, LocalCommitmentPayment>{
    for (final p in payments) '${p.subscriptionId}|${p.dueOn}': p,
  };
  final sipEntryByKey = <String, LocalSavingEntry>{
    for (final e in entries)
      if (e.subscriptionRef != null && e.dueOn != null)
        '${e.subscriptionRef}|${e.dueOn}': e,
  };

  final missed = <V3ComingUpSipItem>[];
  for (final sip in sips) {
    if (!sip.isActive || sip.isAutoDebit) continue;
    if (sip.goalRef != null && closedGoalIds.contains(sip.goalRef)) continue;
    for (var back = lookbackMonths; back >= 0; back--) {
      final month = addCommitmentMonths(thisMonth, -back);
      final item = buildSavingSipItemForMonth(
        sip: sip,
        month: month,
        todayKey: todayKey,
        thisMonth: thisMonth,
        nextMonth: nextMonth,
        paymentByKey: paymentByKey,
        sipEntryByKey: sipEntryByKey,
        goalNameById: goalNameById,
      );
      if (item != null && item.isMissed && !item.isAuto) missed.add(item);
    }
  }
  missed.sort((a, b) {
    final c = a.dueOn.compareTo(b.dueOn);
    if (c != 0) return c;
    return a.sip.subscriptionId.compareTo(b.sip.subscriptionId);
  });
  return List<V3ComingUpSipItem>.unmodifiable(missed);
}

/// What the missed card and the sheet name the saving after: the goal, else
/// the SIP's name, else its kind.
String savingItemTargetName(V3ComingUpSipItem item) {
  final goal = item.goalName?.trim();
  if (goal != null && goal.isNotEmpty) return goal;
  final name = item.sip.name.trim();
  return name.isNotEmpty ? name : item.kindLabel;
}

/// Visual state of one month in the sheet's "THIS GOAL SO FAR" row.
enum V3PutInMonthState { putIn, missed, target }

@immutable
class V3PutInMonthSlot {
  final String monthKey;
  final String monthCaps;
  final V3PutInMonthState state;
  final bool isSkipped;

  const V3PutInMonthSlot({
    required this.monthKey,
    required this.monthCaps,
    required this.state,
    this.isSkipped = false,
  });

  String get semanticLabel {
    final name = shortSpendMonthName(parseCommitmentMonthKey(monthKey).month);
    final word = switch (state) {
      V3PutInMonthState.putIn => 'put in',
      V3PutInMonthState.missed => isSkipped ? 'skipped' : 'missed',
      V3PutInMonthState.target => 'this one',
    };
    return '$name, $word';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3PutInMonthSlot &&
          monthKey == other.monthKey &&
          state == other.state &&
          isSkipped == other.isSkipped;

  @override
  int get hashCode => Object.hash(monthKey, state, isSkipped);
}

/// Worked-out view data for the "Did you put in ₹4,000?" sheet (`486:25433`).
@immutable
class V3DidYouPutItInData {
  final V3ComingUpSipItem item;

  /// `"₹4,000"`.
  final String formattedAmount;

  /// `"Amma & Appa’s gift · due today, Sun 25 Oct"` / `"… · was due Sun 25 Oct"`.
  final String subtitle;

  /// Up to six months ending on the instalment's month (empty with no goal).
  final List<V3PutInMonthSlot> slots;

  /// `"5 of 5 so far. Done by Jan 2027 if you keep going."`, or `null`.
  final String? soFarLine;

  /// `true` when every earlier month went in (the line is green).
  final bool soFarAllIn;

  /// `"Not yet reminds you tomorrow. Skipping moves the goal to Feb 2027."`
  final String helperLine;

  /// The goal's finish after a skip (`'2027-02'`), or `null`.
  final String? skipFinishMonthKey;

  V3DidYouPutItInData({
    required this.item,
    required this.formattedAmount,
    required this.subtitle,
    required List<V3PutInMonthSlot> slots,
    required this.soFarLine,
    required this.soFarAllIn,
    required this.helperLine,
    required this.skipFinishMonthKey,
  }) : slots = List<V3PutInMonthSlot>.unmodifiable(slots);

  bool get hasGoal => item.goalId != null && item.goalName != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3DidYouPutItInData &&
          item == other.item &&
          subtitle == other.subtitle &&
          soFarLine == other.soFarLine &&
          helperLine == other.helperLine &&
          listEquals(slots, other.slots);

  @override
  int get hashCode => Object.hash(item, subtitle, soFarLine, helperLine);
}

/// Pure computation of [V3DidYouPutItInData] (`V3.6f` item 1).
///
/// Finish months follow the goal maths: an instalment due today or ahead is
/// not yet counted as behind, so putting it in keeps the goal's current finish
/// and skipping moves it one month later; a missed instalment is already
/// counted, so putting it in brings the finish one month back.
V3DidYouPutItInData computeDidYouPutItInData({
  required V3ComingUpSipItem item,
  required DateTime now,
  V3GoalMaths? goal,
}) {
  final todayKey = formatSavingDateKey(DateTime(now.year, now.month, now.day));
  final name = savingItemTargetName(item);
  final String when;
  if (item.dueOn == todayKey) {
    when = 'due today, ${item.formattedDate}';
  } else if (item.dueOn.compareTo(todayKey) < 0) {
    when = 'was due ${item.formattedDate}';
  } else {
    when = 'due ${item.formattedDate}';
  }

  final slots = <V3PutInMonthSlot>[];
  String? soFarLine;
  var allIn = false;
  String? skipFinish;
  String? keepGoingFinish;

  final strip = goal?.monthStrip;
  if (goal != null && strip != null) {
    final earlier = strip.circles
        .where((c) => c.monthKey.compareTo(item.monthKey) < 0)
        .where((c) =>
            c.state == GoalMonthCircleState.putIn ||
            c.state == GoalMonthCircleState.missed)
        .toList(growable: false);
    final inCount =
        earlier.where((c) => c.state == GoalMonthCircleState.putIn).length;
    final shown = earlier.length > 5 ? earlier.sublist(earlier.length - 5) : earlier;
    for (final c in shown) {
      slots.add(
        V3PutInMonthSlot(
          monthKey: c.monthKey,
          monthCaps: c.shortUpperLabel,
          state: c.state == GoalMonthCircleState.putIn
              ? V3PutInMonthState.putIn
              : V3PutInMonthState.missed,
          isSkipped: c.isSkipped,
        ),
      );
    }
    slots.add(
      V3PutInMonthSlot(
        monthKey: item.monthKey,
        monthCaps: shortSpendMonthName(parseCommitmentMonthKey(item.monthKey).month)
            .toUpperCase(),
        state: V3PutInMonthState.target,
      ),
    );

    final doneBy = goal.doneByMonthKey;
    if (doneBy != null && goal.hasActiveSip && !goal.isReached) {
      if (item.isMissed) {
        skipFinish = doneBy;
        final back = addCommitmentMonths(doneBy, -1);
        keepGoingFinish =
            back.compareTo(item.monthKey) < 0 ? item.monthKey : back;
      } else {
        keepGoingFinish = doneBy;
        skipFinish = addCommitmentMonths(doneBy, 1);
      }
    }

    allIn = earlier.isNotEmpty && inCount == earlier.length;
    final parts = <String>[
      if (earlier.isNotEmpty) '$inCount of ${earlier.length} so far.',
      if (keepGoingFinish != null)
        'Done by ${formatSavingMonthFullYear(keepGoingFinish)} if you keep going.',
    ];
    soFarLine = parts.isEmpty ? null : parts.join(' ');
  }

  final helper = skipFinish != null
      ? 'Not yet reminds you tomorrow. Skipping moves the goal to '
          '${formatSavingMonthFullYear(skipFinish)}.'
      : 'Not yet reminds you tomorrow.';

  return V3DidYouPutItInData(
    item: item,
    formattedAmount: '₹${formatCoveAmount(item.amount)}',
    subtitle: '$name · $when',
    slots: slots,
    soFarLine: soFarLine,
    soFarAllIn: allIn,
    helperLine: helper,
    skipFinishMonthKey: skipFinish,
  );
}

/// Toast after "Yes, I put it in" (prototype `money.js` `ACT.putIn`):
/// `"₹4,000 counted toward Amma & Appa’s gift"`.
String formatPutInToastMessage({
  required double amount,
  required String targetName,
}) =>
    '₹${formatCoveAmount(amount)} counted toward $targetName';

/// Toast after "Skip this month" (prototype `ACT.skipSave`):
/// `"Skipped October. Goal moves to Feb 2027"` (no goal: `"Skipped October"`).
String formatSkipToastMessage({
  required String monthKey,
  String? skipFinishMonthKey,
}) {
  final month = fullSpendMonthName(parseCommitmentMonthKey(monthKey).month);
  if (skipFinishMonthKey == null) return 'Skipped $month';
  return 'Skipped $month. Goal moves to '
      '${formatSavingMonthFullYear(skipFinishMonthKey)}';
}

// -----------------------------------------------------------------------------
// Update values (`486:25491`)
// -----------------------------------------------------------------------------

/// One row of the "What’s it worth today?" sheet: a kind that has money and is
/// not rate-based.
@immutable
class V3UpdateValuesRow {
  final String kindKey;
  final String name;
  final String heldWith;
  final int worthNowPaise;
  final int putInPaise;

  const V3UpdateValuesRow({
    required this.kindKey,
    required this.name,
    required this.heldWith,
    required this.worthNowPaise,
    required this.putInPaise,
  });

  double get worthNow => paiseToSavingRupees(worthNowPaise);

  /// `"Groww · was ₹2,42,500"` once a new worth is typed, else `"Groww"`.
  String subtitle({required bool typed}) {
    final was = '₹${formatCoveAmount(worthNow)}';
    if (!typed) return heldWith;
    return heldWith.isEmpty ? 'was $was' : '$heldWith · was $was';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3UpdateValuesRow &&
          kindKey == other.kindKey &&
          name == other.name &&
          heldWith == other.heldWith &&
          worthNowPaise == other.worthNowPaise &&
          putInPaise == other.putInPaise;

  @override
  int get hashCode =>
      Object.hash(kindKey, name, heldWith, worthNowPaise, putInPaise);
}

/// Rows for the Update values sheet, in portfolio order (`V3.6f` item 3).
/// `hasRateKinds` is `true` when a rate-based kind (PPF, fixed deposit) holds
/// money, so the sheet shows the "grow on their own" line.
({List<V3UpdateValuesRow> rows, bool hasRateKinds}) computeUpdateValuesRows(
  V3PortfolioSummary portfolio,
) {
  final rows = <V3UpdateValuesRow>[];
  var hasRate = false;
  for (final h in portfolio.holdings) {
    if (!h.hasMoney) continue;
    if (h.kind.isRateBased) {
      hasRate = true;
      continue;
    }
    rows.add(
      V3UpdateValuesRow(
        kindKey: h.kindKey,
        name: h.name,
        heldWith: h.heldWithSummary,
        worthNowPaise: h.worthNowPaise,
        putInPaise: h.netPutInPaise,
      ),
    );
  }
  return (rows: List<V3UpdateValuesRow>.unmodifiable(rows), hasRateKinds: hasRate);
}

/// Toast after "Save values" (prototype `ACT.uvSave`): `"Savings up ₹8,500
/// since 1 Oct"`, `"Savings down ₹3,000 since 1 Oct"`, or `"Values saved"`.
String formatUpdateValuesToastMessage({
  required int deltaPaise,
  String? previousAsOnDateKey,
}) {
  if (deltaPaise == 0 || previousAsOnDateKey == null) return 'Values saved';
  final dir = deltaPaise > 0 ? 'up' : 'down';
  final amt = formatCoveAmount(paiseToSavingRupees(deltaPaise.abs()));
  return 'Savings $dir ₹$amt since ${formatSavingDayShortMonth(previousAsOnDateKey)}';
}
