// V3.17k: 393-wide renders of the Phase 17 states built without a Figma
// frame that no golden shows.
// Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run: flutter test --update-goldens test/compare/v3_17k_unframed_render.dart
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../v3/time/calendar_day_harness.dart';
import '../v3/time/day_went_harness.dart';
import '../v3/time/v3_time_empty_17i_test.dart'
    show emptyWeekSources, failingPlansOverrides;
import '../v3/time/week_arrows_harness.dart';

const _out = '../../build/compare/V3.17k/unframed';
const _size = Size(393, 1400);

Future<void> _render(
  WidgetTester tester,
  String name,
  Widget page, {
  V3TimeSources? sources,
  V3View who = V3View.together,
  List<Override> extra = const [],
}) async {
  SharedPreferences.setMockInitialValues(calendarPrefs());
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = _size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(V3TimeFixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...calendarDayOverrides(
            who: who,
            sources: sources == null ? null : AsyncValue.data(sources),
            bills: const [],
          ),
          ...extra,
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: V3ToastHost(
            autoDismiss: false,
            child: ColoredBox(color: V3Colors.bg, child: page),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('$_out/$name.393.png'),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

/// A plan from 5 to 10 PM on each [days] of the week ahead (26 Oct on).
List<LocalCalendarEvent> _evenings(List<int> days) => [
  for (final d in days)
    wentPlan(
      'p_eve_$d',
      'Evening out',
      DateTime(2026, 10, 26 + d, 17),
      DateTime(2026, 10, 26 + d, 22),
    ),
];

Widget _week(DateTime? day) =>
    V3CalendarWeekPage(hasBottomNav: false, initialDay: day);
Widget _day(DateTime day) => V3CalendarDayPage(
  hasBottomNav: false,
  initialDay: DateTime.utc(day.year, day.month, day.day),
);

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('later day, no free window', (tester) async {
    await _render(
      tester,
      'c_later-day-no-free-time',
      _day(kLaterDay),
      sources: wentSources(
        plans: [
          wentPlan(
            'p_offsite',
            'Team offsite',
            DateTime(2026, 10, 24, 6),
            DateTime(2026, 10, 24, 23, 30),
          ),
        ],
      ),
    );
  });

  testWidgets('later day, one person (FREE)', (tester) async {
    await _render(
      tester,
      'c_later-day-free-saba',
      _day(kLaterDay),
      sources: weekSources(),
      who: V3View.viewer,
    );
  });

  testWidgets('past day with nothing due', (tester) async {
    await _render(
      tester,
      'c_past-day-nothing-due',
      _day(DateTime(2026, 8, 20)),
      sources: weekSources(),
    );
  });

  testWidgets('week ahead, one person', (tester) async {
    await _render(
      tester,
      'd_week-ahead-saba',
      _week(kWeekAhead),
      sources: weekSources(),
      who: V3View.viewer,
    );
  });

  testWidgets('week ahead, one free evening', (tester) async {
    await _render(
      tester,
      'd_week-ahead-one-evening',
      _week(kWeekAhead),
      sources: wentSources(plans: _evenings([0, 1, 2, 3, 4, 5])),
    );
  });

  testWidgets('week ahead, no free evening', (tester) async {
    await _render(
      tester,
      'd_week-ahead-no-evening',
      _week(kWeekAhead),
      sources: wentSources(plans: _evenings([0, 1, 2, 3, 4, 5, 6])),
    );
  });

  testWidgets('week gone with nothing due', (tester) async {
    await _render(
      tester,
      'd_week-gone-nothing-due',
      _week(DateTime(2026, 8, 17)),
      sources: weekSources(),
    );
  });

  testWidgets('a week two away', (tester) async {
    await _render(
      tester,
      'd_week-two-away',
      _week(DateTime(2026, 11, 2)),
      sources: weekSources(),
    );
  });

  testWidgets('no routines in the foot', (tester) async {
    await _render(
      tester,
      'e_foot-no-routines',
      _day(DateTime(2026, 10, 21)),
      sources: V3TimeSources(
        plans: [
          wentPlan(
            'p_vet',
            'Vet for Cabo',
            DateTime(2026, 10, 21, 20),
            DateTime(2026, 10, 21, 21),
          ),
        ],
      ),
    );
  });

  testWidgets('empty this week', (tester) async {
    await _render(
      tester,
      'i_empty-this-week',
      _week(null),
      sources: emptyWeekSources(),
    );
  });

  testWidgets("couldn't load on Week", (tester) async {
    await _render(
      tester,
      'i_couldnt-load-week',
      _week(null),
      extra: failingPlansOverrides(<int>[]),
    );
  });

  testWidgets("couldn't load on Month", (tester) async {
    await _render(
      tester,
      'i_couldnt-load-month',
      const V3CalendarMonthPage(hasBottomNav: false),
      extra: failingPlansOverrides(<int>[]),
    );
  });
}
