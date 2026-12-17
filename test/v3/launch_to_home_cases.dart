// V3.12e: launch to Home. A part of v3_home_widgets_test.dart so it shares
// the Home fixture.
part of 'v3_home_widgets_test.dart';

typedef _LM = V3LaunchHomeMotion;

V3LaunchHandoff _handoffOf(WidgetTester tester) =>
    tester.widget<V3LaunchScope>(find.byType(V3LaunchScope)).handoff;

class _LaunchHome extends StatelessWidget {
  final VoidCallback onSettings;
  const _LaunchHome({required this.onSettings});

  @override
  Widget build(BuildContext context) => V3ToastHost(
        autoDismiss: false,
        child: Scaffold(
          backgroundColor: V3Colors.bg,
          body: Stack(
            children: [
              V3Home(onOpenSettings: onSettings),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: V3Nav(
                  selected: V3NavPlace.home,
                  onSelect: (_) {},
                  onAdd: () {},
                ),
              ),
            ],
          ),
        ),
      );
}

int _settingsTaps = 0;

final Finder _flier = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is V3LaunchFlightPainter);

Future<void> _pumpLaunch(
  WidgetTester tester, {
  double width = 393,
  double textScale = 1,
  bool reduceMotion = false,
  Widget? first,
  List<Override> extra = const <Override>[],
}) async {
  final size = Size(width, 852);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(_kNow), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._buildHomeOverrides(
            viewerName: 'Saba',
            partnerName: 'Ancy',
          ),
          v3ShellProvider.overrideWith(_EnabledV3ShellFlag.new),
          coveAppReadyProvider.overrideWith((ref) => true),
          ...extra,
        ],
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            devicePixelRatio: 2,
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduceMotion,
          ),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            builder: (context, child) => V3LaunchGate(
              exit: const V3LaunchHomeExit(),
              child: V3LaunchRise.page(child: child!),
            ),
            home: first ?? _LaunchHome(onSettings: () => _settingsTaps++),
          ),
        ),
      ),
    );
  });
}

/// Plays motion A and the hold; returns once the exit's clock runs.
Future<V3LaunchHandoff> _toExit(WidgetTester tester) async {
  // V3.12n: 16 ms frames, as on a phone: a frame shows the v and e at rest,
  // the app is built in the next, and the hold runs out after that.
  final h = _handoffOf(tester);
  for (var i = 0; i < 200 && h.mode == V3LaunchMode.pending; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump(const Duration(milliseconds: 16));
  return h;
}

/// Pumps to [ms] into the exit.
Future<void> _at(WidgetTester tester, V3LaunchHandoff h, double ms) async {
  final d = ms - h.ms;
  if (d > 0) await tester.pump(Duration(microseconds: (d * 1000).round()));
  expect(h.ms, closeTo(ms, 0.01));
}

Future<(Uint8List, int)> _screen(WidgetTester tester) async {
  final ro = tester.binding.renderViews.first;
  final layer = ro.debugLayer! as OffsetLayer;
  return (await tester.runAsync(() async {
    // The root layer is in physical pixels (2 per dp here).
    final image = await layer.toImage(Offset.zero & (ro.size * 2));
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = image.width;
    image.dispose();
    return (data!.buffer.asUint8List(), w);
  }))!;
}

Color _px(Uint8List rgba, int w, int x, int y) {
  final i = (y * w + x) * 4;
  return Color.fromARGB(rgba[i + 3], rgba[i], rgba[i + 1], rgba[i + 2]);
}

/// Distance (0 to 255 per channel) of [p] from the segment [a] to [b].
double _offSegment(Color p, Color a, Color b) {
  final ab = [b.r - a.r, b.g - a.g, b.b - a.b];
  final ap = [p.r - a.r, p.g - a.g, p.b - a.b];
  final len = ab.fold(0.0, (s, v) => s + v * v);
  var t = len == 0 ? 0.0 : (ap[0] * ab[0] + ap[1] * ab[1] + ap[2] * ab[2]) / len;
  t = t.clamp(0.0, 1.0);
  var d = 0.0;
  for (var i = 0; i < 3; i++) {
    d = math.max(d, (ap[i] - ab[i] * t).abs() * 255);
  }
  return d;
}

double _opacityOf(WidgetTester tester, Finder rise) => tester
    .widget<V3LaunchFadeBox>(
        find.descendant(of: rise, matching: find.byType(V3LaunchFadeBox)).first)
    .opacity;

/// V3.12n: Home is built when the v and e come to rest, after [pumpWidget],
/// so the whole test runs at the fixed time, not just the first pump.
void _clockedTest(String name, WidgetTesterCallback body) => testWidgets(
      name,
      (tester) => withClock(Clock.fixed(_kNow), () => body(tester)),
    );

void launchToHomeTests() {
  group('Launch to Home (V3.12e)', () {
    setUp(() {
      V3Launch.resetForTest();
      V3Launch.enabled = true;
      V3LaunchHandoff.debugHoldLanding = false;
      _settingsTaps = 0;
    });
    tearDown(() {
      V3Launch.resetForTest();
      V3LaunchHandoff.debugHoldLanding = false;
    });

    for (final scale in const [1.0, 2.0]) {
      _clockedTest('the loop lands on the header loop, ${scale}x text',
          (tester) async {
        await _pumpLaunch(tester, textScale: scale);
        // V3.12n: Home is not built while the pen draws; it is built, hidden,
        // under the still lockup once the v and e are at rest.
        expect(find.byType(V3Home), findsNothing);
        await tester.pump(const Duration(milliseconds: 1360));
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.byType(V3Home), findsOneWidget);
        final h = await _toExit(tester);
        expect(h.mode, V3LaunchMode.flight);
        final screen = tester.view.physicalSize / 2;
        final header = tester.getRect(find.byKey(CovePairNames.loopKey));
        if (scale == 2) {
          // The header loop moves and grows with the text.
          expect(header.height, closeTo(2 * 0.72 * 12, 0.05));
        }
        // Start: the loop is the launch lockup's.
        final start = V3LaunchFlightPainter.flierRect(h, 0, screen)!;
        expect(start.width, closeTo(109.35 * 223.06 / 206.17, 0.01));
        await _at(tester, h, 759);
        final last = V3LaunchFlightPainter.flierRect(h, h.ms, screen)!;
        expect((last.left - header.left).abs(), lessThan(0.5));
        expect((last.top - header.top).abs(), lessThan(0.5));
        expect((last.width - header.width).abs(), lessThan(0.5));
        expect((last.height - header.height).abs(), lessThan(0.5));
        // The landing itself, exactly.
        final land = h.landing(screen)!;
        expect(land.rect.left, closeTo(header.left, 1e-6));
        expect(land.rect.width, closeTo(header.width, 1e-6));
        await _at(tester, h, 760);
        expect(V3LaunchFlightPainter.flierRect(h, h.ms, screen), isNull);
        expect(h.headerLoopShown, isTrue);
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(V3LaunchPage), findsNothing);
      });
    }

    _clockedTest('last flight frame equals the real header loop, pixel for pixel',
        (tester) async {
      await _pumpLaunch(tester);
      final h = await _toExit(tester);
      V3LaunchHandoff.debugHoldLanding = true;
      await _at(tester, h, 1500);
      final (held, w) = await _screen(tester);
      V3LaunchHandoff.debugHoldLanding = false;
      await tester.pump(const Duration(milliseconds: 16));
      expect(h.mode, V3LaunchMode.flight);
      final (real, _) = await _screen(tester);
      final loop = tester.getRect(find.byKey(CovePairNames.loopKey)).inflate(2);
      var diff = 0, burnt = 0;
      for (var y = (loop.top * 2).floor(); y < (loop.bottom * 2).ceil(); y++) {
        for (var x = (loop.left * 2).floor(); x < (loop.right * 2).ceil(); x++) {
          final a = _px(held, w, x, y), b = _px(real, w, x, y);
          if (a != b) diff++;
          if (_offSegment(b, V3Colors.burnt, V3Colors.burnt) < 3) burnt++;
        }
      }
      // V3.12s: the flight lands in burnt.
      expect(burnt, greaterThan(20), reason: 'the loop is drawn, in burnt');
      expect(diff, 0);
    });

    _clockedTest('nothing but the loop is drawn in its path while it flies',
        (tester) async {
      await _pumpLaunch(tester);
      final h = await _toExit(tester);
      final screen = tester.view.physicalSize / 2;
      for (var ms = 40.0; ms < 760; ms += 60) {
        await _at(tester, h, ms);
        final (img, w) = await _screen(tester);
        final r = V3LaunchFlightPainter.flierRect(h, ms, screen)!;
        final burnt =
            1 - _LM.burntEase.transform(_LM.seg(ms, _LM.burnt));
        final back = Color.alphaBlend(
            V3Colors.burnt.withValues(alpha: burnt), V3Colors.bg);
        final cp = _LM.colourEase.transform(_LM.seg(ms, _LM.colour));
        final loop = Color.lerp(V3Colors.paper, V3Colors.burnt, cp)!; // V3.12s
        // The loop alone: the c and o (the v and e sit right of 109.35).
        final k = r.width / 109.35;
        var worst = 0.0, onLoop = 0;
        for (var y = (r.top * 2).ceil(); y < (r.bottom * 2).floor(); y++) {
          for (var x = (r.left * 2).ceil();
              x < ((r.left + 100 * k) * 2).floor();
              x++) {
            final p = _px(img, w, x, y);
            worst = math.max(worst, _offSegment(p, back, loop));
            if (_offSegment(p, loop, loop) < 8) onLoop++;
          }
        }
        expect(worst, lessThan(4), reason: 'at $ms ms');
        expect(onLoop, greaterThan(10), reason: 'the loop is there at $ms ms');
      }
    });

    _clockedTest('widgets rise in order, 70 ms apart, then the bar',
        (tester) async {
      await _pumpLaunch(tester);
      final blocks = find.byWidgetPredicate(
          (w) => w is V3LaunchRise && w.kind == V3LaunchRiseKind.block);
      // Hidden while the launch plays.
      await tester.pump(const Duration(milliseconds: 1000));
      for (final e in blocks.evaluate()) {
        expect(_opacityOf(tester, find.byWidget(e.widget)), 0);
      }
      final h = await _toExit(tester);
      final screen = tester.view.physicalSize / 2;
      final seen = <(Rect, Finder)>[
        for (final e in blocks.evaluate())
          if (tester.getRect(find.byWidget(e.widget)).top < screen.height)
            (tester.getRect(find.byWidget(e.widget)), find.byWidget(e.widget)),
      ]..sort((a, b) => (a.$1.top - b.$1.top).abs() > 0.5
          ? a.$1.top.compareTo(b.$1.top)
          : a.$1.left.compareTo(b.$1.left));
      expect(seen.length, greaterThanOrEqualTo(3));
      expect(h.seenCount, seen.length);
      final nav = find.byWidgetPredicate(
          (w) => w is V3LaunchRise && w.kind == V3LaunchRiseKind.nav);
      for (var i = 0; i < math.min(seen.length, 7); i++) {
        final start = _LM.riseStart + _LM.riseLead + i * _LM.riseStep;
        await _at(tester, h, start - 1);
        expect(_opacityOf(tester, seen[i].$2), 0, reason: 'block $i at start');
        if (i + 1 < seen.length) {
          expect(_opacityOf(tester, seen[i + 1].$2), 0);
        }
        await _at(tester, h, start + 20);
        expect(_opacityOf(tester, seen[i].$2), greaterThan(0));
        if (i + 1 < seen.length && i + 1 < 7) {
          expect(_opacityOf(tester, seen[i + 1].$2), 0,
              reason: 'block ${i + 1} waits 70 ms');
        }
        expect(_opacityOf(tester, nav), 0, reason: 'the bar waits');
      }
      final navStart = _LM.riseStart +
          _LM.riseLead +
          math.min(seen.length, 7) * _LM.riseStep;
      await _at(tester, h, navStart - 1);
      expect(_opacityOf(tester, nav), 0);
      await _at(tester, h, navStart + 20);
      expect(_opacityOf(tester, nav), greaterThan(0));
      await tester.pump(const Duration(seconds: 1));
      for (final e in blocks.evaluate()) {
        expect(_opacityOf(tester, find.byWidget(e.widget)), 1);
      }
      expect(_opacityOf(tester, nav), 1);
    });

    _clockedTest('header: names slide out from the loop, then photos and gear',
        (tester) async {
      await _pumpLaunch(tester);
      final h = await _toExit(tester);
      final avatars = find.ancestor(
          of: find.byKey(V3Home.headerAvatarsKey),
          matching: find.byType(V3LaunchHeaderFade));
      final gear = find.ancestor(
          of: find.byKey(V3Home.settingsButtonKey),
          matching: find.byType(V3LaunchHeaderFade));
      // V3.21p: the bell fades in with the gear (one fade holds both).
      final bell = find.ancestor(
          of: find.byKey(V3Home.bellButtonKey),
          matching: find.byType(V3LaunchHeaderFade));
      expect(bell.evaluate().single, same(gear.evaluate().single));
      await _at(tester, h, 700);
      expect(h.headerLoopShown, isFalse);
      expect(h.headerOpacity(0), 0);
      expect(_opacityOf(tester, avatars), 0);
      await _at(tester, h, 840);
      expect(h.headerLoopShown, isTrue);
      expect(h.headerOpacity(0), greaterThan(0));
      expect(_opacityOf(tester, avatars), 0);
      expect(_opacityOf(tester, gear), 0);
      expect(_opacityOf(tester, bell), 0);
      await _at(tester, h, 900);
      expect(_opacityOf(tester, avatars), greaterThan(0));
      expect(_opacityOf(tester, gear), greaterThan(0));
      await tester.pump(const Duration(seconds: 1));
      expect(_opacityOf(tester, avatars), 1);
      expect(_opacityOf(tester, gear), 1);
    });

    _clockedTest('taps are blocked until the loop lands, then work',
        (tester) async {
      final log = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
          SystemChannels.accessibility, (m) async {
        log.add(m);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(
              SystemChannels.accessibility, null));
      final sem = tester.ensureSemantics();
      await _pumpLaunch(tester);
      // V3.12n: Home is there, hidden, once the v and e are at rest.
      await tester.pump(const Duration(milliseconds: 1360));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.tap(find.byKey(V3Home.settingsButtonKey),
          warnIfMissed: false);
      expect(_settingsTaps, 0);
      // The screen reader hears "Cove", not Home.
      expect(find.bySemanticsLabel('Saba and Ancy'), findsNothing);
      final h = await _toExit(tester);
      await _at(tester, h, 400);
      await tester.tap(find.byKey(V3Home.settingsButtonKey),
          warnIfMissed: false);
      expect(_settingsTaps, 0);
      expect(find.bySemanticsLabel('Saba and Ancy'), findsNothing);
      await _at(tester, h, 780);
      await tester.pump();
      expect(find.bySemanticsLabel('Saba and Ancy'), findsOneWidget);
      // Focus lands on Home's first element.
      expect(
          log.whereType<Map<Object?, Object?>>().any((m) => m['type'] == 'focus'),
          isTrue);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(V3Home.settingsButtonKey));
      expect(_settingsTaps, 1);
      sem.dispose();
    });

    _clockedTest('a normal visit to Home never animates; not twice, not on resume',
        (tester) async {
      await _pumpLaunch(tester);
      await _toExit(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(V3LaunchPage), findsNothing);
      // Resume from the background.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byType(V3LaunchPage), findsNothing);
      expect(_handoffOf(tester).mode, V3LaunchMode.settled);
      // A second cold-open attempt in the same process, and a plain visit.
      await tester.pumpWidget(const SizedBox());
      await _pumpLaunch(tester);
      expect(find.byType(V3LaunchPage), findsNothing);
      expect(_handoffOf(tester).mode, V3LaunchMode.settled);
      for (final e in find.byType(V3LaunchRise).evaluate()) {
        expect(_opacityOf(tester, find.byWidget(e.widget)), 1);
      }
      expect(_handoffOf(tester).headerLoopShown, isTrue);
    });

    _clockedTest('first page not Home: the burnt fades, the page rises, no flight',
        (tester) async {
      await _pumpLaunch(tester,
          first: const Scaffold(body: Center(child: Text('the page'))));
      final h = await _toExit(tester);
      expect(h.mode, V3LaunchMode.page);
      final page = find.byWidgetPredicate(
          (w) => w is V3LaunchRise && w.kind == V3LaunchRiseKind.page);
      expect(_flier, findsNothing);
      await _at(tester, h, 20);
      expect(_opacityOf(tester, page), 0);
      await _at(tester, h, 300);
      expect(_opacityOf(tester, page), inExclusiveRange(0, 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(V3LaunchPage), findsNothing);
      expect(_opacityOf(tester, page), 1);
    });

    _clockedTest('Home under another page: no flight', (tester) async {
      await _pumpLaunch(tester);
      // V3.12n: the Navigator is there once the v and e are at rest.
      await tester.pump(const Duration(milliseconds: 1360));
      await tester.pump(const Duration(milliseconds: 16));
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(nav.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('a link')))));
      await tester.pump(const Duration(milliseconds: 360));
      final h = await _toExit(tester);
      expect(h.mode, V3LaunchMode.page);
    });

    _clockedTest('no home yet: the burnt fades to Welcome (PROPOSED)',
        (tester) async {
      await _pumpLaunch(tester,
          first: const V3LaunchWelcomeMark(
              child: Scaffold(body: Center(child: Text('welcome')))));
      final h = await _toExit(tester);
      expect(h.mode, V3LaunchMode.welcome);
      final page = find.byWidgetPredicate(
          (w) => w is V3LaunchRise && w.kind == V3LaunchRiseKind.page);
      await _at(tester, h, 250);
      expect(_opacityOf(tester, page), 1, reason: 'no rise, a fade');
      final fade = tester.widget<Opacity>(find
          .ancestor(of: find.byType(V3LaunchPage), matching: find.byType(Opacity))
          .first);
      expect(fade.opacity, inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(V3LaunchPage), findsNothing);
    });

    _clockedTest('Reduce Motion: the still lockup fades, the page is there',
        (tester) async {
      await _pumpLaunch(tester, reduceMotion: true);
      await tester.pump(const Duration(milliseconds: 100));
      final lockup = tester.widget<CustomPaint>(find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is CoveLaunchPainter));
      expect((lockup.painter! as CoveLaunchPainter).t, 1400);
      final h = await _toExit(tester);
      expect(h.mode, V3LaunchMode.still);
      for (final e in find.byType(V3LaunchRise).evaluate()) {
        expect(_opacityOf(tester, find.byWidget(e.widget)), 1);
      }
      expect(h.headerLoopShown, isTrue);
      expect(_flier, findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(V3LaunchPage), findsNothing);
    });

    // V3.21t: with Reduce Motion the bell and its dot are there at once,
    // with the gear, and a tap opens Activity.
    _clockedTest('Reduce Motion: the bell and its dot show at once',
        (tester) async {
      await _pumpLaunch(tester, reduceMotion: true, extra: [
        v3ActivityHasNewProvider.overrideWithValue(true),
        v3ActivityItemsProvider.overrideWith(
          (ref) => Stream.value(const <FormattedActivityItem>[]),
        ),
      ]);
      final h = await _toExit(tester);
      expect(h.mode, V3LaunchMode.still);
      final bell = find.ancestor(
          of: find.byKey(V3Home.bellButtonKey),
          matching: find.byType(V3LaunchHeaderFade));
      expect(_opacityOf(tester, bell), 1);
      expect(find.byKey(V3Home.bellDotKey), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(V3LaunchPage), findsNothing);
      await tester.tap(find.byKey(V3Home.bellButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3ActivityPage.pageKey), findsOneWidget);
    });

    for (final width in const [393.0, 320.0]) {
      _clockedTest('goldens at ${width.toInt()} wide', (tester) async {
        await _pumpLaunch(tester, width: width);
        final h = await _toExit(tester);
        Future<void> shot(String tag) => expectLater(
              find.byType(MaterialApp),
              matchesGoldenFile(
                  '../golden/goldens/v3_launch_to_home_$tag.${width.toInt()}dp.png'),
            );
        await shot('0ms');
        await _at(tester, h, 300);
        await shot('300ms');
        await _at(tester, h, 600);
        await shot('600ms');
        await _at(tester, h, 760);
        await shot('760ms');
        await tester.pump(const Duration(seconds: 2));
        expect(find.byType(V3LaunchPage), findsNothing);
        await shot('settled');
      });
    }
  });
}
