import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../home/v3_home_data.dart';
import '../pickers/v3_choice_pickers.dart';
import '../widgets/v3_avatar_stack.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_providers.dart';

// The savings side of the V3.14i pickers: Who puts in, Which fund and Goal
// from the household's records.

V3WhoPick whoPickOfPutInBy(SavingPutInBy w) => switch (w) {
  SavingPutInBy.you => V3WhoPick.you,
  SavingPutInBy.ancy => V3WhoPick.partner,
  SavingPutInBy.both => V3WhoPick.both,
};

SavingPutInBy putInByOfWhoPick(V3WhoPick w) => switch (w) {
  V3WhoPick.you => SavingPutInBy.you,
  V3WhoPick.partner => SavingPutInBy.ancy,
  V3WhoPick.both => SavingPutInBy.both,
};

/// Who puts in, with the photos from Home's header. With no partner there
/// is nothing to pick: it is you.
Future<SavingPutInBy?> pickSavingWhoPutsIn(
  BuildContext context,
  WidgetRef ref, {
  required SavingPutInBy current,
  required bool hasPartner,
  required String partnerName,
  num? amount,
  bool monthly = false,
}) async {
  if (!hasPartner) return SavingPutInBy.you;
  final header = ref.read(v3HomeHeaderProvider);
  final picked = await showV3WhoPutsInPicker(
    context,
    current: whoPickOfPutInBy(current),
    you: header.viewer,
    partner:
        header.partner ??
        V3AvatarPerson(name: partnerName.trim().isEmpty ? 'Ancy' : partnerName),
    amount: amount,
    monthly: monthly,
  );
  return picked == null ? null : putInByOfWhoPick(picked);
}

/// The fund names already in Cove (on SIPs), in the order first used, with
/// [current] kept.
List<String> savingFundNames(WidgetRef ref, {String? current}) {
  final names = <String>[];
  final seen = <String>{};
  for (final s in ref.read(v3SavingSipsProvider)) {
    final n = s.fundName.trim();
    if (n.isNotEmpty && seen.add(n.toLowerCase())) names.add(n);
  }
  final c = current?.trim() ?? '';
  if (c.isNotEmpty && seen.add(c.toLowerCase())) names.add(c);
  return names;
}

/// The Goal picker's rows for [goals]: how far along each is, when it is
/// done or when it starts.
List<V3GoalOption> savingGoalOptions(
  List<LocalSavingGoal> goals,
  List<V3GoalMaths> models,
) {
  final byId = {for (final m in models) m.id: m};
  return [
    for (final g in goals)
      () {
        final m = byId[g.id];
        if (m == null) {
          return V3GoalOption(
            id: g.id,
            name: g.name,
            putIn: 0,
            target: g.targetAmount,
          );
        }
        final started = m.putInPaise > 0;
        return V3GoalOption(
          id: g.id,
          name: g.name,
          putIn: m.putIn,
          target: m.targetAmount,
          when: started ? m.doneByLabel : (m.startsLabel ?? m.doneByLabel),
          started: started,
        );
      }(),
  ];
}

/// The Goal picker for [goals] (the live read models give the progress).
Future<V3GoalPick?> pickSavingGoal(
  BuildContext context,
  WidgetRef ref, {
  required List<LocalSavingGoal> goals,
  required String? current,
  bool canCreate = false,
}) => showV3GoalPicker(
  context,
  goals: savingGoalOptions(goals, ref.read(v3GoalsMathsProvider)),
  current: current,
  canCreate: canCreate,
);
