import 'package:clock/clock.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_bought/time_bought_words.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/widgets/v3_page_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/calendar_day_harness.dart';
import '../v3/time/habits_harness.dart';
import '../v3/time/routines_harness.dart';
import '../v3/time/time_page_harness.dart';
import 'golden_harness.dart';

// V3.15b: the view switch. 393 and 320 wide (rule 10).

List<Size> _sizes(double h) => [Size(393, h), Size(320, h)];

/// A header with the pill left of the +, as Money and Routines mount it.
Widget _header(V3View view) => Material(
  color: V3Colors.bg,
  child: Padding(
    padding: const EdgeInsets.fromLTRB(
      V3Space.pageMargin,
      V3Space.xl,
      V3Space.pageMargin,
      0,
    ),
    child: Align(
      alignment: Alignment.topCenter,
      child: V3PageHeader(
        title: 'Routines',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            V3ViewPill(view: view, onChanged: (_) {}),
            V3HeaderIconButton.add(semanticLabel: 'Add', onTap: () {}),
          ],
        ),
      ),
    ),
  ),
);

Future<void> _openMenu(
  WidgetTester tester,
  String path,
  Size size,
  double scale,
) async {
  await tester.tap(find.byKey(V3ViewKeys.pill));
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  for (final v in V3View.values) {
    testWidgets('the pill, ${v.name}', (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        'v3_15b_pill_${v.name}',
        _header(v),
        widths: _sizes(160),
        textScales: const [1.0],
        overrides: [...timePageOverrides()],
      );
    });
  }

  testWidgets('the open menu (692:13784)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_15b_menu_open',
      _header(V3View.together),
      widths: _sizes(360),
      textScales: const [1.0],
      overrides: [...timePageOverrides()],
      onCapture: _openMenu,
    );
  });

  testWidgets("Calendar Day in Ancy's view (692:41837)", (tester) async {
    SharedPreferences.setMockInitialValues(calendarPrefs());
    await v3ScreenGoldenMatrix(
      tester,
      'v3_15b_calendar_day_ancy',
      const V3CalendarDayPage(hasBottomNav: false),
      widths: _sizes(2600),
      textScales: const [1.0],
      overrides: calendarDayOverrides(who: V3View.partner),
      clock: Clock.fixed(V3TimeFixture.now),
    );
  });

  testWidgets('Routines in Together (692:38905)', (tester) async {
    final List<Override> overrides = routinesOverrides(
      timeBought: timeBoughtFromRows(V3TimeFixture.today().bills),
    );
    await v3ScreenGoldenMatrix(
      tester,
      'v3_15b_routines_together',
      const V3RoutinesPage(hasBottomNav: false),
      widths: _sizes(2000),
      textScales: const [1.0],
      overrides: overrides,
      clock: Clock.fixed(kTimePageNow),
    );
  });

  testWidgets('Habits in Together (692:41137)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_15b_habits_together',
      const V3HabitsPage(hasBottomNav: false, initialWho: V3View.together),
      widths: _sizes(1400),
      textScales: const [1.0],
      overrides: habitsOverrides(),
      clock: Clock.fixed(kTimePageNow),
    );
  });

  testWidgets("Habits in Ancy's view (692:40878)", (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_15b_habits_ancy',
      const V3HabitsPage(hasBottomNav: false, initialWho: V3View.partner),
      widths: _sizes(1500),
      textScales: const [1.0],
      overrides: habitsOverrides(),
      clock: Clock.fixed(kTimePageNow),
    );
  });

  testWidgets("Habits in Saba's view (692:39797, V3.17f)", (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_17f_habits_saba',
      const V3HabitsPage(hasBottomNav: false),
      widths: _sizes(1500),
      textScales: const [1.0],
      overrides: habitsOverrides(),
      clock: Clock.fixed(kTimePageNow),
    );
  });
}
