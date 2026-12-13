// Frame-time benchmark for V3.21k item 7, on the V3.1g-fix method: every
// frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// - Home with a stack of 5 missed payments: open, swiped up and down by a
//   finger (V3.21f), then Home scrolled;
// - Spends with a month of 360 spends (half of them Ancy's, every one a Both
//   spend) and the Who spent pick on you: the All tab scrolled with the
//   halves and struck amounts (V3.21b), then the Day sheet and the Category
//   sheet opened with the other person's spends disabled (V3.21c);
// - a scrolled page with the pinned top row (V3.21d): Bills, the row drawn
//   over what slides under it;
// - the PDF export of a year (V3.21h): the build in ms (fonts, tables and
//   the PDF in its isolate), then the pop-up's frames from Export to ready.
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used.
import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/home/home_headline.dart' show homeClockNowProvider;
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:cove/v3/more/export/v3_export_sheet.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_perf_fixtures.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:cove/v3/widgets/v3_pinned_header.dart';
import 'package:cove/v3/widgets/v3_toast.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_home_golden_test.dart'
    show buildPopulatedHomeOverrides, createSharedHomePhotoFixture, kHomeEveningClock;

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
    'avg_ms': _r(s.fold<double>(0, (a, b) => a + b) / s.length),
    'over_16ms_count': s.where((v) => v >= 16.0).length,
  };
}

void _record(String key, Object value) {
  _summary[key] = value;
  // ignore: avoid_print
  print('V3_PHASE21_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File('build/v3_phase21_desktop_timings.json').writeAsStringSync(jsonEncode(_summary));
}

/// The median and tail inside a frame, the worst loose for a busy Mac
/// (check.sh retries perf three times). The same limits as Phase 20.
void _expectMove(String key, Map<String, num> s) {
  expect(s['p50_ms']! as double, lessThan(16.0), reason: key);
  expect(s['p90_ms']! as double, lessThan(25.0), reason: key);
  expect(s['worst_ms']! as double, lessThan(120.0), reason: key);
}

/// A page on the frame method: mounted at 411 x 914 @ 2.625 under a plain
/// first route, then pushed (the open), every frame timed until the
/// SceneBuilder has the scene.
class _Page {
  final WidgetTester tester;
  final GlobalKey boundary = GlobalKey();
  final GlobalKey<NavigatorState> nav = GlobalKey<NavigatorState>();
  _Page(this.tester);

  Future<void> start(List<Override> overrides, Widget home) async {
    tester.view
      ..physicalSize = const Size(411, 914) * 2.625
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await loadV3GoldenAssets(tester);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: RepaintBoundary(
          key: boundary,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(411, 914), textScaler: TextScaler.linear(1.0)),
            child: MaterialApp(
              navigatorKey: nav,
              debugShowCheckedModeBanner: false,
              theme: buildV3GoldenTheme(),
              home: V3ToastHost(child: home),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<double> frame([Duration step = const Duration(milliseconds: 16)]) async {
    final sw = Stopwatch()..start();
    await tester.pump(step);
    final layer = (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).debugLayer! as OffsetLayer;
    final builder = ui.SceneBuilder();
    layer.addToScene(builder);
    builder.build().dispose();
    return sw.elapsedMicroseconds / 1000.0;
  }

  Future<List<double>> frames(int n) async => [for (var i = 0; i < n; i++) await frame()];

  /// Frames from a tap until the page settles (at most [cap]).
  Future<List<double>> move(Future<void> Function() tap, {int cap = 200}) async {
    await tap();
    final out = <double>[];
    while (out.isEmpty || tester.binding.hasScheduledFrame) {
      out.add(await frame());
      if (out.length >= cap) break;
    }
    return out;
  }

  /// Pushes [page]: one untimed open and back (debug JIT warm-up), then the
  /// timed open.
  Future<List<double>> open(Widget page, {int cap = 200}) async {
    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
    await tester.pumpAndSettle();
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    return move(() async {
      nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
    }, cap: cap);
  }

  /// One finger: [n] frames moving [dy] each, timed with the move.
  Future<List<double>> drag(TestGesture g, double dy, int n) async {
    final out = <double>[];
    for (var i = 0; i < n; i++) {
      await g.moveBy(Offset(0, dy));
      out.add(await frame());
    }
    return out;
  }

  /// One untimed pass (debug JIT warm-up), then two timed round trips in
  /// [step] px steps from [from], never past the end.
  Future<Map<String, num>> scroll(ScrollPosition pos, String key, {double from = 0, double step = 96}) async {
    final max = pos.maxScrollExtent;
    for (var y = from; y < max; y += step) {
      pos.jumpTo(y);
      await tester.pump(const Duration(milliseconds: 16));
    }
    pos.jumpTo(from);
    await tester.pumpAndSettle();
    final steps = ((max - from) / step).ceil().clamp(1, 60);
    final out = <double>[];
    for (var t = 0; t < 2; t++) {
      for (var i = 1; i <= steps; i++) {
        pos.jumpTo((from + step * i).clamp(0.0, max));
        out.add(await frame());
      }
      for (var i = steps - 1; i >= 0; i--) {
        pos.jumpTo((from + step * i).clamp(0.0, max));
        out.add(await frame());
      }
    }
    await tester.pumpAndSettle();
    final s = {..._stats(out), 'extent_px': _r(max)};
    _record(key, s);
    _expectMove(key, s);
    return s;
  }
}

final LocalSubscription _weddingEmi = LocalSubscription(
  id: 'emi_wedding',
  homeId: 'home_golden',
  name: 'Wedding loan',
  amount: 25201,
  currency: 'INR',
  billingCycle: 'monthly',
  nextBillingDate: DateTime(2026, 10, 25),
  category: 'EMI',
  isActive: true,
  isPrivate: false,
  totalInstallments: 60,
  paidInstallments: 26,
  createdBy: 'user_priya',
  createdAt: DateTime(2026, 1, 1),
);

V3MissedStackItem _item(V3MissedStackKind kind, String name, double amount, int day) => V3MissedStackItem(
  kind: kind,
  id: '$name|2026-10-$day',
  name: name,
  amount: amount,
  dueDate: DateTime(2026, 10, day),
  dueOn: '2026-10-$day',
);

final _five = <V3MissedStackItem>[
  _item(V3MissedStackKind.emi, 'Wedding loan', 25201, 25),
  _item(V3MissedStackKind.saving, 'Gift fund', 4000, 25),
  _item(V3MissedStackKind.bill, 'Laundry', 1500, 20),
  _item(V3MissedStackKind.bill, 'Car insurance', 3600, 21),
  _item(V3MissedStackKind.bill, 'Pet daycare', 8000, 22),
];

/// A month of [count] spends in October, alternating you and Ancy, every
/// one a Both spend at 0.5, eight categories, four ways to pay.
V3SpendFixture _longMonth({int count = 360}) {
  final base = V3SpendFixtures.today();
  const categories = ['Groceries', 'Eating out', 'Fuel', 'Home', 'Pets', 'Health', 'Travel', 'Gifts'];
  const methods = ['upi', 'card', 'cash', 'bank_transfer'];
  final expenses = List<LocalExpense>.generate(count, (i) {
    final dt = DateTime(2026, 10, ((i * 30) ~/ count) + 1, 8 + (i % 12), (i * 7) % 60);
    return LocalExpense(
      id: 'p21_exp_$i',
      homeId: V3SpendFixture.homeId,
      title: 'Household spend #${i + 1}',
      amount: 145.0 + ((i % 20) * 60.0) + (i % 3 == 0 ? 0.5 : 0),
      currency: 'INR',
      paidBy: i.isEven ? V3SpendFixture.viewerUserId : V3SpendFixture.partnerUserId,
      splitRatio: 0.5,
      expenseDate: dt,
      category: categories[i % categories.length],
      paymentMethod: methods[i % methods.length],
      isTransfer: false,
      createdAt: dt,
    );
  });
  return V3SpendFixture(
    scenario: V3SpendScenario.overBudget,
    now: DateTime(2026, 10, 30, 20),
    activeMonth: '2026-10',
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: base.budgetRows,
    expenses: expenses,
    subscriptions: base.subscriptions,
  );
}

class _Locked extends PaperLockController {
  @override
  PaperLockState build() => PaperLockState.locked;
}

/// The export builder of the app, with its year's PDF made beforehand on a
/// real database (the build is timed on its own), so the pop-up's frames
/// count the page and not SQLite or the PDF isolate under the fake clock.
class _MadeBuilder extends CoveExportBuilder {
  final ExportFile file;
  _MadeBuilder(AppDatabase db, this.file)
    : super(db: db, homeId: V3MoreFixture.homeId, viewerId: V3MoreFixture.youId, now: V3MorePerfFixtures.exportNow);

  @override
  Future<int> rowCount(ExportRange range, {Set<ExportKind>? kinds}) async => 2822;

  @override
  Future<ExportFile?> make(
    ExportRange range,
    Set<ExportKind> kinds, {
    ExportFormat format = ExportFormat.csv,
    bool includePaperFiles = false,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    expect(format, ExportFormat.pdf);
    final total = kinds.length + 1;
    for (var i = 1; i <= total; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
      onProgress?.call(i, total);
    }
    return file;
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('V3.21k Home with the missed stack: open, swiped, Home scrolled', (tester) async {
    final photo = await createSharedHomePhotoFixture(tester);
    await withClock(kHomeEveningClock, () async {
      final page = _Page(tester);
      await page.start([
        ...buildPopulatedHomeOverrides(couplePhoto: photo),
        v3HomeMissedPaymentProvider.overrideWithValue(
          V3MissedPaymentCardData(oldestCommitment: _weddingEmi, dueDate: DateTime(2026, 10, 25), totalCount: 5),
        ),
        v3HomeMissedStackProvider.overrideWithValue(_five),
      ], const ColoredBox(color: Color(0xFFE8E8E8)));
      final shell = V3Shell(selected: V3NavPlace.home, onSelect: (_) {}, onAdd: () {}, enableAutoReport: false);
      final open = await page.open(shell, cap: 60);
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('home_stack_open', o);
      _expectMove('home open', o);

      final stack = find.byType(V3MissedStack);
      expect(stack, findsOneWidget);
      await tester.ensureVisible(stack);
      await tester.pumpAndSettle();
      final at = tester.getCenter(stack);
      // Warm-up swipe up and back, not counted.
      var g = await tester.startGesture(at);
      await page.drag(g, -6, 15);
      await g.up();
      await tester.pumpAndSettle();
      g = await tester.startGesture(at);
      await page.drag(g, 6, 15);
      await g.up();
      await tester.pumpAndSettle();

      g = await tester.startGesture(at);
      final up = await page.drag(g, -6, 15);
      await g.up();
      up.addAll(await page.frames(30));
      expect(find.textContaining('Gift fund'), findsOneWidget, reason: 'the next card is on top');
      g = await tester.startGesture(at);
      final down = await page.drag(g, 6, 15);
      await g.up();
      down.addAll(await page.frames(30));
      expect(find.textContaining('Wedding loan'), findsOneWidget, reason: 'the previous card is back');
      _record('home_stack_swipe_up', _stats(up));
      _record('home_stack_swipe_down', _stats(down));
      _expectMove('stack up', _stats(up));
      _expectMove('stack down', _stats(down));

      await tester.pumpAndSettle();
      final pos = tester
          .state<ScrollableState>(find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first)
          .position;
      pos.jumpTo(0);
      await tester.pumpAndSettle();
      await page.scroll(pos, 'home_stack_scroll');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('V3.21k Spends, 360 spends, the pick on you: All scrolled, the two sheets', (tester) async {
    final fixture = _longMonth();
    await withClock(Clock.fixed(fixture.now), () async {
      final page = _Page(tester);
      await page.start([
        ...fixture.providerOverrides(),
        v3SpendsWhoPickProvider.overrideWith(() => V3SpendsWhoPickNotifier(initial: V3SpendsWhoPick.viewer)),
      ], const V3SpendsPage(initialTab: V3SpendsTab.all, enableAutoCelebration: false));
      final c = ProviderScope.containerOf(tester.element(find.byKey(V3SpendsPage.pageKey)));
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.viewer);
      // Every Both spend is in your pick, at half.
      expect(c.read(v3PickedMonthRowSpendsProvider), hasLength(360));
      final pos = tester
          .state<ScrollableState>(
            find.descendant(of: find.byKey(V3SpendsPage.pageKey), matching: find.byType(Scrollable)).first,
          )
          .position;
      expect(pos.maxScrollExtent, greaterThan(5000.0));
      await page.scroll(pos, 'spends_360_pick_all_scroll', from: 720, step: 64);
      // The top row stays while the rows slide under it.
      expect(find.byType(V3PinnedHeaderSliver), findsOneWidget);

      final ctx = tester.element(find.byKey(V3SpendsPage.pageKey));
      Future<List<double>> sheet(Future<void> Function() show, Finder opened) async {
        // Warm-up open and close, then the timed open.
        unawaited(show());
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(20, 40));
        await tester.pumpAndSettle();
        page.nav.currentState!.popUntil((r) => r.isFirst);
        await tester.pumpAndSettle();
        final f = await page.move(() async => unawaited(show()), cap: 120);
        await tester.pumpAndSettle();
        expect(opened, findsWidgets);
        page.nav.currentState!.popUntil((r) => r.isFirst);
        await tester.pumpAndSettle();
        return f;
      }

      final day = await sheet(
        () => V3DaySpendSheet.show(context: ctx, date: DateTime(2026, 10, 15), monthOverride: '2026-10', followsPick: true),
        find.byKey(V3DaySpendSheet.sheetKey),
      );
      _record('spends_360_pick_day_sheet_open', _stats(day));
      _expectMove('day sheet', _stats(day));
      final cat = await sheet(
        () => V3SpendCategorySheet.show(ctx, categoryLabel: 'Groceries', monthOverride: '2026-10', followsPick: true),
        find.byKey(V3SpendCategorySheet.pageKey),
      );
      _record('spends_360_pick_category_sheet_open', _stats(cat));
      _expectMove('category sheet', _stats(cat));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('V3.21k a scrolled page with the pinned row: Bills', (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await withClock(Clock.fixed(fixture.now), () async {
      final page = _Page(tester);
      await page.start(fixture.providerOverrides(), const SizedBox.shrink());
      final open = await page.open(const V3BillsPage());
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('bills_open', o);
      _expectMove('bills open', o);
      final pos = tester
          .state<ScrollableState>(find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last)
          .position;
      final title = find.text('Bills').first;
      final y0 = tester.getTopLeft(title).dy;
      final s = await page.scroll(pos, 'bills_pinned_row_scroll', step: 48);
      expect(s['extent_px']! as double, greaterThan(0));
      pos.jumpTo(pos.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(title).dy, y0, reason: 'the title stays put');
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('V3.21k PDF export of a year: the build in ms, then the pop-up from Export to ready', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final real = CoveExportBuilder(
      db: db,
      homeId: V3MoreFixture.homeId,
      viewerId: V3MoreFixture.youId,
      now: V3MorePerfFixtures.exportNow,
      names: const {V3MoreFixture.youId: 'Saba', V3MoreFixture.ancyId: 'Ancy'},
    );
    const kinds = {ExportKind.spends, ExportKind.bills, ExportKind.savings, ExportKind.plans};
    final runs = <double>[];
    final csvRuns = <double>[];
    ExportFile? made;
    await tester.runAsync(() async {
      await V3MorePerfFixtures.insertExportYear(db);
      // The first 2 runs warm the JIT and are not counted.
      for (var run = 0; run < 7; run++) {
        final sw = Stopwatch()..start();
        made = await real.make(ExportRange.thisYear, kinds, format: ExportFormat.pdf);
        sw.stop();
        if (run >= 2) runs.add(sw.elapsedMicroseconds / 1000.0);
      }
      final csv = CoveExportBuilder(
        db: db,
        homeId: V3MoreFixture.homeId,
        viewerId: V3MoreFixture.youId,
        now: V3MorePerfFixtures.exportNow,
        pack: (e) async => packZip(e),
      );
      for (var run = 0; run < 5; run++) {
        final sw = Stopwatch()..start();
        await csv.make(ExportRange.thisYear, kinds);
        sw.stop();
        if (run >= 2) csvRuns.add(sw.elapsedMicroseconds / 1000.0);
      }
    });
    expect(made, isNotNull);
    expect(made!.name, endsWith('.pdf'));
    final rows = await tester.runAsync(() => real.rowCount(ExportRange.thisYear, kinds: kinds));
    final build = {..._stats(runs), 'pdf_bytes': made!.bytes.length, 'rows': rows!};
    _record('export_year_pdf_make_ms', build);
    _record('export_year_csv_make_ms_for_comparison', _stats(csvRuns));
    // A pop-up with a progress line, not a frame: a few seconds at most.
    expect(build['p50_ms']! as double, lessThan(8000.0));

    await withClock(Clock.fixed(V3MorePerfFixtures.exportNow), () async {
      List<Override> overrides() => [
        v3ExportBuilderProvider.overrideWithValue(_MadeBuilder(db, made!)),
        paperLockIsWebProvider.overrideWithValue(false),
        paperLockProvider.overrideWith(_Locked.new),
        homeClockNowProvider.overrideWithValue(V3MorePerfFixtures.exportNow),
      ];
      const sheet = Center(
        child: Padding(
          padding: EdgeInsets.all(V3Space.pageMargin),
          child: SingleChildScrollView(child: V3ExportSheet()),
        ),
      );
      Future<List<double>> once(_Page page) async {
        await tester.tap(find.byKey(V3ExportSheet.datesKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ExportSheet.rangeKey(ExportRange.thisYear)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ExportSheet.kindKey(ExportKind.plans)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ExportSheet.pdfKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ExportSheet.makeKey));
        final frames = <double>[];
        while (frames.length < 300 &&
            (find.byKey(V3ExportSheet.fileKey).evaluate().isEmpty || tester.binding.hasScheduledFrame)) {
          frames.add(await page.frame());
        }
        expect(find.byKey(V3ExportSheet.fileKey), findsOneWidget);
        return frames;
      }

      var page = _Page(tester);
      await page.start(overrides(), sheet);
      await once(page); // warm-up, not counted
      page = _Page(tester);
      await page.start(overrides(), sheet);
      final frames = await once(page);
      _record('export_year_pdf_popup_to_ready', _stats(frames));
      _expectMove('pdf export pop-up', _stats(frames));
      expect(tester.takeException(), isNull);
    });
  });
}
