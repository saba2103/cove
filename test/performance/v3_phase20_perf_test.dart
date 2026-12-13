// Frame-time benchmark for V3.20j item 6, on the V3.1g-fix method: every
// frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// Home open and scrolled, Profile open and scrolled, Invite your partner
// with the code changing every 10 seconds for a (fake) minute, Activity
// with 90 days and the Export of a year (the build in ms, then the pop-up's
// frames from Export to ready).
// On the Invite page, beside the frames, what can be counted: the widgets
// rebuilt in each 10-second window and between the second steps, the
// elements in the tree, the live timers, the open request listeners and the
// open codes. None of them may grow over the minute.
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used.
import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_sync_tick.dart';
import 'package:cove/features/activity/activity_models.dart';
import 'package:cove/features/home/home_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/pairing_relay.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/home/home_headline.dart' show homeClockNowProvider;
import 'package:cove/v3/joining/v3_code_widgets.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:cove/v3/more/export/v3_export_sheet.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_perf_fixtures.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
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
import '../golden/v3_profile_golden_test.dart' show kProfileNow, profileOverrides;
import '../v3/joining_harness.dart';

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
  print('V3_PHASE20_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File('build/v3_phase20_desktop_timings.json').writeAsStringSync(jsonEncode(_summary));
}

/// The median and tail inside a frame, the worst loose for a busy Mac
/// (check.sh retries perf three times). The same limits as Phase 19.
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

  ScrollPosition position() => tester
      .state<ScrollableState>(
        find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
      )
      .position;

  /// One untimed pass (debug JIT warm-up), then two timed round trips in
  /// 96 px steps, never past the end.
  Future<Map<String, num>> scroll(String key) async {
    final pos = position();
    final max = pos.maxScrollExtent;
    for (var y = 0.0; y < max; y += 96.0) {
      pos.jumpTo(y);
      await tester.pump(const Duration(milliseconds: 16));
    }
    pos.jumpTo(0);
    await tester.pumpAndSettle();
    final steps = (max / 96.0).ceil().clamp(1, 60);
    final out = <double>[];
    for (var t = 0; t < 2; t++) {
      for (var i = 1; i <= steps; i++) {
        pos.jumpTo((96.0 * i).clamp(0.0, max));
        out.add(await frame());
      }
      for (var i = steps - 1; i >= 0; i--) {
        pos.jumpTo((96.0 * i).clamp(0.0, max));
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

/// 90 days of Activity, six a day, both people, every kind the page words.
List<FormattedActivityItem> _ninetyDays(DateTime now) {
  const kinds = <(String, Map<String, dynamic>, String)>[
    ('expense_logged', {'title': 'Groceries', 'category': 'Groceries', 'amount': 1840, 'currency': 'INR'}, ''),
    ('commitment_payment_updated', {}, 'ticked Rent paid'),
    ('calendar_event_updated', {}, 'moved Movie night'),
    ('expense_logged', {'title': 'Toit', 'category': 'Eating out', 'amount': 2491}, ''),
    ('habit_checked_in', {}, 'ticked Walk'),
    ('list_item_added', {}, 'added Milk'),
  ];
  return [
    for (var d = 0; d < 90; d++)
      for (var i = 0; i < kinds.length; i++)
        FormattedActivityItem(
          id: 'act_${d}_$i',
          homeId: 'home_profile',
          actorId: i.isEven ? 'user_saba' : 'user_ancy',
          actorName: i.isEven ? 'You' : 'Ancy',
          actionText: kinds[i].$3,
          eventType: kinds[i].$1,
          module: ActivityModule.all,
          icon: Icons.circle,
          timestamp: now.subtract(Duration(days: d, hours: i * 2)),
          timeAgo: '',
          syncStatus: CoveSyncStatus.syncedToPartner,
          isPrivate: false,
          isLocalActor: i.isEven,
          rawPayload: kinds[i].$2,
        ),
  ];
}

/// The fake home controller of the Joining tests, counting the request
/// listeners the Invite page holds open.
class _Listeners {
  int live = 0;
  int opened = 0;
}

class _CountingController extends FakeHomeController {
  final _Listeners count;
  _CountingController(super.ref, super.script, this.count);

  @override
  Stream<List<PairingRequestRecord>> watchPendingRequestsForCode(String code) {
    final c = StreamController<List<PairingRequestRecord>>(
      onListen: () {
        count.live++;
        count.opened++;
      },
    );
    c.onCancel = () {
      count.live--;
      return c.close();
    };
    return c.stream;
  }
}

/// The export builder of the app, with its year's file made beforehand on a
/// real database (the build is timed on its own), so the pop-up's frames
/// count the page and not SQLite under the fake clock.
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
    final total = kinds.expand((k) => k.files).length + 1;
    for (var i = 1; i <= total; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
      onProgress?.call(i, total);
    }
    return file;
  }
}

class _Locked extends PaperLockController {
  @override
  PaperLockState build() => PaperLockState.locked;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{'cove_quiet_hours_on_v1': true});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('V3.20j Home: open and scrolled', (tester) async {
    final photo = await createSharedHomePhotoFixture(tester);
    await withClock(kHomeEveningClock, () async {
      final page = _Page(tester);
      await page.start(
        buildPopulatedHomeOverrides(couplePhoto: photo),
        const ColoredBox(color: Color(0xFFE8E8E8)),
      );
      final shell = V3Shell(selected: V3NavPlace.home, onSelect: (_) {}, onAdd: () {}, enableAutoReport: false);
      final open = await page.open(shell, cap: 60);
      expect(find.text('BILLS'), findsOneWidget);
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('home_open', o);
      _expectMove('home open', o);
      await page.scroll('home_scroll');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('V3.20j Profile: open and scrolled', (tester) async {
    await withClock(Clock.fixed(kProfileNow), () async {
      final page = _Page(tester);
      await page.start(profileOverrides(), const SizedBox.shrink());
      final open = await page.open(const V3ProfilePage());
      expect(find.byType(V3ProfilePage), findsOneWidget);
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('profile_open', o);
      _expectMove('profile open', o);
      await page.scroll('profile_scroll');
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('V3.20j Activity with 90 days: open and scrolled', (tester) async {
    await withClock(Clock.fixed(kProfileNow), () async {
      final items = _ninetyDays(kProfileNow);
      expect(items, hasLength(540));
      final page = _Page(tester);
      await page.start([
        ...profileOverrides(),
        v3ActivityItemsProvider.overrideWith((ref) => Stream.value(items)),
      ], const SizedBox.shrink());
      final open = await page.open(const V3ActivityPage());
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('activity_90_days_open', o);
      _expectMove('activity open', o);
      final s = await page.scroll('activity_90_days_scroll');
      expect(s['extent_px']! as double, greaterThan(914.0));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('V3.20j Export of a year: the build in ms, then the pop-up from Export to ready', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final real = CoveExportBuilder(
      db: db,
      homeId: V3MoreFixture.homeId,
      viewerId: V3MoreFixture.youId,
      now: V3MorePerfFixtures.exportNow,
      names: const {V3MoreFixture.youId: 'Saba', V3MoreFixture.ancyId: 'Ancy'},
      pack: (e) async => packZip(e),
    );
    const kinds = {ExportKind.spends, ExportKind.bills, ExportKind.savings, ExportKind.plans};
    final runs = <double>[];
    ExportFile? made;
    await tester.runAsync(() async {
      await V3MorePerfFixtures.insertExportYear(db);
      // The first 3 runs warm the JIT and are not counted.
      for (var run = 0; run < 13; run++) {
        final sw = Stopwatch()..start();
        made = await real.make(ExportRange.thisYear, kinds);
        sw.stop();
        if (run >= 3) runs.add(sw.elapsedMicroseconds / 1000.0);
      }
    });
    expect(made, isNotNull);
    expect(made!.name, endsWith('.zip'));
    final build = {..._stats(runs), 'zip_bytes': made!.bytes.length};
    _record('export_year_make_ms', build);
    // A pop-up with a progress line, not a frame: well under a second.
    expect(build['p50_ms']! as double, lessThan(1000.0));

    await withClock(Clock.fixed(V3MorePerfFixtures.exportNow), () async {
      var page = _Page(tester);
      await page.start(
        [
          v3ExportBuilderProvider.overrideWithValue(_MadeBuilder(db, made!)),
          paperLockIsWebProvider.overrideWithValue(false),
          paperLockProvider.overrideWith(_Locked.new),
          homeClockNowProvider.overrideWithValue(V3MorePerfFixtures.exportNow),
        ],
        const Center(
          child: Padding(
            padding: EdgeInsets.all(V3Space.pageMargin),
            child: SingleChildScrollView(child: V3ExportSheet()),
          ),
        ),
      );
      Future<List<double>> once() async {
        await tester.tap(find.byKey(V3ExportSheet.datesKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ExportSheet.rangeKey(ExportRange.thisYear)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ExportSheet.kindKey(ExportKind.plans)));
        await tester.pumpAndSettle();
        // Frames from the tap until the file is ready and the page settles.
        await tester.tap(find.byKey(V3ExportSheet.makeKey));
        final frames = <double>[];
        while (frames.length < 300 &&
            (find.byKey(V3ExportSheet.fileKey).evaluate().isEmpty || tester.binding.hasScheduledFrame)) {
          frames.add(await page.frame());
        }
        expect(find.byKey(V3ExportSheet.fileKey), findsOneWidget);
        return frames;
      }

      await once(); // warm-up, not counted
      // A new boundary key, so the warmed-up pop-up is not carried over.
      page = _Page(tester);
      await page.start(
        [
          v3ExportBuilderProvider.overrideWithValue(_MadeBuilder(db, made!)),
          paperLockIsWebProvider.overrideWithValue(false),
          paperLockProvider.overrideWith(_Locked.new),
          homeClockNowProvider.overrideWithValue(V3MorePerfFixtures.exportNow),
        ],
        const Center(
          child: Padding(
            padding: EdgeInsets.all(V3Space.pageMargin),
            child: SingleChildScrollView(child: V3ExportSheet()),
          ),
        ),
      );
      final frames = await once();
      _record('export_year_popup_to_ready', _stats(frames));
      _expectMove('export pop-up', _stats(frames));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('V3.20j Invite your partner: a new code every 10 s for a minute, nothing grows', (tester) async {
    // Every timer made under the page (its second tick, the rotation's next
    // code), so the live ones can be counted.
    final timers = <Timer>[];
    final spec = ZoneSpecification(
      createTimer: (self, parent, zone, d, f) {
        final t = parent.createTimer(zone, d, f);
        timers.add(t);
        return t;
      },
      createPeriodicTimer: (self, parent, zone, d, f) {
        final t = parent.createPeriodicTimer(zone, d, f);
        timers.add(t);
        return t;
      },
    );
    final script = JoinScript()..nextCodes.addAll([for (var i = 0; i < 12; i++) '${410000 + i * 1111}']);
    final listeners = _Listeners();
    final overrides = <Override>[
      homeControllerProvider.overrideWith((ref) => _CountingController(ref, script, listeners)),
      ...joiningOverrides(script).skip(1),
    ];

    await runZoned(() async {
      final page = _Page(tester);
      await page.start(const [], const SizedBox.shrink());
      // Mount the page itself (no route animation in the counts).
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: overrides,
          child: RepaintBoundary(
            key: page.boundary,
            child: MediaQuery(
              data: const MediaQueryData(size: Size(411, 914), textScaler: TextScaler.linear(1.0)),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildV3GoldenTheme(),
                home: V3InviteScreen(payload: kJoinPayload),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(V3InviteScreen.ringKey), findsOneWidget);

      String code() => (tester.widget<Text>(find.byKey(V3InviteScreen.codeKey)).data ?? '').replaceAll(' ', '');
      int liveTimers() => timers.where((t) => t.isActive).length;

      // Rebuilt widgets: per 10 s window (count), and the types rebuilt on
      // frames that are not a second step (only the ring may animate).
      final windowCounts = <int>[];
      final windowTypes = <Set<String>>[];
      final betweenSteps = <String>{};
      var count = 0;
      var types = <String>{};
      var frameTypes = <String>{};
      final old = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (e, _) {
        count++;
        final t = e.widget.runtimeType.toString();
        types.add(t);
        frameTypes.add(t);
      };
      final checkpoints = <Map<String, Object>>[];
      void checkpoint(int second) => checkpoints.add({
        'second': second,
        'elements': tester.allElements.length,
        'live_timers': liveTimers(),
        'transient_callbacks': tester.binding.transientCallbackCount,
        'request_listeners': listeners.live,
        'code': code(),
      });

      final frames = <double>[];
      final codes = <String>{code()};
      final start = clock.now();
      try {
        checkpoint(0);
        var lastSecond = 0;
        var steps = 0;
        var pageBuilds = 0;
        // 60 s of 16 ms frames (3750 frames), the second steps and the six
        // new codes among them. A second step rebuilds only the code line
        // (its ticker); the page itself rebuilds only for a new code; every
        // other frame may only carry the ring's sweep.
        while (clock.now().difference(start) < const Duration(seconds: 60)) {
          frameTypes = <String>{};
          final ms = await page.frame();
          final elapsed = clock.now().difference(start);
          final second = elapsed.inSeconds;
          if (frameTypes.contains('V3InviteScreen')) pageBuilds++;
          if (frameTypes.contains('_SecondTicker')) {
            steps++;
          } else if (!frameTypes.contains('V3InviteScreen')) {
            betweenSteps.addAll(frameTypes);
          }
          if (elapsed.inSeconds >= 10) frames.add(ms); // the first window warms the JIT
          codes.add(code());
          if (second != lastSecond && second % 10 == 0) {
            windowCounts.add(count);
            windowTypes.add(types);
            count = 0;
            types = <String>{};
            if (second == 30 || second == 60) checkpoint(second);
          }
          lastSecond = second;
        }
        _summary['invite_second_steps'] = steps;
        _summary['invite_page_rebuilds'] = pageBuilds;
        expect(steps, inInclusiveRange(59, 61));
        // The whole page rebuilds once per new code (six, plus the request
        // and link streams settling), never once a second.
        expect(pageBuilds, lessThanOrEqualTo(12), reason: 'page rebuilt $pageBuilds times');
      } finally {
        debugOnRebuildDirtyWidget = old;
      }

      // Six new codes in the minute (7 shown in all), the ring each time.
      expect(codes.length, 7, reason: '$codes');
      expect(windowCounts, hasLength(6));
      final s = _stats(frames);
      _record('invite_code_minute', s);
      _record('invite_code_minute_counts', {
        'rebuilt_elements_per_10s_window': windowCounts,
        'rebuilt_types_per_window': windowTypes.last.length,
        'rebuilt_between_second_steps': (betweenSteps.toList()..sort()),
        'checkpoints': checkpoints,
        'request_listeners_opened': listeners.opened,
        'codes_made': script.calls.where((c) => c == 'createPairingCode').length,
        'codes_ended': script.expired.toSet().length,
      });
      File('build/v3_phase20_invite_rebuilt.txt').writeAsStringSync((windowTypes.last.toList()..sort()).join('\n'));

      // No growth: the same rebuilds in every 10 s window after the first
      // (each holds ten second steps and one new code), the same set of
      // widget types, the same elements, timers and listeners at 0, 30 and
      // 60 s.
      final steady = windowCounts.skip(1).toList();
      expect(steady.toSet(), hasLength(1), reason: 'rebuilds per window grew: $windowCounts');
      for (final t in windowTypes.skip(1)) {
        expect(t, windowTypes[1]);
      }
      expect(checkpoints.map((c) => c['elements']).toSet(), hasLength(1), reason: '$checkpoints');
      for (final key in ['live_timers', 'transient_callbacks', 'request_listeners']) {
        final v = checkpoints.map((c) => c[key] as int).toList();
        expect(v.last, lessThanOrEqualTo(v[1]), reason: '$key: $v');
        expect(v[1], lessThanOrEqualTo(v.first + 2), reason: '$key: $v');
      }
      // Timers: the second tick and the next code; never more.
      expect(checkpoints.last['live_timers'], lessThanOrEqualTo(3));
      // Listeners: only on codes still alive (30 s of life, a new one every
      // 10 s), never more than the rotator keeps open.
      expect(listeners.live, lessThanOrEqualTo(4));
      // Between the second steps only the ring's sweep builds; the page,
      // the QR and the code do not.
      for (final t in betweenSteps) {
        expect(
          {'TweenAnimationBuilder<double>', 'CustomPaint', 'ExcludeSemantics', 'SizedBox'}.contains(t),
          isTrue,
          reason: '$t rebuilt between second steps: $betweenSteps',
        );
      }
      _expectMove('invite minute', s);

      // Closing the page ends the timers and the listeners.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(liveTimers(), 0);
      expect(listeners.live, 0);
      expect(find.byType(V3CodeRing), findsNothing);
    }, zoneSpecification: spec);
    expect(tester.takeException(), isNull);
  });
}
