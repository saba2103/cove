// V3.15a: who pays reads the same on both phones.
//
// Two viewers over one database state: Saba created the home, Ancy did not.
// Each row is stored exactly as the Add / Edit forms store it.
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/bills/bill_sheet_helpers.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

const _saba = 'uid-saba';
const _ancy = 'uid-ancy';
const _home = 'home-1';

class _Viewer {
  final String name;
  final String id;
  final String partnerName;
  const _Viewer(this.name, this.id, this.partnerName);
  CommitmentWhoPays get role =>
      id == _saba ? CommitmentWhoPays.you : CommitmentWhoPays.ancy;
}

const _sabaPhone = _Viewer('Saba', _saba, 'Ancy');
const _ancyPhone = _Viewer('Ancy', _ancy, 'Saba');

class _Case {
  final String label;

  /// Who really pays: 'Saba', 'Ancy', 'Both', or '?' (no way to tell).
  final String truth;
  final LocalSubscription sub;
  const _Case(this.label, this.truth, this.sub);
}

LocalSubscription _row(
  String id, {
  CommitmentKind kind = CommitmentKind.bill,
  String? whoPays,
  String? paidBy,
  String? createdBy,
}) {
  return LocalSubscription(
    id: id,
    homeId: _home,
    name: id,
    amount: 1000,
    currency: 'INR',
    billingCycle: 'monthly',
    nextBillingDate: DateTime(2026, 12, 20),
    category: kind == CommitmentKind.loan ? 'Loan' : 'Home',
    isActive: true,
    isPrivate: false,
    createdBy: createdBy,
    createdAt: DateTime.utc(2026, 1, 1),
    paidBy: paidBy,
    kind: kind.wireValue,
    loanType: kind == CommitmentKind.loan ? 'bank' : null,
    lender: kind == CommitmentKind.loan ? 'HDFC' : null,
    totalInstallments: kind == CommitmentKind.loan ? 24 : null,
    paidInstallments: kind == CommitmentKind.loan ? 2 : null,
    firstEmiMonth: kind == CommitmentKind.loan ? '2026-10' : null,
    dueDay: 20,
    markedHow: CommitmentMarkedHow.manual.wireValue,
    whoPays: whoPays,
  );
}

/// Rows as the Add / Edit forms stored them before V3.15a: the word is the
/// form's chip ("you" = whoever held the phone), `paidBy` is the real id.
final _cases = <_Case>[
  _Case('Bill Saba saved as You', 'Saba',
      _row('a', whoPays: 'you', paidBy: _saba, createdBy: _saba)),
  _Case('Bill Ancy saved as You', 'Ancy',
      _row('b', whoPays: 'you', paidBy: _ancy, createdBy: _ancy)),
  _Case('Bill Saba saved as Ancy', 'Ancy',
      _row('c', whoPays: 'ancy', paidBy: _ancy, createdBy: _saba)),
  _Case('Bill Ancy saved as Saba', 'Saba',
      _row('c2', whoPays: 'ancy', paidBy: _saba, createdBy: _ancy)),
  _Case(
    'Loan Ancy saved as You',
    'Ancy',
    _row('d',
        kind: CommitmentKind.loan,
        whoPays: 'you',
        paidBy: _ancy,
        createdBy: _ancy),
  ),
  _Case('Both bill', 'Both',
      _row('e', whoPays: 'both', paidBy: 'split', createdBy: _ancy)),
  _Case("Legacy 'me', made by Saba", 'Saba',
      _row('f1', paidBy: 'me', createdBy: _saba)),
  _Case("Legacy 'me', made by Ancy", 'Ancy',
      _row('f2', paidBy: 'me', createdBy: _ancy)),
  _Case("Legacy 'local_user', made by Ancy", 'Ancy',
      _row('f3', paidBy: 'local_user', createdBy: _ancy)),
  _Case("Legacy 'partner', made by Saba", 'Ancy',
      _row('f4', paidBy: 'partner', createdBy: _saba)),
  _Case("Legacy 'partner', made by Ancy", 'Saba',
      _row('f5', paidBy: 'partner', createdBy: _ancy)),
  _Case("Legacy 'split'", 'Both', _row('f6', paidBy: 'split', createdBy: _ancy)),
  _Case('No who_pays, no paidBy, made by Ancy', 'Ancy',
      _row('f7', createdBy: _ancy)),
  _Case("Legacy 'me', no createdBy", '?', _row('f8', paidBy: 'me')),
];

class _Reading {
  final String row; // Bills row: "by you" or "-"
  final String whoRow; // item sheet Who pays row
  final String group; // Loans group label
  final bool missed; // missed stack shows it to this viewer
  final bool reminder; // this viewer gets the reminder
  const _Reading(this.row, this.whoRow, this.group, this.missed, this.reminder);

  /// "mine", "theirs" or "both", from the Who pays row.
  String get reads => whoRow == 'You'
      ? 'mine'
      : (whoRow.startsWith('Both') ? 'both' : 'theirs');
}

/// What each screen says, read through the screens' own functions.
_Reading _read(_Case c, _Viewer v) {
  final sub = c.sub;
  final now = DateTime(2026, 12, 8, 10);
  // Bills row ("· by you" on a by-hand bill the viewer pays).
  final household = resolveEffectiveWhoPays(sub, homeCreatorId: _saba);
  final partnerRole = v.role == CommitmentWhoPays.ancy
      ? CommitmentWhoPays.you
      : CommitmentWhoPays.ancy;
  final row = household != partnerRole ? 'by you' : '-';
  // Item sheet Who pays row (the household reading, said from the viewer's
  // side, as `v3_bill_item_sheet.dart` does).
  final whoRow = formatBillWhoPaysValue(
    whoPays: whoPaysForViewerRole(household, v.role),
    partnerName: v.partnerName,
    amount: null,
  );
  // Loans groups.
  final loanSub = sub.copyWith(
    kind: const Value<String?>('loan'),
    loanType: const Value<String?>('bank'),
    lender: const Value<String?>('HDFC'),
    totalInstallments: const Value<int?>(24),
    paidInstallments: const Value<int?>(2),
    firstEmiMonth: const Value<String?>('2026-10'),
  );
  final loans = computeLoansOverview(
    subscriptions: [loanSub],
    now: now,
    viewerLabel: 'You',
    partnerLabel: v.partnerName,
    viewerRole: v.role,
    homeCreatorId: _saba,
  );
  final group = loans.byWhoGroups.map((g) => g.label).join(',');
  // Missed stack and reminders.
  final missed = isCommitmentPayableByRole(
    subscription: sub,
    viewerRole: v.role,
    homeCreatorId: _saba,
  );
  final reminder = evaluateCommitmentRemindersForViewer(
    subscriptions: [sub],
    now: now,
    viewerRole: v.role,
    homeCreatorId: _saba,
  ).isNotEmpty;
  return _Reading(row, whoRow, group, missed, reminder);
}

String _truthFor(_Case c, _Viewer v) => switch (c.truth) {
      'Both' => 'both',
      '?' => '?',
      _ => c.truth == v.name ? 'mine' : 'theirs',
    };

bool _isRight(_Case c, _Viewer v, _Reading r) {
  final want = _truthFor(c, v);
  if (want == '?') return true;
  final pays = want != 'theirs';
  return r.reads == want &&
      (r.row == 'by you') == pays &&
      r.missed == pays &&
      r.reminder == pays &&
      (r.group == 'You') == (want == 'mine') &&
      (r.group == 'Both') == (want == 'both');
}

void main() {
  test('V3.15a table: every row reads the truth on both phones', () {
    final out = StringBuffer()
      ..writeln('| Row | Truth | Phone | Bills row | Who pays row | '
          'Loans group | Missed stack | Reminder | |')
      ..writeln('|---|---|---|---|---|---|---|---|---|');
    final wrong = <String>[];
    for (final c in _cases) {
      for (final v in [_sabaPhone, _ancyPhone]) {
        final r = _read(c, v);
        final ok = _isRight(c, v, r);
        if (!ok) wrong.add('${c.label} on ${v.name}\'s phone');
        out.writeln('| ${c.label} | ${c.truth} | ${v.name} | ${r.row} | '
            '${r.whoRow} | ${r.group} | ${r.missed ? 'shown' : '-'} | '
            '${r.reminder ? 'gets it' : '-'} | ${ok ? '' : '**WRONG**'} |');
      }
    }
    final path = Platform.environment['V315A_TABLE'];
    if (path != null) File(path).writeAsStringSync(out.toString());
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });

  test('the rule and the household reading agree on every row and phone', () {
    for (final c in _cases) {
      for (final v in [_sabaPhone, _ancyPhone]) {
        final sub = c.sub;
        expect(
          resolveWhoPaysForViewer(
            whoPays: sub.whoPays,
            paidBy: sub.paidBy,
            createdBy: sub.createdBy,
            viewerId: v.id,
            homeCreatorId: _saba,
          ),
          whoPaysForViewerRole(
            resolveEffectiveWhoPays(sub, homeCreatorId: _saba),
            v.role,
          ),
          reason: '${c.label} on ${v.name}',
        );
      }
    }
  });

  test('the stored word never wins over a real id', () {
    for (final word in ['you', 'ancy']) {
      for (final (payer, sabaReads) in [
        (_saba, CommitmentWhoPays.you),
        (_ancy, CommitmentWhoPays.ancy),
      ]) {
        expect(
          resolveWhoPaysForViewer(
            whoPays: word,
            paidBy: payer,
            createdBy: _ancy,
            viewerId: _saba,
            homeCreatorId: _saba,
          ),
          sabaReads,
        );
      }
    }
  });

  test('no ids at all: the stored word, read as you = the home creator', () {
    expect(resolveWhoPaysForViewer(whoPays: 'ancy'), CommitmentWhoPays.ancy);
    expect(
      resolveWhoPaysForViewer(
        whoPays: 'you',
        viewerId: _ancy,
        homeCreatorId: _saba,
      ),
      CommitmentWhoPays.ancy,
    );
    expect(
      resolveWhoPaysForViewer(paidBy: '50/50', viewerId: _ancy),
      CommitmentWhoPays.both,
    );
  });

  test('the same row never reads mine on both phones, nor theirs on both', () {
    for (final c in _cases) {
      final s = _read(c, _sabaPhone).reads;
      final a = _read(c, _ancyPhone).reads;
      if (s == 'both' || a == 'both') {
        expect(s, a, reason: c.label);
      } else {
        expect(s == a, isFalse, reason: '${c.label}: $s / $a');
      }
    }
  });
}
