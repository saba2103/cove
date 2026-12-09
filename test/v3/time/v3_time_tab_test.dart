// V3.17a: the Time tab is the calendar's Day view; Habits today, day one,
// the routine tick from the Day view and the view switch inside the tab.
import 'package:clock/clock.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart';
import 'package:cove/v3/time/calendar/calendar_timeline.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/sheets/time_sheet_writer.dart';
import 'package:cove/v3/time/sheets/v3_routine_sheet.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/time/v3_time_tab.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
import 'package:cove/v3/widgets/v3_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calendar_day_harness.dart';
import 'time_page_harness.dart';
import 'time_sheets_harness.dart';

Finder _text(String s) => find.textContaining(s, findRichText: true);

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  Widget? page,
  V3TimeSources? sources,
  V3CalendarWho who = V3CalendarWho.together,
  List<Override> extra = const [],
  Size size = const Size(411, 2600),
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues(calendarPrefs());
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  late ProviderContainer container;
  await withClock(Clock.fixed(V3TimeFixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...calendarDayOverrides(
            who: who,
            sources: sources == null ? null : AsyncValue.data(sources),
          ),
          ...extra,
        ],
        child: Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            return MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(textScale),
                ),
                child: V3ToastHost(
                  child: page ?? const V3TimeTab(),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
  return container;
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  group('the Time tab', () {
    testWidgets('opens on today\'s Day view, with no back arrow', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
      expect(find.text('Wednesday'), findsOneWidget);
      expect(find.text('21 Oct · today'), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.viewKey('day')), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.weekStripKey), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.whoPillKey), findsOneWidget);
      expect(find.bySemanticsLabel('Back'), findsNothing);
    });

    testWidgets('Week and Month swap in place; the view holds inside Time', (
      tester,
    ) async {
      final c = await _pump(tester, who: V3CalendarWho.viewer);
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      await tester.tap(find.byKey(V3CalendarDayPage.viewKey('week')));
      await tester.pumpAndSettle();
      expect(find.byType(V3CalendarWeekPage), findsOneWidget);
      expect(find.byType(V3CalendarDayPage), findsNothing);
      expect(nav.canPop(), isFalse);
      expect(find.bySemanticsLabel('Back'), findsNothing);
      await tester.tap(find.byKey(V3CalendarDayPage.viewKey('month')));
      await tester.pumpAndSettle();
      expect(find.byType(V3CalendarMonthPage), findsOneWidget);
      expect(c.read(v3ViewProvider), V3View.viewer);
      await tester.tap(find.byKey(V3CalendarDayPage.viewKey('day')));
      await tester.pumpAndSettle();
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
      expect(c.read(v3ViewProvider), V3View.viewer);
      // Leaving the tab (the shell calls tabChanged): back to Together.
      c.read(v3ViewProvider.notifier).tabChanged();
      expect(c.read(v3ViewProvider), V3View.together);
    });

    testWidgets('a new Time tab opens on Day again', (tester) async {
      await _pump(tester);
      await tester.tap(find.byKey(V3CalendarDayPage.viewKey('month')));
      await tester.pumpAndSettle();
      expect(find.byType(V3CalendarMonthPage), findsOneWidget);
      // The shell builds a fresh tab when you come back to Time.
      await _pump(tester, page: V3TimeTab(key: UniqueKey()));
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
    });
  });

  group('Habits today (PROPOSED, NO-FRAME)', () {
    testWidgets('header, Tracker, the left count and each habit', (
      tester,
    ) async {
      var tracker = 0;
      await _pump(
        tester,
        page: V3CalendarDayPage(
          hasBottomNav: false,
          onOpenHabits: () => tracker++,
          onOpenHabit: (_) {},
        ),
      );
      expect(find.byKey(V3CalendarDayPage.habitsTodayKey), findsOneWidget);
      expect(find.text('Habits today'), findsOneWidget);
      expect(find.text('TRACKER'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(V3CalendarDayPage.habitsTodayKey),
          matching: _text('left today'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(V3CalendarDayPage.habitTodayRowKey('h_read')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(V3CalendarDayPage.trackerKey));
      expect(tracker, 1);
    });

    testWidgets('the count follows the data', (tester) async {
      await _pump(tester);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(V3CalendarDayPage)),
      );
      final d = c
          .read(v3CalendarDayDataProvider(DateTime.utc(2026, 10, 21)))
          .value!;
      expect(d.habitsToday, isNotEmpty);
      final left = d.habitsToday
          .where((h) => h.target == null && !h.keptOnDay)
          .length;
      expect(d.habitsLeftToday, left);
      expect(
        find.descendant(
          of: find.byKey(V3CalendarDayPage.habitsTodayKey),
          matching: _text(left == 0 ? 'All done today' : '$left left today'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('hidden with no habits, and on another day', (tester) async {
      await _pump(tester, sources: timeSourcesWith(noHabits: true));
      expect(find.byKey(V3CalendarDayPage.habitsTodayKey), findsNothing);
      await _pump(
        tester,
        page: V3CalendarDayPage(
          key: UniqueKey(),
          hasBottomNav: false,
          initialDay: DateTime.utc(2026, 10, 22),
        ),
      );
      expect(find.byKey(V3CalendarDayPage.habitsTodayKey), findsNothing);
    });

    testWidgets('it follows the view switch', (tester) async {
      Finder row(String id) =>
          find.byKey(V3CalendarDayPage.habitTodayRowKey(id));
      final c = await _pump(tester, who: V3CalendarWho.viewer);
      expect(row('h_stretch'), findsOneWidget);
      expect(row('h_weekdays'), findsNothing);
      c.read(v3ViewProvider.notifier).pick(V3View.partner);
      await tester.pumpAndSettle();
      expect(row('h_stretch'), findsNothing);
      expect(row('h_weekdays'), findsOneWidget);
      c.read(v3ViewProvider.notifier).pick(V3View.together);
      await tester.pumpAndSettle();
      expect(row('h_stretch'), findsOneWidget);
      expect(row('h_weekdays'), findsOneWidget);
    });
  });

  group('day one (PROPOSED, NO-FRAME)', () {
    testWidgets('the empty day with the three starters', (tester) async {
      var plans = 0;
      await _pump(
        tester,
        sources: V3TimeFixture.dayOne().toSources(),
        page: V3CalendarDayPage(
          hasBottomNav: false,
          onAddPlan: () => plans++,
        ),
      );
      expect(find.byKey(V3CalendarDayPage.dayOneKey), findsOneWidget);
      expect(find.text('Nothing planned'), findsOneWidget);
      expect(
        find.text(
          'A free day for both of you. Add a plan to keep it that way, or not.',
        ),
        findsOneWidget,
      );
      expect(find.byType(V3DayOneSteps), findsOneWidget);
      expect(_text('Add a plan'), findsWidgets);
      expect(_text('Set up routines'), findsOneWidget);
      expect(_text('Start a habit'), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.scheduleKey), findsNothing);
      expect(find.byKey(V3CalendarDayPage.habitsTodayKey), findsNothing);
      // The header, the control and the strip stay.
      expect(find.byKey(V3CalendarDayPage.weekStripKey), findsOneWidget);
      await tester.tap(find.byKey(V3DayOneSteps.firstButtonKey));
      expect(plans, 1);
    });

    testWidgets('not day one with any plan, routine or habit', (tester) async {
      await _pump(tester, sources: timeSourcesWith(plans: const []));
      expect(find.byKey(V3CalendarDayPage.dayOneKey), findsNothing);
    });

    testWidgets('200% on 320 x 568 has no overflow', (tester) async {
      await _pump(
        tester,
        sources: V3TimeFixture.dayOne().toSources(),
        size: const Size(320, 568),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('a routine row on the Day view', () {
    // The calendar's routine sheet (692:35715, prototype time.js) has Skip
    // tonight and Ask Ancy; "Done for today" is the Routines list's sheet.
    testWidgets('Skip tonight writes, and its Undo is kept 5 seconds', (
      tester,
    ) async {
      final writer = FakeTimeSheetWriter();
      await _pump(
        tester,
        extra: [
          v3TimeSheetWriterProvider.overrideWithValue(writer),
          v3RoutineTickWriterProvider.overrideWithValue(FakeTickWriter()),
        ],
      );
      const id = 're_lights_out';
      await tester.tap(find.byKey(V3CalendarTimeline.itemKey(id)));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RoutineSheet.sheetKey), findsOneWidget);
      await tester.tap(find.byKey(V3RoutineSheet.skipKey));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(writer.skips.single.id, id);
      expect(writer.skips.single.date, '2026-10-21');
      expect(find.text('Skipped for tonight'), findsOneWidget);
      // Past the usual 3.2 s, the Undo is still there.
      await tester.pump(const Duration(milliseconds: 4000));
      expect(find.text('Undo'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(writer.unskips.single.id, id);
    });
  });

  group('accessibility', () {
    testWidgets('200% on 320 x 568 has no overflow', (tester) async {
      await _pump(tester, size: const Size(320, 568), textScale: 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reading order: title, view, strip, schedule, Habits today', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        page: const V3CalendarDayPage(hasBottomNav: false),
      );
      final order = <int>[];
      void visit(SemanticsNode n) {
        order.add(n.id);
        for (final c in n.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        )) {
          visit(c);
        }
      }

      visit(
        tester.binding.renderViews.first.owner!.semanticsOwner!
            .rootSemanticsNode!,
      );
      int at(Finder f) => order.indexOf(tester.getSemantics(f).id);
      final title = at(find.text('Wednesday'));
      final view = at(find.byKey(V3CalendarDayPage.viewKey('week')));
      final strip = at(
        find.byKey(V3CalendarDayPage.dayKey(DateTime.utc(2026, 10, 21))),
      );
      final schedule = at(
        find.byKey(V3CalendarTimeline.itemKey('plan_call_amma')),
      );
      final habits = at(find.byKey(V3CalendarDayPage.trackerKey));
      expect([title, view, strip, schedule, habits].every((i) => i >= 0), isTrue);
      expect(title < view, isTrue);
      expect(view < strip, isTrue);
      expect(strip < schedule, isTrue);
      expect(schedule < habits, isTrue);
      handle.dispose();
    });
  });
}
