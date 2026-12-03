import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/asks/ask_data.dart';
import 'package:cove/v3/time/asks/v3_ask_card.dart';
import 'package:cove/v3/time/asks/v3_clash_card.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../v3/time/time_page_harness.dart';
import 'golden_harness.dart';

// PLACEHOLDER figures from frames 486:30144 and 486:30961 (decision 11).

const _you = V3TimeFixture.youId;
const _ancy = V3TimeFixture.ancyId;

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

V3TimeSources _sources(List<LocalCalendarEvent> plans) => V3TimeSources(
  plans: plans,
  routines: const [],
  routineEvents: const [],
  ticks: const [],
  skips: const [],
  ownerOverrides: const [],
  habits: const [],
  checkins: const [],
  restDays: const [],
);

V3ClashCardData _clash(List<LocalCalendarEvent> plans) {
  final parsed = CalendarParsed(_sources(plans));
  return computeClashCard(
    day: DateTime.utc(2026, 10, 23),
    occurrences: occurrencesForDay(
      day: DateTime.utc(2026, 10, 23),
      plans: parsed.plans,
    ),
    people: kTimePagePeople,
    kept: const {},
    asks: const [],
    now: V3TimeFixture.now,
  )!;
}

Widget _onBg(Widget card) => Scaffold(
  backgroundColor: V3Colors.bg,
  body: Padding(
    padding: const EdgeInsets.fromLTRB(
      V3Space.pageMargin,
      V3Space.headerTop,
      V3Space.pageMargin,
      0,
    ),
    child: Align(alignment: Alignment.topCenter, child: card),
  ),
);

Future<void> _matrix(WidgetTester tester, String name, Widget card) =>
    v3ScreenGoldenMatrix(
      tester,
      name,
      _onBg(card),
      widths: const [Size(320, 400), Size(411, 400), Size(840, 400)],
      textScales: const [1.0],
      clock: Clock.fixed(V3TimeFixture.now),
    );

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  final movie = _plan(
    'p_movie',
    'Movie night at home',
    DateTime(2026, 10, 22, 20),
    DateTime(2026, 10, 22, 22),
    _ancy,
  );
  final ask = LocalTimeAsk(
    id: 'a',
    homeId: V3TimeFixture.homeId,
    kind: 'plan',
    subjectId: 'p_movie',
    fromMember: _ancy,
    toMember: _you,
    proposedStart: DateTime(2026, 10, 22, 20),
    proposedEnd: DateTime(2026, 10, 22, 22),
    status: 'waiting',
    createdAt: DateTime(2026, 10, 21, 12),
  );
  V3AskCardData card(List<LocalCalendarEvent> plans) => computeAskCard(
    ask: ask,
    plans: plans,
    routineEvents: const [],
    parsed: CalendarParsed(_sources(plans)),
    people: kTimePagePeople,
    zone: CoveTimeZone.device,
  )!;

  testWidgets('Calendar 11, Ancy asked you (486:30203)', (tester) async {
    await _matrix(
      tester,
      'v3_ask_card',
      V3AskCard(
        data: card([movie]),
        asker: kTimePageHeader.partner,
        onYes: () {},
        onNo: () {},
      ),
    );
  });

  testWidgets('Ancy asked you, you are busy', (tester) async {
    final gym = _plan(
      'p_gym',
      'Gym',
      DateTime(2026, 10, 22, 20),
      DateTime(2026, 10, 22, 21),
      _you,
    );
    await _matrix(
      tester,
      'v3_ask_card_busy',
      V3AskCard(
        data: card([movie, gym]),
        asker: kTimePageHeader.partner,
        onYes: () {},
        onNo: () {},
      ),
    );
  });

  final dinner = _plan(
    'p_dinner',
    "Dinner at Riya and Karan's",
    DateTime(2026, 10, 23, 20),
    DateTime(2026, 10, 23, 22),
    kOwnerBoth,
  );

  testWidgets('Fri 23 clash card (486:31062)', (tester) async {
    final team = _plan(
      'p_team',
      'Team dinner, Indiranagar',
      DateTime(2026, 10, 23, 20),
      DateTime(2026, 10, 23, 22),
      _ancy,
    );
    await _matrix(
      tester,
      'v3_clash_card',
      V3ClashCard(
        data: _clash([dinner, team]),
        partnerName: 'Ancy',
        onAsk: () {},
        onKeepBoth: () {},
      ),
    );
  });

  testWidgets('Clash card, two of your own plans', (tester) async {
    final call = _plan(
      'p_call',
      'Weekly call',
      DateTime(2026, 10, 23, 20),
      DateTime(2026, 10, 23, 20, 30),
      _you,
    );
    await _matrix(
      tester,
      'v3_clash_card_own',
      V3ClashCard(
        data: _clash([dinner, call]),
        partnerName: 'Ancy',
        onMoveOne: () {},
        onKeepBoth: () {},
      ),
    );
  });
}
