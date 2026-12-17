import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/v3/documents/documents_providers.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/paper_media.dart';
import 'package:cove/v3/documents/v3_add_paper_sheet.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/time_sheets_harness.dart';
import 'golden_harness.dart';
import '../v3/paper_sheet_harness.dart';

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
  String? filesMime,
  PaperPdfRenderer? pdfRenderer,
  bool filesArrived = false,
  DateTime? now,
  PaperLockController Function()? lock,
}) {
  final you = viewerId == V3MoreFixture.youId;
  // V3.18f: the other person's files are on this phone only once they have
  // arrived; before that the phone has no file rows for them.
  final ownerOf = {for (final p in f.papers) p.id: p.ownerMemberId};
  final versionOwner = {for (final v in f.paperVersions) v.id: ownerOf[v.paperId]};
  bool here(LocalPaperFile file) =>
      filesArrived || versionOwner[file.versionId] == viewerId;
  return [
    authProvider.overrideWith(() => _Auth(viewerId)),
    activeHomeIdProvider.overrideWith(_HomeId.new),
    homeClockNowProvider.overrideWithValue(now ?? V3MoreFixture.now),
    v3HomeHeaderProvider.overrideWithValue(
      V3HomeHeaderData(
        viewer: V3AvatarPerson(name: you ? 'Saba' : 'Ancy'),
        partner: V3AvatarPerson(name: you ? 'Ancy' : 'Saba'),
        currentUserId: viewerId,
        partnerUserId: you ? V3MoreFixture.ancyId : V3MoreFixture.youId,
      ),
    ),
    paperLockProvider.overrideWith(lock ?? DocumentsUnlocked.new),
    // No PDF renderer unless a test injects one (pdfium is not in tests).
    v3PaperPdfRendererProvider.overrideWithValue(pdfRenderer),
    // V3.10f: pages decrypt to a drawn document photo.
    v3PaperFileStoreProvider.overrideWithValue(_GoldenStore()),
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
          if (file.versionId == id && here(file)) filesMime == null ? file : file.copyWith(mime: filesMime),
      ]),
    ),
  ];
}

/// V3.19a: a day when three folders have a paper due (Insurance, Vehicle,
/// Warranties), as in 692:44177.
final DateTime kDocumentsDueDay = DateTime(2026, 10, 25, 9);

/// V3.19a: today's papers with no date inside 90 days (no due tabs).
V3MoreFixture documentsNoDueFixture() {
  final t = V3MoreFixture.today();
  return V3MoreFixture(
    lists: t.lists,
    items: t.items,
    moodEntries: t.moodEntries,
    goodThings: t.goodThings,
    moodAttachments: t.moodAttachments,
    folders: t.folders,
    papers: [for (final p in t.papers) p.endsOn == null ? p : p.copyWith(endsOn: const Value('2030-01-01'))],
    paperVersions: t.paperVersions,
    paperFiles: t.paperFiles,
  );
}

/// A photo of a page: white paper, a heading bar and lines of text.
final Uint8List _pagePhoto = () {
  final i = img.Image(width: 900, height: 1200);
  img.fill(i, color: img.ColorRgb8(236, 234, 228));
  img.fillRect(i, x1: 70, y1: 60, x2: 830, y2: 1140, color: img.ColorRgb8(255, 255, 255));
  img.fillRect(i, x1: 130, y1: 130, x2: 560, y2: 175, color: img.ColorRgb8(40, 40, 40));
  for (var y = 240; y < 1080; y += 52) {
    img.fillRect(i, x1: 130, y1: y, x2: y % 3 == 0 ? 620 : 770, y2: y + 16, color: img.ColorRgb8(150, 150, 146));
  }
  return Uint8List.fromList(img.encodePng(i));
}();

class _GoldenStore implements PaperFileStore {
  @override
  Future<Uint8List> read(LocalPaperFile file, {required String homeId}) async => _pagePhoto;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A first page drawn by a fake PDF renderer.
class _GoldenPdf extends PaperPdfRenderer {
  const _GoldenPdf();
  @override
  Widget firstPage(Uint8List bytes, String id, Widget Function(Widget? page, int? pageCount) builder) =>
      builder(Image.memory(_pagePhoto, fit: BoxFit.cover), 3);
}

/// Decodes the pictures on screen before the golden is taken.
Future<void> _captureWithImages(WidgetTester tester, String path, Size size, double scale) async {
  for (var round = 0; round < 3; round++) {
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pumpAndSettle();
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const widths = [Size(393, 852), Size(320, 700)];
  final today = V3MoreFixture.today();
  final cases = <String, (Widget, List<Override>)>{
    // 692:44177 (V3.19a): the stack with due tabs; on 25 Oct car insurance
    // (22 Nov) is inside the 30 days too, so three folders carry a date.
    'v3_documents': (const V3DocumentsPage(), documentsGoldenOverrides(today, now: kDocumentsDueDay)),
    // V3.19a: the stack with no due tabs.
    'v3_documents_no_due': (const V3DocumentsPage(), documentsGoldenOverrides(documentsNoDueFixture())),
    // 692:44242 (V3.19b): Insurance open in place; on 25 Oct car insurance
    // is due soon, so it carries the black date pill.
    'v3_documents_insurance': (
      const V3DocumentsPage(initialFolderId: 'doc_folder:${V3MoreFixture.homeId}:insurance'),
      documentsGoldenOverrides(today, now: kDocumentsDueDay),
    ),
    // 486:33719
    'v3_documents_car_insurance': (
      paperSheetPreview('paper_car_insurance'),
      documentsGoldenOverrides(today),
    ),
    // No frame: Ancy's phone, a shared paper Saba added.
    'v3_documents_car_insurance_partner': (
      paperSheetPreview('paper_car_insurance'),
      documentsGoldenOverrides(today, viewerId: V3MoreFixture.ancyId),
    ),
    // V3.18f, no frame: Ancy's phone once Saba's files have arrived; the
    // paper looks like any other.
    'v3_documents_car_insurance_partner_arrived': (
      paperSheetPreview('paper_car_insurance'),
      documentsGoldenOverrides(today, viewerId: V3MoreFixture.ancyId, filesArrived: true),
    ),
    // V3.10f, no frame: a photo paper's pages on its page.
    'v3_documents_paper_photo': (
      paperSheetPreview('paper_car_insurance'),
      documentsGoldenOverrides(today, filesMime: 'image/png'),
    ),
    // V3.10f, no frame: the PDF card with its first page.
    'v3_documents_paper_pdf_preview': (
      paperSheetPreview('paper_car_insurance'),
      documentsGoldenOverrides(today, pdfRenderer: const _GoldenPdf()),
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
    // 692:46437 (V3.19d): the file viewer, page 1 of 3.
    'v3_19d_viewer': (
      const V3PaperViewerPage(
        versionId: 'paper_car_insurance_v1',
        homeId: V3MoreFixture.homeId,
        title: 'Car insurance',
      ),
      documentsGoldenOverrides(today, filesMime: 'image/png'),
    ),
    // 692:46463 (V3.19d): Add a document › Pages, three pages.
    'v3_19d_add_a_paper_pages': (
      timeSheetBackdrop(
        Align(
          alignment: Alignment.bottomCenter,
          child: V3AddPaperSheet(
            initialFolderId: 'doc_folder:${V3MoreFixture.homeId}:insurance',
            initialOnPages: true,
            initialPages: [for (var i = 0; i < 3; i++) PaperPick(_pagePhoto, photo: true)],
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
        onCapture: e.key.startsWith('v3_documents_paper_') || e.key.startsWith('v3_19d_') ? _captureWithImages : null,
      );
    });
  }
}
