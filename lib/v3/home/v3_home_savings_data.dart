import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../money/money_providers.dart';
import '../savings/saving_maths.dart';
import '../savings/saving_models.dart';
import '../savings/saving_providers.dart';

/// Home `Savings` widget data (`486:11526`, `486:11634`, `V3.6i` item 4).
///
/// [savedSoFar] is V3.6b's put in so far, the same figure as Money's
/// "Saved so far"; [savedThisMonth] is this month's SIPs ("Saved").
@immutable
class V3SavingsWidgetData {
  final double savedSoFar;
  final double savedThisMonth;

  const V3SavingsWidgetData({
    required this.savedSoFar,
    required this.savedThisMonth,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3SavingsWidgetData &&
          savingAmountInPaise(savedSoFar) ==
              savingAmountInPaise(other.savedSoFar) &&
          savingAmountInPaise(savedThisMonth) ==
              savingAmountInPaise(other.savedThisMonth);

  @override
  int get hashCode => Object.hash(
        savingAmountInPaise(savedSoFar),
        savingAmountInPaise(savedThisMonth),
      );
}

/// One goal page of the Home `Goal` widget (`486:11486`).
@immutable
class V3GoalWidgetItem {
  final String goalId;
  final String name;

  /// Put in so far (V3.6b), the centre figure in full.
  final double putIn;
  final double target;

  /// Share filled, `0..1`.
  final double progress;

  /// Share where the next SIP instalment lands, `null` without a SIP.
  final double? nextShare;

  /// "By when" value: the goal's month, else the "Done by" month at this
  /// pace, else `null` ("No date").
  final String? byWhenLabel;

  const V3GoalWidgetItem({
    required this.goalId,
    required this.name,
    required this.putIn,
    required this.target,
    required this.progress,
    required this.nextShare,
    required this.byWhenLabel,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3GoalWidgetItem &&
          goalId == other.goalId &&
          name == other.name &&
          savingAmountInPaise(putIn) == savingAmountInPaise(other.putIn) &&
          savingAmountInPaise(target) == savingAmountInPaise(other.target) &&
          progress == other.progress &&
          nextShare == other.nextShare &&
          byWhenLabel == other.byWhenLabel;

  @override
  int get hashCode => Object.hash(
        goalId,
        name,
        savingAmountInPaise(putIn),
        savingAmountInPaise(target),
        progress,
        nextShare,
        byWhenLabel,
      );
}

/// Home `Goal` widget data: every open goal, paged with `<` and `>`.
@immutable
class V3GoalWidgetData {
  final List<V3GoalWidgetItem> goals;

  V3GoalWidgetData({required List<V3GoalWidgetItem> goals})
      : goals = List<V3GoalWidgetItem>.unmodifiable(goals);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3GoalWidgetData && listEquals(goals, other.goals);

  @override
  int get hashCode => Object.hashAll(goals);
}

/// Builds one [V3GoalWidgetItem] from V3.6b's [V3GoalMaths].
V3GoalWidgetItem buildGoalWidgetItem(V3GoalMaths g) {
  final target = g.targetPaise;
  double share(int paise) =>
      target <= 0 ? 0.0 : (paise / target).clamp(0.0, 1.0).toDouble();
  final monthKey = g.goal.targetMonth ?? g.doneByMonthKey;
  return V3GoalWidgetItem(
    goalId: g.id,
    name: g.goal.name,
    putIn: paiseToSavingRupees(g.putInPaise),
    target: paiseToSavingRupees(target),
    progress: share(g.putInPaise),
    nextShare: g.everyMonthPaise > 0 && g.putInPaise < target
        ? share(g.putInPaise + g.everyMonthPaise)
        : null,
    byWhenLabel: monthKey == null ? null : formatSavingMonthFullYear(monthKey),
  );
}

/// `null` when the home has no savings records (the widget is unavailable).
final v3SavingsWidgetDataProvider = Provider<V3SavingsWidgetData?>((ref) {
  final snap = ref.watch(v3CurrentMonthSavingsProvider);
  if (!snap.hasData) return null;
  return V3SavingsWidgetData(
    savedSoFar: snap.savedSoFar,
    savedThisMonth: snap.savedThisMonth,
  );
});

/// `null` when no goal is open (the widget is unavailable).
final v3GoalWidgetDataProvider = Provider<V3GoalWidgetData?>((ref) {
  final goals = ref.watch(v3ActiveGoalsMathsProvider);
  if (goals.isEmpty) return null;
  return V3GoalWidgetData(
    goals: goals.map(buildGoalWidgetItem).toList(growable: false),
  );
});

/// The first missed by-you SIP (`V3.6f`), shown on Home in the rule 5 order
/// right after a missed payment.
final v3HomeMissedSavingProvider = Provider<V3ComingUpSipItem?>((ref) {
  final items = ref.watch(v3MissedSavingItemsProvider);
  return items.isEmpty ? null : items.first;
});
