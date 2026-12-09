// V3.16j item 4: mine / hers again (Phase 15's fix, over Phase 16's sheets).
//
// Saba created the home; Ancy did not. A bill, a loan, a saving and an
// income are saved by each person as You, as the other and as Both (an
// income has no Both: Add income's WHOSE is You or the partner), the way the
// V3.15a writers store them, plus a stopped account of each person's (16g).
// Each one is opened on both phones (two viewer ids) and must read as the
// same person on both: "You" only on that person's phone, the other's name
// on the other phone, Both on both.
//
// - Bill: the view-only sheet (16a, with Mark as paid and Skip this month,
//   or skipped): the Who pays row.
// - Loan: the loan sheet (16b): the Who pays detail row.
// - Saving: the one-time saving sheet (16e): the Who puts in row.
// - Income: the income view (16f): Who earns it and "Yours" / "<name>’s".
// - Stopped account: the read-only sheet opens (STOPPED · READ ONLY), and
//   the Stopped list shows it in its owner's view only.
// Run with V316J_TABLE=<path> to write the table to a file
// (build/reports/V3.16j_mine_hers.md).
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/account_providers.dart';
import 'package:cove/v3/accounts/v3_account_item_sheet.dart';
import 'package:cove/v3/bills/v3_bill_item_sheet.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/v3_income_item_sheet.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'item_sheet_harness.dart';
import 'v3_15d_view_money_test.dart' show pumpV3Screen;
import 'v3_phase16_view_sweep_test.dart'
    show
        ancyStoppedBank,
        onPhone,
        sabaStoppedBank,
        savingsOnAncyPhone,
        stoppedAccountsFixture;

const _saba = V3CommitmentFixture.viewerUserId;
const _ancy = V3CommitmentFixture.partnerUserId;
const _size = Size(393, 1400);

enum _Phone { saba, ancy }

String _owner(_Phone p) => p == _Phone.saba ? 'Saba' : 'Ancy';
String _other(_Phone p) => p == _Phone.saba ? 'Ancy' : 'Saba';
String _id(String person) => person == 'Saba' ? _saba : _ancy;

class _Row {
  final String kind; // Bill, Loan, Saving, Income, Stopped account
  final String savedBy;
  final String savedAs;
  final String truth; // Saba, Ancy or Both
  final String stored;
  const _Row(this.kind, this.savedBy, this.savedAs, this.truth, this.stored);
  String get label => '$kind saved by $savedBy as $savedAs';
}

/// Each person saving as You, as the other and (where it exists) as Both.
List<(String by, String savedAs, String truth)> _picks({bool both = true}) => [
  for (final by in ['Saba', 'Ancy']) ...[
    (by, 'You', by),
    (by, by == 'Saba' ? 'Ancy' : 'Saba', by == 'Saba' ? 'Ancy' : 'Saba'),
    if (both) (by, 'Both', 'Both'),
  ],
];

/// How the V3.15a writer stores a bill or loan pick: `paidBy` the chosen
/// person's id ('split' for Both), `who_pays` the household word.
({String paidBy, String whoPays}) _storedWho(String person) => switch (person) {
  'Saba' => (paidBy: _saba, whoPays: 'you'),
  'Ancy' => (paidBy: _ancy, whoPays: 'ancy'),
  _ => (paidBy: 'split', whoPays: 'both'),
};

String _slug(String s) => s.toLowerCase().replaceAll(' ', '_');

/// What a sheet says, as a person on phone [p].
String _person(String shown, _Phone p) {
  if (shown == 'You') return _owner(p);
  if (shown.startsWith('Both')) return 'Both';
  return shown;
}

String _texts(WidgetTester tester, Finder of) => [
  for (final e
      in find.descendant(of: of, matching: find.byType(RichText)).evaluate())
    (e.widget as RichText).text.toPlainText(),
].join(' | ');

String _viewRowValue(WidgetTester tester, String label) {
  final f = find.byWidgetPredicate((w) => w is V3ViewRow && w.label == label);
  expect(f, findsOneWidget, reason: label);
  return tester.widget<V3ViewRow>(f).value!;
}

Future<void> _open(
  WidgetTester tester,
  V3ItemPage page,
  List<Override> overrides,
  DateTime now,
) async {
  await pumpV3Screen(
    tester,
    ItemSheetHost(page: page),
    size: _size,
    overrides: overrides,
    now: now,
  );
  expect(find.byKey(V3ItemSheet.sheetKey), findsOneWidget);
  expect(tester.takeException(), isNull);
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

final _results = <String, List<(_Row, String, String)>>{};

void _record(String part, _Row r, String onSaba, String onAncy) =>
    (_results[part] ??= []).add((r, onSaba, onAncy));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage = const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
  });

  tearDownAll(_write);

  // ------------------------------------------------- Bills and loans
  final base = V3CommitmentFixtures.today();
  final billTemplate = base.subscriptions.firstWhere((s) => s.id == 'u20');
  final loanTemplate = base.subscriptions.firstWhere((s) => s.id == 'e1');
  final commitmentRows = <(_Row, LocalSubscription)>[];
  var n = 0;
  for (final loan in [false, true]) {
    for (final (by, savedAs, truth) in _picks()) {
      n++;
      final w = _storedWho(truth);
      final id =
          'p16j_${loan ? 'loan' : 'bill'}_${_slug(by)}_${_slug(savedAs)}';
      // Rows saved by Ancy are skipped this month (16a / 16b sheets).
      final t = loan ? loanTemplate : billTemplate;
      final sub = t.copyWith(
        id: id,
        name: 'P16j ${loan ? 'loan' : 'bill'} $n',
        amount: 2000.0 + n * 100,
        nextBillingDate: DateTime(2026, by == 'Ancy' ? 11 : 10, 23),
        dueDay: const Value(23),
        whoPays: Value(w.whoPays),
        paidBy: Value(w.paidBy),
        createdBy: Value(_id(by)),
        markedHow: Value(CommitmentMarkedHow.manual.wireValue),
      );
      commitmentRows.add((
        _Row(
          loan ? 'Loan' : 'Bill',
          by,
          savedAs,
          truth,
          '${w.whoPays} / ${w.paidBy}',
        ),
        sub,
      ));
    }
  }
  final skips = [
    for (final (r, s) in commitmentRows)
      if (r.savedBy == 'Ancy')
        LocalCommitmentPayment(
          id: 'p16j_skip_${s.id}',
          subscriptionId: s.id,
          dueOn: '2026-10-23',
          state: 'skipped',
          source: 'exact',
          markedBy: _ancy,
          markedAt: DateTime.utc(2026, 10, 21, 4),
        ),
  ];
  V3CommitmentFixture commitments(_Phone p) {
    final f = V3CommitmentFixture(
      scenario: base.scenario,
      now: base.now,
      activeMonth: base.activeMonth,
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: base.partnerProfile,
      hasPartner: base.hasPartner,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: base.budgetRows,
      expenses: base.expenses,
      subscriptions: [
        ...base.subscriptions,
        for (final (_, s) in commitmentRows) s,
      ],
      payments: [...base.payments, ...skips],
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
    return onPhone(f, onSaba: p == _Phone.saba);
  }

  for (final (r, sub) in commitmentRows) {
    testWidgets(r.label, (tester) async {
      final read = <_Phone, String>{};
      for (final p in _Phone.values) {
        final f = commitments(p);
        final isLoan = r.kind == 'Loan';
        await _open(
          tester,
          isLoan ? V3LoanItem.page(sub) : V3BillItem.page(sub),
          f.providerOverrides(),
          f.now,
        );
        final shown = isLoan
            ? _texts(
                tester,
                find.byKey(V3LoanView.detailRowKey(V3LoanDetailRowId.whoPays)),
              ).split(' | ').last
            : _viewRowValue(tester, 'Who pays');
        read[p] = shown;
        expect(_person(shown, p), r.truth, reason: '${r.label} on $p');
        // Due on the 23rd: Mark as paid and Skip this month (16a, 16b);
        // the rows saved by Ancy are skipped, so neither shows.
        expect(
          find.text('Skip this month'),
          r.savedBy == 'Ancy' ? findsNothing : findsOneWidget,
          reason: '${r.label} on $p',
        );
        await _close(tester);
      }
      _record('commitments', r, read[_Phone.saba]!, read[_Phone.ancy]!);
    });
  }

  // ---------------------------------------------------------- Savings
  final sav = V3SavingsFixtures.today();
  final entryTemplate = sav.entries.firstWhere(
    (e) => e.source == SavingEntrySource.oneTime.wireValue,
    orElse: () => sav.entries.first,
  );
  final savingRows = <(_Row, LocalSavingEntry)>[];
  for (final (by, savedAs, truth) in _picks()) {
    // The form's chip on the saver's phone, stored as the household word.
    final role = by == 'Saba' ? CommitmentWhoPays.you : CommitmentWhoPays.ancy;
    final chip = switch (savedAs) {
      'You' => SavingPutInBy.you,
      'Both' => SavingPutInBy.both,
      _ => SavingPutInBy.ancy,
    };
    final stored = savingPutInByForViewerRole(chip, role).wireValue;
    final e = entryTemplate.copyWith(
      id: 'p16j_saving_${_slug(by)}_${_slug(savedAs)}',
      source: SavingEntrySource.oneTime.wireValue,
      amount: 5000 + savingRows.length * 200.0,
      putInBy: stored,
    );
    savingRows.add((_Row('Saving', by, savedAs, truth, stored), e));
  }
  for (final (r, e) in savingRows) {
    testWidgets(r.label, (tester) async {
      final read = <_Phone, String>{};
      final entries = [...sav.entries, for (final (_, x) in savingRows) x];
      for (final p in _Phone.values) {
        final f = p == _Phone.saba
            ? savingsOnPhoneSaba(sav, entries)
            : savingsOnAncyPhone(sav, entries: entries);
        await _open(
          tester,
          V3SavingItem.page(entry: e),
          f.providerOverrides(),
          f.now,
        );
        final shown = _texts(
          tester,
          find.byKey(V3SavingDetailSheet.rowKey('Who puts in')),
        ).split(' | ').last;
        read[p] = shown;
        expect(_person(shown, p), r.truth, reason: '${r.label} on $p');
        await _close(tester);
      }
      _record('savings', r, read[_Phone.saba]!, read[_Phone.ancy]!);
    });
  }

  // ----------------------------------------------------------- Income
  final i1 = base.incomes.firstWhere((i) => i.id == 'i3');
  final incomeRows = <(_Row, LocalIncome)>[];
  for (final (by, savedAs, truth) in _picks(both: false)) {
    // Add income stores the chosen person's id (V3IncomeWhose).
    final income = i1.copyWith(
      id: 'p16j_income_${_slug(by)}_${_slug(savedAs)}',
      name: 'P16j income ${incomeRows.length + 1}',
      whoUserId: _id(truth),
      createdBy: _id(by),
    );
    incomeRows.add((_Row('Income', by, savedAs, truth, _id(truth)), income));
  }
  for (final (r, income) in incomeRows) {
    testWidgets(r.label, (tester) async {
      final read = <_Phone, String>{};
      for (final p in _Phone.values) {
        final c = commitments(p);
        final f = V3CommitmentFixture(
          scenario: c.scenario,
          now: c.now,
          activeMonth: c.activeMonth,
          home: c.home,
          authUser: c.authUser,
          viewerProfile: c.viewerProfile,
          partnerProfile: c.partnerProfile,
          hasPartner: c.hasPartner,
          viewerAvatar: c.viewerAvatar,
          partnerAvatar: c.partnerAvatar,
          budgetRows: c.budgetRows,
          expenses: c.expenses,
          subscriptions: c.subscriptions,
          payments: c.payments,
          incomes: [...c.incomes, for (final (_, x) in incomeRows) x],
          incomeAmounts: [
            ...c.incomeAmounts,
            for (final (_, x) in incomeRows)
              c.incomeAmounts
                  .firstWhere((a) => a.incomeId == 'i3')
                  .copyWith(incomeId: x.id),
          ],
          incomeReceipts: c.incomeReceipts,
        );
        await _open(
          tester,
          V3IncomeItem.page(income),
          f.providerOverrides(),
          f.now,
        );
        final shown = _viewRowValue(tester, 'Who earns it');
        final meta = _texts(tester, find.byKey(V3IncomeItem.metaKey));
        read[p] = '$shown ($meta)';
        expect(_person(shown, p), r.truth, reason: '${r.label} on $p');
        final mine = r.truth == _owner(p);
        expect(
          meta,
          startsWith(mine ? 'Yours' : '${_other(p)}’s'),
          reason: '${r.label} on $p',
        );
        await _close(tester);
      }
      _record('income', r, read[_Phone.saba]!, read[_Phone.ancy]!);
    });
  }

  // ------------------------------------------------- Stopped accounts
  for (final (id, by) in [
    (sabaStoppedBank, 'Saba'),
    (ancyStoppedBank, 'Ancy'),
  ]) {
    final r = _Row('Stopped account', by, 'You', by, _id(by));
    testWidgets(r.label, (tester) async {
      final read = <_Phone, String>{};
      for (final p in _Phone.values) {
        final f = stoppedAccountsFixture(onSaba: p == _Phone.saba);
        final account = f.accounts.firstWhere((a) => a.id == id);
        await _open(
          tester,
          V3AccountItem.page(account),
          f.providerOverrides(),
          f.now,
        );
        // Read only, nothing to edit.
        expect(find.text('STOPPED · READ ONLY'), findsOneWidget);
        expect(find.text('Track it again'), findsOneWidget);
        final c = ProviderScope.containerOf(
          tester.element(find.byKey(V3ItemSheet.sheetKey)),
        );
        final all = c.read(v3AccountsOverviewProvider);
        final entry = all.stoppedEntries.singleWhere((e) => e.id == id);
        final mineView = accountsInView(all, viewer: true);
        final hersView = accountsInView(all, viewer: false);
        bool listed(V3AccountsOverview o) =>
            o.stoppedEntries.any((e) => e.id == id);
        // The Stopped list in each person's view, as people.
        final inView = {
          _owner(p): listed(mineView),
          _other(p): listed(hersView),
        };
        final shown = entry.isPartnerOwned ? _other(p) : 'You';
        read[p] =
            '$shown (badge ${entry.ownerBadgeLabel}; listed in '
            '${inView.entries.where((e) => e.value).map((e) => e.key).join(', ')}'
            "'s view)";
        expect(_person(shown, p), by, reason: '${r.label} on $p');
        expect(inView, {by: true, by == 'Saba' ? 'Ancy' : 'Saba': false});
        await _close(tester);
      }
      _record('accounts', r, read[_Phone.saba]!, read[_Phone.ancy]!);
    });
  }
}

V3SavingsFixture savingsOnPhoneSaba(
  V3SavingsFixture s,
  List<LocalSavingEntry> entries,
) => V3SavingsFixture(
  scenario: s.scenario,
  accountBase: s.accountBase,
  kindRows: s.kindRows,
  goals: s.goals,
  plans: s.plans,
  entries: entries,
  values: s.values,
  subscriptions: s.subscriptions,
  payments: s.payments,
  localGoalPhotoPaths: s.localGoalPhotoPaths,
);

void _write() {
  final path = Platform.environment['V316J_TABLE'];
  if (path == null) return;
  String who(String s, _Phone p) {
    final person = _person(s.split(' (').first, p);
    return person == _owner(p) ? 'You' : person;
  }

  final b = StringBuffer()
    ..writeln('# V3.16j — mine / hers again')
    ..writeln()
    ..writeln(
      'Saba created the home; Ancy did not. Each row was saved by one '
      'person, as the form stores it (V3.15a), then **opened as its sheet '
      'on both phones** (two viewer ids: `user_saba`, `user_ancy`). "You" '
      "in a phone's column is the person holding that phone. Generated by "
      '`test/v3/v3_phase16_mine_hers_test.dart` '
      '(`V316J_TABLE=build/reports/V3.16j_mine_hers.md`).',
    )
    ..writeln()
    ..writeln(
      '| Row | Stored | Sheet on Saba\'s phone | Sheet on Ancy\'s phone | '
      'Reads as (S / A) | Household | Agree |',
    )
    ..writeln('|---|---|---|---|---|---|---|');
  for (final part in ['commitments', 'savings', 'income', 'accounts']) {
    for (final (r, s, a)
        in _results[part] ?? const <(_Row, String, String)>[]) {
      final ps = _person(s.split(' (').first, _Phone.saba);
      final pa = _person(a.split(' (').first, _Phone.ancy);
      final ok = ps == r.truth && pa == r.truth;
      b.writeln(
        '| ${r.label} | `${r.stored}` | $s | $a | '
        '${who(s, _Phone.saba)} / ${who(a, _Phone.ancy)} | ${r.truth} | '
        '${ok ? 'yes' : '**NO**'} |',
      );
    }
  }
  File(path).writeAsStringSync(b.toString());
}
