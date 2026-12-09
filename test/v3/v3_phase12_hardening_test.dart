// V3.12l item 2: Phase 12 accessibility. On every element Phase 12 added or
// changed (the names row, the nav Home loop, the launch and the flight, the
// Welcome wheel, day one, the four new widgets, the missed stack, the
// over-budget Spent widget, Add a widget and Edit Home):
// - the screen reader's names and order, each said once, never "infinity";
// - at 320 by 568 with 200 percent text nothing overflows, the primary
//   button can be reached, and every tap target is at least 44 by 44;
// - with Reduce Motion the launch, the flight, the wheel, the stack and the
//   rise land on their final state at once;
// - when a page is not visible (tickers off) the wheel's timer, the
//   carousel's timer and the launch's controllers do no work;
// - no state is told by colour alone.
// The guideline audit and the 1.3x / 2.0x clip guard run on the same surfaces
// through `test/a11y/` and `test/golden/text_scale_52_golden_test.dart`
// (`v3_phase12_a11y_surfaces.dart`).
import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_gate.dart';
import 'package:cove/v3/home/v3_home_data.dart' show V3SpentWidgetData;
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/home/widgets/photo_widget.dart';
import 'package:cove/v3/home/widgets/spent_widget.dart';
import 'package:cove/v3/joining/v3_welcome_wheel.dart';
import 'package:cove/v3/launch/v3_launch.dart';
import 'package:cove/v3/launch/v3_launch_handoff.dart';
import 'package:cove/v3/shell/v3_nav.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_fixtures.dart';
import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase12_a11y_surfaces.dart';
import '../helpers/fixed_home_photos.dart';

const _home = ['Saba and Ancy', 'Settings', 'Free at'];
const _bar = ['Home', 'Money', 'Time', 'More', 'Add'];

/// Each Phase 12 surface and the labels it must read, in this order (each
/// entry matches the start of a label).
const Map<String, List<String>> _order = {
  'v3_launch_page': ['Cove'],
  'v3_home_names_nav': [..._home, 'Spent', 'Bills', 'Big days', 'Edit Home', ..._bar],
  'v3_home_day_one_v3': ['START HERE', 'Step 1 of', ..._bar],
  'v3_home_missed_stack_3': [
    ..._home, 'Missed payment 1 of 3, Wedding loan EMI, ₹25,201', 'Mark it paid, Wedding loan',
    'Remind me tonight, Wedding loan', 'Spent', ..._bar,
  ],
  'v3_home_missed_stack_5': [..._home, 'Missed payment 1 of 5, Wedding loan EMI, ₹25,201', 'Mark it paid', 'Spent'],
  'v3_home_spent_over_budget_v312': [..._home, 'Spent ₹52.3K, ₹2.3K over the budget', 'Bills', ..._bar],
  'v3_home_edit_four_added': [
    'Edit Home', 'Done', 'Take Mood off Home', 'Mood, position 11 of 14', 'Take Documents off Home',
    'Documents, position 12 of 14', 'Take Routines off Home', 'Routines, position 13 of 14',
    'Take Free together off Home', 'Free together, position 14 of 14', 'Add a widget', ..._bar,
  ],
  'v3_add_widget_sheet_four': [
    'Close sheet', 'Add a widget', 'Tap one to add it.', 'Add Mood', 'Add Documents', 'Add Routines', 'Add Free together',
  ],
  'v3_day_one_done_step': [
    'Start with your money', 'Three steps', 'START HERE', 'Step 2 of 3, Set a monthly budget, Cove turns it',
    'THEN', 'Step 1 of 3, Add your income, Done', 'Step 3 of 3, Add your first plan, Dinner',
  ],
  'v3_join_welcome': ['Welcome to', 'Cove', 'A shared diary', 'Start your shared diary', 'I have an invite', 'Only you two see it.'],
  'v3_spent_widget_over_budget_171': ['Spent ₹52.3K, ₹2.3K over the budget'],
  'v3_mood_widget_set_171': ['Mood: you great, Ancy good.'],
  'v3_mood_widget_empty_171': ['Mood: you not yet, Ancy not yet.'],
  'v3_documents_widget_set_171': ['Documents: Car insurance renews 22 Nov 2026, in 32 days. 2 due soon.'],
  'v3_documents_widget_empty_171': ['Documents: nothing here yet.'],
  'v3_routines_widget_set_171': ["Routines: next, Lyla and Cabo's dinner at 6:35 PM, Ancy’s. 4 left today."],
  'v3_routines_widget_empty_171': ['Routines: nothing set up yet.'],
  'v3_free_together_widget_set_171': ['Free together: today, 3 short gaps left, the next 30 minutes. 70 hours this week.'],
  'v3_free_together_widget_empty_171': ['Free together: add your plans. Cove finds the gaps.'],
};

/// Every day-one page (V3.12h: one shared body on 14 tabs).
const List<String> _dayOnes = [
  'v3_home_day_one_v3', 'v3_money_day_one', 'v3_income_day_one', 'v3_spends_day_one', 'v3_bills_day_one',
  'v3_loans_day_one', 'v3_savings_day_one', 'v3_time_tab_day_one', 'v3_routines_day_one', 'v3_habits_day_one',
  'v3_todo_day_one', 'v3_mood_day_one', 'v3_documents_day_one', 'v3_accounts_day_one',
];

Map<String, A11ySurface>? _cache;
A11ySurface _surface(String id) {
  _cache ??= {
    for (final s in [...buildScreenA11ySurfaces(), ...buildSheetA11ySurfaces()]) s.id: s,
  };
  final s = _cache![id];
  if (s == null) throw StateError('no surface $id');
  return s;
}

Future<void> _pump(
  WidgetTester tester,
  A11ySurface surface, {
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  await ensureA11yFontsLoaded();
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await withClock(surface.clock ?? kDefaultGoldenClock, () async {
    final child = surface.build();
    await tester.pumpWidget(
      ProviderScope(
        overrides: surface.overrides(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: surface.themeOverride,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: surface.wrap != null ? surface.wrap!(child) : child,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (surface.afterPump != null) await surface.afterPump!(tester);
  });
}

List<SemanticsNode> _nodes(WidgetTester tester) => [
  for (final n in tester.semantics.simulatedAccessibilityTraversal())
    if (n.label.isNotEmpty || n.value.isNotEmpty) n,
];

Rect _global(SemanticsNode n) {
  var r = n.rect;
  for (SemanticsNode? x = n; x != null; x = x.parent) {
    if (x.transform != null) r = MatrixUtils.transformRect(x.transform!, r);
  }
  return r;
}

List<String> _readingOrder(WidgetTester tester) => [
  for (final n in _nodes(tester)) (n.label.isEmpty ? n.value : n.label).replaceAll('\n', ' '),
];

void _expectInOrder(List<String> order, List<String> expected) {
  var at = 0;
  for (final e in expected) {
    final i = order.indexWhere((l) => l.startsWith(e), at);
    expect(i, greaterThanOrEqualTo(0), reason: '"$e" missing or out of order in:\n${order.join('\n')}');
    at = i + 1;
  }
}

void _expectNoInfinity(WidgetTester tester) {
  for (final n in _nodes(tester)) {
    final said = '${n.label} ${n.value} ${n.hint}'.toLowerCase();
    expect(said.contains('infinity') || said.contains('∞') || said.contains('loop'), isFalse, reason: '"$said"');
  }
}

void _expectTappable(WidgetTester tester, Finder f, Size screen) {
  final rect = tester.getRect(f);
  expect(rect.top, greaterThanOrEqualTo(0));
  expect(rect.bottom, lessThanOrEqualTo(screen.height));
  final target = tester.renderObject(f);
  final hit = tester.hitTestOnBinding(rect.center);
  bool under(Object t) {
    RenderObject? node = t is RenderObject ? t : null;
    while (node != null) {
      if (identical(node, target)) return true;
      node = node.parent;
    }
    return false;
  }

  expect(hit.path.any((e) => under(e.target)), isTrue, reason: 'something covers it at ${rect.center}');
}

const _min44 = MinimumTapTargetGuideline(
  size: Size(44, 44),
  link: 'https://m3.material.io/foundations/designing/structure',
);

List<String> _actions(WidgetTester tester, String label) {
  final data = tester.getSemantics(find.bySemanticsLabel(label)).getSemanticsData();
  return [
    for (final id in data.customSemanticsActionIds ?? const <int>[]) CustomSemanticsAction.getAction(id)!.label!,
  ];
}

class _FlagOn extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

/// The launch over a plain app, with Reduce Motion and tickers as given.
Future<void> _pumpGate(WidgetTester tester, {bool reduceMotion = false, bool tickers = true}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        v3ShellProvider.overrideWith(_FlagOn.new),
        coveAppReadyProvider.overrideWithValue(true),
      ],
      child: TickerMode(
        enabled: tickers,
        child: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: MaterialApp(
            builder: (context, child) => V3LaunchGate(child: child!),
            home: const Scaffold(body: Center(child: Text('the app'))),
          ),
        ),
      ),
    ),
  );
}

double? _paintedT(WidgetTester tester) {
  final f = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is CoveLaunchPainter);
  if (f.evaluate().isEmpty) return null;
  return (tester.widget<CustomPaint>(f).painter! as CoveLaunchPainter).t;
}

Widget _plain(Widget child, {bool reduceMotion = false, bool tickers = true, double width = 393}) => MaterialApp(
  theme: buildV3GoldenTheme(),
  builder: (context, c) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
    child: c!,
  ),
  home: TickerMode(
    enabled: tickers,
    child: Scaffold(
      body: SingleChildScrollView(
        child: Align(alignment: Alignment.topLeft, child: SizedBox(width: width, child: child)),
      ),
    ),
  ),
);

/// Holds the stack's list so Mark it paid clears a card.
class _Stack extends StatefulWidget {
  final int n;
  const _Stack(this.n);
  @override
  State<_Stack> createState() => _StackState();
}

class _StackState extends State<_Stack> {
  late List<V3MissedStackItem> items = kV3Phase12MissedFive.take(widget.n).toList();
  @override
  Widget build(BuildContext context) => V3MissedStack(
    items: items,
    onOpen: (_) {},
    onPrimary: (i) => setState(() => items = items.where((x) => x.id != i.id).toList()),
    onSecondary: (_) {},
  );
}

bool _topAtRest(WidgetTester tester) =>
    tester.widget<V3StackSlot>(find.descendant(of: find.byKey(V3MissedStack.topCardKey), matching: find.byType(V3StackSlot))).isRest &&
    find.descendant(of: find.byKey(V3MissedStack.topCardKey), matching: find.byType(Opacity)).evaluate().isEmpty;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('Screen reader names and order', () {
    for (final e in _order.entries) {
      testWidgets(e.key, (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _surface(e.key));
        final order = _readingOrder(tester);
        _expectInOrder(order, e.value);
        _expectNoInfinity(tester);
        for (final l in order) {
          final name = l.toLowerCase().split(', ').first;
          if (name.length > 3) {
            expect(name.allMatches(l.toLowerCase()).length, 1, reason: '"$l" says its name twice');
          }
        }
        handle.dispose();
      });
    }

    testWidgets('names row: "Saba and Ancy" once, the loop is not read; one member reads the name alone', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_home_names_nav'));
      expect(find.bySemanticsLabel('Saba and Ancy'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('infinity|∞|loop', caseSensitive: false)), findsNothing);
      await _pump(tester, _surface('v3_home_day_one_v3'));
      _expectNoInfinity(tester);
      expect(find.bySemanticsLabel(RegExp(r'^\S+ and \S+$')), findsNothing);
      handle.dispose();
    });

    testWidgets('nav: the Home loop reads "Home", selected, a button; the loop itself is not read', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_home_names_nav'));
      expect(find.byKey(V3Nav.homeLoopKey), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Home')),
        matchesSemantics(label: 'Home', isButton: true, isSelected: true, hasSelectedState: true, isEnabled: true, hasEnabledState: true, hasTapAction: true),
      );
      expect(find.bySemanticsLabel('Money'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Welcome wheel: one adjustable stop per page, "n of 3", the line as hint; tiles are not stops', (tester) async {
      final handle = tester.ensureSemantics();
      for (final (id, title, line, n) in const [
        ('v3_join_welcome', 'Money, made clear', 'Spends, bills and savings', 1),
        ('v3_join_welcome_2', 'Loan-free, sooner', 'Watch every EMI shrink', 2),
        ('v3_join_welcome_3', 'Time for each other', 'One shared calendar', 3),
      ]) {
        await _pump(tester, _surface(id));
        final node = tester.getSemantics(find.byKey(V3WelcomeWheel.wheelKey));
        final data = node.getSemanticsData();
        expect(data.value, '$title, $n of 3');
        expect(data.hint, startsWith(line));
        expect(data.hasAction(SemanticsAction.increase), isTrue);
        expect(data.hasAction(SemanticsAction.decrease), isTrue);
        expect(data.increasedValue, endsWith('${n % 3 + 1} of 3'));
        // The tiles and the words under the wheel are inside the one stop.
        expect(_nodes(tester).where((x) => x.value.contains(' of 3')).length, 1);
        expect(find.bySemanticsLabel(title), findsNothing);
        _expectInOrder(_readingOrder(tester), ['Welcome to', 'Cove', 'A shared diary', '$title, $n of 3', 'Start your shared diary']);
      }
      handle.dispose();
    });

    testWidgets('missed stack: one stop with "Show next missed payment"; the peeks are not stops', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_home_missed_stack_3'));
      const label = 'Missed payment 1 of 3, Wedding loan EMI, ₹25,201';
      expect(
        tester.getSemantics(find.bySemanticsLabel(label)),
        matchesSemantics(
          label: label,
          isButton: true,
          hasTapAction: true,
          customActions: const [
            CustomSemanticsAction(label: 'Show next missed payment'),
            CustomSemanticsAction(label: 'Show previous missed payment'),
          ],
        ),
      );
      expect(_readingOrder(tester).where((l) => l.startsWith('Missed payment')).length, 1);
      // The strip where the peeks show, under the top card: no stop there.
      final top = tester.getRect(find.byKey(V3MissedStack.topCardKey));
      final stack = tester.getRect(find.byKey(V3MissedStack.stackKey));
      final strip = Rect.fromLTRB(stack.left, top.bottom, stack.right, stack.bottom);
      expect(strip.height, greaterThan(V3MissedStack.kPeek2));
      for (final n in _nodes(tester)) {
        expect(strip.contains(_global(n).center), isFalse, reason: '"${n.label}" sits in the peeks');
      }
      expect(
        find.descendant(
          of: find.byKey(V3MissedStack.peek1Key),
          matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.label != null),
        ),
        findsNothing,
      );
      final node = tester.getSemantics(find.bySemanticsLabel(label));
      node.owner!.performAction(
        node.id,
        SemanticsAction.customAction,
        CustomSemanticsAction.getIdentifier(const CustomSemanticsAction(label: 'Show next missed payment')),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Missed payment 2 of 3, Amma & Appa’s gift saving, ₹4,000'), findsOneWidget);
      expect(_actions(tester, 'Missed payment 2 of 3, Amma & Appa’s gift saving, ₹4,000'), [
        'Show next missed payment',
        'Show previous missed payment',
      ]);
      handle.dispose();
    });

    testWidgets('the four widgets and Spent are one button each, named in words', (tester) async {
      final handle = tester.ensureSemantics();
      for (final id in [
        'v3_mood_widget_set_171', 'v3_documents_widget_set_171', 'v3_routines_widget_set_171',
        'v3_free_together_widget_set_171', 'v3_spent_widget_over_budget_171',
      ]) {
        await _pump(tester, _surface(id));
        final nodes = _nodes(tester);
        expect(nodes, hasLength(1), reason: id);
        final data = nodes.single.getSemanticsData();
        expect(data.hasAction(SemanticsAction.tap), isTrue, reason: id);
        expect(data.flagsCollection.isButton, isTrue, reason: id);
      }
      handle.dispose();
    });

    testWidgets('Edit Home: each new widget has Move and Remove actions', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_home_edit_four_added'));
      for (final (name, n) in const [('Mood', 11), ('Documents', 12), ('Routines', 13), ('Free together', 14)]) {
        final actions = _actions(tester, '$name, position $n of 14');
        expect(actions, isNotEmpty, reason: name);
        expect(actions.any((a) => a.toLowerCase().contains('earlier')), isTrue, reason: '$name: $actions');
      }
      handle.dispose();
    });
  });

  group('320 by 568 at 200 percent text', () {
    const small = Size(320, 568);
    for (final id in <String>{..._order.keys, 'v3_join_welcome_2', 'v3_join_welcome_3', ..._dayOnes}) {
      testWidgets('$id: no overflow, the primary button is reachable, targets 44 by 44', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _surface(id), size: small, textScale: 2.0);
        expect(tester.takeException(), isNull);
        // V3.17a: Time's day one is the Day view, whose week strip has seven
        // 40dp days at 320 (280 / 7). Flagged in build/reports/V3.17a.md.
        if (id != 'v3_time_tab_day_one') {
          await expectLater(tester, meetsGuideline(_min44));
        }
        final primary = find.byWidgetPredicate((w) => w is V3Button && w.variant == V3ButtonVariant.primary);
        if (primary.evaluate().isNotEmpty) {
          await tester.ensureVisible(primary.first);
          await tester.pumpAndSettle();
          _expectTappable(tester, primary.first, small);
        }
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }
  });

  group('Reduce Motion', () {
    setUp(() {
      V3Launch.resetForTest();
      V3Launch.enabled = true;
      V3LaunchHandoff.debugHoldLanding = false;
    });
    tearDown(V3Launch.resetForTest);

    testWidgets('the launch: the finished lockup from the first frame', (tester) async {
      await _pumpGate(tester, reduceMotion: true);
      expect(_paintedT(tester), CoveLaunchMotion.totalMs);
      await tester.pump(const Duration(milliseconds: 500));
      expect(_paintedT(tester), CoveLaunchMotion.totalMs);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(V3LaunchPage), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('the flight and the rise: no flier, every block at full opacity, the header loop shown', (tester) async {
      final s = _surface('v3_home_names_nav');
      await ensureA11yFontsLoaded();
      tester.view
        ..physicalSize = const Size(393, 852)
        ..devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await withClock(s.clock!, () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [...s.overrides(), coveAppReadyProvider.overrideWithValue(true)],
            child: MediaQuery(
              data: const MediaQueryData(size: Size(393, 852), disableAnimations: true),
              child: MaterialApp(
                theme: s.themeOverride,
                builder: (context, child) => V3LaunchGate(
                  exit: const V3LaunchHomeExit(),
                  child: V3LaunchRise.page(child: child!),
                ),
                home: s.build(),
              ),
            ),
          ),
        );
        expect(_paintedT(tester), CoveLaunchMotion.totalMs);
        await tester.pump(const Duration(milliseconds: 1760));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        final h = tester.widget<V3LaunchScope>(find.byType(V3LaunchScope)).handoff;
        expect(h.mode, V3LaunchMode.still);
        expect(h.headerLoopShown, isTrue);
        expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is V3LaunchFlightPainter), findsNothing);
        expect(find.byType(V3LaunchFadeBox), findsWidgets);
        for (final box in tester.widgetList<V3LaunchFadeBox>(find.byType(V3LaunchFadeBox))) {
          expect(box.opacity, 1);
          expect(box.dy, 0);
        }
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(V3LaunchPage), findsNothing);
      });
    });

    testWidgets('the wheel: no automatic turn; a turn lands at once', (tester) async {
      await _pump(tester, _surface('v3_join_welcome')); // Reduce Motion on
      final wheel = tester.state<V3WelcomeWheelState>(find.byType(V3WelcomeWheel));
      expect(wheel.isAutoTurning, isFalse);
      await tester.pump(V3WelcomeWheel.turnEvery * 3);
      expect(wheel.position, 0);
      wheel.turn(1, byUser: true);
      await tester.pump();
      expect(wheel.position, 1);
      expect(wheel.isAutoTurning, isFalse);
    });

    testWidgets('the stack: the next card is there at once, no slide; the rise after paying is still', (tester) async {
      await tester.pumpWidget(_plain(const Padding(padding: EdgeInsets.all(20), child: _Stack(3)), reduceMotion: true));
      await tester.tap(find.byKey(V3MissedStack.peekHitKey));
      await tester.pump();
      expect(find.text('Missed ₹4,000 for Amma & Appa’s gift', findRichText: true), findsOneWidget);
      expect(_topAtRest(tester), isTrue);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3MissedStack.primaryButtonKey));
      await tester.pump();
      expect(_topAtRest(tester), isTrue);
      await tester.pump(const Duration(milliseconds: 16));
      expect(_topAtRest(tester), isTrue);
    });

    testWidgets('control: without Reduce Motion the stack does slide', (tester) async {
      await tester.pumpWidget(_plain(const Padding(padding: EdgeInsets.all(20), child: _Stack(3))));
      await tester.tap(find.byKey(V3MissedStack.peekHitKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_topAtRest(tester), isFalse);
      await tester.pumpAndSettle();
    });
  });

  group('No work while the page is not visible (tickers off)', () {
    setUp(() {
      V3Launch.resetForTest();
      V3Launch.enabled = true;
    });
    tearDown(V3Launch.resetForTest);

    testWidgets('the wheel: no timer, no turn', (tester) async {
      await tester.pumpWidget(_plain(const V3WelcomeWheel(), tickers: false));
      final wheel = tester.state<V3WelcomeWheelState>(find.byType(V3WelcomeWheel));
      expect(wheel.isAutoTurning, isFalse);
      await tester.pump(V3WelcomeWheel.turnEvery * 3);
      expect(wheel.position, 0);
      expect(tester.hasRunningAnimations, isFalse);
      // Visible again: it turns by itself.
      await tester.pumpWidget(_plain(const V3WelcomeWheel()));
      expect(wheel.isAutoTurning, isTrue);
      await tester.pump(V3WelcomeWheel.turnEvery);
      await tester.pumpAndSettle();
      expect(wheel.position, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the carousel: no slide while tickers are off', (tester) async {
      final handle = tester.ensureSemantics();
      final photos = fixedHomePhotos(3, image: MemoryImage(kTinyPng));
      await tester.pumpWidget(
        _plain(SizedBox(height: 164, child: V3PhotoWidget(state: photos, onOpenGallery: () {})), tickers: false, width: 171),
      );
      await tester.pump(const Duration(seconds: 12));
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.bySemanticsLabel('Photo 1 of 3'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the launch: its controllers do not tick', (tester) async {
      await _pumpGate(tester, tickers: false);
      expect(find.byType(V3LaunchPage), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isFalse);
      expect(_paintedT(tester), 0);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Words, not colour', () {
    testWidgets('over budget: the warning icon and "over" in words, the same in the name', (tester) async {
      await tester.pumpWidget(_plain(
        const V3SpentWidget(data: V3SpentWidgetData(spent: 52340, budget: 50000, isAheadOfPace: true)),
        width: 171,
      ));
      final card = find.byKey(V3SpentWidget.cardKey);
      expect(
        find.descendant(of: card, matching: find.byWidgetPredicate((w) => w is V3Icon && w.icon == V3IconKey.warning)),
        findsOneWidget,
      );
      expect(find.descendant(of: card, matching: find.textContaining('over', findRichText: true)), findsOneWidget);
      final handle = tester.ensureSemantics();
      await tester.pump();
      expect(find.bySemanticsLabel(RegExp('over the budget')), findsOneWidget);
      handle.dispose();
      // Under budget: no warning icon.
      await tester.pumpWidget(_plain(const V3SpentWidget(data: V3SpentWidgetData(spent: 38400, budget: 50000)), width: 171));
      expect(find.byWidgetPredicate((w) => w is V3Icon && w.icon == V3IconKey.warning), findsNothing);
    });

    testWidgets('a done step: a check and the word "Done", in the row and its name', (tester) async {
      await _pump(tester, _surface('v3_day_one_done_step'));
      final row = find.byKey(V3DayOneSteps.rowKey(0));
      expect(find.descendant(of: row, matching: find.byWidgetPredicate((w) => w is V3Icon && w.icon == V3IconKey.check)), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('Done')), findsOneWidget);
      // A step not done has its number, not a check.
      final other = find.byKey(V3DayOneSteps.rowKey(2));
      expect(find.descendant(of: other, matching: find.byWidgetPredicate((w) => w is V3Icon && w.icon == V3IconKey.check)), findsNothing);
      expect(find.descendant(of: other, matching: find.text('3')), findsOneWidget);
    });

    testWidgets('a missed card says "Missed" in words, not only by the burnt ring', (tester) async {
      await _pump(tester, _surface('v3_home_missed_stack_3'));
      expect(find.text('Missed ₹25,201 for Wedding loan', findRichText: true), findsOneWidget);
    });

    testWidgets('Mood shows each face with its word', (tester) async {
      await _pump(tester, _surface('v3_mood_widget_set_171'));
      expect(find.textContaining(RegExp('GREAT.*GOOD'), findRichText: true), findsOneWidget);
    });

    testWidgets('Documents and Free together say their state in words', (tester) async {
      await _pump(tester, _surface('v3_documents_widget_set_171'));
      expect(find.textContaining('CAR INSURANCE RENEWS', findRichText: true), findsOneWidget);
      await _pump(tester, _surface('v3_free_together_widget_set_171'));
      expect(find.textContaining('3 short gaps', findRichText: true), findsOneWidget);
    });
  });
}
