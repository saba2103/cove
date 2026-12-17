// V3.21r: an account's Type, Note and Joint owner on the screens.
//
// Frames: "Add an account" and "Edit account" (From the developer · Money,
// 1133:*; exported in change 53), the bank page 486:34200, Accounts and
// cards 486:33983, prototype `wave9.js` `SHEETS.addAcct`, `wave6.js`
// `SHEETS.editFields`, `wave2.js` `SCREENS.bank` / `.pb*`.
//
// 1. Add and Edit: a bank account asks for TYPE (Add and Edit), NOTE (Edit
//    only) and WHOSE You / partner / Joint; a card asks for none of them;
//    saving writes them; the Note stops at 40; with no partner only You.
// 2. The account's page and the list row (the passbook): filled and empty.
// 3. Joint: both photos and names; half each in a person's view; every
//    number for an account without a Joint owner as before.
// 4. Two phones read the same.
// 5. 200% text at 320 wide, and the screen reader.
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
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
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'account_sheet_harness.dart';

const _home = 'home_1';
const _saba = 'user_saba';
const _ancy = 'user_ancy';

class _Auth extends AuthNotifier {
  final CoveUser _user;
  _Auth(this._user);
  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(_user);
}

class _Home extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _HasPartner extends ActiveHomePartnerNotifier {
  final bool _has;
  _HasPartner(this._has);
  @override
  bool build() => _has;
}

class _Partner extends PartnerProfileNotifier {
  final PartnerProfileState _p;
  _Partner(this._p);
  @override
  PartnerProfileState build() => _p;
}

/// One phone: an in-memory database, its sync engine and providers.
class _Phone {
  final AppDatabase db;
  final List<Override> overrides;
  _Phone(this.db, this.overrides);

  static Future<_Phone> open({
    required String me,
    required String meName,
    required String partner,
    required String partnerName,
    required SodiumCryptoService crypto,
    required Uint8List key,
    bool hasPartner = true,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    await db
        .into(db.localHomes)
        .insert(
          LocalHomesCompanion.insert(
            id: _home,
            name: 'Our Cove',
            currency: const Value('INR'),
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: _saba,
          ),
        );
    final keys = HomeKeyStore();
    await keys.saveKey(_home, key);
    final events = EventStoreImpl(db: db, cryptoService: crypto);
    final store = LocalStateStoreImpl(db);
    final engine = SyncEngineImpl(
      eventStore: events,
      localStateStore: store,
      encryptionService: crypto,
      keyStore: keys,
      getCurrentUserId: () => me,
      getActiveHomeId: () => _home,
    );
    return _Phone(db, [
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keys),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(events),
      localStateStoreProvider.overrideWithValue(store),
      syncEngineProvider.overrideWithValue(engine),
      homeClockNowProvider.overrideWithValue(DateTime(2026, 10, 21, 18, 30)),
      activeHomeIdProvider.overrideWith(_Home.new),
      activeHomeHasPartnerProvider.overrideWith(() => _HasPartner(hasPartner)),
      authProvider.overrideWith(
        () =>
            _Auth(CoveUser(id: me, email: '$me@cove.app', displayName: meName)),
      ),
      partnerProfileProvider.overrideWith(
        () => _Partner(
          hasPartner
              ? PartnerProfileState(userId: partner, displayName: partnerName)
              : const PartnerProfileState(),
        ),
      ),
    ]);
  }
}

/// Carries [from]'s outbox to [to], decrypted with the home key, the way the
/// relay does.
Future<void> _relay(
  _Phone from,
  _Phone to,
  SodiumCryptoService crypto,
  Uint8List key,
) async {
  final rows = await (from.db.select(
    from.db.localOutboxEvents,
  )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();
  final store = LocalStateStoreImpl(to.db);
  for (final row in rows) {
    final seen = await (to.db.select(
      to.db.localAppliedEvents,
    )..where((t) => t.id.equals(row.id))).getSingleOrNull();
    if (seen != null) continue;
    final plain = await crypto.decrypt(
      payload: crypto.deserializeFromTransportString(row.encryptedPayload),
      homeKey: key,
    );
    await store.applyEvent(
      eventId: row.id,
      homeId: row.homeId,
      eventType: row.eventType,
      payload: jsonDecode(plain) as Map<String, dynamic>,
      timestamp: row.createdAt,
      authorId: row.actorId,
    );
  }
}

/// A plain page with buttons that open Add account / Edit account.
class _Opener extends ConsumerWidget {
  final AccountKind kind;
  const _Opener(this.kind);
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => openAddAccount(context, kind: kind),
        child: const Text('OPEN ADD'),
      ),
    ),
  );
}

class _EditOpener extends StatelessWidget {
  final LocalAccount account;
  const _EditOpener(this.account);
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () =>
            V3AccountSheet.showEdit(context: context, account: account),
        child: const Text('OPEN EDIT'),
      ),
    ),
  );
}

Widget _app(List<Override> overrides, Widget home, {double textScale = 1}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: CoveTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: V3ToastHost(autoDismiss: false, child: home),
      ),
    );

/// Taps Save and lets the database write land.
Future<void> _save(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await _tap(tester, find.byKey(V3AccountSheet.saveButtonKey));
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Runs [body] on one live phone and closes it inside the fake clock.
Future<void> _withPhone(
  WidgetTester tester,
  Future<void> Function(_Phone phone) body, {
  bool hasPartner = true,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(const Size(393, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final crypto = SodiumCryptoService();
  final key = crypto.generateHomeKey();
  final phone = (await tester.runAsync(
    () => _Phone.open(
      me: _saba,
      meName: 'Saba',
      partner: _ancy,
      partnerName: 'Ancy',
      crypto: crypto,
      key: key,
      hasPartner: hasPartner,
    ),
  ))!;
  try {
    await withClock(Clock.fixed(DateTime(2026, 10, 21, 18, 30)), () async {
      await body(phone);
    });
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(phone.db.close);
  }
}

Future<List<LocalAccount>> _rows(WidgetTester tester, _Phone phone) async =>
    (await tester.runAsync(() => phone.db.getAccounts(_home)))!;

Future<LocalAccount> _seedBank(
  WidgetTester tester,
  _Phone phone, {
  AccountType? type,
  String? note,
  bool? joint,
}) async {
  final c = ProviderContainer(overrides: phone.overrides);
  addTearDown(c.dispose);
  await tester.runAsync(
    () => c
        .read(accountsControllerProvider)
        .addAccount(
          id: 'bank_4410',
          kind: AccountKind.bank,
          nickname: 'SBI',
          last4: '4410',
          ownerUserId: _saba,
          accountType: type,
          accountNote: note,
          isJoint: joint,
          nowOverride: DateTime.utc(2026, 10, 1, 9),
        ),
  );
  return (await _rows(tester, phone)).single;
}

Future<void> _fill(WidgetTester tester, String nick, String last4) async {
  await tester.enterText(find.byKey(V3AccountSheet.nicknameInputKey), nick);
  await tester.enterText(find.byKey(V3AccountSheet.last4InputKey), last4);
  await tester.pumpAndSettle();
}

Finder _whose(V3AccountWhose w) => find.byKey(V3AccountSheet.whoseChipKey(w));
Finder _type(AccountType t) => find.byKey(V3AccountSheet.typeChipKey(t));
bool _on(WidgetTester tester, Finder chip) =>
    tester.widget<V3Chip>(chip).selected;

V3AccountFixture _withAccounts(
  V3AccountFixture f,
  LocalAccount Function(LocalAccount a) edit,
) => V3AccountFixture(
  scenario: f.scenario,
  base: f.base,
  accounts: f.accounts.map(edit).toList(),
  statementChecks: f.statementChecks,
  expenses: f.expenses,
  subscriptions: f.subscriptions,
  payments: f.payments,
  incomes: f.incomes,
  incomeAmounts: f.incomeAmounts,
  incomeReceipts: f.incomeReceipts,
);

Future<void> _pumpFixture(
  WidgetTester tester,
  V3AccountFixture fixture,
  Widget page, {
  V3View view = V3View.together,
  Size size = const Size(393, 1600),
  double textScale = 1,
}) async {
  await withClock(Clock.fixed(fixture.now), () async {
    await loadV3GoldenAssets(tester);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...fixture.providerOverrides(),
          v3ViewProvider.overrideWith(() => V3ViewController(view)),
        ],
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: CoveTheme.lightTheme,
            home: V3ToastHost(autoDismiss: false, child: page),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

V3Passbook _passbook(WidgetTester tester, String last4) => tester
    .widgetList<V3Passbook>(find.byType(V3Passbook))
    .firstWhere((p) => p.last4 == last4);

String _bankSubtitle(WidgetTester tester) => tester
    .widget<V3InlineMonoText>(find.byKey(V3BankAccountView.subtitleKey))
    .text;

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });
  setUp(() {
    PartnerProfileNotifier.resetCache();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3Sheet.resetTestState();
    V3AutoPaymentOpenGate.resetTestState();
  });

  group('1. Add account and Edit account', () {
    testWidgets('Add an account, untouched: TYPE starts on Savings, no NOTE, '
        'WHOSE You / Ancy / Joint; saves Savings and no Joint', (tester) async {
      await _withPhone(tester, (phone) async {
        await tester.pumpWidget(
          _app(phone.overrides, const _Opener(AccountKind.bank)),
        );
        await tester.tap(find.text('OPEN ADD'));
        await tester.pumpAndSettle();
        expect(find.text('TYPE'), findsOneWidget);
        for (final w in ['Savings', 'Salary', 'Current']) {
          expect(find.text(w), findsOneWidget);
        }
        expect(_on(tester, _type(AccountType.savings)), isTrue);
        expect(find.byKey(V3AccountSheet.noteInputKey), findsNothing);
        expect(find.text('NOTE'), findsNothing);
        expect(_whose(V3AccountWhose.you), findsOneWidget);
        expect(_whose(V3AccountWhose.partner), findsOneWidget);
        expect(_whose(V3AccountWhose.joint), findsOneWidget);
        expect(find.text('Joint'), findsOneWidget);

        await _fill(tester, 'Kotak', '6015');
        await _save(tester);
        final row = (await _rows(tester, phone)).single;
        expect(row.accountType, 'savings');
        expect(row.accountNote, isNull);
        expect(row.isJoint, isNull);
        expect(row.ownerUserId, _saba);
        expect(find.text('Undo'), findsOneWidget);
      });
    });

    testWidgets('Add an account with Salary and Joint: both are saved and '
        'sent; Saba stays the owner for reminders', (tester) async {
      await _withPhone(tester, (phone) async {
        await tester.pumpWidget(
          _app(phone.overrides, const _Opener(AccountKind.bank)),
        );
        await tester.tap(find.text('OPEN ADD'));
        await tester.pumpAndSettle();
        await _fill(tester, 'Kotak', '6015');
        await _tap(tester, _type(AccountType.salary));
        await _tap(tester, _whose(V3AccountWhose.joint));
        expect(_on(tester, _whose(V3AccountWhose.joint)), isTrue);
        expect(_on(tester, _whose(V3AccountWhose.you)), isFalse);
        await _save(tester);
        final row = (await _rows(tester, phone)).single;
        expect(row.accountType, 'salary');
        expect(row.isJoint, isTrue);
        expect(row.ownerUserId, _saba);
      });
    });

    testWidgets('Add a card: no TYPE, no NOTE, no Joint; nothing is stored', (
      tester,
    ) async {
      await _withPhone(tester, (phone) async {
        await tester.pumpWidget(
          _app(phone.overrides, const _Opener(AccountKind.card)),
        );
        await tester.tap(find.text('OPEN ADD'));
        await tester.pumpAndSettle();
        expect(find.text('TYPE'), findsNothing);
        expect(find.byKey(V3AccountSheet.noteInputKey), findsNothing);
        expect(_whose(V3AccountWhose.joint), findsNothing);
        expect(_whose(V3AccountWhose.partner), findsOneWidget);
        await _fill(tester, 'Amazon Pay ICICI', '3390');
        await _save(tester);
        final row = (await _rows(tester, phone)).single;
        expect(row.kind, 'card');
        expect(row.accountType, isNull);
        expect(row.accountNote, isNull);
        expect(row.isJoint, isNull);
      });
    });

    testWidgets('Edit account with no fields: no Type picked, NOTE empty with '
        '"For the home"; set all three, then clear the Note', (tester) async {
      await _withPhone(tester, (phone) async {
        final seeded = await _seedBank(tester, phone);
        await tester.pumpWidget(_app(phone.overrides, _EditOpener(seeded)));
        await tester.tap(find.text('OPEN EDIT'));
        await tester.pumpAndSettle();
        for (final t in AccountType.values) {
          expect(_on(tester, _type(t)), isFalse);
        }
        expect(find.text('NOTE'), findsOneWidget);
        expect(find.text('For the home'), findsOneWidget);
        expect(_on(tester, _whose(V3AccountWhose.you)), isTrue);

        await _tap(tester, _type(AccountType.current));
        await tester.enterText(
          find.byKey(V3AccountSheet.noteInputKey),
          'For the home',
        );
        await _tap(tester, _whose(V3AccountWhose.joint));
        await _save(tester);
        var row = (await _rows(tester, phone)).single;
        expect(row.accountType, 'current');
        expect(row.accountNote, 'For the home');
        expect(row.isJoint, isTrue);
        expect(row.ownerUserId, _saba);

        // Open again: everything reads back; clear the Note, back to You.
        await tester.pumpWidget(_app(phone.overrides, _EditOpener(row)));
        await tester.tap(find.text('OPEN EDIT'));
        await tester.pumpAndSettle();
        expect(_on(tester, _type(AccountType.current)), isTrue);
        expect(_on(tester, _whose(V3AccountWhose.joint)), isTrue);
        await tester.enterText(find.byKey(V3AccountSheet.noteInputKey), '');
        await _tap(tester, _whose(V3AccountWhose.you));
        await _save(tester);
        row = (await _rows(tester, phone)).single;
        expect(row.accountType, 'current');
        expect(row.accountNote, isNull);
        expect(row.isJoint, isFalse);
      });
    });

    testWidgets('Edit account untouched leaves Joint null (not false)', (
      tester,
    ) async {
      await _withPhone(tester, (phone) async {
        final seeded = await _seedBank(tester, phone);
        await tester.pumpWidget(_app(phone.overrides, _EditOpener(seeded)));
        await tester.tap(find.text('OPEN EDIT'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3AccountSheet.nicknameInputKey),
          'SBI Bank',
        );
        await _save(tester);
        expect(find.byKey(V3AccountSheet.sheetKey), findsNothing);
        final row = (await _rows(tester, phone)).single;
        expect(row.nickname, 'SBI Bank');
        expect(row.accountType, isNull);
        expect(row.accountNote, isNull);
        expect(row.isJoint, isNull);
      });
    });

    testWidgets('Edit card: no TYPE, no NOTE, no Joint', (tester) async {
      await _withPhone(tester, (phone) async {
        final c = ProviderContainer(overrides: phone.overrides);
        addTearDown(c.dispose);
        await tester.runAsync(
          () => c
              .read(accountsControllerProvider)
              .addAccount(
                kind: AccountKind.card,
                nickname: 'HDFC Regalia',
                last4: '4821',
                ownerUserId: _saba,
                statementDay: 12,
                nowOverride: DateTime.utc(2026, 10, 1, 9),
              ),
        );
        final card = (await _rows(tester, phone)).single;
        await tester.pumpWidget(_app(phone.overrides, _EditOpener(card)));
        await tester.tap(find.text('OPEN EDIT'));
        await tester.pumpAndSettle();
        expect(find.text('Edit card'), findsOneWidget);
        expect(find.text('TYPE'), findsNothing);
        expect(find.byKey(V3AccountSheet.noteInputKey), findsNothing);
        expect(_whose(V3AccountWhose.joint), findsNothing);
      });
    });

    testWidgets('the Note stops at 40 characters (the nearest limited text '
        'field, a To-do list name)', (tester) async {
      await _withPhone(tester, (phone) async {
        final seeded = await _seedBank(tester, phone);
        await tester.pumpWidget(_app(phone.overrides, _EditOpener(seeded)));
        await tester.tap(find.text('OPEN EDIT'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3AccountSheet.noteInputKey),
          'x' * 60,
        );
        await _save(tester);
        final row = (await _rows(tester, phone)).single;
        expect(kAccountNoteMax, 40);
        expect(row.accountNote, 'x' * 40);
      });
    });

    testWidgets('no partner: WHOSE offers only You (no Ancy, no Joint), and '
        'never the word "Partner"', (tester) async {
      await _withPhone(tester, hasPartner: false, (phone) async {
        await tester.pumpWidget(
          _app(phone.overrides, const _Opener(AccountKind.bank)),
        );
        await tester.tap(find.text('OPEN ADD'));
        await tester.pumpAndSettle();
        expect(_whose(V3AccountWhose.you), findsOneWidget);
        expect(_whose(V3AccountWhose.partner), findsNothing);
        expect(_whose(V3AccountWhose.joint), findsNothing);
        expect(find.textContaining('Partner'), findsNothing);
        await _fill(tester, 'Kotak', '6015');
        await _save(tester);
        final row = (await _rows(tester, phone)).single;
        expect(row.isJoint, isNull);
      });
    });
  });

  group('2. the account page and the list row', () {
    testWidgets('no fields: every passbook and the page read as before', (
      tester,
    ) async {
      final f = V3AccountFixtures.passbooks();
      await _pumpFixture(
        tester,
        f,
        const V3AccountsAndCardsPage(hasBottomNav: false),
      );
      expect(_passbook(tester, '7781').type, 'Salary account');
      expect(_passbook(tester, '6015').type, 'Savings account');
      expect(_passbook(tester, '6015').holders, hasLength(1));

      await _pumpFixture(tester, f, bankSheetHost('acc_bank_4410'));
      expect(_bankSubtitle(tester), 'Yours · Savings');
    });

    testWidgets('filled: the stored Type, JOINT and both photos on the '
        'passbook; "Saba and Ancy" under NAME', (tester) async {
      final f = V3AccountFixtures.passbooksWithFields();
      await _pumpFixture(
        tester,
        f,
        const V3AccountsAndCardsPage(hasBottomNav: false),
      );
      expect(_passbook(tester, '7781').type, 'Savings account');
      expect(_passbook(tester, '2290').type, 'Salary account');
      final kotak = _passbook(tester, '6015');
      expect(kotak.type, 'Joint savings account');
      expect(kotak.holders.map((p) => p.name), [
        f.viewerAvatar.name,
        f.partnerAvatar!.name,
      ]);
      expect(kotak.holderName, '${f.viewerAvatar.name} and Ancy');
      expect(find.text('JOINT SAVINGS ACCOUNT'), findsOneWidget);
    });

    testWidgets('filled: the page line carries Joint, the Type and the Note', (
      tester,
    ) async {
      final f = V3AccountFixtures.passbooksWithFields();
      await _pumpFixture(tester, f, bankSheetHost('acc_bank_6015'));
      expect(
        _bankSubtitle(tester),
        'Joint, both of you · Savings · For the home',
      );
      await _pumpFixture(tester, f, bankSheetHost(V3AccountFixture.bank7781Id));
      // The income line stays (486:34200); the Note joins it.
      expect(
        _bankSubtitle(tester),
        'Yours · salary lands here on the 1st · Salary lands here',
      );
    });

    test('the page line, worked through', () {
      String line({
        String? income,
        String? type,
        bool joint = false,
        String? note,
      }) => V3AccountPageHelpers.bankPageSubtitleWithFields(
        incomeSubtitle: income,
        ownerWord: 'Yours',
        storedType: type,
        joint: joint,
        note: note,
      );
      expect(line(), 'Yours · Savings');
      expect(line(type: 'current'), 'Yours · Current');
      expect(line(type: 'salary', note: '  '), 'Yours · Salary');
      expect(
        line(income: 'Yours · salary lands here on the 1st'),
        'Yours · salary lands here on the 1st',
      );
      expect(
        line(joint: true, note: 'For the home'),
        'Joint, both of you · Savings · For the home',
      );
    });

    test('the passbook type: stored, worked out, joint', () {
      expect(passbookAccountType(salaryGoesIn: false), 'Savings account');
      expect(
        passbookAccountType(salaryGoesIn: true, joint: true),
        'Joint salary account',
      );
      expect(
        passbookAccountType(salaryGoesIn: true, storedType: 'current'),
        'Current account',
      );
    });

    testWidgets('a card page is unchanged by the fields', (tester) async {
      final f = V3AccountFixtures.passbooksWithFields();
      await _pumpFixture(
        tester,
        f,
        cardSheetHost(V3AccountFixture.cardRegaliaId),
      );
      expect(find.textContaining('Joint'), findsNothing);
      expect(find.textContaining('For the home'), findsNothing);
    });
  });

  group('3. Joint: who sees it and what it counts for whom', () {
    V3AccountFixture jointIcici() => _withAccounts(
      V3AccountFixtures.passbooks(),
      (a) => a.id == V3AccountFixture.bank2290Id
          ? a.copyWith(isJoint: const Value<bool?>(true))
          : a,
    );

    V3AccountsOverview overview(V3AccountFixture f) {
      final c = ProviderContainer(overrides: f.providerOverrides());
      addTearDown(c.dispose);
      return withClock(
        Clock.fixed(f.now),
        () => c.read(v3AccountsOverviewProvider),
      );
    }

    test('no joint account: every view counts as before', () {
      final banks = overview(V3AccountFixtures.passbooks()).activeBankEntries;
      final all = V3AccountPageHelpers.keepForAutoDebitsPaise(banks);
      final mine = V3AccountPageHelpers.keepForAutoDebitsPaise(
        banks.where((e) => !e.isPartnerOwned),
      );
      final theirs = V3AccountPageHelpers.keepForAutoDebitsPaise(
        banks.where((e) => e.isPartnerOwned),
      );
      expect(V3AccountPageHelpers.keepForViewPaise(banks), all);
      expect(V3AccountPageHelpers.keepForViewPaise(banks, viewer: true), mine);
      expect(
        V3AccountPageHelpers.keepForViewPaise(banks, viewer: false),
        theirs,
      );
      expect(mine, 11445900);
      expect(theirs, 1651100);
    });

    test('a joint account shows in both views and counts half in each; '
        'the halves add up to Together', () {
      final o = overview(jointIcici());
      final banks = o.activeBankEntries;
      final icici = banks.firstWhere(
        (e) => e.id == V3AccountFixture.bank2290Id,
      );
      expect(icici.isJoint, isTrue);
      expect(
        accountsInView(o, viewer: true).activeBankEntries.map((e) => e.id),
        contains(V3AccountFixture.bank2290Id),
      );
      expect(
        accountsInView(o, viewer: false).activeBankEntries.map((e) => e.id),
        contains(V3AccountFixture.bank2290Id),
      );
      final mine = V3AccountPageHelpers.keepForViewPaise(banks, viewer: true);
      final theirs = V3AccountPageHelpers.keepForViewPaise(
        banks,
        viewer: false,
      );
      expect(mine, 11445900 + 825550);
      expect(theirs, 825550);
      expect(mine + theirs, V3AccountPageHelpers.keepForViewPaise(banks));
      // An odd paisa goes to the viewer.
      expect(V3AccountPageHelpers.jointSharePaise(3, viewer: true), 2);
      expect(V3AccountPageHelpers.jointSharePaise(3, viewer: false), 1);
    });

    testWidgets("the account's own page counts the whole account", (
      tester,
    ) async {
      await _pumpFixture(
        tester,
        jointIcici(),
        bankSheetHost(V3AccountFixture.bank2290Id),
      );
      expect(_bankSubtitle(tester), startsWith('Joint, both of you'));
      expect(find.textContaining('16,511'), findsWidgets);
    });
  });

  group('4. two phones', () {
    test('Saba makes Kotak joint with a note; Ancy changes the note; both '
        'phones read the same line and passbook', () async {
      final crypto = SodiumCryptoService();
      final key = crypto.generateHomeKey();
      final saba = await _Phone.open(
        me: _saba,
        meName: 'Saba',
        partner: _ancy,
        partnerName: 'Ancy',
        crypto: crypto,
        key: key,
      );
      final ancy = await _Phone.open(
        me: _ancy,
        meName: 'Ancy',
        partner: _saba,
        partnerName: 'Saba',
        crypto: crypto,
        key: key,
      );
      final cs = ProviderContainer(overrides: saba.overrides);
      final ca = ProviderContainer(overrides: ancy.overrides);
      addTearDown(() async {
        cs.dispose();
        ca.dispose();
        await saba.db.close();
        await ancy.db.close();
      });
      await cs
          .read(accountsControllerProvider)
          .addAccount(
            id: 'bank_6015',
            kind: AccountKind.bank,
            nickname: 'Kotak',
            last4: '6015',
            ownerUserId: _saba,
            accountType: AccountType.savings,
            isJoint: true,
            nowOverride: DateTime.utc(2026, 12, 1, 9),
          );
      await _relay(saba, ancy, crypto, key);
      await ca
          .read(accountsControllerProvider)
          .editAccount(
            id: 'bank_6015',
            accountNote: 'For the home',
            nowOverride: DateTime.utc(2026, 12, 2, 9),
          );
      await _relay(ancy, saba, crypto, key);
      final s = (await saba.db.getAccountById('bank_6015'))!;
      final a = (await ancy.db.getAccountById('bank_6015'))!;
      String read(LocalAccount r) =>
          '${passbookAccountType(salaryGoesIn: false, storedType: r.accountType, joint: r.isJoint == true)} | '
          '${V3AccountPageHelpers.bankPageSubtitleWithFields(ownerWord: 'Yours', storedType: r.accountType, joint: r.isJoint == true, note: r.accountNote)}';
      expect(
        read(s),
        'Joint savings account | '
        'Joint, both of you · Savings · For the home',
      );
      expect(read(a), read(s));
      // Ancy's edit kept Saba as the owner on both phones.
      expect(a.ownerUserId, _saba);
      expect(s.ownerUserId, _saba);
    });
  });

  group('5. 200% text at 320 wide, and the screen reader', () {
    testWidgets('Edit account at 320 wide and 200%: no overflow; every chip '
        'and the Note reachable', (tester) async {
      await _withPhone(tester, (phone) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        final seeded = await _seedBank(
          tester,
          phone,
          type: AccountType.salary,
          note: 'For the home',
          joint: true,
        );
        await tester.pumpWidget(
          _app(phone.overrides, _EditOpener(seeded), textScale: 2),
        );
        await tester.tap(find.text('OPEN EDIT'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final f in [
          _type(AccountType.current),
          find.byKey(V3AccountSheet.noteInputKey),
          _whose(V3AccountWhose.joint),
        ]) {
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    });

    testWidgets('the accounts page with a joint account at 320 wide, 200%', (
      tester,
    ) async {
      await _pumpFixture(
        tester,
        V3AccountFixtures.passbooksWithFields(),
        const V3AccountsAndCardsPage(hasBottomNav: false),
        size: const Size(320, 2400),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await _pumpFixture(
        tester,
        V3AccountFixtures.passbooksWithFields(),
        bankSheetHost('acc_bank_6015'),
        size: const Size(320, 1600),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('screen reader: the chips say their names and state; the '
        'passbook reads "Joint savings account, Kotak, ending 6015, ... and '
        'Ancy"', (tester) async {
      final handle = tester.ensureSemantics();
      await _withPhone(tester, (phone) async {
        final seeded = await _seedBank(tester, phone, joint: true);
        await tester.pumpWidget(_app(phone.overrides, _EditOpener(seeded)));
        await tester.tap(find.text('OPEN EDIT'));
        await tester.pumpAndSettle();
        expect(
          tester.getSemantics(_whose(V3AccountWhose.joint)),
          isSemantics(
            label: 'Joint',
            isButton: true,
            isSelected: true,
            hasTapAction: true,
          ),
        );
        expect(find.bySemanticsLabel(RegExp('Savings')), findsWidgets);
        expect(find.bySemanticsLabel(RegExp('^Note')), findsWidgets);
      });
      await _pumpFixture(
        tester,
        V3AccountFixtures.passbooksWithFields(),
        const V3AccountsAndCardsPage(hasBottomNav: false),
      );
      expect(
        find.bySemanticsLabel(
          RegExp(r'^Joint savings account, Kotak, ending 6015, .+ and Ancy$'),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });
}
