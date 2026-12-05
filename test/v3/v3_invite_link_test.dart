// V3.10h: the one-time invite link, end to end on two in-memory phones and
// one in-memory relay (the SQL of 20261206000000_v3_invite_links.sql):
// create and open; used twice; expired (fake clock); cancelled; a new link
// ends the old; the token is unguessable and only its hash is stored; the
// link opens the code flow with every step (two words, Saba's approval).
import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/home/home_controller.dart';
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
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final DateTime _now = DateTime.utc(2026, 12, 5, 9);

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

Matcher _linkIs(InviteLinkState s) =>
    isA<InviteLinkException>().having((e) => e.state, 'state', s);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await PairingCrypto.ensureInitialized();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    PartnerProfileNotifier.resetCache();
  });

  late InMemoryPairingRelay relay;
  late _Phone saba;
  late _Phone ancy;
  late _Phone third;

  setUp(() {
    relay = InMemoryPairingRelay();
    saba = _Phone.create(
      const CoveUser(id: 'saba', email: 's@cove.local', displayName: 'Saba'),
      relay,
    );
    ancy = _Phone.create(
      const CoveUser(id: 'ancy', email: 'a@cove.local', displayName: 'Ancy'),
      relay,
    );
    third = _Phone.create(
      const CoveUser(id: 'other', email: 'o@cove.local', displayName: 'Other'),
      relay,
    );
  });

  tearDown(() async {
    await saba.dispose();
    await ancy.dispose();
    await third.dispose();
  });

  test('end to end: Saba makes a link, Ancy opens it, the two words match, '
      'Saba lets her in, and Ancy has the home key', () async {
    await withClock(Clock.fixed(_now), () async {
      final payload = await saba.home.createHome(name: 'Our home');
      final link = await saba.home.createInviteLink(homeId: payload.homeId);
      expect(link.expiresAt, _now.add(const Duration(days: 7)));
      expect(InviteLink.tokenFrom(Uri.parse(link.url)), link.token);

      // Ancy's phone reads who invited, without spending the link.
      final preview = await ancy.home.previewInviteLink(link.token);
      expect(preview.state, InviteLinkState.open);
      expect(preview.inviterName, 'Saba');
      expect(preview.homeName, 'Our home');
      expect(relay.inviteLinks.values.single.status, 'open');

      // "Join Saba": the link is spent and gives a 6-digit code ...
      final code = await ancy.home.redeemInviteLink(link.token);
      expect(code, matches(RegExp(r'^\d{6}$')));
      expect(relay.inviteLinks.values.single.status, 'used');
      expect(relay.codes[code]!.homeId, payload.homeId);
      expect(relay.codes[code]!.inviterId, 'saba');
      expect(
        relay.codes[code]!.expiresAt,
        _now.add(const Duration(minutes: 10)),
      );

      // ... and the code flow runs unchanged.
      final session = await ancy.home.submitPairingJoinRequest(code);
      addTearDown(session.keyPair.dispose);

      // Saba's screen finds the request through his link row.
      final row = await saba.home.watchOwnInviteLink(payload.homeId).first;
      expect(row!.redeemedCode, code);
      final pending = await relay.listPendingRequestsForCode(row.redeemedCode!);
      final request = pending.single;
      final shown = Uint8List.fromList(request.joinerPublicKeyBytes);
      final wordsOnSaba = PairingCrypto.deriveVerificationWords(
        joinerPublicKey: shown,
        code: request.code,
      );
      expect(wordsOnSaba.formatted, session.verificationWords.formatted);

      // No key reaches Ancy before Saba approves.
      expect(ancy.keys.keys, isEmpty);
      await saba.home.approvePairingRequest(
        request: request,
        shownPublicKey: shown,
      );
      await ancy.home.completeApprovedPairingJoin(session);
      expect(ancy.keys.keys[payload.homeId], payload.symmetricKey);
    });
  });

  test('used twice: the second open says it was already used', () async {
    await withClock(Clock.fixed(_now), () async {
      final payload = await saba.home.createHome(name: 'Our home');
      final link = await saba.home.createInviteLink(homeId: payload.homeId);
      await ancy.home.redeemInviteLink(link.token);
      await expectLater(
        ancy.home.previewInviteLink(link.token),
        throwsA(_linkIs(InviteLinkState.used)),
      );
      await expectLater(
        third.home.redeemInviteLink(link.token),
        throwsA(_linkIs(InviteLinkState.used)),
      );
      // Only one code was made.
      expect(relay.codes, hasLength(1));
    });
  });

  test('expired after 7 days (fake clock)', () async {
    late CoveInviteLink link;
    await withClock(Clock.fixed(_now), () async {
      final payload = await saba.home.createHome(name: 'Our home');
      link = await saba.home.createInviteLink(homeId: payload.homeId);
    });
    await withClock(
      Clock.fixed(_now.add(const Duration(days: 7, seconds: -1))),
      () async {
        final p = await ancy.home.previewInviteLink(link.token);
        expect(p.state, InviteLinkState.open);
      },
    );
    await withClock(Clock.fixed(_now.add(const Duration(days: 7))), () async {
      await expectLater(
        ancy.home.previewInviteLink(link.token),
        throwsA(_linkIs(InviteLinkState.expired)),
      );
      await expectLater(
        ancy.home.redeemInviteLink(link.token),
        throwsA(_linkIs(InviteLinkState.expired)),
      );
      expect(relay.codes, isEmpty);
    });
  });

  test('cancelled: Saba ends an unused link', () async {
    await withClock(Clock.fixed(_now), () async {
      final payload = await saba.home.createHome(name: 'Our home');
      final link = await saba.home.createInviteLink(homeId: payload.homeId);
      await saba.home.cancelInviteLink(homeId: payload.homeId);
      expect(saba.home.sessionInviteLinkFor(payload.homeId), isNull);
      await expectLater(
        ancy.home.previewInviteLink(link.token),
        throwsA(_linkIs(InviteLinkState.cancelled)),
      );
      await expectLater(
        ancy.home.redeemInviteLink(link.token),
        throwsA(_linkIs(InviteLinkState.cancelled)),
      );
    });
  });

  test('a new link ends the old one', () async {
    await withClock(Clock.fixed(_now), () async {
      final payload = await saba.home.createHome(name: 'Our home');
      final first = await saba.home.createInviteLink(homeId: payload.homeId);
      final second = await saba.home.createInviteLink(homeId: payload.homeId);
      expect(second.token, isNot(first.token));
      expect(saba.home.sessionInviteLinkFor(payload.homeId)!.token, second.token);
      await expectLater(
        ancy.home.previewInviteLink(first.token),
        throwsA(_linkIs(InviteLinkState.cancelled)),
      );
      expect(
        (await ancy.home.previewInviteLink(second.token)).state,
        InviteLinkState.open,
      );
    });
  });

  test('an unknown token: nothing is told, and it counts as a failed lookup',
      () async {
    await withClock(Clock.fixed(_now), () async {
      final guess = InviteLink.newToken();
      for (var i = 0; i < PairingRelay.maxFailedLookupsPerUserPerHour; i++) {
        await expectLater(
          ancy.home.previewInviteLink(guess),
          throwsA(_linkIs(InviteLinkState.unknown)),
        );
      }
      // The sixth guess in the hour is refused, as for codes.
      await expectLater(
        ancy.home.previewInviteLink(guess),
        throwsA(isA<StateError>()),
      );
    });
  });

  test('Saba cannot redeem his own link', () async {
    await withClock(Clock.fixed(_now), () async {
      final payload = await saba.home.createHome(name: 'Our home');
      final link = await saba.home.createInviteLink(homeId: payload.homeId);
      await expectLater(
        saba.home.redeemInviteLink(link.token),
        throwsA(_linkIs(InviteLinkState.unknown)),
      );
      expect(relay.inviteLinks.values.single.status, 'open');
    });
  });

  test('the code flow is unchanged next to a link: a typed code still joins '
      'and still works once', () async {
    await withClock(Clock.fixed(_now), () async {
      final payload = await saba.home.createHome(name: 'Our home');
      await saba.home.createInviteLink(homeId: payload.homeId);
      final code = await saba.home.createPairingCode(homeId: payload.homeId);
      expect(relay.codes[code]!.expiresAt, _now.add(const Duration(minutes: 10)));
      final session = await ancy.home.submitPairingJoinRequest(code);
      addTearDown(session.keyPair.dispose);
      final request = (await relay.listPendingRequestsForCode(code)).single;
      await saba.home.approvePairingRequest(request: request);
      await ancy.home.completeApprovedPairingJoin(session);
      expect(ancy.keys.keys[payload.homeId], payload.symmetricKey);
      await expectLater(
        third.home.submitPairingJoinRequest(code),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('the token', () {
    test('is 256 random bits, base64url, and never repeats', () {
      final seen = <String>{};
      for (var i = 0; i < 500; i++) {
        final t = InviteLink.newToken();
        expect(InviteLink.tokenShape.hasMatch(t), isTrue, reason: t);
        expect(base64Url.decode('$t=').length, InviteLink.tokenBytes);
        seen.add(t);
      }
      expect(seen, hasLength(500));
      expect(InviteLink.tokenBytes * 8, 256);
    });

    test('the relay stores only its SHA-256, and no write carries it', () async {
      await withClock(Clock.fixed(_now), () async {
        final payload = await saba.home.createHome(name: 'Our home');
        final link = await saba.home.createInviteLink(homeId: payload.homeId);
        await ancy.home.redeemInviteLink(link.token);
        final row = relay.inviteLinks.values.single;
        expect(row.tokenHash, InviteLink.hashToken(link.token));
        expect(row.tokenHash, matches(RegExp(r'^[0-9a-f]{64}$')));
        final everything = relay.writeLog.map((w) => w.toJsonString()).join();
        expect(everything, isNot(contains(link.token)));
        expect(everything, contains(row.tokenHash));
        // Nothing of the home key in any link write.
        final key = base64Encode(payload.symmetricKey);
        expect(everything, isNot(contains(key)));
      });
    });

    test('the hash matches the SQL (hex SHA-256 of the UTF-8 token)', () {
      // sha256("abc")
      expect(
        InviteLink.hashToken('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('the link carries only the token, in the fragment', () {
      const t = 'AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_AbCdE';
      expect(InviteLink.urlFor(t, origin: ''), 'cove://join#$t');
      final web = Uri.parse(
        InviteLink.urlFor(t, origin: 'https://example.test/'),
      );
      expect(web.toString(), 'https://example.test/join#$t');
      expect(web.query, isEmpty);
      expect(web.path, '/join');
      expect(InviteLink.tokenFrom(web), t);
      expect(InviteLink.tokenFrom(Uri.parse('cove://join#$t')), t);
      // Anything else is not an invite.
      expect(InviteLink.tokenFrom(Uri.parse('cove://join#short')), isNull);
      expect(InviteLink.tokenFrom(Uri.parse('cove://other#$t')), isNull);
      expect(
        InviteLink.tokenFrom(Uri.parse('io.supabase.cove://login-callback#$t')),
        isNull,
      );
      expect(InviteLink.tokenFrom(Uri.parse('https://x.test/join?t=$t')), isNull);
      expect(InviteLink.shortFor(t, origin: ''), 'join/AbCd…');
    });
  });
}
