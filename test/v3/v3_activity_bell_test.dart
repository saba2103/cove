// V3.21p: the Home bell's dot (PROPOSED 3). Shown when the partner did
// something in Activity since this phone last opened it; opening Activity
// clears it; the time last opened stays on this phone (shared preferences).
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/features/activity/activity_models.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/more/profile/v3_activity_seen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _me = 'user_saba';
const _partner = 'user_ancy';
const _home = 'home_bell';

class _Auth extends Notifier<AsyncValue<CoveUser?>> implements AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() =>
      const AsyncData(CoveUser(id: _me, email: 'saba@cove.test'));
  @override
  Future<void> signInWithGoogle() async {}
  @override
  void signInWithDemoUser([String name = '', String email = '']) {}
  @override
  Future<void> signOut() async {}
}

class _Home extends Notifier<String?> implements ActiveHomeNotifier {
  @override
  String? build() => _home;
  @override
  void setActiveHome(String homeId) => state = homeId;
}

class _Partner extends ActiveHomePartnerNotifier {
  final bool value;
  _Partner(this.value);
  @override
  bool build() => value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  var n = 0;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  ProviderContainer container({bool partner = true}) {
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        authProvider.overrideWith(_Auth.new),
        activeHomeIdProvider.overrideWith(_Home.new),
        activeHomeHasPartnerProvider.overrideWith(() => _Partner(partner)),
      ],
    );
    addTearDown(c.dispose);
    c.listen(v3ActivityHasNewProvider, (_, _) {});
    return c;
  }

  Future<void> event(String actor, DateTime at) => db
      .into(db.localActivityEvents)
      .insert(
        LocalActivityEventsCompanion.insert(
          id: 'e${n++}',
          homeId: _home,
          actorId: actor,
          eventType: 'expense_logged',
          payloadJson: '{}',
          createdAt: at,
          isPrivate: const Value(false),
        ),
      );

  Future<bool> hasNew(ProviderContainer c) async {
    await c.read(v3ActivitySeenProvider.future);
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return c.read(v3ActivityHasNewProvider);
  }

  final now = DateTime.now();

  test('never opened: no dot with no activity, a dot for partner activity',
      () async {
    final c = container();
    expect(await hasNew(c), isFalse);
    await event(_partner, now.subtract(const Duration(hours: 1)));
    expect(await hasNew(c), isTrue);
  });

  test('your own actions never light the dot', () async {
    await event(_me, now.subtract(const Duration(minutes: 5)));
    await event('local_user', now.subtract(const Duration(minutes: 4)));
    expect(await hasNew(container()), isFalse);
  });

  test('no partner: never a dot', () async {
    await event(_partner, now.subtract(const Duration(minutes: 5)));
    expect(await hasNew(container(partner: false)), isFalse);
  });

  test('partner activity older than 90 days does not count', () async {
    await event(_partner, now.subtract(const Duration(days: 91)));
    expect(await hasNew(container()), isFalse);
  });

  test('a private row of the partner does not count', () async {
    await db.into(db.localActivityEvents).insert(
          LocalActivityEventsCompanion.insert(
            id: 'private',
            homeId: _home,
            actorId: _partner,
            eventType: 'expense_logged',
            payloadJson: '{}',
            createdAt: now,
            isPrivate: const Value(true),
          ),
        );
    expect(await hasNew(container()), isFalse);
  });

  test('opening clears it; only a newer partner event lights it again',
      () async {
    await event(_partner, now.subtract(const Duration(hours: 2)));
    final c = container();
    expect(await hasNew(c), isTrue);
    await c.read(v3ActivitySeenProvider.notifier).markOpened();
    expect(await hasNew(c), isFalse);
    await event(_me, now.add(const Duration(minutes: 1)));
    expect(await hasNew(c), isFalse, reason: 'your own event');
    await event(_partner, now.add(const Duration(minutes: 2)));
    expect(await hasNew(c), isTrue, reason: 'a newer partner event');
  });

  test('it stays cleared across a restart (one local timestamp)', () async {
    await event(_partner, now.subtract(const Duration(hours: 2)));
    final first = container();
    expect(await hasNew(first), isTrue);
    await withClock(Clock.fixed(now), () async {
      await first.read(v3ActivitySeenProvider.notifier).markOpened();
    });
    first.dispose();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {kV3ActivitySeenKey});
    expect(prefs.getInt(kV3ActivitySeenKey), now.millisecondsSinceEpoch);
    // A new container reads the same phone's preferences.
    final second = container();
    expect(await hasNew(second), isFalse);
    expect(
      second.read(v3ActivitySeenProvider).value!.millisecondsSinceEpoch,
      now.millisecondsSinceEpoch,
    );
  });

  testWidgets('opening the Activity page marks it opened (clears the dot)',
      (tester) async {
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        authProvider.overrideWith(_Auth.new),
        activeHomeIdProvider.overrideWith(_Home.new),
        activeHomeHasPartnerProvider.overrideWith(() => _Partner(true)),
        v3ActivityItemsProvider.overrideWith(
          (ref) => Stream.value(const <FormattedActivityItem>[]),
        ),
      ],
    );
    addTearDown(c.dispose);
    await tester.runAsync(() => c.read(v3ActivitySeenProvider.future));
    expect(c.read(v3ActivitySeenProvider).value, isNull);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: V3ActivityPage()),
      ),
    );
    expect(find.byKey(V3ActivityPage.pageKey), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(c.read(v3ActivitySeenProvider).value, isNotNull);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    final prefs = await tester.runAsync(SharedPreferences.getInstance);
    expect(prefs!.getInt(kV3ActivitySeenKey), isNotNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('the timestamp is never in a sync event, a log or analytics', () {
    // Only the seen file and Activity (which marks it) know the key or the
    // notifier; no sync, relay or payload code reads it.
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      if (src.contains('kV3ActivitySeenKey') ||
          src.contains('cove_v3_activity_seen_at') ||
          src.contains('v3ActivitySeenProvider')) {
        hits.add(f.path);
      }
    }
    expect(hits.toSet(), {
      'lib/v3/more/profile/v3_activity_seen.dart',
      'lib/v3/more/profile/v3_activity_page.dart',
    });
    final seen = File('lib/v3/more/profile/v3_activity_seen.dart')
        .readAsStringSync();
    for (final banned in [
      'debugPrint',
      'print(',
      'log(',
      'Analytics',
      'Crashlytics',
      'Sentry',
      'enqueue',
      'SyncEngine',
      'supabase',
      'payload',
    ]) {
      expect(seen.contains(banned), isFalse, reason: banned);
    }
    // No sync or backup code names the key.
    for (final dir in ['lib/sync', 'lib/features/backup', 'supabase']) {
      final d = Directory(dir);
      if (!d.existsSync()) continue;
      for (final f in d.listSync(recursive: true)) {
        if (f is! File) continue;
        expect(
          f.readAsStringSync().contains('activity_seen'),
          isFalse,
          reason: f.path,
        );
      }
    }
  });
}
