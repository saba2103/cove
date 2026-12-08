// V3.15a: what one phone saves, the other phone reads the same way.
import 'dart:convert';

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/savings/saving_data.dart';
import 'package:cove/v3/savings/saving_models.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _saba = 'uid-saba';
const _ancy = 'uid-ancy';
const _home = 'home_1';

class _Auth extends AuthNotifier {
  final CoveUser _user;
  _Auth(this._user);
  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(_user);
}

class _ActiveHome extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _Partner extends PartnerProfileNotifier {
  final String? id;
  _Partner(this.id);
  @override
  PartnerProfileState build() => PartnerProfileState(userId: id);
}

class _Phone {
  final ProviderContainer container;
  final SodiumCryptoService crypto;
  final Uint8List homeKey;
  _Phone(this.container, this.crypto, this.homeKey);

  CommitmentsController get ctrl => container.read(commitmentsControllerProvider);
}

Future<_Phone> _phone(
  AppDatabase db, {
  required String userId,
  String? partnerId,
}) async {
  final keyStore = HomeKeyStore();
  final crypto = SodiumCryptoService();
  final key = crypto.generateHomeKey();
  await keyStore.saveKey(_home, key);
  final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
  final stateStore = LocalStateStoreImpl(db);
  final engine = SyncEngineImpl(
    eventStore: eventStore,
    localStateStore: stateStore,
    encryptionService: crypto,
    keyStore: keyStore,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => _home,
  );
  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(eventStore),
      localStateStoreProvider.overrideWithValue(stateStore),
      syncEngineProvider.overrideWithValue(engine),
      activeHomeIdProvider.overrideWith(_ActiveHome.new),
      authProvider.overrideWith(
        () => _Auth(CoveUser(id: userId, email: '$userId@cove.app')),
      ),
      partnerProfileProvider.overrideWith(() => _Partner(partnerId)),
    ],
  );
  return _Phone(container, crypto, key);
}

/// What [viewerId]'s phone says about [sub].
CommitmentWhoPays _reads(LocalSubscription sub, String viewerId) =>
    resolveWhoPaysForViewer(
      whoPays: sub.whoPays,
      paidBy: sub.paidBy,
      createdBy: sub.createdBy,
      viewerId: viewerId,
      homeCreatorId: _saba,
    );

CommitmentWhoPays _role(String viewerId) =>
    viewerId == _saba ? CommitmentWhoPays.you : CommitmentWhoPays.ancy;

void main() {
  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    db = AppDatabase(NativeDatabase.memory());
    await db.into(db.localHomes).insertOnConflictUpdate(
          LocalHomesCompanion.insert(
            id: _home,
            name: 'Our Cove',
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: _saba,
          ),
        );
  });

  tearDown(() async => db.close());

  Future<Map<String, dynamic>> lastPayload(_Phone p) async {
    final rows = await db.select(db.localOutboxEvents).get();
    final enc = p.crypto.deserializeFromTransportString(
      rows.last.encryptedPayload,
    );
    final plain = await p.crypto.decrypt(payload: enc, homeKey: p.homeKey);
    return jsonDecode(plain) as Map<String, dynamic>;
  }

  group('V3.15a round trip', () {
    test("Ancy saves a bill as You: Saba's phone reads it as Ancy's", () async {
      final ancy = await _phone(db, userId: _ancy, partnerId: _saba);
      final res = await ancy.ctrl.addBill(
        name: 'Gym',
        amount: 2000,
        dueDay: 5,
        whoPays: CommitmentWhoPays.you,
      );
      final sub = (await db.getSubscriptionById(res.subscriptionId))!;
      expect(sub.paidBy, _ancy);
      expect(sub.whoPays, 'ancy', reason: 'the word is derived from the id');
      final payload = await lastPayload(ancy);
      expect(payload['paid_by'], _ancy);
      expect(payload['who_pays'], 'ancy');
      expect(_reads(sub, _saba), CommitmentWhoPays.ancy);
      expect(_reads(sub, _ancy), CommitmentWhoPays.you);
      // The household reading agrees with the viewer reading on both phones.
      for (final v in [_saba, _ancy]) {
        expect(
          whoPaysForViewerRole(
            resolveEffectiveWhoPays(sub, homeCreatorId: _saba),
            _role(v),
          ),
          _reads(sub, v),
        );
      }
      ancy.container.dispose();
    });

    test("Saba saves a bill as Ancy: Ancy's phone reads it as You", () async {
      final saba = await _phone(db, userId: _saba, partnerId: _ancy);
      final res = await saba.ctrl.addBill(
        name: 'Salon',
        amount: 900,
        dueDay: 9,
        whoPays: CommitmentWhoPays.ancy,
      );
      final sub = (await db.getSubscriptionById(res.subscriptionId))!;
      expect(sub.paidBy, _ancy);
      expect(sub.whoPays, 'ancy');
      expect((await lastPayload(saba))['paid_by'], _ancy);
      expect(_reads(sub, _ancy), CommitmentWhoPays.you);
      expect(_reads(sub, _saba), CommitmentWhoPays.ancy);
      saba.container.dispose();
    });

    test('Ancy picks the other person with no partner id: the home creator',
        () async {
      final ancy = await _phone(db, userId: _ancy);
      final res = await ancy.ctrl.addBill(
        name: 'Rent',
        amount: 30000,
        dueDay: 1,
        whoPays: CommitmentWhoPays.ancy,
      );
      final sub = (await db.getSubscriptionById(res.subscriptionId))!;
      expect(sub.paidBy, _saba);
      expect(sub.whoPays, 'you');
      expect(_reads(sub, _saba), CommitmentWhoPays.you);
      expect(_reads(sub, _ancy), CommitmentWhoPays.ancy);
      ancy.container.dispose();
    });

    test("a split typed on Ancy's phone is stored as the household's",
        () async {
      final ancy = await _phone(db, userId: _ancy, partnerId: _saba);
      final res = await ancy.ctrl.addBill(
        name: 'Wi-Fi',
        amount: 1500,
        dueDay: 5,
        whoPays: CommitmentWhoPays.both,
        customSplit: const CommitmentCustomSplit(
          youAmount: 900,
          ancyAmount: 600,
        ),
      );
      final sub = (await db.getSubscriptionById(res.subscriptionId))!;
      expect(sub.paidBy, 'split');
      expect(sub.whoPays, 'both');
      final stored = CommitmentCustomSplit.tryDecode(sub.splitJson)!;
      expect(stored.youAmount, 600, reason: "you = the home creator's");
      expect(stored.ancyAmount, 900);
      expect(
        customSplitForViewerRole(stored, CommitmentWhoPays.ancy),
        const CommitmentCustomSplit(youAmount: 900, ancyAmount: 600),
      );
      ancy.container.dispose();
    });

    test("Ancy edits Saba's bill without changing who: it stays Saba's",
        () async {
      final saba = await _phone(db, userId: _saba, partnerId: _ancy);
      final res = await saba.ctrl.addBill(
        name: 'Car wash',
        amount: 900,
        dueDay: 12,
        whoPays: CommitmentWhoPays.you,
      );
      saba.container.dispose();
      final ancy = await _phone(db, userId: _ancy, partnerId: _saba);
      // Her form shows Saba as the other person, so it sends `ancy`.
      await ancy.ctrl.editCommitment(
        id: res.subscriptionId,
        amount: 1000,
        whoPays: CommitmentWhoPays.ancy,
      );
      final sub = (await db.getSubscriptionById(res.subscriptionId))!;
      expect(sub.paidBy, _saba);
      expect(sub.whoPays, 'you');
      expect((await lastPayload(ancy))['paid_by'], _saba);
      ancy.container.dispose();
    });

    test('an edit that does not touch who fixes a wrong stored word', () async {
      // Saved before V3.15a by Ancy as "You": the word says you, the id Ancy.
      await db.into(db.localSubscriptions).insert(
            LocalSubscriptionsCompanion.insert(
              id: 'old',
              homeId: _home,
              name: 'Old gym',
              amount: 2000,
              nextBillingDate: DateTime(2026, 12, 5),
              createdBy: const Value(_ancy),
              createdAt: DateTime.utc(2026, 1, 1),
              paidBy: const Value(_ancy),
              kind: const Value('bill'),
              dueDay: const Value(5),
              whoPays: const Value('you'),
            ),
          );
      final saba = await _phone(db, userId: _saba, partnerId: _ancy);
      await saba.ctrl.editCommitment(id: 'old', amount: 2100);
      final sub = (await db.getSubscriptionById('old'))!;
      expect(sub.paidBy, _ancy);
      expect(sub.whoPays, 'ancy');
      saba.container.dispose();
    });

    test('a loan Ancy saves as You sits in her group on each phone', () async {
      final ancy = await _phone(db, userId: _ancy, partnerId: _saba);
      final res = await ancy.ctrl.addLoan(
        name: 'Phone EMI',
        loanType: CommitmentLoanType.bank,
        lender: 'HDFC Bank',
        amount: 3000,
        dueDay: 5,
        totalInstallments: 12,
        whoPays: CommitmentWhoPays.you,
      );
      final sub = (await db.getSubscriptionById(res.subscriptionId))!;
      ancy.container.dispose();
      for (final (viewer, label, partner) in [
        (_saba, 'Ancy', 'Ancy'),
        (_ancy, 'You', 'Saba'),
      ]) {
        final groups = computeLoansOverview(
          subscriptions: [sub],
          now: DateTime(2026, 12, 8),
          viewerLabel: 'You',
          partnerLabel: partner,
          viewerRole: _role(viewer),
          homeCreatorId: _saba,
        ).byWhoGroups;
        expect(groups.single.label, label, reason: viewer);
        expect(groups.single.isViewer, label == 'You', reason: viewer);
      }
    });

    test('the missed stack and the reminder go to the payer only', () async {
      final ancy = await _phone(db, userId: _ancy, partnerId: _saba);
      final res = await ancy.ctrl.addBill(
        name: 'Maid',
        amount: 5000,
        dueDay: 2,
        whoPays: CommitmentWhoPays.you,
        nextBillingDate: DateTime(2026, 12, 2),
      );
      final sub = (await db.getSubscriptionById(res.subscriptionId))!;
      ancy.container.dispose();
      for (final (viewer, pays) in [(_saba, false), (_ancy, true)]) {
        final missed = evaluateCommitmentsDueAndMissed(
          subscriptions: [sub],
          now: DateTime(2026, 12, 8, 10),
          viewerRole: _role(viewer),
          onlyMissedWhenPayableByViewer: true,
          homeCreatorId: _saba,
        ).missedItems;
        expect(missed.isNotEmpty, pays, reason: 'missed on $viewer');
        final reminders = evaluateCommitmentRemindersForViewer(
          subscriptions: [sub.copyWith(nextBillingDate: DateTime(2027, 1, 2))],
          now: DateTime(2026, 12, 30, 10),
          viewerRole: _role(viewer),
          homeCreatorId: _saba,
        );
        expect(reminders.isNotEmpty, pays, reason: 'reminder on $viewer');
      }
    });

    test("a SIP Ancy puts in herself stores her id and reads hers", () async {
      final ancy = await _phone(db, userId: _ancy, partnerId: _saba);
      final repo = ancy.container.read(savingsRepositoryProvider);
      // Her form says "You"; the form hands the household word to the repo.
      final res = await repo.addSip(
        kindKey: 'mutual_funds',
        amount: 5000,
        dueDay: 5,
        startsOn: '2026-12-05',
        whoPutsIn: savingPutInByForViewerRole(
          SavingPutInBy.you,
          CommitmentWhoPays.ancy,
        ),
      );
      final sub = (await db.getSubscriptionById(res.id))!;
      expect(sub.paidBy, _ancy);
      expect(sub.whoPays, 'ancy');
      expect(_reads(sub, _ancy), CommitmentWhoPays.you);
      expect(_reads(sub, _saba), CommitmentWhoPays.ancy);
      ancy.container.dispose();
    });
  });

  test('realistic fixtures: rows with no real id and no way to tell', () {
    var unknown = 0;
    var total = 0;
    for (final f in V3CommitmentFixtures.allFixtures()) {
      for (final s in f.subscriptions) {
        total++;
        final pb = s.paidBy?.trim().toLowerCase() ?? '';
        final both = s.whoPays == 'both' || pb == 'split' || pb == '50/50';
        if (!both &&
            !isRealCommitmentUserId(s.paidBy) &&
            !isRealCommitmentUserId(s.createdBy)) {
          unknown++;
        }
      }
    }
    // ignore: avoid_print
    print('V3.15a fixtures: $unknown of $total rows have no way to tell');
    expect(unknown, 0);
  });
}
