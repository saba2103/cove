import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_edit_folders_page.dart';
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/paper_sheet_harness.dart';
import 'golden_harness.dart';
import 'v3_documents_golden_test.dart' show documentsGoldenOverrides;

/// The lock held in one state; Unlock does nothing (the gate's own tests
/// cover the prompt).
class _Held extends PaperLockController {
  final PaperLockState held;
  _Held(this.held);
  @override
  PaperLockState build() => held;
  @override
  Future<bool> unlock() async => false;
}

/// The day after car insurance ran out (22 Nov 2026).
final DateTime _afterRanOut = DateTime(2026, 11, 25, 9);

/// Today's fixture with car insurance changed by [paper] and two earlier
/// versions when [earlier] (692:46904: the 2025 and 2024 policies).
V3MoreFixture _fixture({LocalPaper Function(LocalPaper)? paper, bool earlier = false}) {
  final t = V3MoreFixture.today();
  const id = 'paper_car_insurance';
  return V3MoreFixture(
    lists: t.lists,
    items: t.items,
    moodEntries: t.moodEntries,
    goodThings: t.goodThings,
    moodAttachments: t.moodAttachments,
    folders: t.folders,
    papers: [for (final p in t.papers) p.id == id && paper != null ? paper(p) : p],
    paperVersions: [
      ...t.paperVersions,
      if (earlier) ...[
        LocalPaperVersion(id: '${id}_v2025', paperId: id, isCurrent: false, addedAt: DateTime(2024, 11, 20), endsOn: '2025-11-22'),
        LocalPaperVersion(id: '${id}_v2024', paperId: id, isCurrent: false, addedAt: DateTime(2023, 11, 20), endsOn: '2024-11-22'),
      ],
    ],
    paperFiles: [
      ...t.paperFiles,
      if (earlier)
        for (final (v, n) in [('2025', 3), ('2024', 2)])
          for (var p = 1; p <= n; p++)
            LocalPaperFile(
              id: '${id}_v${v}_p$p',
              versionId: '${id}_v$v',
              position: p,
              localPath: 'papers/${id}_v${v}_p$p.enc',
              bytes: 240000,
              mime: 'application/pdf',
            ),
    ],
  );
}

/// V3.19c goldens at 393 and 320: Locked (692:46619), No screen lock
/// (692:46691), Edit folders (692:46528), Car insurance ran out with its
/// file on Ancy's phone (692:46763), the same on the phone that holds it,
/// and earlier versions (692:46904).
void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const widths = [Size(393, 852), Size(320, 568)];
  final today = V3MoreFixture.today();
  List<Override> held(PaperLockState s) => documentsGoldenOverrides(today, lock: () => _Held(s));

  final cases = <String, (Widget, List<Override>)>{
    'v3_19c_locked': (const V3DocumentsPage(), held(PaperLockState.locked)),
    'v3_19c_no_screen_lock': (const V3DocumentsPage(), held(PaperLockState.noScreenLock)),
    'v3_19c_edit_folders': (const V3EditFoldersPage(), documentsGoldenOverrides(today)),
    // Saba's phone; Ancy added it, so the file is on hers.
    'v3_19c_ran_out_other_phone': (
      paperSheetPreview('paper_car_insurance', name: 'Car insurance'),
      documentsGoldenOverrides(
        _fixture(paper: (p) => p.copyWith(ownerMemberId: V3MoreFixture.ancyId)),
        now: _afterRanOut,
      ),
    ),
    // NO-FRAME variant: ran out on the phone that holds it (the button).
    'v3_19c_ran_out_mine': (
      paperSheetPreview('paper_car_insurance', name: 'Car insurance'),
      documentsGoldenOverrides(today, now: _afterRanOut),
    ),
    'v3_19c_earlier_versions': (
      paperSheetPreview('paper_car_insurance', name: 'Car insurance'),
      documentsGoldenOverrides(_fixture(earlier: true)),
    ),
  };
  for (final e in cases.entries) {
    testWidgets(e.key, (tester) async {
      final (page, overrides) = e.value;
      await v3ScreenGoldenMatrix(
        tester,
        e.key,
        page,
        widths: widths,
        textScales: const [1.0],
        overrides: overrides,
        clock: Clock.fixed(V3MoreFixture.now),
        // Earlier versions sit under Details: scroll them into view.
        onCapture: e.key == 'v3_19c_earlier_versions'
            ? (t, path, _, _) async {
                await t.ensureVisible(find.byKey(V3PaperView.renewLineKey));
                await t.pumpAndSettle();
                await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
              }
            : null,
      );
    });
  }
}
