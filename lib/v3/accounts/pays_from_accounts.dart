import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../home/v3_home_data.dart';
import '../income/income_data.dart';
import '../widgets/v3_pays_from_menu.dart';
import 'account_maths.dart';
import 'account_providers.dart';
import '../commitments/commitment_providers.dart'
    show v3SafeActiveHomeCreatorIdProvider;
import 'v3_account_sheets.dart' show openAddAccount;

/// The bank in an account's nickname: `HDFC Bank ··7781` reads `HDFC Bank`,
/// an empty nickname `Bank`.
String paysFromBankName(LocalAccount a) {
  final label = formatAccountDisplayLabel(nickname: a.nickname, last4: a.last4);
  final at = label.lastIndexOf(' ··');
  final stem = at < 0 ? '' : label.substring(0, at).trim();
  return stem.isEmpty ? 'Bank' : stem;
}

/// The bank accounts a running salary goes into. Cove keeps no account
/// type, so these read `Salary` and the rest `Savings` (PROPOSED, V3.16g),
/// in Pays from and on the passbooks (V3.19e).
Set<String> salaryAccountIds(Iterable<LocalIncome> incomes) => <String>{
  for (final i in incomes)
    if (i.stoppedOn == null &&
        i.accountRef != null &&
        (i.name.trim().toLowerCase() == 'salary' ||
            i.category.trim().toLowerCase() == 'salary'))
      i.accountRef!,
};

/// The Pays from menu's accounts (change 67): active bank accounts (a SIP
/// is debited from a bank, never a card), each
/// with its owner's photo, the bank, and the kind with the last 4.
///
/// Cove keeps no account type, so the kind reads `Salary` when a salary
/// goes into the account and `Savings` otherwise (PROPOSED, flagged). Cove
/// has no joint accounts yet, so every row carries one photo.
List<V3PaysFromAccount> paysFromAccounts({
  required Iterable<LocalAccount> accounts,
  required Iterable<LocalIncome> incomes,
  required V3HomeHeaderData header,
  required String? homeCreatorId,
  String? keepId,
}) {
  final salaryInto = salaryAccountIds(incomes);
  final entries = buildAccountChipsForPlace(
    place: AccountChipPlace.saving,
    accounts: accounts,
    selectedAccountId: keepId,
  );
  return [
    for (final e in entries)
      if (!e.isAddAccountChip &&
          e.account != null &&
          AccountKind.tryFromWire(e.account!.kind) == AccountKind.bank)
        V3PaysFromAccount(
          id: e.account!.id,
          bank: paysFromBankName(e.account!),
          kind: salaryInto.contains(e.account!.id) ? 'Salary' : 'Savings',
          last4: e.account!.last4,
          owners: [
            isPartnerOwnedAccount(
                      account: e.account!,
                      currentUserId: header.currentUserId,
                      partnerUserId: header.partnerUserId,
                      homeCreatorId: homeCreatorId,
                    ) &&
                    header.partner != null
                ? header.partner!
                : header.viewer,
          ],
        ),
  ];
}

/// [paysFromAccounts] from the live providers.
List<V3PaysFromAccount> watchPaysFromAccounts(WidgetRef ref, {String? keepId}) {
  return paysFromAccounts(
    accounts: ref.watch(v3FilteredAccountsProvider),
    incomes: ref.watch(activeHomeIncomesProvider).value ?? const [],
    header: ref.watch(v3HomeHeaderProvider),
    homeCreatorId: ref.watch(v3SafeActiveHomeCreatorIdProvider),
    keepId: keepId,
  );
}

/// + Add an account from the Pays from menu: the bank account flow; gives
/// back the new account's id.
Future<String?> paysFromAddAccount(BuildContext context) =>
    openAddAccount(context, kind: AccountKind.bank);
