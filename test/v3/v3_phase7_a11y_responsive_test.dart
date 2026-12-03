// V3.7n items 4 and 5: accessibility and responsive checks across every
// Phase 7 (Time) screen and sheet.
//
// The guideline audit (tap targets, labelled targets, contrast) runs through
// `test/a11y/{screens,sheets}_a11y_test.dart` and the 1.3x / 2.0x text-scale
// guard through `test/golden/text_scale_52_golden_test.dart`, both fed by
// `test/a11y/v3_phase7_a11y_surfaces.dart`. This file covers what those don't:
// screen-reader names and order (the strips, dots and month grid read as
// sentences), 200% text with bold, reduce motion, words not colour (clash,
// big day, rest day, missed week), the three widths, long plan names, a month
// of 150 plans and a year of check-ins on 15 habits.
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/v3_time_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase7_a11y_surfaces.dart';
import 'time/calendar_day_harness.dart';
import 'time/habits_harness.dart';
import 'time/time_page_harness.dart';
import 'time/time_sheets_harness.dart';

const List<Size> _kWidths = <Size>[
  Size(320, 780),
  Size(411, 914),
  Size(840, 900),
];

/// 60 characters.
const String _kLongName =
    'Dinner with Amma, Appa and the cousins at the Kerala cafe, 8';

Future<void> _pumpSurface(
  WidgetTester tester,
  A11ySurface surface, {
  Size size = const Size(411, 914),
  double textScale = 1.0,
  bool bold = false,
  bool disableAnimations = true,
  bool settle = true,
}) async {
  await ensureA11yFontsLoaded();
  // A fresh tree each time, so no state carries over between surfaces.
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
              boldText: bold,
              disableAnimations: disableAnimations,
            ),
            child: child!,
          ),
          home: surface.wrap != null ? surface.wrap!(child) : child,
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
    if (surface.afterPump != null) await surface.afterPump!(tester);
  });
}

Future<void> _pumpPage(
  WidgetTester tester,
  Widget page,
  List<Override> overrides, {
  Size size = const Size(411, 914),
}) async {
  await ensureA11yFontsLoaded();
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(V3TimeFixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: page,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

List<String> _traversal(WidgetTester tester) {
  final out = <String>[];
  void walk(SemanticsNode n) {
    if (n.isInvisible) return;
    final l = n.label.trim();
    if (l.isNotEmpty) out.add(l);
    for (final c in n.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      walk(c);
    }
  }

  walk(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return out;
}

/// Asserts each matcher appears in [labels] in the given order.
void _expectInOrder(List<String> labels, List<bool Function(String)> steps) {
  var from = 0;
  for (var s = 0; s < steps.length; s++) {
    final i = labels.indexWhere(steps[s], from);
    expect(
      i,
      greaterThanOrEqualTo(0),
      reason: 'step $s not found after index $from in:\n${labels.join('\n')}',
    );
    from = i + 1;
  }
}

bool Function(String) _is(String s) =>
    (l) => l == s;
bool Function(String) _starts(String s) =>
    (l) => l.startsWith(s);
bool Function(String) _has(String s) =>
    (l) => l.contains(s);
bool Function(String) _re(String p) =>
    (l) => RegExp(p).hasMatch(l);

/// Whether any paragraph holding [needle] is cut (ellipsis or clipped).
bool _cut(WidgetTester tester, String needle) {
  var any = false;
  void visit(RenderObject o) {
    if (o is RenderParagraph &&
        o.hasSize &&
        o.text.toPlainText().contains(needle) &&
        (o.didExceedMaxLines ||
            o.textSize.height > o.size.height + 1 ||
            o.textSize.width > o.size.width + 1)) {
      any = true;
    }
    o.visitChildren(visit);
  }

  visit(tester.binding.renderViews.first);
  return any;
}

/// Today's fixture with "Call with Amma" (tonight) and "Plan with Ancy" (the
/// Fri 23 clash and Ancy's ask) given a 60-character name.
V3TimeSources _longNames() {
  final f = V3TimeFixture.today();
  return timeSourcesWith(
    plans: [
      for (final p in f.plans)
        p.id == 'plan_call_amma' || p.id == 'plan_clash_a'
            ? p.copyWith(title: _kLongName)
            : p,
    ],
  );
}

/// 150 one-off plans in October: five a day on 30 days.
V3TimeSources _monthOf150() {
  final plans = <LocalCalendarEvent>[
    for (var i = 0; i < 150; i++)
      v3A11yPlan(
        'bulk_$i',
        'Plan number ${i + 1}',
        DateTime(2026, 10, 1 + i ~/ 5, 8 + (i % 5) * 2),
        DateTime(2026, 10, 1 + i ~/ 5, 9 + (i % 5) * 2),
        i.isEven ? 'both' : V3TimeFixture.ancyId,
      ),
  ];
  return timeSourcesWith(plans: plans);
}

/// 15 daily habits, each kept every day for a year (about 5,500 check-ins).
V3TimeSources _yearOf15Habits() {
  final from = DateTime.utc(2025, 10, 21);
  final habits = [
    for (var i = 0; i < 15; i++)
      habitRow(
        'yh_$i',
        'Habit number ${i + 1}',
        whenKind: const ['morning', 'evening', 'night', 'anytime'][i % 4],
        startedOn: isoDate(from),
      ),
  ];
  final checkins = <LocalHabitCheckin>[
    for (var d = from; !d.isAfter(HabitsFixture.today); d = addDays(d, 1))
      for (var i = 0; i < 15; i++)
        if ((d.day + i) % 9 != 0) checkin('yh_$i', d, kYou),
  ];
  return HabitsFixture.sources(habits: habits, checkins: checkins);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  final screens = buildV3Phase7ScreenA11ySurfaces();
  final sheets = buildV3Phase7SheetA11ySurfaces();
  final all = [...screens, ...sheets];
  A11ySurface byId(String id) => all.firstWhere((s) => s.id == id);
  const tall = Size(411, 5000);

  group('Item 4 — screen reader names and order', () {
    testWidgets('Time: next up, the free strip as one sentence, routines', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_time_page'), size: tall);
      final labels = _traversal(tester);
      _expectInOrder(labels, [
        _is('Time'),
        _starts('Next up, in 30 min: Call with Amma at 7:00 PM.'),
        _is('Today'),
        _is(
          'Today from 6 AM to 11 PM: plans, routines and free time '
          'together, now 6:30 PM.',
        ),
        _is('Routines today'),
        _is('Water the plants, 7:30 AM · Yours. Mark done for today'),
        _is("Lyla and Cabo's dinner, 6:35 PM · Ancy’s. Mark done for today"),
        _starts('Calendar. '),
        _starts('Routines. '),
        _starts('Habits. '),
      ]);
      // Each routine is read once (its words are in the circle's name).
      expect(labels.where((l) => l == 'Water the plants'), isEmpty);
      h.dispose();
    });

    testWidgets('Day: title, who, the week dots as sentences, all day, free '
        'strip, schedule, Fill the gaps', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_calendar_day_both'), size: tall);
      final labels = _traversal(tester);
      _expectInOrder(labels, [
        _is('Wednesday'),
        _starts('Showing Both.'),
        _is('Monday 19 Oct. plans that are over'),
        _is('Wednesday 21 Oct, today. plans, selected'),
        _is('Friday 23 Oct. plans and a big day'),
        _is('Sunday 25 Oct. plans and a payment due'),
        _is('All day'),
        _is("Riya's birthday is on Friday"),
        _starts('2h free together, in 2 gaps.'),
        _is('Free 8 to 9 PM and after 9:30 PM'),
        _is('Schedule'),
        _is('Plan, Call with Amma, 7 to 8 PM, Both of you'),
        _is('Habit, Read before bed, at 10 PM, Both of you, not yet'),
        _is('Fill the gaps'),
        _is('Add Pay AC instalment to the first free gap'),
      ]);
      h.dispose();
    });

    testWidgets('Day, Fri 23: the clash card says "Clash" in words', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_calendar_day_fri_clash'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('Friday'),
        _is("Riya's birthday is today"),
        _is('1 clash'),
        _is('Clash at 8 PM, You have two plans at 8 PM.'),
        _is('Move one'),
        _is('Keep both'),
        _is('Plan, Plan with Ancy, 7 to 9 PM, Both of you'),
        _is('Plan, Weekly call, 8 to 8:30 PM, You'),
      ]);
      h.dispose();
    });

    testWidgets('Day: Ancy asked you is one sentence, then its answers', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(
        tester,
        byId('v3_calendar_day_ancy_asked'),
        size: tall,
      );
      _expectInOrder(_traversal(tester), [
        _is('Wednesday'),
        _starts('Ancy asked you, Plan with Ancy, Fri 23 Oct · 7 PM'),
        _is('I’m in'),
        _is('Not this time'),
        _is('All day'),
      ]);
      h.dispose();
    });

    testWidgets('Who menu: the title, then the three choices', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_calendar_who_menu'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('SHOW'),
        _is('Both of you'),
        _is('You'),
        _is('Ancy'),
      ]);
      h.dispose();
    });

    testWidgets('Week: free bars as one sentence, each day row is one button', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_calendar_week_both'), size: tall);
      final labels = _traversal(tester);
      _expectInOrder(labels, [
        _is('This week'),
        _is('REST OF THE WEEK'),
        _re(r'^51h 55 min free together\. Most on Sunday: .+ Monday over, '),
        _is('Day by day'),
        _starts('Monday 19 Oct. Morning stand-up, at 9:30 AM, over.'),
        _is('Plan, Morning stand-up, at 9:30 AM, Ancy, over'),
        _starts("Friday 23 Oct. Riya's birthday."),
        _starts('Sunday 25 Oct. Morning stand-up, at 9:30 AM. Due ₹44,201.'),
      ]);
      // The day rows carry the name; no tappable node is unnamed (below).
      h.dispose();
    });

    testWidgets('Month: the grid reads day by day as sentences, then the day', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_calendar_month_both'), size: tall);
      final labels = _traversal(tester);
      final cells = labels
          .where((l) => RegExp(r'^\w+day \d+ Oct').hasMatch(l))
          .toList();
      expect(cells, hasLength(31));
      expect(cells.first, 'Thursday 1 Oct');
      _expectInOrder(labels, [
        _is('October'),
        _is('Monday 19 Oct. plans that are over'),
        _is('Wednesday 21 Oct, today. plans, selected'),
        _is('Friday 23 Oct. plans and a big day'),
        _is('Saturday 31 Oct. plans'),
        _is('Last month'),
        _is('Next month'),
        _is('Today · 3 plans'),
        _is('Plan, Call with Amma, at 7 PM, Both of you'),
        _is('Open the day'),
      ]);
      h.dispose();
    });

    testWidgets('Habits: streak, the month as a sentence, one miss is fine, '
        'each row says its tick strip', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_habits_page'), size: tall);
      final labels = _traversal(tester);
      _expectInOrder(labels, [
        _is('Habits'),
        _starts('Your streak: 22 days in a row'),
        _is('October. 20 of 21 days all kept.'),
        _starts('One miss is fine. 2 rest days left in October.'),
        _is('MORNING'),
        _is('Undo Morning walk for today'),
        _re(r'^Morning walk\. .+ 23 day streak\. Last 14 days: \d+ kept'),
        _is('EVENING'),
        _is('Keep Cook at home'),
        _is('NIGHT'),
        _is('Keep Read before bed'),
      ]);
      h.dispose();
    });

    testWidgets('Habit pages: the strips and week dots read as sentences', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(
        tester,
        byId('v3_habit_page_morning_walk'),
        size: tall,
      );
      _expectInOrder(_traversal(tester), [
        _is('Back'),
        _is('Morning walk'),
        _starts('Day streak: 23 days in a row'),
        _is('Last 30 days: 28 kept, 1 rest day.'),
        _is('Kept in October, 21 of 21, so far'),
        _is('Till it sticks'),
        _starts('59 of 66 days kept.'),
        _is('This week'),
        _is('Monday, kept'),
        _is('Wednesday, today, kept'),
        _is('Sunday, ahead'),
        _is('Details'),
        _is('Pause for a few days'),
        _is('Stop this habit'),
      ]);
      await _pumpSurface(tester, byId('v3_habit_page_gym'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('Gym'),
        _starts('Week streak: 6 weeks in a row'),
        _is('Last 10 weeks: 8 on plan, 1 missed.'),
        _is('This week'),
        _is('1 more by Sun'),
        _is('Wednesday, today, not yet'),
      ]);
      h.dispose();
    });

    testWidgets('Routines: chips with counts, groups in order, Time bought', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_routines_page'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('Routines'),
        _is('All, 11'),
        _is('Yours, 4'),
        _is('Every day'),
        _is('Coffee together. 6:00 AM. Every day · 30 min'),
        _has('Skipped tonight'),
        _has("Ancy's tonight"),
        _is('Every week'),
        _is('Every month'),
        _is('Time bought'),
        _is('Cook, ₹7,500, About 22 hours a month'),
      ]);
      h.dispose();
    });

    testWidgets('Sheets: title first, then details, then the buttons', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_plan_sheet'), size: tall);
      final plan = _traversal(tester);
      expect(plan.indexWhere(_has('Call with Amma')), greaterThanOrEqualTo(0));
      expect(
        plan.indexWhere(_has('Call with Amma')),
        lessThan(plan.indexWhere(_has('Cancel plan'))),
      );
      await _pumpSurface(
        tester,
        byId('v3_routine_sheet_from_list'),
        size: tall,
      );
      final routine = _traversal(tester);
      expect(
        routine.indexWhere(_has('Evening walk')),
        lessThan(routine.indexWhere(_has('Done for today'))),
      );
      await _pumpSurface(tester, byId('v3_hand_it_over_sheet'), size: tall);
      _expectInOrder(_traversal(tester), [
        _has('Can you take this?'),
        _has('Just tonight'),
        _has('From now on'),
      ]);
      await _pumpSurface(tester, byId('v3_habit_sticks_page'), size: tall);
      expect(_traversal(tester).where(_has('Morning walk')), isNotEmpty);
      h.dispose();
    });

    testWidgets('Every Phase 7 button and field has a name', (tester) async {
      final h = tester.ensureSemantics();
      for (final s in all) {
        await _pumpSurface(tester, s, size: const Size(411, 3000));
        final unnamed = <String>[];
        void walk(SemanticsNode n) {
          final d = n.getSemanticsData();
          final tappable = d.hasAction(SemanticsAction.tap);
          if (tappable &&
              n.label.trim().isEmpty &&
              d.value.trim().isEmpty &&
              d.hint.trim().isEmpty) {
            unnamed.add(n.toString());
          }
          n.visitChildren((c) {
            walk(c);
            return true;
          });
        }

        walk(
          tester
              .binding
              .renderViews
              .first
              .owner!
              .semanticsOwner!
              .rootSemanticsNode!,
        );
        expect(unnamed, isEmpty, reason: s.id);
      }
      h.dispose();
    });
  });

  group('Item 4 — 200% text with bold, tap targets, reduce motion, words', () {
    testWidgets('every screen and sheet holds at 200% + bold at 320 and 411', (
      tester,
    ) async {
      for (final s in all) {
        for (final size in const [Size(320, 780), Size(411, 914)]) {
          await _pumpSurface(tester, s, size: size, textScale: 2.0, bold: true);
          expect(tester.takeException(), isNull, reason: '${s.id} @ $size');
        }
      }
    });

    testWidgets('every tappable node is at least 44 x 44 (Day schedule cards '
        'aside, see the a11y surfaces)', (tester) async {
      final h = tester.ensureSemantics();
      for (final s in all) {
        await _pumpSurface(tester, s, size: const Size(411, 3000));
        final small = <String>[];
        void walk(SemanticsNode n, Matrix4 t) {
          final m = n.transform == null
              ? t
              : (t.clone()..multiply(n.transform!));
          final d = n.getSemanticsData();
          if (d.hasAction(SemanticsAction.tap) && !n.isInvisible) {
            final r = MatrixUtils.transformRect(m, n.rect);
            // Only targets wholly on screen (a row cut by the edge is
            // measured when it scrolls in).
            final onScreen =
                (Offset.zero & const Size(411, 3000))
                    .inflate(0.5)
                    .contains(r.topLeft) &&
                (Offset.zero & const Size(411, 3000))
                    .inflate(0.5)
                    .contains(r.bottomRight);
            final schedule = RegExp(
              r'^(Plan|Routine|Habit), ',
            ).hasMatch(n.label);
            if (onScreen && !schedule && (r.width < 43.5 || r.height < 43.5)) {
              small.add('${n.label} ${r.size}');
            }
          }
          n.visitChildren((c) {
            walk(c, m);
            return true;
          });
        }

        walk(
          tester
              .binding
              .renderViews
              .first
              .owner!
              .semanticsOwner!
              .rootSemanticsNode!,
          Matrix4.identity(),
        );
        expect(small, isEmpty, reason: s.id);
      }
      h.dispose();
    });

    testWidgets('reduce motion: nothing is still animating after one frame', (
      tester,
    ) async {
      for (final id in const [
        'v3_time_page',
        'v3_calendar_day_both',
        'v3_calendar_week_both',
        'v3_calendar_month_both',
        'v3_routines_page',
        'v3_habits_page',
        'v3_habit_page_morning_walk',
        'v3_habit_sticks_page',
        'v3_plan_sheet',
        'v3_add_plan_what',
        'v3_hand_it_over_sheet',
        'v3_home_time_next_plan',
      ]) {
        await _pumpSurface(tester, byId(id), settle: false);
        await tester.pump();
        await tester.pump();
        expect(tester.hasRunningAnimations, isFalse, reason: id);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('clash, big day, rest day and missed week carry words', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_calendar_day_fri_clash'), size: tall);
      var labels = _traversal(tester);
      expect(labels.where(_starts('Clash at 8 PM')), hasLength(1));
      expect(labels.where(_is('1 clash')), hasLength(1));
      expect(labels.where(_has('a big day')), isNotEmpty);
      await _pumpSurface(tester, byId('v3_clash_card'), size: tall);
      expect(_traversal(tester).where(_has('Clash')), isNotEmpty);
      await _pumpSurface(tester, byId('v3_add_plan_clash'), size: tall);
      expect(
        _traversal(tester).where(_has("You're both busy then")),
        isNotEmpty,
      );
      await _pumpSurface(tester, byId('v3_calendar_month_both'), size: tall);
      expect(
        _traversal(tester).where(_is('Friday 23 Oct. plans and a big day')),
        hasLength(1),
      );
      await _pumpSurface(
        tester,
        byId('v3_habit_page_morning_walk'),
        size: tall,
      );
      labels = _traversal(tester);
      expect(labels.where(_has('1 rest day')), isNotEmpty);
      await _pumpSurface(tester, byId('v3_habit_page_gym'), size: tall);
      expect(_traversal(tester).where(_has('1 missed')), isNotEmpty);
      await _pumpSurface(tester, byId('v3_habits_page'), size: tall);
      expect(_traversal(tester).where(_has('rest days left')), isNotEmpty);
      // No blame words anywhere on the Time pages.
      for (final id in const [
        'v3_habits_page',
        'v3_habit_page_gym',
        'v3_habit_page_morning_walk',
        'v3_calendar_day_fri_clash',
      ]) {
        await _pumpSurface(tester, byId(id), size: tall);
        for (final l in _traversal(tester)) {
          expect(l.toLowerCase(), isNot(contains('overdue')), reason: l);
          expect(l.toLowerCase(), isNot(contains('lost your streak')));
          expect(l.toLowerCase(), isNot(contains('you broke')));
        }
      }
      h.dispose();
    });
  });

  group('Item 5 — responsive at 320 / 411 / 840', () {
    testWidgets('every Phase 7 screen and sheet: no overflow at three widths', (
      tester,
    ) async {
      for (final s in all) {
        for (final size in _kWidths) {
          await _pumpSurface(tester, s, size: size);
          expect(tester.takeException(), isNull, reason: '${s.id} @ $size');
        }
      }
    });

    testWidgets('a 60-character plan name wraps uncut on cards, sheets, Day, '
        'Week and Month', (tester) async {
      expect(_kLongName.length, 60);
      final sources = _longNames();
      final day = calendarDayOverrides(sources: AsyncValue.data(sources));
      for (final size in _kWidths) {
        final tallView = Size(size.width, 5000);
        for (final (name, page, overrides)
            in <(String, Widget, List<Override>)>[
              ('Time', const V3TimePage(), day),
              ('Day', const V3CalendarDayPage(hasBottomNav: false), day),
              (
                'Day, Fri 23 clash',
                V3CalendarDayPage(
                  hasBottomNav: false,
                  initialDay: DateTime(2026, 10, 23),
                ),
                day,
              ),
              (
                'Day, ask card',
                const V3CalendarDayPage(hasBottomNav: false),
                [
                  ...day,
                  v3AsksNowProvider.overrideWithValue(
                    V3TimeFixture.today().asks,
                  ),
                ],
              ),
              ('Week', const V3CalendarWeekPage(hasBottomNav: false), day),
              ('Month', const V3CalendarMonthPage(hasBottomNav: false), day),
              (
                'Plan sheet',
                wrapV3Phase7Sheet(planSheetFor('plan_call_amma')),
                timeSheetOverrides(sources: sources),
              ),
            ]) {
          await _pumpPage(
            tester,
            Scaffold(body: page),
            overrides,
            size: tallView,
          );
          expect(tester.takeException(), isNull, reason: '$name @ $size');
          expect(
            find.textContaining(_kLongName, findRichText: true),
            findsWidgets,
            reason: '$name @ $size',
          );
          expect(_cut(tester, _kLongName), isFalse, reason: '$name @ $size');
        }
      }
    });

    testWidgets('a month of 150 plans builds one day at a time and scrolls', (
      tester,
    ) async {
      final overrides = calendarDayOverrides(
        sources: AsyncValue.data(_monthOf150()),
      );
      bool isBulkRow(Widget w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('v3_agenda_plan_bulk_');
      for (final size in _kWidths) {
        await _pumpPage(
          tester,
          const V3CalendarMonthPage(hasBottomNav: false),
          overrides,
          size: size,
        );
        expect(tester.takeException(), isNull, reason: '$size');
        final built = find
            .byWidgetPredicate(isBulkRow, skipOffstage: false)
            .evaluate()
            .length;
        expect(built, 5, reason: 'only the selected day is built @ $size');
        // Pick another day, then scroll the page and fling it back.
        await tester.ensureVisible(
          find.byKey(V3CalendarMonthPage.cellKey(DateTime.utc(2026, 10, 30))),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(V3CalendarMonthPage.cellKey(DateTime.utc(2026, 10, 30))),
        );
        await tester.pumpAndSettle();
        expect(find.text('Plan number 150'), findsOneWidget, reason: '$size');
        final scrollable = find
            .descendant(
              of: find.byKey(V3CalendarMonthPage.pageKey),
              matching: find.byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              ),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(V3CalendarMonthPage.openDayKey),
          300,
          scrollable: scrollable,
        );
        for (var i = 0; i < 6; i++) {
          await tester.fling(scrollable, const Offset(0, 2000), 6000);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size');
        // The Week page with 35 of them lays out too.
        await _pumpPage(
          tester,
          const V3CalendarWeekPage(hasBottomNav: false),
          overrides,
          size: size,
        );
        expect(tester.takeException(), isNull, reason: 'Week @ $size');
      }
    });

    testWidgets(
      'a year of check-ins on 15 habits draws one month and scrolls',
      (tester) async {
        final h = tester.ensureSemantics();
        final overrides = habitsOverrides(sources: _yearOf15Habits());
        for (final size in _kWidths) {
          await _pumpPage(
            tester,
            const V3HabitsPage(hasBottomNav: false),
            overrides,
            size: size,
          );
          expect(tester.takeException(), isNull, reason: '$size');
          expect(find.text('15 habits'), findsOneWidget, reason: '$size');
          final scrollable = find
              .descendant(
                of: find.byKey(V3HabitsPage.pageKey),
                matching: find.byWidgetPredicate(
                  (w) =>
                      w is Scrollable && w.axisDirection == AxisDirection.down,
                ),
              )
              .first;
          await tester.scrollUntilVisible(
            find.byKey(V3HabitsPage.rowKey('yh_14'), skipOffstage: false),
            600,
            scrollable: scrollable,
            maxScrolls: 100,
          );
          await tester.pumpAndSettle();
          for (var i = 0; i < 8; i++) {
            await tester.fling(scrollable, const Offset(0, 3000), 8000);
            await tester.pump(const Duration(milliseconds: 16));
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$size');
          // A month back is still one month of days.
          await tester.tap(find.bySemanticsLabel('Month before'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$size');
        }
        h.dispose();
      },
    );
  });
}
