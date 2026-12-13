// V3.21f: Home's missed stack swipes inside Home's real scroll view, with the
// touch slop a phone reports (Android sends its own, about 8 dp).
import 'dart:ui' show GestureSettings;

import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/widgets/v3_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

V3MissedStackItem _item(
  V3MissedStackKind kind,
  String name,
  double amount, {
  int day = 25,
}) => V3MissedStackItem(
  kind: kind,
  id: '$name|2026-10-$day',
  name: name,
  amount: amount,
  dueDate: DateTime(2026, 10, day),
  dueOn: '2026-10-$day',
);

final List<V3MissedStackItem> _five = <V3MissedStackItem>[
  _item(V3MissedStackKind.emi, 'Wedding loan', 25201),
  _item(V3MissedStackKind.bill, 'Laundry', 1500, day: 20),
  _item(V3MissedStackKind.bill, 'Car insurance', 3600, day: 21),
  _item(V3MissedStackKind.bill, 'Pet daycare', 8000, day: 22),
  _item(V3MissedStackKind.bill, 'Gym', 2000, day: 23),
];

/// The top card's item, read from the card's key.
String _topName(WidgetTester tester) {
  final card = tester.widget(
    find
        .descendant(
          of: find.byKey(V3MissedStack.topCardKey),
          matching: find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith(
                  'v3_missed_stack_card_',
                ),
          ),
        )
        .first,
  );
  final id = (card.key! as ValueKey<String>).value.substring(
    'v3_missed_stack_card_'.length,
  );
  return id.split('|').first;
}

class _Host extends StatefulWidget {
  final List<V3MissedStackItem> items;
  final ScrollController controller;
  final double topSpace;
  const _Host({
    required this.items,
    required this.controller,
    this.topSpace = 0.0,
  });

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late List<V3MissedStackItem> items = widget.items;

  void setItems(List<V3MissedStackItem> next) => setState(() => items = next);

  @override
  Widget build(BuildContext context) {
    // Home's own scroll view: V3Scaffold with the header scrolling (V3.21d).
    return V3Scaffold(
      controller: widget.controller,
      pinTopRow: false,
      header: const SizedBox(key: ValueKey<String>('header'), height: 60.0),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: widget.topSpace),
          const SizedBox(
            key: ValueKey<String>('above'),
            height: 160.0,
            child: ColoredBox(color: Color(0xFFFFFFFF)),
          ),
          const SizedBox(height: 16.0),
          V3MissedStack(
            items: items,
            onOpen: (_) {},
            onPrimary: (i) => setState(
              () => items = items.where((x) => x.id != i.id).toList(),
            ),
            onSecondary: (_) {},
          ),
          const SizedBox(height: 1600.0),
        ],
      ),
    );
  }
}

/// Android reports its own touch slop (about 8 dp); a widget test's default
/// is 18. [phoneSlop] null is the test default.
Future<ScrollController> _pumpHome(
  WidgetTester tester,
  List<V3MissedStackItem> items, {
  double? phoneSlop = 8.0,
  bool reduceMotion = false,
  double topSpace = 0.0,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = const Size(393, 852) * 2
    ..devicePixelRatio = 2.0;
  if (phoneSlop != null) {
    tester.view.gestureSettings = GestureSettings(
      physicalTouchSlop: phoneSlop * 2.0,
    );
  }
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reduceMotion);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final controller = ScrollController();
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        home: _Host(items: items, controller: controller, topSpace: topSpace),
      ),
    ),
  );
  await tester.pump();
  return controller;
}

Offset _onCard(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(V3MissedStack.topCardKey)) +
    const Offset(160.0, 40.0);

Offset _onPeek(WidgetTester tester) {
  final r = tester.getRect(find.byKey(V3MissedStack.peekHitKey));
  return Offset(r.center.dx, r.bottom - 6.0);
}

Offset _onButton(WidgetTester tester) =>
    tester.getCenter(find.byKey(V3MissedStack.primaryButtonKey));

/// A finger drag: ten moves 16 ms apart (normal speed, no fling).
Future<void> _drag(WidgetTester tester, Offset from, double dy) async {
  final g = await tester.startGesture(from);
  for (var i = 0; i < 10; i++) {
    await g.moveBy(Offset(0.0, dy / 10.0));
    await tester.pump(const Duration(milliseconds: 40));
  }
  await g.up();
}

/// A quick flick: 30 px in 40 ms.
Future<void> _flick(WidgetTester tester, Offset from, double dy) => tester
    .timedDragFrom(from, Offset(0.0, dy), const Duration(milliseconds: 40));

void main() {
  group('the cause: Home\'s scroll took the drag on a phone', () {
    testWidgets('phone slop: a swipe up on the card moves to the next, '
        'Home stays', (tester) async {
      final scroll = await _pumpHome(tester, _five.take(3).toList());
      await _drag(tester, _onCard(tester), -80.0);
      await tester.pumpAndSettle();
      expect(scroll.offset, 0.0);
      expect(_topName(tester), 'Laundry');
    });

    testWidgets('phone slop: the card follows the finger and the one behind '
        'slides forward', (tester) async {
      await _pumpHome(tester, _five.take(3).toList());
      final g = await tester.startGesture(_onCard(tester));
      for (var i = 0; i < 5; i++) {
        await g.moveBy(const Offset(0.0, -12.0));
        await tester.pump(const Duration(milliseconds: 40));
      }
      final top = tester.widget<V3StackSlot>(
        find.descendant(
          of: find.byKey(V3MissedStack.topCardKey),
          matching: find.byType(V3StackSlot),
        ),
      );
      expect(top.pose.dy, lessThan(-20.0));
      final behind = tester.widget<V3StackSlot>(
        find.descendant(
          of: find.byKey(V3MissedStack.layerKey(1)),
          matching: find.byType(V3StackSlot),
        ),
      );
      expect(behind.pose.dy, lessThan(V3MissedStack.kPeek1));
      expect(behind.pose.scale, greaterThan(V3MissedStack.kPeek1WidthFactor));
      await g.up();
      await tester.pumpAndSettle();
    });

    testWidgets(
      '(b) while Home still coasts, a touch stops Home (Flutter '
      'ignores pointers on a flinging page); the next swipe is the stack\'s',
      (tester) async {
        final scroll = await _pumpHome(
          tester,
          _five.take(3).toList(),
          topSpace: 500.0,
        );
        await tester.flingFrom(
          tester.getCenter(find.byKey(const ValueKey<String>('above'))),
          const Offset(0.0, -60.0),
          1500.0,
        );
        // Home's slow last stretch: it looks still but is scrolling.
        var frames = 0;
        while (scroll.position.activity!.velocity.abs() >= 200.0 ||
            frames < 2) {
          await tester.pump(const Duration(milliseconds: 16));
          frames++;
        }
        expect(scroll.position.isScrollingNotifier.value, isTrue);
        await _drag(tester, _onCard(tester), -80.0);
        await tester.pumpAndSettle();
        expect(_topName(tester), 'Wedding loan');
        final before = scroll.offset;
        await _drag(tester, _onCard(tester), -80.0);
        await tester.pumpAndSettle();
        expect(_topName(tester), 'Laundry');
        expect(scroll.offset, before);
      },
    );
  });

  group('where the finger starts', () {
    for (final speed in <String>['drag', 'flick']) {
      Future<void> go(WidgetTester t, Offset from, double dy) =>
          speed == 'drag' ? _drag(t, from, dy) : _flick(t, from, dy);

      testWidgets('$speed up on the top card', (tester) async {
        final scroll = await _pumpHome(tester, _five.take(3).toList());
        await go(tester, _onCard(tester), -60.0);
        await tester.pumpAndSettle();
        expect(_topName(tester), 'Laundry');
        expect(scroll.offset, 0.0);
      });

      testWidgets('$speed up on the peek edge', (tester) async {
        final scroll = await _pumpHome(tester, _five.take(3).toList());
        await go(tester, _onPeek(tester), -60.0);
        await tester.pumpAndSettle();
        expect(_topName(tester), 'Laundry');
        expect(scroll.offset, 0.0);
      });

      testWidgets('$speed up on a button', (tester) async {
        final scroll = await _pumpHome(tester, _five.take(3).toList());
        await go(tester, _onButton(tester), -60.0);
        await tester.pumpAndSettle();
        expect(_topName(tester), 'Laundry');
        expect(scroll.offset, 0.0);
      });

      testWidgets('$speed down on the top card goes to the previous', (
        tester,
      ) async {
        final scroll = await _pumpHome(tester, _five.take(3).toList());
        await go(tester, _onCard(tester), 60.0);
        await tester.pumpAndSettle();
        expect(_topName(tester), 'Car insurance');
        expect(scroll.offset, 0.0);
      });
    }
  });

  group('Home still scrolls', () {
    testWidgets('from outside the stack', (tester) async {
      final scroll = await _pumpHome(tester, _five.take(3).toList());
      await _drag(
        tester,
        tester.getCenter(find.byKey(const ValueKey<String>('above'))),
        -80.0,
      );
      await tester.pumpAndSettle();
      expect(scroll.offset, greaterThan(40.0));
      expect(_topName(tester), 'Wedding loan');
    });

    testWidgets('mostly sideways on the stack', (tester) async {
      await _pumpHome(tester, _five.take(3).toList());
      final g = await tester.startGesture(_onCard(tester));
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(6.0, -4.0));
        await tester.pump(const Duration(milliseconds: 40));
      }
      await g.up();
      await tester.pumpAndSettle();
      expect(_topName(tester), 'Wedding loan');
    });

    testWidgets('a stack of one: no peek, a drag only nudges it (V3.12o) '
        'and it springs back', (tester) async {
      final scroll = await _pumpHome(tester, _five.take(1).toList());
      expect(find.byKey(V3MissedStack.peekHitKey), findsNothing);
      await _drag(tester, _onCard(tester), -80.0);
      await tester.pumpAndSettle();
      expect(scroll.offset, 0.0);
      expect(_topName(tester), 'Wedding loan');
      expect(find.byKey(V3MissedStack.layerKey(1)), findsNothing);
    });
  });

  group('every stack', () {
    for (final n in <int>[2, 3, 4, 5]) {
      testWidgets('$n cards: up to the next, down back', (tester) async {
        final scroll = await _pumpHome(tester, _five.take(n).toList());
        await _drag(tester, _onCard(tester), -80.0);
        await tester.pumpAndSettle();
        expect(_topName(tester), 'Laundry');
        await _drag(tester, _onCard(tester), 80.0);
        await tester.pumpAndSettle();
        expect(_topName(tester), 'Wedding loan');
        expect(scroll.offset, 0.0);
      });
    }

    testWidgets('after Mark as paid clears a card', (tester) async {
      await _pumpHome(tester, _five.take(3).toList());
      await tester.tap(find.byKey(V3MissedStack.primaryButtonKey));
      await tester.pumpAndSettle();
      expect(_topName(tester), 'Laundry');
      await _drag(tester, _onCard(tester), -80.0);
      await tester.pumpAndSettle();
      expect(_topName(tester), 'Car insurance');
    });

    testWidgets('after the month changes (a new list)', (tester) async {
      await _pumpHome(tester, _five.take(3).toList());
      tester
          .state<_HostState>(find.byType(_Host))
          .setItems(_five.skip(2).toList());
      await tester.pumpAndSettle();
      expect(_topName(tester), 'Car insurance');
      await _drag(tester, _onCard(tester), -80.0);
      await tester.pumpAndSettle();
      expect(_topName(tester), 'Pet daycare');
    });

    testWidgets('with the test default slop as well', (tester) async {
      final scroll = await _pumpHome(
        tester,
        _five.take(3).toList(),
        phoneSlop: null,
      );
      await _drag(tester, _onCard(tester), -80.0);
      await tester.pumpAndSettle();
      expect(_topName(tester), 'Laundry');
      expect(scroll.offset, 0.0);
    });
  });

  testWidgets('Reduce Motion: a swipe still changes the card, Home stays', (
    tester,
  ) async {
    final scroll = await _pumpHome(
      tester,
      _five.take(3).toList(),
      reduceMotion: true,
    );
    await _drag(tester, _onCard(tester), -80.0);
    await tester.pumpAndSettle();
    expect(_topName(tester), 'Laundry');
    expect(scroll.offset, 0.0);
  });

  testWidgets('screen reader: "Show next missed payment"', (tester) async {
    final handle = tester.ensureSemantics();
    await _pumpHome(tester, _five.take(3).toList());
    final node = tester.getSemantics(
      find.bySemanticsLabel(RegExp('^Missed payment 1 of 3')),
    );
    node.owner!.performAction(
      node.id,
      SemanticsAction.customAction,
      CustomSemanticsAction.getIdentifier(
        const CustomSemanticsAction(label: 'Show next missed payment'),
      ),
    );
    await tester.pumpAndSettle();
    expect(_topName(tester), 'Laundry');
    handle.dispose();
  });
}
