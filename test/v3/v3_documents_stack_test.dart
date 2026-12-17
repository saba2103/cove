import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/documents/documents_copy.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_documents_stack.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart' show buildV3GoldenTheme, loadV3GoldenAssets;
import '../golden/v3_documents_golden_test.dart' show documentsGoldenOverrides, documentsNoDueFixture, kDocumentsDueDay;

// V3.19a: the Documents stack, closed (692:44177; change log 03, 76).

const String _home = V3MoreFixture.homeId;
String _f(String key) => defaultDocFolderId(_home, key);

/// Today's fixture with [folders] and [papers] in place of its own.
V3MoreFixture _with({List<LocalDocFolder>? folders, List<LocalPaper>? papers}) {
  final t = V3MoreFixture.today();
  return V3MoreFixture(
    lists: t.lists,
    items: t.items,
    moodEntries: t.moodEntries,
    goodThings: t.goodThings,
    moodAttachments: t.moodAttachments,
    folders: folders ?? t.folders,
    papers: papers ?? t.papers,
    paperVersions: t.paperVersions,
    paperFiles: t.paperFiles,
  );
}

List<LocalDocFolder> _folders(int n) => [
      for (var i = 0; i < n; i++)
        LocalDocFolder(
          id: 'doc_folder:$_home:f$i',
          homeId: _home,
          name: i.isEven ? 'Folder $i' : 'Papers from the bank and the house $i',
          sortOrder: i,
          isDefault: false,
        ),
    ];

Future<void> _pump(
  WidgetTester tester,
  List<Override> overrides, {
  Size size = const Size(393, 852),
  double textScale = 1,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: true),
          child: child!,
        ),
        home: const V3ToastHost(autoDismiss: false, child: V3DocumentsPage(hasBottomNav: false)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Rect _rect(WidgetTester tester, Key key) => tester.getRect(find.byKey(key));

/// The rects of [keys] never overlap.
void _apart(WidgetTester tester, List<Key> keys, String reason) {
  final rs = [for (final k in keys) if (find.byKey(k).evaluate().isNotEmpty) _rect(tester, k)];
  for (var i = 0; i < rs.length; i++) {
    for (var j = i + 1; j < rs.length; j++) {
      expect(rs[i].intersect(rs[j]).isEmpty || rs[i].intersect(rs[j]).width <= 0 || rs[i].intersect(rs[j]).height <= 0, isTrue,
          reason: '$reason: ${keys[i]} and ${keys[j]} touch');
    }
  }
}

void main() {
  group('V3.19a the stack', () {
    testWidgets('70 between folder tops, tab 32, count 44 from the top, last body 72', (tester) async {
      await _pump(tester, documentsGoldenOverrides(V3MoreFixture.today()));
      final ids = [for (final k in ['ids', 'insurance', 'education', 'medical', 'work', 'home', 'vehicle', 'warranties']) _f(k)];
      final tops = [for (final id in ids) _rect(tester, V3DocStack.folderKey(id)).top];
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i] - tops[i - 1], 70);
      }
      for (final id in ids) {
        final top = _rect(tester, V3DocStack.folderKey(id)).top;
        expect(_rect(tester, V3DocStack.tabKey(id)).height, 32);
        expect(_rect(tester, V3DocStack.countKey(id)).top - top, 44);
        // The name 16 from the left; the count 16 from the right.
        final folder = _rect(tester, V3DocStack.folderKey(id));
        expect(_rect(tester, V3DocStack.nameKey(id)).left - folder.left, 16);
        expect(folder.right - _rect(tester, V3DocStack.countKey(id)).right, 16);
      }
      // The stack ends with the last folder's 72 body (and its 1 px edge).
      final stack = _rect(tester, V3DocStack.stackKey);
      expect(stack.height, 7 * 70 + 32 + 72 + 1);
      // 20 page margins: the folder is 353 wide.
      expect(stack.width, 353);
      // The foot line 24 below the stack.
      expect(_rect(tester, V3DocumentsPage.footKey).top - stack.bottom, 24);
      expect(find.text("Locked with your phone's lock. You pick who sees each document."), findsOneWidget);
    });

    testWidgets('a due tab 32 high with the earliest date; none without a due paper', (tester) async {
      await _pump(tester, documentsGoldenOverrides(V3MoreFixture.today(), now: kDocumentsDueDay));
      expect(find.text('17 documents · 3 due'), findsOneWidget);
      // Insurance: car insurance 22 Nov (health is March, past 30 days).
      expect(_rect(tester, V3DocStack.dueKey(_f('insurance'))).height, 32);
      expect(
        find.descendant(of: find.byKey(V3DocStack.dueKey(_f('insurance'))), matching: find.text('22 Nov')),
        findsOneWidget,
      );
      // Warranties: the laptop (1 May, ran out) is before the fridge (14 Dec).
      expect(
        find.descendant(of: find.byKey(V3DocStack.dueKey(_f('warranties'))), matching: find.text('1 May')),
        findsOneWidget,
      );
      expect(find.text('14 Dec'), findsNothing);
      // No due paper: no tab.
      expect(find.byKey(V3DocStack.dueKey(_f('medical'))), findsNothing);
      expect(find.byKey(V3DocStack.dueKey(_f('ids'))), findsNothing);
      // The date shows nowhere else.
      expect(find.text('22 Nov'), findsOneWidget);
      // The due tab sits at the folder's right edge.
      expect(_rect(tester, V3DocStack.dueKey(_f('insurance'))).right, _rect(tester, V3DocStack.folderKey(_f('insurance'))).right);
    });

    testWidgets('the lock for a Just you paper; none for shared ones', (tester) async {
      await _pump(tester, documentsGoldenOverrides(V3MoreFixture.today()));
      for (final k in ['ids', 'insurance', 'work']) {
        expect(find.byKey(V3DocStack.lockKey(_f(k))), findsOneWidget, reason: k);
      }
      // Education's and Medical's private papers are Ancy's: Saba never sees them.
      for (final k in ['education', 'medical', 'home', 'vehicle', 'warranties']) {
        expect(find.byKey(V3DocStack.lockKey(_f(k))), findsNothing, reason: k);
      }
      expect(_rect(tester, V3DocStack.lockKey(_f('ids'))).height, 13);
    });

    testWidgets('Ancy\'s phone: Saba\'s Just you papers do not count and show no lock', (tester) async {
      await _pump(tester, documentsGoldenOverrides(V3MoreFixture.today(), viewerId: V3MoreFixture.ancyId));
      expect(find.text('16 documents · 2 due'), findsOneWidget);
      // Work holds only Saba's private offer letter.
      expect(find.descendant(of: find.byKey(V3DocStack.countKey(_f('work'))), matching: find.text('Empty')), findsOneWidget);
      expect(find.byKey(V3DocStack.lockKey(_f('work'))), findsNothing);
      // Education: Ancy's own private marksheet shows her the lock.
      expect(find.byKey(V3DocStack.lockKey(_f('education'))), findsOneWidget);
    });

    testWidgets('a folder with 0 documents says Empty; no due line in the header without due papers', (tester) async {
      final t = V3MoreFixture.today();
      final f = _with(papers: [for (final p in documentsNoDueFixture().papers) if (p.folderId != _f('home')) p]);
      await _pump(tester, documentsGoldenOverrides(f));
      expect(find.descendant(of: find.byKey(V3DocStack.countKey(_f('home'))), matching: find.text('Empty')), findsOneWidget);
      expect(find.byKey(V3DocStack.lockKey(_f('home'))), findsNothing);
      expect(find.byKey(V3DocStack.dueKey(_f('home'))), findsNothing);
      expect(find.text('${17 - 2} documents'), findsOneWidget);
      expect(t.papers.length, 19);
    });

    for (final n in [8, 12]) {
      testWidgets('$n folders stack 70 apart and scroll', (tester) async {
        final f = _with(folders: _folders(n), papers: const []);
        // One paper so the page is not day one.
        final paper = V3MoreFixture.today().papers.first.copyWith(folderId: 'doc_folder:$_home:f0');
        await _pump(tester, documentsGoldenOverrides(_with(folders: f.folders, papers: [paper])));
        for (var i = 1; i < n; i++) {
          expect(
            _rect(tester, V3DocStack.folderKey('doc_folder:$_home:f$i')).top -
                _rect(tester, V3DocStack.folderKey('doc_folder:$_home:f${i - 1}')).top,
            70,
          );
        }
        expect(_rect(tester, V3DocStack.stackKey).height, (n - 1) * 70 + 32 + 72 + 1);
        await tester.scrollUntilVisible(find.byKey(V3DocumentsPage.footKey), 200);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('200 percent on 320 x 568: one button per folder, nothing touches, names ellipsize', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, documentsGoldenOverrides(V3MoreFixture.today(), now: kDocumentsDueDay), size: const Size(320, 568), textScale: 2);
      expect(tester.takeException(), isNull);
      final ids = [for (final k in ['ids', 'insurance', 'education', 'medical', 'work', 'home', 'vehicle', 'warranties']) _f(k)];
      for (final id in ids) {
        await tester.ensureVisible(find.byKey(V3DocStack.folderKey(id)));
        await tester.pumpAndSettle();
        // In a strip: the tab, the due tab and the count do not touch.
        _apart(tester, [V3DocStack.tabKey(id), V3DocStack.dueKey(id), V3DocStack.countKey(id)], id);
        // The name and count stay inside the folder's own band.
        final folder = _rect(tester, V3DocStack.folderKey(id));
        final count = _rect(tester, V3DocStack.countKey(id));
        expect(count.left >= folder.left && count.right <= folder.right, isTrue, reason: id);
        final name = tester.renderObject<RenderParagraph>(find.byKey(V3DocStack.nameKey(id)));
        expect(name.text.style?.fontSize, 15);
        expect(name.maxLines, 1);
        expect(name.overflow, TextOverflow.ellipsis);
      }
      // Each folder's tab plus strip is taller than the 70 at 100%, so the
      // next folder starts after this one's count.
      for (var i = 1; i < ids.length; i++) {
        expect(_rect(tester, V3DocStack.folderKey(ids[i])).top, greaterThanOrEqualTo(_rect(tester, V3DocStack.countKey(ids[i - 1])).bottom));
      }
      // One button per folder, read once.
      final buttons = find.descendant(
        of: find.byKey(V3DocStack.stackKey),
        matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.button == true),
      );
      expect(buttons, findsNWidgets(8));
      await tester.ensureVisible(find.byKey(V3DocStack.folderKey(_f('insurance'))));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(buttons.at(1)),
        matchesSemantics(label: 'Insurance, 3 documents, next due 22 Nov', isButton: true, hasTapAction: true),
      );
      await tester.ensureVisible(find.byKey(V3DocStack.folderKey(_f('home'))));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(buttons.at(5)),
        matchesSemantics(label: 'Home, 2 documents', isButton: true, hasTapAction: true),
      );
      handle.dispose();
    });
  });

  group('V3.19a words', () {
    test('header count and folder labels', () {
      expect(paperStackCountLine(19, 3), '19 documents · 3 due');
      expect(paperStackCountLine(1, 0), '1 document');
      expect(const V3DocStackFolder(id: 'a', name: 'Work', papers: 0).semanticLabel, 'Work, empty');
      expect(
        V3DocStackFolder(id: 'a', name: 'IDs', papers: 1, due: DateTime(2027, 3, 4)).semanticLabel,
        'IDs, 1 document, next due 4 Mar',
      );
    });

    test('docStackFolders: earliest due, visible papers only, an extra folder for the rest', () {
      final t = V3MoreFixture.today();
      final out = docStackFolders(
        folders: t.folders,
        papers: [
          ...t.papers,
          t.papers.first.copyWith(id: 'stray', folderId: 'doc_folder:$_home:gone', visibility: 'both'),
        ],
        viewerId: V3MoreFixture.youId,
        today: kDocumentsDueDay,
        extra: (id: '__other__', name: 'Other documents'),
      );
      expect(out.map((f) => f.name).last, 'Other documents');
      final byName = {for (final f in out) f.name: f};
      expect(byName['Warranties']!.due, DateTime(2026, 5, 1));
      expect(byName['Insurance']!.due, DateTime(2026, 11, 22));
      expect(byName['IDs']!.due, isNull);
      // 21 Oct: 22 Nov is 32 days away, past the 30-day window.
      final early = docStackFolders(
        folders: t.folders,
        papers: t.papers,
        viewerId: V3MoreFixture.youId,
        today: V3MoreFixture.now,
      );
      expect(early.firstWhere((f) => f.name == 'Insurance').due, isNull);
      expect(early.firstWhere((f) => f.name == 'Vehicle').due, DateTime(2026, 10, 14));
      expect(byName['IDs']!.papers, 4);
      expect(byName['Education']!.papers, 1); // Ancy's private marksheet does not count.
      expect(byName['Other documents']!.papers, 1);
    });
  });
}
