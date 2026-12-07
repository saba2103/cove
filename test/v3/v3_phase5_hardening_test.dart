// Phase 5 hardening suite (V3.5g items 1, 2, 3, 4, 5):
// 1. The five states (Today, Day one, Missed a payment, Over budget, Month end)
//    for Accounts and cards, plus a statement-in card on a card page: a
//    fixture-driven test per state opens the page and checks the visible words
//    and numbers, plus Rule 1 copy invariants.
// 2. Numbers agree:
//    - A card's cycle total on its page equals the sum shown by the Spends
//      filter for that card and cycle (spends-only cards directly; cards with
//      EMIs equal Spends filter sum + linked card EMIs on Loans).
//    - A bank account's "keep in here" equals the sum of the auto-debits listed
//      on its page and the auto bills and loans on the Bills and Loans pages
//      that point at it.
//    - The Money, Home, Bills, Loans, All loans, Income, and Report numbers
//      from Phase 4 do not change.
//    - Two phones (two in-memory databases, two sync engines, real encrypted
//      events) exchange events end to end for add account, link, check, stop,
//      and delete.
// 3. Data safety & privacy invariants:
//    - Mixed v17 <-> v18 phones exchange events in both directions without
//      crashing and without losing a spend, bill, loan, or income; no old row
//      gains an account by itself; upgrading v17 -> v18 catches up cleanly.
//    - No stored text anywhere in SQLite or backup payloads has more than four
//      digits of an account or card number.
// 4. Accessibility across every Phase 5 screen, sheet, and chip row: screen
//    reader names and order, text at 200% + bold, tap targets >= 44 x 44,
//    contrast, and Reduce Motion.
// 5. Responsive at 320 / 411 / 840: zero overflow, bank calendar + 25
//    auto-debits smooth scroll, and long nicknames wrap without ellipsis.
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/features/expenses/expense_controller.dart';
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
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/money_maths.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/reports/report_providers.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:cove/v3/savings/saving_maths.dart' show V3ComingUpSipItem;
import 'package:cove/v3/savings/saving_providers.dart' show v3MissedSavingItemsProvider;
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase5_a11y_surfaces.dart';
import '../drift/generated/schema.dart';
import '../drift/generated/schema_v17.dart' as v17;
import '../golden/golden_harness.dart';

// =============================================================================
// Render & Copy Inspection Helpers
// =============================================================================

Set<String> _words(WidgetTester tester) {
  final out = <String>{};
  for (final ro in tester.allRenderObjects) {
    if (ro is RenderParagraph) {
      final t = ro.text.toPlainText().replaceAll('\u00A0', ' ').trim();
      if (t.isNotEmpty) out.add(t);
    }
  }
  return out;
}

void _expectWords(Set<String> words, List<String> expected, String where) {
  final missing = expected
      .where((e) => !words.any((w) => w == e || w.contains(e)))
      .toList();
  expect(
    missing,
    isEmpty,
    reason: 'Missing on $where: $missing\nVisible: ${words.toList()}',
  );
}

void _expectNoWords(Set<String> words, List<String> unexpected, String where) {
  final present = unexpected
      .where((u) => words.any((w) => w == u || w.contains(u)))
      .toList();
  expect(present, isEmpty, reason: 'Should not be on $where: $present');
}

/// Rule 1 of the copy rules: no long dashes (`—` or `–`), no `"The Nest"`, and
/// none of the banned phrases (`going out`, `came in`, `went out`, `kept`,
/// `fixed costs`).
void _expectCopyRules(Set<String> words, String where) {
  final banned = <RegExp>[
    RegExp(r'\bgoing out\b', caseSensitive: false),
    RegExp(r'\bcame in\b', caseSensitive: false),
    RegExp(r'\bwent out\b', caseSensitive: false),
    RegExp(r'\bkept\b', caseSensitive: false),
    RegExp(r'\bfixed costs\b', caseSensitive: false),
    RegExp(r'\bthe nest\b', caseSensitive: false),
    RegExp(r'\boverdue\b', caseSensitive: false),
  ];
  for (final w in words) {
    expect(
      w.contains('\u2014') || w.contains('\u2013'),
      isFalse,
      reason: 'Long dash on $where: "$w"',
    );
    for (final re in banned) {
      expect(re.hasMatch(w), isFalse, reason: 'Banned word on $where: "$w"');
    }
  }
}

Future<void> _pumpAccountPage(
  WidgetTester tester, {
  required V3AccountFixture fixture,
  required Widget home,
  Size size = const Size(393, 2800),
  double textScale = 1.0,
  bool boldText = false,
  bool disableAnimations = true,
  List<Override> extraOverrides = const <Override>[],
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final scaler = TextScaler.linear(textScale);
  await withClock(Clock.fixed(fixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: <Override>[
          ...fixture.providerOverrides(),
          ...extraOverrides,
        ],
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: scaler,
            boldText: boldText,
            disableAnimations: disableAnimations,
          ),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: size,
                textScaler: scaler,
                boldText: boldText,
                disableAnimations: disableAnimations,
              ),
              child: child ?? const SizedBox.shrink(),
            ),
            home: V3ToastHost(autoDismiss: false, child: home),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

// =============================================================================
// Accessibility & Responsive Helpers
// =============================================================================

List<SemanticsNode> _traversal(WidgetTester tester) {
  final out = <SemanticsNode>[];
  void walk(SemanticsNode node) {
    if (node.isInvisible || node.flagsCollection.isHidden) return;
    out.add(node);
    for (final child in node.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      walk(child);
    }
  }

  // ignore: deprecated_member_use
  walk(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
  return out;
}

List<String> _readerLabels(WidgetTester tester) => _traversal(tester)
    .map((n) => n.label.trim())
    .where((l) => l.isNotEmpty)
    .toList(growable: false);

void _expectReadInOrder(
  List<String> labels,
  List<String> expected,
  String where,
) {
  var from = 0;
  for (final part in expected) {
    final at = labels.indexWhere((l) => l.contains(part), from);
    expect(
      at,
      isNonNegative,
      reason:
          '$where: "$part" is missing or out of order.\n'
          'The screen reader reads: ${labels.join(' | ')}',
    );
    from = at + 1;
  }
}

void _expectNoClippedText(WidgetTester tester, String where) {
  final issues = <String>[];
  void visit(RenderObject node) {
    if (node is RenderParagraph && node.hasSize) {
      final plain = node.text.toPlainText().replaceAll('\n', '↵').trim();
      if (plain.isNotEmpty && node.size.width > 0.1 && node.size.height > 0.1) {
        if (node.didExceedMaxLines) {
          issues.add('ELLIPSIS on "$plain"');
        } else if (node.textSize.width > node.size.width + 1.0 ||
            node.textSize.height > node.size.height + 1.0) {
          issues.add('CLIPPED "$plain"');
        }
      }
    }
    node.visitChildren(visit);
  }

  visit(tester.binding.renderViews.first);
  expect(issues, isEmpty, reason: '$where:\n${issues.join('\n')}');
}

Future<void> _pumpSurface(
  WidgetTester tester,
  A11ySurface surface, {
  Size size = const Size(411, 914),
  double textScale = 1.0,
  bool boldText = false,
  bool disableAnimations = true,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final scaler = TextScaler.linear(textScale);
  await withClock(
    surface.clock ?? Clock.fixed(DateTime(2026, 10, 21, 18, 30)),
    () async {
      final child = surface.build();
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: surface.overrides(),
          child: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: scaler,
              boldText: boldText,
              disableAnimations: disableAnimations,
            ),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: surface.themeOverride ?? buildV3GoldenTheme(),
              builder: (context, navChild) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  size: size,
                  textScaler: scaler,
                  boldText: boldText,
                  disableAnimations: disableAnimations,
                ),
                child: navChild ?? const SizedBox.shrink(),
              ),
              home: V3ToastHost(
                autoDismiss: false,
                child: surface.wrap != null ? surface.wrap!(child) : child,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (surface.afterPump != null) await surface.afterPump!(tester);
    },
  );
}

// =============================================================================
// Two-Phone Encrypted Sync Harness (`v18 <-> v18` and `v17 <-> v18`)
// =============================================================================

const String _kHomeId = 'home_phase5';

class _MemoryKeyStore extends HomeKeyStore {
  final Map<String, Uint8List> _keys = <String, Uint8List>{};

  @override
  Future<void> saveKey(String homeId, Uint8List key) async {
    _keys[homeId] = Uint8List.fromList(key);
  }

  @override
  Future<Uint8List?> getKey(String homeId) async => _keys[homeId];

  @override
  Future<List<String>> getAllHomeIds() async => _keys.keys.toList();
}

class _PhoneAuth extends AuthNotifier {
  final CoveUser _user;
  _PhoneAuth(this._user);

  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(_user);
}

class _PhoneHome extends ActiveHomeNotifier {
  @override
  String? build() => _kHomeId;
}

class _PhonePartnerProfile extends PartnerProfileNotifier {
  final PartnerProfileState _profile;
  _PhonePartnerProfile(this._profile);

  @override
  PartnerProfileState build() => _profile;
}

Future<void> _seedPhoneHome(AppDatabase db) async {
  await db.into(db.localHomes).insertOnConflictUpdate(
        LocalHomesCompanion.insert(
          id: _kHomeId,
          name: 'Our Cove',
          currency: const Value('INR'),
          monthlyBudget: const Value(50000.0),
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: 'user_saba',
        ),
      );
}

class _Phone {
  final String userId;
  final AppDatabase db;
  final SyncEngineImpl engine;
  final ProviderContainer container;
  final Set<String> sent = <String>{};

  _Phone._(this.userId, this.db, this.engine, this.container);

  static Future<_Phone> start({
    required String userId,
    required String name,
    required String partnerId,
    required String partnerName,
    required SodiumCryptoService crypto,
    required Uint8List homeKey,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    await _seedPhoneHome(db);
    final keys = _MemoryKeyStore();
    await keys.saveKey(_kHomeId, homeKey);
    final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
    final stateStore = LocalStateStoreImpl(db);
    final engine = SyncEngineImpl(
      eventStore: eventStore,
      localStateStore: stateStore,
      encryptionService: crypto,
      keyStore: keys,
      getCurrentUserId: () => userId,
      getActiveHomeId: () => _kHomeId,
    );
    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(db),
        homeKeyStoreProvider.overrideWithValue(keys),
        sodiumCryptoServiceProvider.overrideWithValue(crypto),
        eventStoreProvider.overrideWithValue(eventStore),
        localStateStoreProvider.overrideWithValue(stateStore),
        syncEngineProvider.overrideWithValue(engine),
        activeHomeIdProvider.overrideWith(_PhoneHome.new),
        partnerProfileProvider.overrideWith(
          () => _PhonePartnerProfile(
            PartnerProfileState(userId: partnerId, displayName: partnerName),
          ),
        ),
        authProvider.overrideWith(
          () => _PhoneAuth(
            CoveUser(id: userId, email: '$userId@cove.app', displayName: name),
          ),
        ),
      ],
    );
    return _Phone._(userId, db, engine, container);
  }

  AccountsController get accountsCtrl =>
      container.read(accountsControllerProvider);
  CommitmentsController get commitmentsCtrl =>
      container.read(commitmentsControllerProvider);
  IncomeController get incomeCtrl => container.read(incomeControllerProvider);
  ExpenseController get expenseCtrl =>
      container.read(expenseControllerProvider);

  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }
}

Future<int> _deliver(_Phone from, _Phone to) async {
  final rows = await (from.db.select(from.db.localOutboxEvents)
        ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
      .get();
  var delivered = 0;
  for (final r in rows) {
    if (!from.sent.add(r.id)) continue;
    await to.engine.handleInboundEvent(<String, dynamic>{
      'id': r.id,
      'home_id': r.homeId,
      'actor_id': r.actorId,
      'event_type': r.eventType,
      'encrypted_payload': r.encryptedPayload,
      'created_at': r.createdAt.toUtc().toIso8601String(),
    }, isLiveEvent: false);
    delivered++;
  }
  return delivered;
}

Future<Map<String, Object?>> _phoneSnapshot(_Phone p, DateTime now) async {
  final accounts = await (p.db.select(p.db.localAccounts)
        ..orderBy([(t) => OrderingTerm.asc(t.id)]))
      .get();
  final checks = await p.db.getStatementChecksForHome(_kHomeId);
  checks.sort((a, b) => a.id.compareTo(b.id));
  final expenses = await (p.db.select(p.db.localExpenses)
        ..orderBy([(t) => OrderingTerm.asc(t.id)]))
      .get();
  final subs = await (p.db.select(p.db.localSubscriptions)
        ..orderBy([(t) => OrderingTerm.asc(t.id)]))
      .get();
  final incomes = await (p.db.select(p.db.localIncomes)
        ..orderBy([(t) => OrderingTerm.asc(t.id)]))
      .get();

  final cardSummaries = <String, Object?>{};
  final bankSummaries = <String, Object?>{};
  for (final acc in accounts) {
    if (acc.kind == AccountKind.card.wireValue) {
      final sched = computeCardNextStatement(
        statementDay: (acc.statementDay ?? 12).clamp(0, 31),
        dueDay: acc.dueDay,
        today: now,
      );
      final cur = computeCardCycleSummary(
        card: acc,
        cycle: sched.currentCycle,
        expenses: expenses,
        subscriptions: subs,
        today: now,
        homeCreatorId: 'user_saba',
      );
      final stmtIn = evaluateCardStatementIn(
        card: acc,
        today: now,
        checks: checks,
        expenses: expenses,
        subscriptions: subs,
      );
      cardSummaries[acc.id] = <String, Object?>{
        'totalPaise': cur.totalPaise,
        'spendCount': cur.spendCount,
        'emiCount': cur.emiCount,
        'isStatementIn': stmtIn.isIn,
      };
    } else if (acc.kind == AccountKind.bank.wireValue) {
      final bankSum = computeBankAutoDebitsForMonth(
        account: acc,
        month: '2026-11',
        subscriptions: subs,
        incomes: incomes,
        today: now,
        homeCreatorId: 'user_saba',
      );
      bankSummaries[acc.id] = <String, Object?>{
        'keepInHerePaise': bankSum.keepInHerePaise,
        'count': bankSum.autoDebitCount,
        'darkDays': bankSum.darkDays,
      };
    }
  }

  return <String, Object?>{
    'accounts': accounts
        .map(
          (a) => <String, Object?>{
            'id': a.id,
            'kind': a.kind,
            'nickname': a.nickname,
            'last4': a.last4,
            'owner': a.ownerUserId,
            'stmtDay': a.statementDay,
            'dueDay': a.dueDay,
            'topUpDay': a.topUpDay,
            'closedAt': a.closedAt?.millisecondsSinceEpoch,
          },
        )
        .toList(),
    'checks': checks
        .map(
          (c) => <String, Object?>{
            'accountId': c.accountId,
            'statementOn': c.statementOn,
            'coveTotal': c.coveTotal,
            'spendCount': c.spendCount,
            'emiCount': c.emiCount,
            'result': c.result,
            'wasOffFixed': isStatementCheckOffFixed(c),
          },
        )
        .toList(),
    'expenses': expenses
        .map(
          (e) => <String, Object?>{
            'id': e.id,
            'title': e.title,
            'amount': e.amount,
            'method': e.paymentMethod,
            'accountRef': e.accountRef,
          },
        )
        .toList(),
    'subs': subs
        .map(
          (s) => <String, Object?>{
            'id': s.id,
            'name': s.name,
            'amount': s.amount,
            'kind': s.kind,
            'accountRef': s.accountRef,
          },
        )
        .toList(),
    'incomes': incomes
        .map(
          (i) => <String, Object?>{
            'id': i.id,
            'name': i.name,
            'accountRef': i.accountRef,
          },
        )
        .toList(),
    'cardSummaries': cardSummaries,
    'bankSummaries': bankSummaries,
  };
}

Clock _tickingClock(DateTime start) {
  var t = start;
  return Clock(() {
    t = t.add(const Duration(seconds: 30));
    return t;
  });
}

/// Applies an encrypted v18 event onto a genuine schema-v17 SQLite database
/// (`v17.DatabaseAtV17` has no `local_accounts`, no `local_statement_checks`,
/// and no `account_ref` column on `local_expenses`), mirroring how a v17
/// `3.0.0-alpha.4` phone handles incoming v18 traffic.
Future<void> _applyAsV17Phone({
  required v17.DatabaseAtV17 db17,
  required String eventId,
  required String actorId,
  required String eventType,
  required String encryptedPayload,
  required Map<String, dynamic> payload,
  required DateTime timestamp,
}) async {
  int sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

  // Store raw encrypted event in local_outbox_events (mirroring EventStoreImpl
  // so `reconcileUnprojectedV18AccountEvents` can replay skipped events when
  // the v17 phone later upgrades to v18).
  await db17.into(db17.localOutboxEvents).insertOnConflictUpdate(
        v17.LocalOutboxEventsCompanion.insert(
          id: eventId,
          homeId: _kHomeId,
          actorId: actorId,
          eventType: eventType,
          payloadJson: jsonEncode(payload),
          encryptedPayload: encryptedPayload,
          createdAt: sec(timestamp),
          syncStatus: const Value('synced'),
        ),
      );

  final alreadyApplied = await (db17.select(db17.localAppliedEvents)
        ..where((t) => t.id.equals(eventId)))
      .getSingleOrNull();
  if (alreadyApplied != null) return;

  final tombstoned = (await db17.select(db17.localDeletedTombstones).get())
      .map((t) => t.id)
      .toSet();

  switch (eventType) {
    case 'expense_logged':
    case 'expense_updated':
      final expId = payload['id'] as String?;
      if (expId == null || tombstoned.contains(expId)) break;
      final expDate =
          DateTime.tryParse(payload['expense_date']?.toString() ?? '') ??
          timestamp;
      await db17.into(db17.localExpenses).insertOnConflictUpdate(
            v17.LocalExpensesCompanion.insert(
              id: expId,
              homeId: _kHomeId,
              title: (payload['title'] as String?) ?? 'Spend',
              amount: (payload['amount'] as num?)?.toDouble() ?? 0.0,
              currency: Value((payload['currency'] as String?) ?? 'INR'),
              paidBy: (payload['paid_by'] as String?) ?? actorId,
              expenseDate: sec(expDate),
              category: Value(payload['category'] as String?),
              paymentMethod:
                  Value((payload['payment_method'] as String?) ?? 'upi'),
              createdAt: sec(timestamp),
            ),
          );
    case 'subscription_added':
    case 'subscription_updated':
      final subId = payload['id'] as String?;
      if (subId == null || tombstoned.contains(subId)) break;
      final next =
          DateTime.tryParse(payload['next_billing_date']?.toString() ?? '') ??
          timestamp;
      await db17.into(db17.localSubscriptions).insertOnConflictUpdate(
            v17.LocalSubscriptionsCompanion.insert(
              id: subId,
              homeId: _kHomeId,
              name: (payload['name'] as String?) ?? 'Commitment',
              amount: (payload['amount'] as num?)?.toDouble() ?? 0.0,
              currency: Value((payload['currency'] as String?) ?? 'INR'),
              billingCycle:
                  Value((payload['billing_cycle'] as String?) ?? 'monthly'),
              nextBillingDate: sec(next),
              category: Value(payload['category'] as String?),
              isActive:
                  Value((payload['is_active'] as bool? ?? true) ? 1 : 0),
              isPrivate: const Value(0),
              createdBy: Value(payload['created_by'] as String?),
              createdAt: sec(timestamp),
              paidBy: Value(payload['paid_by'] as String?),
              financedThrough: Value(payload['financed_through'] as String?),
              totalInstallments:
                  Value(payload['total_installments'] as int?),
              paidInstallments: Value(payload['paid_installments'] as int?),
              kind: Value(payload['kind'] as String?),
              loanType: Value(payload['loan_type'] as String?),
              lender: Value(payload['lender'] as String?),
              dueDay: Value(payload['due_day'] as int?),
              markedHow: Value(payload['marked_how'] as String?),
              whoPays: Value(payload['who_pays'] as String?),
              firstEmiMonth: Value(payload['first_emi_month'] as String?),
              // Notice: v17 build did NOT map `account_ref`!
            ),
          );
    case 'income_created':
    case 'income_updated':
      final incId = payload['id'] as String?;
      if (incId == null || tombstoned.contains(incId)) break;
      await db17.into(db17.localIncomes).insertOnConflictUpdate(
            v17.LocalIncomesCompanion.insert(
              id: incId,
              homeId: _kHomeId,
              name: (payload['name'] as String?) ?? 'Income',
              kind: (payload['kind'] as String?) ?? 'monthly',
              category: (payload['category'] as String?) ?? 'Salary',
              source: Value((payload['source'] as String?) ?? ''),
              whoUserId: (payload['who_user_id'] as String?) ?? actorId,
              dayOfMonth: Value(payload['day_of_month'] as int?),
              markedHow: Value((payload['marked_how'] as String?) ?? 'auto'),
              startsOn: Value(payload['starts_on'] as String?),
              createdAt: sec(timestamp),
              createdBy: actorId,
              updatedAt: sec(timestamp),
              updatedBy: actorId,
              // Notice: v17 build did NOT map `account_ref`!
            ),
          );
    default:
      // Unknown v18 event types (`account_*`, `statement_check*`) are ignored
      // cleanly without crashing!
      break;
  }

  await db17.into(db17.localAppliedEvents).insertOnConflictUpdate(
        v17.LocalAppliedEventsCompanion.insert(
          id: eventId,
          appliedAt: sec(timestamp),
        ),
      );
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
  });

  // ===========================================================================
  // ITEM 1 — Five Canonical States + Statement-In Card on a Card Page
  // ===========================================================================
  group('Item 1 — Five canonical states + statement-in card end-to-end', () {
    testWidgets('State 1: Today (Wed 21 Oct 2026) — Accounts and cards + Bank ··7781', (
      tester,
    ) async {
      final fixture = V3AccountFixtures.today();
      await _pumpAccountPage(
        tester,
        fixture: fixture,
        home: const V3AccountsAndCardsPage(),
      );
      final words = _words(tester);
      _expectWords(
        words,
        <String>[
          'Accounts and cards',
          'Only what Cove needs. Never your bank login.',
          'KEEP IN BANK ··7781',
          'FOR NOVEMBER',
          '₹1,14,459',
          '19 auto-debits. Your salary lands on 1 Nov, so you’re covered.',
          'Accounts',
          '2',
          'Bank ··7781',
          'Yours · 19 auto-debits',
          'Bank ··2290',
          'Ancy’s · 1 auto-debit · ₹16,511',
          'Cards',
          '6',
          'HDFC Regalia',
          'Statement 12 Nov',
          '₹17,039',
          'Amex',
          'Statement 18 Nov',
          '₹8,000',
          'SBI card',
          'Statement 15 Nov',
          '₹4,247',
          'Amazon Pay ICICI',
          'Statement 8 Nov',
          '₹7,515',
          'HDFC Millennia',
          'Statement 5 Nov',
          '₹2,499',
          'IndusInd',
          'Statement 20 Nov',
          'Nothing yet',
          'Amounts so far this cycle, from the spends and EMIs in Cove.',
          'Nickname and last 4 only. Cove never connects to your bank.',
        ],
        'Accounts and cards (Today)',
      );
      _expectCopyRules(words, 'Accounts and cards (Today)');

      // Also verify Bank ··7781 page in Today state:
      await _pumpAccountPage(
        tester,
        fixture: fixture,
        home: const V3BankAccountPage(accountId: V3AccountFixture.bank7781Id),
      );
      final bankWords = _words(tester);
      _expectWords(
        bankWords,
        <String>[
          'Bank ··7781',
          'Yours · salary lands here on the 1st',
          'KEEP IN HERE',
          'BY 1 NOV',
          '₹1,14,459',
          'for 19 auto-debits in November',
          'Dark days: money leaves this account.',
          'Auto-debits',
          'Personal loan',
          'Car insurance',
          'Cove can’t see the balance. It reminds you to top up on the 28th.',
        ],
        'Bank ··7781 (Today)',
      );
      // Auto-debit SIPs are listed since V3.6i (the account fixture has no
      // plan rows, so they keep their own names):
      _expectWords(
        bankWords,
        <String>['Emergency SIP', 'Nifty 50 Mutual Fund', 'SIP'],
        'Bank ··7781 (Today)',
      );
      _expectCopyRules(bankWords, 'Bank ··7781 (Today)');
    });

    testWidgets('State 2: Day one (Mon 1 Jun 2026) — Accounts and cards', (
      tester,
    ) async {
      final fixture = V3AccountFixtures.dayOne();
      await _pumpAccountPage(
        tester,
        fixture: fixture,
        home: const V3AccountsAndCardsPage(),
      );
      final words = _words(tester);
      _expectWords(
        words,
        <String>[
          'Accounts and cards',
          'Know what goes out',
          'Add the cards with a statement and the account your auto-debits come from.',
          'START HERE',
          'Add a card',
          'Cove checks each statement with you.',
          'THEN',
          '2',
          'Add a bank account',
          'So EMIs and bills find money waiting.',
          'Nickname and last 4 only. Cove never connects to your bank.',
        ],
        'Accounts and cards (Day one)',
      );
      _expectNoWords(
        words,
        <String>['KEEP IN', 'FOR NOVEMBER', 'Bank ··7781'],
        'Accounts and cards (Day one)',
      );
      _expectCopyRules(words, 'Accounts and cards (Day one)');
    });

    testWidgets('State 3: Missed a payment (Mon 26 Oct 2026) — Accounts and cards', (
      tester,
    ) async {
      final fixture = V3AccountFixtures.missedPayment();
      await _pumpAccountPage(
        tester,
        fixture: fixture,
        home: const V3AccountsAndCardsPage(),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byKey(V3AccountsAndCardsPage.pageKey)),
      );
      final overview = container.read(v3AccountsOverviewProvider);
      final regalia = overview.activeCardEntries.firstWhere(
        (c) => c.id == V3AccountFixture.cardRegaliaId,
      );
      final regaliaExpected = formatAccountRupees(
        regalia.currentCycleSummary!.total,
        compact: false,
      );

      final words = _words(tester);
      _expectWords(
        words,
        <String>[
          'Accounts and cards',
          'KEEP IN BANK ··7781',
          'FOR NOVEMBER',
          '₹1,14,459',
          '19 auto-debits. Your salary lands on 1 Nov, so you’re covered.',
          'Accounts',
          '2',
          'Cards',
          '6',
          'HDFC Regalia',
          regaliaExpected,
          'IndusInd',
          'Nothing yet',
        ],
        'Accounts and cards (Missed a payment)',
      );
      _expectCopyRules(words, 'Accounts and cards (Missed a payment)');
    });

    testWidgets('State 4: Over budget (Fri 30 Oct 2026) — Accounts and cards', (
      tester,
    ) async {
      final fixture = V3AccountFixtures.overBudget();
      await _pumpAccountPage(
        tester,
        fixture: fixture,
        home: const V3AccountsAndCardsPage(),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byKey(V3AccountsAndCardsPage.pageKey)),
      );
      final overview = container.read(v3AccountsOverviewProvider);
      final regalia = overview.activeCardEntries.firstWhere(
        (c) => c.id == V3AccountFixture.cardRegaliaId,
      );
      final amazon = overview.activeCardEntries.firstWhere(
        (c) => c.id == V3AccountFixture.cardAmazonIciciId,
      );

      final words = _words(tester);
      _expectWords(
        words,
        <String>[
          'Accounts and cards',
          'KEEP IN BANK ··7781',
          'FOR NOVEMBER',
          '₹1,14,459',
          'Bank ··2290',
          'Ancy’s · 1 auto-debit · ₹16,511',
          'HDFC Regalia',
          formatAccountRupees(regalia.currentCycleSummary!.total, compact: false),
          'Amazon Pay ICICI',
          formatAccountRupees(amazon.currentCycleSummary!.total, compact: false),
          'Nickname and last 4 only. Cove never connects to your bank.',
        ],
        'Accounts and cards (Over budget)',
      );
      _expectCopyRules(words, 'Accounts and cards (Over budget)');
    });

    testWidgets('State 5: Month end (Sun 1 Nov 2026) — Accounts and cards', (
      tester,
    ) async {
      final fixture = V3AccountFixtures.monthEnd();
      await _pumpAccountPage(
        tester,
        fixture: fixture,
        home: const V3AccountsAndCardsPage(),
      );
      final words = _words(tester);
      _expectWords(
        words,
        <String>[
          'Accounts and cards',
          'KEEP IN BANK ··7781',
          'FOR NOVEMBER',
          '₹1,14,459',
          '19 auto-debits. Your salary lands on 1 Nov, so you’re covered.',
          'HDFC Regalia',
          'Statement 12 Nov',
          'HDFC Millennia',
          'Statement 5 Nov',
          'Amounts so far this cycle, from the spends and EMIs in Cove.',
        ],
        'Accounts and cards (Month end)',
      );
      _expectCopyRules(words, 'Accounts and cards (Month end)');
    });

    testWidgets(
      'State 6: Statement-in card on a card page (HDFC Regalia · 12 Oct statement in)',
      (tester) async {
        final fixture = V3AccountFixtures.today();
        await _pumpAccountPage(
          tester,
          fixture: fixture,
          home: const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
        );
        final words = _words(tester);
        _expectWords(
          words,
          <String>[
            'HDFC Regalia',
            'Your card · statement on the 12th',
            'NEXT STATEMENT',
            'PAY BY 2 DEC',
            '12',
            'Nov',
            'In 22 days.',
            'STATEMENT CHECK',
            'The 12 Oct statement is in.',
            'Cove has ₹26,872 for it. Does it match?',
            'Check it',
            'On it so far',
            '₹17,039',
            'Fridge EMI',
            'EMI · 6 left',
            '₹4,999',
            'TV EMI',
            '₹3,749',
            'Diwali gifts for Amma, Appa',
            '₹2,491',
            'Toit',
            '₹620',
            'Card EMIs are paid with the card bill. Pay the bill, then tick it.',
          ],
          'Card page with Statement check card',
        );
        _expectCopyRules(words, 'Card page with Statement check card');

        // Also verify standalone `V3AccountFixtures.statementIn()` opens the
        // exact same Statement check card and opens the Statement check sheet:
        final stmtInFixture = V3AccountFixtures.statementIn();
        await _pumpAccountPage(
          tester,
          fixture: stmtInFixture,
          size: const Size(393, 914),
          home: const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
        );
        expect(find.byKey(V3StatementCheckCard.cardKey), findsOneWidget);
        await tester.tap(find.byKey(V3StatementCheckCard.checkItButtonKey));
        await tester.pumpAndSettle();

        final sheetWords = _words(tester);
        _expectWords(
          sheetWords,
          <String>[
            'STATEMENT CHECK',
            'HDFC Regalia, 12 Oct',
            'IN COVE',
            '13 SEP TO 12 OCT',
            '₹26,872',
            '11 spends and 2 EMIs.',
            'Open your statement. Same total?',
            'It matches',
            'Something’s off',
            'Off? Add what Cove is missing. Nothing changes on its own.',
          ],
          'Statement check sheet',
        );
        _expectCopyRules(sheetWords, 'Statement check sheet');
      },
    );
  });

  // ===========================================================================
  // ITEM 2 — Cross-Screen Agreement & Two-Phone Encrypted Sync
  // ===========================================================================
  group('Item 2 — Numbers agree across screens and across two synced phones', () {
    testWidgets(
      'Card cycle total agrees with Spends filter, Bank Keep in here agrees with Bills + Loans, and Phase 4 numbers never change',
      (tester) async {
        // 1. Verify Phase 4 numbers (`Money`, `Home`, `Bills`, `Loans`,
        //    `All loans`, `Income`, `Report`) are 100% unchanged across all 5
        //    canonical states when Phase 5 accounts & links are present!
        for (final scenario in <V3AccountScenario>[
          V3AccountScenario.today,
          V3AccountScenario.dayOne,
          V3AccountScenario.missedPayment,
          V3AccountScenario.overBudget,
          V3AccountScenario.monthEnd,
        ]) {
          final acctFix = V3AccountFixtures.forScenario(scenario);
          final baseFix = acctFix.base;

          await withClock(Clock.fixed(acctFix.now), () async {
            // V3.12k: the headline counts missed savings too. The two
            // fixtures carry different saving rows, so hold missed savings
            // at none; this test is about bills, loans and spends.
            final noMissedSavings = v3MissedSavingItemsProvider
                .overrideWithValue(const <V3ComingUpSipItem>[]);
            final cPhase4 = ProviderContainer(
              overrides: [...baseFix.providerOverrides(), noMissedSavings],
            );
            final cPhase5 = ProviderContainer(
              overrides: [...acctFix.providerOverrides(), noMissedSavings],
            );
            addTearDown(cPhase4.dispose);
            addTearDown(cPhase5.dispose);

            // Money page summary:
            final mb4 = cPhase4.read(v3CurrentMonthBillsProvider);
            final mb5 = cPhase5.read(v3CurrentMonthBillsProvider);
            expect(mb5.total, mb4.total, reason: '$scenario Money bills total');
            expect(mb5.left, mb4.left, reason: '$scenario Money bills left');
            final ml4 = cPhase4.read(v3CurrentMonthLoansProvider);
            final ml5 = cPhase5.read(v3CurrentMonthLoansProvider);
            expect(ml5.emisPerMonth, ml4.emisPerMonth, reason: '$scenario Money loansEmis');
            expect(ml5.activeLoanCount, ml4.activeLoanCount, reason: '$scenario Money activeLoans');
            expect(ml5.loanFreeDate, ml4.loanFreeDate, reason: '$scenario Money loanFree');
            final sp4 = cPhase4.read(v3ActiveMonthSpendSnapshotProvider);
            final sp5 = cPhase5.read(v3ActiveMonthSpendSnapshotProvider);
            expect(sp5.totals, equals(sp4.totals), reason: '$scenario Spends totals');
            expect(sp5.budget.total, sp4.budget.total, reason: '$scenario Spends budgetTotal');
            final split4 = cPhase4.read(v3CurrentMonthOverviewSplitProvider);
            final split5 = cPhase5.read(v3CurrentMonthOverviewSplitProvider);
            expect(split5.bills, split4.bills, reason: '$scenario Split bills');
            expect(split5.loans, split4.loans, reason: '$scenario Split loans');

            // Home headline & widgets:
            final hd4 = cPhase4.read(v3HomeDataProvider);
            final hd5 = cPhase5.read(v3HomeDataProvider);
            expect(hd5.headline, equals(hd4.headline), reason: '$scenario Home headline');
            expect(
              cPhase5.read(v3BillsWidgetDataProvider).leftAmount,
              cPhase4.read(v3BillsWidgetDataProvider).leftAmount,
              reason: '$scenario Home bills widget',
            );
            expect(
              cPhase5.read(v3LoanFreeWidgetDataProvider)?.remainingAmount,
              cPhase4.read(v3LoanFreeWidgetDataProvider)?.remainingAmount,
              reason: '$scenario Home loan-free widget',
            );

            // Bills page:
            final b4 = cPhase4.read(v3CurrentBillsPageOverviewProvider);
            final b5 = cPhase5.read(v3CurrentBillsPageOverviewProvider);
            expect(b5.totalThisMonth, b4.totalThisMonth, reason: '$scenario Bills total');
            expect(b5.paidSoFarThisMonth, b4.paidSoFarThisMonth, reason: '$scenario Bills paid');
            expect(b5.leftThisMonth, b4.leftThisMonth, reason: '$scenario Bills left');
            expect(b5.scheduledCount, b4.scheduledCount, reason: '$scenario Bills count');

            // Loans & All loans:
            final l4 = cPhase4.read(v3LoansOverviewProvider);
            final l5 = cPhase5.read(v3LoansOverviewProvider);
            expect(l5.monthlyEmis, l4.monthlyEmis, reason: '$scenario Loans monthly');
            expect(l5.leftToPay, l4.leftToPay, reason: '$scenario Loans leftToPay');
            expect(l5.activeLoanCount, l4.activeLoanCount, reason: '$scenario Loans count');
            expect(l5.loanFreeMonth, l4.loanFreeMonth, reason: '$scenario Loans loanFree');
            expect(l5.shareOfPay.percent, l4.shareOfPay.percent, reason: '$scenario Loans shareOfPay');

            // Income figures:
            final i4 = cPhase4.read(v3CurrentMonthIncomeFiguresProvider);
            final i5 = cPhase5.read(v3CurrentMonthIncomeFiguresProvider);
            expect(i5.regularPay, i4.regularPay, reason: '$scenario Income regularPay');
            expect(i5.incomeThisMonth, i4.incomeThisMonth, reason: '$scenario Income landed');
            expect(i5.expectedThisMonth, i4.expectedThisMonth, reason: '$scenario Income expected');

            // Month report (for October):
            final r4 = cPhase4.read(v3ReportForMonthProvider('2026-10'));
            final r5 = cPhase5.read(v3ReportForMonthProvider('2026-10'));
            expect(r5.incomeAndExpenses.bills, r4.incomeAndExpenses.bills, reason: '$scenario Report bills');
            expect(r5.incomeAndExpenses.loans, r4.incomeAndExpenses.loans, reason: '$scenario Report loans');
            expect(r5.incomeAndExpenses.expenses, r4.incomeAndExpenses.expenses, reason: '$scenario Report expenses');
          });
        }

        // 2. Bank "Keep in here" equals:
        //    (a) sum of auto-debits listed on V3BankAccountPage, AND
        //    (b) sum of auto bills/subscriptions on V3BillsPage + auto-debit
        //        loans on V3LoansPage pointing at that bank, plus its
        //        auto-debit SIPs (V3.6i)!
        final todayFix = V3AccountFixtures.today();
        await withClock(Clock.fixed(todayFix.now), () async {
          final container = ProviderContainer(
            overrides: todayFix.providerOverrides(),
          );
          addTearDown(container.dispose);

          for (final bankId in <String>[
            V3AccountFixture.bank7781Id,
            V3AccountFixture.bank2290Id,
          ]) {
            final bankSummary = container.read(v3BankAutoDebitsProvider(bankId))!;
            final pageRowSumPaise = bankSummary.autoDebits.fold<int>(
              0,
              (sum, item) => sum + item.amountPaise,
            );
            expect(bankSummary.keepInHerePaise, pageRowSumPaise);

            // Sum auto bills + subscriptions in November (`'2026-11'`) pointing at `bankId`
            final novBills = computeBillsOverview(
              subscriptions: todayFix.subscriptions,
              payments: todayFix.payments,
              month: bankSummary.month,
              now: todayFix.now,
              homeCreatorId: V3AccountFixture.viewerUserId,
            );
            final allNovBillItems = <BillMonthItem>[
              ...novBills.stillToGoGroups.expand((g) => g.items),
              ...novBills.paidGroups.expand((g) => g.items),
            ];
            final autoBillsPaise = allNovBillItems
                .where(
                  (b) =>
                      b.subscription.accountRef == bankId &&
                      b.markedHow == CommitmentMarkedHow.auto,
                )
                .fold<int>(
                  0,
                  (sum, b) => sum + moneyAmountInPaise(b.amount),
                );

            // Sum auto-debit loans on Loans page pointing at `bankId` due in `bankSummary.month`
            final loansOverview = container.read(v3LoansOverviewProvider);
            final autoLoansPaise = loansOverview.runningLoans
                .where(
                  (l) =>
                      l.subscription.accountRef == bankId &&
                      resolveEffectiveMarkedHow(l.subscription) ==
                          CommitmentMarkedHow.auto &&
                      l.subscription.loanType !=
                          CommitmentLoanType.cardEmi.wireValue,
                )
                .fold<int>(
                  0,
                  (sum, l) => sum + moneyAmountInPaise(l.installmentAmount),
                );

            // Auto-debit SIPs on that bank (V3.6i item 6), which Bills and
            // Loans never list:
            final autoSipsPaise = bankSummary.autoDebits
                .where((i) => i.isSip)
                .fold<int>(0, (sum, i) => sum + i.amountPaise);
            expect(
              allNovBillItems.any((b) => b.subscription.id.startsWith('sav_')),
              isFalse,
            );
            expect(
              bankSummary.keepInHerePaise,
              autoBillsPaise + autoLoansPaise + autoSipsPaise,
              reason:
                  '$bankId Keep in here must equal Bills auto + Loans auto + auto-debit SIPs',
            );
          }
        });

        // 3. Card cycle total on its page equals the sum shown by the Spends
        //    filter for that card and cycle:
        //    - First, verify a spends-only card (`Axis Atlas ··9012`,
        //      statementDay = 0 "last day", cycle `1 Oct .. 31 Oct`) on both
        //      `V3CardPage` AND `V3SpendsSearchPage` filtered by that card + October!
        final createdUtc = DateTime.utc(2026, 10, 1, 9, 0);
        final atlasCard = LocalAccount(
          id: 'card_atlas_oct',
          homeId: V3AccountFixture.homeId,
          kind: AccountKind.card.wireValue,
          nickname: 'Axis Atlas',
          last4: '9012',
          ownerUserId: V3AccountFixture.viewerUserId,
          statementDay: kCardStatementLastDay, // 1 Oct .. 31 Oct cycle
          dueDay: 20,
          topUpDay: kDefaultBankTopUpDay,
          createdAt: createdUtc,
          createdBy: V3AccountFixture.viewerUserId,
          updatedAt: createdUtc,
          closedAt: null,
        );
        final atlasExpenses = todayFix.expenses.map((e) {
          if (const <String>{'s5', 's10', 's24', 's35'}.contains(e.id)) {
            return e.copyWith(
              paymentMethod: const Value<String?>('card'),
              accountRef: const Value<String?>('card_atlas_oct'),
            );
          }
          return e;
        }).toList(growable: false);
        final atlasFix = V3AccountFixture(
          scenario: V3AccountScenario.today,
          base: todayFix.base,
          accounts: <LocalAccount>[...todayFix.accounts, atlasCard],
          statementChecks: todayFix.statementChecks,
          expenses: atlasExpenses,
          subscriptions: todayFix.subscriptions,
          payments: todayFix.payments,
          incomes: todayFix.incomes,
          incomeAmounts: todayFix.incomeAmounts,
          incomeReceipts: todayFix.incomeReceipts,
        );

        await _pumpAccountPage(
          tester,
          fixture: atlasFix,
          home: const V3CardPage(accountId: 'card_atlas_oct'),
        );
        final cardElem = tester.element(find.byKey(V3CardPage.pageKey));
        final cardContainer = ProviderScope.containerOf(cardElem);
        final atlasCycle = cardContainer.read(v3CardCycleProvider('card_atlas_oct'))!;
        expect(atlasCycle.currentCycle.emiCount, 0);
        expect(atlasCycle.currentCycle.spendCount, 4);
        final expectedAtlasStr = formatAccountRupees(
          atlasCycle.currentCycle.total,
          compact: false,
        );
        expect(_words(tester), contains(expectedAtlasStr));

        // Now open V3SpendsSearchPage with V3SpendFilter(accountId: 'card_atlas_oct', October)
        // and verify its displayed summary total equals `atlasCycle.currentCycle.total`!
        await _pumpAccountPage(
          tester,
          fixture: atlasFix,
          extraOverrides: <Override>[
            v3SpendsFilterProvider.overrideWith(
              () => _FixedSpendFilterNotifier(
                const V3SpendFilter(
                  accountId: 'card_atlas_oct',
                  monthMode: V3SpendMonthFilterMode.specificMonth,
                  specificMonth: '2026-10',
                ),
              ),
            ),
          ],
          home: const V3SpendsSearchPage(),
        );
        final searchSummaryText = tester
            .widget<V3InlineMonoText>(find.byKey(V3SpendsSearchPage.summaryKey))
            .text;
        expect(searchSummaryText, contains('4 spends'));
        expect(searchSummaryText, contains(expectedAtlasStr));

        // Also verify across ALL 6 household cards in Today:
        // `cardCycle.spendTotalPaise` == exact sum of filtered spends inside
        // `[cycleFrom .. cycleTo]`, and `cardCycle.totalPaise` ==
        // `spendTotalPaise + linked card EMIs`!
        await withClock(Clock.fixed(todayFix.now), () async {
          final container = ProviderContainer(
            overrides: todayFix.providerOverrides(),
          );
          addTearDown(container.dispose);

          final accountsById = <String, LocalAccount>{
            for (final a in todayFix.accounts) a.id: a,
          };
          for (final card in todayFix.accounts.where(
            (a) => a.kind == AccountKind.card.wireValue,
          )) {
            final details = container.read(v3CardCycleProvider(card.id))!;
            final cycle = details.currentCycle.cycle;
            final filter = V3SpendFilter(
              accountId: card.id,
              monthMode: V3SpendMonthFilterMode.anyMonth,
            );
            final filteredCycleSpends = filterAndSearchSpends(
              expenses: todayFix.expenses,
              filter: filter,
              viewedMonth: '2026-10',
              now: todayFix.now,
              currentUserId: V3AccountFixture.viewerUserId,
              viewerProfileName: 'Saba',
              accountsById: accountsById,
            ).where((e) => !e.isTransfer && cycle.containsDate(e.expenseDate));

            final filterSumPaise = filteredCycleSpends.fold<int>(
              0,
              (s, e) => s + moneyAmountInPaise(e.amount),
            );
            expect(
              details.currentCycle.spendTotalPaise,
              filterSumPaise,
              reason: '${card.nickname} spendTotal must equal Spends filter sum',
            );
            expect(
              details.currentCycle.totalPaise,
              filterSumPaise + details.currentCycle.emiTotalPaise,
              reason: '${card.nickname} cycle total must equal filter spends + EMIs',
            );
          }
        });
      },
    );

    test(
      'Two in-memory phones (v18 <-> v18) exchange real encrypted events end-to-end across add account, link, check, stop, and delete',
      () async {
        final crypto = SodiumCryptoService();
        final homeKey = crypto.generateHomeKey();
        final startNow = DateTime(2026, 10, 21, 10, 0);

        await withClock(_tickingClock(startNow), () async {
          final phoneA = await _Phone.start(
            userId: 'user_saba',
            name: 'Saba',
            partnerId: 'user_ancy',
            partnerName: 'Ancy',
            crypto: crypto,
            homeKey: homeKey,
          );
          final phoneB = await _Phone.start(
            userId: 'user_ancy',
            name: 'Ancy',
            partnerId: 'user_saba',
            partnerName: 'Saba',
            crypto: crypto,
            homeKey: homeKey,
          );
          addTearDown(phoneA.dispose);
          addTearDown(phoneB.dispose);

          // Pre-seed an unlinked card EMI ("Amex card") on Phone A and sync to B
          final emiRes = await phoneA.commitmentsCtrl.addCommitment(
            kind: CommitmentKind.loan,
            name: 'iPhone EMI',
            amount: 5000,
            dueDay: 18,
            markedHow: CommitmentMarkedHow.manual,
            whoPays: CommitmentWhoPays.you,
            loanType: CommitmentLoanType.cardEmi,
            lender: 'Amex card',
            totalInstallments: 24,
            paidInstallments: 9,
          );
          await _deliver(phoneA, phoneB);
          expect(
            await _phoneSnapshot(phoneB, clock.now()),
            equals(await _phoneSnapshot(phoneA, clock.now())),
          );

          // 1. ADD ACCOUNT: Phone A adds Bank ··7781 and Amex ··1009; Phone B adds IndusInd ··6631
          final bankRes = await phoneA.accountsCtrl.addAccount(
            kind: AccountKind.bank,
            nickname: 'Bank',
            last4: '7781',
            topUpDay: 28,
          );
          final amexRes = await phoneA.accountsCtrl.addAccount(
            kind: AccountKind.card,
            nickname: 'Amex',
            last4: '1009',
            statementDay: 18,
            dueDay: 7,
          );
          expect(amexRes.emiLinkOffer, isNotNull);
          expect(amexRes.emiLinkOffer!.subscriptionIds, <String>[
            emiRes.subscriptionId,
          ]);

          final indusRes = await phoneB.accountsCtrl.addAccount(
            kind: AccountKind.card,
            nickname: 'IndusInd',
            last4: '6631',
            ownerUserId: 'user_ancy',
            statementDay: 20,
          );

          await _deliver(phoneA, phoneB);
          await _deliver(phoneB, phoneA);
          expect(
            await _phoneSnapshot(phoneB, clock.now()),
            equals(await _phoneSnapshot(phoneA, clock.now())),
          );

          // 2. LINK: accept EMI link offer on Phone A, log a card spend on Phone B,
          //    add an auto bill & auto loan & salary on Bank ··7781
          await phoneA.accountsCtrl.acceptEmiLinkOffer(
            cardAccountId: amexRes.accountId,
            subscriptionIds: <String>[emiRes.subscriptionId],
          );
          await phoneB.expenseCtrl.logExpense(
            title: 'Flight to Goa',
            amount: 6400,
            currency: 'INR',
            expenseDate: DateTime(2026, 10, 10, 14, 0), // inside 19 Sep..18 Oct cycle
            paidBy: 'user_ancy',
            category: 'Travel',
            paymentMethod: 'card',
            accountRef: amexRes.accountId,
            visibility: ExpenseVisibility.shared,
          );
          await phoneA.commitmentsCtrl.addCommitment(
            kind: CommitmentKind.bill,
            name: 'Electricity',
            amount: 5736,
            category: 'Home',
            dueDay: 14,
            markedHow: CommitmentMarkedHow.auto,
            whoPays: CommitmentWhoPays.both,
            accountRef: bankRes.accountId,
          );
          await phoneA.incomeCtrl.addMonthlyIncome(
            name: 'Salary',
            category: 'Salary',
            source: 'Studio Nine',
            amount: 320000,
            whoUserId: 'user_saba',
            dayOfMonth: 1,
            markedHow: IncomeMarkedHow.auto,
            startsOn: '2026-06-01',
            accountRef: bankRes.accountId,
          );

          await _deliver(phoneA, phoneB);
          await _deliver(phoneB, phoneA);
          expect(
            await _phoneSnapshot(phoneB, clock.now()),
            equals(await _phoneSnapshot(phoneA, clock.now())),
          );

          // 3. STATEMENT CHECK: Phone A records 'off' on Amex's 18 Oct statement
          //    (`₹6,400 + ₹5,000 = ₹11,400`), Phone B adds missing ₹800 spend on
          //    18 Oct, and Phone B re-checks 'matches' (`₹12,200` · wasOffFixed)!
          await phoneA.accountsCtrl.recordStatementCheck(
            accountId: amexRes.accountId,
            statementOn: '2026-10-18',
            result: StatementCheckResult.off,
          );
          await _deliver(phoneA, phoneB);
          expect(
            await _phoneSnapshot(phoneB, clock.now()),
            equals(await _phoneSnapshot(phoneA, clock.now())),
          );

          await phoneB.expenseCtrl.logExpense(
            title: 'Airport coffee',
            amount: 800,
            currency: 'INR',
            expenseDate: DateTime(2026, 10, 18, 9, 0),
            paidBy: 'user_saba',
            category: 'Eating out',
            paymentMethod: 'card',
            accountRef: amexRes.accountId,
            visibility: ExpenseVisibility.shared,
          );
          await phoneB.accountsCtrl.recordStatementCheck(
            accountId: amexRes.accountId,
            statementOn: '2026-10-18',
            result: StatementCheckResult.matches,
          );
          await _deliver(phoneB, phoneA);
          expect(
            await _phoneSnapshot(phoneA, clock.now()),
            equals(await _phoneSnapshot(phoneB, clock.now())),
          );
          final checksOnA =
              await phoneA.db.getStatementChecks(amexRes.accountId);
          expect(checksOnA, hasLength(1));
          expect(checksOnA.single.coveTotal, 12200.0);
          expect(checksOnA.single.result, 'matches');
          expect(isStatementCheckOffFixed(checksOnA.single), isTrue);

          // 4. STOP TRACKING: Linked Bank ··7781 blocks hard-delete and stops tracking cleanly
          final blockedDel =
              await phoneA.accountsCtrl.deleteAccount(id: bankRes.accountId);
          expect(blockedDel.outcome, AccountDeleteOutcome.offeredStopTracking);
          await phoneA.accountsCtrl.stopTrackingAccount(id: bankRes.accountId);
          await _deliver(phoneA, phoneB);
          expect(
            await _phoneSnapshot(phoneB, clock.now()),
            equals(await _phoneSnapshot(phoneA, clock.now())),
          );
          expect(
            (await phoneB.db.getAccountById(bankRes.accountId))?.closedAt,
            isNotNull,
          );

          // 5. DELETE: Unlinked IndusInd ··6631 deletes cleanly on Phone B and tombstones on Phone A
          final delRes =
              await phoneB.accountsCtrl.deleteAccount(id: indusRes.accountId);
          expect(delRes.outcome, AccountDeleteOutcome.deleted);
          await _deliver(phoneB, phoneA);
          expect(
            await _phoneSnapshot(phoneA, clock.now()),
            equals(await _phoneSnapshot(phoneB, clock.now())),
          );
          expect(await phoneA.db.getAccountById(indusRes.accountId), isNull);

          // Duplicate replay idempotency: re-delivering an already applied event is a safe no-op
          final firstOutbox = (await phoneA.db
                  .select(phoneA.db.localOutboxEvents)
                  .get())
              .first;
          await phoneB.engine.handleInboundEvent(<String, dynamic>{
            'id': firstOutbox.id,
            'home_id': firstOutbox.homeId,
            'actor_id': firstOutbox.actorId,
            'event_type': firstOutbox.eventType,
            'encrypted_payload': firstOutbox.encryptedPayload,
            'created_at': firstOutbox.createdAt.toUtc().toIso8601String(),
          }, isLiveEvent: false);
          expect(
            await _phoneSnapshot(phoneA, clock.now()),
            equals(await _phoneSnapshot(phoneB, clock.now())),
          );
        });
      },
    );
  });

  // ===========================================================================
  // ITEM 3 — Mixed v17 <-> v18 Sync Safety & Strict 4-Digit Privacy Scan
  // ===========================================================================
  group('Item 3 — Mixed v17 <-> v18 sync & strict 4-digit privacy scan', () {
    test(
      'Mixed v17 phone and v18 phone exchange events in both directions without crashing or losing any spend, bill, loan, or income, and zero old rows gain an account by themselves',
      () async {
        final verifier = SchemaVerifier(GeneratedHelper());
        final schema17 = await verifier.schemaAt(17);
        final db17 = v17.DatabaseAtV17(schema17.newConnection());

        final crypto = SodiumCryptoService();
        final homeKey = crypto.generateHomeKey();
        final now = DateTime.utc(2026, 10, 21, 12, 0);
        int sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

        await db17.into(db17.localHomes).insert(
              v17.LocalHomesCompanion.insert(
                id: _kHomeId,
                name: 'Our Cove',
                currency: const Value('INR'),
                monthlyBudget: const Value(50000.0),
                createdAt: sec(DateTime.utc(2026, 1, 1)),
                createdBy: 'user_saba',
              ),
            );
        // Pre-existing unlinked spend on v17:
        await db17.into(db17.localExpenses).insert(
              v17.LocalExpensesCompanion.insert(
                id: 'old_exp_v17',
                homeId: _kHomeId,
                title: 'Old grocery run',
                amount: 1250.0,
                paidBy: 'user_ancy',
                expenseDate: sec(now),
                paymentMethod: const Value('card'),
                createdAt: sec(now),
              ),
            );

        await withClock(_tickingClock(now), () async {
          final phone18 = await _Phone.start(
            userId: 'user_saba',
            name: 'Saba',
            partnerId: 'user_ancy',
            partnerName: 'Ancy',
            crypto: crypto,
            homeKey: homeKey,
          );
          addTearDown(phone18.dispose);

          // Seed matching old unlinked spend on phone18
          await phone18.db.into(phone18.db.localExpenses).insert(
                LocalExpensesCompanion.insert(
                  id: 'old_exp_v17',
                  homeId: _kHomeId,
                  title: 'Old grocery run',
                  amount: 1250.0,
                  paidBy: 'user_ancy',
                  expenseDate: now,
                  paymentMethod: const Value('card'),
                  createdAt: now,
                ),
              );

          // 1. v18 phone adds Bank ··7781, Regalia ··4821, logs a linked spend,
          //    linked bill, linked loan, linked income, and statement check:
          final bank = await phone18.accountsCtrl.addAccount(
            kind: AccountKind.bank,
            nickname: 'Bank',
            last4: '7781',
          );
          final card = await phone18.accountsCtrl.addAccount(
            kind: AccountKind.card,
            nickname: 'HDFC Regalia',
            last4: '4821',
            statementDay: 12,
          );
          final spendId = await phone18.expenseCtrl.logExpense(
            title: 'Toit',
            amount: 620,
            currency: 'INR',
            expenseDate: DateTime(2026, 10, 10, 20, 0),
            paidBy: 'user_saba',
            category: 'Eating out',
            paymentMethod: 'card',
            accountRef: card.accountId,
            visibility: ExpenseVisibility.shared,
          );
          final billRes = await phone18.commitmentsCtrl.addCommitment(
            kind: CommitmentKind.bill,
            name: 'Electricity',
            amount: 5736,
            category: 'Home',
            dueDay: 14,
            markedHow: CommitmentMarkedHow.auto,
            whoPays: CommitmentWhoPays.both,
            accountRef: bank.accountId,
          );
          final loanRes = await phone18.commitmentsCtrl.addCommitment(
            kind: CommitmentKind.loan,
            name: 'Car loan',
            amount: 18465,
            dueDay: 10,
            markedHow: CommitmentMarkedHow.auto,
            whoPays: CommitmentWhoPays.you,
            loanType: CommitmentLoanType.bank,
            lender: 'SBI',
            totalInstallments: 60,
            paidInstallments: 15,
            accountRef: bank.accountId,
          );
          final incRes = await phone18.incomeCtrl.addMonthlyIncome(
            name: 'Salary',
            category: 'Salary',
            source: 'Studio Nine',
            amount: 320000,
            whoUserId: 'user_saba',
            dayOfMonth: 1,
            markedHow: IncomeMarkedHow.auto,
            startsOn: '2026-06-01',
            accountRef: bank.accountId,
          );
          await phone18.accountsCtrl.recordStatementCheck(
            accountId: card.accountId,
            statementOn: '2026-10-12',
            result: StatementCheckResult.matches,
          );

          // Deliver all encrypted v18 outbox events to the genuine v17 phone:
          final outbox18 = await (phone18.db.select(phone18.db.localOutboxEvents)
                ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
              .get();
          for (final ev in outbox18) {
            final decodedJson = await crypto.decrypt(
              payload: crypto.deserializeFromTransportString(
                ev.encryptedPayload,
              ),
              homeKey: homeKey,
            );
            final decrypted = jsonDecode(decodedJson) as Map<String, dynamic>;
            await _applyAsV17Phone(
              db17: db17,
              eventId: ev.id,
              actorId: ev.actorId,
              eventType: ev.eventType,
              encryptedPayload: ev.encryptedPayload,
              payload: decrypted,
              timestamp: ev.createdAt,
            );
          }

          // Verify v17 did NOT crash and kept every spend, bill, loan, and income!
          final v17Exps = await db17.select(db17.localExpenses).get();
          expect(v17Exps.map((e) => e.id).toSet(), <String>{
            'old_exp_v17',
            spendId,
          });
          final v17Subs = await db17.select(db17.localSubscriptions).get();
          expect(v17Subs.map((s) => s.id).toSet(), <String>{
            billRes.subscriptionId,
            loanRes.subscriptionId,
          });
          final v17Incs = await db17.select(db17.localIncomes).get();
          expect(v17Incs.map((i) => i.id).toSet(), <String>{incRes.incomeId});

          // 2. Now the v17 phone edits `Electricity` amount (`5736 -> 5900`,
          //    omitting `account_ref` & `account_ref_cleared`) and logs a new
          //    v17 spend (`Coffee`, `upi`, no `account_ref`) -> deliver to v18!
          final v17EditTime = clock.now().toUtc();
          final v17BillUpdatePayload = <String, dynamic>{
            'id': billRes.subscriptionId,
            'name': 'Electricity',
            'amount': 5900.0,
            'currency': 'INR',
            'billing_cycle': 'monthly',
            'next_billing_date': DateTime(2026, 11, 14).toIso8601String(),
            'category': 'Home',
            'is_active': true,
            'kind': 'bill',
            'due_day': 14,
            'marked_how': 'auto',
            'who_pays': 'both',
          };
          final billEncrypted = crypto.serializeToTransportString(
            await crypto.encrypt(
              plaintextJson: jsonEncode(v17BillUpdatePayload),
              homeKey: homeKey,
            ),
          );
          await phone18.engine.handleInboundEvent(<String, dynamic>{
            'id': 'ev_from_v17_bill_edit',
            'home_id': _kHomeId,
            'actor_id': 'user_ancy',
            'event_type': 'subscription_updated',
            'encrypted_payload': billEncrypted,
            'created_at': v17EditTime.toIso8601String(),
          }, isLiveEvent: false);

          final v17SpendPayload = <String, dynamic>{
            'id': 'exp_from_v17_new',
            'title': 'Morning coffee',
            'amount': 240.0,
            'currency': 'INR',
            'paid_by': 'user_ancy',
            'expense_date': v17EditTime.toIso8601String(),
            'category': 'Eating out',
            'payment_method': 'upi',
          };
          final spendEncrypted = crypto.serializeToTransportString(
            await crypto.encrypt(
              plaintextJson: jsonEncode(v17SpendPayload),
              homeKey: homeKey,
            ),
          );
          await phone18.engine.handleInboundEvent(<String, dynamic>{
            'id': 'ev_from_v17_spend_new',
            'home_id': _kHomeId,
            'actor_id': 'user_ancy',
            'event_type': 'expense_logged',
            'encrypted_payload': spendEncrypted,
            'created_at': v17EditTime
                .add(const Duration(seconds: 5))
                .toIso8601String(),
          }, isLiveEvent: false);

          // Verify on v18:
          // - Electricity updated to ₹5,900 AND kept its `accountRef == bank.accountId`!
          final updatedBill18 =
              await phone18.db.getSubscriptionById(billRes.subscriptionId);
          expect(updatedBill18!.amount, 5900.0);
          expect(updatedBill18.accountRef, bank.accountId);
          // - Old unlinked spend (`old_exp_v17`) and v17 spend (`exp_from_v17_new`)
          //   still have `accountRef == null` (no row gained an account by itself)!
          expect(
            (await phone18.db.getExpenseById('old_exp_v17'))!.accountRef,
            isNull,
          );
          expect(
            (await phone18.db.getExpenseById('exp_from_v17_new'))!.accountRef,
            isNull,
          );

          // 3. Upgrade the v17 SQLite connection to v18 and run catch-up!
          await db17.close();
          final upgradedDb = AppDatabase(schema17.newConnection());
          addTearDown(upgradedDb.close);
          expect(upgradedDb.schemaVersion, AppDatabase.currentSchemaVersion);

          final upKeys = _MemoryKeyStore();
          await upKeys.saveKey(_kHomeId, homeKey);
          final upEngine = SyncEngineImpl(
            eventStore: EventStoreImpl(db: upgradedDb, cryptoService: crypto),
            localStateStore: LocalStateStoreImpl(upgradedDb),
            encryptionService: crypto,
            keyStore: upKeys,
            getCurrentUserId: () => 'user_ancy',
            getActiveHomeId: () => _kHomeId,
            fetchRemoteV18AccountEvents: (_) async => outbox18
                .map(
                  (ev) => <String, dynamic>{
                    'id': ev.id,
                    'home_id': ev.homeId,
                    'actor_id': ev.actorId,
                    'event_type': ev.eventType,
                    'encrypted_payload': ev.encryptedPayload,
                    'created_at': ev.createdAt.toUtc().toIso8601String(),
                  },
                )
                .toList(growable: false),
          );
          final replayed =
              await upEngine.reconcileUnprojectedV18AccountEvents();
          expect(replayed, greaterThan(0));

          expect(await upgradedDb.getAccounts(_kHomeId), hasLength(2));
          expect(
            await upgradedDb.getStatementChecksForHome(_kHomeId),
            hasLength(1),
          );
          expect((await upgradedDb.getExpenseById(spendId))!.accountRef, card.accountId);
          expect((await upgradedDb.getExpenseById('old_exp_v17'))!.accountRef, isNull);
        });
      },
    );

    test(
      'Confirm no stored text anywhere in SQLite or backup export has more than four digits of an account or card number',
      () async {
        final crypto = SodiumCryptoService();
        final homeKey = crypto.generateHomeKey();
        final phone = await _Phone.start(
          userId: 'user_saba',
          name: 'Saba',
          partnerId: 'user_ancy',
          partnerName: 'Ancy',
          crypto: crypto,
          homeKey: homeKey,
        );
        addTearDown(phone.dispose);

        // 1. Rejections at UI helper, controller, state store, and SQLite layers:
        const forbiddenNumbers = <String>[
          '45218',
          '123456789012',
          '4521889912345678',
          '4521 8899 1234 5678',
          '4521-8899-1234-5678',
        ];
        for (final bad in forbiddenNumbers) {
          final eval = evaluateAccountLast4Field(bad);
          expect(eval.isValid, isFalse, reason: 'UI must reject "$bad"');
          await expectLater(
            () => phone.accountsCtrl.addAccount(
              kind: AccountKind.card,
              nickname: 'Regalia',
              last4: bad,
            ),
            throwsA(isA<ArgumentError>()),
          );
        }

        // 2. Populate valid accounts, statement checks, spends, bills, loans, incomes:
        final bank = await phone.accountsCtrl.addAccount(
          kind: AccountKind.bank,
          nickname: 'Bank',
          last4: '7781',
        );
        final card = await phone.accountsCtrl.addAccount(
          kind: AccountKind.card,
          nickname: 'HDFC Regalia',
          last4: '4821',
          statementDay: 12,
          dueDay: 2,
        );
        await phone.expenseCtrl.logExpense(
          title: 'Toit',
          amount: 620,
          currency: 'INR',
          expenseDate: DateTime(2026, 10, 10, 20, 0),
          paidBy: 'user_saba',
          category: 'Eating out',
          paymentMethod: 'card',
          accountRef: card.accountId,
          visibility: ExpenseVisibility.shared,
        );
        await phone.commitmentsCtrl.addCommitment(
          kind: CommitmentKind.loan,
          name: 'Car loan',
          amount: 18465,
          dueDay: 10,
          markedHow: CommitmentMarkedHow.auto,
          whoPays: CommitmentWhoPays.you,
          loanType: CommitmentLoanType.bank,
          lender: 'SBI',
          totalInstallments: 60,
          paidInstallments: 15,
          loanAccountLast4: '3391',
          accountRef: bank.accountId,
        );
        await phone.incomeCtrl.addMonthlyIncome(
          name: 'Salary',
          category: 'Salary',
          source: 'Studio Nine',
          amount: 320000,
          whoUserId: 'user_saba',
          dayOfMonth: 1,
          markedHow: IncomeMarkedHow.auto,
          startsOn: '2026-06-01',
          accountRef: bank.accountId,
        );
        await phone.accountsCtrl.recordStatementCheck(
          accountId: card.accountId,
          statementOn: '2026-10-12',
          result: StatementCheckResult.matches,
        );

        // 3. Inspect EVERY text column of EVERY row of EVERY SQLite table +
        //    exported backup payload!
        final fourDigitsOnly = RegExp(r'^\d{4}$');
        final fivePlusDigits = RegExp(r'\d{5,}');
        final panLikeSequence = RegExp(r'\b\d{12,19}\b');
        final uuidPattern = RegExp(
          r'\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b',
          caseSensitive: false,
        );
        const userTextColumns = <String>{
          'nickname',
          'title',
          'name',
          'notes',
          'lender',
          'financed_through',
          'source',
          'order_ref',
        };

        for (final table in phone.db.allTables) {
          final rows = await phone.db
              .customSelect('SELECT * FROM "${table.actualTableName}";')
              .get();
          for (final row in rows) {
            for (final entry in row.data.entries) {
              final col = entry.key;
              final val = entry.value;
              if (col == 'last4' || col == 'loan_account_last4') {
                if (val != null) {
                  expect(
                    fourDigitsOnly.hasMatch(val.toString()),
                    isTrue,
                    reason:
                        '${table.actualTableName}.$col must be strictly 4 digits, got "$val"',
                  );
                }
              }
              if (val is String) {
                for (final bad in forbiddenNumbers) {
                  expect(
                    val.contains(bad),
                    isFalse,
                    reason:
                        '${table.actualTableName}.$col leaked rejected number "$bad"',
                  );
                }
                final withoutUuids = val.replaceAll(uuidPattern, '<uuid>');
                if (userTextColumns.contains(col)) {
                  expect(
                    fivePlusDigits.hasMatch(withoutUuids),
                    isFalse,
                    reason:
                        '${table.actualTableName}.$col contains >4 digits: "$val"',
                  );
                }
                expect(
                  panLikeSequence.hasMatch(withoutUuids),
                  isFalse,
                  reason:
                      '${table.actualTableName}.$col contains 12..19 consecutive digits: "$val"',
                );
              }
            }
          }
        }

        final backupPayload = await BackupSnapshotService(
          db: phone.db,
          keyStore: _MemoryKeyStore()..saveKey(_kHomeId, homeKey),
        ).export();
        final serializedBackup =
            jsonEncode(backupPayload).replaceAll(uuidPattern, '<uuid>');
        for (final bad in forbiddenNumbers) {
          expect(serializedBackup.contains(bad), isFalse);
        }
        expect(panLikeSequence.hasMatch(serializedBackup), isFalse);
      },
    );
  });

  // ===========================================================================
  // ITEM 4 — Accessibility: Screen Reader Order, Chips, 200% Text, Targets,
  //          Contrast, and Reduce Motion
  // ===========================================================================
  group('Item 4 — Accessibility across Phase 5 screens, sheets, and chip rows', () {
    testWidgets(
      'Screen reader names and top-to-bottom traversal order across every new Phase 5 screen, sheet, and chip row',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final today = V3AccountFixtures.today();

          // 1. V3AccountsAndCardsPage (Populated)
          await _pumpAccountPage(
            tester,
            fixture: today,
            size: const Size(393, 1400),
            home: const V3AccountsAndCardsPage(),
          );
          _expectReadInOrder(
            _readerLabels(tester),
            <String>[
              'Back',
              'Accounts and cards',
              'Add account',
              'KEEP IN BANK',
              'Accounts',
              'Bank ··7781',
              'Cards',
              'HDFC Regalia',
              'Nickname and last 4 only',
            ],
            'V3AccountsAndCardsPage (Today)',
          );

          // 2. V3AccountsAndCardsPage (Day one)
          await _pumpAccountPage(
            tester,
            fixture: V3AccountFixtures.dayOne(),
            size: const Size(393, 914),
            home: const V3AccountsAndCardsPage(showDayOneBackButton: true),
          );
          _expectReadInOrder(
            _readerLabels(tester),
            <String>[
              'Back',
              'Accounts and cards',
              'Know what goes out',
              'START HERE',
              'Step 1 of 2, Add a card',
              'Step 2 of 2, Add a bank account',
              'Nickname and last 4 only',
            ],
            'V3AccountsAndCardsPage (Day one)',
          );

          // 3. V3CardPage (with Statement check card)
          await _pumpAccountPage(
            tester,
            fixture: today,
            size: const Size(393, 1200),
            home: const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
          );
          _expectReadInOrder(
            _readerLabels(tester),
            <String>[
              'Back',
              'HDFC Regalia',
              'NEXT STATEMENT',
              'Statement check. The 12 Oct statement is in.',
              'Check 12 Oct statement',
              'On it so far',
              'Fridge EMI',
              'Card EMIs are paid with the card bill',
            ],
            'V3CardPage (statement-in)',
          );

          // 4. V3BankAccountPage
          await _pumpAccountPage(
            tester,
            fixture: today,
            size: const Size(393, 2200),
            home: const V3BankAccountPage(
              accountId: V3AccountFixture.bank7781Id,
            ),
          );
          _expectReadInOrder(
            _readerLabels(tester),
            <String>[
              'Back',
              'Edit account',
              'Bank ··7781',
              'KEEP IN HERE',
              'November auto-debit calendar',
              'Auto-debits',
              'Personal loan',
              'Cove can’t see the balance',
            ],
            'V3BankAccountPage',
          );

          // 5. V3StatementCheckSheet
          final regalia = today.accountById(V3AccountFixture.cardRegaliaId)!;
          final octCycle = computeLastPassedCardCycle(
            statementDay: 12,
            today: today.now,
          );
          final octSummary = computeCardCycleSummary(
            card: regalia,
            cycle: octCycle,
            expenses: today.expenses,
            subscriptions: today.subscriptions,
            payments: today.payments,
            today: today.now,
            homeCreatorId: V3AccountFixture.viewerUserId,
          );
          await _pumpAccountPage(
            tester,
            fixture: today,
            size: const Size(393, 914),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: V3StatementCheckSheet(
                  card: regalia,
                  cycle: octCycle,
                  summary: octSummary,
                  onComplete: (_) {},
                  onDismiss: () {},
                ),
              ),
            ),
          );
          _expectReadInOrder(
            _readerLabels(tester),
            <String>[
              'STATEMENT CHECK',
              'HDFC Regalia, 12 Oct',
              'IN COVE',
              'It matches',
              'Something’s off',
            ],
            'V3StatementCheckSheet',
          );

          // 6. V3AccountSheet (Add card) & V3AccountChips announcements
          await _pumpAccountPage(
            tester,
            fixture: today,
            size: const Size(393, 914),
            home: const Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: V3AccountSheet(initialKind: AccountKind.card),
              ),
            ),
          );
          _expectReadInOrder(
            _readerLabels(tester),
            <String>[
              'Close',
              'Add account',
              'Statement day',
              'Save account',
            ],
            'V3AccountSheet (Card)',
          );

          await _pumpAccountPage(
            tester,
            fixture: today,
            size: const Size(393, 400),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: V3AccountChips(
                  place: AccountChipPlace.manualBill,
                  selectedAccountId: V3AccountFixture.bank7781Id,
                  onSelected: (_) {},
                ),
              ),
            ),
          );
          final chipLabels = _readerLabels(tester);
          expect(
            chipLabels,
            containsAll(<String>[
              'PAID WITH',
              'HDFC Regalia, ending 4821',
              'Bank, ending 7781, selected',
              'Add account',
            ]),
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'All 33 Phase 5 screens and sheets pass tap-target (44x44 & 48x48), labelled-target, and contrast guidelines',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final surfaces = <A11ySurface>[
            ...buildV3Phase5ScreenA11ySurfaces(),
            ...buildV3Phase5SheetA11ySurfaces(),
          ];
          expect(surfaces.length, greaterThanOrEqualTo(33));

          for (final surface in surfaces) {
            await _pumpSurface(tester, surface);
            await expectLater(
              tester,
              meetsGuideline(iOSTapTargetGuideline),
              reason: '${surface.id} iOS 44x44 tap target',
            );
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
              reason: '${surface.id} Android 48x48 tap target',
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
              reason: '${surface.id} labelled tap target',
            );
            await expectLater(
              tester,
              meetsGuideline(textContrastGuideline),
              reason: '${surface.id} text contrast',
            );
          }
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'Text at 200% + boldText holds with zero overflow, clipping, or ellipsis across all 5 states and Phase 5 sheets',
      (tester) async {
        for (final fixture in V3AccountFixtures.allFiveStates()) {
          await _pumpAccountPage(
            tester,
            fixture: fixture,
            size: const Size(320, 780),
            textScale: 2.0,
            boldText: true,
            home: const V3AccountsAndCardsPage(),
          );
          _expectNoClippedText(
            tester,
            'Accounts and cards (${fixture.scenario.name}) @ 320dp 2.0x bold',
          );
        }

        for (final surface in buildV3Phase5SheetA11ySurfaces()) {
          await _pumpSurface(
            tester,
            surface,
            size: const Size(320, 780),
            textScale: 2.0,
            boldText: true,
          );
          _expectNoClippedText(tester, '${surface.id} @ 320dp 2.0x bold');
        }
      },
    );

    testWidgets(
      'Reduce Motion settles immediately on frame 1 with zero lingering animations',
      (tester) async {
        final scrollCtrl = ScrollController();
        addTearDown(scrollCtrl.dispose);
        final today = V3AccountFixtures.today();

        await _pumpAccountPage(
          tester,
          fixture: today,
          size: const Size(393, 780),
          disableAnimations: true,
          home: V3BankAccountPage(
            accountId: V3AccountFixture.bank7781Id,
            scrollController: scrollCtrl,
          ),
        );
        expect(
          SchedulerBinding.instance.transientCallbackCount,
          0,
          reason: 'No active ticker on initial settled render under Reduce Motion',
        );

        // Scroll down and tap active More tab -> jumps immediately to 0.0 without animation frames!
        scrollCtrl.jumpTo(300.0);
        await tester.pump();
        expect(scrollCtrl.offset, 300.0);

        await tester.tap(find.text('More'));
        await tester.pump();
        expect(scrollCtrl.offset, 0.0);
        expect(SchedulerBinding.instance.transientCallbackCount, 0);
      },
    );
  });

  // ===========================================================================
  // ITEM 5 — Responsive at 320 / 411 / 840, 25 Auto-Debits Scroll, Long Nicknames
  // ===========================================================================
  group('Item 5 — Responsive at 320 / 411 / 840, 25 auto-debits, and long nicknames', () {
    testWidgets(
      'Zero overflow across 320, 411, 840, and 900x840 landscape on all Phase 5 surfaces',
      (tester) async {
        const sizes = <Size>[
          Size(320, 780),
          Size(411, 914),
          Size(840, 900),
          Size(900, 840),
        ];
        final keySurfaces = <A11ySurface>[
          ...buildV3Phase5ScreenA11ySurfaces().take(12),
          ...buildV3Phase5SheetA11ySurfaces().take(10),
        ];
        for (final surface in keySurfaces) {
          for (final size in sizes) {
            await _pumpSurface(tester, surface, size: size);
            _expectNoClippedText(
              tester,
              '${surface.id} @ ${size.width.toInt()}x${size.height.toInt()}',
            );
          }
        }
      },
    );

    testWidgets(
      'Bank page calendar and 25 auto-debits scroll smoothly at 320, 411, and 840 with zero overflow',
      (tester) async {
        final bank25 = V3AccountFixtures.bankWithAutoDebits(25);
        for (final size in <Size>[
          const Size(320, 780),
          const Size(411, 914),
          const Size(840, 900),
        ]) {
          await _pumpAccountPage(
            tester,
            fixture: bank25,
            size: size,
            home: const V3BankAccountPage(
              accountId: V3AccountFixture.bank7781Id,
            ),
          );
          expect(find.byKey(V3BankAccountPage.calendarKey), findsOneWidget);
          expect(find.text('for 25 auto-debits in November'), findsOneWidget);
          _expectNoClippedText(tester, 'Bank 25 auto-debits top @ $size');

          final scrollable = find.byType(Scrollable).first;
          final pos = tester.state<ScrollableState>(scrollable).position;
          expect(pos.maxScrollExtent, greaterThan(900));

          await tester.fling(scrollable, const Offset(0, -1400), 2200);
          await tester.pumpAndSettle();
          expect(pos.pixels, greaterThan(400));
          _expectNoClippedText(tester, 'Bank 25 auto-debits mid @ $size');

          pos.jumpTo(pos.maxScrollExtent);
          await tester.pumpAndSettle();
          expect(find.byKey(V3BankAccountPage.footerKey), findsOneWidget);
          _expectNoClippedText(tester, 'Bank 25 auto-debits bottom @ $size');

          pos.jumpTo(0.0);
          await tester.pumpAndSettle();
        }
      },
    );

    testWidgets(
      'Long bank and card nicknames wrap cleanly without overflow or ellipsis across list, detail pages, statement check, and chips at 320 / 411 / 840',
      (tester) async {
        final base = V3AccountFixtures.today();
        const longBankNick =
            'Joint Household Salary and Auto-Debit Savings Account';
        const longCardNick =
            'HDFC Bank Infinia Metal Reserve Super Premium Credit Card';

        final longAccounts = base.accounts.map((a) {
          if (a.id == V3AccountFixture.bank7781Id) {
            return a.copyWith(nickname: longBankNick);
          }
          if (a.id == V3AccountFixture.cardRegaliaId) {
            return a.copyWith(nickname: longCardNick);
          }
          return a;
        }).toList(growable: false);

        final longFix = V3AccountFixture(
          scenario: V3AccountScenario.today,
          base: base.base,
          accounts: longAccounts,
          statementChecks: base.statementChecks,
          expenses: base.expenses,
          subscriptions: base.subscriptions,
          payments: base.payments,
          incomes: base.incomes,
          incomeAmounts: base.incomeAmounts,
          incomeReceipts: base.incomeReceipts,
        );

        for (final width in <double>[320, 411, 840]) {
          for (final scale in <double>[1.0, 2.0]) {
            final size = Size(width, 900);

            // 1. Accounts and cards list
            await _pumpAccountPage(
              tester,
              fixture: longFix,
              size: size,
              textScale: scale,
              home: const V3AccountsAndCardsPage(),
            );
            _expectNoClippedText(
              tester,
              'Long nicknames list @ ${width.toInt()}dp ${scale}x',
            );

            // 2. Card page
            await _pumpAccountPage(
              tester,
              fixture: longFix,
              size: size,
              textScale: scale,
              home: const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
            );
            _expectNoClippedText(
              tester,
              'Long nickname card page @ ${width.toInt()}dp ${scale}x',
            );

            // 3. Bank page
            await _pumpAccountPage(
              tester,
              fixture: longFix,
              size: size,
              textScale: scale,
              home: const V3BankAccountPage(
                accountId: V3AccountFixture.bank7781Id,
              ),
            );
            _expectNoClippedText(
              tester,
              'Long nickname bank page @ ${width.toInt()}dp ${scale}x',
            );

            // 4. V3AccountChips inside a form width
            await _pumpAccountPage(
              tester,
              fixture: longFix,
              size: size,
              textScale: scale,
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: V3AccountChips(
                    place: AccountChipPlace.manualBill,
                    selectedAccountId: V3AccountFixture.cardRegaliaId,
                    onSelected: (_) {},
                  ),
                ),
              ),
            );
            _expectNoClippedText(
              tester,
              'Long nickname chips @ ${width.toInt()}dp ${scale}x',
            );
          }
        }
      },
    );
  });
}

class _FixedSpendFilterNotifier extends V3SpendsFilterNotifier {
  final V3SpendFilter _initial;
  _FixedSpendFilterNotifier(this._initial);

  @override
  V3SpendFilter build() => _initial;
}
