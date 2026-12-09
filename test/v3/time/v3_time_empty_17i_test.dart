// V3.17i (entry 54): the empty and error lines on Time, and the sub-lines of
// Ancy's view (692:42650 to 692:42748, 692:41837, 692:41916, 692:41989).
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart'
    show activeHomeCalendarEventsProvider;
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_empty.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calendar_day_harness.dart';
import 'day_went_harness.dart';
import 'habits_harness.dart';
import 'routines_harness.dart';

Finder _text(String s) => find.textContaining(s, findRichText: true);

/// A home with one plan, on the past day: not day one, every other day empty.
V3TimeSources emptyWeekSources() => V3TimeSources(
  plans: [
    wentPlan(
      'p_old',
      'Plumber visit',
      DateTime(2026, 10, 12, 12),
      DateTime(2026, 10, 12, 13),
    ),
  ],
);

/// The plans read fails first, then answers.
List<Override> failingPlansOverrides(List<int> reads) => [
  activeHomeCalendarEventsProvider.overrideWith((ref) {
    reads.add(reads.length);
    return reads.length == 1
        ? Stream<List<LocalCalendarEvent>>.error(StateError('no read'))
        : Stream.value(const <LocalCalendarEvent>[]);
  }),
  v3PartnerPlansFailedProvider.overrideWith(
    (ref) => ref.watch(activeHomeCalendarEventsProvider).hasError,
  ),
];

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  V3TimeSources? sources,
  V3CalendarWho who = V3CalendarWho.together,
  List<Override> extra = const [],
  Size size = const Size(393, 2400),
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues(calendarPrefs());
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(V3TimeFixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...calendarDayOverrides(
            who: who,
            sources: sources == null ? null : AsyncValue.data(sources),
            bills: const [],
          ),
          ...extra,
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: page,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Widget _day(DateTime day) => V3CalendarDayPage(
  key: UniqueKey(),
  hasBottomNav: false,
  initialDay: day,
  onOpenItem: (_) {},
  onOpenView: (_) {},
  onOpenSpends: (_) {},
  onOpenHabit: (_) {},
  onAddPlan: () {},
);

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  group('the words', () {
    test('day and week follow the view (PROPOSED variants)', () {
      expect(
        emptyDayLine(V3View.together, 'Ancy'),
        'A free day for both of you. Add a plan to keep it that way, or not.',
      );
      expect(
        emptyDayLine(V3View.viewer, 'Ancy'),
        'A free day for you. Add a plan to keep it that way, or not.',
      );
      expect(
        emptyDayLine(V3View.partner, 'Ancy'),
        'A free day for Ancy. Add a plan to keep it that way, or not.',
      );
      expect(
        emptyWeekLine(V3View.together, 'Ancy'),
        'No plans yet for either of you. Routines and habits still show on each day.',
      );
      expect(
        emptyWeekLine(V3View.viewer, 'Ancy'),
        startsWith('No plans yet for you.'),
      );
      expect(
        emptyWeekLine(V3View.partner, 'Ancy'),
        startsWith('No plans yet for Ancy.'),
      );
      expect(emptyMonthTitle('December'), 'No plans in December yet');
    });
  });

  group('an empty day (692:42650)', () {
    for (final (who, line) in [
      (V3View.together, 'A free day for both of you.'),
      (V3View.viewer, 'A free day for you.'),
      (V3View.partner, 'A free day for Ancy.'),
    ]) {
      testWidgets('a later day with nothing, ${who.name}', (tester) async {
        await _pump(
          tester,
          _day(kLaterDay),
          sources: emptyWeekSources(),
          who: who,
        );
        expect(find.byKey(V3CalendarDayPage.emptyKey), findsOneWidget);
        expect(find.text('Nothing planned'), findsOneWidget);
        expect(_text(line), findsOneWidget);
        expect(find.byKey(V3CalendarDayPage.emptyAddKey), findsOneWidget);
        // Said once: no Free together card on an empty day.
        expect(find.byKey(V3CalendarDayPage.laterCardKey), findsNothing);
        expect(_text('The evening is yours'), findsNothing);
      });
    }

    testWidgets('a day with only routines and habits shows them', (
      tester,
    ) async {
      await _pump(
        tester,
        _day(kLaterDay),
        sources: wentSources(plans: const []),
      );
      expect(find.byKey(V3CalendarDayPage.emptyKey), findsNothing);
      expect(find.text('Morning walk'), findsOneWidget);
    });

    testWidgets('a past day keeps "Nothing was planned."', (tester) async {
      await _pump(
        tester,
        _day(kPastDay),
        sources: const V3TimeSources(plans: []),
        extra: [v3TimeIsDayOneProvider.overrideWithValue(false)],
      );
      expect(find.text('Nothing was planned.'), findsOneWidget);
      expect(find.text('Nothing planned'), findsNothing);
    });

    testWidgets('one block for a screen reader: title, then line', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _day(kLaterDay), sources: emptyWeekSources());
      final node = tester.getSemantics(
        find.descendant(
          of: find.byKey(V3CalendarDayPage.emptyKey),
          matching: find.byType(MergeSemantics),
        ),
      );
      expect(
        node.label,
        'Nothing planned\nA free day for both of you. Add a plan to keep it that way, or not.',
      );
      handle.dispose();
    });
  });

  group('an empty week (692:42666)', () {
    for (final (who, line) in [
      (V3View.together, 'No plans yet for either of you.'),
      (V3View.viewer, 'No plans yet for you.'),
      (V3View.partner, 'No plans yet for Ancy.'),
    ]) {
      testWidgets('this week, ${who.name}', (tester) async {
        await _pump(
          tester,
          const V3CalendarWeekPage(hasBottomNav: false),
          sources: emptyWeekSources(),
          who: who,
        );
        expect(find.byKey(V3CalendarWeekPage.emptyKey), findsOneWidget);
        expect(find.text('An empty week'), findsOneWidget);
        expect(_text(line), findsOneWidget);
        expect(find.byKey(V3CalendarWeekPage.emptyAddKey), findsOneWidget);
        // Routines and habits still show on each day.
        expect(find.text('Day by day'), findsOneWidget);
      });
    }

    testWidgets('a week gone keeps its rows', (tester) async {
      await _pump(
        tester,
        V3CalendarWeekPage(
          hasBottomNav: false,
          initialDay: DateTime.utc(2026, 10, 14),
        ),
        sources: const V3TimeSources(),
        extra: [v3TimeIsDayOneProvider.overrideWithValue(false)],
      );
      expect(find.byKey(V3CalendarWeekPage.emptyKey), findsNothing);
      expect(find.text('Nothing planned'), findsNWidgets(7));
    });
  });

  group('an empty month (692:42682)', () {
    for (final who in V3View.values) {
      testWidgets('the real month name, ${who.name}', (tester) async {
        await _pump(
          tester,
          V3CalendarMonthPage(
            hasBottomNav: false,
            initialDay: DateTime.utc(2026, 12, 9),
          ),
          sources: emptyWeekSources(),
          who: who,
        );
        expect(find.text('No plans in December yet'), findsOneWidget);
        expect(
          find.text(
            "Birthdays and bills show up here on their own once they're in.",
          ),
          findsOneWidget,
        );
        expect(find.byKey(V3CalendarMonthPage.emptyAddKey), findsOneWidget);
      });
    }
  });

  group('Routines and Habits, empty in a view', () {
    testWidgets('Routines (692:42698): Ancy has none', (tester) async {
      final base = wentSources();
      final mine = base.routineEvents.first.copyWith(
        owner: const Value(V3TimeFixture.youId),
      );
      SharedPreferences.setMockInitialValues({});
      await withClock(Clock.fixed(V3TimeFixture.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...routinesOverrides(
                sources: V3TimeSources(
                  routines: base.routines,
                  routineEvents: [mine],
                ),
              ),
              calendarViewOverride(V3View.partner),
            ],
            child: const MaterialApp(home: V3RoutinesPage(hasBottomNav: false)),
          ),
        );
        await tester.pumpAndSettle();
      });
      expect(find.byKey(V3RoutinesPage.viewEmptyKey), findsOneWidget);
      expect(find.text('No routines yet'), findsOneWidget);
      expect(
        find.text(
          "Add the jobs that come round, like the recycling or the dogs' dinner. Pick who owns each.",
        ),
        findsOneWidget,
      );
      expect(find.byKey(V3RoutinesPage.viewEmptyAddKey), findsOneWidget);
      expect(find.text('None yet'), findsOneWidget);
    });

    testWidgets('Habits (692:42723): Ancy has none', (tester) async {
      await withClock(Clock.fixed(V3TimeFixture.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: habitsOverrides(
              sources: V3TimeSources(
                habits: [habitRow('a', 'Stretch', startedOn: '2026-10-01')],
              ),
            ),
            child: const MaterialApp(
              home: V3HabitsPage(
                hasBottomNav: false,
                initialWho: V3View.partner,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
      expect(find.byKey(V3HabitsPage.emptyKey), findsOneWidget);
      expect(find.text('No habits yet'), findsOneWidget);
      expect(
        find.text('Start with one small thing you want to do every day.'),
        findsOneWidget,
      );
      // Ancy's view is read only: no Add.
      expect(find.text('Add a habit'), findsNothing);
    });
  });

  testWidgets('Habits, your own view empty: Add a habit', (tester) async {
    await withClock(Clock.fixed(V3TimeFixture.now), () async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: habitsOverrides(
            sources: V3TimeSources(
              habits: [
                habitRow(
                  'a',
                  'Yoga',
                  startedOn: '2026-10-01',
                  createdBy: V3TimeFixture.ancyId,
                ),
              ],
            ),
          ),
          child: const MaterialApp(
            home: V3HabitsPage(hasBottomNav: false, initialWho: V3View.viewer),
          ),
        ),
      );
      await tester.pumpAndSettle();
    });
    expect(find.text('No habits yet'), findsOneWidget);
    expect(find.text('Add a habit'), findsOneWidget);
  });

  group("Couldn't load Ancy's plans (692:42748)", () {
    for (final (name, page) in [
      ('day', _day(DateTime.utc(2026, 10, 21))),
      ('week', const V3CalendarWeekPage(hasBottomNav: false)),
      ('month', const V3CalendarMonthPage(hasBottomNav: false)),
    ]) {
      testWidgets('$name: the line over your own plans', (tester) async {
        final reads = <int>[];
        await _pump(tester, page, extra: failingPlansOverrides(reads));
        expect(find.byKey(V3PartnerPlansErrorCard.cardKey), findsOneWidget);
        expect(find.text("Couldn't load Ancy's plans"), findsOneWidget);
        expect(
          find.text('Yours are here. Pull down to try again.'),
          findsOneWidget,
        );
        expect(find.byType(RefreshIndicator), findsOneWidget);
      });
    }

    testWidgets('your own plans still show under it', (tester) async {
      await _pump(
        tester,
        _day(DateTime.utc(2026, 10, 21)),
        extra: failingPlansOverrides(<int>[]),
      );
      expect(find.byKey(V3CalendarDayPage.scheduleKey), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.emptyKey), findsNothing);
    });

    testWidgets('pull down re-reads and the line goes', (tester) async {
      final reads = <int>[];
      await _pump(
        tester,
        _day(DateTime.utc(2026, 10, 21)),
        extra: failingPlansOverrides(reads),
        size: const Size(393, 852),
      );
      expect(find.byKey(V3PartnerPlansErrorCard.cardKey), findsOneWidget);
      await tester.fling(
        find.byKey(V3PartnerPlansErrorCard.cardKey),
        const Offset(0, 300),
        1000,
      );
      await tester.pumpAndSettle();
      expect(reads.length, 2);
      expect(find.byKey(V3PartnerPlansErrorCard.cardKey), findsNothing);
      expect(find.byType(RefreshIndicator), findsNothing);
    });

    testWidgets('a screen reader gets Try again', (tester) async {
      final handle = tester.ensureSemantics();
      final reads = <int>[];
      await _pump(
        tester,
        _day(DateTime.utc(2026, 10, 21)),
        extra: failingPlansOverrides(reads),
      );
      final node = find.semantics
          .byLabel(
            "Couldn't load Ancy's plans. Yours are here. Pull down to try again.",
          )
          .evaluate()
          .single;
      final data = node.getSemanticsData();
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(node.hintOverrides?.onTapHint, 'Try again');
      tester.semantics.performAction(
        find.semantics.byLabel(
          "Couldn't load Ancy's plans. Yours are here. Pull down to try again.",
        ),
        SemanticsAction.tap,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3PartnerPlansErrorCard.cardKey), findsNothing);
      handle.dispose();
    });

    testWidgets('200% text on 320 x 568: no overflow', (tester) async {
      await _pump(
        tester,
        _day(DateTime.utc(2026, 10, 21)),
        extra: failingPlansOverrides(<int>[]),
        size: const Size(320, 568),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3PartnerPlansErrorCard.cardKey), findsOneWidget);
    });
  });

  group("Ancy's view sub-lines", () {
    testWidgets("Ancy's day · 21 Oct", (tester) async {
      await _pump(
        tester,
        _day(DateTime.utc(2026, 10, 21)),
        who: V3View.partner,
      );
      expect(find.text("Ancy's day · 21 Oct"), findsOneWidget);
    });

    testWidgets("Ancy's week · 19 to 25 Oct", (tester) async {
      await _pump(
        tester,
        const V3CalendarWeekPage(hasBottomNav: false),
        who: V3View.partner,
      );
      expect(_text("Ancy's week · 19 to 25 Oct"), findsOneWidget);
    });

    testWidgets("Ancy's month leads the month's sub-line", (tester) async {
      await _pump(
        tester,
        const V3CalendarMonthPage(hasBottomNav: false),
        who: V3View.partner,
      );
      expect(_text("Ancy's month"), findsOneWidget);
      expect(_text('2026 ·'), findsNothing);
    });

    testWidgets('your own view keeps the date line', (tester) async {
      await _pump(tester, _day(DateTime.utc(2026, 10, 21)), who: V3View.viewer);
      expect(find.text('21 Oct · today'), findsOneWidget);
      expect(_text("'s day"), findsNothing);
    });
  });

  group("Ancy's habits stay with Ancy", () {
    testWidgets("not in Saba's view", (tester) async {
      await _pump(
        tester,
        _day(kLaterDay),
        sources: wentSources(),
        who: V3View.viewer,
      );
      expect(find.text('Yoga'), findsNothing);
      expect(find.text('Morning walk'), findsOneWidget);
    });

    testWidgets("in Ancy's view", (tester) async {
      await _pump(
        tester,
        _day(kLaterDay),
        sources: wentSources(),
        who: V3View.partner,
      );
      expect(find.text('Yoga'), findsOneWidget);
      expect(find.text('Morning walk'), findsNothing);
    });
  });
}
