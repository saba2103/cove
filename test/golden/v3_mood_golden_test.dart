import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart'
    show activeHomeHabitsProvider, activeHomeAllHabitCheckinsProvider;
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

class _FixedAuth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData<CoveUser?>(
    CoveUser(id: V3MoreFixture.youId, email: 'you@example.com'),
  );
}

class _FixedHomeId extends ActiveHomeNotifier {
  @override
  String? build() => V3MoreFixture.homeId;
}

const String _today = '2026-10-21';

/// The frame's state (486:33228): today is Good, Grateful, shared with
/// Ancy; Ancy shared Calm and Grateful; nothing written yet.
List<LocalMoodEntry> moodFrameEntries() => [
  for (final e in V3MoreFixture.today().moodEntries)
    if (e.date == _today && e.memberId == V3MoreFixture.youId)
      e.copyWith(
        level: 4,
        fine: 70,
        feelingsJson: jsonEncode(['Grateful']),
        line: const Value(null),
        isShared: true,
      )
    else if (e.date == _today)
      e.copyWith(feelingsJson: jsonEncode(['Calm', 'Grateful']))
    else
      e,
];

List<Override> moodGoldenOverrides(
  List<LocalMoodEntry> entries, {
  List<LocalGoodThing> goods = const [],
  List<LocalMoodAttachment> attachments = const [],
}) => [
  authProvider.overrideWith(_FixedAuth.new),
  activeHomeIdProvider.overrideWith(_FixedHomeId.new),
  homeClockNowProvider.overrideWithValue(V3MoreFixture.now),
  v3MoreShowUnshippedProvider.overrideWithValue(true),
  v3HomeHeaderProvider.overrideWithValue(
    const V3HomeHeaderData(
      viewer: V3AvatarPerson(name: 'Saba'),
      partner: V3AvatarPerson(name: 'Ancy'),
      currentUserId: V3MoreFixture.youId,
      partnerUserId: V3MoreFixture.ancyId,
    ),
  ),
  v3MoodEntriesProvider.overrideWithValue(
    AsyncData<List<LocalMoodEntry>>(entries),
  ),
  v3MoodGoodThingsProvider.overrideWith(
    (ref, id) => Stream.value([
      for (final g in goods)
        if (g.entryId == id) g,
    ]),
  ),
  v3MoodAttachmentsProvider.overrideWith(
    (ref, id) => Stream.value([
      for (final a in attachments)
        if (a.entryId == id) a,
    ]),
  ),
  // V3.19f: Mood opens on the week's insights.
  v3MoodInsightGoodThingsProvider.overrideWith(
    (ref, ids) => Stream.value([
      for (final g in goods)
        if (ids.split('|').contains(g.entryId)) g,
    ]),
  ),
  activeHomeHabitsProvider.overrideWith(
    (ref) => Stream.value(const <LocalHabit>[]),
  ),
  activeHomeAllHabitCheckinsProvider.overrideWith(
    (ref) => Stream.value(const <LocalHabitCheckin>[]),
  ),
];

/// Mood (`V3.8e`): the frame, a private entry and day one, at 393 and 320,
/// 1x and 2x text.
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const widths = [Size(393, 852), Size(320, 700)];
  final cases = <String, (Widget, List<Override>)>{
    // 486:33228
    'v3_mood': (const V3MoodPage(), moodGoldenOverrides(moodFrameEntries())),
    // Today written and private, Ancy not shared today.
    'v3_mood_private': (
      const V3MoodPage(),
      moodGoldenOverrides(
        [
          for (final e in V3MoreFixture.today().moodEntries)
            if (e.date == _today)
              e.copyWith(isShared: false)
            else
              e,
        ],
        goods: V3MoreFixture.today().goodThings,
      ),
    ),
    // 486:36124
    'v3_mood_day_one': (const V3MoodPage(), moodGoldenOverrides(const [])),
  };
  for (final e in cases.entries) {
    testWidgets(e.key, (tester) async {
      final (page, overrides) = e.value;
      await v3ScreenGoldenMatrix(
        tester,
        e.key,
        page,
        widths: widths,
        overrides: overrides,
        clock: Clock.fixed(V3MoreFixture.now),
      );
    });
  }

  test('fixture ids line up with the page', () {
    expect(
      moodFrameEntries().where((e) => e.id == moodEntryId(V3MoreFixture.youId, _today)),
      hasLength(1),
    );
  });
}
