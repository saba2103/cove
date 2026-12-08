// V3.15j item 3: the mine / hers sweep (V3.15a, checked again).
//
// Saba created the home, Ancy did not. One fixture (today's household plus a
// matrix of bills, loans and savings) is opened on both phones: Saba's
// container and Ancy's container over the same rows. Every row is saved by
// each person as You, as the other and as Both (the way the V3.15a writer
// stores it), plus rows saved before V3.15a and legacy rows (`paidBy` of
// 'me', 'local_user', 'partner', 'split', empty, no `who_pays`, a legacy
// `split_json`). For each row, on each phone, through the screens' own
// providers and functions:
// - the Who pays row, the Edit form's tiles prefill and the row photos name
//   one person (or Both), and the same person on both phones;
// - the Loans group it sits in is that person's;
// - the missed stack and the reminder go to that person's phone only (Both:
//   both phones);
// - the Who pays the EMIs and Who put it in cards move by that person's
//   amount, the same on both phones.
// Run with V315J_TABLE=<path> to write the table to a file
// (build/reports/V3.15j_mine_hers.md).
import 'dart:io';

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/core/utils/cove_currency_formatter.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/commitments/v3_who_pays_tiles.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/savings/saving_view.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _saba = V3CommitmentFixture.viewerUserId;
const _ancy = V3CommitmentFixture.partnerUserId;

/// The two phones. Saba's phone is the fixture as it is; Ancy's swaps the
/// signed-in user, the profiles and the photos (as V3.15g's tests do).
enum _Phone { saba, ancy }

String _owner(_Phone p) => p == _Phone.saba ? 'Saba' : 'Ancy';
String _other(_Phone p) => p == _Phone.saba ? 'Ancy' : 'Saba';

V3CommitmentFixture _with(
  V3CommitmentFixture f, {
  List<LocalSubscription>? subscriptions,
  bool onAncyPhone = false,
}) {
  final viewerName = f.viewerProfile.displayName;
  final partnerName = f.partnerProfile.displayName;
  return V3CommitmentFixture(
    scenario: f.scenario,
    now: f.now,
    activeMonth: f.activeMonth,
    home: f.home,
    authUser: onAncyPhone
        ? const CoveUser(id: _ancy, email: 'ancy@example.com')
        : f.authUser,
    viewerProfile: onAncyPhone
        ? UserProfileState(
            displayName: partnerName,
            email: 'ancy@example.com',
            hasCustomName: true,
            hasCustomAvatar: false,
          )
        : f.viewerProfile,
    partnerProfile: onAncyPhone
        ? PartnerProfileState(displayName: viewerName, userId: _saba)
        : f.partnerProfile,
    hasPartner: f.hasPartner,
    viewerAvatar: onAncyPhone ? f.partnerAvatar! : f.viewerAvatar,
    partnerAvatar: onAncyPhone ? f.viewerAvatar : f.partnerAvatar,
    budgetRows: f.budgetRows,
    expenses: f.expenses,
    subscriptions: subscriptions ?? f.subscriptions,
    payments: f.payments,
    incomes: f.incomes,
    incomeAmounts: f.incomeAmounts,
    incomeReceipts: f.incomeReceipts,
  );
}

V3SavingsFixture _savings(
  V3SavingsFixture s, {
  List<LocalSavingEntry>? entries,
  bool onAncyPhone = false,
}) {
  final a = s.accountBase;
  return V3SavingsFixture(
    scenario: s.scenario,
    accountBase: V3AccountFixture(
      scenario: a.scenario,
      base: _with(a.base, onAncyPhone: onAncyPhone),
      accounts: a.accounts,
      statementChecks: a.statementChecks,
      expenses: a.expenses,
      subscriptions: a.subscriptions,
      payments: a.payments,
      incomes: a.incomes,
      incomeAmounts: a.incomeAmounts,
      incomeReceipts: a.incomeReceipts,
    ),
    kindRows: s.kindRows,
    goals: s.goals,
    plans: s.plans,
    entries: entries ?? s.entries,
    values: s.values,
    subscriptions: s.subscriptions,
    payments: s.payments,
    localGoalPhotoPaths: s.localGoalPhotoPaths,
  );
}

ProviderContainer _container(List<Override> overrides) {
  final c = ProviderContainer(overrides: overrides);
  addTearDown(c.dispose);
  return c;
}

// ---------------------------------------------------------------------------
// The commitment matrix.

class _Row {
  final String label;
  final String savedBy; // 'Saba', 'Ancy' or '-'
  final String savedAs; // what the form said
  /// Who really pays: 'Saba', 'Ancy' or 'Both'.
  final String truth;
  final LocalSubscription sub;
  const _Row(this.label, this.savedBy, this.savedAs, this.truth, this.sub);

  bool get isLoan => sub.kind == CommitmentKind.loan.wireValue;
}

/// How the V3.15a writer stores a pick: `paidBy` is the chosen person's id
/// ('split' for Both) and `who_pays` the household word (you = Saba).
({String paidBy, String whoPays}) _stored(String person) => switch (person) {
  'Saba' => (paidBy: _saba, whoPays: 'you'),
  'Ancy' => (paidBy: _ancy, whoPays: 'ancy'),
  _ => (paidBy: 'split', whoPays: 'both'),
};

List<_Row> _matrix(DateTime now, String homeId) {
  // Missed: due five days ago, nothing paid.
  final due = DateTime(now.year, now.month, now.day - 5);
  final firstEmi = DateTime(now.year, now.month - 2);
  final firstEmiMonth =
      '${firstEmi.year}-${firstEmi.month.toString().padLeft(2, '0')}';
  var n = 0;
  LocalSubscription row(
    String id, {
    required bool loan,
    String? whoPays,
    String? paidBy,
    String? createdBy,
    String? splitJson,
  }) {
    n++;
    return LocalSubscription(
      id: 'p15j_$id',
      homeId: homeId,
      name: 'P15j ${loan ? 'loan' : 'bill'} $n',
      // Even rupees, so a half has no odd paisa.
      amount: 2000.0 + n * 100,
      currency: 'INR',
      billingCycle: 'monthly',
      nextBillingDate: due,
      category: loan ? 'Loan' : 'Home',
      isActive: true,
      isPrivate: false,
      createdBy: createdBy,
      createdAt: DateTime.utc(2026, 1, 1),
      paidBy: paidBy,
      splitJson: splitJson,
      kind: loan
          ? CommitmentKind.loan.wireValue
          : CommitmentKind.bill.wireValue,
      loanType: loan ? 'bank' : null,
      lender: loan ? 'HDFC' : null,
      totalInstallments: loan ? 24 : null,
      paidInstallments: loan ? 1 : null,
      firstEmiMonth: loan ? firstEmiMonth : null,
      dueDay: due.day,
      markedHow: CommitmentMarkedHow.manual.wireValue,
      whoPays: whoPays,
    );
  }

  final out = <_Row>[];
  for (final loan in [false, true]) {
    final k = loan ? 'loan' : 'bill';
    final kind = loan ? 'Loan' : 'Bill';
    // Saved after V3.15a, by each person, as You / the other / Both.
    for (final (by, byId) in [('Saba', _saba), ('Ancy', _ancy)]) {
      final other = by == 'Saba' ? 'Ancy' : 'Saba';
      for (final (savedAs, truth) in [
        ('You', by),
        (other, other),
        ('Both', 'Both'),
      ]) {
        final s = _stored(truth);
        out.add(
          _Row(
            '$kind $by saved as $savedAs',
            by,
            savedAs,
            truth,
            row(
              '${k}_${by}_$savedAs'.toLowerCase(),
              loan: loan,
              whoPays: s.whoPays,
              paidBy: s.paidBy,
              createdBy: byId,
            ),
          ),
        );
      }
    }
    // Saved before V3.15a: the word was the phone's chip ("you" = whoever
    // held the phone), the id was real.
    out.addAll([
      _Row(
        '$kind Ancy saved as You, before 15a',
        'Ancy',
        'You',
        'Ancy',
        row(
          '${k}_old_ancy_you',
          loan: loan,
          whoPays: 'you',
          paidBy: _ancy,
          createdBy: _ancy,
        ),
      ),
      _Row(
        '$kind Ancy saved as Saba, before 15a',
        'Ancy',
        'Saba',
        'Saba',
        row(
          '${k}_old_ancy_saba',
          loan: loan,
          whoPays: 'ancy',
          paidBy: _saba,
          createdBy: _ancy,
        ),
      ),
    ]);
    // Legacy rows.
    out.addAll([
      _Row(
        "$kind legacy 'me' by Saba",
        'Saba',
        "'me'",
        'Saba',
        row('${k}_me_saba', loan: loan, paidBy: 'me', createdBy: _saba),
      ),
      _Row(
        "$kind legacy 'me' by Ancy",
        'Ancy',
        "'me'",
        'Ancy',
        row('${k}_me_ancy', loan: loan, paidBy: 'me', createdBy: _ancy),
      ),
      _Row(
        "$kind legacy 'local_user' by Ancy",
        'Ancy',
        "'local_user'",
        'Ancy',
        row('${k}_lu_ancy', loan: loan, paidBy: 'local_user', createdBy: _ancy),
      ),
      _Row(
        "$kind legacy 'partner' by Saba",
        'Saba',
        "'partner'",
        'Ancy',
        row(
          '${k}_partner_saba',
          loan: loan,
          paidBy: 'partner',
          createdBy: _saba,
        ),
      ),
      _Row(
        "$kind legacy 'partner' by Ancy",
        'Ancy',
        "'partner'",
        'Saba',
        row(
          '${k}_partner_ancy',
          loan: loan,
          paidBy: 'partner',
          createdBy: _ancy,
        ),
      ),
      _Row(
        "$kind legacy 'split'",
        'Ancy',
        "'split'",
        'Both',
        row('${k}_split', loan: loan, paidBy: 'split', createdBy: _ancy),
      ),
      _Row(
        '$kind legacy, empty paidBy, by Ancy',
        'Ancy',
        '(empty)',
        'Ancy',
        row('${k}_empty', loan: loan, paidBy: '', createdBy: _ancy),
      ),
      _Row(
        '$kind legacy, no who_pays, no paidBy, by Saba',
        'Saba',
        '(none)',
        'Saba',
        row('${k}_none_saba', loan: loan, createdBy: _saba),
      ),
      _Row(
        '$kind legacy custom split',
        'Saba',
        'Both, split',
        'Both',
        row(
          '${k}_custom',
          loan: loan,
          whoPays: 'both',
          paidBy: 'split',
          createdBy: _saba,
          splitJson: '{"you":1200,"ancy":${(2000 + (n + 1) * 100) - 1200}}',
        ),
      ),
    ]);
  }
  return out;
}

/// "You" on [p] means [p]'s owner; the partner's name is already a name.
String _person(CommitmentWhoPays viewerWho, _Phone p) => switch (viewerWho) {
  CommitmentWhoPays.you => _owner(p),
  CommitmentWhoPays.ancy => _other(p),
  CommitmentWhoPays.both => 'Both',
};

String _personFromLabel(String label, _Phone p) =>
    label == 'You' ? _owner(p) : label;

class _Reading {
  final String whoRow; // item sheet Who pays row, as a person
  final String prefill; // Edit form tiles, as a person
  final String photos; // row photos, as people
  final String group; // Loans group, as a person ('-' for a bill)
  final bool missed; // on this phone's missed stack
  final bool reminder; // this phone gets the reminder
  const _Reading(
    this.whoRow,
    this.prefill,
    this.photos,
    this.group,
    this.missed,
    this.reminder,
  );
}

class _Sweep {
  final List<_Row> rows;
  final Map<(_Row, _Phone), _Reading> readings;
  final Map<
    _Phone,
    ({double saba, double ancy, double sabaLeft, double ancyLeft})
  >
  cardsDelta;
  _Sweep(this.rows, this.readings, this.cardsDelta);
}

/// The EMI cards on [c], as household people (Saba, Ancy), not You / other.
({double saba, double ancy, double sabaLeft, double ancyLeft}) _emiCards(
  ProviderContainer c,
  _Phone p,
) {
  final s = c.read(v3LoansWhoPaysProvider)!;
  final mine = p == _Phone.saba ? s.viewer : s.partner;
  final hers = p == _Phone.saba ? s.partner : s.viewer;
  return (
    saba: mine.monthlyEmis,
    ancy: hers.monthlyEmis,
    sabaLeft: mine.leftToPay,
    ancyLeft: hers.leftToPay,
  );
}

_Sweep _runCommitments() {
  final base = V3CommitmentFixtures.today();
  final rows = _matrix(base.now, base.home.id);
  final readings = <(_Row, _Phone), _Reading>{};
  final delta =
      <
        _Phone,
        ({double saba, double ancy, double sabaLeft, double ancyLeft})
      >{};
  for (final p in _Phone.values) {
    final onAncy = p == _Phone.ancy;
    final before = _container(
      _with(base, onAncyPhone: onAncy).providerOverrides(),
    );
    final c = _container(
      _with(
        base,
        onAncyPhone: onAncy,
        subscriptions: [...base.subscriptions, for (final r in rows) r.sub],
      ).providerOverrides(),
    );
    final role = c.read(v3ViewerCommitmentRoleProvider);
    final creator = c.read(v3SafeActiveHomeCreatorIdProvider);
    expect(creator, _saba, reason: 'Saba created the home');
    expect(role, onAncy ? CommitmentWhoPays.ancy : CommitmentWhoPays.you);
    final header = c.read(v3HomeHeaderProvider);
    final groups = c.read(v3LoansBaseOverviewProvider).byWhoGroups;
    final missedIds = {
      for (final m in c.read(v3HomeMissedStackProvider)) m.subscription?.id,
    };
    final b = _emiCards(before, p);
    final a = _emiCards(c, p);
    delta[p] = (
      saba: a.saba - b.saba,
      ancy: a.ancy - b.ancy,
      sabaLeft: a.sabaLeft - b.sabaLeft,
      ancyLeft: a.ancyLeft - b.ancyLeft,
    );
    for (final r in rows) {
      final household = resolveEffectiveWhoPays(r.sub, homeCreatorId: creator);
      final viewerWho = whoPaysForViewerRole(household, role);
      // The item sheet's Who pays row.
      final whoRow = resolveWhoPaysForViewer(
        whoPays: r.sub.whoPays,
        paidBy: r.sub.paidBy,
        createdBy: r.sub.createdBy,
        viewerId: onAncy ? _ancy : _saba,
        homeCreatorId: creator,
      );
      // The Edit form's prefill, as `v3_bill_sheets.dart` and
      // `v3_loan_sheet.dart` compute it.
      final prefill = whoPaysForViewerRole(
        resolveEffectiveWhoPays(r.sub, homeCreatorId: creator),
        role,
      );
      final photos = rowWhoFor(
        view: V3View.together,
        hasPartner: true,
        who: viewerWho,
        viewer: header.viewer,
        partner: header.partner,
      )!;
      final photoNames = photos.people.map((x) => x.name).toList();
      var group = '-';
      if (r.isLoan) {
        final g = groups.where(
          (g) => g.loans.any((l) => l.subscription.id == r.sub.id),
        );
        expect(g.length, 1, reason: '${r.label} sits in one group');
        group = _personFromLabel(g.single.label, p);
        // Both is the viewer's too (they pay half), as `groupLoansByWho` says.
        expect(g.single.isViewer, group != _other(p), reason: r.label);
      }
      final reminder = evaluateCommitmentRemindersForViewer(
        subscriptions: [
          r.sub.copyWith(
            nextBillingDate: DateTime(
              base.now.year,
              base.now.month,
              base.now.day + 2,
            ),
            dueDay: Value(base.now.add(const Duration(days: 2)).day),
          ),
        ],
        now: base.now,
        viewerRole: role,
        homeCreatorId: creator,
      ).isNotEmpty;
      readings[(r, p)] = _Reading(
        _person(whoRow, p),
        _person(prefill, p),
        photoNames.length == 2 ? 'Both' : photoNames.single,
        group,
        missedIds.contains(r.sub.id),
        reminder,
      );
    }
  }
  return _Sweep(rows, readings, delta);
}

// ---------------------------------------------------------------------------
// The savings matrix: put-ins, goals and SIPs.

class _SavingRow {
  final String label;
  final String savedBy;
  final String savedAs;
  final String truth;
  final String stored; // the stored household word
  const _SavingRow(
    this.label,
    this.savedBy,
    this.savedAs,
    this.truth,
    this.stored,
  );
}

/// A form pick on [p] ([chip] from the phone's side) as the household word
/// the repository stores (V3.15a: `savingPutInByForViewerRole`).
String _storedSaving(_Phone p, SavingPutInBy chip) =>
    savingPutInByForViewerRole(
      chip,
      p == _Phone.ancy ? CommitmentWhoPays.ancy : CommitmentWhoPays.you,
    ).wireValue;

List<_SavingRow> _savingMatrix() {
  final out = <_SavingRow>[];
  for (final p in _Phone.values) {
    for (final (chip, savedAs, truth) in [
      (SavingPutInBy.you, 'You', _owner(p)),
      (SavingPutInBy.ancy, _other(p), _other(p)),
      (SavingPutInBy.both, 'Both', 'Both'),
    ]) {
      out.add(
        _SavingRow(
          '${_owner(p)} saved as $savedAs',
          _owner(p),
          savedAs,
          truth,
          _storedSaving(p, chip),
        ),
      );
    }
  }
  // Legacy words read as Both (the fallback) on both phones.
  for (final w in ['me', 'local_user', 'partner', '']) {
    out.add(
      _SavingRow("legacy '${w.isEmpty ? '(empty)' : w}'", '-', w, 'Both', w),
    );
  }
  return out;
}

String _savingPerson(String stored, _Phone p) {
  final household = SavingPutInBy.fromWire(stored);
  final onPhone = savingPutInByForViewerRole(
    household,
    p == _Phone.ancy ? CommitmentWhoPays.ancy : CommitmentWhoPays.you,
  );
  return switch (onPhone) {
    SavingPutInBy.you => _owner(p),
    SavingPutInBy.ancy => _other(p),
    SavingPutInBy.both => 'Both',
  };
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage = const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
  });

  test('bills and loans: one person (or Both), the same on both phones', () {
    final s = _runCommitments();
    expect(s.rows.length, greaterThanOrEqualTo(30));
    final wrong = <String>[];
    final table = StringBuffer()
      ..writeln('## Bills and loans')
      ..writeln()
      ..writeln(
        '| Row | Saved by | Saved as | Stored who_pays / paid_by | '
        "Reads on Saba's phone | Reads on Ancy's phone | Household | "
        'Loans group (S / A) | Missed stack (S / A) | Reminder (S / A) | '
        'Agree |',
      )
      ..writeln('|---|---|---|---|---|---|---|---|---|---|---|');
    for (final r in s.rows) {
      final sr = s.readings[(r, _Phone.saba)]!;
      final ar = s.readings[(r, _Phone.ancy)]!;
      final ok = <bool>[
        for (final x in [sr, ar]) ...[
          x.whoRow == r.truth,
          x.prefill == r.truth,
          x.photos == r.truth,
          !r.isLoan || x.group == r.truth,
        ],
        // The payer's phone (both for Both) gets the missed card and the
        // reminder; the other phone does not.
        sr.missed == (r.truth != 'Ancy'),
        ar.missed == (r.truth != 'Saba'),
        sr.reminder == (r.truth != 'Ancy'),
        ar.reminder == (r.truth != 'Saba'),
      ].every((b) => b);
      if (!ok) wrong.add(r.label);
      String yn(bool b) => b ? 'yes' : '-';
      table.writeln(
        '| ${r.label} | ${r.savedBy} | ${r.savedAs} | '
        '${r.sub.whoPays ?? '(none)'} / '
        '${r.sub.paidBy == null
            ? '(none)'
            : r.sub.paidBy!.isEmpty
            ? '(empty)'
            : r.sub.paidBy} | '
        '${sr.whoRow == 'Saba' ? 'You' : sr.whoRow} | '
        '${ar.whoRow == 'Ancy' ? 'You' : ar.whoRow} | ${r.truth} | '
        '${r.isLoan ? '${sr.group} / ${ar.group}' : '-'} | '
        '${yn(sr.missed)} / ${yn(ar.missed)} | '
        '${yn(sr.reminder)} / ${yn(ar.reminder)} | '
        '${ok ? 'yes' : '**NO**'} |',
      );
    }
    // The EMI cards: each person's card moves by that person's loans plus
    // half of each joint one (a legacy custom split by its saved amounts,
    // scaled to the instalment), and the move is the same on both phones.
    double share(_Row r, String who) {
      if (r.truth == who) return r.sub.amount;
      if (r.truth != 'Both') return 0;
      final split = CommitmentCustomSplit.tryDecode(r.sub.splitJson);
      if (split == null) return r.sub.amount / 2;
      return who == 'Saba' ? split.youAmount : split.ancyAmount;
    }

    final loans = s.rows.where((r) => r.isLoan);
    final wantSaba = loans.fold<double>(0, (t, r) => t + share(r, 'Saba'));
    final wantAncy = loans.fold<double>(0, (t, r) => t + share(r, 'Ancy'));
    final sd = s.cardsDelta[_Phone.saba]!;
    final ad = s.cardsDelta[_Phone.ancy]!;
    int p(double v) => (v * 100).round();
    expect(p(sd.saba), p(wantSaba), reason: "Saba's card on Saba's phone");
    expect(p(sd.ancy), p(wantAncy), reason: "Ancy's card on Saba's phone");
    expect(p(ad.saba), p(sd.saba), reason: "Saba's card on Ancy's phone");
    expect(p(ad.ancy), p(sd.ancy), reason: "Ancy's card on Ancy's phone");
    expect(p(ad.sabaLeft), p(sd.sabaLeft));
    expect(p(ad.ancyLeft), p(sd.ancyLeft));
    table
      ..writeln()
      ..writeln(
        'Who pays the EMIs, a month: the matrix loans add '
        '₹${formatCoveAmount(sd.saba)} to Saba\'s card and '
        '₹${formatCoveAmount(sd.ancy)} to Ancy\'s on Saba\'s phone '
        '(You / Ancy), and ₹${formatCoveAmount(ad.saba)} / '
        '₹${formatCoveAmount(ad.ancy)} on Ancy\'s phone (Saba / You). '
        'Left to pay moves by ₹${formatCoveAmount(sd.sabaLeft)} / '
        '₹${formatCoveAmount(sd.ancyLeft)} on both.',
      );
    _write('commitments', table.toString());
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });

  test('savings: put-ins, goals and SIPs read the same on both phones', () {
    final rows = _savingMatrix();
    final wrong = <String>[];
    final table = StringBuffer()
      ..writeln('## Savings (put-ins, goals, SIPs)')
      ..writeln()
      ..writeln(
        '| Row | Saved by | Saved as | Stored put_in_by | '
        "Reads on Saba's phone | Reads on Ancy's phone | Household | "
        'Reminder (S / A) | Agree |',
      )
      ..writeln('|---|---|---|---|---|---|---|---|---|');
    for (final r in rows) {
      final s = _savingPerson(r.stored, _Phone.saba);
      final a = _savingPerson(r.stored, _Phone.ancy);
      final household = SavingPutInBy.fromWire(r.stored);
      final sRem = isSavingPutInByViewer(household, CommitmentWhoPays.you);
      final aRem = isSavingPutInByViewer(household, CommitmentWhoPays.ancy);
      final ok =
          s == r.truth &&
          a == r.truth &&
          sRem == (r.truth != 'Ancy') &&
          aRem == (r.truth != 'Saba');
      if (!ok) wrong.add(r.label);
      table.writeln(
        '| ${r.label} | ${r.savedBy} | ${r.savedAs} | '
        '${r.stored.isEmpty ? '(empty)' : r.stored} | '
        '${s == 'Saba' ? 'You' : s} | ${a == 'Ancy' ? 'You' : a} | '
        '${r.truth} | ${sRem ? 'yes' : '-'} / ${aRem ? 'yes' : '-'} | '
        '${ok ? 'yes' : '**NO**'} |',
      );
    }
    // A SIP with no plan reads its who from the subscription row, with the
    // commitments rule: the same person on both phones.
    final base = V3CommitmentFixtures.today();
    for (final (paidBy, whoPays, createdBy, truth) in [
      (_ancy, 'you', _ancy, 'Ancy'), // saved by Ancy as You, before 15a
      (_ancy, 'ancy', _saba, 'Ancy'),
      ('split', 'both', _ancy, 'Both'),
      ('partner', null, _saba, 'Ancy'),
      ('me', null, _ancy, 'Ancy'),
    ]) {
      final sub = _matrix(base.now, base.home.id).first.sub.copyWith(
        id: 'p15j_sip_$paidBy$whoPays',
        kind: const Value<String?>(null),
        category: const Value('Savings'),
        paidBy: Value(paidBy),
        whoPays: Value(whoPays),
        createdBy: Value(createdBy),
      );
      final sip = resolveSavingSip(
        subscription: sub,
        plan: null,
        homeCreatorId: _saba,
      );
      expect(sip, isNotNull, reason: 'a legacy SIP row');
      final s = _savingPerson(sip!.whoPutsIn.wireValue, _Phone.saba);
      final a = _savingPerson(sip.whoPutsIn.wireValue, _Phone.ancy);
      final ok = s == truth && a == truth;
      if (!ok) wrong.add('SIP $paidBy/$whoPays');
      table.writeln(
        '| SIP with no plan, paid_by $paidBy | '
        '${createdBy == _saba ? 'Saba' : 'Ancy'} | - | '
        '${whoPays ?? '(none)'} / $paidBy | ${s == 'Saba' ? 'You' : s} | '
        '${a == 'Ancy' ? 'You' : a} | $truth | - | ${ok ? 'yes' : '**NO**'} |',
      );
    }

    // Who put it in: extra put-ins move each card by that person's amount
    // (Both half each), the same on both phones.
    final sav = V3SavingsFixtures.today();
    final template = sav.entries.first;
    var i = 0;
    final extra = [
      for (final r in rows)
        template.copyWith(
          id: 'p15j_entry_${i++}',
          amount: 4000.0 + i * 200,
          putInBy: r.stored,
        ),
    ];
    final delta = <_Phone, (double, double)>{};
    for (final p in _Phone.values) {
      final onAncy = p == _Phone.ancy;
      final b = _container(
        _savings(sav, onAncyPhone: onAncy).providerOverrides(),
      ).read(v3SavingWhoPutInSidesProvider)!;
      final a = _container(
        _savings(
          sav,
          onAncyPhone: onAncy,
          entries: [...sav.entries, ...extra],
        ).providerOverrides(),
      ).read(v3SavingWhoPutInSidesProvider)!;
      final mine = a.viewer - b.viewer;
      final hers = a.partner - b.partner;
      delta[p] = onAncy ? (hers, mine) : (mine, hers);
    }
    double want(String who) {
      var t = 0.0;
      for (var k = 0; k < rows.length; k++) {
        final amount = extra[k].amount;
        if (rows[k].truth == who) t += amount;
        if (rows[k].truth == 'Both') t += amount / 2;
      }
      return t;
    }

    int p(double v) => (v * 100).round();
    expect(p(delta[_Phone.saba]!.$1), p(want('Saba')));
    expect(p(delta[_Phone.saba]!.$2), p(want('Ancy')));
    expect(p(delta[_Phone.ancy]!.$1), p(delta[_Phone.saba]!.$1));
    expect(p(delta[_Phone.ancy]!.$2), p(delta[_Phone.saba]!.$2));
    table
      ..writeln()
      ..writeln(
        'Who put it in: the matrix put-ins add '
        '₹${formatCoveAmount(delta[_Phone.saba]!.$1)} to Saba\'s card and '
        '₹${formatCoveAmount(delta[_Phone.saba]!.$2)} to Ancy\'s, the same '
        'on both phones (You / Ancy on Saba\'s, Saba / You on Ancy\'s).',
      )
      ..writeln()
      ..writeln(
        'A missed saving is the household\'s: it shows on both '
        'phones\' missed stack (unchanged by Phase 15).',
      );
    _write('savings', table.toString());
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });
}

final _parts = <String, String>{};

void _write(String part, String text) {
  final path = Platform.environment['V315J_TABLE'];
  if (path == null) return;
  _parts[part] = text;
  File(path).writeAsStringSync(
    '# V3.15j — the mine / hers sweep\n\n'
    'Saba created the home; Ancy did not. One fixture (today\'s household '
    'plus the rows below) opened on both phones. "You" in the reads columns '
    'is the person holding that phone. Generated by '
    '`test/v3/v3_phase15_mine_hers_sweep_test.dart` '
    '(`V315J_TABLE=build/reports/V3.15j_mine_hers.md`).\n\n'
    'Each bill and loan reading was taken through the screens\' own code: '
    'the item sheet\'s Who pays row (`resolveWhoPaysForViewer`), the Edit form\'s tiles prefill, the row photos (`rowWhoFor`), the Loans group '
    '(`v3LoansBaseOverviewProvider.byWhoGroups`), Home\'s missed stack '
    '(`v3HomeMissedStackProvider`) and the reminder '
    '(`evaluateCommitmentRemindersForViewer`). The Who pays row, the Edit prefill and the row photos are one column (the test checks they agree). All of them name the same '
    'person on both phones in every row (the Agree column).\n\n'
    '${[
      for (final k in ['commitments', 'savings'])
        if (_parts[k] != null) _parts[k],
    ].join('\n')}',
  );
}
