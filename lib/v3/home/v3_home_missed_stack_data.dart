import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../sync/db/app_database.dart' show LocalSubscription;
import '../commitments/commitment_backfill.dart' show CommitmentKind;
import '../commitments/commitment_data.dart'
    show resolveEffectiveCommitmentKind;
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../savings/saving_maths.dart' show V3ComingUpSipItem;
import '../savings/saving_providers.dart' show v3MissedSavingItemsProvider;
import 'home_headline.dart' show homeClockNowProvider;
import 'home_today.dart' show homeTimeZoneOffsetProvider;
import 'v3_home_data.dart';

/// What a missed payment on Home's stack is (`V3.12k`, change 19).
enum V3MissedStackKind { emi, saving, bill }

/// One missed payment on Home's stack: a by-you bill or EMI past its due day
/// and not marked paid, or a by-you saving with no put in, skip or tick.
@immutable
class V3MissedStackItem {
  final V3MissedStackKind kind;

  /// Stable id (`<subscription id>|<due on>`), so the top card survives a
  /// rebuild and the next one rises when this one clears.
  final String id;
  final String name;
  final double amount;
  final DateTime dueDate;
  final String dueOn;

  /// The commitment behind a bill or EMI (`null` for a saving).
  final LocalSubscription? subscription;

  /// The SIP instalment behind a saving (`null` for a bill or EMI).
  final V3ComingUpSipItem? saving;

  const V3MissedStackItem({
    required this.kind,
    required this.id,
    required this.name,
    required this.amount,
    required this.dueDate,
    required this.dueOn,
    this.subscription,
    this.saving,
  });

  factory V3MissedStackItem.commitment(
    CommitmentEvaluatedItem item,
  ) =>
      V3MissedStackItem(
        kind: item.isLoan ? V3MissedStackKind.emi : V3MissedStackKind.bill,
        id: '${item.subscription.id}|${item.dueOn}',
        name: item.subscription.name,
        amount: item.amount,
        dueDate: item.dueDate,
        dueOn: item.dueOn,
        subscription: item.subscription,
      );

  factory V3MissedStackItem.fromSaving(V3ComingUpSipItem item) {
    final parsed = DateTime.tryParse(item.dueOn);
    return V3MissedStackItem(
      kind: V3MissedStackKind.saving,
      id: '${item.sip.subscriptionId}|${item.dueOn}',
      name: savingTarget(item),
      amount: item.amount,
      dueDate: parsed ?? DateTime(1970),
      dueOn: item.dueOn,
      saving: item,
    );
  }

  /// The goal, else the saving's own name, else its kind (same rule as the
  /// Savings page's missed card).
  static String savingTarget(V3ComingUpSipItem item) {
    final goal = item.goalName?.trim();
    if (goal != null && goal.isNotEmpty) return goal;
    final name = item.sip.name.trim();
    return name.isNotEmpty ? name : item.kindLabel;
  }

  /// `"Sun 25 Oct"`.
  String get dueLabel => saving?.formattedDate ??
      '${DateFormat('EEE').format(dueDate)} ${dueDate.day} '
          '${DateFormat('MMM').format(dueDate)}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is V3MissedStackItem &&
          other.kind == kind &&
          other.id == id &&
          other.name == name &&
          other.amount == amount &&
          other.dueOn == dueOn);

  @override
  int get hashCode => Object.hash(kind, id, name, amount, dueOn);
}

/// One missed saving per SIP, its oldest instalment: the same rule as bills
/// and EMIs (one entry per slipped commitment), so months of a skipped SIP
/// are one card and one count, not one per month.
List<V3ComingUpSipItem> oneMissedSavingPerSip(
  Iterable<V3ComingUpSipItem> missed,
) {
  final bySip = <String, V3ComingUpSipItem>{};
  for (final item in missed) {
    final prev = bySip[item.sip.subscriptionId];
    if (prev == null || item.dueOn.compareTo(prev.dueOn) < 0) {
      bySip[item.sip.subscriptionId] = item;
    }
  }
  return List<V3ComingUpSipItem>.unmodifiable(bySip.values);
}

/// Orders the stack the way the prototype and `692:12931` do: EMIs, then
/// savings, then bills, each oldest due first.
List<V3MissedStackItem> buildV3MissedStackItems({
  required Iterable<CommitmentEvaluatedItem> missedCommitments,
  required Iterable<V3ComingUpSipItem> missedSavings,
}) {
  int byDue(V3MissedStackItem a, V3MissedStackItem b) =>
      a.dueOn.compareTo(b.dueOn);
  final commitments =
      missedCommitments.map(V3MissedStackItem.commitment).toList();
  final emis = commitments
      .where((i) => i.kind == V3MissedStackKind.emi)
      .toList()
    ..sort(byDue);
  final bills = commitments
      .where((i) => i.kind == V3MissedStackKind.bill)
      .toList()
    ..sort(byDue);
  final savings = oneMissedSavingPerSip(missedSavings)
      .map(V3MissedStackItem.fromSaving)
      .toList()
    ..sort(byDue);
  return List<V3MissedStackItem>.unmodifiable(
    <V3MissedStackItem>[...emis, ...savings, ...bills],
  );
}

/// The stack from a Home snapshot ([V3HomeData]), which carries only the
/// oldest missed commitment and the first missed saving.
List<V3MissedStackItem> missedStackFromSnapshot({
  V3MissedPaymentCardData? missedPayment,
  V3ComingUpSipItem? missedSaving,
}) {
  final out = <V3MissedStackItem>[];
  if (missedPayment != null) {
    final sub = missedPayment.oldestCommitment;
    final due = missedPayment.dueDate;
    final dueOn = '${due.year.toString().padLeft(4, '0')}-'
        '${due.month.toString().padLeft(2, '0')}-'
        '${due.day.toString().padLeft(2, '0')}';
    final isLoan =
        resolveEffectiveCommitmentKind(sub) == CommitmentKind.loan;
    out.add(
      V3MissedStackItem(
        kind: isLoan ? V3MissedStackKind.emi : V3MissedStackKind.bill,
        id: '${sub.id}|$dueOn',
        name: sub.name,
        amount: sub.amount,
        dueDate: due,
        dueOn: dueOn,
        subscription: sub,
      ),
    );
  }
  if (missedSaving != null) {
    out.add(V3MissedStackItem.fromSaving(missedSaving));
  }
  return List<V3MissedStackItem>.unmodifiable(out);
}

/// Every missed payment on Home, in stack order. The headline counts the
/// same commitments (same evaluator, same inputs) and the same savings.
final v3HomeMissedStackProvider = Provider<List<V3MissedStackItem>>((ref) {
  final snapshot = evaluateCommitmentsDueAndMissed(
    subscriptions: ref.watch(v3FilteredSubscriptionsProvider),
    payments: ref.watch(v3FilteredCommitmentPaymentsProvider),
    now: ref.watch(homeClockNowProvider),
    timeZoneOffset: ref.watch(homeTimeZoneOffsetProvider),
    viewerRole: ref.watch(v3ViewerCommitmentRoleProvider),
    onlyMissedWhenPayableByViewer: true,
    homeCreatorId: ref.watch(v3SafeActiveHomeCreatorIdProvider),
  );
  return buildV3MissedStackItems(
    missedCommitments: snapshot.missedItems,
    missedSavings: ref.watch(v3MissedSavingItemsProvider),
  );
});
