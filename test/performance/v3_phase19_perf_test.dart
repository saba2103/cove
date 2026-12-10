// Frame-time benchmark for V3.19b item 7, on the V3.1g-fix method: every
// frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// Documents with 12 folders and 40 papers (16 in the folder that opens):
// open a folder in place, close it, open the last one, close it. Plus a
// structure check: during the move the page above the stack and the papers
// are not rebuilt (the same widgets every frame).
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used.
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_documents_stack.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:cove/v3/widgets/v3_page_header.dart';
import 'package:cove/v3/widgets/v3_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_documents_golden_test.dart' show documentsGoldenOverrides;

const String _home = V3MoreFixture.homeId;

final Map<String, Object> _summary = <String, Object>{
  'platform': 'macos_desktop_darwin_arm64_flutter_test_debug',
  'viewport': '411x914 @ 2.625 DPR',
  'note': 'desktop figure, not a phone; run beside other test runs',
};

double _r(double v) => double.parse(v.toStringAsFixed(2));

Map<String, num> _stats(List<double> samples) {
  final s = List<double>.from(samples)..sort();
  double pct(double p) => _r(s[((s.length - 1) * p).round()]);
  return {
    'frames': s.length,
    'p50_ms': pct(0.5),
    'p90_ms': pct(0.9),
    'worst_ms': _r(s.last),
    'over_16ms_count': s.where((v) => v >= 16.0).length,
  };
}

void _record(String key, Object value) {
  _summary[key] = value;
  // ignore: avoid_print
  print('V3_PHASE19_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File('build/v3_phase19_desktop_timings.json').writeAsStringSync(jsonEncode(_summary));
}

/// A move's frames: the median and tail inside a frame, the worst loose for
/// a busy Mac (check.sh retries perf three times).
void _expectMove(String key, Map<String, num> s) {
  expect(s['p50_ms']! as double, lessThan(16.0), reason: key);
  expect(s['p90_ms']! as double, lessThan(25.0), reason: key);
  expect(s['worst_ms']! as double, lessThan(120.0), reason: key);
}

/// 12 folders (the eight, then four more) and 40 papers: 16 in Insurance,
/// the rest round the others; every third ends within 30 days.
V3MoreFixture _fixture() {
  final t = V3MoreFixture.today();
  final folders = [
    ...t.folders,
    for (var i = 0; i < 4; i++)
      LocalDocFolder(
        id: 'doc_folder:$_home:extra$i',
        homeId: _home,
        name: 'More papers $i',
        sortOrder: t.folders.length + i,
        isDefault: false,
      ),
  ];
  final added = DateTime(2025, 12, 2, 10);
  final papers = [
    for (var i = 0; i < 40; i++)
      LocalPaper(
        id: 'perf_paper_$i',
        homeId: _home,
        folderId: i < 16 ? defaultDocFolderId(_home, 'insurance') : folders[i % folders.length].id,
        name: 'Paper number $i',
        ownerMemberId: V3MoreFixture.youId,
        visibility: i % 5 == 0 ? 'justOwner' : 'both',
        endsOn: i % 3 == 0 ? '2026-11-${(i % 28 + 1).toString().padLeft(2, '0')}' : '2028-01-01',
        kind: i.isEven ? 'renews' : 'ends',
        remindDaysJson: jsonEncode(const [30, 7]),
        detailsJson: jsonEncode(const <String, Object?>{}),
        createdAt: added,
        updatedAt: added,
      ),
  ];
  return V3MoreFixture(
    lists: t.lists,
    items: t.items,
    moodEntries: t.moodEntries,
    goodThings: t.goodThings,
    moodAttachments: t.moodAttachments,
    folders: folders,
    papers: papers,
    paperVersions: const [],
    paperFiles: const [],
  );
}

class _Bench {
  final WidgetTester tester;
  final GlobalKey boundary = GlobalKey();
  _Bench(this.tester);

  Future<void> start() async {
    tester.view
      ..physicalSize = const Size(411, 914) * 2.625
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await loadV3GoldenAssets(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: documentsGoldenOverrides(_fixture()),
        child: RepaintBoundary(
          key: boundary,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(411, 914), textScaler: TextScaler.linear(1.0)),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildV3GoldenTheme(),
              home: const V3ToastHost(child: V3DocumentsPage(hasBottomNav: false)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double _scene(Stopwatch sw) {
    final layer = (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).debugLayer! as OffsetLayer;
    final builder = ui.SceneBuilder();
    layer.addToScene(builder);
    builder.build().dispose();
    return sw.elapsedMicroseconds / 1000.0;
  }

  /// The move's frames, 16 ms apart, from the tap until it settles.
  Future<List<double>> move(Future<void> Function() tap) async {
    await tap();
    final out = <double>[];
    while (out.isEmpty || tester.binding.hasScheduledFrame) {
      final sw = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 16));
      out.add(_scene(sw));
      if (out.length > 200) break;
    }
    return out;
  }
}

Future<void> _tapFolder(WidgetTester tester, String id) async {
  final r = tester.getRect(find.byKey(V3DocStack.folderKey(id)));
  await tester.tapAt(Offset(r.left + 200, r.top + 50));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('V3.19b Documents (12 folders, 40 papers): open and close in place', (tester) async {
    await withClock(Clock.fixed(DateTime(2026, 10, 25, 9)), () async {
      final bench = _Bench(tester);
      await bench.start();
      final insurance = defaultDocFolderId(_home, 'insurance');
      const last = 'doc_folder:$_home:extra3';

      // One warm-up open and close (debug JIT), not counted.
      await _tapFolder(tester, insurance);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DocumentsPage.backKey));
      await tester.pumpAndSettle();

      final open = await bench.move(() => _tapFolder(tester, insurance));
      expect(find.byKey(V3DocStack.paperRowKey('perf_paper_15')), findsOneWidget);
      _record('open_insurance_16_papers', _stats(open));
      _expectMove('open', _stats(open));

      // During a move nothing above the stack, and none of the papers, is
      // rebuilt: the same widgets every frame.
      await tester.tap(find.byKey(V3DocumentsPage.backKey));
      await tester.pump();
      final header = tester.widget(find.byType(V3PageHeader));
      final papers = tester.widget(find.byType(V3DocFolderPapers));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.byType(V3DocFolderPapers).evaluate().isEmpty) break;
        expect(tester.widget(find.byType(V3PageHeader)), same(header));
        expect(tester.widget(find.byType(V3DocFolderPapers)), same(papers));
      }
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.byKey(V3DocStack.folderKey(last)), 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      final openLast = await bench.move(() => _tapFolder(tester, last));
      _record('open_last_of_12', _stats(openLast));
      _expectMove('open last', _stats(openLast));

      final close = await bench.move(() => tester.tap(find.byKey(V3DocumentsPage.backKey)));
      _record('close_last_of_12', _stats(close));
      _expectMove('close', _stats(close));
    });
  });
}
