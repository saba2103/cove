// Frame-time benchmark for V3.14j item 6, on the V3.1g-fix method: every
// frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// - an item sheet opening and closing over Spends with 360 spends (and the
//   page under it must not rebuild on open);
// - the loan sheet (the longest item sheet), opening and scrolling;
// - the Time picker's ruler sliding;
// - a row of Categories swiped open;
// - a Delete pop-up on a low-end profile (320 x 568 @ 2.0 DPR).
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used (see build/reports/V3.14j.md).
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/pickers/v3_time_picker.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

final Map<String, Object> _summary = <String, Object>{
  'platform': 'macos_desktop_darwin_arm64_flutter_test_debug',
  'viewport': '411x914 @ 2.625 DPR (low-end: 320x568 @ 2.0 DPR)',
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

void _record(String key, Map<String, num> value) {
  _summary[key] = value;
  // ignore: avoid_print
  print('V3_PHASE14_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File(
    'build/v3_phase14_desktop_timings.json',
  ).writeAsStringSync(jsonEncode(_summary));
}

void _expectSmooth(String key, Map<String, num> stats) {
  expect(stats['p90_ms']! as double, lessThan(16.0), reason: key);
}

Future<List<double>> _frames(
  WidgetTester tester,
  GlobalKey boundary,
  int n,
) async {
  final out = <double>[];
  for (var i = 0; i < n; i++) {
    final sw = Stopwatch()..start();
    await tester.pump(const Duration(milliseconds: 16));
    final layer =
        (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary)
                .debugLayer!
            as OffsetLayer;
    final builder = ui.SceneBuilder();
    layer.addToScene(builder);
    builder.build().dispose();
    out.add(sw.elapsedMicroseconds / 1000.0);
  }
  return out;
}

Future<void> _app(
  WidgetTester tester,
  GlobalKey boundary,
  List<Override> overrides,
  Widget home, {
  Size size = const Size(411, 914),
  double dpr = 2.625,
}) async {
  tester.view
    ..physicalSize = size * dpr
    ..devicePixelRatio = dpr
    ..padding = FakeViewPadding(top: 24 * dpr);
  addTearDown(tester.view.reset);
  await loadV3GoldenAssets(tester);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          home: V3ToastHost(child: home),
        ),
      ),
    ),
  );
}

/// Every widget type that rebuilt while [body] ran.
Future<Set<String>> _rebuilt(Future<void> Function() body) async {
  final seen = <String>{};
  final old = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (e, builtOnce) =>
      seen.add(e.widget.runtimeType.toString());
  try {
    await body();
  } finally {
    debugOnRebuildDirtyWidget = old;
  }
  return seen;
}

/// Spends with [count] spends in October (as `v3_spends_all_perf_test`).
V3SpendFixture _longMonth({int count = 360}) {
  final base = V3SpendFixtures.today();
  final now = DateTime(2026, 10, 30, 20, 0);
  const categories = [
    'Groceries',
    'Eating out',
    'Fuel',
    'Home',
    'Pets',
    'Health',
    'Travel',
    'Gifts',
  ];
  const methods = ['upi', 'card', 'cash', 'bank_transfer'];
  return V3SpendFixture(
    scenario: V3SpendScenario.overBudget,
    now: now,
    activeMonth: '2026-10',
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: base.budgetRows,
    subscriptions: base.subscriptions,
    expenses: List<LocalExpense>.generate(count, (i) {
      final dt = DateTime(
        2026,
        10,
        ((i * 30) ~/ count) + 1,
        8 + (i % 12),
        (i * 7) % 60,
      );
      return LocalExpense(
        id: 'perf_exp_$i',
        homeId: V3SpendFixture.homeId,
        title: 'Household spend #${i + 1}',
        amount: 145.0 + ((i % 20) * 60.0),
        currency: 'INR',
        paidBy: i.isEven
            ? V3SpendFixture.viewerUserId
            : V3SpendFixture.partnerUserId,
        splitRatio: 0.5,
        expenseDate: dt,
        category: categories[i % categories.length],
        paymentMethod: methods[i % methods.length],
        isTransfer: false,
        createdAt: dt,
      );
    }),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('V3.14j an item sheet over 360 spends: opens without '
      'rebuilding the page, then closes', (tester) async {
    final fixture = _longMonth();
    final boundary = GlobalKey();
    await withClock(Clock.fixed(fixture.now), () async {
      await _app(
        tester,
        boundary,
        fixture.providerOverrides(),
        const V3SpendsPage(initialTab: V3SpendsTab.all),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(V3SpendsPage));
      late List<double> open;
      final rebuiltOnOpen = await _rebuilt(() async {
        V3ItemSheet.show(context, V3SpendSheet.pageById('perf_exp_5'));
        open = await _frames(tester, boundary, 30);
      });
      await tester.pumpAndSettle();
      expect(find.byKey(V3ItemSheet.closeKey), findsOneWidget);
      for (final page in [
        'V3SpendsPage',
        'V3SpendsBudgetCard',
        'V3SpendsAllTab',
        'V3SpendsDailyTab',
        'V3SpendsCategoriesTab',
      ]) {
        expect(
          rebuiltOnOpen,
          isNot(contains(page)),
          reason: '$page rebuilt when the sheet opened: $rebuiltOnOpen',
        );
      }
      await tester.tap(find.byKey(V3ItemSheet.closeKey));
      final close = await _frames(tester, boundary, 30);
      await tester.pumpAndSettle();
      expect(find.byKey(V3ItemSheet.closeKey), findsNothing);
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('spend_sheet_over_360_open', o);
      _record('spend_sheet_over_360_close', _stats(close));
      _record('spend_sheet_rebuilt_on_open', {
        'widget_types': rebuiltOnOpen.length,
      });
      expect(tester.takeException(), isNull);
      _expectSmooth('sheet open', o);
      _expectSmooth('sheet close', _stats(close));
    });
  });

  testWidgets('V3.14j the loan sheet: open and scroll', (tester) async {
    final fixture = V3CommitmentFixtures.today();
    final boundary = GlobalKey();
    await withClock(Clock.fixed(fixture.now), () async {
      await _app(
        tester,
        boundary,
        fixture.providerOverrides(),
        const ColoredBox(color: Color(0xFFE8E8E8)),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(ColoredBox).last);
      V3ItemSheet.show(context, V3LoanItem.pageById('e1'));
      final open = await _frames(tester, boundary, 30);
      await tester.pumpAndSettle();
      final scrollable = find.descendant(
        of: find.byType(V3ItemSheet),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      await tester.fling(scrollable.first, const Offset(0, -700), 2400);
      final scroll = await _frames(tester, boundary, 40);
      await tester.pumpAndSettle();
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('loan_sheet_open', o);
      _record('loan_sheet_scroll', _stats(scroll));
      expect(tester.takeException(), isNull);
      _expectSmooth('loan open', o);
      _expectSmooth('loan scroll', _stats(scroll));
    });
  });

  testWidgets('V3.14j the time ruler sliding', (tester) async {
    final boundary = GlobalKey();
    await withClock(Clock.fixed(DateTime(2026, 10, 21, 18, 30)), () async {
      await _app(
        tester,
        boundary,
        const [],
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showV3TimePicker(context, minutes: 9 * 60),
                child: const Text('Time'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Time'));
      await tester.pumpAndSettle();
      final ruler = find.byKey(V3TimePicker.rulerKey);
      expect(ruler, findsOneWidget);
      final gesture = await tester.startGesture(tester.getCenter(ruler));
      final slide = <double>[];
      for (var i = 0; i < 40; i++) {
        await gesture.moveBy(Offset(i < 20 ? -12 : 12, 0));
        slide.addAll(await _frames(tester, boundary, 1));
      }
      await gesture.up();
      final settle = await _frames(tester, boundary, 20);
      await tester.pumpAndSettle();
      _record('time_ruler_slide', _stats(slide));
      _record('time_ruler_settle', _stats(settle));
      expect(tester.takeException(), isNull);
      _expectSmooth('ruler slide', _stats(slide));
      _expectSmooth('ruler settle', _stats(settle));
    });
  });

  testWidgets('V3.14j Categories: a row swiped open', (tester) async {
    final fixture = V3SpendFixtures.today();
    final boundary = GlobalKey();
    await withClock(Clock.fixed(fixture.now), () async {
      await _app(
        tester,
        boundary,
        fixture.providerOverrides(),
        const V3CategoriesPage(),
      );
      await tester.pumpAndSettle();
      V3SwipeRow.closeAll();
      final front = find.byKey(V3SwipeRow.frontKey('Eating out'));
      await Scrollable.ensureVisible(tester.element(front), alignment: 0.3);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(tester.getCenter(front));
      final swipe = <double>[];
      for (var i = 0; i < 15; i++) {
        await gesture.moveBy(const Offset(-10, 0));
        swipe.addAll(await _frames(tester, boundary, 1));
      }
      await gesture.up();
      swipe.addAll(await _frames(tester, boundary, 20));
      await tester.pumpAndSettle();
      _record('category_swipe', _stats(swipe));
      expect(tester.takeException(), isNull);
      _expectSmooth('category swipe', _stats(swipe));
    });
  });

  testWidgets('V3.14j a Delete pop-up on a low-end profile (320 x 568)', (
    tester,
  ) async {
    final boundary = GlobalKey();
    await withClock(Clock.fixed(DateTime(2026, 10, 21, 18, 30)), () async {
      bool? yes;
      await _app(
        tester,
        boundary,
        const [],
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => yes = await V3DeleteConfirm.ask(
                  context,
                  kind: V3DeleteKind.loan,
                  name: 'Car loan',
                ),
                child: const Text('Delete'),
              ),
            ),
          ),
        ),
        size: const Size(320, 568),
        dpr: 2.0,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      final open = await _frames(tester, boundary, 24);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DeleteKind.loan.noKey));
      final close = await _frames(tester, boundary, 24);
      await tester.pumpAndSettle();
      expect(yes, isFalse);
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('popup_low_end_open', o);
      _record('popup_low_end_close', _stats(close));
      expect(tester.takeException(), isNull);
      _expectSmooth('popup open', o);
      _expectSmooth('popup close', _stats(close));
    });
  });
}
