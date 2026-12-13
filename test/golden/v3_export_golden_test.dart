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
  Future<int> rowCount(ExportRange range, {Set<ExportKind>? kinds}) async =>
      rows;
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

/// The Export pop-up (`V3.8j`, V3.14a) in the four states of its frames
/// (`692:47382`, `692:47418`, `692:47434`, `692:47448`; V3.20f).
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  const widths = [Size(393, 852), Size(320, 700)];
  final file = ExportFile(
    'cove-dec-2026.csv',
    Uint8List(48 * 1024),
    'text/csv',
  );
  final pdf = ExportFile(
    'cove-dec-2026.pdf',
    Uint8List(48 * 1024),
    'application/pdf',
  );
  final cases = <String, (ExportStage, ExportFile?, ExportFormat)>{
    'v3_export': (ExportStage.form, null, ExportFormat.csv),
    'v3_export_ready': (ExportStage.ready, file, ExportFormat.csv),
    'v3_export_failed': (ExportStage.failed, null, ExportFormat.csv),
    'v3_export_empty': (ExportStage.empty, null, ExportFormat.csv),
    // V3.21h, NO-FRAME: PDF picked, and its ready state.
    'v3_export_pdf': (ExportStage.form, null, ExportFormat.pdf),
    'v3_export_pdf_ready': (ExportStage.ready, pdf, ExportFormat.pdf),
  };
  for (final e in cases.entries) {
    testWidgets(e.key, (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        e.key,
        timeSheetBackdrop(
          // V3.14a: a centred pop-up, 20 from each side.
          Center(
            child: Padding(
              padding: const EdgeInsets.all(V3Space.pageMargin),
              child: V3ExportSheet(
                initialStage: e.value.$1,
                initialFile: e.value.$2,
                initialFormat: e.value.$3,
              ),
            ),
          ),
        ),
        widths: widths,
        overrides: [
          v3ExportBuilderProvider.overrideWithValue(_Builder(12)),
          paperLockIsWebProvider.overrideWithValue(false),
          paperLockProvider.overrideWith(_Locked.new),
          homeClockNowProvider.overrideWithValue(_now),
        ],
        clock: Clock.fixed(_now),
      );
    });
  }
}
