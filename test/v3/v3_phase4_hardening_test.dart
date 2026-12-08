// Phase 4 hardening suite (V3.4l items 1, 2, 4, 5):
// 1. The five states (Today, Day one, Missed a payment, Over budget, Month end)
//    for Bills, Loans and All loans: a fixture per state opens the page and
//    checks the visible words and numbers.
// 2. Numbers agree across Home, Money, Bills, Loans, All loans, Income and the
//    report in every state; two phones (two in-memory databases, two sync
//    engines, real encrypted events) agree after add, mark paid, undo, close
//    early and delete; a v16 phone and a v17 phone exchange events without
//    losing a bill or an EMI.
// 4. Accessibility on every Phase 4 screen and sheet: screen reader names and
//    order, text at 200%, tap targets of 44 by 44, Reduce Motion.
// 5. Responsive at 320, 411 and 840: no overflow; All loans with 40 loans; the
//    payoff curve labels do not collide at 320.
import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/charts/v3_loans_payoff_curve.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/reports/report_providers.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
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
import '../a11y/v3_phase4_a11y_surfaces.dart';
import '../drift/generated/schema.dart';
import '../drift/generated/schema_v16.dart' as v16;
import '../golden/golden_harness.dart';
import 'item_sheet_harness.dart';

// =============================================================================
// Helpers
// =============================================================================

/// Every paragraph the page draws, as plain text (a set: the same words can be
/// painted twice by a label and its semantics).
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
  final missing = expected.where((e) => !words.contains(e)).toList();
  expect(
    missing,
    isEmpty,
    reason: 'Missing on $where: $missing\nVisible: ${words.toList()}',
  );
}

void _expectNoWords(Set<String> words, List<String> unexpected, String where) {
  final present = unexpected.where(words.contains).toList();
  expect(present, isEmpty, reason: 'Should not be on $where: $present');
}

/// Rule 1 of the copy rules: no long dashes, and none of the banned words.
void _expectCopyRules(Set<String> words, String where) {
  final banned = <RegExp>[
    RegExp(r'\bgoing out\b', caseSensitive: false),
    RegExp(r'\bcame in\b', caseSensitive: false),
    RegExp(r'\bwent out\b', caseSensitive: false),
    RegExp(r'\bkept\b', caseSensitive: false),
    RegExp(r'\bfixed costs\b', caseSensitive: false),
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

Future<void> _pump(
  WidgetTester tester, {
  required V3CommitmentFixture fixture,
  required Widget home,
  Size size = const Size(393, 3600),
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

const _homeLoansAll = V3AllLoansPage(isDebugBuildOverride: false);

// =============================================================================
// Accessibility and responsive helpers
// =============================================================================

/// Every labelled node the screen reader would visit, in traversal order.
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

List<String> _readerLabels(WidgetTester tester) => _traversal(
  tester,
).map((n) => n.label.trim()).where((l) => l.isNotEmpty).toList(growable: false);

/// [expected] must all appear in [labels], each one after the one before.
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

/// Pumps one of the Phase 4 accessibility surfaces at [size] and [textScale].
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

/// [count] running loans: the 19 of the Today fixture, then copies of them.
V3CommitmentFixture _fixtureWithLoans(int count) =>
    V3CommitmentFixtures.heavyHousehold(
      loans: count,
      bills: 22,
      historyMonths: 12,
    );

// =============================================================================
// Two phones: two in-memory databases, two sync engines, real encrypted events
// =============================================================================

const String _kHomeId = 'home_1';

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

Future<void> _seedPhoneHome(AppDatabase db) async {
  await db
      .into(db.localHomes)
      .insertOnConflictUpdate(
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

/// One v17 phone: its own database, key store, engine and container.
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
        authProvider.overrideWith(
          () => _PhoneAuth(
            CoveUser(id: userId, email: '$userId@cove.app', displayName: name),
          ),
        ),
      ],
    );
    return _Phone._(userId, db, engine, container);
  }

  CommitmentsController get ctrl =>
      container.read(commitmentsControllerProvider);

  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }
}

/// Sends every event [from] has queued and not yet sent to [to], the way the
/// relay would hand them over (encrypted, one by one, in order).
Future<int> _deliver(_Phone from, _Phone to) async {
  final rows = await (from.db.select(
    from.db.localOutboxEvents,
  )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();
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

Future<List<Map<String, Object?>>> _subsView(AppDatabase db) async {
  final rows = await (db.select(
    db.localSubscriptions,
  )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
  return rows
      .map(
        (s) => <String, Object?>{
          'id': s.id,
          'name': s.name,
          'amount': s.amount,
          'kind': s.kind,
          'loanType': s.loanType,
          'lender': s.lender,
          'dueDay': s.dueDay,
          'markedHow': s.markedHow,
          'whoPays': s.whoPays,
          'next': s.nextBillingDate.millisecondsSinceEpoch,
          'isActive': s.isActive,
          'total': s.totalInstallments,
          'paid': s.paidInstallments,
          'firstEmi': s.firstEmiMonth,
          'closedAt': s.closedAt?.millisecondsSinceEpoch,
          'closedHow': s.closedHow,
        },
      )
      .toList();
}

Future<List<Map<String, Object?>>> _paymentsView(AppDatabase db) async {
  final rows = await db.getCommitmentPaymentsForHome(_kHomeId);
  final out = rows
      .map(
        (p) => <String, Object?>{
          'sub': p.subscriptionId,
          'dueOn': p.dueOn,
          'state': p.state,
          'paidOn': p.paidOn,
          'amount': p.amount,
          'source': p.source,
        },
      )
      .toList();
  out.sort(
    (a, b) => '${a['sub']}${a['dueOn']}'.compareTo('${b['sub']}${b['dueOn']}'),
  );
  return out;
}

/// Both phones hold the same bills, loans and payments, and the Phase 4 maths
/// give the same answer on each.
Future<void> _expectPhonesAgree(_Phone a, _Phone b, String step) async {
  expect(
    await _subsView(b.db),
    equals(await _subsView(a.db)),
    reason: '$step: commitments differ',
  );
  expect(
    await _paymentsView(b.db),
    equals(await _paymentsView(a.db)),
    reason: '$step: payments differ',
  );
  final now = clock.now();
  Future<List<Object>> maths(_Phone p) async {
    final subs = await p.db.select(p.db.localSubscriptions).get();
    final payments = await p.db.getCommitmentPaymentsForHome(_kHomeId);
    final bills = computeBillsOverview(
      subscriptions: subs,
      payments: payments,
      month: formatCommitmentMonthKey(now),
      now: now,
      homeCreatorId: 'user_saba',
    );
    final loans = computeLoansOverview(
      subscriptions: subs,
      payments: payments,
      now: now,
      regularPay: 300000,
      viewerLabel: 'You',
      partnerLabel: 'Ancy',
      homeCreatorId: 'user_saba',
    );
    return <Object>[
      bills.totalThisMonth,
      bills.leftThisMonth,
      loans.monthlyEmis,
      loans.activeLoanCount,
      loans.maxEmisLeft,
      loans.leftToPay,
      loans.loanFreeMonth ?? 'none',
    ];
  }

  expect(
    await maths(b),
    equals(await maths(a)),
    reason: '$step: the numbers differ',
  );
}

/// A clock that moves on 30 seconds every time it is read, so each event has a
/// later time than the one before.
Clock _tickingClock(DateTime start) {
  var t = start;
  return Clock(() {
    t = t.add(const Duration(seconds: 30));
    return t;
  });
}

/// A schema v16 phone receiving a relay event: it keeps only the v2 columns and
/// ignores every event type it does not know (`commitment_payment_*`), exactly
/// as the v16 build does. (An old build cannot run inside a test, so this
/// mirrors its projection code.)
Future<void> _applyAsV16Phone({
  required v16.DatabaseAtV16 db16,
  required String eventId,
  required String eventType,
  required Map<String, dynamic> payload,
  required DateTime timestamp,
}) async {
  final applied = await (db16.select(
    db16.localAppliedEvents,
  )..where((t) => t.id.equals(eventId))).getSingleOrNull();
  if (applied != null) return;
  final tombstoned = (await db16.select(db16.localDeletedTombstones).get())
      .map((t) => t.id)
      .toSet();
  int sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
  switch (eventType) {
    case 'subscription_added':
    case 'subscription_updated':
      final subId = payload['id'] as String?;
      if (subId == null || tombstoned.contains(subId)) break;
      final next =
          DateTime.tryParse(payload['next_billing_date']?.toString() ?? '') ??
          timestamp;
      final endRaw = payload['end_date']?.toString();
      final end = endRaw == null ? null : DateTime.tryParse(endRaw);
      await db16
          .into(db16.localSubscriptions)
          .insertOnConflictUpdate(
            v16.LocalSubscriptionsCompanion.insert(
              id: subId,
              homeId: _kHomeId,
              name: (payload['name'] as String?) ?? 'Subscription',
              amount: (payload['amount'] as num?)?.toDouble() ?? 0.0,
              currency: Value((payload['currency'] as String?) ?? 'INR'),
              billingCycle: Value(
                (payload['billing_cycle'] as String?) ?? 'monthly',
              ),
              nextBillingDate: sec(next),
              category: Value(payload['category'] as String?),
              isActive: Value((payload['is_active'] as bool? ?? true) ? 1 : 0),
              isPrivate: const Value(0),
              createdBy: Value(payload['created_by'] as String?),
              createdAt: sec(timestamp),
              endDate: Value(end == null ? null : sec(end)),
              paidBy: Value(payload['paid_by'] as String?),
              financedThrough: Value(payload['financed_through'] as String?),
              totalInstallments: Value(payload['total_installments'] as int?),
              paidInstallments: Value(payload['paid_installments'] as int?),
            ),
          );
    case 'subscription_deleted':
      final subId = payload['id'] as String?;
      if (subId != null) {
        await db16
            .into(db16.localDeletedTombstones)
            .insertOnConflictUpdate(
              v16.LocalDeletedTombstonesCompanion.insert(
                id: subId,
                entityType: 'subscription',
                deletedAt: sec(timestamp),
              ),
            );
        await (db16.delete(
          db16.localSubscriptions,
        )..where((t) => t.id.equals(subId))).go();
      }
    default:
      break;
  }
  await db16
      .into(db16.localAppliedEvents)
      .insertOnConflictUpdate(
        v16.LocalAppliedEventsCompanion.insert(
          id: eventId,
          appliedAt: sec(timestamp),
        ),
      );
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  // ===========================================================================
  // ITEM 1: the five states, end to end, for Bills and Loans
  // ===========================================================================
  group('V3.4l item 1: five states for Bills and Loans', () {
    testWidgets('Today (Wed 21 Oct): Bills, Loans, All loans', (tester) async {
      final f = V3CommitmentFixtures.today();

      await _pump(tester, fixture: f, home: const V3BillsPage());
      var w = _words(tester);
      _expectWords(w, <String>[
        'Bills',
        '₹1,45,907 a month',
        'All',
        'Monthly bills',
        'Subscriptions',
        'LEFT IN OCTOBER',
        '1 OF 22 TO GO',
        '₹3,600',
        'Car insurance tomorrow, then October is done.',
        '21 of 22 paid',
        'Car insurance, tomorrow',
        'Still using Cult gym?',
        'Keep it',
        'Cancel it',
        'Still to go',
        '22 OCT · TOMORROW',
        'Car insurance',
        'Paid in October',
        '₹1,42,307',
      ], 'Bills, Today');
      _expectCopyRules(w, 'Bills, Today');

      await _pump(tester, fixture: f, home: const V3LoansPage());
      w = _words(tester);
      _expectWords(w, <String>[
        'Loans',
        'LEFT TO PAY',
        'All loans',
        '₹23,28,098',
        'Loan-free · Aug ’29',
        'Every month',
        '₹1.39L',
        'Paid back',
        '47%',
        'WHO PAYS THE EMIS, A MONTH',
        '82%',
        '18%',
        'LOAN-FREE IN',
        'Aug ’29',
        'Wedding loan ends last. 34 EMIs to go.',
        'Your plan',
        'Smallest first',
        'AC instalment closes first, Dec ’26.',
        'Costliest first',
        'Least interest. Add each loan’s rate to see it.',
        'Mar ’28',
        '17 months sooner',
        'PAY A BIT MORE',
        'Coming up',
        'AC instalment',
        'Wedding loan',
      ], 'Loans, Today');
      _expectNoWords(w, <String>[
        'Missed ₹25,201 for Wedding loan',
      ], 'Loans, Today');
      _expectCopyRules(w, 'Loans, Today');

      // Loans leads to All loans.
      await tester.tap(find.byKey(V3LoansPage.allLoansButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3AllLoansPage.pageKey), findsOneWidget);
      w = _words(tester);
      _expectWords(w, <String>[
        'All loans',
        'EVERY MONTH',
        '19 RUNNING',
        '₹1,39,310',
        '27% of your pay. Free of them all in Aug 2029. ₹23.3L left to pay.',
        'Want more in hand each month?',
        'Close early',
        'By who',
        'Ends first',
        'Biggest',
        'You · 16',
        '₹1,14,100 a month',
        'Ancy · 3',
        '₹25,210 a month',
        'Wedding loan',
        '34 left',
      ], 'All loans, Today');
      _expectCopyRules(w, 'All loans, Today');
    });

    testWidgets('Day one (Mon 1 Jun): Bills and Loans show a start, no amounts', (
      tester,
    ) async {
      final f = V3CommitmentFixtures.dayOne();

      await _pump(tester, fixture: f, home: const V3BillsPage());
      var w = _words(tester);
      _expectWords(w, <String>[
        'Bills',
        'Every bill, never late',
        'Add them once. Cove reminds you before each one.',
        'START HERE',
        'Add a monthly bill',
        'Rent, the cook, house help, Wi-Fi.',
        'Add a subscription',
        'Netflix, Spotify, the gym.',
        'Bills stay out of your spends budget.',
      ], 'Bills, Day one');
      expect(
        w.where((t) => t.contains('₹')),
        isEmpty,
        reason: 'Day one Bills has no amounts',
      );
      expect(find.byKey(V3BillsPage.dayOneBodyKey), findsOneWidget);
      _expectCopyRules(w, 'Bills, Day one');

      await tester.tap(find.byKey(V3BillsPage.dayOneStepKey(1)));
      await tester.pumpAndSettle();
      expect(find.byType(V3BillSheet), findsOneWidget);

      await _pump(tester, fixture: f, home: const V3LoansPage());
      w = _words(tester);
      _expectWords(w, <String>[
        'Loans',
        'See the day you’re loan-free',
        'Add each loan once: the EMI and how many are left. Cove works out the rest.',
        'START HERE',
        'Add a bank loan',
        'Car, home, personal, education.',
        'Add a card EMI',
        'Phones, laptops, no-cost EMIs.',
        'No account numbers. Ever.',
      ], 'Loans, Day one');
      expect(
        w.where((t) => t.contains('₹')),
        isEmpty,
        reason: 'Day one Loans has no amounts',
      );
      expect(find.byKey(V3LoansPage.dayOneBodyKey), findsOneWidget);
      expect(find.byKey(V3LoansPage.allLoansButtonKey), findsNothing);
      _expectCopyRules(w, 'Loans, Day one');

      await tester.tap(find.byKey(V3LoansPage.dayOneStepKey(1)));
      await tester.pumpAndSettle();
      expect(find.byType(V3LoanSheet), findsOneWidget);
    });

    testWidgets(
      'Missed a payment (Mon 26 Oct): the missed EMI leads Loans, Bills is done',
      (tester) async {
        final f = V3CommitmentFixtures.missedPayment();

        await _pump(tester, fixture: f, home: const V3LoansPage());
        var w = _words(tester);
        _expectWords(w, <String>[
          'Missed ₹25,201 for Wedding loan',
          'Due Sun 25 Oct. Pay it today, then mark it paid.',
          'Mark it paid',
          'Remind me tonight',
          'LEFT TO PAY',
          '₹23,22,824',
          '47%',
          'AC instalment closes first, Nov ’26.',
          'Nothing else due in October.',
        ], 'Loans, Missed');
        _expectCopyRules(w, 'Loans, Missed');
        expect(find.byKey(V3LoansPage.missedLoanCardKey), findsOneWidget);

        await tester.tap(find.byKey(V3LoansPage.missedMarkPaidButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);
        w = _words(tester);
        _expectWords(w, <String>[
          'Yes, I paid it',
          'Not yet',
        ], 'Did you pay it');

        await _pump(tester, fixture: f, home: const V3BillsPage());
        w = _words(tester);
        _expectWords(w, <String>[
          '₹1,45,907 a month',
          'LEFT IN OCTOBER',
          '0 OF 22 TO GO',
          '₹0',
          'October is done.',
          '22 of 22 paid',
          'All paid',
          'Paid in October',
          '₹1,45,907',
        ], 'Bills, Missed');
        _expectCopyRules(w, 'Bills, Missed');

        await _pump(tester, fixture: f, home: _homeLoansAll);
        w = _words(tester);
        _expectWords(w, <String>[
          '19 RUNNING',
          '₹1,39,310',
          '27% of your pay. Free of them all in Aug 2029. ₹23.2L left to pay.',
        ], 'All loans, Missed');
      },
    );

    testWidgets('Over budget (Fri 30 Oct): bills done, loans on track', (
      tester,
    ) async {
      final f = V3CommitmentFixtures.overBudget();

      await _pump(tester, fixture: f, home: const V3BillsPage());
      var w = _words(tester);
      _expectWords(w, <String>[
        '₹1,45,907 a month',
        'LEFT IN OCTOBER',
        '0 OF 22 TO GO',
        '₹0',
        'October is done.',
        '22 of 22 paid',
        'All paid',
        'Still using Cult gym?',
        'Paid in October',
      ], 'Bills, Over budget');
      _expectCopyRules(w, 'Bills, Over budget');

      await _pump(tester, fixture: f, home: const V3LoansPage());
      w = _words(tester);
      _expectWords(w, <String>[
        '₹22,97,623',
        '48%',
        '82%',
        '₹19.2L left',
        'Wedding loan ends last. 33 EMIs to go.',
        'AC instalment closes first, Nov ’26.',
        '16 months sooner',
        'Nothing else due in October.',
      ], 'Loans, Over budget');
      _expectNoWords(w, <String>[
        'Missed ₹25,201 for Wedding loan',
      ], 'Loans, Over budget');
      _expectCopyRules(w, 'Loans, Over budget');

      await _pump(tester, fixture: f, home: _homeLoansAll);
      w = _words(tester);
      _expectWords(w, <String>[
        '19 RUNNING',
        '₹1,39,310',
        '27% of your pay. Free of them all in Aug 2029. ₹23L left to pay.',
        'Wedding loan',
        '33 left',
      ], 'All loans, Over budget');
    });

    testWidgets(
      'Month end (Sun 1 Nov): November starts with everything to pay',
      (tester) async {
        final f = V3CommitmentFixtures.monthEnd();

        await _pump(tester, fixture: f, home: const V3BillsPage());
        var w = _words(tester);
        _expectWords(w, <String>[
          '₹1,45,907 a month',
          'LEFT IN NOVEMBER',
          '22 OF 22 TO GO',
          '₹1,45,907',
          'Last one is Sun 22 Nov. Then November is done.',
          '0 of 22 paid',
          'Rent, tomorrow',
          'Still to go',
          '2 NOV · TOMORROW',
          '₹87,500',
          'Rent',
          'Paid in November',
        ], 'Bills, Month end');
        _expectCopyRules(w, 'Bills, Month end');

        await _pump(tester, fixture: f, home: const V3LoansPage());
        w = _words(tester);
        _expectWords(w, <String>[
          '₹22,85,273',
          '48%',
          'Wedding loan ends last. 33 EMIs to go.',
          'AC instalment closes first, Dec ’26.',
          '16 months sooner',
          'Coming up',
          '3 NOV',
          'Renovation loan',
          '25 NOV',
          'Wedding loan',
        ], 'Loans, Month end');
        _expectCopyRules(w, 'Loans, Month end');

        await _pump(tester, fixture: f, home: _homeLoansAll);
        w = _words(tester);
        _expectWords(w, <String>[
          '19 RUNNING',
          '₹1,39,310',
          '27% of your pay. Free of them all in Aug 2029. ₹22.9L left to pay.',
        ], 'All loans, Month end');

        // Close early opens from All loans.
        await tester.tap(find.byKey(V3AllLoansPage.closeEarlyButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3CloseEarlyPage.pageKey), findsOneWidget);
      },
    );
  });

  // ===========================================================================
  // ITEM 2a: numbers agree, in all five states
  // ===========================================================================
  group('V3.4l item 2: numbers agree across screens, in every state', () {
    for (final f in V3CommitmentFixtures.allFiveStates()) {
      test('providers agree: ${f.scenario.name}', () {
        final container = ProviderContainer(overrides: f.providerOverrides());
        addTearDown(container.dispose);
        final month = f.activeMonth;
        final homeBills = container.read(v3BillsWidgetDataProvider);
        final moneyBills = container.read(v3CurrentMonthBillsProvider);
        final moneyLoans = container.read(v3CurrentMonthLoansProvider);
        final billsPage = container.read(v3CurrentBillsPageOverviewProvider);
        final loansOverview = container.read(v3LoansOverviewProvider);
        final split = container.read(v3CurrentMonthOverviewSplitProvider);
        final payPlan = container.read(v3PayPlanForMonthProvider(month));
        final report = container.read(v3ReportForMonthProvider(month));
        final homeLoanFree = container.read(v3LoanFreeWidgetDataProvider);

        // Bills a month and bills left.
        expect(moneyBills.total, closeTo(billsPage.totalThisMonth, 0.01));
        expect(split.bills, closeTo(moneyBills.total, 0.01));
        expect(payPlan.bills, closeTo(moneyBills.total, 0.01));
        expect(report.incomeAndExpenses.bills, closeTo(moneyBills.total, 0.01));
        expect(moneyBills.left, closeTo(billsPage.leftThisMonth, 0.01));
        // Home's Bills widget: in its to-pay and paid variants it shows this
        // month; in the "upcoming" variant (last days of a month) it shows the
        // next month, and "none" shows nothing.
        if (homeBills.state == V3BillsState.toPay ||
            homeBills.state == V3BillsState.allPaid ||
            homeBills.state == V3BillsState.paid) {
          expect(
            homeBills.totalMonthAmount,
            closeTo(billsPage.totalThisMonth, 0.01),
          );
          if (homeBills.state == V3BillsState.toPay) {
            expect(
              homeBills.leftAmount,
              closeTo(billsPage.leftThisMonth, 0.01),
            );
          }
        }

        // Loans a month, EMIs left, loan-free month.
        expect(
          moneyLoans.emisPerMonth,
          closeTo(loansOverview.monthlyEmis, 0.01),
        );
        expect(split.loans, closeTo(loansOverview.monthlyEmis, 0.01));
        expect(payPlan.loans, closeTo(loansOverview.monthlyEmis, 0.01));
        expect(
          report.incomeAndExpenses.loans,
          closeTo(loansOverview.monthlyEmis, 0.01),
        );
        expect(moneyLoans.emisLeft, loansOverview.maxEmisLeft);
        expect(moneyLoans.activeLoanCount, loansOverview.activeLoanCount);
        final loanFree = loansOverview.loanFreeMonth;
        if (loanFree != null) {
          expect(moneyLoans.loanFreeDate, isNotNull);
          expect(
            '${moneyLoans.loanFreeDate!.year}-'
            '${moneyLoans.loanFreeDate!.month.toString().padLeft(2, '0')}',
            loanFree,
          );
          expect(homeLoanFree, isNotNull);
          expect(
            homeLoanFree!.remainingAmount,
            closeTo(loansOverview.leftToPay, 0.01),
          );
          expect(
            '${homeLoanFree.lastInstalmentMonth.year}-'
            '${homeLoanFree.lastInstalmentMonth.month.toString().padLeft(2, '0')}',
            loanFree,
          );
        } else {
          expect(loansOverview.activeLoanCount, 0);
        }

        // Shares add to 100 whenever there is something to share.
        final shareSum =
            split.billsSharePercent +
            split.loansSharePercent +
            split.otherSharePercent;
        if (split.bills + split.loans > 0) {
          expect(shareSum, 100, reason: 'largest-remainder shares');
        }
      });
    }

    testWidgets('what the pages paint matches the providers (Today)', (
      tester,
    ) async {
      final f = V3CommitmentFixtures.today();
      final container = ProviderContainer(overrides: f.providerOverrides());
      addTearDown(container.dispose);
      final moneyBills = container.read(v3CurrentMonthBillsProvider);
      final moneyLoans = container.read(v3CurrentMonthLoansProvider);
      final loansOverview = container.read(v3LoansOverviewProvider);

      await _pump(tester, fixture: f, home: const V3BillsPage());
      expect(
        tester.widget<CoveAmount>(find.byKey(V3BillsPage.heroAmountKey)).amount,
        closeTo(moneyBills.left, 0.01),
      );

      await _pump(tester, fixture: f, home: const V3LoansPage());
      expect(
        tester.widget<CoveAmount>(find.byKey(V3LoansPage.heroAmountKey)).amount,
        closeTo(loansOverview.leftToPay, 0.01),
      );

      await _pump(tester, fixture: f, home: _homeLoansAll);
      expect(
        tester
            .widget<CoveAmount>(find.byKey(V3AllLoansPage.heroAmountKey))
            .amount,
        closeTo(moneyLoans.emisPerMonth, 0.01),
      );
    });
  });

  // ===========================================================================
  // ITEM 2b: both phones, end to end
  // ===========================================================================
  group('V3.4l item 2: two phones exchange events end to end', () {
    setUp(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    });

    test(
      'v17 and v17: add, mark paid, undo, close early and delete agree on both phones, and replays change nothing',
      () async {
        await withClock(_tickingClock(DateTime(2026, 10, 21, 9, 0)), () async {
          final crypto = SodiumCryptoService();
          final key = crypto.generateHomeKey();
          final saba = await _Phone.start(
            userId: 'user_saba',
            name: 'Saba',
            crypto: crypto,
            homeKey: key,
          );
          final ancy = await _Phone.start(
            userId: 'user_ancy',
            name: 'Ancy',
            crypto: crypto,
            homeKey: key,
          );
          addTearDown(saba.dispose);
          addTearDown(ancy.dispose);

          // Add: a bill and a loan with three EMIs already paid.
          final bill = await saba.ctrl.addBill(
            id: 'bill_rent',
            name: 'Rent',
            amount: 85000,
            dueDay: 22,
            nextBillingDate: DateTime(2026, 10, 22),
            category: 'Rent',
            whoPays: CommitmentWhoPays.both,
          );
          final loan = await saba.ctrl.addLoan(
            id: 'loan_sofa',
            name: 'Sofa EMI',
            loanType: CommitmentLoanType.merchantEmi,
            lender: 'Pepperfry',
            amount: 4000,
            dueDay: 20,
            nextBillingDate: DateTime(2026, 10, 20),
            totalInstallments: 24,
            paidInstallments: 3,
            firstEmiMonth: '2026-07',
          );
          expect(await _deliver(saba, ancy), greaterThan(0));
          expect(await ancy.db.getSubscriptionById('bill_rent'), isNotNull);
          expect(
            (await ancy.db.getSubscriptionById('loan_sofa'))!.kind,
            'loan',
          );
          expect(
            await ancy.db.getCommitmentPayments('loan_sofa'),
            hasLength(3),
          );
          await _expectPhonesAgree(saba, ancy, 'after add');

          // Mark paid on the other phone.
          final paid = await ancy.ctrl.markCommitmentPaid(
            id: bill.subscriptionId,
          );
          await _deliver(ancy, saba);
          expect(
            await saba.db.getCommitmentPayments('bill_rent'),
            hasLength(1),
          );
          await _expectPhonesAgree(saba, ancy, 'after mark paid');

          // Undo on that phone.
          await paid.undo();
          await _deliver(ancy, saba);
          expect(await saba.db.getCommitmentPayments('bill_rent'), isEmpty);
          await _expectPhonesAgree(saba, ancy, 'after undo');

          // Mark the EMI paid, then close early, then undo the close.
          await saba.ctrl.markCommitmentPaid(id: loan.subscriptionId);
          await _deliver(saba, ancy);
          expect(
            (await ancy.db.getSubscriptionById('loan_sofa'))!.paidInstallments,
            4,
          );
          await _expectPhonesAgree(saba, ancy, 'after EMI paid');

          final closed = await saba.ctrl.closeLoansEarly(
            ids: <String>['loan_sofa'],
          );
          await _deliver(saba, ancy);
          final closedOnAncy = (await ancy.db.getSubscriptionById(
            'loan_sofa',
          ))!;
          expect(closedOnAncy.closedHow, 'early');
          expect(closedOnAncy.closedAt, isNotNull);
          await _expectPhonesAgree(saba, ancy, 'after close early');

          await closed.undo();
          await _deliver(saba, ancy);
          final reopened = (await ancy.db.getSubscriptionById('loan_sofa'))!;
          expect(reopened.closedAt, isNull);
          expect(reopened.closedHow, isNull);
          await _expectPhonesAgree(saba, ancy, 'after undo close');

          // Delete on one phone, Undo, then delete for good.
          final deleted = await saba.ctrl.deleteCommitment(id: 'bill_rent');
          await _deliver(saba, ancy);
          expect(await ancy.db.getSubscriptionById('bill_rent'), isNull);
          await _expectPhonesAgree(saba, ancy, 'after delete');

          await deleted.undo();
          await _deliver(saba, ancy);
          expect(await ancy.db.getSubscriptionById('bill_rent'), isNotNull);
          await _expectPhonesAgree(saba, ancy, 'after undo delete');

          await saba.ctrl.deleteCommitment(id: 'bill_rent');
          await _deliver(saba, ancy);
          expect(await ancy.db.getSubscriptionById('bill_rent'), isNull);
          expect(await ancy.db.getCommitmentPayments('bill_rent'), isEmpty);
          // The EMI is still there on both phones.
          expect(await ancy.db.getSubscriptionById('loan_sofa'), isNotNull);
          await _expectPhonesAgree(saba, ancy, 'after final delete');

          // Replaying every event again changes nothing.
          final before = await _subsView(ancy.db);
          final beforePayments = await _paymentsView(ancy.db);
          saba.sent.clear();
          await _deliver(saba, ancy);
          expect(await _subsView(ancy.db), equals(before));
          expect(await _paymentsView(ancy.db), equals(beforePayments));
        });
      },
    );

    test(
      'v16 and v17: no crash, no bill or EMI lost, the v16 mark paid does not show as missed on v17',
      () async {
        await withClock(_tickingClock(DateTime(2026, 10, 21, 9, 0)), () async {
          final crypto = SodiumCryptoService();
          final key = crypto.generateHomeKey();
          final saba = await _Phone.start(
            userId: 'user_saba',
            name: 'Saba',
            crypto: crypto,
            homeKey: key,
          );
          addTearDown(saba.dispose);

          final verifier = SchemaVerifier(GeneratedHelper());
          final schema16 = await verifier.schemaAt(16);
          final ancy16 = v16.DatabaseAtV16(schema16.newConnection());
          addTearDown(ancy16.close);
          await ancy16
              .into(ancy16.localHomes)
              .insert(
                v16.LocalHomesCompanion.insert(
                  id: _kHomeId,
                  name: 'Our Cove',
                  currency: const Value('INR'),
                  monthlyBudget: const Value(50000.0),
                  createdAt:
                      DateTime.utc(2026, 1, 1).millisecondsSinceEpoch ~/ 1000,
                  createdBy: 'user_saba',
                ),
              );

          Future<void> v16Receives() async {
            final rows = await (saba.db.select(
              saba.db.localOutboxEvents,
            )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();
            for (final r in rows) {
              if (!saba.sent.add(r.id)) continue;
              final plain = await crypto.decrypt(
                payload: crypto.deserializeFromTransportString(
                  r.encryptedPayload,
                ),
                homeKey: key,
              );
              await _applyAsV16Phone(
                db16: ancy16,
                eventId: r.id,
                eventType: r.eventType,
                payload: jsonDecode(plain) as Map<String, dynamic>,
                timestamp: r.createdAt.toUtc(),
              );
            }
          }

          Future<Set<String>> v16Ids() async =>
              (await ancy16.select(ancy16.localSubscriptions).get())
                  .map((s) => s.id)
                  .toSet();

          // The v17 phone adds two bills and two EMIs and ticks one of each.
          await saba.ctrl.addBill(
            id: 'bill_rent',
            name: 'Rent',
            amount: 85000,
            dueDay: 22,
            nextBillingDate: DateTime(2026, 10, 22),
            category: 'Rent',
          );
          await saba.ctrl.addBill(
            id: 'bill_wifi',
            name: 'Home Wi-Fi',
            amount: 1178,
            dueDay: 5,
            nextBillingDate: DateTime(2026, 11, 5),
            category: 'Internet',
          );
          await saba.ctrl.addLoan(
            id: 'loan_sofa',
            name: 'Sofa EMI',
            loanType: CommitmentLoanType.merchantEmi,
            lender: 'Pepperfry',
            amount: 4000,
            dueDay: 20,
            nextBillingDate: DateTime(2026, 10, 20),
            totalInstallments: 24,
            paidInstallments: 3,
            firstEmiMonth: '2026-07',
          );
          await saba.ctrl.addLoan(
            id: 'loan_car',
            name: 'Car loan',
            loanType: CommitmentLoanType.bank,
            lender: 'HDFC Bank',
            amount: 18400,
            dueDay: 5,
            nextBillingDate: DateTime(2026, 11, 5),
            totalInstallments: 60,
            paidInstallments: 36,
            firstEmiMonth: '2023-11',
          );
          await saba.ctrl.markCommitmentPaid(id: 'loan_sofa');
          await saba.ctrl.markCommitmentPaid(id: 'bill_rent');
          await v16Receives();

          // v16 keeps every one of them and does not crash on the new events.
          expect(await v16Ids(), <String>{
            'bill_rent',
            'bill_wifi',
            'loan_sofa',
            'loan_car',
          });
          final sofa16 = await (ancy16.select(
            ancy16.localSubscriptions,
          )..where((t) => t.id.equals('loan_sofa'))).getSingle();
          expect(sofa16.paidInstallments, 4);
          expect(sofa16.totalInstallments, 24);
          expect(sofa16.financedThrough, 'Pepperfry');

          // The v17 phone closes the car loan early and deletes the Wi-Fi bill.
          // The v16 phone still has the EMI row and loses only what was deleted.
          await saba.ctrl.closeLoansEarly(ids: <String>['loan_car']);
          await saba.ctrl.deleteCommitment(id: 'bill_wifi');
          await v16Receives();
          expect(await v16Ids(), <String>{
            'bill_rent',
            'loan_sofa',
            'loan_car',
          });

          // The v16 phone now adds a bill and an EMI (v2 events: none of the v17
          // fields) and ticks the Sofa EMI for November, as v2 does: it moves the
          // next date on and counts one more paid. No payment record.
          final ancyAuthor = 'user_ancy';
          Future<void> v16Sends(
            String id,
            String type,
            Map<String, dynamic> body,
          ) async {
            final at = clock.now().toUtc();
            final enc = await crypto.encrypt(
              plaintextJson: jsonEncode(body),
              homeKey: key,
            );
            await saba.engine.handleInboundEvent(<String, dynamic>{
              'id': id,
              'home_id': _kHomeId,
              'actor_id': ancyAuthor,
              'event_type': type,
              'encrypted_payload': crypto.serializeToTransportString(enc),
              'created_at': at.toIso8601String(),
            }, isLiveEvent: false);
          }

          await v16Sends(
            'evt_v16_bill',
            'subscription_added',
            <String, dynamic>{
              'id': 'bill_maid',
              'home_id': _kHomeId,
              'name': 'House help',
              'amount': 9000.0,
              'currency': 'INR',
              'billing_cycle': 'monthly',
              'next_billing_date': DateTime(2026, 10, 25).toIso8601String(),
              'category': 'Home',
              'is_active': true,
              'is_private': false,
              'created_by': ancyAuthor,
              'paid_by': ancyAuthor,
            },
          );
          await v16Sends('evt_v16_emi', 'subscription_added', <String, dynamic>{
            'id': 'loan_phone',
            'home_id': _kHomeId,
            'name': 'Phone EMI',
            'amount': 2499.0,
            'currency': 'INR',
            'billing_cycle': 'monthly',
            'next_billing_date': DateTime(2026, 11, 8).toIso8601String(),
            'category': 'EMI',
            'is_active': true,
            'is_private': false,
            'created_by': ancyAuthor,
            'paid_by': ancyAuthor,
            'financed_through': 'HDFC card',
            'total_installments': 12,
            'paid_installments': 4,
          });
          await v16Sends(
            'evt_v16_tick',
            'subscription_updated',
            <String, dynamic>{
              'id': 'loan_sofa',
              'home_id': _kHomeId,
              'name': 'Sofa EMI',
              'amount': 4000.0,
              'currency': 'INR',
              'billing_cycle': 'monthly',
              'next_billing_date': DateTime(2026, 12, 20).toIso8601String(),
              'category': 'EMI',
              'is_active': true,
              'is_private': false,
              'paid_by': ancyAuthor,
              'financed_through': 'Pepperfry',
              'total_installments': 24,
              'paid_installments': 5,
            },
          );

          // The v17 phone has all of them, nothing lost, v17 fields kept.
          final ids17 = (await saba.db.select(saba.db.localSubscriptions).get())
              .map((s) => s.id)
              .toSet();
          expect(ids17, <String>{
            'bill_rent',
            'loan_sofa',
            'loan_car',
            'bill_maid',
            'loan_phone',
          });
          final sofa17 = (await saba.db.getSubscriptionById('loan_sofa'))!;
          expect(sofa17.paidInstallments, 5);
          expect(sofa17.kind, 'loan');
          expect(sofa17.loanType, 'merchant_emi');
          expect(sofa17.lender, 'Pepperfry');
          expect(sofa17.dueDay, 20);
          expect(sofa17.firstEmiMonth, '2026-07');

          // The new v16 rows read as a bill and an EMI on v17 (kind worked out
          // when read), and the v16 tick does not show up as a missed payment.
          final subs = await saba.db.select(saba.db.localSubscriptions).get();
          final payments = await saba.db.getCommitmentPaymentsForHome(_kHomeId);
          expect(
            resolveEffectiveCommitmentKind(
              subs.firstWhere((s) => s.id == 'bill_maid'),
              homeCreatorId: 'user_saba',
            ),
            CommitmentKind.bill,
          );
          expect(
            resolveEffectiveCommitmentKind(
              subs.firstWhere((s) => s.id == 'loan_phone'),
              homeCreatorId: 'user_saba',
            ),
            CommitmentKind.loan,
          );
          final now = clock.now();
          final due = evaluateCommitmentsDueAndMissed(
            subscriptions: subs,
            payments: payments,
            now: now,
            homeCreatorId: 'user_saba',
          );
          expect(
            due.allMissedCycles.map((i) => i.subscription.id),
            isNot(contains('loan_sofa')),
          );
          final loans = computeLoansOverview(
            subscriptions: subs,
            payments: payments,
            now: now,
            regularPay: 300000,
            viewerLabel: 'You',
            partnerLabel: 'Ancy',
            homeCreatorId: 'user_saba',
          );
          // Sofa (running), Phone EMI (running); the car loan was closed early.
          expect(loans.activeLoanCount, 2);
        });
      },
    );
  });

  // ===========================================================================
  // ITEM 4: accessibility
  // ===========================================================================
  group('V3.4l item 4: accessibility on every Phase 4 screen and sheet', () {
    testWidgets(
      'pages read in order: title, hero, then the body, then the nav',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final today = V3CommitmentFixtures.today();
          final dayOne = V3CommitmentFixtures.dayOne();
          final missed = V3CommitmentFixtures.missedPayment();

          await _pump(tester, fixture: today, home: const V3BillsPage());
          _expectReadInOrder(_readerLabels(tester), <String>[
            'Back',
            'Bills',
            '₹1,45,907 a month',
            'Add a bill',
            'All, 22',
            'Monthly bills, 17',
            'Subscriptions, 5',
            'Left in October: ₹3,600',
            'October bills calendar',
            'Still using Cult gym?',
            'Keep Cult gym',
            'Cancel Cult gym',
            'Still to go',
            'Car insurance, ₹3,600',
            'Paid in October',
            'All 21 paid',
            'Home',
            'Money',
          ], 'Bills, Today');

          await _pump(tester, fixture: dayOne, home: const V3BillsPage());
          _expectReadInOrder(_readerLabels(tester), <String>[
            'Back',
            'Bills',
            'Every bill, never late',
            'START HERE',
            'Step 1 of 2, Add a monthly bill',
            'Step 2 of 2, Add a subscription',
            'Bills stay out of your spends budget.',
          ], 'Bills, Day one');

          await _pump(tester, fixture: today, home: const V3LoansPage());
          _expectReadInOrder(_readerLabels(tester), <String>[
            // V3.13c: Back, the title beside it, then Add; the Left to pay
            // card is one stop that opens All loans.
            'Back',
            'Loans',
            'Add a loan',
            'Left to pay, ₹23,28,098. Opens all loans.',
            'WHO PAYS THE EMIS, A MONTH',
            'You, ₹1,14,100, 82 percent, ₹19.5L left',
            'Ancy, ₹25,210, 18 percent, ₹3.81L left',
            'LOAN-FREE IN',
            'Your plan',
            'Smallest first',
            'Costliest first',
            'ROLL EACH CLOSED EMI INTO THE NEXT LOAN',
            'PAY A BIT MORE',
            'No extra monthly payment',
            'Coming up',
            'AC instalment, ₹3,974',
          ], 'Loans, Today');

          await _pump(tester, fixture: missed, home: const V3LoansPage());
          _expectReadInOrder(_readerLabels(tester), <String>[
            'Back',
            'Loans',
            'Add a loan',
            'Missed ₹25,201 for Wedding loan',
            'Mark Wedding loan paid',
            'Remind me tonight about Wedding loan',
            'Left to pay, ₹',
          ], 'Loans, Missed');

          await _pump(tester, fixture: dayOne, home: const V3LoansPage());
          _expectReadInOrder(_readerLabels(tester), <String>[
            'Back',
            'Loans',
            'See the day you’re loan-free',
            'START HERE',
            'Step 1 of 2, Add a bank loan',
            'Step 2 of 2, Add a card EMI',
            'No account numbers. Ever.',
          ], 'Loans, Day one');

          await _pump(tester, fixture: today, home: _homeLoansAll);
          _expectReadInOrder(_readerLabels(tester), <String>[
            'Back',
            'All loans',
            'Every month, 19 running: ₹1,39,310',
            'Loans by kind',
            'Want more in hand each month?',
            'Close early',
            'By who',
            'Ends first',
            'Biggest',
            'You, 16 loans',
            'Wedding loan, Cred',
            'Ancy, 3 loans',
          ], 'All loans');

          await _pump(
            tester,
            fixture: missed,
            home: loanSheetHost('e1'),
          );
          // V3.14d: a tall item sheet; its pencil and Close lead.
          _expectReadInOrder(_readerLabels(tester), <String>[
            'Edit',
            'Close',
            'Wedding loan',
            'Missed ₹25,201 for October',
            'Mark Wedding loan paid',
            'Remind me tonight about Wedding loan',
            'Every month ₹25,201, 14 of 48 paid',
            '14 of 48 EMIs paid, 1 missed',
            'LEFT TO PAY ₹8,56,834',
            'Next EMI',
            'Paid already? Mark it paid',
            'Paid',
            '25 Oct, Missed',
            'All 14 EMIs',
            'Details',
            'Lender, Cred',
            'Close it early',
          ], 'Loan page, Missed');

          await _pump(tester, fixture: today, home: const V3CloseEarlyPage());
          _expectReadInOrder(_readerLabels(tester), <String>[
            'Back',
            'Close early',
            'Tick what you could pay off',
            'IF YOU CLOSE NOTHING',
            'OVER THE NEXT YEAR',
            'TO CLOSE THEM NOW',
            'By who',
            'You, 16 loans',
            'Wedding loan, not selected',
            'Ancy, 3 loans',
            'Mark 0 as closed',
          ], 'Close early');
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'every Phase 4 screen and sheet: each button has a name and a tap action, each header has a name',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final surfaces = <A11ySurface>[
            ...buildV3Phase4ScreenA11ySurfaces(),
            ...buildV3Phase4SheetA11ySurfaces(),
          ];
          expect(surfaces.length, greaterThanOrEqualTo(34));
          for (final surface in surfaces) {
            await _pumpSurface(tester, surface);
            for (final node in _traversal(tester)) {
              final flags = node.flagsCollection;
              final data = node.getSemanticsData();
              if (flags.isButton && flags.isEnabled != Tristate.isFalse) {
                expect(
                  node.label.trim(),
                  isNotEmpty,
                  reason: '${surface.id}: a button has no name',
                );
                expect(
                  data.hasAction(SemanticsAction.tap),
                  isTrue,
                  reason:
                      '${surface.id}: button "${node.label}" cannot be activated by a screen reader',
                );
              }
              if (flags.isHeader) {
                expect(
                  node.label.trim(),
                  isNotEmpty,
                  reason: '${surface.id}: a header has no name',
                );
              }
            }
          }
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'sheets: the screen reader finds Close first and the title next',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          const titles = <String, String>{
            'v3_bill_sheet_new_monthly_bill': 'New monthly bill',
            'v3_bill_sheet_new_subscription_yearly': 'New subscription',
            'v3_bill_sheet_edit_subscription': 'Edit subscription',
            'v3_bill_sheet_edit_bill': 'Edit monthly bill',
            'v3_how_often_picker': 'HOW OFTEN',
            'v3_day_of_month_picker_bill': 'WHICH DAY OF THE MONTH?',
            'v3_stop_bill_confirm_sheet': 'STOP THIS BILL?',
            'v3_loan_sheet_new_bank_loan': 'New loan',
            'v3_loan_sheet_new_card_emi': 'New loan',
            'v3_loan_sheet_edit_loan': 'Edit loan',
            'v3_day_of_month_picker_loan': 'WHICH DAY OF THE MONTH?',
            'v3_delete_loan_confirm_sheet': 'DELETE THIS LOAN?',
            'v3_did_you_pay_sheet': 'Did you pay ₹25,201?',
            'v3_did_you_pay_sheet_different_amount': 'Did you pay ₹25,201?',
            'v3_mark_loans_closed_sheet': 'MARK AS CLOSED',
          };
          final surfaces = buildV3Phase4SheetA11ySurfaces();
          expect(surfaces.map((s) => s.id).toSet(), titles.keys.toSet());
          for (final surface in surfaces) {
            await _pumpSurface(tester, surface);
            final labels = _readerLabels(tester);
            // Change 49: the confirms are pop-ups (no grabber), named by
            // their question. V3.14h: so are the pickers, named by their
            // label.
            final isPopup =
                surface.id.endsWith('_confirm_sheet') ||
                surface.id.contains('_picker');
            if (!isPopup) {
              expect(labels.first, 'Close sheet', reason: surface.id);
            }
            final firstHeader = _traversal(
              tester,
            ).firstWhere((n) => n.flagsCollection.isHeader).label.trim();
            expect(firstHeader, titles[surface.id], reason: surface.id);
            // The title comes before any field.
            final titleAt = labels.indexOf(titles[surface.id]!);
            expect(
              titleAt,
              inInclusiveRange(isPopup ? 0 : 1, 4),
              reason: surface.id,
            );
          }
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'text at 200% and bold text: no clipped or cut-off words on Bills, Loans and All loans in every state, at 320 and 411',
      (tester) async {
        for (final f in V3CommitmentFixtures.allFiveStates()) {
          for (final size in const <Size>[Size(320, 780), Size(411, 914)]) {
            for (final (name, page) in <(String, Widget)>[
              ('Bills', const V3BillsPage()),
              ('Loans', const V3LoansPage()),
              ('All loans', _homeLoansAll),
            ]) {
              await _pump(
                tester,
                fixture: f,
                home: page,
                size: Size(size.width, 4000),
                textScale: 2.0,
                boldText: true,
              );
              _expectNoClippedText(
                tester,
                '$name, ${f.scenario.name}, ${size.width.toInt()}dp, 200% bold',
              );
            }
          }
        }
      },
    );

    testWidgets(
      'tap targets: every tappable on every Phase 4 screen and sheet is at least 44 by 44',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final surfaces = <A11ySurface>[
            ...buildV3Phase4ScreenA11ySurfaces(),
            ...buildV3Phase4SheetA11ySurfaces(),
          ];
          for (final surface in surfaces) {
            // A tall screen, so nothing is cut by the edge of the viewport (a
            // cut row would report a smaller box than the one it has).
            await _pumpSurface(tester, surface, size: const Size(411, 4000));
            for (final node in _traversal(tester)) {
              if (!node.getSemanticsData().hasAction(SemanticsAction.tap)) {
                continue;
              }
              if (node.label.trim().isEmpty) continue;
              expect(
                node.rect.width,
                greaterThanOrEqualTo(44.0),
                reason: '${surface.id}: "${node.label}" is ${node.rect.size}',
              );
              expect(
                node.rect.height,
                greaterThanOrEqualTo(44.0),
                reason: '${surface.id}: "${node.label}" is ${node.rect.size}',
              );
            }
          }
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'Reduce Motion: the payoff curve is drawn at once; with motion on it animates',
      (tester) async {
        Future<int> pendingAnimations({required bool reduceMotion}) async {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(
            MediaQuery(
              data: MediaQueryData(
                size: const Size(393, 600),
                disableAnimations: reduceMotion,
              ),
              child: MaterialApp(
                theme: buildV3GoldenTheme(),
                home: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(20),
                    child: V3LoansPayoffCurve(
                      values: <num>[
                        for (var i = 0; i < 40; i++) 1000000.0 - i * 25000.0,
                      ],
                      todayIndex: 10,
                      startLabel: 'Apr ’26',
                      endLabel: 'Loan-free · Aug ’29',
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 16));
          return SchedulerBinding.instance.transientCallbackCount;
        }

        await loadV3GoldenAssets(tester);
        expect(
          await pendingAnimations(reduceMotion: false),
          greaterThan(0),
          reason: 'with motion on, the curve draws in',
        );
        expect(
          await pendingAnimations(reduceMotion: true),
          0,
          reason: 'with Reduce Motion on, nothing is left animating',
        );
      },
    );

    testWidgets(
      'Reduce Motion: the three celebrations and the curve page leave nothing animating',
      (tester) async {
        final celebrations = buildV3Phase4ScreenA11ySurfaces().where(
          (s) =>
              s.id == 'v3_all_bills_paid_celebration' ||
              s.id == 'v3_loan_closed_celebration' ||
              s.id == 'v3_loan_free_celebration' ||
              s.id == 'v3_loan_free_celebration_goals' ||
              s.id == 'v3_loans_page' ||
              s.id == 'v3_all_loans_page',
        );
        expect(celebrations, hasLength(6));
        for (final surface in celebrations) {
          await _pumpSurface(tester, surface, disableAnimations: true);
          await tester.pump(const Duration(milliseconds: 16));
          expect(
            SchedulerBinding.instance.transientCallbackCount,
            0,
            reason: '${surface.id} still animates with Reduce Motion on',
          );
        }
      },
    );
  });

  // ===========================================================================
  // ITEM 5: responsive
  // ===========================================================================
  group('V3.4l item 5: responsive at 320, 411 and 840', () {
    testWidgets(
      'no overflow on any Phase 4 screen or sheet at 320, 411 and 840',
      (tester) async {
        final surfaces = <A11ySurface>[
          ...buildV3Phase4ScreenA11ySurfaces(),
          ...buildV3Phase4SheetA11ySurfaces(),
        ];
        for (final surface in surfaces) {
          for (final size in const <Size>[
            Size(320, 780),
            Size(411, 914),
            Size(840, 1000),
          ]) {
            await _pumpSurface(tester, surface, size: size);
            expect(
              tester.takeException(),
              isNull,
              reason: '${surface.id} at ${size.width.toInt()}dp',
            );
            await tester.pumpWidget(const SizedBox.shrink());
          }
        }
      },
    );

    testWidgets(
      'All loans with 40 loans: builds, scrolls to the end and back at 320, 411 and 840',
      (tester) async {
        final f = _fixtureWithLoans(40);
        expect(
          f.subscriptions
              .where((s) => s.kind == CommitmentKind.loan.wireValue)
              .length,
          40,
        );
        for (final size in const <Size>[
          Size(320, 780),
          Size(411, 914),
          Size(840, 1000),
        ]) {
          await _pump(tester, fixture: f, home: _homeLoansAll, size: size);
          final words = _words(tester);
          _expectWords(words, <String>['40 RUNNING'], 'All loans, 40 loans');
          final scrollable = find.byType(Scrollable).first;
          await tester.fling(scrollable, const Offset(0, -4000), 6000);
          await tester.pumpAndSettle();
          await tester.fling(scrollable, const Offset(0, -4000), 6000);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.fling(scrollable, const Offset(0, 8000), 6000);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          _expectWords(_words(tester), <String>[
            '40 RUNNING',
          ], 'All loans, back at the top');
        }
      },
    );

    for (final f in <V3CommitmentFixture>[
      V3CommitmentFixtures.today(),
      V3CommitmentFixtures.missedPayment(),
      V3CommitmentFixtures.monthEnd(),
    ]) {
      for (final scale in const <double>[1.0, 1.3, 2.0]) {
        testWidgets(
          'payoff curve labels do not collide at 320dp, ${f.scenario.name}, text ${scale}x',
          (tester) async {
            await _pump(
              tester,
              fixture: f,
              home: const V3LoansPage(),
              size: const Size(320, 3600),
              textScale: scale,
            );
            final footer = find.byKey(V3LoansPayoffCurve.footerKey);
            expect(footer, findsOneWidget);
            final canvasBox = tester.renderObject<RenderBox>(
              find.byKey(V3LoansPayoffCurve.canvasKey),
            );
            final canvasRect =
                canvasBox.localToGlobal(Offset.zero) & canvasBox.size;
            final rects = <String, Rect>{};
            for (final ro in tester.allRenderObjects) {
              if (ro is! RenderParagraph) continue;
              final text = ro.text.toPlainText();
              if (!(text.startsWith('Loan-free ·') || text.contains('’26'))) {
                continue;
              }
              final box = ro as RenderBox;
              // Only the labels inside the curve footer.
              final footerBox = tester.renderObject<RenderBox>(footer);
              final footerRect =
                  footerBox.localToGlobal(Offset.zero) & footerBox.size;
              final r = box.localToGlobal(Offset.zero) & box.size;
              if (footerRect.inflate(1).overlaps(r)) rects[text] = r;
            }
            expect(
              rects.length,
              2,
              reason: 'start and end label, got ${rects.keys.toList()}',
            );
            final list = rects.values.toList();
            expect(
              list[0].deflate(0.5).overlaps(list[1].deflate(0.5)),
              isFalse,
              reason: 'footer labels overlap: $rects',
            );
            for (final r in list) {
              expect(r.left, greaterThanOrEqualTo(canvasRect.left - 0.5));
              expect(r.right, lessThanOrEqualTo(canvasRect.right + 0.5));
            }
          },
        );
      }
    }

    testWidgets(
      'payoff curve: the start, Today and end labels fit at 320dp for any Today position and long labels',
      (tester) async {
        await loadV3GoldenAssets(tester);
        tester.view
          ..physicalSize = const Size(320, 600) * 2
          ..devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);
        for (final todayIndex in <int>[0, 1, 5, 30, 58, 59]) {
          await tester.pumpWidget(
            MediaQuery(
              data: const MediaQueryData(size: Size(320, 600)),
              child: MaterialApp(
                theme: buildV3GoldenTheme(),
                home: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(20),
                    child: V3LoansPayoffCurve(
                      values: <num>[
                        for (var i = 0; i < 60; i++) 2000000.0 - i * 33000.0,
                      ],
                      todayIndex: todayIndex,
                      startLabel: 'Sep ’24',
                      endLabel: 'Loan-free · Aug ’29',
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: 'today at $todayIndex',
          );
          final footer = tester.renderObject<RenderBox>(
            find.byKey(V3LoansPayoffCurve.footerKey),
          );
          expect(footer.size.width, lessThanOrEqualTo(280.0 + 0.5));
          final paragraphs = tester.allRenderObjects
              .whereType<RenderParagraph>()
              .where((p) => p.text.toPlainText().contains('’2'))
              .toSet()
              .toList();
          expect(paragraphs, hasLength(2));
          final a =
              paragraphs[0].localToGlobal(Offset.zero) & paragraphs[0].size;
          final b =
              paragraphs[1].localToGlobal(Offset.zero) & paragraphs[1].size;
          expect(a.deflate(0.5).overlaps(b.deflate(0.5)), isFalse);
        }
      },
    );
  });
}
