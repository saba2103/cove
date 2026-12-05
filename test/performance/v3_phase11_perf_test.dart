// Frame-time benchmark for V3.11g item 5, on the V3.1g-fix method: every
// frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// - Home with 12 photos, the carousel running (frames across one slide);
// - the gallery with 12 thumbnails, the page push and a long-press drag;
// - the paper page with the secure flag (V3SecureScope; no platform here);
// - the Income page with a long history (36 months of raises and 40 one-time
//   incomes on top of the Today fixture).
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used (see build/reports/V3.11g.md).
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/documents/v3_paper_page.dart';
import 'package:cove/v3/home/v3_home_photos_page.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_documents_golden_test.dart' show documentsGoldenOverrides;
import '../golden/v3_home_golden_test.dart'
    show buildPopulatedHomeOverrides, createSharedHomePhotoFixture, kHomeEveningClock;
import '../helpers/fixed_home_photos.dart';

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
  print('V3_PHASE11_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File('build/v3_phase11_desktop_timings.json').writeAsStringSync(jsonEncode(_summary));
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

/// The Today income fixture with a long history.
V3MoneyFixture _longHistory() {
  final b = V3IncomeFixtures.today();
  final salary = b.incomes.firstWhere((i) => i.kind == IncomeKind.monthly.wireValue);
  final oneTime = b.incomes.firstWhere((i) => i.kind == IncomeKind.oneTime.wireValue);
  final oneTimeAmount = b.incomeAmounts.firstWhere((a) => a.incomeId == oneTime.id);
  return V3MoneyFixture(
    scenario: b.scenario,
    now: b.now,
    activeMonth: b.activeMonth,
    home: b.home,
    authUser: b.authUser,
    viewerProfile: b.viewerProfile,
    partnerProfile: b.partnerProfile,
    hasPartner: b.hasPartner,
    viewerAvatar: b.viewerAvatar,
    partnerAvatar: b.partnerAvatar,
    budgetRows: b.budgetRows,
    expenses: b.expenses,
    subscriptions: b.subscriptions,
    incomes: [
      ...b.incomes,
      for (var i = 0; i < 40; i++)
        oneTime.copyWith(
          id: 'ot_long_$i',
          name: 'Freelance job ${i + 1}',
          receivedOn: Value(
            '${2026 - (i ~/ 12)}-${(12 - i % 12).toString().padLeft(2, '0')}-1${i % 10}',
          ),
        ),
    ],
    incomeAmounts: [
      ...b.incomeAmounts,
      for (var m = 0; m < 36; m++)
        LocalIncomeAmount(
          incomeId: salary.id,
          effectiveFrom: '${2023 + m ~/ 12}-${(m % 12 + 1).toString().padLeft(2, '0')}-01',
          amount: 200000.0 + m * 1000,
        ),
      for (var i = 0; i < 40; i++) oneTimeAmount.copyWith(incomeId: 'ot_long_$i'),
    ],
    incomeReceipts: b.incomeReceipts,
  );
}

Future<void> _app(WidgetTester tester, GlobalKey boundary, GlobalKey<NavigatorState> nav, List<Override> overrides) async {
  tester.view
    ..physicalSize = const Size(411 * 2.625, 914 * 2.625)
    ..devicePixelRatio = 2.625
    ..padding = const FakeViewPadding(top: 24 * 2.625);
  addTearDown(tester.view.reset);
  await loadV3GoldenAssets(tester);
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
}

/// Pushes [page] and times the slide; then [after] (a fling by default).
Future<void> _bench(
  WidgetTester tester,
  String key,
  Widget page,
  List<Override> overrides,
  Clock clock, {
  Future<List<double>> Function(GlobalKey boundary)? after,
  String afterName = 'scroll',
}) async {
  final boundary = GlobalKey();
  final nav = GlobalKey<NavigatorState>();
  await withClock(clock, () async {
    await _app(tester, boundary, nav, overrides);
    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
    final push = await _frames(tester, boundary, 30);
    await tester.pump(const Duration(seconds: 1));
    List<double> second;
    if (after != null) {
      second = await after(boundary);
    } else {
      await tester.fling(find.byType(Scrollable).first, const Offset(0, -900), 2400);
      second = await _frames(tester, boundary, 40);
    }
    final pushStats = _stats(push);
    final secondStats = _stats(second);
    _record('${key}_push', {...pushStats, 'first_frame_ms': _r(push.first)});
    _record('${key}_$afterName', secondStats);
    expect(tester.takeException(), isNull);
    expect(pushStats['p90_ms']! as double, lessThan(16.0), reason: '$key push');
    expect(secondStats['p90_ms']! as double, lessThan(16.0), reason: '$key $afterName');
    // Leave nothing running (the carousel's timer stops with the tree).
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('V3.11g Home with 12 photos, the carousel running', (tester) async {
    final photo = await createSharedHomePhotoFixture(tester);
    await _bench(
      tester,
      'home_12_photos',
      V3Shell(selected: V3NavPlace.home, onSelect: (_) {}, onAdd: () {}, enableAutoReport: false),
      buildPopulatedHomeOverrides(couplePhoto: photo, photoCount: 12),
      kHomeEveningClock,
      afterName: 'carousel_slide',
      after: (boundary) async {
        // Up to the next slide (5 s on screen), then every frame of it.
        await tester.pump(const Duration(milliseconds: 3900));
        return _frames(tester, boundary, 40);
      },
    );
  });

  testWidgets('V3.11g the gallery with 12 thumbnails and a drag', (tester) async {
    final photo = await createSharedHomePhotoFixture(tester);
    await _bench(
      tester,
      'gallery_12',
      const V3HomePhotosPage(),
      [fixedHomePhotosOverride(fixedHomePhotos(12, image: photo))],
      kHomeEveningClock,
      afterName: 'drag',
      after: (boundary) async {
        final from = tester.getCenter(find.byKey(V3HomePhotosPage.tileKey('p0')));
        final to = tester.getCenter(find.byKey(V3HomePhotosPage.tileKey('p4')));
        final g = await tester.startGesture(from);
        await tester.pump(const Duration(milliseconds: 600)); // long press
        final out = <double>[];
        for (var i = 1; i <= 30; i++) {
          await g.moveTo(Offset.lerp(from, to, i / 30)!);
          out.addAll(await _frames(tester, boundary, 1));
        }
        await g.up();
        await tester.pumpAndSettle();
        return out;
      },
    );
  });

  testWidgets('V3.11g the paper page with the secure flag', (tester) async {
    await _bench(
      tester,
      'paper_secure',
      const V3PaperPage(paperId: 'paper_car_insurance', hasBottomNav: false),
      documentsGoldenOverrides(V3MoreFixture.today(), filesMime: 'image/png'),
      Clock.fixed(V3MoreFixture.now),
    );
  });

  testWidgets('V3.11g the Income page with a long history', (tester) async {
    final f = _longHistory();
    await _bench(tester, 'income_long_history', const V3IncomePage(), f.providerOverrides(), Clock.fixed(f.now));
  });
}
