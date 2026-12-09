import 'package:clock/clock.dart';
import 'package:cove/v3/pickers/v3_time_picker.dart';
import '../picker_test_helpers.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add_sheet_frame.dart';
import 'package:cove/v3/time/habit_maths.dart';
import 'package:cove/v3/time/habits/habit_form_data.dart';
import 'package:cove/v3/time/habits/habit_reminders.dart';
import 'package:cove/v3/time/habits/habit_sticks.dart';
import 'package:cove/v3/time/habits/habits_data.dart';
import 'package:cove/v3/time/habits/v3_habit_form.dart';
import 'package:cove/v3/time/habits/v3_habit_sticks_page.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/time_data.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/widgets/v3_celebration_queue.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'habits_harness.dart';
import 'time_page_harness.dart';
import 'time_sheets_harness.dart';

final DateTime _today = HabitsFixture.today; // Wed 21 Oct 2026

Finder _text(String s) => find.textContaining(s, findRichText: true);

Future<void> _pump(
  WidgetTester tester, {
  required Widget home,
  V3TimeSources? sources,
  FakeHabitWriter? writer,
  double textScale = 1,
  double width = 411,
  double height = 1300,
}) async {
  tester.view
    ..physicalSize = Size(width, height) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(kTimePageNow), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: habitsOverrides(sources: sources, writer: writer),
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Future<void> _openForm(
  WidgetTester tester, {
  String? id,
  DateTime? startOn,
  FakeHabitWriter? writer,
  double textScale = 1,
  double width = 411,
}) async {
  await _pump(
    tester,
    writer: writer,
    textScale: textScale,
    width: width,
    height: textScale > 1 ? 3000 : 1300,
    home: TimeSheetLauncher(
      open: (ctx) => V3HabitForm.show(ctx, habitId: id, startOn: startOn),
    ),
  );
  await tester.tap(find.byKey(TimeSheetLauncher.openKey));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

bool _dayOn(WidgetTester tester, int d) => isSemantics(
  isToggled: true,
).matches(tester.getSemantics(find.byKey(V3HabitForm.dayKey(d))), {});

/// A daily habit kept every day from [from] to [to], by you (and Ancy when
/// [withAncy], on [ancyDays] of them).
V3TimeSources _sticksSources({
  required DateTime from,
  required DateTime to,
  bool withAncy = false,
  int ancyDays = 0,
}) {
  final checkins = <LocalHabitCheckin>[];
  var i = 0;
  for (var d = from; !d.isAfter(to); d = addDays(d, 1)) {
    checkins.add(checkin('h_s', d, kYou));
    if (withAncy && i < ancyDays) checkins.add(checkin('h_s', d, kAncy));
    i++;
  }
  return V3TimeSources(
    habits: [
      habitRow(
        'h_s',
        'Morning walk',
        whenKind: 'morning',
        whenMinutes: 7 * 60,
        withBoth: withAncy,
        startedOn: isoDate(from),
      ),
    ],
    checkins: checkins,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    V3HabitSticksSeenNotifier.resetTestState();
    V3CelebrationQueue.resetTestState();
  });

  group('how often and its line', () {
    test('every choice has its line', () {
      const base = HabitFormDraft(name: 'Stretch');
      for (final (o, line) in [
        (HabitOften.everyDay, 'Tap any day to make your own.'),
        (HabitOften.weekdays, 'Tap any day to make your own.'),
        (HabitOften.weekends, 'Tap any day to make your own.'),
        (HabitOften.custom, 'Mon, Wed and Fri. Tap a day to change it.'),
        (HabitOften.timesAWeek, 'Any 3 days count. The streak is by the week.'),
      ]) {
        expect(
          habitOftenLine(base.withOften(o, whenTouched: false)),
          line,
          reason: o.name,
        );
      }
    });

    testWidgets('each chip turns on its days and shows its line', (
      tester,
    ) async {
      await _openForm(tester);
      expect(find.text("What's the habit?"), findsOneWidget);
      expect(find.text('New habit'), findsOneWidget);
      // Weekdays by default (486:32722).
      expect(
        [for (var d = 1; d <= 7; d++) _dayOn(tester, d)],
        [
          true, true, true, true, true, false, false, //
        ],
      );
      expect(find.text('Tap any day to make your own.'), findsOneWidget);

      await _tap(tester, V3HabitForm.oftenKey(HabitOften.weekends));
      expect(
        [for (var d = 1; d <= 7; d++) _dayOn(tester, d)],
        [
          false, false, false, false, false, true, true, //
        ],
      );
      await _tap(tester, V3HabitForm.oftenKey(HabitOften.everyDay));
      expect([
        for (var d = 1; d <= 7; d++) _dayOn(tester, d),
      ], everyElement(true));

      // Custom (486:32808).
      await _tap(tester, V3HabitForm.oftenKey(HabitOften.custom));
      expect(
        find.text('Mon, Wed and Fri. Tap a day to change it.'),
        findsOneWidget,
      );

      // Times a week (486:32884): the stepper, Evening any time, Off.
      await _tap(tester, V3HabitForm.oftenKey(HabitOften.timesAWeek));
      expect(find.byKey(V3HabitForm.dayKey(1)), findsNothing);
      expect(find.byKey(V3HabitForm.timesKey), findsOneWidget);
      expect(
        find.text('Any 3 days count. The streak is by the week.'),
        findsOneWidget,
      );
      expect(_text('Evening, any time'), findsOneWidget);
      expect(_text('Off'), findsOneWidget);

      // Back to a day choice: Morning, 7:00 AM, At 7:00 AM.
      await _tap(tester, V3HabitForm.oftenKey(HabitOften.weekdays));
      expect(_text('Morning, 7:00 AM'), findsOneWidget);
      expect(_text('At 7:00 AM'), findsOneWidget);
    });

    testWidgets('a tapped day makes the habit your own (Custom)', (
      tester,
    ) async {
      await _openForm(tester);
      await _tap(tester, V3HabitForm.dayKey(6));
      final custom = tester.getSemantics(
        find.byKey(V3HabitForm.oftenKey(HabitOften.custom)),
      );
      expect(custom, isSemantics(isSelected: true));
      expect(
        find.text('Mon, Tue, Wed, Thu, Fri and Sat. Tap a day to change it.'),
        findsOneWidget,
      );
      await _tap(tester, V3HabitForm.dayKey(7));
      expect(
        tester.getSemantics(
          find.byKey(V3HabitForm.oftenKey(HabitOften.everyDay)),
        ),
        isSemantics(isSelected: true),
      );
    });

    testWidgets('the stepper holds to 1 and 7', (tester) async {
      await _openForm(tester);
      await _tap(tester, V3HabitForm.oftenKey(HabitOften.timesAWeek));
      for (var i = 0; i < 5; i++) {
        await _tap(tester, V3HabitForm.fewerKey);
      }
      expect(
        find.text('Any 1 day counts. The streak is by the week.'),
        findsOneWidget,
      );
      for (var i = 0; i < 10; i++) {
        await _tap(tester, V3HabitForm.moreKey);
      }
      expect(
        find.text('Any 7 days count. The streak is by the week.'),
        findsOneWidget,
      );
      expect(const HabitFormDraft(times: 7).step(1).times, 7);
      expect(const HabitFormDraft(times: 1).step(-1).times, 1);
    });

    testWidgets('Custom with no day picked is refused plainly', (tester) async {
      final writer = FakeHabitWriter();
      await _openForm(tester, writer: writer);
      await tester.enterText(find.byKey(V3HabitForm.nameKey), 'Stretch');
      await _tap(tester, V3HabitForm.oftenKey(HabitOften.custom));
      for (final d in [1, 3, 5]) {
        await _tap(tester, V3HabitForm.dayKey(d));
      }
      expect(find.text('Tap a day to change it.'), findsOneWidget);
      await _tap(tester, V3HabitForm.saveKey);
      expect(find.text('Pick a day first'), findsOneWidget);
      expect(writer.saves, isEmpty);
      expect(find.byKey(V3HabitForm.formKey), findsOneWidget);
    });

    testWidgets('a habit with no name is refused', (tester) async {
      final writer = FakeHabitWriter();
      await _openForm(tester, writer: writer);
      await _tap(tester, V3HabitForm.saveKey);
      expect(find.text('Name the habit first'), findsOneWidget);
      expect(writer.saves, isEmpty);
    });
  });

  group('the start line', () {
    String? line(HabitFormDraft d) => habitStartLine(d, _today);
    const d = HabitFormDraft(name: 'Stretch');

    test('for each choice', () {
      expect(line(d), 'Starts Thu 22 Oct, with your morning habits.');
      expect(
        line(d.withOften(HabitOften.everyDay, whenTouched: false)),
        'Starts Thu 22 Oct, with your morning habits.',
      );
      expect(
        line(d.withOften(HabitOften.weekends, whenTouched: false)),
        'Starts Sat 24 Oct, with your morning habits.',
      );
      expect(
        line(d.withOften(HabitOften.custom, whenTouched: false)),
        'Starts Fri 23 Oct, with your morning habits.',
      );
      final week = d.withOften(HabitOften.timesAWeek, whenTouched: false);
      expect(line(week), 'Starts this week. 3 to go by Sun 25 Oct.');
      // Five days are left this week, so six a week starts on Monday.
      expect(
        line(week.copyWith(times: 6)),
        'Starts Mon 26 Oct. 6 to go by Sun 1 Nov.',
      );
      expect(
        line(d.copyWith(when: HabitWhen.evening)),
        'Starts Thu 22 Oct, with your evening habits.',
      );
      expect(line(d.copyWith(when: HabitWhen.anytime)), 'Starts Thu 22 Oct.');
      expect(
        line(d.startingOn(nextMonday(_today))),
        'Starts Mon 26 Oct, with your morning habits.',
      );
      expect(
        line(
          d
              .withOften(HabitOften.custom, whenTouched: false)
              .toggleDay(1)
              .toggleDay(3)
              .toggleDay(5),
        ),
        isNull,
      );
    });

    testWidgets('the form shows it and Save writes it', (tester) async {
      final writer = FakeHabitWriter();
      await _openForm(tester, writer: writer);
      await tester.enterText(find.byKey(V3HabitForm.nameKey), 'Stretch');
      await _tap(tester, V3HabitForm.oftenKey(HabitOften.custom));
      expect(
        find.text('Starts Fri 23 Oct, with your morning habits.'),
        findsOneWidget,
      );
      await _tap(tester, V3HabitForm.withPartnerKey);
      await _tap(tester, V3HabitForm.saveKey);
      final s = writer.saves.single;
      expect(s.wasId, isNull);
      expect(s.startOn, DateTime.utc(2026, 10, 22));
      expect(s.draft.cadence, 'custom:1,3,5');
      expect(s.draft.target, 3);
      expect(s.draft.withBoth, isTrue);
      final p = s.draft.payload();
      expect(p[TimePayloadKeys.customDaysJson], '[1,3,5]');
      expect(p[TimePayloadKeys.whenKind], 'morning');
      expect(p[TimePayloadKeys.whenMinutes], 420);
      expect(p[TimePayloadKeys.habitReminderMinutes], 0);
      expect(p['is_private'], isFalse);
      expect(find.byKey(V3HabitForm.formKey), findsNothing);
      expect(find.text('Stretch starts tomorrow'), findsOneWidget);
    });

    testWidgets('Times a week saves its target', (tester) async {
      final writer = FakeHabitWriter();
      await _openForm(tester, writer: writer);
      await tester.enterText(find.byKey(V3HabitForm.nameKey), 'Gym');
      await _tap(tester, V3HabitForm.oftenKey(HabitOften.timesAWeek));
      expect(
        find.text('Starts this week. 3 to go by Sun 25 Oct.'),
        findsOneWidget,
      );
      await _tap(tester, V3HabitForm.saveKey);
      final s = writer.saves.single;
      expect(s.draft.cadence, 'times_a_week');
      expect(s.draft.target, 3);
      expect(s.draft.payload()[TimePayloadKeys.customDaysJson], isNull);
      expect(s.draft.payload()[TimePayloadKeys.whenMinutes], isNull);
      expect(s.startOn, _today);
      expect(find.text('Gym starts this week'), findsOneWidget);
    });
  });

  group('When and Remind me', () {
    testWidgets('When opens the Time picker; a PM time is the evening', (
      tester,
    ) async {
      await _openForm(tester);
      await _tap(tester, V3HabitForm.whenKey);
      expect(find.byType(V3TimePicker), findsOneWidget);
      await _tap(tester, V3TimePicker.pmKey);
      await tapTimePickerDone(tester);
      expect(_text('Evening, 7:00 PM'), findsOneWidget);
    });

    testWidgets('minutes before', (tester) async {
      await _openForm(tester);
      await _tap(tester, V3HabitForm.remindKey);
      await _tap(tester, V3PickerRows.rowKey('10 min before'));
      expect(_text('10 min before'), findsOneWidget);
    });
  });

  group('Edit habit', () {
    testWidgets('opens filled, has no start line, asks before discarding', (
      tester,
    ) async {
      final writer = FakeHabitWriter();
      await _openForm(tester, id: 'h_walk', writer: writer);
      expect(find.text('Edit habit'), findsOneWidget);
      expect(find.text('Morning walk'), findsWidgets);
      expect(
        tester.getSemantics(
          find.byKey(V3HabitForm.oftenKey(HabitOften.everyDay)),
        ),
        isSemantics(isSelected: true),
      );
      expect(
        tester.getSemantics(find.byKey(V3HabitForm.withPartnerKey)),
        isSemantics(isSelected: true),
      );
      expect(_text('Morning, 7:00 AM'), findsOneWidget);
      expect(_text('At 7:00 AM'), findsOneWidget);
      expect(find.byKey(V3HabitForm.startKey), findsNothing);

      // Nothing changed: closes at once.
      await _tap(tester, V3AddSheetFrame.backButtonKey);
      expect(find.byKey(V3HabitForm.formKey), findsNothing);

      await _tap(tester, TimeSheetLauncher.openKey);
      await _tap(tester, V3HabitForm.dayKey(7));
      await _tap(tester, V3AddSheetFrame.backButtonKey);
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await _tap(tester, V3DiscardPopup.keepButtonKey);
      await _tap(tester, V3HabitForm.saveKey);
      final s = writer.saves.single;
      expect(s.wasId, 'h_walk');
      expect(s.draft.days, [1, 2, 3, 4, 5, 6]);
      expect(find.text('Morning walk saved'), findsOneWidget);
    });

    testWidgets('a tap then Close asks, and Discard closes (V3.14a)', (
      tester,
    ) async {
      final writer = FakeHabitWriter();
      await _openForm(tester, id: 'h_walk', writer: writer);
      await _tap(tester, V3HabitForm.dayKey(7));
      await _tap(tester, V3AddSheetFrame.backButtonKey);
      expect(find.text('Keep editing'), findsOneWidget);
      await _tap(tester, V3DiscardPopup.discardButtonKey);
      expect(find.byKey(V3HabitForm.formKey), findsNothing);
      expect(writer.saves, isEmpty);
    });

    testWidgets('a week habit opens on its stepper', (tester) async {
      await _openForm(tester, id: 'h_cook');
      expect(
        find.text('Any 5 days count. The streak is by the week.'),
        findsOneWidget,
      );
      expect(_text('Evening, any time'), findsOneWidget);
    });
  });

  group('Habit sticks', () {
    final from66 = DateTime.utc(2026, 8, 17); // 66 kept days to 21 Oct

    HabitSticksMoment? pending(
      V3TimeSources s, {
      Set<String> seen = const {},
    }) => pendingHabitSticks(
      sources: s,
      people: kTimePagePeople,
      member: kYou,
      today: _today,
      seen: seen,
    );

    test('day 65, 66 and 67', () {
      expect(
        pending(_sticksSources(from: addDays(from66, 1), to: _today)),
        isNull,
      );
      final at66 = pending(_sticksSources(from: from66, to: _today))!;
      expect(at66.day, _today);
      expect(at66.eyebrow, 'DAY 66 · WED 21 OCT');
      expect(at66.title, 'Morning walk stuck');
      expect(
        HabitSticksMoment.line,
        '66 days kept. It’s part of your day now.',
      );
      expect(at66.footer, isNull);
      final at67 = pending(
        _sticksSources(from: addDays(from66, -1), to: _today),
      )!;
      expect(at67.day, addDays(_today, -1));
      // Opened once: gone for good.
      expect(
        pending(
          _sticksSources(from: from66, to: _today),
          seen: {HabitSticksMoment.seenKey('h_s', kYou)},
        ),
        isNull,
      );
      // Long past 66 (before v3): no card.
      expect(
        pending(_sticksSources(from: DateTime.utc(2026, 6, 1), to: _today)),
        isNull,
      );
    });

    test('a week habit never sticks', () {
      expect(
        pending(
          V3TimeSources(
            habits: [
              habitRow(
                'h_s',
                'Gym',
                cadence: 'times_a_week',
                target: 3,
                startedOn: '2026-06-01',
              ),
            ],
            checkins: [
              for (var d = from66; !d.isAfter(_today); d = addDays(d, 1))
                checkin('h_s', d, kYou),
            ],
          ),
        ),
        isNull,
      );
    });

    test('with Ancy: how many of the 66 she kept too', () {
      final m = pending(
        _sticksSources(from: from66, to: _today, withAncy: true, ancyDays: 58),
      )!;
      expect(m.footer, 'Ancy kept 58 of them with you.');
      expect(m.together, 58);
    });

    testWidgets('the page, with Ancy', (tester) async {
      final m = pending(
        _sticksSources(from: from66, to: _today, withAncy: true, ancyDays: 58),
      )!;
      var started = false;
      await _pump(
        tester,
        home: V3HabitSticksPage(
          moment: m,
          hasBottomNav: false,
          onStartHabit: () => started = true,
        ),
      );
      expect(_text('DAY 66'), findsOneWidget);
      expect(find.text('Morning walk stuck'), findsOneWidget);
      expect(find.text('Start the next one on Monday?'), findsOneWidget);
      expect(
        find.text(
          'Mondays make a good fresh start. One small habit at a time.',
        ),
        findsOneWidget,
      );
      expect(_text('Ancy kept'), findsOneWidget);
      expect(find.byKey(V3HabitSticksPage.artKey), findsOneWidget);
      await _tap(tester, V3HabitSticksPage.startKey);
      expect(started, isTrue);
    });

    testWidgets('the page, without Ancy', (tester) async {
      final m = pending(_sticksSources(from: from66, to: _today))!;
      await _pump(
        tester,
        home: V3HabitSticksPage(moment: m, hasBottomNav: false),
      );
      expect(find.byKey(V3HabitSticksPage.footerKey), findsNothing);
      expect(find.text('Not now'), findsOneWidget);
    });

    testWidgets('Start a habit opens Add habit from next Monday', (
      tester,
    ) async {
      final s = _sticksSources(from: from66, to: _today);
      await _pump(
        tester,
        sources: s,
        home: TimeSheetLauncher(
          open: (ctx) => V3HabitSticksPage.push(ctx, moment: pending(s)!),
        ),
      );
      await _tap(tester, TimeSheetLauncher.openKey);
      await _tap(tester, V3HabitSticksPage.startKey);
      expect(find.byKey(V3HabitSticksPage.pageKey), findsNothing);
      expect(find.byKey(V3HabitForm.formKey), findsOneWidget);
      expect(
        find.text('Starts Mon 26 Oct, with your morning habits.'),
        findsOneWidget,
      );
    });

    testWidgets('the quiet card (692:42580): IT STUCK, the real streak, '
        'Nice puts it away for good', (tester) async {
      final s = _sticksSources(from: from66, to: _today);
      await _pump(
        tester,
        sources: s,
        home: const V3HabitsPage(hasBottomNav: false),
        height: 2400,
      );
      expect(find.byKey(V3HabitSticksSlot.cardKey), findsOneWidget);
      // It never opened by itself.
      expect(find.byKey(V3HabitSticksPage.pageKey), findsNothing);
      expect(find.text('IT STUCK'), findsOneWidget);
      expect(_text('Morning walk, 66 days in a row'), findsOneWidget);
      expect(
        find.text(
          'It’s part of your day now. Cove stops nudging you about it.',
        ),
        findsOneWidget,
      );
      // "stuck" is no longer the card's title.
      expect(find.text('Morning walk stuck'), findsNothing);
      await _tap(tester, V3HabitSticksSlot.niceKey);
      expect(find.byKey(V3HabitSticksSlot.cardKey), findsNothing);
      // It does not come back for that habit.
      await _pump(
        tester,
        sources: s,
        home: const V3HabitsPage(hasBottomNav: false),
        height: 2400,
      );
      expect(find.byKey(V3HabitSticksSlot.cardKey), findsNothing);
    });

    testWidgets('the card stays 7 days, with the streak that day', (
      tester,
    ) async {
      await _pump(
        tester,
        sources: _sticksSources(from: addDays(from66, -6), to: _today),
        home: const V3HabitsPage(hasBottomNav: false),
        height: 2400,
      );
      expect(_text('Morning walk, 72 days in a row'), findsOneWidget);
      await _pump(
        tester,
        sources: _sticksSources(from: addDays(from66, -7), to: _today),
        home: const V3HabitsPage(hasBottomNav: false),
        height: 2400,
      );
      expect(find.byKey(V3HabitSticksSlot.cardKey), findsNothing);
    });

    testWidgets('the card on Time', (tester) async {
      await _pump(
        tester,
        sources: _sticksSources(from: from66, to: _today),
        home: const V3CalendarDayPage(hasBottomNav: false),
        height: 2400,
      );
      expect(find.byKey(V3HabitSticksSlot.cardKey), findsOneWidget);
    });

    testWidgets('no card at day 65', (tester) async {
      await _pump(
        tester,
        sources: _sticksSources(from: addDays(from66, 1), to: _today),
        home: const V3HabitsPage(hasBottomNav: false),
        height: 2400,
      );
      expect(find.byKey(V3HabitSticksSlot.cardKey), findsNothing);
    });

    testWidgets('the keep that makes 66 opens it, once', (tester) async {
      final writer = FakeHabitWriter();
      // 65 kept up to yesterday, today open.
      final s = _sticksSources(from: from66, to: addDays(_today, -1));
      await _pump(
        tester,
        sources: s,
        writer: writer,
        home: const V3HabitsPage(hasBottomNav: false),
        height: 2400,
      );
      expect(find.byKey(V3HabitSticksSlot.cardKey), findsNothing);
      await _tap(tester, V3HabitsPage.circleKey('h_s'));
      expect(writer.keeps.single, 'h_s|2026-10-21|true');
      expect(find.byKey(V3HabitSticksPage.pageKey), findsOneWidget);
      await _tap(tester, V3HabitSticksPage.backKey);
      expect(find.byKey(V3HabitSticksPage.pageKey), findsNothing);
      // Undo and keep again: it does not open a second time.
      await _tap(tester, V3HabitsPage.circleKey('h_s'));
      await _tap(tester, V3HabitsPage.circleKey('h_s'));
      expect(find.byKey(V3HabitSticksPage.pageKey), findsNothing);
    });
  });

  group('reminders', () {
    test('the next due, unkept day for this phone’s person', () {
      final s = V3TimeSources(
        habits: [
          habitRow(
            'w',
            'Walk',
            whenMinutes: 7 * 60,
            reminder: 10,
            withBoth: true,
            createdBy: kAncy,
            startedOn: '2026-10-01',
          ),
          habitRow('n', 'No time', reminder: 0, startedOn: '2026-10-01'),
          habitRow('o', 'Off', whenMinutes: 7 * 60, startedOn: '2026-10-01'),
        ],
      );
      final plans = planHabitReminders(
        sources: s,
        people: kTimePagePeople,
        now: kTimePageNow,
      );
      // 6:30 PM today: the next walk is tomorrow, 6:50 AM.
      expect(plans.single.habitId, 'w');
      expect(
        plans.single.at.isAtSameMomentAs(DateTime(2026, 10, 22, 6, 50)),
        isTrue,
      );
      expect(plans.single.startLabel, '7:00 AM');
    });
  });

  group('text and screen reader', () {
    for (final width in [320.0, 411.0]) {
      testWidgets('the form at 200% text, $width wide', (tester) async {
        await _openForm(tester, textScale: 2, width: width);
        expect(tester.takeException(), isNull);
        await _tap(tester, V3HabitForm.oftenKey(HabitOften.timesAWeek));
        expect(tester.takeException(), isNull);
        expect(find.text('Save habit'), findsOneWidget);
      });
    }

    testWidgets('Habit sticks at 200% text', (tester) async {
      await _pump(
        tester,
        textScale: 2,
        width: 320,
        height: 3000,
        home: V3HabitSticksPage(
          moment: HabitSticksMoment(
            habitId: 'h',
            name: 'Morning walk',
            day: _today,
            partnerName: 'Ancy',
            together: 58,
          ),
          hasBottomNav: false,
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('screen reader order of the form', (tester) async {
      final handle = tester.ensureSemantics();
      await _openForm(tester);
      final labels = [
        "What's the habit?",
        'Name',
        'HOW OFTEN',
        'Weekdays',
        'Monday',
        'Tap any day',
        'When',
        'Remind me',
        'WITH',
        'Just you',
        'Starts Thu 22 Oct',
        'Save habit',
      ];
      var lastTop = -1.0;
      for (final l in labels) {
        final f = find.bySemanticsLabel(RegExp('^${RegExp.escape(l)}'));
        expect(f, findsWidgets, reason: l);
        final top = tester.getCenter(f.first).dy;
        expect(top, greaterThanOrEqualTo(lastTop), reason: l);
        lastTop = top;
      }
      handle.dispose();
    });

    testWidgets('screen reader order of Habit sticks', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        home: V3HabitSticksPage(
          moment: HabitSticksMoment(
            habitId: 'h',
            name: 'Morning walk',
            day: _today,
            partnerName: 'Ancy',
            together: 58,
          ),
          hasBottomNav: false,
        ),
      );
      final labels = [
        'Back',
        'DAY 66',
        'Morning walk stuck',
        '66 days kept',
        'Start the next one on Monday?',
        'Start a habit',
        'Not now',
        'Ancy kept 58',
      ];
      var lastTop = -1.0;
      for (final l in labels) {
        final f = find.bySemanticsLabel(RegExp('^${RegExp.escape(l)}'));
        expect(f, findsWidgets, reason: l);
        final top = tester.getCenter(f.first).dy;
        expect(top, greaterThanOrEqualTo(lastTop), reason: l);
        lastTop = top;
      }
      handle.dispose();
    });
  });

  test('kHabitSticksDays is the frame’s 66', () {
    expect(kHabitSticksDays, 66);
    expect(habitWhenLabel(HabitWhen.anytime), 'Anytime');
  });
}
