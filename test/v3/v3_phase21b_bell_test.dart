// V3.21t item 4: the Home bell's dot (V3.21p, PROPOSED 3) across a restart,
// on two phones, when the partner leaves; the time Activity was last opened
// stays on the phone (one shared-preferences key, never in the database, the
// outbox or an event). Reduce Motion is in launch_to_home_cases.dart.
import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/more/profile/v3_activity_seen.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _saba = 'user_saba';
const _ancy = 'user_ancy';
const _home = 'home_bell';

class _Auth extends Notifier<AsyncValue<CoveUser?>> implements AuthNotifier {
  final String id;
  _Auth(this.id);
  @override
  AsyncValue<CoveUser?> build() =>
      AsyncData(CoveUser(id: id, email: '$id@cove.test'));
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

/// One phone: its own database and its own preferences.
class _Phone {
  final String me;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  Map<String, Object> prefs = <String, Object>{};
  ProviderContainer? c;
  _Phone(this.me);

  /// Starts the app on this phone: its preferences are the ones on disk.
  Future<ProviderContainer> start() async {
    await stop();
    SharedPreferences.setMockInitialValues(Map.of(prefs));
    final c = this.c = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      authProvider.overrideWith(() => _Auth(me)),
      activeHomeIdProvider.overrideWith(_Home.new),
    ]);
    c.listen(v3ActivityHasNewProvider, (_, _) {});
    return c;
  }

  /// Quits the app; what it wrote to preferences stays on the phone.
  Future<void> stop() async {
    final old = c;
    if (old == null) return;
    final p = await SharedPreferences.getInstance();
    prefs = {for (final k in p.getKeys()) k: p.get(k)!};
    old.dispose();
    c = null;
  }

  Future<bool> hasNew() async {
    await c!.read(v3ActivitySeenProvider.future);
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return c!.read(v3ActivityHasNewProvider);
  }

  Future<void> openActivity(DateTime at) =>
      withClock(Clock.fixed(at), () => c!.read(v3ActivitySeenProvider.notifier).markOpened());

  /// The relay delivers one Activity row, written by [actor], to this phone.
  Future<void> receive(String id, String actor, DateTime at) => db
      .into(db.localActivityEvents)
      .insert(LocalActivityEventsCompanion.insert(
        id: id,
        homeId: _home,
        actorId: actor,
        eventType: 'expense_logged',
        payloadJson: '{}',
        createdAt: at,
        isPrivate: const Value(false),
      ));

  /// Every text value in every table of this phone's database.
  Future<String> everything() async {
    final tables = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type='table'")
        .get();
    final out = StringBuffer();
    for (final t in tables) {
      final name = t.read<String>('name');
      for (final row in await db.customSelect('SELECT * FROM "$name"').get()) {
        out.writeln(row.data.values.join('|'));
      }
    }
    return out.toString();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  final now = DateTime.now();
  DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));

  late _Phone saba;
  late _Phone ancy;
  setUp(() {
    saba = _Phone(_saba);
    ancy = _Phone(_ancy);
  });
  tearDown(() async {
    await saba.stop();
    await ancy.stop();
    await saba.db.close();
    await ancy.db.close();
  });

  test('restart: a dot stays a dot, a cleared dot stays cleared, a new '
      'partner row after the restart lights it again', () async {
    await saba.start();
    await saba.receive('a1', _ancy, ago(120));
    expect(await saba.hasNew(), isTrue);
    await saba.stop();
    await saba.start(); // restart before opening Activity
    expect(await saba.hasNew(), isTrue, reason: 'not opened yet');
    await saba.openActivity(ago(60));
    expect(await saba.hasNew(), isFalse);
    await saba.stop();
    expect(saba.prefs.keys, [kV3ActivitySeenKey]);
    expect(saba.prefs[kV3ActivitySeenKey], ago(60).millisecondsSinceEpoch);
    await saba.start(); // restart after opening
    expect(await saba.hasNew(), isFalse);
    await saba.receive('a2', _ancy, ago(30));
    expect(await saba.hasNew(), isTrue);
  });

  test('two phones: each phone has its own dot and its own last-opened time',
      () async {
    // Ancy spends; the relay brings the row to both phones.
    await saba.start();
    await saba.receive('x1', _ancy, ago(90));
    await saba.stop();
    await ancy.start();
    await ancy.receive('x1', _ancy, ago(90));
    expect(await ancy.hasNew(), isFalse, reason: 'her own row');
    await ancy.stop();

    // Saba opens Activity: only his phone changes.
    await saba.start();
    expect(await saba.hasNew(), isTrue);
    await saba.openActivity(ago(80));
    expect(await saba.hasNew(), isFalse);
    // Saba spends; the row reaches Ancy's phone.
    await saba.receive('x2', _saba, ago(70));
    expect(await saba.hasNew(), isFalse, reason: 'his own row');
    await saba.stop();

    await ancy.start();
    await ancy.receive('x2', _saba, ago(70));
    expect(await ancy.hasNew(), isTrue);
    expect(ancy.c!.read(v3ActivitySeenProvider).value, isNull,
        reason: "Saba's last-opened time never reached her phone");
    await ancy.openActivity(ago(60));
    expect(await ancy.hasNew(), isFalse);
    await ancy.stop();

    expect(saba.prefs[kV3ActivitySeenKey], ago(80).millisecondsSinceEpoch);
    expect(ancy.prefs[kV3ActivitySeenKey], ago(60).millisecondsSinceEpoch);
  });

  test('a partner that leaves: the dot goes, Activity keeps the rows, and '
      'their old rows do not light it again', () async {
    await saba.start();
    await saba.receive('p1', _ancy, ago(50));
    expect(await saba.hasNew(), isTrue);
    saba.c!.read(activeHomeHasPartnerProvider.notifier).setHasPartner(false);
    expect(await saba.hasNew(), isFalse);
    final rows = await saba.db.select(saba.db.localActivityEvents).get();
    expect(rows.map((r) => r.id), ['p1']);
    // Restart alone: still no dot.
    await saba.stop();
    await saba.start();
    saba.c!.read(activeHomeHasPartnerProvider.notifier).setHasPartner(false);
    expect(await saba.hasNew(), isFalse);
    // A new partner joins later; Saba opens Activity once, then only rows
    // after that count.
    saba.c!.read(activeHomeHasPartnerProvider.notifier).setHasPartner(true);
    await saba.openActivity(ago(40));
    expect(await saba.hasNew(), isFalse);
    await saba.receive('p2', 'user_new', ago(10));
    expect(await saba.hasNew(), isTrue);
  });

  test('the timestamp stays on the phone: in preferences only, never in the '
      'database, the outbox or an event', () async {
    await saba.start();
    await saba.receive('t1', _ancy, ago(20));
    final before = await saba.everything();
    final opened = ago(5);
    await saba.openActivity(opened);
    expect(await saba.hasNew(), isFalse);
    final after = await saba.everything();
    expect(after, before, reason: 'opening Activity wrote nothing to the db');
    expect(await saba.db.select(saba.db.localOutboxEvents).get(), isEmpty);
    final ms = opened.millisecondsSinceEpoch.toString();
    expect(after.contains(ms), isFalse);
    expect(after.contains(opened.toIso8601String()), isFalse);
    await saba.stop();
    expect(saba.prefs, {kV3ActivitySeenKey: opened.millisecondsSinceEpoch});
  });
}
