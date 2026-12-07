import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/home/home_headline.dart' show homeClockNowProvider;
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:cove/v3/more/export/v3_export_sheet.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/time_sheets_harness.dart';
import 'golden_harness.dart';

final _now = DateTime(2026, 12, 4, 10);

class _Builder extends CoveExportBuilder {
  final int rows;
  _Builder(this.rows)
    : super(
        db: _Db.instance,
        homeId: 'home_1',
        viewerId: 'user_saba',
        now: _now,
      );
  @override
  Future<int> rowCount(ExportRange range) async => rows;
  @override
  Future<Uint8List> build(
    ExportRange range, {
    bool includePaperFiles = false,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async => Uint8List(0);
}

abstract final class _Db {
  static final AppDatabase instance = AppDatabase(NativeDatabase.memory());
}

class _Locked extends PaperLockController {
  @override
  PaperLockState build() => PaperLockState.locked;
}

/// The Export pop-up (`V3.8j`, V3.14a).
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  const widths = [Size(393, 852), Size(320, 700)];
  for (final e in {'v3_export': 12, 'v3_export_nothing': 0}.entries) {
    testWidgets(e.key, (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        e.key,
        timeSheetBackdrop(
          // V3.14a: a centred pop-up, 20 from each side.
          const Center(
            child: Padding(
              padding: EdgeInsets.all(V3Space.pageMargin),
              child: V3ExportSheet(),
            ),
          ),
        ),
        widths: widths,
        overrides: [
          v3ExportBuilderProvider.overrideWithValue(_Builder(e.value)),
          paperLockIsWebProvider.overrideWithValue(false),
          paperLockProvider.overrideWith(_Locked.new),
          homeClockNowProvider.overrideWithValue(_now),
        ],
        clock: Clock.fixed(_now),
      );
    });
  }
}
