import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/v3/documents/documents_providers.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/paper_media.dart';
import 'package:cove/v3/documents/v3_add_paper_sheet.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_folder_page.dart';
import 'package:cove/v3/documents/v3_paper_page.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/time_sheets_harness.dart';
import 'golden_harness.dart';

class _Auth extends AuthNotifier {
  final String id;
  _Auth(this.id);
  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(CoveUser(id: id, email: '$id@example.com'));
}

class _HomeId extends ActiveHomeNotifier {
  @override
  String? build() => V3MoreFixture.homeId;
}

/// The lock already open (the gate has its own tests).
class DocumentsUnlocked extends PaperLockController {
  @override
  PaperLockState build() => PaperLockState.unlocked;
}

/// Documents as one phone sees it: [viewerId] is Saba (the frames) or Ancy.
List<Override> documentsGoldenOverrides(
  V3MoreFixture f, {
  String viewerId = V3MoreFixture.youId,
}) {
  final you = viewerId == V3MoreFixture.youId;
  return [
    authProvider.overrideWith(() => _Auth(viewerId)),
    activeHomeIdProvider.overrideWith(_HomeId.new),
    homeClockNowProvider.overrideWithValue(V3MoreFixture.now),
    v3HomeHeaderProvider.overrideWithValue(
      V3HomeHeaderData(
        viewer: V3AvatarPerson(name: you ? 'Saba' : 'Ancy'),
        partner: V3AvatarPerson(name: you ? 'Ancy' : 'Saba'),
        currentUserId: viewerId,
        partnerUserId: you ? V3MoreFixture.ancyId : V3MoreFixture.youId,
      ),
    ),
    paperLockProvider.overrideWith(DocumentsUnlocked.new),
    // Ancy's phone never holds Saba's private papers (they never sync).
    v3MorePapersProvider.overrideWithValue(
      AsyncData<List<LocalPaper>>([
        for (final p in f.papers)
          if (p.visibility == 'both' || p.ownerMemberId == viewerId) p,
      ]),
    ),
    v3DocFoldersProvider.overrideWithValue(AsyncData<List<LocalDocFolder>>(f.folders)),
    v3PaperVersionsProvider.overrideWith(
      (ref, id) => Stream.value([
        for (final v in f.paperVersions)
          if (v.paperId == id) v,
      ]),
    ),
    v3PaperVersionFilesProvider.overrideWith(
      (ref, id) => Stream.value([
        for (final file in f.paperFiles)
          if (file.versionId == id) file,
      ]),
    ),
  ];
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const widths = [Size(393, 852), Size(320, 700)];
  final today = V3MoreFixture.today();
  final cases = <String, (Widget, List<Override>)>{
    // 486:33563
    'v3_documents': (const V3DocumentsPage(), documentsGoldenOverrides(today)),
    // 486:33676
    'v3_documents_insurance': (
      const V3FolderPage(folderId: 'doc_folder:${V3MoreFixture.homeId}:insurance'),
      documentsGoldenOverrides(today),
    ),
    // 486:33719
    'v3_documents_car_insurance': (
      const V3PaperPage(paperId: 'paper_car_insurance'),
      documentsGoldenOverrides(today),
    ),
    // No frame: Ancy's phone, a shared paper Saba added.
    'v3_documents_car_insurance_partner': (
      const V3PaperPage(paperId: 'paper_car_insurance'),
      documentsGoldenOverrides(today, viewerId: V3MoreFixture.ancyId),
    ),
    // 486:36175
    'v3_documents_day_one': (const V3DocumentsPage(), documentsGoldenOverrides(V3MoreFixture.dayOne())),
    // 486:33795
    'v3_documents_add_a_paper': (
      timeSheetBackdrop(
        Align(
          alignment: Alignment.bottomCenter,
          child: V3AddPaperSheet(
            initialFolderId: 'doc_folder:${V3MoreFixture.homeId}:insurance',
            initialName: 'Car insurance, 2027',
            initialBoth: true,
            initialPages: [
              PaperPick(Uint8List.fromList(utf8.encode('%PDF-1.7 placeholder')), photo: false),
            ],
          ),
        ),
      ),
      documentsGoldenOverrides(today),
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
        overrides: overrides,
        clock: Clock.fixed(V3MoreFixture.now),
      );
    });
  }
}
