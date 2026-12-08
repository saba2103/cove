import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/mood_widget.dart';
import 'package:cove/v3/home/widgets/next_plan_widget.dart';
import 'package:cove/v3/home/widgets/routines_widget.dart';
import 'package:cove/v3/home/widgets/todo_widget.dart';
import 'package:cove/v3/savings/saving_models.dart';
import 'package:cove/v3/savings/v3_savings_page_sections.dart';
import 'package:cove/v3/time/calendar/calendar_header.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

// V3.12q: wherever two avatars overlap, the second one's ring sits outside
// its photo, so both photos are the same size (Figma 692:12686).

class _Portrait extends ImageProvider<_Portrait> {
  final ui.Image image;
  final String id;
  const _Portrait(this.image, this.id);

  @override
  Future<_Portrait> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_Portrait>(this);

  @override
  ImageStreamCompleter loadImage(_Portrait key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
        SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
      );

  @override
  bool operator ==(Object other) => other is _Portrait && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

Future<ui.Image> _portrait(WidgetTester tester, Color bg, Color fg) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const s = 64.0;
  canvas.drawRect(const Rect.fromLTWH(0, 0, s, s), Paint()..color = bg);
  canvas.drawCircle(const Offset(s / 2, 23), 11, Paint()..color = fg);
  canvas.drawOval(const Rect.fromLTWH(12, 39, 40, 30), Paint()..color = fg);
  final picture = recorder.endRecording();
  final image = await tester.runAsync(() => picture.toImage(64, 64));
  picture.dispose();
  return image!;
}

Future<(V3AvatarPerson, V3AvatarPerson)> _couple(WidgetTester tester) async {
  // Saba dark, Ancy light: a ring that eats into Ancy shows at once.
  final saba = await _portrait(tester, V3Colors.graphite, V3Colors.paper);
  final ancy = await _portrait(tester, V3Colors.ghost, V3Colors.ink);
  return (
    V3AvatarPerson(name: 'Saba', imageProvider: _Portrait(saba, 'saba')),
    V3AvatarPerson(name: 'Ancy', imageProvider: _Portrait(ancy, 'ancy')),
  );
}

final _now = DateTime(2026, 10, 21, 18, 30);
const _w393 = <Size>[Size(393, 852)];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('every size, photos and initials, on bg and on paper', (tester) async {
    final (saba, ancy) = await _couple(tester);
    Widget row(Color ground, Color ring, List<V3AvatarPerson> people) => ColoredBox(
          color: ground,
          child: Padding(
            padding: const EdgeInsets.all(V3Space.sm),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // s44 is the picker's lone face tile, never a stack.
                for (final s in V3AvatarSize.values)
                  if (s != V3AvatarSize.s44)
                    V3AvatarStack(people: people, size: s, ringColor: ring),
              ],
            ),
          ),
        );
    await v3AtomGoldenMatrix(
      tester,
      'v3_avatar_ring_sizes',
      () => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row(V3Colors.bg, V3Colors.bg, [saba, ancy]),
          row(V3Colors.paper, V3Colors.paper, [saba, ancy]),
          row(V3Colors.bg, V3Colors.bg,
              const [V3AvatarPerson(name: 'Saba'), V3AvatarPerson(name: 'Ancy')]),
          row(V3Colors.paper, V3Colors.paper,
              const [V3AvatarPerson(name: 'Saba'), V3AvatarPerson(name: 'Ancy')]),
        ],
      ),
      widths: _w393,
      height: 260,
    );
  });

  testWidgets('Mood, Routines, Next plan and To-do widgets', (tester) async {
    final (saba, ancy) = await _couple(tester);
    final routines = buildRoutinesWidgetData(
      hasRoutines: true,
      left: const [
        V3RoutineToday(routineEventId: 'd', title: 'Dinner', startMinute: 20 * 60, owner: V3TimeOwner.both),
        V3RoutineToday(routineEventId: 'l', title: 'Lights out', startMinute: 22 * 60 + 30, owner: V3TimeOwner.both),
      ],
      doneToday: 0,
      nowMinute: 18 * 60 + 30,
      viewer: saba,
      partner: ancy,
      partnerName: 'Ancy',
    );
    final plan = V3NextPlanWidgetData(
      now: _now,
      nextPlan: V3PlanItem(
        id: 'p',
        title: 'Call with Amma',
        startTime: DateTime(2026, 10, 21, 19),
        people: [saba, ancy],
      ),
    );
    final todo = V3TodoWidgetData(openCount: 2, items: [
      V3TodoItemEntry(id: 'a', title: 'Dishwasher tablets', listId: 'l', listName: 'General', people: [saba, ancy]),
      V3TodoItemEntry(id: 'b', title: 'Gas cylinder', listId: 'l', listName: 'General', people: [ancy]),
    ]);
    await v3AtomGoldenMatrix(
      tester,
      'v3_avatar_ring_home_widgets',
      () => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 168,
                  child: V3MoodWidget(
                    data: V3MoodWidgetData(viewer: saba, partner: ancy, myLevel: 5, partnerLevel: 4),
                    onTap: () {},
                  ),
                ),
              ),
              const SizedBox(width: V3Space.gridGap),
              Expanded(
                child: SizedBox(height: 168, child: V3RoutinesWidget(data: routines, onTap: () {})),
              ),
            ],
          ),
          const SizedBox(height: V3Space.gridGap),
          V3NextPlanWidget(data: plan, onTap: () {}),
          const SizedBox(height: V3Space.gridGap),
          V3TodoWidget(data: todo),
        ],
      ),
      widths: _w393,
      height: 720,
      clock: Clock.fixed(_now),
    );
  });

  testWidgets('Savings contributors and the calendar who pill', (tester) async {
    final (saba, ancy) = await _couple(tester);
    await v3AtomGoldenMatrix(
      tester,
      'v3_avatar_ring_savings_calendar',
      () => const Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V3WhoPutItInSection(
            breakdown: V3WhoPutInBreakdown(
              youPaise: 4200000,
              ancyPaise: 2800000,
              totalPaise: 7000000,
              youSharePct: 60,
              ancySharePct: 40,
            ),
          ),
          SizedBox(height: V3Space.lg),
          V3CalendarWhoPill(),
        ],
      ),
      overrides: [
        v3HomeHeaderProvider.overrideWithValue(
          V3HomeHeaderData(viewer: saba, partner: ancy),
        ),
        v3TimePeopleProvider.overrideWithValue(
          const V3TimePeople(viewerId: 'saba', partnerId: 'ancy', partnerName: 'Ancy'),
        ),
      ],
      widths: _w393,
      height: 360,
      clock: Clock.fixed(_now),
    );
  });
}
