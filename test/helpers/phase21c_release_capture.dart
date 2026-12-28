// V3.21ad item 2: the figures the alpha.14 real-data check compares, in a
// form that compiles on alpha.13 (3c5f4e5c) and on this build, so the same
// code reads the realistic v25 phone before (alpha.13, in a temporary
// worktree) and after (this build).
// - release: V3.21u's figures (Home's widgets and the headline at every
//   Phase 12 and Phase 17 clock, the Accounts page, the headline and Free
//   together through 10 Dec), `phase21bReleaseFigures`;
// - missed: the missed stack (kind, id, name, amount, due day, in order) on
//   both phones at the same clocks.
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:drift/native.dart';

import 'phase12_figures.dart';
import 'phase17_figures.dart' show p17Clocks;
import 'phase21b_release_capture.dart';

/// The missed stack on both phones at every Phase 12 and Phase 17 clock and
/// through 10 Dec.
Future<Map<String, Object?>> phase21cMissedStack(File file) async {
  final out = <String, Object?>{};
  for (final now in [...p12Clocks, ...p17Clocks, ...phase21bDayClocks]) {
    for (final ancy in [false, true]) {
      final db = AppDatabase(NativeDatabase(file));
      final c = await phase12Container(db, now, onAncyPhone: ancy);
      c.listen(v3HomeMissedStackProvider, (_, _) {});
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      out['${now.toIso8601String()} ${ancy ? 'ancy' : 'saba'}'] = [
        for (final m in c.read(v3HomeMissedStackProvider))
          {
            'kind': m.kind.name,
            'id': m.id,
            'name': m.name,
            'amount': (m.amount * 100).round(),
            'dueOn': m.dueOn,
          },
      ];
      c.dispose();
      await db.close();
    }
  }
  return out;
}

/// Everything compared, over the closed file at [file].
Future<Map<String, Object?>> phase21cReleaseFigures(File file) async => {
  'release': await phase21bReleaseFigures(file),
  'missed': await phase21cMissedStack(file),
};
