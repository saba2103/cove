import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/documents/v3_add_paper_sheet.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_documents_stack.dart';
import 'package:cove/v3/documents/v3_folder_page.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart' show buildV3GoldenTheme, loadV3GoldenAssets;
import '../golden/v3_documents_golden_test.dart' show documentsGoldenOverrides, kDocumentsDueDay;

// V3.19b: a folder opens and closes in place (692:44242; change log 03, 08,
// 75; prototype `wave5.js` `dkAnimate`). The move is recorded frame by
// frame: fixed 40 ms steps, positions read from the render.

const String _home = V3MoreFixture.homeId;
String _f(String key) => defaultDocFolderId(_home, key);
final String _ids = _f('ids');
final String _insurance = _f('insurance');
final String _education = _f('education');
final String _warranties = _f('warranties');
const String _pets = 'doc_folder:$_home:pets';

List<Override> _today() => documentsGoldenOverrides(V3MoreFixture.today(), now: kDocumentsDueDay);

/// Today's fixture with an empty "Pets" folder at the end.
List<Override> _withEmpty() {
  final t = V3MoreFixture.today();
  return documentsGoldenOverrides(
    V3MoreFixture(
      lists: t.lists,
      items: t.items,
      moodEntries: t.moodEntries,
      goodThings: t.goodThings,
      moodAttachments: t.moodAttachments,
      folders: [
        ...t.folders,
        LocalDocFolder(id: _pets, homeId: _home, name: 'Pets', sortOrder: t.folders.length, isDefault: false),
      ],
      papers: t.papers,
      paperVersions: t.paperVersions,
      paperFiles: t.paperFiles,
    ),
    now: kDocumentsDueDay,
  );
}

const ValueKey<String> _openDocs = ValueKey('open_documents');
const ValueKey<String> _openFolderLink = ValueKey('open_folder_link');

/// A page with two buttons: Documents, and the Insurance deep link.
class _Start extends StatelessWidget {
  final String folderId;
  const _Start(this.folderId);

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(
          children: [
            TextButton(key: _openDocs, onPressed: () => V3DocumentsPage.push(context), child: const Text('Docs')),
            TextButton(
              key: _openFolderLink,
              onPressed: () => V3FolderPage.push(context, folderId: folderId),
              child: const Text('Link'),
            ),
          ],
        ),
      );
}

Future<void> _pump(
  WidgetTester tester,
  List<Override> overrides, {
  Widget? home,
  Size size = const Size(393, 852),
  double textScale = 1,
  bool reduceMotion = false,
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
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduceMotion,
          ),
          child: child!,
        ),
        home: V3ToastHost(
          autoDismiss: false,
          child: home ?? const V3DocumentsPage(hasBottomNav: false),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Rect _rect(WidgetTester tester, Key key) => tester.getRect(find.byKey(key));

/// The opacity painted over [key] (1 when nothing fades it).
double _opacity(WidgetTester tester, Key key) {
  var o = 1.0;
  final e = find.byKey(key).evaluate().first;
  e.visitAncestorElements((a) {
    final w = a.widget;
    if (w is Opacity) o *= w.opacity;
    if (w is V3DocStack) return false;
    return true;
  });
  return o;
}

Future<void> _tapFolder(WidgetTester tester, String id) async {
  final r = _rect(tester, V3DocStack.folderKey(id));
  await tester.tapAt(Offset(r.left + 200, r.top + 50));
}

/// The open folder, every [stepMs] from the tap until it settles.
class _Frame {
  final int ms;
  final double folderTop;
  final double stackHeight;
  final double countLeft;
  final double others;
  final double titleTop;
  _Frame(this.ms, this.folderTop, this.stackHeight, this.countLeft, this.others, this.titleTop);

  @override
  String toString() =>
      '${ms}ms top ${folderTop.toStringAsFixed(1)} height ${stackHeight.toStringAsFixed(1)} '
      'count x ${countLeft.toStringAsFixed(1)} others ${others.toStringAsFixed(2)}';
}

Future<List<_Frame>> _record(WidgetTester tester, String id, String otherId, {int stepMs = 40, int steps = 30}) async {
  final out = <_Frame>[];
  final stackTop = _rect(tester, V3DocStack.stackKey).top;
  _Frame now(int ms) => _Frame(
        ms,
        _rect(tester, V3DocStack.folderKey(id)).top - stackTop,
        _rect(tester, V3DocStack.stackKey).height,
        _rect(tester, V3DocStack.countKey(id)).left - _rect(tester, V3DocStack.folderKey(id)).left,
        find.byKey(V3DocStack.folderKey(otherId)).evaluate().isEmpty ? 0 : _opacity(tester, V3DocStack.folderKey(otherId)),
        tester.getRect(find.text('Documents')).top,
      );
  await tester.pump();
  out.add(now(0));
  for (var i = 1; i <= steps; i++) {
    await tester.pump(Duration(milliseconds: stepMs));
    out.add(now(i * stepMs));
  }
  await tester.pumpAndSettle();
  return out;
}

void main() {
  group('V3.19b open and close in place', () {
    testWidgets('open: one move, recorded frame by frame; nothing jumps', (tester) async {
      await _pump(tester, _today());
      final stack0 = _rect(tester, V3DocStack.stackKey);
      final title0 = tester.getRect(find.text('Documents'));
      final closedTop = _rect(tester, V3DocStack.folderKey(_insurance)).top - stack0.top;
      final closedCount = _rect(tester, V3DocStack.countKey(_insurance)).left - _rect(tester, V3DocStack.folderKey(_insurance)).left;
      expect(closedTop, 70);

      await _tapFolder(tester, _insurance);
      final frames = await _record(tester, _insurance, _education);
      // ignore: avoid_print
      print('V3.19b open:\n${frames.join('\n')}');

      // The first frame is the closed folder, where it was: no pop.
      expect(frames.first.folderTop, closedTop);
      expect(frames.first.stackHeight, stack0.height);
      expect(frames.first.countLeft, closedCount);
      expect(frames.first.others, 1);
      // The header never moves.
      for (final f in frames) {
        expect(f.titleTop, title0.top, reason: 'header at ${f.ms}ms');
      }
      // Every step moves on from the last: the folder only rises, the count
      // only glides left; the others are gone by 0.14 s (well before the
      // body grows over them, from 0.16 s).
      for (var i = 1; i < frames.length; i++) {
        expect(frames[i].folderTop, lessThanOrEqualTo(frames[i - 1].folderTop));
        expect(frames[i].countLeft, lessThanOrEqualTo(frames[i - 1].countLeft));
      }
      expect(frames.firstWhere((f) => f.ms >= 160).others, 0);
      // Before 0.16 s the stack keeps its height; it then grows to the sheet.
      expect(frames.firstWhere((f) => f.ms == 120).stackHeight, stack0.height);
      // At rest: the folder at the top, the count under the name (16 in).
      expect(frames.last.folderTop, 0);
      expect(frames.last.countLeft, 16);
      expect(find.byKey(V3DocStack.folderKey(_education)), findsNothing);
      expect(find.byKey(V3DocStack.dueKey(_insurance)), findsNothing, reason: 'the papers carry the date');
    });

    testWidgets('open folder: rows 68 from 76, Add a document 56, the pill for a due paper', (tester) async {
      await _pump(tester, _today());
      await _tapFolder(tester, _insurance);
      await tester.pumpAndSettle();
      final folder = _rect(tester, V3DocStack.folderKey(_insurance));
      final car = _rect(tester, V3DocStack.paperRowKey('paper_car_insurance'));
      expect(car.top - folder.top, 76);
      expect(car.height, 68);
      expect(_rect(tester, V3DocStack.paperRowKey('paper_health')).height, 68);
      final add = _rect(tester, V3DocStack.addPaperKey);
      expect(add.height, 56);
      // The folder ends 4 under Add a document, with its 1 px edge.
      expect(folder.bottom - add.bottom, 5);
      expect(_rect(tester, V3DocStack.stackKey).height, 76 + 3 * 68 + 56 + 5);
      expect(find.text('Both of you · Renews 22 Nov 2026'), findsOneWidget);
      expect(find.text('Just you · Ends 30 Jun 2051'), findsOneWidget);
      expect(find.byKey(V3DocStack.paperDueKey('paper_car_insurance')), findsOneWidget);
      expect(find.text('22 Nov'), findsOneWidget);
      expect(find.byKey(V3DocStack.paperDueKey('paper_health')), findsNothing);
      // The foot line 24 under the open folder.
      expect(_rect(tester, V3DocumentsPage.footKey).top - folder.bottom, 24);
    });

    testWidgets('close: two beats back to the V3.19a stack, recorded', (tester) async {
      await _pump(tester, _today());
      final closed = [for (final k in ['ids', 'insurance', 'education', 'warranties']) _rect(tester, V3DocStack.folderKey(_f(k)))];
      final stackH = _rect(tester, V3DocStack.stackKey).height;
      await _tapFolder(tester, _insurance);
      await tester.pumpAndSettle();
      final openH = _rect(tester, V3DocStack.stackKey).height;

      await tester.tap(find.byKey(V3DocumentsPage.backKey));
      final frames = await _record(tester, _insurance, _education);
      // ignore: avoid_print
      print('V3.19b close:\n${frames.join('\n')}');
      // Beat one (to 0.30 s): the folder stays at the top while the sheet
      // shrinks; the stack keeps its height.
      for (final f in frames.where((f) => f.ms <= 280)) {
        expect(f.folderTop, 0, reason: '${f.ms}ms');
        expect(f.stackHeight, openH, reason: '${f.ms}ms');
      }
      // Beat two: it slides home, the others come back.
      expect(frames.last.folderTop, 70);
      expect(frames.last.stackHeight, stackH);
      for (var i = 1; i < frames.length; i++) {
        expect(frames[i].folderTop, greaterThanOrEqualTo(frames[i - 1].folderTop));
      }
      final again = [for (final k in ['ids', 'insurance', 'education', 'warranties']) _rect(tester, V3DocStack.folderKey(_f(k)))];
      expect(again, closed);
      expect(find.byKey(V3DocStack.dueKey(_insurance)), findsOneWidget);
      expect(find.byKey(V3DocumentsPage.editFoldersKey), findsOneWidget);
    });

    testWidgets("a tap on the open folder's tab closes it; then another opens", (tester) async {
      await _pump(tester, _today());
      await _tapFolder(tester, _insurance);
      await tester.pumpAndSettle();
      final tab = _rect(tester, V3DocStack.folderKey(_insurance));
      await tester.tapAt(Offset(tab.left + 40, tab.top + 16));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DocStack.paperRowKey('paper_car_insurance')), findsNothing);
      expect(_rect(tester, V3DocStack.folderKey(_insurance)).top - _rect(tester, V3DocStack.stackKey).top, 70);

      await _tapFolder(tester, _warranties);
      await tester.pumpAndSettle();
      expect(find.byKey(V3DocStack.paperRowKey('paper_fridge')), findsOneWidget);
      expect(_rect(tester, V3DocStack.folderKey(_warranties)).top, _rect(tester, V3DocStack.stackKey).top);
      expect(find.byKey(V3DocStack.folderKey(_insurance)), findsNothing);
    });

    testWidgets('a quick double tap opens one folder once; taps mid-move do nothing', (tester) async {
      await _pump(tester, _today());
      await _tapFolder(tester, _ids);
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tapAt(_rect(tester, V3DocStack.stackKey).topLeft + const Offset(200, 200));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.byKey(V3DocumentsPage.backKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3DocStack.paperRowKey('paper_aadhaar')), findsOneWidget);
      expect(find.byKey(V3DocStack.folderKey(_insurance)), findsNothing);
    });

    testWidgets('an empty folder shows Add a document only', (tester) async {
      await _pump(tester, _withEmpty());
      await tester.scrollUntilVisible(find.byKey(V3DocStack.folderKey(_pets)), 200, scrollable: find.byType(Scrollable).first);
      await _tapFolder(tester, _pets);
      await tester.pumpAndSettle();
      final folder = _rect(tester, V3DocStack.folderKey(_pets));
      expect(find.text('Empty'), findsOneWidget);
      final add = _rect(tester, V3DocStack.addPaperKey);
      expect(add.top - folder.top, 76);
      expect(find.byKey(V3DocStack.paperRowKey('paper_aadhaar')), findsNothing);
      await tester.tap(find.byKey(V3DocStack.addPaperKey));
      await tester.pumpAndSettle();
      final chip = tester.widget<V3Chip>(find.byKey(V3AddPaperSheet.folderKey(_pets)));
      expect(chip.selected, isTrue);
    });

    testWidgets('the + adds to the open folder', (tester) async {
      await _pump(tester, _today());
      await _tapFolder(tester, _insurance);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DocumentsPage.plusKey));
      await tester.pumpAndSettle();
      expect(tester.widget<V3Chip>(find.byKey(V3AddPaperSheet.folderKey(_insurance))).selected, isTrue);
    });

    testWidgets('reduce motion: a cross-fade, nothing moves', (tester) async {
      await _pump(tester, _today(), reduceMotion: true);
      final stackTop = _rect(tester, V3DocStack.stackKey).top;
      await _tapFolder(tester, _insurance);
      await tester.pump();
      // The open folder is already at the top; the stack fades out over it.
      final tops = <double>[];
      for (var i = 0; i < 6; i++) {
        final f = find.byKey(V3DocStack.folderKey(_insurance));
        tops.add(tester.getRect(f.last).top - stackTop);
        await tester.pump(const Duration(milliseconds: 40));
      }
      // Each copy stays where it is: the open one at 0 throughout.
      expect(tops.every((t) => t == 0), isTrue, reason: '$tops');
      await tester.pumpAndSettle();
      expect(find.byKey(V3DocStack.paperRowKey('paper_car_insurance')), findsOneWidget);
      expect(find.byType(FadeTransition), findsWidgets);
      await tester.tap(find.byKey(V3DocumentsPage.backKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_rect(tester, V3DocStack.folderKey(_education)).top - stackTop, 140);
      await tester.pumpAndSettle();
      expect(find.byKey(V3DocStack.paperRowKey('paper_car_insurance')), findsNothing);
    });
  });

  group('V3.19b back stack', () {
    testWidgets('back from a paper lands on the open folder', (tester) async {
      await _pump(tester, _today());
      await _tapFolder(tester, _insurance);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DocStack.paperRowKey('paper_health')));
      await tester.pumpAndSettle();
      expect(find.byType(V3ItemSheet), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(V3ItemSheet), findsNothing);
      expect(find.byKey(V3DocStack.paperRowKey('paper_health')), findsOneWidget);
    });

    testWidgets('back from the open folder closes it; back again leaves Documents', (tester) async {
      await _pump(tester, _today(), home: _Start(_insurance));
      await tester.tap(find.byKey(_openDocs));
      await tester.pumpAndSettle();
      await _tapFolder(tester, _insurance);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(V3DocumentsPage), findsOneWidget);
      expect(find.byKey(V3DocStack.paperRowKey('paper_car_insurance')), findsNothing);
      expect(find.byKey(V3DocStack.folderKey(_education)), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(V3DocumentsPage), findsNothing);
      expect(find.byKey(_openDocs), findsOneWidget);
    });

    testWidgets('a deep link opens Documents with the folder open; its arrow goes back', (tester) async {
      await _pump(tester, _today(), home: _Start(_insurance));
      await tester.tap(find.byKey(_openFolderLink));
      await tester.pumpAndSettle();
      expect(find.byType(V3DocumentsPage), findsOneWidget);
      expect(find.byKey(V3DocStack.paperRowKey('paper_car_insurance')), findsOneWidget);
      expect(find.text('Documents'), findsOneWidget);
      expect(find.bySemanticsLabel('Back'), findsWidgets);
      await tester.tap(find.byKey(V3DocumentsPage.backKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3DocumentsPage), findsNothing);
      expect(find.byKey(_openFolderLink), findsOneWidget);
    });
  });

  group('V3.19b accessibility', () {
    testWidgets('focus on the name, "Close Insurance", papers as one sentence', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _today());
      await _tapFolder(tester, _insurance);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Close Insurance'), findsOneWidget);
      expect(find.bySemanticsLabel('Car insurance, both of you, renews 22 Nov 2026, due soon'), findsOneWidget);
      expect(find.bySemanticsLabel('Term life cover, just you, ends 30 Jun 2051'), findsOneWidget);
      expect(find.bySemanticsLabel('Add a document'), findsWidgets);
      final name = tester.getSemantics(find.bySemanticsLabel('Insurance, 3 documents'));
      expect(name.flagsCollection.isHeader, isTrue);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'documents_open_folder_name');
      handle.dispose();
    });

    testWidgets('200% on 320 x 568: rows grow, nothing overlaps, the pill moves under', (tester) async {
      await _pump(tester, _today(), size: const Size(320, 568), textScale: 2);
      await _tapFolder(tester, _insurance);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final car = find.byKey(V3DocStack.paperRowKey('paper_car_insurance'));
      final pill = _rect(tester, V3DocStack.paperDueKey('paper_car_insurance'));
      expect(tester.getRect(car).contains(pill.center), isTrue);
      // The pill sits under the name, not beside it.
      expect(pill.top, greaterThan(tester.getRect(find.text('Car insurance')).bottom));
      final rows = [
        for (final id in ['paper_car_insurance', 'paper_health', 'paper_term_life'])
          _rect(tester, V3DocStack.paperRowKey(id)),
      ];
      for (var i = 1; i < rows.length; i++) {
        expect(rows[i].top, greaterThanOrEqualTo(rows[i - 1].bottom));
        expect(rows[i].height, greaterThanOrEqualTo(68));
      }
    });
  });

  group('V3.19b one controller', () {
    testWidgets('the papers are built once per move, not every frame', (tester) async {
      await _pump(tester, _today());
      await _tapFolder(tester, _insurance);
      await tester.pump();
      // The same widget every frame: Flutter does not rebuild it, and the
      // page above the stack is not rebuilt either.
      final papers = tester.widget(find.byType(V3DocFolderPapers));
      final header = tester.widget(find.byType(V3PageHeader));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        expect(tester.widget(find.byType(V3DocFolderPapers)), same(papers));
        expect(tester.widget(find.byType(V3PageHeader)), same(header));
      }
      await tester.pumpAndSettle();
    });
  });
}
