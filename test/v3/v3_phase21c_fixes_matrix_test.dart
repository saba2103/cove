// V3.21ac item 3: the Phase 21c fixes across their whole range.
// 1. The missed stack (V3.21v) for every ordered pair of card kinds: at rest
//    the stack is the top card's height, the swipe eases between the two
//    heights with no step at the commit, and it ends at the new top's
//    height; at 393 and 320 wide, at 200% text and with bold text.
// 2. The time picker (V3.21x) with 0 to 6 busy bands at 393 and 320 wide,
//    with and without bold and 200% text: nothing overflows, no two names
//    paint over each other, and the line under the ruler is the grey line,
//    the clash line or names the bands under the marker.
// 3. The Activity labels and the Bills widget (V3.21w) in every state: the
//    digits weigh what the letters weigh; the tick strokes as its ring;
//    nothing overflows at 393 and 320 wide, 200% text and bold text.
// 4. The Free together headline (V3.21y) at every hour and half hour of a
//    day with plans, 12- and 24-hour: a table written from the rule.
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/home/widgets/bills_widget.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/pickers/picker_maths.dart';
import 'package:cove/v3/pickers/v3_time_picker.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:cove/v3/widgets/v3_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

// ---------------------------------------------------------------------------
// The text and width matrix every widget runs through.

class _Look {
  final double width;
  final double scale;
  final bool bold;
  const _Look(this.width, this.scale, this.bold);
  @override
  String toString() =>
      '${width.toInt()} wide, ${(scale * 100).toInt()}%${bold ? ', bold' : ''}';
}

const _looks = <_Look>[
  _Look(393, 1, false),
  _Look(320, 1, false),
  _Look(393, 2, false),
  _Look(320, 2, false),
  _Look(393, 1, true),
  _Look(320, 2, true),
];

void _setLook(WidgetTester tester, _Look l, {double height = 852}) {
  tester.view
    ..physicalSize = Size(l.width, height) * 2
    ..devicePixelRatio = 2.0;
  tester.platformDispatcher.textScaleFactorTestValue = l.scale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(boldText: l.bold);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

// ---------------------------------------------------------------------------
// 1. The missed stack.

V3MissedStackItem _item(V3MissedStackKind kind) => V3MissedStackItem(
  kind: kind,
  id: '${kind.name}|2026-10-25',
  name: switch (kind) {
    V3MissedStackKind.bill => 'Laundry',
    V3MissedStackKind.emi => 'Wedding loan',
    V3MissedStackKind.saving => 'Gift fund',
  },
  amount: switch (kind) {
    V3MissedStackKind.bill => 1500,
    V3MissedStackKind.emi => 25201,
    V3MissedStackKind.saving => 4000,
  },
  dueDate: DateTime(2026, 10, 25),
  dueOn: '2026-10-25',
);

const double _under = V3MissedStack.kPeekZone3 + V3Space.md;
const ValueKey<String> _belowKey = ValueKey<String>('below');

Future<void> _pumpStack(
  WidgetTester tester,
  List<V3MissedStackItem> items,
  _Look look,
) async {
  await loadV3GoldenAssets(tester);
  _setLook(tester, look, height: 1400);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        home: Material(
          type: MaterialType.transparency,
          child: ColoredBox(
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
                  const SizedBox(key: _belowKey, height: 40.0),
                ],
              ),
            ),
          ),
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
        .last,
  );
  return (card.key! as ValueKey<String>).value.substring(
    'v3_missed_stack_card_'.length,
  );
}

typedef _Frame = ({String top, double stack, double below});

Future<List<_Frame>> _swipe(WidgetTester tester, double dy) async {
  final frames = <_Frame>[];
  void rec() => frames.add((
    top: _topId(tester),
    stack: _stackH(tester),
    below: _belowTop(tester),
  ));
  rec();
  final g = await tester.startGesture(
    tester.getTopLeft(find.byKey(V3MissedStack.topCardKey)) +
        const Offset(140.0, 40.0),
  );
  for (var i = 0; i < (dy.abs() / 10.0).round(); i++) {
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

// ---------------------------------------------------------------------------
// 2. The time picker.

int _t(int h, [int m = 0]) => h * 60 + m;

double _x(int m) => m / kPickerTimeStep * kPickerTimeStepPx;

/// 0 to 6 bands: back to back, overlapping and spread, with short and long
/// names.
const _bandSets = <List<V3BusyBand>>[
  [],
  [V3BusyBand(900, 960, 'Dentist')],
  [V3BusyBand(900, 930, 'Dentist appointment'), V3BusyBand(930, 990, 'Gym')],
  [
    V3BusyBand(900, 960, 'Dentist'),
    V3BusyBand(930, 990, 'Call with Amma'),
    V3BusyBand(1200, 1260, 'Dinner with the Menons'),
  ],
  [
    V3BusyBand(540, 600, 'Standup'),
    V3BusyBand(600, 615, 'Coffee'),
    V3BusyBand(615, 690, 'Design review with Ancy'),
    V3BusyBand(900, 960, 'Dentist'),
  ],
  [
    V3BusyBand(900, 915, 'A very long name for a short thing'),
    V3BusyBand(900, 960, 'Same start'),
    V3BusyBand(915, 930, 'Next quarter'),
    V3BusyBand(920, 1000, 'Off the steps'),
    V3BusyBand(1000, 1060, 'School pickup'),
  ],
  [
    V3BusyBand(420, 450, 'Walk'),
    V3BusyBand(450, 480, 'Breakfast'),
    V3BusyBand(900, 960, 'Dentist'),
    V3BusyBand(940, 1000, 'Gym'),
    V3BusyBand(960, 975, 'Call'),
    V3BusyBand(1260, 1320, 'Movie'),
  ],
];

class _PickerHost extends StatelessWidget {
  final int minutes;
  final List<V3BusyBand> busy;
  const _PickerHost(this.minutes, this.busy);

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (c) => Center(
          child: TextButton(
            onPressed: () => showV3TimePicker(c, minutes: minutes, busy: busy),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

/// The bands under a minute (start inclusive, end exclusive).
List<V3BusyBand> _under_(List<V3BusyBand> busy, int m) => [
  for (final b in busy)
    if (b.start <= m && m < b.end) b,
];

// ---------------------------------------------------------------------------
// 3. Activity labels and the Bills widget.

final _car = V3CommitmentFixtures.today().subscriptions.firstWhere(
  (s) => s.name == 'Car insurance',
);

V3BillsWidgetData _bills(V3BillsState state) => V3BillsWidgetData(
  state: state,
  leftAmount: 3600,
  totalMonthAmount: 146000,
  monthName: 'October',
  nextCommitment: _car,
  dueDate: DateTime(2026, 10, 22),
  upcomingBillCount: 3,
  firstUpcomingBillName: 'Car insurance',
);

/// The half-width Home cell at this screen width (two cells, 12 apart).
double _cell(double width) => (width - 40 - 12) / 2;

Future<void> _pumpCell(
  WidgetTester tester,
  _Look look,
  Widget child, {
  double? width,
}) async {
  _setLook(tester, look);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width ?? _cell(look.width), child: child),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

List<(String, TextStyle)> _runs(WidgetTester tester) {
  final rich = tester.widget<RichText>(
    find.descendant(of: find.byType(V3Section), matching: find.byType(RichText)),
  );
  final out = <(String, TextStyle)>[];
  void walk(InlineSpan span, TextStyle inherited) {
    if (span is! TextSpan) return;
    final style = inherited.merge(span.style);
    if (span.text != null) out.add((span.text!, style));
    for (final c in span.children ?? const <InlineSpan>[]) {
      walk(c, style);
    }
  }

  walk(rich.text, const TextStyle());
  return out;
}

// ---------------------------------------------------------------------------
// 4. The headline: a day with plans. Busy 6 to 7 AM, 7:40 AM to 1 PM, 2 to
// 5 PM, 5:30 to 9 PM; the day ends at 11 PM. Free windows (30 min or more,
// from 6 AM): 7 to 7:40 AM, 1 to 2 PM, 5 to 5:30 PM, 9 to 11 PM.

const _plans = HomeSignals(
  busyIntervalsToday: [
    BusySpan(startMinutes: 360, endMinutes: 420),
    BusySpan(startMinutes: 460, endMinutes: 780),
    BusySpan(startMinutes: 840, endMinutes: 1020),
    BusySpan(startMinutes: 1050, endMinutes: 1260),
  ],
);

const _night = ('All done for today.', 'Sleep well, you two.');
const _afternoon = ('Spends are on track.', 'Nice. Keep it going.');
const _morningFrom7 = ('A full day ahead.', 'Free together from 7:00.');
const _morningFrom1 = ('A full day ahead.', 'Free together from 1:00.');
const _freeAt9 = ('Free at 9:00.', 'Movie night?');

/// Every hour and half hour: (12-hour headline, 24-hour headline), written
/// from the rule (5 AM to noon morning, noon to 5 PM afternoon, 5 PM to 10 PM
/// evening, night otherwise; inside a window the morning and evening lines
/// name its end; before a window they name the next start as before).
final _table = <String, (HomeHeadline, HomeHeadline)>{
  for (final t in ['00', '01', '02', '03', '04'])
    for (final m in ['00', '30']) '$t:$m': (_night, _night),
  // Morning, before the first window: from 7:00.
  for (final t in ['05:00', '05:30', '06:00', '06:30'])
    t: (_morningFrom7, _morningFrom7),
  // Inside 7 to 7:40 AM.
  for (final t in ['07:00', '07:30'])
    t: (
      ('A full day ahead.', 'Free together until 7:40 AM.'),
      ('A full day ahead.', 'Free together until 07:40.'),
    ),
  // Busy until 1 PM: the next window, from 1:00.
  for (final t in [
    '08:00', '08:30', '09:00', '09:30', '10:00', '10:30', '11:00', '11:30',
  ])
    t: (_morningFrom1, _morningFrom1),
  for (final t in [
    '12:00', '12:30', '13:00', '13:30', '14:00', '14:30', '15:00', '15:30',
    '16:00', '16:30',
  ])
    t: (_afternoon, _afternoon),
  // Inside 5 to 5:30 PM.
  '17:00': (
    ('Free until 5:30 PM.', 'Movie night?'),
    ('Free until 17:30.', 'Movie night?'),
  ),
  // At 5:30 the window has ended: the next one, from 9:00.
  for (final t in ['17:30', '18:00', '18:30', '19:00', '19:30', '20:00', '20:30'])
    t: (_freeAt9, _freeAt9),
  // Inside 9 to 11 PM.
  for (final t in ['21:00', '21:30'])
    t: (
      ('Free until 11 PM.', 'Movie night?'),
      ('Free until 23:00.', 'Movie night?'),
    ),
  for (final t in ['22:00', '22:30', '23:00', '23:30']) t: (_night, _night),
};

void main() {
  group('1. the missed stack at every card-height pair', () {
    final kinds = V3MissedStackKind.values;
    for (final look in _looks) {
      testWidgets('every ordered pair, $look', (tester) async {
        // Each card's height on its own, as the top card.
        final h = <V3MissedStackKind, double>{};
        for (final k in kinds) {
          await _pumpStack(tester, [_item(k)], look);
          h[k] = _topCardH(tester);
        }
        expect(h.values.toSet().length, greaterThan(1), reason: 'heights differ');
        for (final a in kinds) {
          for (final b in kinds) {
            if (a == b) continue;
            final third = kinds.firstWhere((k) => k != a && k != b);
            final why = '${a.name} -> ${b.name}, $look';
            // Up: [a, b, third] brings b on top.
            await _pumpStack(tester, [_item(a), _item(b), _item(third)], look);
            expect(_stackH(tester), moreOrLessEquals(h[a]! + _under), reason: why);
            final up = await _swipe(tester, -80);
            _expectSmooth(up, h[a]!, h[b]!, why);
            expect(_topId(tester), _item(b).id, reason: why);
            // Down: [a, third, b] brings the last card (b) back on top.
            await _pumpStack(tester, [_item(a), _item(third), _item(b)], look);
            final down = await _swipe(tester, 80);
            _expectSmooth(down, h[a]!, h[b]!, '$why (down)');
            expect(_topId(tester), _item(b).id, reason: '$why (down)');
            expect(tester.takeException(), isNull, reason: why);
          }
        }
      }, timeout: const Timeout(Duration(minutes: 3)));
    }
  });

  group('2. the time picker with 0 to 6 busy bands', () {
    test('laid out: no two names paint over each other, every set, '
        '393 and 320 wide, bold or not', () {
      for (final busy in _bandSets) {
        for (final width in [393.0 - 80, 320.0 - 80, 393.0, 320.0]) {
          for (final bold in [false, true]) {
            for (var m = 360; m <= 1380; m += 5) {
              final names = layoutV3RulerNames(
                busy: busy,
                offset: _x(m),
                width: width,
                boldText: bold,
              ).where((n) => n.fit != V3RulerNameFit.hidden).toList();
              for (var i = 0; i < names.length; i++) {
                for (var j = i + 1; j < names.length; j++) {
                  expect(
                    names[i].rect.overlaps(names[j].rect),
                    isFalse,
                    reason: '${busy.length} bands, ${names[i].band.name} / '
                        '${names[j].band.name} at $m, $width wide, bold $bold',
                  );
                }
              }
            }
          }
        }
      }
    });

    for (final look in _looks) {
      testWidgets('opened on and off the bands, $look', (tester) async {
        for (final busy in _bandSets) {
          final marks = <int>{_t(12), for (final b in busy) b.start + 5};
          for (final m in marks) {
            final why = '${busy.length} bands at $m, $look';
            _setLook(tester, look, height: look.width == 320 ? 568 : 852);
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpWidget(_PickerHost(m, busy));
            await tester.tap(find.text('open'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: why);
            final note = tester.widget<V3InlineMonoText>(
              find.byKey(V3TimePicker.noteKey),
            );
            final here = _under_(busy, m);
            if (here.isEmpty) {
              expect(note.text, V3TimePicker.greyLine, reason: why);
            } else {
              final names = here.map((b) => b.name).toList();
              final named = names.every(note.text.contains);
              final clash = note.text.startsWith('Clashes with ');
              expect(named || clash, isTrue, reason: '$why: "${note.text}"');
              if (!clash) {
                expect(note.text, pickerBusyLine(here), reason: why);
                // The names line never wraps (V3.21x item 2).
                expect(note.maxLines, 1, reason: why);
                expect(note.overflow, TextOverflow.ellipsis, reason: why);
              }
            }
          }
        }
      }, timeout: const Timeout(Duration(minutes: 3)));
    }
  });

  group('3. Activity labels and the Bills widget', () {
    final now = DateTime(2026, 12, 28, 10);
    final days = [
      now,
      now.subtract(const Duration(days: 1)),
      DateTime(2026, 12, 26),
      DateTime(2026, 12, 1),
      DateTime(2026, 11, 30),
    ];

    for (final look in _looks) {
      testWidgets('Activity labels: digits weigh as letters, $look', (
        tester,
      ) async {
        for (final d in days) {
          final label = v3ActivityDay(d, now);
          await _pumpCell(
            tester,
            look,
            V3Section(label: label, monoDigits: true),
            width: look.width - 40,
          );
          expect(tester.takeException(), isNull, reason: label);
          final runs = _runs(tester);
          expect(runs.map((r) => r.$1).join(), label);
          final letters = runs.where((r) => !RegExp(r'\d').hasMatch(r.$1));
          final digits = runs.where((r) => RegExp(r'^\d+$').hasMatch(r.$1));
          if (RegExp(r'\d').hasMatch(label)) expect(digits, isNotEmpty);
          for (final dg in digits) {
            expect(dg.$2.fontFamily, 'SpaceMonoCove', reason: label);
            for (final l in letters) {
              expect(dg.$2.fontWeight, l.$2.fontWeight, reason: label);
            }
          }
        }
      });

      testWidgets('the Bills widget in every state, $look', (tester) async {
        for (final state in V3BillsState.values) {
          await _pumpCell(
            tester,
            look,
            V3BillsWidget(
              data: _bills(state),
              onTap: () {},
              onMarkPaid: () {},
            ),
          );
          expect(tester.takeException(), isNull, reason: '$state');
          final card = find.byKey(V3BillsWidget.cardKey);
          expect(card, findsOneWidget, reason: '$state');
          final ticks = find.descendant(
            of: card,
            matching: find.byWidgetPredicate(
              (w) => w is V3Icon && w.icon == V3IconKey.tick,
            ),
          );
          final tickPaint = find.descendant(
            of: ticks,
            matching: find.byType(CustomPaint),
          );
          switch (state) {
            case V3BillsState.toPay:
              final button = find.byKey(V3BillsWidget.markPaidButtonKey);
              final ring = tester.widget<Container>(
                find.descendant(
                  of: button,
                  matching: find.byWidgetPredicate(
                    (w) => w is Container && w.decoration is ShapeDecoration,
                  ),
                ),
              );
              final side =
                  ((ring.decoration! as ShapeDecoration).shape as CircleBorder)
                      .side;
              expect(side.width, V3Size.iconStroke);
              expect(
                tickPaint,
                paints..path(strokeWidth: side.width),
                reason: '$state',
              );
            case V3BillsState.paid:
            case V3BillsState.allPaid:
              expect(
                tickPaint.first,
                paints..path(strokeWidth: V3Size.iconStroke),
                reason: '$state',
              );
            case V3BillsState.nothingDue:
            case V3BillsState.upcoming:
            case V3BillsState.empty:
              expect(ticks, findsNothing, reason: '$state');
          }
        }
      });
    }
  });

  group('4. the Free together headline through a day with plans', () {
    test('the table covers every hour and half hour', () {
      expect(_table, hasLength(48));
    });

    for (final MapEntry(key: t, value: (h12, h24)) in _table.entries) {
      test(t, () {
        final now = DateTime(
          2026,
          10,
          21,
          int.parse(t.substring(0, 2)),
          int.parse(t.substring(3)),
        );
        expect(composeHomeHeadline(_plans, now), h12, reason: '12-hour');
        expect(
          composeHomeHeadline(_plans, now, use24Hour: true),
          h24,
          reason: '24-hour',
        );
      });
    }
  });
}

/// No step at the commit, the stack between the two heights, the page below
/// one way only by the difference at most, ending at the new top's height.
void _expectSmooth(List<_Frame> frames, double from, double to, String why) {
  final lo = (from < to ? from : to) + _under;
  final hi = (from < to ? to : from) + _under;
  final commit = frames.indexWhere((f) => f.top != frames.first.top);
  expect(commit, greaterThan(0), reason: '$why: the swipe commits');
  expect(
    frames[commit].stack,
    moreOrLessEquals(frames[commit - 1].stack, epsilon: 0.5),
    reason: '$why: no step at the commit',
  );
  for (final f in frames) {
    expect(f.stack, inInclusiveRange(lo - 0.01, hi + 0.01), reason: why);
  }
  expect(frames.last.stack, moreOrLessEquals(to + _under), reason: why);
  final d = to - from;
  final b0 = frames.first.below;
  for (var i = 1; i < frames.length; i++) {
    final step = frames[i].below - frames[i - 1].below;
    expect(step * d.sign, greaterThanOrEqualTo(-0.01), reason: '$why $i');
    expect(
      (frames[i].below - b0).abs(),
      lessThanOrEqualTo(d.abs() + 0.01),
      reason: '$why $i',
    );
  }
  expect(frames.last.below - b0, moreOrLessEquals(d), reason: why);
}
