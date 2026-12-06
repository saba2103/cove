// V3.12g: the Welcome wheel (change 02). The circle maths at the five
// positions; the timer on a fake clock and that it loops; swipe and tap turn
// it and restart the timer; the pauses (not visible, background, finger down,
// screen reader); Reduce Motion; semantics; the copy table; the buttons'
// wiring; Restore and Sign out still reachable; 320 x 568 at 200%.
import 'dart:math' as math;

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/drive_backup_controller.dart';
import 'package:cove/features/home/create_home_screen.dart';
import 'package:cove/v3/brand/cove_logo.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/joining/v3_welcome_wheel.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';
import 'joining_harness.dart';

const _every = V3WelcomeWheel.turnEvery;
const _turn = V3WelcomeWheel.turnDuration;

final _adjustable = find.semantics.byPredicate(
  (n) => n.getSemanticsData().hasAction(SemanticsAction.increase),
);

class _Auth extends AuthNotifier {
  int signOuts = 0;
  @override
  AsyncValue<CoveUser?> build() => const AsyncValue.data(null);
  @override
  Future<void> signOut() async => signOuts++;
}

class _Backup extends DriveBackupController {
  @override
  DriveBackupState build() => const DriveBackupState(isSupported: true);
}

/// The wheel alone, with the MediaQuery flags under test.
Future<void> _pumpWheel(
  WidgetTester tester, {
  bool reduceMotion = false,
  bool screenReader = false,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = const Size(393, 852) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildV3GoldenTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduceMotion,
          accessibleNavigation: screenReader,
        ),
        child: child!,
      ),
      home: const Scaffold(body: Center(child: V3WelcomeWheel())),
    ),
  );
  await tester.pump();
}

V3WelcomeWheelState _state(WidgetTester tester) =>
    tester.state<V3WelcomeWheelState>(find.byType(V3WelcomeWheel));

Offset _stripCentre(WidgetTester tester) =>
    tester.getCenter(find.byKey(V3WelcomeWheel.tileKey(0)));

Future<void> _swipe(WidgetTester tester, double dx) async {
  await tester.dragFrom(_stripCentre(tester), Offset(dx, 0));
  await tester.pump();
}

Future<_Auth> _pumpScreen(
  WidgetTester tester, {
  Size size = const Size(393, 852),
  double textScale = 1,
  bool canRestore = false,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final auth = _Auth();
  final overrides = <Override>[
    ...joiningOverrides(JoinScript()),
    authProvider.overrideWith(() => auth),
  ];
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: canRestore
            ? ProviderScope(
                overrides: [driveBackupProvider.overrideWith(_Backup.new)],
                child: const V3WelcomeScreen(),
              )
            : const V3WelcomeScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return auth;
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  group('the circle maths (featStyle)', () {
    double rad(double deg) => deg * math.pi / 180;
    void expectTile(
      double d, {
      required double x,
      required double y,
      required double scale,
      required double tilt,
      required double blur,
      required double opacity,
    }) {
      final t = V3WelcomeWheelMath.tile(d);
      expect(t.offset.dx, closeTo(x, 0.01), reason: 'x at $d');
      expect(t.offset.dy, closeTo(y, 0.01), reason: 'y at $d');
      expect(t.scale, closeTo(scale, 1e-9), reason: 'scale at $d');
      expect(t.tilt, closeTo(tilt, 1e-9), reason: 'tilt at $d');
      expect(t.blur, closeTo(blur, 1e-9), reason: 'blur at $d');
      expect(t.opacity, closeTo(opacity, 1e-9), reason: 'opacity at $d');
    }

    test('focus: centred, full size, sharp, upright', () {
      expectTile(0, x: 0, y: 0, scale: 1, tilt: 0, blur: 0, opacity: 1);
    });

    test('one step each side: 80%, 10°, blur 2.5, 85%', () {
      final x = math.sin(rad(17)) * 380, y = (1 - math.cos(rad(17))) * 380;
      expect(x, closeTo(111.10, 0.01));
      expect(y, closeTo(16.60, 0.01));
      expectTile(1, x: x, y: y, scale: .8, tilt: 10, blur: 2.5, opacity: .85);
      expectTile(-1, x: -x, y: y, scale: .8, tilt: -10, blur: 2.5, opacity: .85);
    });

    test('two steps each side: 70%, 20°, blur 4, 60%', () {
      final x = math.sin(rad(34)) * 380, y = (1 - math.cos(rad(34))) * 380;
      expect(x, closeTo(212.49, 0.01));
      expect(y, closeTo(64.97, 0.01));
      expectTile(2, x: x, y: y, scale: .7, tilt: 20, blur: 4, opacity: .6);
      expectTile(-2, x: -x, y: y, scale: .7, tilt: -20, blur: 4, opacity: .6);
    });

    test('three steps and beyond are hidden', () {
      expect(V3WelcomeWheelMath.tile(3).opacity, 0);
      expect(V3WelcomeWheelMath.tile(-4).opacity, 0);
    });

    test('the ring is the three features three times round, and wraps', () {
      expect(V3WelcomeWheelMath.ringSize, 9);
      expect(V3WelcomeWheelMath.stepsFrom(8, 0), -1);
      expect(V3WelcomeWheelMath.stepsFrom(1, 8), 2);
      expect(V3WelcomeWheelMath.stepsFrom(4, 0), 4);
      expect(V3WelcomeWheelMath.stepsFrom(5, 0), -4);
    });

    test('every tile keeps the same roundness: 19.8% of its size', () {
      expect(V3WelcomeWheel.tileSize, 96);
      expect(
        V3WelcomeWheel.tileRadius / V3WelcomeWheel.tileSize,
        closeTo(0.198, 1e-12),
      );
      expect(V3WelcomeWheel.tileRadius.round(), 19);
    });
  });

  group('the copy table', () {
    test('icons, titles and lines exactly as change 02', () {
      expect(
        [
          for (final f in kV3WelcomeFeatures) [f.icon, f.title, f.line],
        ],
        [
          [
            V3PrimaryIconKey.spend,
            'Money, made clear',
            'Spends, bills and savings, seen by both of you.',
          ],
          [
            V3PrimaryIconKey.loan,
            'Loan-free, sooner',
            'Watch every EMI shrink, and see the day you’re free.',
          ],
          [
            V3PrimaryIconKey.plan,
            'Time for each other',
            'One shared calendar for plans, chores and habits.',
          ],
        ],
      );
    });

    testWidgets('the page words', (tester) async {
      await _pumpScreen(tester);
      for (final s in [
        'Welcome to',
        'A shared diary for the two of you.',
        'Money, made clear',
        'Spends, bills and savings, seen by both of you.',
        'Start your shared diary',
        'I have an invite',
        'Only you two see it.\nCove never reads your bank, SMS or email.',
        'Sign out',
      ]) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      expect(find.byType(CoveLogo), findsOneWidget);
      expect(tester.getSize(find.byType(CoveLogo)).height, 44);
      expect(find.byType(V3Illustration), findsNothing);
      expect(find.text('Welcome to Cove'), findsNothing);
      expect(find.text('Start our home'), findsNothing);
    });
  });

  group('it turns by itself', () {
    testWidgets('every 2.6 s, one step in 0.7 s, and loops', (tester) async {
      await _pumpWheel(tester);
      final s = _state(tester);
      expect(s.isAutoTurning, isTrue);
      expect(s.feature, 0);
      await tester.pump(_every - const Duration(milliseconds: 10));
      expect(s.feature, 0);
      await tester.pump(const Duration(milliseconds: 10));
      expect(s.feature, 1);
      await tester.pump(_turn ~/ 2);
      expect(s.position, inExclusiveRange(0, 1));
      await tester.pump(_turn ~/ 2);
      expect(s.position, 1);
      expect(find.text('Loan-free, sooner'), findsOneWidget);
      expect(find.text('Money, made clear'), findsNothing);
      // 1 -> 2 -> 0 (loops), and the ring keeps going forward.
      await tester.pump(_every - _turn);
      expect(s.feature, 2);
      await tester.pump(_turn);
      expect(s.position, 2);
      expect(find.text('Time for each other'), findsOneWidget);
      await tester.pump(_every - _turn);
      expect(s.feature, 0);
      await tester.pump(_turn);
      expect(s.position, 3);
      expect(find.text('Money, made clear'), findsOneWidget);
    });
  });

  group('swipe and tap', () {
    testWidgets('a left swipe brings the next feature and restarts the '
        'timer', (tester) async {
      await _pumpWheel(tester);
      final s = _state(tester);
      await tester.pump(const Duration(milliseconds: 1500));
      await _swipe(tester, -100);
      expect(s.feature, 1);
      // The old timer would have fired 1.1 s after the swipe.
      await tester.pump(const Duration(milliseconds: 2400));
      expect(s.feature, 1);
      await tester.pump(const Duration(milliseconds: 300));
      expect(s.feature, 2);
    });

    testWidgets('a right swipe goes back; a short drag does nothing', (
      tester,
    ) async {
      await _pumpWheel(tester);
      final s = _state(tester);
      await _swipe(tester, 20);
      expect(s.feature, 0);
      await _swipe(tester, 100);
      expect(s.feature, 2);
      await tester.pumpAndSettle();
      expect(find.text('Time for each other'), findsOneWidget);
    });

    testWidgets('a tap on a tile turns to it and restarts the timer', (
      tester,
    ) async {
      await _pumpWheel(tester);
      final s = _state(tester);
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.tap(find.byKey(V3WelcomeWheel.tileKey(1)));
      await tester.pump();
      expect(s.feature, 1);
      await tester.pump(const Duration(milliseconds: 2400));
      expect(s.feature, 1);
      await tester.pump(const Duration(milliseconds: 300));
      expect(s.feature, 2);
      await tester.pump(_turn);
      // A tap on the tile to the left turns back to it.
      await tester.tap(find.byKey(V3WelcomeWheel.tileKey(1)));
      await tester.pump();
      expect(s.feature, 1);
      await tester.pump(_turn ~/ 2);
      expect(s.position, inExclusiveRange(1, 2));
      await tester.pump(_turn ~/ 2);
      expect(s.position, 1);
    });
  });

  group('pauses', () {
    testWidgets('while a finger is on the wheel', (tester) async {
      await _pumpWheel(tester);
      final s = _state(tester);
      final g = await tester.startGesture(_stripCentre(tester));
      await tester.pump(const Duration(seconds: 6));
      expect(s.isAutoTurning, isFalse);
      expect(s.feature, 0);
      await g.up();
      expect(s.isAutoTurning, isTrue);
      await tester.pump(_every);
      expect(s.feature, 1);
    });

    testWidgets('while the app is in the background', (tester) async {
      await _pumpWheel(tester);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      final s = _state(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(s.isAutoTurning, isFalse);
      await tester.pump(const Duration(seconds: 6));
      expect(s.feature, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(s.isAutoTurning, isTrue);
      await tester.pump(_every);
      expect(s.feature, 1);
    });

    testWidgets('while the page is not visible', (tester) async {
      await _pumpWheel(tester);
      final s = _state(tester);
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.push<void>(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      );
      await tester.pumpAndSettle();
      expect(s.isAutoTurning, isFalse);
      final before = s.feature;
      await tester.pump(const Duration(seconds: 8));
      expect(s.feature, before);
      nav.pop();
      await tester.pumpAndSettle();
      expect(s.isAutoTurning, isTrue);
    });

    testWidgets('while a screen reader is on; it turns by action', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpWheel(tester, screenReader: true);
      final s = _state(tester);
      expect(s.isAutoTurning, isFalse);
      await tester.pump(const Duration(seconds: 6));
      expect(s.feature, 0);
      tester.semantics.increase(_adjustable);
      await tester.pumpAndSettle();
      expect(s.feature, 1);
      tester.semantics.decrease(_adjustable);
      tester.semantics.decrease(_adjustable);
      await tester.pumpAndSettle();
      expect(s.feature, 2);
      handle.dispose();
    });
  });

  group('Reduce Motion', () {
    testWidgets('no automatic turn; a swipe jumps at once', (tester) async {
      await _pumpWheel(tester, reduceMotion: true);
      final s = _state(tester);
      expect(s.isAutoTurning, isFalse);
      await tester.pump(const Duration(seconds: 6));
      expect(s.feature, 0);
      await _swipe(tester, -100);
      expect(s.feature, 1);
      expect(s.position, 1);
      await tester.pumpAndSettle();
      expect(find.text('Loan-free, sooner'), findsOneWidget);
      await tester.tap(find.byKey(V3WelcomeWheel.tileKey(2)));
      await tester.pump();
      expect(s.position, 2);
      expect(s.isAutoTurning, isFalse);
    });
  });

  group('semantics', () {
    testWidgets('one adjustable control; the tiles are not stops; the logo '
        'reads Cove', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpScreen(tester);
      expect(
        tester.getSemantics(find.byKey(V3WelcomeWheel.wheelKey)),
        matchesSemantics(
          value: 'Money, made clear, 1 of 3',
          hint: 'Spends, bills and savings, seen by both of you.',
          increasedValue: 'Loan-free, sooner, 2 of 3',
          decreasedValue: 'Time for each other, 3 of 3',
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ),
      );
      final labels = [
        for (final n in tester.semantics.simulatedAccessibilityTraversal())
          '${n.label}|${n.value}',
      ];
      expect(labels.where((l) => l.contains('Loan-free')), isEmpty);
      expect(labels.where((l) => l.startsWith('Money, made clear')), isEmpty);
      expect(find.bySemanticsLabel('Cove'), findsOneWidget);
      handle.dispose();
    });
  });

  group('wiring (PROPOSED: today\'s wiring)', () {
    testWidgets('Start opens the create-home flow', (tester) async {
      await _pumpScreen(tester);
      await tester.tap(find.byKey(V3WelcomeScreen.startKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(CreateHomeScreen), findsOneWidget);
    });

    testWidgets('I have an invite opens the join page', (tester) async {
      await _pumpScreen(tester);
      await tester.tap(find.byKey(V3WelcomeScreen.inviteKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(V3JoinScreen), findsOneWidget);
    });
  });

  group('Restore and Sign out stay reachable', () {
    for (final (size, scale) in [
      (const Size(393, 852), 1.0),
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 2.0),
    ]) {
      testWidgets('at ${size.width.toInt()} x ${size.height.toInt()}, '
          '${(scale * 100).toInt()}%', (tester) async {
        final auth = await _pumpScreen(
          tester,
          size: size,
          textScale: scale,
          canRestore: true,
        );
        await tester.ensureVisible(find.byKey(V3WelcomeScreen.restoreKey));
        await tester.pump();
        final restore = tester.getRect(find.byKey(V3WelcomeScreen.restoreKey));
        expect(restore.bottom, lessThanOrEqualTo(size.height));
        await tester.ensureVisible(find.byKey(V3WelcomeScreen.signOutKey));
        await tester.pump();
        await tester.tap(find.byKey(V3WelcomeScreen.signOutKey));
        await tester.pump();
        expect(auth.signOuts, 1);
        // They sit under the note, never on the button or the note.
        final note = tester.getRect(find.textContaining('Only you two'));
        final start = tester.getRect(find.byKey(V3WelcomeScreen.startKey));
        expect(restore.top, greaterThanOrEqualTo(note.bottom));
        expect(note.top, greaterThanOrEqualTo(start.bottom));
      });
    }
  });

  testWidgets('320 x 568 at 200%: nothing clipped, the page scrolls, the '
      'tiles never overlap the text', (tester) async {
    await _pumpScreen(tester, size: const Size(320, 568), textScale: 2);
    expect(tester.takeException(), isNull);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    final promise = tester.getRect(
      find.text('A shared diary for the two of you.'),
    );
    final focus = tester.getRect(find.byKey(V3WelcomeWheel.tileKey(0)));
    final title = tester.getRect(find.byKey(V3WelcomeWheel.titleKey));
    final line = tester.getRect(find.byKey(V3WelcomeWheel.lineKey));
    expect(focus.top, greaterThan(promise.bottom));
    // Every tile on show ends above the title (the strip is 170 high).
    for (final k in [0, 1, 2, 7, 8]) {
      final r = tester.getRect(find.byKey(V3WelcomeWheel.tileKey(k)));
      expect(r.bottom, lessThan(title.top), reason: 'tile $k');
    }
    expect(line.top, greaterThanOrEqualTo(title.bottom));
    expect(line.width, lessThanOrEqualTo(V3WelcomeWheel.lineMaxWidth));
  });
}
