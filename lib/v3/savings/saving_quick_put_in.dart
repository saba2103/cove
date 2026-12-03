import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart' show homeClockNowProvider;
import 'saving_celebrations.dart';
import 'saving_data.dart';
import 'saving_models.dart';
import 'saving_providers.dart';
import 'saving_reminders.dart' show savingPutInByForViewer;

/// Picks the kind for a one-time saving written without the Add sheet (a
/// report's left-over "Put it in", income's "Put some aside", `V3.6i`):
/// the kind of the goal's SIP, else the kind of the goal's latest entry, else
/// the kind of the household's latest entry, else Mutual funds.
String resolveQuickPutInKindKey({
  required String goalId,
  required Iterable<ResolvedSavingSip> sips,
  required Iterable<LocalSavingEntry> entries,
}) {
  for (final sip in sips) {
    final key = sip.kindKey;
    if (sip.goalRef == goalId && key != null && key.trim().isNotEmpty) {
      return key;
    }
  }
  LocalSavingEntry? latestForGoal;
  LocalSavingEntry? latestAny;
  for (final e in entries) {
    if (e.amount <= 0 || e.kindKey.trim().isEmpty) continue;
    if (latestAny == null || e.onDate.compareTo(latestAny.onDate) > 0) {
      latestAny = e;
    }
    if (e.goalRef == goalId &&
        (latestForGoal == null ||
            e.onDate.compareTo(latestForGoal.onDate) > 0)) {
      latestForGoal = e;
    }
  }
  return latestForGoal?.kindKey ??
      latestAny?.kindKey ??
      BuiltInSavingKind.mutualFunds.key;
}

/// Writes a one-time saving of [amount] into [goalId] dated today, put in by
/// the person who tapped, and runs the goal-reached trigger (`V3.6h`). The
/// returned result's `undo` removes both.
Future<SavingMutationResult?> putOneTimeSavingIntoGoal({
  required WidgetRef ref,
  required String goalId,
  required double amount,
  String? accountRef,
  String? note,
}) async {
  if (amount <= 0) return null;
  final now = ref.read(homeClockNowProvider);
  final today = DateTime(now.year, now.month, now.day);
  final todayKey = formatSavingDateKey(today);
  final goal = ref.read(v3GoalMathsByIdProvider(goalId));
  final before = goal?.putInPaise ?? 0;
  final role = ref.read(v3ViewerCommitmentRoleProvider);

  final res = await ref.read(savingsRepositoryProvider).addOneTimeSaving(
        kindKey: resolveQuickPutInKindKey(
          goalId: goalId,
          sips: ref.read(v3SavingSipsProvider),
          entries: ref.read(v3FilteredSavingEntriesProvider),
        ),
        amount: amount,
        onDate: todayKey,
        accountRef: accountRef,
        goalRef: goalId,
        putInBy: savingPutInByForViewer(role),
        note: note,
        nowOverride: now,
      );
  final reached = goal == null
      ? null
      : await recordSavingGoalCrossing(
          ref: ref,
          goalId: goalId,
          beforePaise: before,
          afterPaise: before + savingAmountInPaise(amount),
        );
  return SavingMutationResult(
    id: res.id,
    onUndo: () async {
      await reached?.undo();
      await res.undo();
    },
  );
}
