// V3.11g step 0: home's idea of "today" refreshes at midnight and when the
// app returns, and edits are stamped with the real moment.
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

const _home = 'home_v311g';

/// A container on the live clock (no pinned "now"), in UTC wall time so the
/// test does not depend on the machine's zone.
ProviderContainer _live({List<Override> extra = const []}) => ProviderContainer(
      overrides: [
        homeTimeZoneOffsetProvider.overrideWithValue(Duration.zero),
        ...extra,
      ],
    );

String _day(DateTime t) =>
    '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

/// Opens a container at [start], counts rebuilds of a reader of
/// homeClockNowProvider, then lets [run] move time on.
({List<String> days, int builds}) _across(
  DateTime start,
  void Function(FakeAsync async, ProviderContainer c) run,
) {
  late List<String> days;
  late int builds;
  fakeAsync((async) {
    var n = 0;
    final reader = Provider<String>((ref) {
      n++;
      return _day(ref.watch(homeClockNowProvider));
    });
    final c = _live();
    final seen = <String>[];
    c.listen<String>(reader, (_, next) => seen.add(next), fireImmediately: true);
    run(async, c);
    async.flushMicrotasks();
    c.read(reader);
    days = seen;
    builds = n;
    c.dispose();
  }, initialTime: start);
  return (days: days, builds: builds);
}

class _Auth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncValue.data(
        CoveUser(id: 'user_saba', email: 'saba@x', displayName: 'Saba'),
      );
}

class _Home extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

void main() {
  test('open across midnight: today moves on by itself', () {
    final r = _across(DateTime.utc(2026, 12, 5, 23, 59), (async, c) {
      async.elapse(const Duration(minutes: 2));
    });
    expect(r.days, ['2026-12-05', '2026-12-06']);
    expect(r.builds, 2);
  });

  test('across a month end and a year end', () {
    final month = _across(DateTime.utc(2026, 11, 30, 23, 50), (async, c) {
      async.elapse(const Duration(minutes: 20));
    });
    expect(month.days, ['2026-11-30', '2026-12-01']);
    expect(formatIncomeMonthKey(DateTime.utc(2026, 12, 1)), '2026-12');

    final year = _across(DateTime.utc(2026, 12, 31, 23, 59, 30), (async, c) {
      async.elapse(const Duration(hours: 30));
    });
    expect(year.days, ['2026-12-31', '2027-01-01', '2027-01-02']);
  });

  test('nothing rebuilds while the date stays the same', () {
    final r = _across(DateTime.utc(2026, 12, 5, 0, 5), (async, c) {
      for (var i = 0; i < 20; i++) {
        async.elapse(const Duration(hours: 1));
        c.read(homeTodayProvider.notifier).refresh(); // as on every resume
      }
    });
    expect(r.days, ['2026-12-05']);
    expect(r.builds, 1);
  });

  test('back from the background the next day (timer never ran)', () {
    var now = DateTime.utc(2026, 12, 5, 21, 0);
    withClock(Clock(() => now), () {
      final c = _live();
      addTearDown(c.dispose);
      expect(_day(c.read(homeClockNowProvider)), '2026-12-05');
      now = DateTime.utc(2026, 12, 6, 8, 0); // phone slept through midnight
      c.read(homeTodayProvider.notifier).refresh(); // V3Shell on resume
      expect(_day(c.read(homeClockNowProvider)), '2026-12-06');
    });
  });

  test('two phones one day apart agree after both refresh', () {
    var now = DateTime.utc(2026, 12, 5, 22, 0);
    withClock(Clock(() => now), () {
      final a = _live(); // left open since last night
      addTearDown(a.dispose);
      a.read(homeClockNowProvider);
      now = DateTime.utc(2026, 12, 6, 9, 0);
      final b = _live(); // opened this morning
      addTearDown(b.dispose);
      expect(_day(a.read(homeClockNowProvider)), isNot(_day(b.read(homeClockNowProvider))));
      a.read(homeTodayProvider.notifier).refresh();
      b.read(homeTodayProvider.notifier).refresh();
      expect(_day(a.read(homeClockNowProvider)), '2026-12-06');
      expect(_day(b.read(homeClockNowProvider)), '2026-12-06');
    });
  });

  test('the action moment gives the real moment, and a pinned now in tests', () {
    var now = DateTime.utc(2026, 12, 5, 10, 0);
    withClock(Clock(() => now), () {
      final c = _live();
      addTearDown(c.dispose);
      c.read(homeClockNowProvider);
      now = DateTime.utc(2026, 12, 5, 17, 42, 7);
      expect(c.homeNow(), now);
    });
    final pinned = DateTime(2026, 5, 10, 9);
    final p = ProviderContainer(
      overrides: [homeClockNowProvider.overrideWithValue(pinned)],
    );
    addTearDown(p.dispose);
    expect(p.homeNow(), pinned);
    expect(p.exists(homeTodayProvider), isFalse);
  });

  test('a salary edit made after midnight is stamped with the new day', () async {
    var now = DateTime.utc(2026, 12, 5, 23, 58);
    await withClock(Clock(() => now), () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.into(db.localHomes).insert(
            LocalHomesCompanion.insert(
              id: _home,
              name: 'Our Cove',
              currency: const Value('INR'),
              createdAt: DateTime.utc(2026),
              createdBy: 'user_saba',
            ),
          );
      final c = _live(extra: [
        appDatabaseProvider.overrideWithValue(db),
        activeHomeIdProvider.overrideWith(_Home.new),
        authProvider.overrideWith(_Auth.new),
        coveEmitActionProvider.overrideWithValue(
          ({required eventType, required payload, targetHomeId}) async {
            await LocalStateStoreImpl(db).applyEvent(
              homeId: _home,
              eventType: eventType,
              payload: jsonDecode(jsonEncode(payload)) as Map<String, dynamic>,
              timestamp: clock.now().toUtc(),
              authorId: 'user_saba',
            );
          },
        ),
      ]);
      addTearDown(c.dispose);
      final income = c.read(incomeControllerProvider);
      await income.addMonthlyIncome(
        id: 'inc',
        amount: 80000,
        dayOfMonth: 25,
        startsOn: '2026-09-01',
        nowOverride: c.homeNow(),
      );
      expect(_day(c.read(homeClockNowProvider)), '2026-12-05');

      now = DateTime.utc(2026, 12, 6, 0, 3); // past midnight
      await income.editMonthlyIncome(
        id: 'inc',
        name: 'Salary',
        nowOverride: c.homeNow(), // as the sheet's save
      );
      final row = await db.getIncome('inc');
      expect(_day(row!.updatedAt.toUtc()), '2026-12-06');
      expect(_day(c.read(homeClockNowProvider)), '2026-12-06');
    });
  });

  test('guard: one-off reads use the action reader, not the day value', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('home_headline.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].contains('read(homeClockNowProvider)')) {
          offenders.add('${f.path}:${i + 1}');
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
