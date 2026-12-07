import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'account_label_format.dart';
import 'account_providers.dart';
import 'v3_account_sheets.dart';
import 'v3_bank_account_view.dart';
import 'v3_card_view.dart';

/// Cards and bank accounts as tall item sheets (V3.14e, changes 27 and 44;
/// Figma `692:44807` HDFC Regalia, `692:45081` Bank ••7781, `692:32715` Edit
/// card, `692:32767` Edit account, `692:32876` a stopped account).
///
/// Replaces the Card and Bank account pages (`V3.5e`). The Accounts and cards
/// page stays a page; a card or an account opens over the page it was tapped
/// on (PROPOSED 1) and the pencil turns the same sheet into Edit card / Edit
/// account. A stopped account is read only: no pencil.
abstract final class V3AccountItem {
  static const String editCardTitle = 'Edit card';
  static const String editAccountTitle = 'Edit account';

  /// The card or account as a tall sheet page.
  static V3ItemPage page(LocalAccount account) => pageById(
    account.id,
    isCard: account.kind == AccountKind.card.wireValue,
    fallback: account,
    name: v3AccountSheetName(account),
  );

  /// The card or account by id ([fallback] shows it until the list loads).
  static V3ItemPage pageById(
    String accountId, {
    required bool isCard,
    LocalAccount? fallback,
    String? name,
  }) {
    final label = (name ?? '').trim();
    return V3ItemPage(
      id: 'account:$accountId',
      name: label.isNotEmpty ? label : (isCard ? 'Card' : 'Account'),
      tall: true,
      editTitle: isCard ? editCardTitle : editAccountTitle,
      editKey: isCard
          ? V3CardView.editButtonKey
          : V3BankAccountView.editButtonKey,
      editGate: (_, pencil) => _V3AccountEditGate(
        accountId: accountId,
        fallback: fallback,
        child: pencil,
      ),
      view: (_) => isCard
          ? V3CardView(accountId: accountId, fallbackAccount: fallback)
          : V3BankAccountView(accountId: accountId, fallbackAccount: fallback),
      edit: (_, form) => _V3AccountEditForm(
        accountId: accountId,
        fallback: fallback,
        form: form,
      ),
    );
  }

  /// Opens the card or account over the page [context] is on (Accounts and
  /// cards, Bills, Loans, Income, a notification), or in place inside an
  /// item sheet. [fallbackKind] picks the view while the account loads.
  static Future<void> open(
    BuildContext context,
    String accountId, {
    LocalAccount? fallback,
    AccountKind? fallbackKind,
  }) {
    final container = ProviderScope.containerOf(context, listen: false);
    final account =
        container.read(v3RawAccountByIdProvider(accountId)) ?? fallback;
    final kind =
        (account == null ? null : AccountKind.tryFromWire(account.kind)) ??
        fallbackKind ??
        AccountKind.bank;
    return V3ItemSheet.open(
      context,
      account != null
          ? page(account)
          : pageById(accountId, isCard: kind == AccountKind.card),
    );
  }
}

/// The sheet's name: a card's nickname, or `"Bank ··7781"`.
String v3AccountSheetName(LocalAccount account) {
  final nickname = account.nickname.trim();
  if (account.kind == AccountKind.card.wireValue && nickname.isNotEmpty) {
    return nickname;
  }
  return formatAccountDisplayLabel(
    nickname: account.nickname,
    last4: account.last4,
  );
}

/// The live account, else [fallback] until the list loads.
LocalAccount? resolveAccountForView(
  LocalAccount? live,
  LocalAccount? fallback,
) => live ?? fallback;

/// NO-FRAME: a card or account deleted on the other phone while its sheet is
/// open (kept from the V3.5e pages): "Deleted" and one line.
class V3AccountGoneView extends StatelessWidget {
  final String line;

  const V3AccountGoneView({super.key, required this.line});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Deleted',
            style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
          ),
        ),
        const SizedBox(height: V3Space.md),
        Text(line, style: V3Text.secondary.copyWith(color: V3Colors.graphite)),
        const SizedBox(height: V3Space.pageMargin),
      ],
    );
  }
}

/// Shows the pencil only while the account is tracked and still there
/// (a stopped account is read only, 692:32876).
class _V3AccountEditGate extends ConsumerWidget {
  final String accountId;
  final LocalAccount? fallback;
  final Widget child;

  const _V3AccountEditGate({
    required this.accountId,
    required this.fallback,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = resolveAccountForView(
      ref.watch(v3RawAccountByIdProvider(accountId)),
      fallback,
    );
    if (account == null || account.closedAt != null) {
      return const SizedBox.shrink();
    }
    return child;
  }
}

/// Edit card / Edit account inside the sheet: the account form filled in.
class _V3AccountEditForm extends ConsumerWidget {
  final String accountId;
  final LocalAccount? fallback;
  final V3ItemForm form;

  const _V3AccountEditForm({
    required this.accountId,
    required this.fallback,
    required this.form,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = resolveAccountForView(
      ref.watch(v3RawAccountByIdProvider(accountId)),
      fallback,
    );
    if (account == null) return const SizedBox.shrink();
    return V3AccountSheet(
      // A stop or resume elsewhere rebuilds the form from the new row.
      key: ValueKey<String>('v3_account_edit_form_$accountId'),
      existingAccount: account,
      toastHost: form.pageToastHost,
      form: form,
    );
  }
}
