// Frame-time benchmark for V3.10i item 6, on the V3.1g-fix method: every
// frame of a page push (MaterialPageRoute slide) and of a scroll fling, timed
// with the SceneBuilder, at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// Pages: Home with the shared photo, Categories with 40 categories, a paper
// with a 10 page photo file, Spends and Loans with the Back row and the status
// bar cover.
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. The device run is integration_test/v3_phase10_perf_test.dart.
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/v3_paper_page.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_documents_golden_test.dart' show documentsGoldenOverrides;
import 'v3_phase10_scenarios.dart';
import '../golden/v3_home_golden_test.dart'
    show buildPopulatedHomeOverrides, createSharedHomePhotoFixture, kHomeEveningClock;

final Map<String, Object> _summary = <String, Object>{
  'platform': 'macos_desktop_darwin_arm64_flutter_test_debug',
  'viewport': '411x914 @ 2.625 DPR',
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
  print('V3_PHASE10_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File('build/v3_phase10_desktop_timings.json').writeAsStringSync(jsonEncode(_summary));
}

Future<List<double>> _frames(WidgetTester tester, GlobalKey boundary, int n) async {
  final out = <double>[];
  for (var i = 0; i < n; i++) {
    final sw = Stopwatch()..start();
    await tester.pump(const Duration(milliseconds: 16));
    final layer = (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).debugLayer! as OffsetLayer;
    final builder = ui.SceneBuilder();
    layer.addToScene(builder);
    builder.build().dispose();
    out.add(sw.elapsedMicroseconds / 1000.0);
  }
  return out;
}

/// Pushes [page], times the slide, then flings its list and times the scroll.
Future<void> _bench(
  WidgetTester tester,
  String key,
  Widget page,
  List<Override> overrides,
  Clock clock, {
  Finder? shows,
}) async {
  tester.view
    ..physicalSize = const Size(411 * 2.625, 914 * 2.625)
    ..devicePixelRatio = 2.625
    // A status bar, so the cover strip is drawn while the page scrolls.
    ..padding = const FakeViewPadding(top: 24 * 2.625);
  addTearDown(tester.view.reset);
  await loadV3GoldenAssets(tester);

  final boundary = GlobalKey();
  final nav = GlobalKey<NavigatorState>();
  await withClock(clock, () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            navigatorKey: nav,
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            home: const ColoredBox(color: Color(0xFFE8E8E8)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
    final push = await _frames(tester, boundary, 30);
    await tester.pumpAndSettle();
    if (shows != null) expect(shows, findsWidgets, reason: key);

    final list = find.byType(Scrollable).first;
    await tester.fling(list, const Offset(0, -900), 2400);
    final scroll = await _frames(tester, boundary, 40);
    await tester.pumpAndSettle();

    final pushStats = _stats(push);
    final scrollStats = _stats(scroll);
    _record('${key}_push', {...pushStats, 'first_frame_ms': _r(push.first)});
    _record('${key}_scroll', scrollStats);
    expect(tester.takeException(), isNull);
    expect(pushStats['p90_ms']! as double, lessThan(16.0), reason: '$key push');
    expect(scrollStats['p90_ms']! as double, lessThan(16.0), reason: '$key scroll');
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3CategorySettingsNotifier.resetTestState();
  });

  testWidgets('V3.10i Home with the shared photo', (tester) async {
    final photo = await createSharedHomePhotoFixture(tester);
    await _bench(
      tester,
      'home_shared_photo',
      V3Shell(selected: V3NavPlace.home, onSelect: (_) {}, onAdd: () {}, enableAutoReport: false),
      buildPopulatedHomeOverrides(couplePhoto: photo),
      kHomeEveningClock,
    );
  });

  testWidgets('V3.10i Categories with 40 categories', (tester) async {
    final f = V3SpendFixtures.today();
    await _bench(
      tester,
      'categories_40',
      const V3CategoriesPage(),
      [...f.providerOverrides(), v3CategorySettingsProvider.overrideWith(V3FortyCategories.new)],
      Clock.fixed(f.now),
      shows: find.text('Category 1'),
    );
  });

  testWidgets('V3.10i a paper with a 10 page file', (tester) async {
    await _bench(
      tester,
      'paper_10_pages',
      const V3PaperPage(paperId: 'paper_car_insurance', hasBottomNav: false),
      documentsGoldenOverrides(v3PaperWithTenPages(), filesMime: 'image/png'),
      Clock.fixed(V3MoreFixture.now),
      shows: find.bySemanticsLabel(RegExp('page 1 of 10')),
    );
  });

  testWidgets('V3.10i Spends with Back and the status bar cover', (tester) async {
    final f = V3SpendFixtures.today();
    await _bench(tester, 'spends', const V3SpendsPage(), f.providerOverrides(), Clock.fixed(f.now));
  });

  testWidgets('V3.10i Loans with Back and the status bar cover', (tester) async {
    final f = V3CommitmentFixtures.today();
    await _bench(tester, 'loans', const V3LoansPage(), f.providerOverrides(), Clock.fixed(f.now));
  });
}
