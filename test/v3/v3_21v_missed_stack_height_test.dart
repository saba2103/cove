// V3.21v (finding 6): the missed stack's height follows the swipe. At drag
// progress p it is the top card's height eased to the next card's by |p|, so
// the page below moves with the finger and nothing jumps at the commit.
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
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

// A bill is the shortest card (two buttons on one line), an EMI the tallest
// (three buttons, two lines of them).
final V3MissedStackItem _bill = _item(
  V3MissedStackKind.bill,
  'Laundry',
  1500,
  day: 20,
);
final V3MissedStackItem _emi = _item(
  V3MissedStackKind.emi,
  'Wedding loan',
  25201,
);
final V3MissedStackItem _saving = _item(
  V3MissedStackKind.saving,
  'Gift fund',
  4000,
);

/// Short on top, tall next, the saving before it.
final List<V3MissedStackItem> _shortThenTall = <V3MissedStackItem>[
  _bill,
  _emi,
  _saving,
];

/// Tall on top, the short bill before it (a swipe down goes shorter).
final List<V3MissedStackItem> _tallThenShort = <V3MissedStackItem>[
  _emi,
  _saving,
  _bill,
];

const double _under = V3MissedStack.kPeekZone3 + V3Space.md;
const ValueKey<String> _belowKey = ValueKey<String>('below');

class _Host extends StatefulWidget {
  final List<V3MissedStackItem> items;
  const _Host({super.key, required this.items});

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late List<V3MissedStackItem> items = widget.items;

  void setItems(List<V3MissedStackItem> next) => setState(() => items = next);

  @override
  void didUpdateWidget(covariant _Host oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.items, oldWidget.items)) items = widget.items;
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: V3Colors.bg,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 100, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3MissedStack(
            items: items,
            onOpen: (_) {},
            onPrimary: (_) {},
            onSecondary: (_) {},
          ),
          const SizedBox(
            key: _belowKey,
            height: 40.0,
            child: ColoredBox(color: Color(0xFFFFFFFF)),
          ),
        ],
      ),
    ),
  );
}

final GlobalKey<_HostState> _hostKey = GlobalKey<_HostState>();

Future<void> _pump(
  WidgetTester tester,
  List<V3MissedStackItem> items, {
  double width = 393.0,
  double height = 852.0,
  double textScale = 1.0,
  bool reduceMotion = false,
}) async {
  await loadV3GoldenAssets(tester);
  final size = Size(width, height);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reduceMotion);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  // A fresh stack each time (no rise from the last one's top card).
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Material(
          type: MaterialType.transparency,
          child: _Host(key: _hostKey, items: items),
        ),
      ),
    ),
  );
  await tester.pump();
}

double _stackH(WidgetTester tester) =>
    tester.getSize(find.byKey(V3MissedStack.stackKey)).height;

double _topCardH(WidgetTester tester) =>
    tester.getSize(find.byKey(V3MissedStack.topCardKey)).height;

double _belowTop(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(_belowKey)).dy;

String _topId(WidgetTester tester) {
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
        // Under reduce motion the outgoing card fades out first; the
        // current card is the last.
        .last,
  );
  return (card.key! as ValueKey<String>).value.substring(
    'v3_missed_stack_card_'.length,
  );
}

/// The top card's drag progress, read from its pose (`dy = -150 p` either
/// way while moving; the dropping card is layer -1).
double _progressUp(WidgetTester tester) {
  final slot = tester.widget<V3StackSlot>(
    find.descendant(
      of: find.byKey(V3MissedStack.topCardKey),
      matching: find.byType(V3StackSlot),
    ),
  );
  return -slot.pose.dy / V3MissedStack.kSwipeLift;
}

/// Each card's height at rest, as the top card, at this width and text size.
Future<Map<String, double>> _restHeights(
  WidgetTester tester,
  List<V3MissedStackItem> items, {
  double width = 393.0,
  double height = 852.0,
  double textScale = 1.0,
}) async {
  final out = <String, double>{};
  for (final it in items) {
    await _pump(
      tester,
      <V3MissedStackItem>[it],
      width: width,
      height: height,
      textScale: textScale,
    );
    out[it.id] = _topCardH(tester);
  }
  return out;
}

class _Frame {
  final String top;
  final double stack;
  final double below;
  _Frame(this.top, this.stack, this.below);
}

/// A swipe of [dy] (negative is up) in 10 px steps, 16 ms apart, then the
/// settle; every frame recorded.
Future<List<_Frame>> _swipe(WidgetTester tester, double dy) async {
  final frames = <_Frame>[];
  void rec() =>
      frames.add(_Frame(_topId(tester), _stackH(tester), _belowTop(tester)));
  rec();
  final g = await tester.startGesture(
    tester.getTopLeft(find.byKey(V3MissedStack.topCardKey)) +
        const Offset(160.0, 40.0),
  );
  final steps = (dy.abs() / 10.0).round();
  for (var i = 0; i < steps; i++) {
    await g.moveBy(Offset(0.0, dy.sign * 10.0));
    await tester.pump(const Duration(milliseconds: 16));
    rec();
  }
  await g.up();
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    rec();
  }
  return frames;
}

/// No step at the commit, the stack between the two heights, the page below
/// moving one way only and by the difference at most.
void _expectSmooth(List<_Frame> frames, double from, double to) {
  final lo = (from < to ? from : to) + _under;
  final hi = (from < to ? to : from) + _under;
  final commit = frames.indexWhere((f) => f.top != frames.first.top);
  expect(commit, greaterThan(0), reason: 'the swipe commits');
  // The frame of the commit draws the stack at the height of the frame
  // before it: the settle ends with no step.
  expect(
    frames[commit].stack,
    moreOrLessEquals(frames[commit - 1].stack, epsilon: 0.5),
  );
  for (final f in frames) {
    expect(f.stack, inInclusiveRange(lo - 0.01, hi + 0.01));
  }
  expect(frames.last.stack, moreOrLessEquals(to + _under));
  // The page below: one way only, never past the end, by the difference.
  final b0 = frames.first.below;
  final d = to - from;
  for (var i = 1; i < frames.length; i++) {
    final step = frames[i].below - frames[i - 1].below;
    expect(step * d.sign, greaterThanOrEqualTo(-0.01), reason: 'frame $i');
    expect(
      (frames[i].below - b0).abs(),
      lessThanOrEqualTo(d.abs() + 0.01),
      reason: 'frame $i',
    );
  }
  expect(frames.last.below - b0, moreOrLessEquals(d));
}

void main() {
  testWidgets('the cards differ in height (the cause)', (tester) async {
    final h = await _restHeights(tester, _shortThenTall);
    expect(h[_emi.id]! - h[_bill.id]!, greaterThan(40.0));
  });

  testWidgets('at rest the stack is the top card\'s height', (tester) async {
    for (final items in <List<V3MissedStackItem>>[
      _shortThenTall,
      _tallThenShort,
    ]) {
      await _pump(tester, items);
      expect(_stackH(tester), moreOrLessEquals(_topCardH(tester) + _under));
    }
  });

  testWidgets('a swipe up from a short to a tall card: the height follows '
      'the drag and does not step after the settle', (tester) async {
    final h = await _restHeights(tester, _shortThenTall);
    final from = h[_bill.id]!;
    final to = h[_emi.id]!;
    await _pump(tester, _shortThenTall);
    // At several points of the drag the height is the eased one.
    final g = await tester.startGesture(
      tester.getTopLeft(find.byKey(V3MissedStack.topCardKey)) +
          const Offset(160.0, 40.0),
    );
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(0.0, -10.0));
      await tester.pump(const Duration(milliseconds: 16));
      final p = _progressUp(tester);
      expect(
        _stackH(tester),
        moreOrLessEquals(from + (to - from) * p + _under, epsilon: 0.01),
        reason: 'p = $p',
      );
    }
    expect(_progressUp(tester), greaterThan(0.5));
    await g.up();
    await tester.pumpAndSettle();
    expect(_topId(tester), _emi.id);
    expect(_stackH(tester), moreOrLessEquals(to + _under));

    // The whole swipe, frame by frame, on a fresh stack.
    await _pump(tester, _shortThenTall);
    _expectSmooth(await _swipe(tester, -80.0), from, to);
    expect(_topId(tester), _emi.id);
  });

  testWidgets('a swipe down from a tall to a short card: no step either', (
    tester,
  ) async {
    final h = await _restHeights(tester, _tallThenShort);
    await _pump(tester, _tallThenShort);
    _expectSmooth(await _swipe(tester, 80.0), h[_emi.id]!, h[_bill.id]!);
    expect(_topId(tester), _bill.id);
  });

  testWidgets('a spring back returns to the top card\'s height and never '
      'passes it', (tester) async {
    await _pump(tester, _shortThenTall);
    final rest = _stackH(tester);
    final frames = await _swipe(tester, -30.0);
    expect(frames.every((f) => f.top == _bill.id), isTrue);
    for (final f in frames) {
      expect(f.stack, greaterThanOrEqualTo(rest - 0.01));
    }
    expect(frames.last.stack, moreOrLessEquals(rest));
  });

  testWidgets('one card: the stack does not move', (tester) async {
    await _pump(tester, <V3MissedStackItem>[_bill]);
    final rest = _stackH(tester);
    final below = _belowTop(tester);
    final frames = await _swipe(tester, -80.0);
    for (final f in frames) {
      expect(f.stack, rest);
      expect(f.below, below);
    }
  });

  testWidgets('a set that changes while moving settles at the top card\'s '
      'height', (tester) async {
    final heights = await _restHeights(tester, <V3MissedStackItem>[_saving]);
    await _pump(tester, _shortThenTall);
    final g = await tester.startGesture(
      tester.getTopLeft(find.byKey(V3MissedStack.topCardKey)) +
          const Offset(160.0, 40.0),
    );
    for (var i = 0; i < 5; i++) {
      await g.moveBy(const Offset(0.0, -10.0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // The next card changes (same count): the height eases to the new one.
    _hostKey.currentState!.setItems(<V3MissedStackItem>[_bill, _saving, _emi]);
    await tester.pump(const Duration(milliseconds: 16));
    final rest = _topCardH(tester);
    final p = _progressUp(tester);
    expect(p, greaterThan(0.0));
    expect(
      _stackH(tester),
      moreOrLessEquals(
        rest + (heights[_saving.id]! - rest) * p + _under,
        epsilon: 0.01,
      ),
    );
    // A card leaves while moving: the stack stops at the top card's height.
    _hostKey.currentState!.setItems(<V3MissedStackItem>[_bill, _saving]);
    await tester.pump();
    const under2 = V3MissedStack.kPeekZone2 + V3Space.md;
    expect(_stackH(tester), moreOrLessEquals(_topCardH(tester) + under2));
    await g.up();
    await tester.pumpAndSettle();
    expect(_stackH(tester), moreOrLessEquals(_topCardH(tester) + under2));
  });

  testWidgets('a card that changes height on top resizes the stack with it', (
    tester,
  ) async {
    await _pump(tester, _shortThenTall);
    final before = _stackH(tester);
    _hostKey.currentState!.setItems(<V3MissedStackItem>[
      _item(
        V3MissedStackKind.bill,
        'Laundry',
        1500,
        day: 20,
      ).copyWithName('Laundry and dry cleaning for the whole house'),
      _emi,
      _saving,
    ]);
    await tester.pump();
    expect(_stackH(tester), greaterThan(before));
    expect(_stackH(tester), moreOrLessEquals(_topCardH(tester) + _under));
  });

  testWidgets('reduce motion: no easing, the height changes with the card', (
    tester,
  ) async {
    final h = await _restHeights(tester, _shortThenTall);
    await _pump(tester, _shortThenTall, reduceMotion: true);
    final frames = await _swipe(tester, -80.0);
    final commit = frames.indexWhere((f) => f.top != _bill.id);
    expect(commit, greaterThan(0));
    for (final f in frames) {
      final card = f.top == _bill.id ? h[_bill.id]! : h[_emi.id]!;
      expect(f.stack, moreOrLessEquals(card + _under), reason: f.top);
    }
  });

  testWidgets('320 wide at 200% text: the swipe is smooth too', (tester) async {
    final h = await _restHeights(
      tester,
      _shortThenTall,
      width: 320.0,
      height: 1400.0,
      textScale: 2.0,
    );
    expect(h[_emi.id]! - h[_bill.id]!, greaterThan(40.0));
    await _pump(
      tester,
      _shortThenTall,
      width: 320.0,
      height: 1400.0,
      textScale: 2.0,
    );
    expect(_stackH(tester), moreOrLessEquals(h[_bill.id]! + _under));
    _expectSmooth(await _swipe(tester, -80.0), h[_bill.id]!, h[_emi.id]!);
    expect(tester.takeException(), isNull);
  });

  group('goldens: a short top card and a tall next card', () {
    for (final width in <double>[393.0, 320.0]) {
      final label = '${width.toInt()}dp';
      testWidgets('at rest, $label', (tester) async {
        await _pump(tester, _shortThenTall, width: width, height: 560.0);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            '../golden/goldens/v3_21v_missed_stack_short_tall_rest.$label.light.png',
          ),
        );
      });
      testWidgets('mid-drag, $label', (tester) async {
        await _pump(tester, _shortThenTall, width: width, height: 560.0);
        final g = await tester.startGesture(
          tester.getTopLeft(find.byKey(V3MissedStack.topCardKey)) +
              const Offset(160.0, 40.0),
        );
        await g.moveBy(const Offset(0.0, -75.0));
        await tester.pump();
        expect(_progressUp(tester), moreOrLessEquals(0.5));
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            '../golden/goldens/v3_21v_missed_stack_short_tall_drag.$label.light.png',
          ),
        );
        await g.up();
        await tester.pumpAndSettle();
      });
    }
  });
}

extension on V3MissedStackItem {
  V3MissedStackItem copyWithName(String name) => V3MissedStackItem(
    kind: kind,
    id: id,
    name: name,
    amount: amount,
    dueDate: dueDate,
    dueOn: dueOn,
  );
}
