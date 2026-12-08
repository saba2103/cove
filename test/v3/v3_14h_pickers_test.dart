// V3.14h: one picker anatomy (changes 61, 63) with Time (57, 59), Day of the
// month (59, 61), How long, Remind, Repeats and By when (63).
import 'dart:ui' show Tristate;

import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/pickers/picker_maths.dart';
import 'package:cove/v3/pickers/v3_day_picker.dart';
import 'package:cove/v3/pickers/v3_row_pickers.dart';
import 'package:cove/v3/pickers/v3_time_picker.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_picker.dart';
import 'package:cove/v3/widgets/v3_popup.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'picker_test_helpers.dart';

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
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final got = <Object?>[];
  await tester.pumpWidget(_Host(open, got.add));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return got;
}

void main() {
  group('maths', () {
    test('the ruler snaps to 15 minutes inside the day', () {
      expect(snapPickerTime(7), 0);
      expect(snapPickerTime(8), 15);
      expect(snapPickerTime(19 * 60 + 22), 19 * 60 + 15);
      expect(snapPickerTime(-40), 0);
      expect(snapPickerTime(24 * 60 + 30), kPickerTimeLast);
    });

    test('AM | PM jumps 12 hours and keeps the minutes', () {
      expect(pickerTimeHalf(7 * 60 + 30, pm: true), 19 * 60 + 30);
      expect(pickerTimeHalf(19 * 60 + 30, pm: false), 7 * 60 + 30);
      expect(pickerTimeHalf(19 * 60, pm: true), 19 * 60);
      expect(pickerTimeHalf(0, pm: true), 12 * 60);
      expect(pickerTimeHalf(12 * 60, pm: false), 0);
    });

    test('a clash says so in words', () {
      const amma = V3BusyBand(19 * 60, 19 * 60 + 30, 'Call with Amma');
      expect(pickerClashAt(19 * 60 + 15, [amma]), amma);
      expect(pickerClashAt(19 * 60 + 30, [amma]), isNull);
      expect(
        pickerClashLine(amma),
        'Clashes with Call with Amma, 7 to 7:30 PM.',
      );
      expect(
        pickerClashLine(const V3BusyBand(11 * 60, 13 * 60, 'Lunch')),
        'Clashes with Lunch, 11 AM to 1 PM.',
      );
    });

    test('OFTEN: the five most used, most used first, or the usual list', () {
      expect(pickerOftenTimes(const []), kPickerOftenFallback);
      expect(
        pickerOftenTimes([420, 1170, 1170, 1170, 420, 600, 660, 720, 780]),
        [1170, 420, 600, 660, 720],
      );
    });

    test('ordinals', () {
      expect(
        [1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 31].map(pickerOrdinal).toList(),
        [
          '1st',
          '2nd',
          '3rd',
          '4th',
          '11th',
          '12th',
          '13th',
          '21st',
          '22nd',
          '23rd',
          '31st',
        ],
      );
    });

    test('short months use their last day for 29, 30 and 31', () {
      expect(pickerDayIn(2027, 2, 29), 28);
      expect(pickerDayIn(2027, 2, 31), 28);
      expect(pickerDayIn(2028, 2, 30), 29);
      expect(pickerDayIn(2026, 11, 31), 30);
      expect(pickerDayIn(2026, 12, 31), 31);
      expect(pickerDayIn(2026, 11, 12, lastDay: true), 30);
    });

    test('the next three dates of a day of the month', () {
      final today = DateTime(2026, 12, 8);
      expect(pickerNextMonthly(today, 12).map(pickerDayMonth).toList(), [
        '12 Dec',
        '12 Jan',
        '12 Feb',
      ]);
      expect(pickerNextMonthly(today, 8).first, DateTime.utc(2026, 12, 8));
      expect(pickerNextMonthly(today, 2).map(pickerDayMonth).toList(), [
        '2 Jan',
        '2 Feb',
        '2 Mar',
      ]);
      expect(
        pickerNextMonthly(
          DateTime(2027, 1, 5),
          31,
        ).map(pickerDayMonth).toList(),
        ['31 Jan', '28 Feb', '31 Mar'],
      );
      expect(
        pickerNextMonthly(
          DateTime(2027, 1, 5),
          1,
          lastDay: true,
        ).map(pickerDayMonth).toList(),
        ['31 Jan', '28 Feb', '31 Mar'],
      );
    });

    test('Remind: the real time each choice rings', () {
      const start = 19 * 60 + 30;
      expect(
        [for (final m in kPickerRemindMinutes) pickerRemindRings(m, start)],
        ['7:30 PM', '7:25 PM', '7:20 PM', '7:15 PM', '7:00 PM', '6:30 PM'],
      );
      final eve = pickerEveningBefore(start);
      expect(eve, 1410);
      expect(pickerRemindRings(eve, start), '8 PM');
      expect(pickerRemindName(eve, start), 'The evening before');
      expect(pickerRemindName(10, start), '10 min before');
      expect(pickerRemindName(60, start), '1 h before');
      expect(pickerRemindName(null, start), 'No reminder');
      expect(
        pickerRemindLine(10, start, bothPhones: true),
        'Rings at 7:20 PM, on both phones.',
      );
      expect(pickerRemindLine(10, start, bothPhones: false), 'Rings at 7:20 PM.');
    });

    test('Repeats: the pattern in words and the next dates', () {
      final sat = DateTime(2026, 10, 24);
      expect(
        [for (final r in PickerRepeat.values) pickerRepeatPattern(r, sat)],
        [
          'Sat 24 Oct',
          'From Sat 24',
          'Mon to Fri',
          'Saturdays',
          'The 24th',
          'Every 24 Oct',
        ],
      );
      expect(
        pickerRepeatLine(PickerRepeat.everyWeek, sat),
        'Next: Sat 24 Oct, Sat 31 Oct, Sat 7 Nov.',
      );
      expect(
        pickerRepeatLine(PickerRepeat.weekdays, sat),
        'Next: Mon 26 Oct, Tue 27 Oct, Wed 28 Oct.',
      );
      expect(pickerRepeatLine(PickerRepeat.once, sat), 'Just Sat 24 Oct.');
      expect(
        pickerRepeatLine(PickerRepeat.everyMonth, DateTime(2027, 1, 31)),
        'Next: 31 Jan, 28 Feb, 31 Mar.',
      );
    });

    test('By when: what each month takes, from the goal', () {
      final today = DateTime(2026, 10, 21);
      expect(pickerByWhenMonths(today), [
        (2027, 3),
        (2027, 6),
        (2027, 12),
        (2028, 6),
      ]);
      expect(pickerByWhenPerMonth(120000, today, 2027, 6), 15000);
      expect(pickerByWhenPerMonth(120000, today, 2027, 3), 24000);
      expect(pickerByWhenPerMonth(120000, today, 2027, 12), 8572);
      expect(pickerByWhenPerMonth(0, today, 2027, 12), 0);
      expect(
        pickerByWhenMonths(today, current: '2027-09'),
        contains((2027, 9)),
      );
    });
  });

  group('the anatomy', () {
    testWidgets('a caps label, a hero, a line, the rule, then rows', (
      tester,
    ) async {
      await _open(
        tester,
        (c) => showV3RemindPicker(c, minutes: 10, start: 19 * 60 + 30),
      );
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.text('REMIND'), findsOneWidget);
      expect(find.byKey(V3PickerHero.heroKey), findsOneWidget);
      expect(find.byKey(V3Picker.lineKey), findsOneWidget);
      expect(find.byKey(V3Picker.ruleKey), findsOneWidget);
      final row = tester.getSize(find.byKey(V3PickerRows.rowKey('5 min before')));
      expect(row.height, greaterThanOrEqualTo(52));
    });

    testWidgets('rows read as radio buttons, the pick selected', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _open(
        tester,
        (c) => showV3RemindPicker(c, minutes: 10, start: 19 * 60 + 30),
      );
      final picked = tester.getSemantics(
        find.byKey(V3PickerRows.rowKey('10 min before')),
      );
      expect(picked.label, '10 min before, 7:20 PM');
      expect(picked.flagsCollection.isSelected, Tristate.isTrue);
      expect(picked.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      expect(picked.flagsCollection.isButton, isTrue);
      final other = tester.getSemantics(
        find.byKey(V3PickerRows.rowKey('At the time')),
      );
      expect(other.flagsCollection.isSelected, isNot(Tristate.isTrue));
      handle.dispose();
    });
  });

  group('Time', () {
    testWidgets('slides in 15-minute steps, AM | PM follows, Done keeps it', (
      tester,
    ) async {
      final got = await _open(
        tester,
        (c) => showV3TimePicker(c, minutes: 11 * 60 + 30),
      );
      expect(find.text('PICK A TIME'), findsOneWidget);
      expect(timePickerShows(tester), '11:30 AM');
      await slideTimePicker(tester, 15);
      expect(timePickerShows(tester), '11:45 AM');
      await slideTimePicker(tester, 30);
      expect(timePickerShows(tester), '12:15 PM');
      // A slide of 20 minutes snaps to the nearest stop.
      await slideTimePicker(tester, 20);
      expect(timePickerShows(tester), '12:30 PM');
      await tapTimePickerDone(tester);
      expect(got, [12 * 60 + 30]);
    });

    testWidgets('AM | PM jumps 12 hours and keeps the minutes', (tester) async {
      final got = await _open(
        tester,
        (c) => showV3TimePicker(c, minutes: 7 * 60 + 45),
      );
      await tester.tap(find.byKey(V3TimePicker.pmKey));
      await tester.pumpAndSettle();
      expect(timePickerShows(tester), '7:45 PM');
      await tester.tap(find.byKey(V3TimePicker.amKey));
      await tester.pumpAndSettle();
      expect(timePickerShows(tester), '7:45 AM');
      await tapTimePickerDone(tester);
      expect(got, [7 * 60 + 45]);
    });

    testWidgets('the day runs 12 AM to 11:45 PM', (tester) async {
      final got = await _open(tester, (c) => showV3TimePicker(c, minutes: 30));
      await slideTimePicker(tester, -120);
      expect(timePickerShows(tester), '12:00 AM');
      await tester.tap(find.byKey(V3TimePicker.pmKey));
      await tester.pumpAndSettle();
      expect(timePickerShows(tester), '12:00 PM');
      await slideTimePicker(tester, 15 * 60);
      expect(timePickerShows(tester), '11:45 PM');
      await tapTimePickerDone(tester);
      expect(got, [kPickerTimeLast]);
    });

    testWidgets('an OFTEN chip sets the time in one tap, in ink', (
      tester,
    ) async {
      final got = await _open(
        tester,
        (c) => showV3TimePicker(c, minutes: 9 * 60),
      );
      expect(find.text('OFTEN'), findsOneWidget);
      for (final t in kPickerOftenFallback) {
        expect(find.byKey(V3TimePicker.oftenKey(t)), findsOneWidget);
      }
      await tester.tap(find.byKey(V3TimePicker.oftenKey(18 * 60 + 35)));
      await tester.pumpAndSettle();
      expect(timePickerShows(tester), '6:35 PM');
      await tapTimePickerDone(tester);
      expect(got, [18 * 60 + 35]);
    });

    testWidgets('a busy band names itself and a clash turns the line burnt', (
      tester,
    ) async {
      await _open(
        tester,
        (c) => showV3TimePicker(
          c,
          minutes: 18 * 60 + 45,
          busy: const [V3BusyBand(19 * 60, 19 * 60 + 30, 'Call with Amma')],
        ),
      );
      expect(find.text(V3TimePicker.greyLine), findsOneWidget);
      await slideTimePicker(tester, 30);
      final note = tester.widget<V3InlineMonoText>(
        find.byKey(V3TimePicker.noteKey),
      );
      expect(note.text, 'Clashes with Call with Amma, 7 to 7:30 PM.');
      expect(note.proseStyle.color, V3Colors.burnt);
      await slideTimePicker(tester, 30);
      expect(find.text(V3TimePicker.greyLine), findsOneWidget);
    });

    testWidgets('the ruler is adjustable: up and down are 15 minutes', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _open(
        tester,
        (c) => showV3TimePicker(
          c,
          minutes: 18 * 60 + 45,
          busy: const [V3BusyBand(19 * 60, 19 * 60 + 30, 'Call with Amma')],
        ),
      );
      final ruler = find.byKey(V3TimePicker.rulerKey);
      var node = tester.getSemantics(ruler);
      expect(node.flagsCollection.isSlider, isTrue);
      expect(node.value, '6:45 PM');
      expect(node.increasedValue, '7:00 PM');
      tester.semantics.performAction(
        find.semantics.byValue('6:45 PM'),
        SemanticsAction.increase,
      );
      await tester.pumpAndSettle();
      node = tester.getSemantics(ruler);
      expect(
        node.value,
        '7:00 PM. Clashes with Call with Amma, 7 to 7:30 PM.',
      );
      handle.dispose();
    });
  });

  group('Day of the month', () {
    Future<void> month(
      WidgetTester tester,
      DateTime today,
      String name,
      int days,
      int lead,
    ) async {
      await _open(
        tester,
        (c) => showV3DayOfMonthPicker(c, day: 12, today: today),
      );
      expect(find.text('$name, as it falls'), findsOneWidget);
      for (var d = 1; d <= days; d++) {
        expect(find.byKey(V3DayOfMonthPicker.dayKey(d)), findsOneWidget);
      }
      expect(find.byKey(V3DayOfMonthPicker.dayKey(days + 1)), findsNothing);
      // The 1st sits under its weekday (M T W T F S S).
      final one = tester.getCenter(find.byKey(V3DayOfMonthPicker.dayKey(1)));
      final eight = tester.getCenter(find.byKey(V3DayOfMonthPicker.dayKey(8)));
      expect(one.dx, moreOrLessEquals(eight.dx));
      final mon = tester.getCenter(
        find.byKey(V3DayOfMonthPicker.dayKey(1 + (7 - lead) % 7)),
      );
      expect(mon.dx, lessThan(one.dx + 1));
    }

    testWidgets('December 2026: 31 days from a Tuesday', (tester) async {
      await month(tester, DateTime(2026, 12, 8), 'December', 31, 1);
      expect(find.text('The 12th, every month'), findsOneWidget);
      expect(find.text('Next: 12 Dec, 12 Jan, 12 Feb.'), findsOneWidget);
    });

    testWidgets('November 2026: 30 days', (tester) async {
      await month(tester, DateTime(2026, 11, 20), 'November', 30, 6);
    });

    testWidgets('February 2027: 28 days', (tester) async {
      await month(tester, DateTime(2027, 2, 1), 'February', 28, 0);
    });

    testWidgets('one tap on a day picks and closes', (tester) async {
      final got = await _open(
        tester,
        (c) => showV3DayOfMonthPicker(c, day: 12, today: DateTime(2026, 12, 8)),
      );
      await tester.tap(find.byKey(V3DayOfMonthPicker.dayKey(20)));
      await tester.pumpAndSettle();
      expect(find.byType(V3DayOfMonthPicker), findsNothing);
      final p = got.single! as V3DayPick;
      expect((p.day, p.lastDay, p.cleared), (20, false, false));
    });

    testWidgets('Last day of the month, and Clear on an optional day', (
      tester,
    ) async {
      final got = await _open(
        tester,
        (c) => showV3DayOfMonthPicker(
          c,
          day: 31,
          lastDay: true,
          today: DateTime(2026, 12, 8),
          allowClear: true,
        ),
      );
      expect(find.text('Last day of the month'), findsWidgets);
      expect(find.text('Next: 31 Dec, 31 Jan, 28 Feb.'), findsOneWidget);
      expect(find.text(V3DayOfMonthPicker.shortMonthsLine), findsOneWidget);
      await tester.ensureVisible(find.byKey(V3DayOfMonthPicker.lastDayKey));
      await tester.tap(find.byKey(V3DayOfMonthPicker.lastDayKey));
      await tester.pumpAndSettle();
      expect((got.single! as V3DayPick).lastDay, isTrue);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(V3DayOfMonthPicker.clearKey));
      await tester.tap(find.byKey(V3DayOfMonthPicker.clearKey));
      await tester.pumpAndSettle();
      expect((got.last! as V3DayPick).cleared, isTrue);
    });

    testWidgets('no Last day where it means nothing', (tester) async {
      await _open(
        tester,
        (c) => showV3DayOfMonthPicker(
          c,
          day: 1,
          today: DateTime(2026, 12, 8),
          allowLastDay: false,
        ),
      );
      expect(find.byKey(V3DayOfMonthPicker.lastDayKey), findsNothing);
    });
  });

  group('the four row pickers', () {
    testWidgets('How long: chips, the real span, one tap', (tester) async {
      final got = await _open(
        tester,
        (c) => showV3TakesPicker(c, minutes: 15, start: 19 * 60 + 30),
      );
      expect(find.text('HOW LONG IT TAKES'), findsOneWidget);
      expect(find.text('7:30 to 7:45 PM, in your day'), findsOneWidget);
      for (final l in ['5 min', '10 min', '15 min', '30 min', '45 min', '1 h', '2 h']) {
        final chip = find.byKey(V3PickerChipGrid.chipKey(l));
        expect(chip, findsOneWidget);
        expect(tester.getSize(chip).height, greaterThanOrEqualTo(48));
      }
      await tester.tap(find.byKey(V3PickerChipGrid.chipKey('1 h')));
      await tester.pumpAndSettle();
      expect(got, [60]);
    });

    testWidgets('Remind: the time each rings, one tap, No reminder', (
      tester,
    ) async {
      final got = await _open(
        tester,
        (c) => showV3RemindPicker(
          c,
          minutes: 10,
          start: 19 * 60 + 30,
          bothPhones: true,
        ),
      );
      expect(find.text('Rings at 7:20 PM, on both phones.'), findsOneWidget);
      for (final (n, v) in const [
        ('At the time', '7:30 PM'),
        ('5 min before', '7:25 PM'),
        ('15 min before', '7:15 PM'),
        ('30 min before', '7:00 PM'),
        ('1 h before', '6:30 PM'),
        ('The evening before', '8 PM'),
        ('No reminder', 'Off'),
      ]) {
        expect(find.byKey(V3PickerRows.rowKey(n)), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(V3PickerRows.rowKey(n)),
            matching: find.text(v),
          ),
          findsOneWidget,
        );
      }
      await tester.tap(find.byKey(V3PickerRows.rowKey('The evening before')));
      await tester.pumpAndSettle();
      expect((got.single! as ({int? minutes})).minutes, 1410);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3PickerRows.rowKey('No reminder')));
      await tester.pumpAndSettle();
      expect((got.last! as ({int? minutes})).minutes, isNull);
    });

    testWidgets('Repeats: the pattern of the real plan, one tap', (
      tester,
    ) async {
      final got = await _open(
        tester,
        (c) => showV3RepeatsPicker(
          c,
          current: PickerRepeat.everyWeek,
          day: DateTime(2026, 10, 24),
        ),
      );
      expect(find.text('Every week'), findsWidgets);
      expect(find.text('Next: Sat 24 Oct, Sat 31 Oct, Sat 7 Nov.'), findsOneWidget);
      expect(find.text('Saturdays'), findsOneWidget);
      expect(find.text('Every 24 Oct'), findsOneWidget);
      await tester.tap(find.byKey(V3PickerRows.rowKey('Every month')));
      await tester.pumpAndSettle();
      expect(got, [PickerRepeat.everyMonth]);
    });

    testWidgets('By when: what each date takes, from the goal', (
      tester,
    ) async {
      final got = await _open(
        tester,
        (c) => showV3ByWhenPicker(
          c,
          monthKey: '2027-06',
          left: 120000,
          today: DateTime(2026, 10, 21),
        ),
      );
      expect(find.text('BY WHEN'), findsOneWidget);
      expect(
        find.text('Puts the last ₹1,20,000 in by Jun 2027.'),
        findsOneWidget,
      );
      for (final (n, v) in const [
        ('Mar 2027', '₹24,000 a month'),
        ('Jun 2027', '₹15,000 a month'),
        ('Dec 2027', '₹8,572 a month'),
        ('Jun 2028', '₹6,000 a month'),
        ('No date', 'Any amount'),
      ]) {
        expect(
          find.descendant(
            of: find.byKey(V3PickerRows.rowKey(n)),
            matching: find.text(v),
          ),
          findsOneWidget,
        );
      }
      await tester.tap(find.byKey(V3PickerRows.rowKey('No date')));
      await tester.pumpAndSettle();
      expect((got.single! as ({String? monthKey})).monthKey, isNull);
    });
  });

  group('200 percent text on 320 x 568', () {
    testWidgets('every picker scrolls and nothing overflows', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final open in <Future<Object?> Function(BuildContext)>[
        (c) => showV3TimePicker(
          c,
          minutes: 19 * 60 + 15,
          busy: const [V3BusyBand(19 * 60, 19 * 60 + 30, 'Call with Amma')],
        ),
        (c) => showV3DayOfMonthPicker(c, day: 12, today: DateTime(2026, 12, 8)),
        (c) => showV3TakesPicker(c, minutes: 15, start: 19 * 60 + 30),
        (c) => showV3RemindPicker(c, minutes: 10, start: 19 * 60 + 30),
        (c) => showV3RepeatsPicker(
          c,
          current: PickerRepeat.everyWeek,
          day: DateTime(2026, 10, 24),
        ),
        (c) => showV3ByWhenPicker(
          c,
          monthKey: '2027-06',
          left: 120000,
          today: DateTime(2026, 10, 21),
        ),
      ]) {
        await _open(tester, open, size: const Size(320, 568));
        expect(tester.takeException(), isNull);
        expect(find.byType(V3Popup), findsOneWidget);
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
      }
    });
  });
}
