// V3.11j: Delete everything cancels this phone's open invite link first,
// then wipes. A used, expired or cancelled link is not called again; an
// offline or failing cancel still wipes and the sheet says so; no link, no
// change; the other phone's link is untouched; nothing about the link is
// logged.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/core/storage/app_file_stores.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/home/home_controller.dart';
import 'package:cove/features/profile/delete_data_dialog.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/preferences_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/key_management/invite_link.dart';
import 'package:cove/sync/key_management/pairing_crypto.dart';
import 'package:cove/sync/key_management/pairing_relay.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';


class _Auth extends Notifier<AsyncValue<CoveUser?>> implements AuthNotifier {
  final CoveUser user;
  _Auth(this.user);
  @override
  AsyncValue<CoveUser?> build() => AsyncData(user);
  @override
  Future<void> signInWithGoogle() async {}
  @override
  void signInWithDemoUser([String name = '', String email = '']) {}
  @override
  Future<void> signOut() async {}
}

class _Profile extends UserProfileNotifier {
  final UserProfileState profile;
  _Profile(this.profile);
  @override
  UserProfileState build() => profile;
}

class _Partner extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() => const PartnerProfileState();
  @override
  Future<void> setPartnerFromSync({
    required String name,
    String? avatarUrl,
    String? userId,
  }) async {
    state = PartnerProfileState(displayName: name, hasCustomName: true);
  }
}

class _Currency extends CurrencyNotifier {
  @override
  CurrencyOption build() =>
      const CurrencyOption(code: 'INR', symbol: '₹', name: 'Indian Rupee');
}

class _ActiveHome extends ActiveHomeNotifier {
  @override
  String? build() => null;
  @override
  Future<void> setActiveHome(String homeId) async => state = homeId;
}

class _Keys extends Fake implements HomeKeyStore {
  final Map<String, Uint8List> keys = {};
  @override
  Future<Uint8List?> getKey(String homeId) async => keys[homeId];
  @override
  Future<bool> hasKey(String homeId) async => keys.containsKey(homeId);
  @override
  Future<void> saveKey(String homeId, Uint8List key) async =>
      keys[homeId] = Uint8List.fromList(key);
  @override
  Future<void> removeKey(String homeId) async => keys.remove(homeId);
}

class _Engine extends Fake implements SyncEngineImpl {
  @override
  Future<void> start({String? activeHomeId, List<int>? activeHomeKey}) async {}
  @override
  Future<void> stop() async {}
}

class _Phone {
  final AppDatabase db;
  final _Keys keys;
  final ProviderContainer container;
  _Phone(this.db, this.keys, this.container);

  HomeController get home => container.read(homeControllerProvider);

  static _Phone create(CoveUser user, InMemoryPairingRelay relay) {
    final db = AppDatabase(NativeDatabase.memory());
    final keys = _Keys();
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        homeKeyStoreProvider.overrideWithValue(keys),
        pairingRelayProvider.overrideWithValue(relay),
        syncEngineProvider.overrideWithValue(_Engine()),
        supabaseClientProvider.overrideWithValue(null),
        authProvider.overrideWith(() => _Auth(user)),
        userProfileProvider.overrideWith(
          () => _Profile(
            UserProfileState(displayName: user.displayName!, email: user.email),
          ),
        ),
        partnerProfileProvider.overrideWith(_Partner.new),
        currencyPreferenceProvider.overrideWith(_Currency.new),
        activeHomeIdProvider.overrideWith(_ActiveHome.new),
        coveEmitActionProvider.overrideWithValue(
          ({
            required String eventType,
            required Map<String, dynamic> payload,
            String? targetHomeId,
          }) async {},
        ),
      ],
    );
    return _Phone(db, keys, c);
  }

  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }
}

/// Counts cancel calls; can fail the cancel, or be offline for everything.
class _Relay extends InMemoryPairingRelay {
  int cancels = 0;
  bool failCancel = false;
  bool offline = false;

  @override
  Future<void> cancelInviteLinks({
    required String homeId,
    required String inviterId,
  }) async {
    cancels++;
    if (offline || failCancel) throw const SocketException('offline');
    await super.cancelInviteLinks(homeId: homeId, inviterId: inviterId);
  }

  @override
  Stream<InviteLinkRecord?> watchOwnInviteLink({
    required String homeId,
    required String inviterId,
  }) {
    if (offline) return Stream.error(const SocketException('offline'));
    return super.watchOwnInviteLink(homeId: homeId, inviterId: inviterId);
  }
}

const _sabaUser = CoveUser(
  id: 'saba',
  email: 's@cove.local',
  displayName: 'Saba',
);
const _ancyUser = CoveUser(
  id: 'ancy',
  email: 'a@cove.local',
  displayName: 'Ancy',
);

/// Today's lines, with no link (the "frame" for rule 10: nothing may differ).
const _todayLines = [
  'This wipes what Cove keeps on this phone: your records, the Home photos, '
      'documents and their files, mood entries with their photos and voice notes, '
      'and keys. Then it signs you out.',
  // V3.21g: the profile's "Partner" placeholder is not a name.
  "Your partner's phone, if connected, keeps the home, its history and "
      'the Home photos.',
  'This cannot be undone.',
];

Future<void> _openSheet(
  WidgetTester tester,
  _Phone phone,
  V3DeleteEverythingSheet sheet,
) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: phone.container,
      child: MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () =>
                  V3Sheet.show<void>(context: context, builder: (_) => sheet),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _typeAndDelete(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(V3DeleteEverythingSheet.fieldKey),
    'DELETE',
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(V3DeleteEverythingSheet.deleteKey));
  await tester.pumpAndSettle();
}

List<String> _sheetTexts(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(
      of: find.byKey(V3DeleteEverythingSheet.sheetKey),
      matching: find.byType(Text),
    ),
  ))
    if (t.data != null) t.data!,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await PairingCrypto.ensureInitialized();
  });

  late _Relay relay;
  late _Phone saba;
  late _Phone ancy;
  late String homeId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    PartnerProfileNotifier.resetCache();
    relay = _Relay();
    saba = _Phone.create(_sabaUser, relay);
    ancy = _Phone.create(_ancyUser, relay);
    homeId = (await saba.home.createHome(name: 'Our home')).homeId;
  });

  tearDown(() async {
    await saba.dispose();
    await ancy.dispose();
  });

  String statusOf(String inviter) =>
      relay.inviteLinks.values.lastWhere((l) => l.inviterId == inviter).status;

  group('cancel before the wipe', () {
    test('an open link is cancelled with the invite screen call', () async {
      await saba.home.createInviteLink(homeId: homeId);
      relay.cancels = 0;
      expect(await saba.home.hasOpenInviteLink(homeId), isTrue);
      final r = await cancelOpenInviteLinkBeforeWipe(saba.home, homeId);
      expect(r, InviteLinkBeforeWipe.cancelled);
      expect(relay.cancels, 1);
      expect(statusOf('saba'), 'cancelled');
      expect(saba.home.sessionInviteLinkFor(homeId), isNull);
    });

    test('a used link is not called again', () async {
      final link = await saba.home.createInviteLink(homeId: homeId);
      relay.cancels = 0;
      await ancy.home.redeemInviteLink(link.token);
      expect(statusOf('saba'), 'used');
      final r = await cancelOpenInviteLinkBeforeWipe(saba.home, homeId);
      expect(r, InviteLinkBeforeWipe.none);
      expect(relay.cancels, 0);
    });

    test('an expired link is not called again', () async {
      final made = DateTime.utc(2026, 12, 1, 9);
      await withClock(Clock.fixed(made), () async {
        await saba.home.createInviteLink(homeId: homeId);
        relay.cancels = 0;
      });
      await withClock(Clock.fixed(made.add(InviteLink.lifetime)), () async {
        final r = await cancelOpenInviteLinkBeforeWipe(saba.home, homeId);
        expect(r, InviteLinkBeforeWipe.none);
      });
      expect(relay.cancels, 0);
      expect(statusOf('saba'), 'open');
    });

    test('an already cancelled link is not called again', () async {
      await saba.home.createInviteLink(homeId: homeId);
      relay.cancels = 0;
      await saba.home.cancelInviteLink(homeId: homeId);
      relay.cancels = 0;
      final r = await cancelOpenInviteLinkBeforeWipe(saba.home, homeId);
      expect(r, InviteLinkBeforeWipe.none);
      expect(relay.cancels, 0);
    });

    test('no link: no call, no relay write', () async {
      final writes = relay.writeLog.length;
      final r = await cancelOpenInviteLinkBeforeWipe(saba.home, homeId);
      expect(r, InviteLinkBeforeWipe.none);
      expect(relay.cancels, 0);
      expect(relay.writeLog.length, writes);
    });

    test('a failing cancel says failed and does not throw', () async {
      await saba.home.createInviteLink(homeId: homeId);
      relay.cancels = 0;
      relay.failCancel = true;
      final r = await cancelOpenInviteLinkBeforeWipe(saba.home, homeId);
      expect(r, InviteLinkBeforeWipe.failed);
      expect(statusOf('saba'), 'open');
    });

    test('offline with the link made in this session says failed', () async {
      await saba.home.createInviteLink(homeId: homeId);
      relay.cancels = 0;
      relay.offline = true;
      final r = await cancelOpenInviteLinkBeforeWipe(saba.home, homeId);
      expect(r, InviteLinkBeforeWipe.failed);
    });

    test("the other phone's link is not touched", () async {
      final ancyHome = (await ancy.home.createHome(name: 'Ancy home')).homeId;
      await ancy.home.createInviteLink(homeId: ancyHome);
      await saba.home.createInviteLink(homeId: homeId);
      relay.cancels = 0;
      await cancelOpenInviteLinkBeforeWipe(saba.home, homeId);
      final dir = Directory.systemTemp.createTempSync('v3_11j');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final writes = relay.writeLog.length;
      await wipeThisPhoneData(
        saba.db,
        () async => dir,
        roots: () async => {for (final r in AppFileRoot.values) r: dir},
      );
      expect(relay.writeLog.length, writes, reason: 'the wipe writes nothing');
      expect(statusOf('saba'), 'cancelled');
      expect(statusOf('ancy'), 'open');
      expect(await ancy.home.hasOpenInviteLink(ancyHome), isTrue);
    });
  });

  group('the sheet', () {
    testWidgets('no link: the sheet reads exactly as today', (tester) async {
      await _openSheet(
        tester,
        saba,
        V3DeleteEverythingSheet(
          onDelete: (_) async {},
          hasOpenLink: (_) async => false,
        ),
      );
      final texts = _sheetTexts(tester);
      // V3.14b: the pop-up's caps question and name come first.
      expect(texts.sublist(0, 2), [
        'DELETE EVERYTHING?',
        V3DeleteEverythingSheet.title,
      ]);
      expect(texts.sublist(2, 5), _todayLines);
      expect(texts, isNot(contains(V3DeleteEverythingSheet.openLinkLine)));
    });

    testWidgets('an open link adds one line', (tester) async {
      await _openSheet(
        tester,
        saba,
        V3DeleteEverythingSheet(
          onDelete: (_) async {},
          hasOpenLink: (_) async => true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(V3DeleteEverythingSheet.openLinkLine), findsOneWidget);
    });

    testWidgets('order: the link is cancelled, then the wipe runs, and the '
        'sheet closes', (tester) async {
      final steps = <String>[];
      await _openSheet(
        tester,
        saba,
        V3DeleteEverythingSheet(
          hasOpenLink: (_) async => true,
          cancelLink: (_) async {
            steps.add('cancel');
            return InviteLinkBeforeWipe.cancelled;
          },
          onDelete: (_) async => steps.add('wipe'),
        ),
      );
      await _typeAndDelete(tester);
      expect(steps, ['cancel', 'wipe']);
      expect(find.byKey(V3DeleteEverythingSheet.sheetKey), findsNothing);
    });

    testWidgets('order on the real relay: the link is already cancelled when '
        'the wipe starts', (tester) async {
      await tester.runAsync(() => saba.home.createInviteLink(homeId: homeId));
      saba.container.read(activeHomeIdProvider.notifier).setActiveHome(homeId);
      String? atWipe;
      await _openSheet(
        tester,
        saba,
        V3DeleteEverythingSheet(
          onDelete: (_) async => atWipe = statusOf('saba'),
        ),
      );
      expect(find.text(V3DeleteEverythingSheet.openLinkLine), findsOneWidget);
      await _typeAndDelete(tester);
      expect(atWipe, 'cancelled');
      expect(find.byKey(V3DeleteEverythingSheet.sheetKey), findsNothing);
    });

    testWidgets(
      'a failed cancel still wipes and says the link may still work',
      (tester) async {
        var wiped = 0;
        await _openSheet(
          tester,
          saba,
          V3DeleteEverythingSheet(
            hasOpenLink: (_) async => true,
            cancelLink: (_) async => InviteLinkBeforeWipe.failed,
            onDelete: (_) async => wiped++,
          ),
        );
        await _typeAndDelete(tester);
        expect(wiped, 1);
        expect(
          find.text(V3DeleteEverythingSheet.linkMayWorkLine),
          findsOneWidget,
        );
        await tester.tap(find.byKey(V3DeleteEverythingSheet.doneKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3DeleteEverythingSheet.sheetKey), findsNothing);
      },
    );

    testWidgets('no link: the wipe runs and the sheet closes as today', (
      tester,
    ) async {
      var wiped = 0;
      await _openSheet(
        tester,
        saba,
        V3DeleteEverythingSheet(
          hasOpenLink: (_) async => false,
          cancelLink: (_) async => InviteLinkBeforeWipe.none,
          onDelete: (_) async => wiped++,
        ),
      );
      await _typeAndDelete(tester);
      expect(wiped, 1);
      expect(find.text(V3DeleteEverythingSheet.linkMayWorkLine), findsNothing);
      expect(find.byKey(V3DeleteEverythingSheet.sheetKey), findsNothing);
    });
  });

  test('grep: nothing about the link reaches a log, analytics or a crash '
      'report', () {
    final logCall = RegExp(
      r'\b(debugPrint|print|developer\.log|log|debugPrintStack|reportError|'
      r'recordError|logEvent|captureException)\(|'
      r'\b(Logger|logger|talker|_log|FirebaseCrashlytics|FirebaseAnalytics|'
      r'Sentry|CoveLog)\b\s*[.(]',
    );
    List<String> section(String path, String from, String to) {
      final all = File(path).readAsLinesSync();
      final start = all.indexWhere((l) => l.contains(from));
      expect(start, greaterThanOrEqualTo(0), reason: '$path: $from');
      final end = all.indexWhere((l) => l.contains(to), start + 1);
      return [
        for (final l in all.sublist(start, end < 0 ? all.length : end))
          if (!l.trimLeft().startsWith('//')) l,
      ];
    }

    final parts = {
      'cancel before wipe': section(
        'lib/features/profile/delete_data_dialog.dart',
        'enum InviteLinkBeforeWipe',
        '/// Wipes this phone',
      ),
      'hasOpenInviteLink': section(
        'lib/features/home/home_controller.dart',
        'Future<bool> hasOpenInviteLink(',
        'Stream<InviteLinkRecord?> watchOwnInviteLink',
      ),
      'sheet': section(
        'lib/v3/more/profile/v3_profile_sheets.dart',
        'class V3DeleteEverythingSheet',
        '<end of file>',
      ),
    };
    for (final e in parts.entries) {
      final hits = e.value.where(logCall.hasMatch).toList();
      expect(hits, isEmpty, reason: '${e.key}: ${hits.join('\n')}');
    }
  });
}
