// V3.14i: the pickers of who and which (change 61, Goal by 67), Pause, Move,
// Add to what's there? and Pays from as a menu under its row (67).
import 'dart:io';

import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/pickers/picker_maths.dart';
import 'package:cove/v3/pickers/v3_choice_pickers.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/move_plan.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:cove/v3/widgets/v3_pays_from_menu.dart';
import 'package:cove/v3/widgets/v3_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _saba = V3AvatarPerson(name: 'Saba');
const _ancy = V3AvatarPerson(name: 'Ancy');

/// Opens [open] from a button and keeps what it resolves to.
class _Host extends StatelessWidget {
  final Future<Object?> Function(BuildContext) open;
  final void Function(Object?) done;
  const _Host(this.open, this.done);

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (c) => Center(
          child: TextButton(
            onPressed: () async => done(await open(c)),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

Future<List<Object?>> _open(
  WidgetTester tester,
  Future<Object?> Function(BuildContext) open, {
  Size size = const Size(393, 852),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final got = <Object?>[];
  await tester.pumpWidget(_Host(open, got.add));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return got;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

const _goals = [
  V3GoalOption(
    id: 'g1',
    name: 'Emergency fund',
    putIn: 180000,
    target: 300000,
    when: 'Done by May 2027',
  ),
  V3GoalOption(
    id: 'g3',
    name: 'Goa trip',
    putIn: 0,
    target: 50000,
    when: 'Starts 25 Nov',
    started: false,
  ),
];

/// The fixture couple: Saba (you) and Ancy.
const _people = V3TimePeople(
  viewerId: 'saba',
  partnerId: 'ancy',
  partnerName: 'Ancy',
);

void main() {
  group('Who and Who puts in (61)', () {
    testWidgets('three face tiles; one tap picks and closes', (tester) async {
      final got = await _open(
        tester,
        (c) => showV3WhoPicker(
          c,
          current: V3WhoPick.both,
          you: _saba,
          partner: _ancy,
        ),
      );
      expect(find.text('WHO'), findsOneWidget);
      for (final t in ['Saba', 'Ancy', 'Both', 'You', 'Your partner', 'Together']) {
        expect(find.text(t), findsOneWidget);
      }
      expect(
        find.descendant(
          of: find.byKey(V3FaceTiles.tileKey(V3WhoPick.both)),
          matching: find.byType(V3AvatarStack),
        ),
        findsOneWidget,
      );
      final avatar = tester.widget<V3AvatarStack>(
        find.descendant(
          of: find.byKey(V3FaceTiles.tileKey(V3WhoPick.you)),
          matching: find.byType(V3AvatarStack),
        ),
      );
      expect(avatar.size.diameter, 44);
      // The pick is white with a 1.5 ink outline.
      final on = tester.widget<Material>(
        find.ancestor(
          of: find.byKey(V3FaceTiles.tileKey(V3WhoPick.both)),
          matching: find.byType(Material),
        ).first,
      );
      expect(on.color, V3Colors.paper);
      // Buttons named for who they are, the pick selected.
      expect(
        tester.getSemantics(find.byKey(V3FaceTiles.tileKey(V3WhoPick.you))),
        matchesSemantics(
          label: 'Saba',
          value: 'You',
          isButton: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      await _tap(tester, find.byKey(V3FaceTiles.tileKey(V3WhoPick.partner)));
      expect(got, [V3WhoPick.partner]);
      expect(find.byType(V3Picker), findsNothing);
    });

    testWidgets('Who puts in shows each share, 50-50 for Both', (tester) async {
      final got = await _open(
        tester,
        (c) => showV3WhoPutsInPicker(
          c,
          current: V3WhoPick.both,
          you: _saba,
          partner: _ancy,
          amount: 15000,
          monthly: true,
        ),
      );
      expect(find.text('WHO PUTS IN'), findsOneWidget);
      expect(find.text('Of ₹15,000 a month.'), findsOneWidget);
      expect(find.textContaining('₹15,000', findRichText: true), findsWidgets);
      expect(
        find.descendant(
          of: find.byKey(V3FaceTiles.tileKey(V3WhoPick.both)),
          matching: find.text('₹7,500 each', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(find.text('Custom'), findsNothing);
      await _tap(tester, find.byKey(V3FaceTiles.tileKey(V3WhoPick.you)));
      expect(got, [V3WhoPick.you]);
    });

    test('half each to the paisa', () {
      expect(pickerHalfShare(15000), 7500);
      expect(pickerHalfShare(10001), 5000.5);
    });
  });

  group('Which fund (61)', () {
    test('one line on what each fund is, from its name', () {
      expect(pickerFundKindLine('Parag Parikh Flexi Cap'), 'Flexi cap');
      expect(
        pickerFundKindLine('HDFC Liquid Fund'),
        'Liquid, for the short term',
      );
      expect(pickerFundKindLine('UTI Nifty 50 Index'), 'Index, the top 50');
      expect(
        pickerFundKindLine('Axis Small Cap'),
        'Small cap, rides higher and lower',
      );
      expect(pickerFundKindLine('Kuvera gold'), isNull);
    });

    testWidgets('the app\'s funds; one tap picks; + New types one', (
      tester,
    ) async {
      final got = await _open(
        tester,
        (c) => showV3FundPicker(
          c,
          funds: const ['HDFC Liquid Fund', 'UTI Nifty 50 Index'],
          current: 'HDFC Liquid Fund',
        ),
      );
      expect(find.text('WHICH FUND'), findsOneWidget);
      expect(find.text('Liquid, for the short term'), findsOneWidget);
      expect(find.text('Index, the top 50'), findsOneWidget);
      expect(
        find.text('Only the name. Cove never connects to your fund house.'),
        findsOneWidget,
      );
      // Funds are only the app's: no frame example sneaks in.
      expect(find.text('Axis Small Cap'), findsNothing);
      await _tap(tester, find.byKey(V3PickerRows.rowKey('UTI Nifty 50 Index')));
      expect((got.single as V3FundPick).name, 'UTI Nifty 50 Index');

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(V3PickerRows.rowKey('+ New')));
      expect((got.last as V3FundPick).typeNew, isTrue);
    });
  });

  group('Goal (61, 67)', () {
    testWidgets('green strips and the When line in both states', (
      tester,
    ) async {
      final got = await _open(
        tester,
        (c) => showV3GoalPicker(c, goals: _goals, current: 'g1'),
      );
      expect(find.text('GOAL'), findsOneWidget);
      expect(find.text('₹1.8L of ₹3L', findRichText: true), findsOneWidget);
      expect(find.text('₹0 of ₹50K', findRichText: true), findsOneWidget);
      final fill = tester.widget<ColoredBox>(
        find.byKey(V3GoalStrip.fillKey('g1')),
      );
      expect(fill.color, V3Colors.good);
      final strip = tester.getSize(
        find.ancestor(
          of: find.byKey(V3GoalStrip.fillKey('g1')),
          matching: find.byType(SizedBox),
        ).first,
      );
      expect(strip.height, 3);
      expect(
        tester.getSize(find.byKey(V3GoalStrip.fillKey('g1'))).width,
        closeTo(strip.width * 0.6, 1),
      );
      // An empty goal still shows a sliver.
      expect(
        tester.getSize(find.byKey(V3GoalStrip.fillKey('g3'))).width,
        greaterThan(0),
      );
      Color colourOf(String id) {
        final t = tester.widget<RichText>(
          find
              .descendant(
                of: find.byKey(ValueKey<String>('v3_picker_goal_when_$id')),
                matching: find.byType(RichText),
              )
              .first,
        );
        return t.text.style?.color ??
            (t.text as TextSpan).children!.first.style!.color!;
      }

      expect(find.text('Done by May 2027', findRichText: true), findsOneWidget);
      expect(colourOf('g1'), V3Colors.goodText);
      expect(find.text('Starts 25 Nov', findRichText: true), findsOneWidget);
      expect(colourOf('g3'), V3Colors.graphite);
      expect(find.text('No goal'), findsOneWidget);
      await _tap(tester, find.byKey(V3PickerRows.rowKey('No goal')));
      final pick = got.single as V3GoalPick;
      expect(pick.id, isNull);
      expect(pick.newGoal, isFalse);
    });
  });

  group('Pause a habit (61)', () {
    Future<DateTime?> noDate(BuildContext _, DateTime _) async => null;

    testWidgets('previews, and Done keeps it', (tester) async {
      final today = DateTime.utc(2026, 10, 21);
      final got = await _open(
        tester,
        (c) => showV3PausePicker(c, today: today, pickDate: noDate),
      );
      expect(find.text('PAUSE FOR'), findsOneWidget);
      expect(find.text('Back on Sat 24 Oct', findRichText: true), findsOneWidget);
      expect(
        find.text('The streak waits. Rest days aren’t used.'),
        findsOneWidget,
      );
      for (final d in ['1 day', '3 days', '1 week', '2 weeks']) {
        expect(find.text(d, findRichText: true), findsOneWidget);
      }
      for (var i = 0; i < 15; i++) {
        expect(find.byKey(V3PausePicker.dayKey(i)), findsOneWidget);
      }
      expect(find.text('Today, Wed 21 Oct'), findsOneWidget);
      expect(find.text('Two weeks on'), findsOneWidget);
      expect(find.byKey(V3PausePicker.pickDateKey), findsOneWidget);
      // A switch tap previews, it does not close.
      await _tap(tester, find.byKey(V3PausePicker.lengthKey(14)));
      expect(find.byType(V3PausePicker), findsOneWidget);
      expect(find.text('Back on Wed 4 Nov', findRichText: true), findsOneWidget);
      expect(got, isEmpty);
      await _tap(tester, find.byKey(V3PausePicker.doneKey));
      expect(got, [DateTime.utc(2026, 11, 4)]);
    });

    testWidgets('Pick a date opens the day picker and previews it', (
      tester,
    ) async {
      final today = DateTime.utc(2026, 10, 21);
      var asked = false;
      final got = await _open(
        tester,
        (c) => showV3PausePicker(
          c,
          today: today,
          pickDate: (_, back) async {
            asked = true;
            expect(back, DateTime.utc(2026, 10, 24));
            return DateTime.utc(2026, 10, 30);
          },
        ),
      );
      await _tap(tester, find.byKey(V3PausePicker.pickDateKey));
      expect(asked, isTrue);
      expect(find.text('Back on Fri 30 Oct', findRichText: true), findsOneWidget);
      await _tap(tester, find.byKey(V3PausePicker.doneKey));
      expect(got, [DateTime.utc(2026, 10, 30)]);
    });
  });

  group('Move a plan (61)', () {
    test('where each way puts it', () {
      final wed = DateTime.utc(2026, 10, 21);
      const half7 = 19 * 60 + 30;
      expect(pickerMoveSlot(PickerMove.laterToday, wed, half7, 60), (
        day: wed,
        start: 21 * 60,
      ));
      expect(
        pickerMoveSlot(PickerMove.tomorrow, wed, half7, 60)!.day,
        DateTime.utc(2026, 10, 22),
      );
      expect(
        pickerMoveSlot(PickerMove.weekend, wed, half7, 60)!.day,
        DateTime.utc(2026, 10, 24),
      );
      // A Saturday plan goes to Sunday; a late plan has no Later today.
      expect(
        pickerMoveSlot(
          PickerMove.weekend,
          DateTime.utc(2026, 10, 24),
          half7,
          60,
        )!.day,
        DateTime.utc(2026, 10, 25),
      );
      expect(pickerMoveSlot(PickerMove.laterToday, wed, 23 * 60, 60), isNull);
      expect(pickerMoveWhen(wed, 21 * 60), 'Wed 21 · 9 PM');
      expect(
        pickerMoveLine(wed, half7, tells: 'Ancy'),
        'Now Wed 21 Oct, 7:30 PM. Ancy gets told once you pick.',
      );
    });

    List<V3MoveOption> options() {
      // Ancy's own Call with Amma on Thu 22 at 7:30 PM (fixture calendar).
      final call = PlanInput(
        id: 'call',
        title: 'Call with Amma',
        start: DateTime(2026, 10, 22, 19, 30),
        end: DateTime(2026, 10, 22, 20, 30),
        owner: 'ancy',
      );
      return movePlanOptions(
        planId: 'movie',
        owner: kOwnerBoth,
        day: DateTime.utc(2026, 10, 21),
        start: 19 * 60 + 30,
        length: 60,
        plans: [call],
        people: _people,
        now: DateTime(2026, 10, 21, 18, 30),
      );
    }

    test('free and busy lines from the calendars, in words', () {
      final o = options();
      expect(o.map((x) => x.move), PickerMove.values);
      expect(o[0].who, 'Both free');
      expect(o[0].free, isTrue);
      expect(o[1].who, 'Ancy has Call with Amma');
      expect(o[1].free, isFalse);
      expect(o[2].who, 'Both free');
    });

    testWidgets('each way with its time and who is free; nothing until a '
        'pick', (tester) async {
      final o = options();
      final got = await _open(
        tester,
        (c) => showV3MovePicker(
          c,
          name: 'Movie night',
          day: DateTime.utc(2026, 10, 21),
          start: 19 * 60 + 30,
          options: o,
          tells: 'Ancy',
        ),
      );
      expect(find.text('MOVE IT TO'), findsOneWidget);
      expect(find.text('Movie night', findRichText: true), findsOneWidget);
      expect(
        find.text(
          'Now Wed 21 Oct, 7:30 PM. Ancy gets told once you pick.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('Wed 21 · 9 PM', findRichText: true), findsOneWidget);
      expect(find.text('Thu 22 · 7:30 PM', findRichText: true), findsOneWidget);
      expect(find.text('Sat 24 · 7:30 PM', findRichText: true), findsOneWidget);
      // Free in green ink with a tick, busy in burnt; both in words.
      final free = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('v3_picker_move_who_laterToday')),
          matching: find.text('Both free'),
        ),
      );
      expect(free.style!.color, V3Colors.goodText);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('v3_picker_move_who_laterToday')),
          matching: find.byType(V3Icon),
        ),
        findsOneWidget,
      );
      final busy = tester.widget<Text>(find.text('Ancy has Call with Amma'));
      expect(busy.style!.color, V3Colors.burnt);
      expect(got, isEmpty, reason: 'nothing is picked or sent yet');
      await _tap(tester, find.byKey(V3PickerRows.rowKey('This weekend')));
      expect((got.single as V3MovePick).option!.move, PickerMove.weekend);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(V3PickerRows.rowKey('Pick a day and time')));
      expect((got.last as V3MovePick).option, isNull);
    });
  });

  group("Add to what's there? (Bring in)", () {
    testWidgets('Add to it or Keep it separate, one tap', (tester) async {
      final got = await _open(
        tester,
        (c) => showV3AddToWhatsTherePicker(
          c,
          kind: 'Mutual funds',
          worth: 242500,
          putIn: 220000,
        ),
      );
      expect(find.text('YOU ALREADY HAVE MUTUAL FUNDS'), findsOneWidget);
      expect(
        find.text('Add to what’s there?', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Worth ₹2,42,500 now, put in ₹2,20,000.', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Put in and worth go up by what you bring in',
            findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('A second Mutual funds row, with its own name',
            findRichText: true),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(V3PickerRows.rowKey('Keep it separate')));
      expect(got, [false]);
    });
  });

  group('Pays from as a menu under its row (67)', () {
    const accounts = [
      V3PaysFromAccount(
        id: 'hdfc',
        bank: 'HDFC Bank',
        kind: 'Savings',
        last4: '7781',
        owners: [_saba],
      ),
      V3PaysFromAccount(
        id: 'icici',
        bank: 'ICICI Bank',
        kind: 'Salary',
        last4: '2290',
        owners: [_ancy],
      ),
    ];

    Future<({List<String> picked, List<int> added})> pump(
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final picked = <String>[];
      final added = <int>[];
      String? selected = 'hdfc';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (c, set) => Padding(
                padding: const EdgeInsets.fromLTRB(20, 120, 20, 0),
                child: Column(
                  children: [
                    const Text('Due on'),
                    V3PaysFromRow(
                      rowKey: const ValueKey('row'),
                      accounts: accounts,
                      selectedId: selected,
                      onPicked: (id) => set(() {
                        picked.add(id);
                        selected = id;
                      }),
                      onAddAccount: (_) async {
                        added.add(1);
                        return 'icici';
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      return (picked: picked, added: added);
    }

    bool chevronUp(WidgetTester tester) => tester
        .widgetList<V3Icon>(
          find.descendant(
            of: find.byKey(const ValueKey('row')),
            matching: find.byType(V3Icon),
          ),
        )
        .any((i) => i.icon == V3IconKey.chevronUp);

    testWidgets('opens right under the row, picks, closes on the pick', (
      tester,
    ) async {
      final r = await pump(tester);
      expect(find.text('HDFC Bank ••7781', findRichText: true), findsOneWidget);
      expect(chevronUp(tester), isFalse);
      await tester.tap(find.byKey(const ValueKey('row')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3PaysFromRow.menuKey), findsOneWidget);
      expect(chevronUp(tester), isTrue);
      expect(find.text('PAYS FROM'), findsOneWidget);
      final row = tester.getRect(find.byKey(const ValueKey('row')));
      final card = tester.getRect(find.byType(V3PaysFromMenu));
      expect(card.top, greaterThan(row.bottom));
      expect(card.top - row.bottom, lessThan(24));
      expect(card.right, closeTo(row.right - 6, 1));
      expect(card.width, closeTo(280 - 12, 1));
      // The pick on mist with a check.
      final on = tester.widget<Material>(
        find.ancestor(
          of: find.byKey(V3PaysFromRow.accountKey('hdfc')),
          matching: find.byType(Material),
        ).first,
      );
      expect(on.color, V3Colors.mist);
      expect(find.text('Salary · ••2290', findRichText: true), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(V3PaysFromRow.accountKey('icici'))),
        matchesSemantics(
          label: 'ICICI Bank, Salary, ending 2290',
          isButton: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(find.byKey(V3PaysFromRow.accountKey('icici')));
      await tester.pumpAndSettle();
      expect(r.picked, ['icici']);
      expect(find.byKey(V3PaysFromRow.menuKey), findsNothing);
      expect(chevronUp(tester), isFalse);
      expect(find.text('ICICI Bank ••2290', findRichText: true), findsOneWidget);
    });

    testWidgets('an outside tap closes it and picks nothing', (tester) async {
      final r = await pump(tester);
      await tester.tap(find.byKey(const ValueKey('row')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 800));
      await tester.pumpAndSettle();
      expect(find.byKey(V3PaysFromRow.menuKey), findsNothing);
      expect(r.picked, isEmpty);
      expect(chevronUp(tester), isFalse);
    });

    testWidgets('+ Add an account opens its flow and picks the new one', (
      tester,
    ) async {
      final r = await pump(tester);
      await tester.tap(find.byKey(const ValueKey('row')));
      await tester.pumpAndSettle();
      expect(find.text('Add an account'), findsOneWidget);
      await tester.tap(find.byKey(V3PaysFromRow.addKey));
      await tester.pumpAndSettle();
      expect(r.added, [1]);
      expect(r.picked, ['icici']);
    });
  });

  group('not built here (PROPOSED 4)', () {
    test('the two-word check and the approval stay', () {
      expect(V3InviteScreen.wordsKey, const ValueKey('v3_invite_words'));
      expect(V3JoinScreen.wordsKey, const ValueKey('v3_join_words'));
      final invite = File('lib/v3/joining/v3_invite_screen.dart')
          .readAsStringSync();
      expect(invite, contains('key: V3InviteScreen.wordsKey'));
      final join = File('lib/v3/joining/v3_join_screen.dart').readAsStringSync();
      expect(join, contains('V3JoinScreen.wordsKey'));
    });
  });

  group('old pickers have no caller', () {
    test('the replaced sheets are gone', () {
      final lib = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .map((f) => f.readAsStringSync())
          .join('\n');
      for (final name in [
        'V3SavingWhoPutsInSheet',
        'V3BringInPaysFromSheet',
        'V3BringInGoalSheet',
        'V3BringInAddToWhatsThereSheet',
        'V3HabitPauseSheet',
        'showChoicePicker',
      ]) {
        expect(lib.contains(name), isFalse, reason: name);
      }
    });
  });
}
