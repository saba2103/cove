import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';

import 'item_sheet_harness.dart';

/// V3.14e: a card (was `V3CardPage`) opened as its tall sheet over a plain
/// page.
Widget cardSheetHost(String accountId, {Widget? background}) => ItemSheetHost(
  page: V3AccountItem.pageById(accountId, isCard: true),
  background: background,
);

/// V3.14e: a bank account (was `V3BankAccountPage`) opened as its tall sheet
/// over a plain page.
Widget bankSheetHost(String accountId, {Widget? background}) => ItemSheetHost(
  page: V3AccountItem.pageById(accountId, isCard: false),
  background: background,
);

/// A card or account sheet drawn inline (no route) over the dim (goldens).
Widget accountSheetPreview(String accountId, {required bool isCard}) =>
    V3ToastHost(
      child: V3ItemSheetPreview(
        background: const ColoredBox(color: V3Colors.bg),
        page: V3AccountItem.pageById(accountId, isCard: isCard),
      ),
    );
