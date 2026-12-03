import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:flutter_test/flutter_test.dart';

LocalSavingEntry _entry(String id, String kind, String onDate, {String? goal}) =>
    LocalSavingEntry(
      id: id,
      homeId: V3SavingsFixture.homeId,
      kindKey: kind,
      heldWith: '',
      amount: 1000,
      onDate: onDate,
      source: SavingEntrySource.oneTime.wireValue,
      goalRef: goal,
      putInBy: SavingPutInBy.both.wireValue,
      createdAt: DateTime.utc(2026, 10, 1),
      createdBy: V3SavingsFixture.viewerUserId,
    );

void main() {
  group('resolveQuickPutInKindKey (V3.6i)', () {
    test('uses the kind of the goal\'s SIP first', () {
      final fx = V3SavingsFixtures.forScenario(V3SavingsScenario.today);
      final sip = fx.resolvedSips.firstWhere(
        (s) => s.goalRef == V3SavingsFixture.emergencyGoalId && s.kindKey != null,
      );
      expect(
        resolveQuickPutInKindKey(
          goalId: V3SavingsFixture.emergencyGoalId,
          sips: fx.resolvedSips,
          entries: fx.entries,
        ),
        sip.kindKey,
      );
    });

    test('falls back to the goal\'s latest entry, then any entry, then Mutual funds', () {
      final entries = <LocalSavingEntry>[
        _entry('a', 'gold', '2026-09-01', goal: 'gx'),
        _entry('b', 'ppf', '2026-10-01', goal: 'gx'),
        _entry('c', 'nps', '2026-10-20'),
      ];
      expect(
        resolveQuickPutInKindKey(goalId: 'gx', sips: const [], entries: entries),
        'ppf',
      );
      expect(
        resolveQuickPutInKindKey(goalId: 'gy', sips: const [], entries: entries),
        'nps',
      );
      expect(
        resolveQuickPutInKindKey(goalId: 'gy', sips: const [], entries: const []),
        'mutual_funds',
      );
    });
  });
}
