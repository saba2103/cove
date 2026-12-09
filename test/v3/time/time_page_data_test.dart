// The old Time page's data (`computeTimePage`), which Home's Time widgets
// and the Time tab's day one still read (moved here in V3.17a).
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/charts/v3_free_strip.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'time_page_harness.dart';

V3TimePageData _page(V3TimeSources sources, {DateTime? now}) => computeTimePage(
  sources: sources,
  people: kTimePagePeople,
  now: now ?? kTimePageNow,
);

LocalCalendarEvent _plan(String id, String title, DateTime s, DateTime e) =>
    LocalCalendarEvent(
      id: id,
      homeId: V3TimeFixture.homeId,
      title: title,
      startTime: s,
      endTime: e,
      isAllDay: false,
      createdAt: DateTime(2026, 10, 1),
      createdBy: V3TimeFixture.youId,
      owner: 'both',
    );

void main() {
  group('free-together sentence', () {
    test('0 to 4 windows', () {
      expect(freeTogetherSentence(const []), isNull);
      expect(freeTogetherSentence(const ['7:30']), 'Free together at 7:30.');
      expect(
        freeTogetherSentence(const ['7:30', '8:45']),
        'Free together at 7:30 and 8:45.',
      );
      expect(
        freeTogetherSentence(const ['7:30', '8:45', '9:30']),
        'Free together at 7:30, 8:45 and 9:30.',
      );
      expect(
        freeTogetherSentence(const ['6:00', '7:30', '8:45', '9:30']),
        'Free together at 6:00, 7:30, 8:45 and 9:30.',
      );
    });

    test('windows come from the shared rule (V3.7b)', () {
      final d = _page(V3TimeFixture.today().toSources());
      expect(freeTogetherTimes(d.free), ['8:00', '9:30']);
    });
  });

  group('page data from the fixture', () {
    test('next up, strip, routines and rows', () {
      final d = _page(V3TimeFixture.today().toSources());
      expect(d.isDayOne, isFalse);
      expect(d.nextUp!.title, 'Call with Amma');
      expect(d.nextUp!.clock, '7:00');
      expect(d.nextUp!.period, 'PM');
      expect(d.nextUp!.whenLabel, 'In 30 min');
      expect(d.nextUp!.owner, V3TimeOwner.both);
      expect(d.slots, hasLength(69));
      expect(d.nowIndex, 50);
      expect(d.slots[52], V3TimeSlotKind.plan); // 7 PM
      expect(d.slots[48], V3TimeSlotKind.quiet); // 6:00 PM
      expect(d.slots[51], V3TimeSlotKind.routine); // pets' dinner 6:45
      expect(d.slots[56], V3TimeSlotKind.freeTogether); // 8 PM
      expect(d.routinesLeft.map((r) => r.title), [
        'Water the plants',
        "Lyla and Cabo's dinner",
        'Evening walk, Lyla and Cabo',
        'Lights out',
      ]);
      // "Just tonight": the walk is Ancy's today.
      expect(d.routinesLeft[2].owner, V3TimeOwner.partner);
      expect(d.routinesDoneToday, 2);
      expect(d.plansToday, 3);
      expect(d.bigDayTitle, "Riya's birthday");
      expect(d.jobsAtHome, 11);
      expect(d.habitsLeftToday, 2);
    });

    test('nothing left today: the next plan on a later day, with its day', () {
      final d = _page(
        V3TimeFixture.today().toSources(),
        now: DateTime(2026, 10, 21, 22, 0),
      );
      expect(d.nextUp!.isToday, isFalse);
      expect(d.nextUp!.whenLabel, 'Thu 22');
      expect(d.nextUp!.title, 'Tuesday and Thursday class');
    });

    test('no plans at all: no next up', () {
      final d = _page(timeSourcesWith(plans: const []));
      expect(d.nextUp, isNull);
      expect(d.isDayOne, isFalse);
    });

    test('day one', () {
      final d = _page(V3TimeFixture.dayOne().toSources());
      expect(d.isDayOne, isTrue);
    });

    test('no free window today', () {
      final d = _page(
        timeSourcesWith(
          plans: [
            _plan(
              'busy',
              'Long evening',
              DateTime(2026, 10, 21, 18, 30),
              DateTime(2026, 10, 21, 23),
            ),
          ],
        ),
      );
      expect(d.free.windows, isEmpty);
    });
  });
}
