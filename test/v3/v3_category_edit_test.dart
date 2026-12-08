// V3.10g (findings 12 and 14): remove and rename a category, on real
// databases and the real sync engine, across two phones.
//
// Every record keeps its category as text and already syncs through its own
// event (`expense_updated`, `subscription_updated`, `budget_month_updated`),
// so a remove, a move and a rename rewrite those records and the other phone
// ends up with the same names on the same records.
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/commitments/commitment_backfill.dart';
import 'package:cove/v3/commitments/commitment_data.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _home = 'home_cats';
const CoveUser _saba = CoveUser(
  id: 'user_saba',
  email: 'saba@cove.app',
  displayName: 'Saba',
);
const CoveUser _ancy = CoveUser(
  id: 'user_ancy',
  email: 'ancy@cove.app',
  displayName: 'Ancy',
);

class _ActiveHome extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _Auth extends AuthNotifier {
  final CoveUser user;
  _Auth(this.user);
  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(user);
}

class _Keys extends HomeKeyStore {
  final Map<String, Uint8List> _k = {};
  @override
  Future<void> saveKey(String homeId, Uint8List key) async => _k[homeId] = key;
  @override
  Future<Uint8List?> getKey(String homeId) async => _k[homeId];
  @override
  Future<List<String>> getAllHomeIds() async => _k.keys.toList();
}

final DateTime _now = DateTime(2026, 12, 5, 10);
final DateTime _seeded = DateTime.utc(2026, 12, 1, 9);

LocalExpense _spend(String id, String? cat, {double split = 0.5}) =>
    LocalExpense(
      id: id,
      homeId: _home,
      title: 'Spend $id',
      amount: 450,
      currency: 'INR',
      paidBy: _ancy.id,
      splitRatio: split,
      expenseDate: DateTime.utc(2026, 12, 3, 8),
      category: cat,
      isTransfer: false,
      createdAt: _seeded,
    );

LocalSubscription _sub(String id, String cat, {String kind = 'subscription'}) =>
    LocalSubscription(
      id: id,
      homeId: _home,
      name: 'Bill $id',
      amount: 199,
      currency: 'INR',
      billingCycle: 'monthly',
      nextBillingDate: DateTime.utc(2026, 12, 20),
      category: cat,
      isActive: true,
      isPrivate: false,
      createdBy: _saba.id,
      createdAt: _seeded,
      kind: kind,
    );

/// What both phones hold before anything changes.
Future<void> _seed(AppDatabase db, {required bool withPrivate}) async {
  await db
      .into(db.localHomes)
      .insert(
        LocalHomesCompanion.insert(
          id: _home,
          name: 'Our Cove',
          currency: const Value('INR'),
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: _saba.id,
        ),
      );
  for (final e in [
    _spend('b1', 'Books • Novel'),
    _spend('b2', 'Books', split: 0.0),
    _spend('g1', 'Groceries'),
    _spend('e1', 'Entertainment'),
    _spend('s1', 'Shopping'),
    if (withPrivate) _spend('bp', 'Books', split: -1.0),
  ]) {
    await db.into(db.localExpenses).insert(e);
  }
  for (final s in [
    _sub('kindle', 'Books'),
    _sub('prime', 'Shopping'),
    _sub('loan', 'Books', kind: 'loan'),
  ]) {
    await db.into(db.localSubscriptions).insert(s);
  }
  for (final (month, cats) in [
    ('2026-12', {'Books': 2000.0, 'Groceries': 8000.0}),
    ('2026-11', {'Books': 1500.0}),
  ]) {
    await db
        .into(db.localBudgetMonths)
        .insert(
          LocalBudgetMonth(
            homeId: _home,
            month: month,
            total: 50000,
            categoryJson: encodeBudgetCategoryMap(cats),
            updatedAt: _seeded,
            updatedBy: _saba.id,
          ),
        );
  }
}

class _Phone {
  final AppDatabase db;
  final ProviderContainer c;
  int _relayed = 0;
  _Phone(this.db, this.c);

  Future<List<LocalOutboxEvent>> outbox() => (db.select(
    db.localOutboxEvents,
  )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();

  /// Sends every new outbox row to [peer] through an in-memory relay.
  Future<List<String>> relayTo(_Phone peer) async {
    final rows = await outbox();
    final types = <String>[];
    while (_relayed < rows.length) {
      final row = rows[_relayed++];
      types.add(row.eventType);
      await peer.c.read(syncEngineProvider).handleInboundEvent({
        'id': row.id,
        'home_id': row.homeId,
        'actor_id': row.actorId,
        'event_type': row.eventType,
        'encrypted_payload': row.encryptedPayload,
        'created_at': row.createdAt.toUtc().toIso8601String(),
      }, isLiveEvent: true);
    }
    return types;
  }

  V3CategoryEditor get editor => c.read(v3CategoryEditorProvider);

  Future<Map<String, String?>> spends({bool shared = true}) async => {
    for (final e in await db.select(db.localExpenses).get())
      if (!shared || e.splitRatio >= 0) e.id: e.category,
  };

  Future<Map<String, String?>> bills() async => {
    for (final s in await db.select(db.localSubscriptions).get())
      s.id: s.category,
  };

  Future<Map<String, Map<String, double>>> budgets() async => {
    for (final r in await db.getBudgetMonths(_home))
      r.month: decodeBudgetCategoryMap(r.categoryJson),
  };

  /// The shared records, for "both phones identical".
  Future<String> shared() async => jsonEncode({
    'spends': await spends(),
    'bills': await bills(),
    'budgets': await budgets(),
  });

  /// Untouched fields on every spend: date, amount, who paid, split.
  Future<Map<String, String>> spendFacts() async => {
    for (final e in await db.select(db.localExpenses).get())
      e.id:
          '${e.expenseDate.toUtc()}|${e.amount}|${e.paidBy}|'
          '${e.splitRatio}|${e.title}',
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3CategorySettingsNotifier.resetTestState();
  });

  Future<(_Phone, _Phone)> phones() async {
    final crypto = SodiumCryptoService();
    final key = crypto.generateHomeKey();
    Future<_Phone> phone(CoveUser user, {required bool withPrivate}) async {
      final db = AppDatabase(NativeDatabase.memory());
      final keys = _Keys();
      await keys.saveKey(_home, key);
      await _seed(db, withPrivate: withPrivate);
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          homeKeyStoreProvider.overrideWithValue(keys),
          sodiumCryptoServiceProvider.overrideWithValue(crypto),
          activeHomeIdProvider.overrideWith(_ActiveHome.new),
          authProvider.overrideWith(() => _Auth(user)),
          homeClockNowProvider.overrideWithValue(_now),
        ],
      );
      addTearDown(() async {
        c.dispose();
        await db.close();
      });
      return _Phone(db, c);
    }

    return (
      await phone(_saba, withPrivate: true),
      await phone(_ancy, withPrivate: false),
    );
  }

  group('names', () {
    test('a clash ignores case and spaces; an empty name is refused', () {
      const existing = ['Groceries', 'Books', 'Pet food'];
      expect(
        checkV3CategoryName('  ', existing: existing),
        V3CategoryNameProblem.empty,
      );
      expect(
        checkV3CategoryName('books', existing: existing),
        V3CategoryNameProblem.taken,
      );
      expect(
        checkV3CategoryName('PET FOOD', existing: existing),
        V3CategoryNameProblem.taken,
      );
      expect(
        checkV3CategoryName('Petfood', existing: existing),
        V3CategoryNameProblem.taken,
      );
      expect(
        checkV3CategoryName(' Pet  Food ', existing: existing),
        V3CategoryNameProblem.taken,
      );
      // One of the eight while it is listed, in any case; free again once
      // deleted on this phone (V3.14g).
      expect(
        checkV3CategoryName('eating out', existing: const ['Eating out']),
        V3CategoryNameProblem.taken,
      );
      expect(checkV3CategoryName('eating out', existing: const []), isNull);
      // Its own name in another case is a rename, not a clash.
      expect(
        checkV3CategoryName('BOOKS', existing: existing, renaming: 'Books'),
        isNull,
      );
      expect(checkV3CategoryName('Novels', existing: existing), isNull);
      expect(cleanV3CategoryName('  Kids   stuff '), 'Kids stuff');
    });
  });

  group('remove', () {
    test('no records: removed at once with its budget rows; Undo puts the '
        'budget back', () async {
      await withClock(Clock.fixed(_now), () async {
        final (a, _) = await phones();
        // "Entertainment" has a spend; use a custom one with only a budget.
        await a.db
            .into(a.db.localBudgetMonths)
            .insertOnConflictUpdate(
              LocalBudgetMonth(
                homeId: _home,
                month: '2026-10',
                total: 40000,
                categoryJson: encodeBudgetCategoryMap({'Plants': 900}),
                updatedAt: _seeded,
                updatedBy: _saba.id,
              ),
            );
        await a.c
            .read(v3CategorySettingsProvider.notifier)
            .addCustom('Plants', null);
        final usage = await a.editor.usage('Plants');
        expect(usage.hasRecords, isFalse);
        expect(usage.budgetMonths, 1);

        final undo = await a.editor.remove('Plants');
        expect((await a.budgets())['2026-10'], isEmpty);
        expect(a.c.read(v3CategorySettingsProvider).custom, isEmpty);
        // The total stays.
        expect((await a.db.getBudgetMonth(_home, '2026-10'))!.total, 40000);

        await undo.undo();
        expect((await a.budgets())['2026-10'], {'Plants': 900.0});
        expect(
          a.c.read(v3CategorySettingsProvider).custom.single.name,
          'Plants',
        );
      });
    });

    test('with records: refused without a destination', () async {
      await withClock(Clock.fixed(_now), () async {
        final (a, _) = await phones();
        final usage = await a.editor.usage('Books');
        expect((usage.spends, usage.bills, usage.budgetMonths), (3, 1, 2));
        await expectLater(a.editor.remove('Books'), throwsArgumentError);
        await expectLater(
          a.editor.remove('Books', moveTo: 'books'),
          throwsArgumentError,
        );
        expect((await a.spends(shared: false))['b1'], 'Books • Novel');
      });
    });

    test('move and remove on two phones, then one Undo puts everything back '
        'on both', () async {
      await withClock(Clock.fixed(_now), () async {
        final (a, b) = await phones();
        final factsBefore = await a.spendFacts();
        final ancyFactsBefore = await b.spendFacts();
        final before = await a.shared();
        expect(await b.shared(), before);

        final undo = await a.editor.remove('Books', moveTo: 'Gifts');

        final spends = await a.spends(shared: false);
        expect(spends['b1'], 'Gifts • Novel', reason: 'the note stays');
        expect(spends['b2'], 'Gifts');
        expect(spends['bp'], 'Gifts', reason: 'a private spend moves too');
        expect(spends['g1'], 'Groceries');
        final bills = await a.bills();
        expect(bills['kindle'], 'Gifts');
        expect(bills['loan'], 'Books', reason: 'a loan is not a bill');
        final budgets = await a.budgets();
        expect(budgets['2026-12'], {
          'Groceries': 8000.0,
        }, reason: 'the amount is not added to Gifts');
        expect(budgets['2026-11'], isEmpty);
        expect(
          await a.spendFacts(),
          factsBefore,
          reason: 'date, amount, who paid and split unchanged',
        );

        // The private spend never reaches the relay.
        final sent = await a.relayTo(b);
        expect(sent.toSet(), {
          'expense_updated',
          'subscription_updated',
          'budget_month_updated',
        });
        for (final row in await a.outbox()) {
          expect(row.payloadJson, isNot(contains('"bp"')));
        }
        expect(await b.shared(), await a.shared());
        expect(await b.spendFacts(), ancyFactsBefore);

        await undo.undo();
        expect(await a.shared(), before);
        expect((await a.spends(shared: false))['bp'], 'Books');
        await a.relayTo(b);
        expect(await b.shared(), before);
        expect(await b.spendFacts(), ancyFactsBefore);
      });
    });

    test('a spend category that shares a name with a bill chip never moves '
        'the bill', () async {
      await withClock(Clock.fixed(_now), () async {
        final (a, _) = await phones();
        expect((await a.editor.usage('Shopping')).bills, 0);
        await a.editor.remove('Shopping', moveTo: 'Home');
        expect((await a.spends())['s1'], 'Home');
        expect((await a.bills())['prime'], 'Shopping');
      });
    });
  });

  group('rename', () {
    test('every spend, bill and budget follows on both phones; nothing '
        'loses its category; Undo restores the old name everywhere', () async {
      await withClock(Clock.fixed(_now), () async {
        final (a, b) = await phones();
        await a.c
            .read(v3CategorySettingsProvider.notifier)
            .addCustom('Books', V3CategorySwatch.fuel);
        await a.c
            .read(v3CategorySettingsProvider.notifier)
            .setHidden('Books', true);
        await a.c
            .read(customSubscriptionCategoriesProvider.notifier)
            .replaceAll(['Books']);
        final before = await a.shared();
        final ancyFacts = await b.spendFacts();

        final undo = await a.editor.rename('Books', 'Novels');
        expect(undo, isNotNull);
        final spends = await a.spends(shared: false);
        expect(
          [spends['b1'], spends['b2'], spends['bp']],
          ['Novels • Novel', 'Novels', 'Novels'],
        );
        expect((await a.bills())['kindle'], 'Novels');
        expect((await a.budgets())['2026-12'], {
          'Novels': 2000.0,
          'Groceries': 8000.0,
        });
        expect((await a.budgets())['2026-11'], {'Novels': 1500.0});
        // No record is left without a category, none keeps the old one.
        for (final cat in [...spends.values, ...(await a.bills()).values]) {
          expect(cat, isNotNull);
        }
        expect(spends.values.where((c) => c!.startsWith('Books')), isEmpty);
        // Colour and hidden travel with the name on this phone.
        final settings = a.c.read(v3CategorySettingsProvider);
        expect(settings.custom.single.name, 'Novels');
        expect(settings.custom.single.swatch, V3CategorySwatch.fuel);
        expect(settings.hidden, {'novels'});
        expect(a.c.read(customSubscriptionCategoriesProvider), ['Novels']);

        await a.relayTo(b);
        expect(await b.shared(), await a.shared());
        expect(await b.spendFacts(), ancyFacts);

        await undo!.undo();
        expect(await a.shared(), before);
        expect(a.c.read(v3CategorySettingsProvider).hidden, {'books'});
        expect(a.c.read(customSubscriptionCategoriesProvider), ['Books']);
        await a.relayTo(b);
        expect(await b.shared(), before);
      });
    });

    test('a v2 category with no custom entry renames too; same name is a '
        'no-op', () async {
      await withClock(Clock.fixed(_now), () async {
        final (a, _) = await phones();
        expect(await a.editor.rename('Entertainment', 'Entertainment'), isNull);
        expect(await a.outbox(), isEmpty);
        await a.editor.rename('Entertainment', '  Movies  ');
        expect((await a.spends())['e1'], 'Movies');
      });
    });

    test('every picker updates at once: the one list, Budget setup and the '
        'bill chips', () async {
      await withClock(Clock.fixed(_now), () async {
        final (a, _) = await phones();
        final c = a.c;
        final sub = c.listen(v3CategoriesProvider, (_, _) {});
        addTearDown(sub.close);
        Future<List<String>> labels() async {
          for (var i = 0; i < 20; i++) {
            await Future<void>.delayed(Duration.zero);
          }
          return [for (final o in c.read(v3CategoriesProvider)) o.label];
        }

        expect(await labels(), containsAll(['Books', 'Entertainment']));
        await a.editor.rename('Books', 'Novels');
        var now = await labels();
        expect(now, contains('Novels'));
        expect(now, isNot(contains('Books')));
        expect([
          for (final o in c.read(v3PickerCategoriesProvider)) o.label,
        ], contains('Novels'));
        final billChips = buildCommitmentCategoryList(
          kind: CommitmentKind.subscription,
          customCategories: c.read(customSubscriptionCategoriesProvider),
          subscriptions: await a.db.select(a.db.localSubscriptions).get(),
        );
        expect(billChips, contains('Novels'));
        expect(billChips, isNot(contains('Books')));

        await a.editor.remove('Entertainment', moveTo: 'Novels');
        now = await labels();
        expect(now, isNot(contains('Entertainment')));
        expect(
          c
              .read(v3CategoriesProvider)
              .firstWhere((o) => o.label == 'Novels')
              .spendCount,
          3,
        );
      });
    });
  });

  group('V3.14g', () {
    Future<List<String>> labels(ProviderContainer c) async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      return [for (final o in c.read(v3CategoriesProvider)) o.label];
    }

    test('one of the eight is deleted: its spends move (and sync), its '
        'budget goes, the list drops it; Undo puts all of it back', () async {
      await withClock(Clock.fixed(_now), () async {
        final (a, b) = await phones();
        final sub = a.c.listen(v3CategoriesProvider, (_, _) {});
        addTearDown(sub.close);
        final before = await a.shared();
        final facts = await a.spendFacts();
        expect(await labels(a.c), contains('Groceries'));

        final undo = await a.editor.remove('Groceries', moveTo: 'Books');
        expect((await a.spends())['g1'], 'Books');
        expect((await a.budgets())['2026-12'], {'Books': 2000.0});
        expect(a.c.read(v3CategorySettingsProvider).removed, {'groceries'});
        expect(await labels(a.c), isNot(contains('Groceries')));
        expect(await a.spendFacts(), facts, reason: 'only the category moves');

        // The move syncs; the list itself stays on this phone.
        await a.relayTo(b);
        expect((await b.spends())['g1'], 'Books');
        // (The list is on-phone prefs; both test phones share one process
        // cache, so "stays on this phone" is covered by the settings tests.)

        await undo.undo();
        expect(await a.shared(), before);
        expect(a.c.read(v3CategorySettingsProvider).removed, isEmpty);
        expect(await labels(a.c), contains('Groceries'));
        await a.relayTo(b);
        expect(await b.shared(), before);
      });
    });

    test('a deleted one of the eight comes back by name from +', () async {
      await withClock(Clock.fixed(_now), () async {
        final (a, _) = await phones();
        final sub = a.c.listen(v3CategoriesProvider, (_, _) {});
        addTearDown(sub.close);
        await a.editor.remove('Groceries', moveTo: 'Books');
        final ok = await a.c
            .read(v3CategorySettingsProvider.notifier)
            .addCustom(
              'Groceries',
              V3CategorySwatch.slate,
              existing: await labels(a.c),
            );
        expect(ok, isTrue);
        expect(await labels(a.c), contains('Groceries'));
        expect(
          resolveV3SpendCategoryColor('Groceries'),
          V3Colors.categorySlate,
        );
      });
    });

    test('Edit: name, colour and budget change everywhere; Undo puts them '
        'back', () async {
      await withClock(Clock.fixed(_now), () async {
        final (a, b) = await phones();
        final c = a.c;
        final sub = c.listen(v3CategoriesProvider, (_, _) {});
        final rows = c.listen(
          v3CategorySpendRowsForMonthProvider('2026-12'),
          (_, _) {},
        );
        addTearDown(sub.close);
        addTearDown(rows.close);
        final before = await a.shared();

        final undo = await a.editor.edit(
          'Books',
          name: 'Novels',
          swatch: V3CategorySwatch.slate,
          budget: 2500,
        );
        final spends = await a.spends();
        expect(spends['b1'], 'Novels • Novel');
        expect(spends['b2'], 'Novels');
        final budgets = await a.budgets();
        expect(budgets['2026-12'], {'Groceries': 8000.0, 'Novels': 2500.0});
        expect(
          budgets['2026-11'],
          {'Novels': 1500.0},
          reason:
              'past months '
              'keep their amount',
        );
        expect(
          (await a.db.getBudgetMonth(_home, '2026-12'))!.total,
          50000,
          reason: 'the month total stays',
        );
        // The one list (Budget setup, pickers), the month's rows, the colour.
        expect(await labels(c), contains('Novels'));
        expect(await labels(c), isNot(contains('Books')));
        final row = c
            .read(v3CategorySpendRowsForMonthProvider('2026-12'))
            .firstWhere((r) => r.label == 'Novels');
        expect(row.budget, 2500);
        expect(
          resolveV3SpendCategoryMarkColor('Novels'),
          V3Colors.categorySlate,
        );

        await a.relayTo(b);
        expect(await b.shared(), await a.shared());

        await undo.undo();
        expect(await a.shared(), before);
        expect(await labels(c), contains('Books'));
        expect(resolveV3SpendCategoryMarkColor('Books'), V3Colors.midMark);
      });
    });

    test('Edit one of the eight: colour and a new budget, no rename', () async {
      await withClock(Clock.fixed(_now), () async {
        final (a, _) = await phones();
        final undo = await a.editor.edit(
          'Groceries',
          name: 'Groceries',
          swatch: V3CategorySwatch.brown,
          budget: null,
        );
        expect((await a.budgets())['2026-12'], {'Books': 2000.0});
        expect((await a.spends())['g1'], 'Groceries');
        expect(
          resolveV3SpendCategoryColor('Groceries'),
          V3Colors.categoryBrown,
        );
        await undo.undo();
        expect((await a.budgets())['2026-12'], {
          'Books': 2000.0,
          'Groceries': 8000.0,
        });
        expect(
          resolveV3SpendCategoryColor('Groceries'),
          V3Colors.categoryGroceries,
        );
      });
    });
  });

  group('a v21 phone', () {
    test('receives only event types and keys it already reads', () async {
      await withClock(Clock.fixed(_now), () async {
        final (a, b) = await phones();
        await a.editor.rename('Books', 'Novels');
        final undo = await a.editor.remove('Novels', moveTo: 'Gifts');
        await undo.undo();
        final rows = await a.outbox();
        expect(rows, isNotEmpty);
        // beta.1 (schema v21) applies every one of these types.
        final v21 = await Process.run('git', [
          'show',
          'bf4b7e91:lib/sync/db/local_state_store_impl.dart',
        ]);
        for (final row in rows) {
          expect({
            'expense_updated',
            'subscription_updated',
            'budget_month_updated',
          }, contains(row.eventType));
          if (v21.exitCode == 0) {
            expect(v21.stdout as String, contains("'${row.eventType}'"));
          }
          final keys = (jsonDecode(row.payloadJson) as Map).keys.toSet();
          if (row.eventType == 'expense_updated') {
            // The keys `updateExpense` has sent since v2, nothing new.
            expect(
              keys.difference({
                'id',
                'home_id',
                'title',
                'amount',
                'currency',
                'expense_date',
                'paid_by',
                'split_ratio',
                'created_by',
                'is_transfer',
                'category',
                'notes',
                'payment_method',
                'account_ref',
                'visibility',
                'actor_name',
              }),
              isEmpty,
            );
          }
        }
        // Applying them on the other phone loses nothing.
        final countBefore =
            (await b.db.select(b.db.localExpenses).get()).length;
        await a.relayTo(b);
        expect(
          (await b.db.select(b.db.localExpenses).get()).length,
          countBefore,
        );
        expect((await b.db.select(b.db.localSubscriptions).get()).length, 3);
        expect(await b.shared(), await a.shared());
      });
    });
  });

  test('ExpenseController.setExpenseCategory leaves a private spend off the '
      'relay', () async {
    await withClock(Clock.fixed(_now), () async {
      final (a, _) = await phones();
      await a.c
          .read(expenseControllerProvider)
          .setExpenseCategory(id: 'bp', rawCategory: 'Gifts');
      expect((await a.spends(shared: false))['bp'], 'Gifts');
      expect(await a.outbox(), isEmpty);
      expect(kCanonicalBillCategories, isNotEmpty);
    });
  });
}
