// V3.17h goldens at 393 and 320 (change 54): Add a plan with Ask Ancy first
// (692:42114), a plan waiting for Ancy (692:42161), your own clash
// (692:42189), Ancy asks to move a plan (692:42218), Ancy hands over a
// routine (692:42274) and Home's top card (692:42330).
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/add_plan/v3_add_plan_flow.dart';
import 'package:cove/v3/time/add_plan/v3_own_clash_popup.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../v3/time/add_plan_harness.dart';
import '../v3/time/calendar_day_harness.dart';
import '../v3/time/time_page_harness.dart';
import '../v3/time/time_sheets_harness.dart';
import 'golden_harness.dart';

const _you = V3TimeFixture.youId;
const _ancy = V3TimeFixture.ancyId;
final DateTime _now = V3TimeFixture.now; // Wed 21 Oct 2026, 6:30 PM

LocalCalendarEvent _plan(
  String id,
  String title,
  DateTime start,
  DateTime end,
  String owner,
) => LocalCalendarEvent(
  id: id,
  homeId: V3TimeFixture.homeId,
  title: title,
  startTime: start,
  endTime: end,
  isAllDay: false,
  createdAt: DateTime(2026, 9, 1),
  createdBy: _you,
  owner: owner,
);

LocalTimeAsk _ask(
  String id,
  String subject, {
  String kind = 'plan',
  String from = _ancy,
  String to = _you,
  String? scope,
  required DateTime start,
  required DateTime end,
  DateTime? created,
}) => LocalTimeAsk(
  id: id,
  homeId: V3TimeFixture.homeId,
  kind: kind,
  subjectId: subject,
  fromMember: from,
  toMember: to,
  scope: scope,
  proposedStart: start,
  proposedEnd: end,
  status: 'waiting',
  createdAt: created ?? DateTime(2026, 10, 21, 12),
);

/// Your Movie night on Fri 8 PM, Ancy's team dinner then, and her ask to
/// move yours to Sat 7 PM.
final LocalCalendarEvent _movie = _plan(
  'p_movie',
  'Movie night',
  DateTime(2026, 10, 23, 20),
  DateTime(2026, 10, 23, 22),
  _you,
);
final LocalCalendarEvent _team = _plan(
  'p_team',
  'Team dinner',
  DateTime(2026, 10, 23, 19),
  DateTime(2026, 10, 23, 22),
  _ancy,
);
final LocalTimeAsk _moveAsk = _ask(
  'm',
  'p_movie',
  start: DateTime(2026, 10, 24, 19),
  end: DateTime(2026, 10, 24, 21),
);

V3TimeSources _withPlans(List<LocalCalendarEvent> extra) => timeSourcesWith(
  plans: [...V3TimeFixture.today().plans, ...extra],
);

Override _asks(List<LocalTimeAsk> asks) =>
    v3TimeAsksProvider.overrideWith((ref) => Stream.value(asks));

const List<Size> _sheetWidths = [Size(393, 852), Size(320, 852)];
const List<Size> _pageWidths = [Size(393, 900), Size(320, 900)];

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('Add a plan, Ask Ancy first (692:42114)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_17h_add_plan_ask_first',
      timeSheetBackdrop(
        V3AddPlanFlow(
          initialName: 'Coffee with Meera and Arjun',
          initialStep: V3AddPlanStep.when,
          initialDay: DateTime(2026, 10, 24),
          initialAskFirst: true,
        ),
      ),
      widths: _sheetWidths,
      textScales: const [1.0],
      overrides: addPlanOverrides(),
      clock: Clock.fixed(_now),
    );
  });

  testWidgets('Plan, waiting for Ancy (692:42161)', (tester) async {
    final coffee = _plan(
      'p_coffee',
      'Coffee with Meera and Arjun',
      DateTime(2026, 10, 24, 11),
      DateTime(2026, 10, 24, 12),
      _you,
    );
    await v3ScreenGoldenMatrix(
      tester,
      'v3_17h_waiting',
      V3ToastHost(
        child: V3ItemSheetPreview(
          background: const ColoredBox(color: V3Colors.bg),
          page: V3PlanSheetItem.page(
            'p_coffee',
            name: 'Coffee with Meera and Arjun',
          ),
        ),
      ),
      widths: const [Size(393, 852), Size(320, 568)],
      textScales: const [1.0],
      overrides: [
        ...timeSheetOverrides(sources: _withPlans([coffee])),
        _asks([
          _ask(
            'w',
            'p_coffee',
            from: _you,
            to: _ancy,
            start: DateTime(2026, 10, 24, 11),
            end: DateTime(2026, 10, 24, 12),
            created: _now.subtract(const Duration(minutes: 2)),
          ),
        ]),
      ],
      clock: Clock.fixed(_now),
    );
  });

  testWidgets('Your own clash, the pop-up (692:42189)', (tester) async {
    const people = [V3AvatarPerson(name: 'Saba'), V3AvatarPerson(name: 'Ancy')];
    await v3ScreenGoldenMatrix(
      tester,
      'v3_17h_own_clash',
      Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: V3Colors.bg),
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: V3OwnClashPopup(
              title: 'You already have plans at 8 PM',
              line:
                  'Dinner at Riya’s, Fri 23 Oct · 8 PM. Your new plan, '
                  'Movie night, is at the same time.',
              theirs: const OwnClashPlan(
                title: 'Dinner at Riya’s',
                startMinute: 20 * 60,
                people: people,
                both: true,
              ),
              mine: OwnClashPlan(
                title: 'Movie night',
                startMinute: 20 * 60,
                people: [people.first],
              ),
            ),
          ),
        ],
      ),
      widths: _sheetWidths,
      textScales: const [1.0],
      clock: Clock.fixed(_now),
    );
  });

  testWidgets('Day, Ancy asks to move a plan (692:42218)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_17h_ask_move',
      const V3CalendarDayPage(hasBottomNav: false),
      widths: _pageWidths,
      textScales: const [1.0],
      overrides: [
        ...calendarDayOverrides(
          sources: AsyncValue.data(_withPlans([_movie, _team])),
        ),
        _asks([_moveAsk]),
      ],
      clock: Clock.fixed(kTimePageNow),
    );
  });

  testWidgets('Day, Ancy hands over a routine (692:42274)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_17h_ask_hand_over',
      const V3CalendarDayPage(hasBottomNav: false),
      widths: _pageWidths,
      textScales: const [1.0],
      overrides: [
        ...calendarDayOverrides(
          sources: AsyncValue.data(V3TimeFixture.today().toSources()),
        ),
        _asks([
          _ask(
            'h',
            're_bedsheets',
            kind: 'handover',
            scope: 'tonight',
            start: DateTime(2026, 10, 21, 18, 35),
            end: DateTime(2026, 10, 21, 19, 5),
          ),
        ]),
      ],
      clock: Clock.fixed(kTimePageNow),
    );
  });

  testWidgets('Home, Ancy asked you on top (692:42330)', (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_17h_home_ask',
      const V3ToastHost(child: V3Home()),
      widths: _pageWidths,
      textScales: const [1.0],
      overrides: [
        ...f.providerOverrides(),
        appDatabaseProvider.overrideWithValue(_StubAppDatabase()),
        v3TimeSourcesProvider.overrideWithValue(
          AsyncValue.data(_withPlans([_movie, _team])),
        ),
        v3TimePeopleProvider.overrideWithValue(kTimePagePeople),
        _asks([_moveAsk]),
      ],
      clock: Clock.fixed(f.now),
    );
  });
}

/// Home's layout reads the database; a stub keeps it on the default layout.
class _StubAppDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;

  @override
  Future<int> clearProfileActivityEvents() async => 0;

  @override
  Future<void> close() async {}
}
