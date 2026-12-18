// V3.21u item 2: the figures the alpha.13 real-data check compares, in a
// form that compiles on alpha.12 (9a4f75d7) and on this build, so the same
// code reads the realistic v24 phone before (alpha.12, in a temporary
// worktree) and after (this build, upgraded to v25).
// - home: every Home widget and the headline on both phones at every Phase
//   12 and Phase 17 clock (`phase20HomeWidgets`);
// - accounts: the Accounts page on both phones, both clocks, every view
//   (`phase21bCaptureAccounts`);
// - day: the headline and the Free together widget through 10 Dec, on both
//   phones (the fields alpha.12 and alpha.13 share).
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:drift/native.dart';

import '../v3/v3_phase20_release_data_test.dart' show phase20HomeWidgets;
import 'phase12_figures.dart';
import 'phase21b_accounts_capture.dart';

/// Times of day the headline and Free together are read at (10 Dec 2026, a
/// day with plans on both calendars).
final phase21bDayClocks = <DateTime>[
  for (final (h, m) in [(7, 0), (9, 30), (12, 0), (15, 0), (17, 30), (20, 0), (22, 30)])
    DateTime(2026, 12, 10, h, m),
];

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

/// The headline and the Free together widget (shared fields) at [now].
Future<Map<String, Object?>> phase21bDayAt(File file, DateTime now, bool ancy) async {
  final db = AppDatabase(NativeDatabase(file));
  final c = await phase12Container(db, now, onAncyPhone: ancy);
  c.listen(homeHeadlineProvider, (_, _) {});
  c.listen(v3FreeTogetherWidgetDataProvider, (_, _) {});
  await _settle();
  final h = c.read(homeHeadlineProvider);
  final f = c.read(v3FreeTogetherWidgetDataProvider);
  final out = <String, Object?>{
    'headline': [h.$1, h.$2],
    'free': f == null
        ? null
        : {
            'hasCalendar': f.hasCalendar,
            'weekMinutes': f.weekMinutes,
            'label': f.label,
          },
  };
  c.dispose();
  await db.close();
  return out;
}

/// Everything compared, over the closed file at [file].
Future<Map<String, Object?>> phase21bReleaseFigures(File file) async {
  final home = await phase20HomeWidgets(file);
  final db = AppDatabase(NativeDatabase(file));
  final accounts = await phase21bCaptureAccounts(db);
  await db.close();
  final day = <String, Object?>{
    for (final now in phase21bDayClocks)
      for (final ancy in [false, true])
        '${now.toIso8601String()} ${ancy ? 'ancy' : 'saba'}':
            await phase21bDayAt(file, now, ancy),
  };
  return {'home': home, 'accounts': accounts, 'day': day};
}
