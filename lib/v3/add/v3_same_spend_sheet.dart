import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../sync/db/app_database.dart';
import '../home/v3_home_data.dart';
import '../spends/spend_maths.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_button.dart';
import '../widgets/v3_sheet.dart';
import 'v3_inline_mono_text.dart';

/// Choice returned by [V3SameSpendSheet.show].
enum V3SameSpendDecision {
  addAgain,
  dontAdd,
}

/// Same-spend duplicate confirmation sheet (`486:16202` `Same spend 2: Added already?`
/// and `05-copy.md` § Key strings to reuse):
/// - Caps label: `ADDED ALREADY?`
/// - Heading: `<Name> added this today` / `You added this today`
/// - Sub-copy: `Same name, same amount. Add it again only if you paid twice.`
/// - White `r14` card showing the existing spend's category colour mark, title,
///   `<Category> · <Who> · <h:mm AM/PM>`, and [CoveAmount].
/// - Buttons: burnt `Add it again` + white `Don’t add`.
class V3SameSpendSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_same_spend_sheet');
  static const ValueKey<String> addAgainButtonKey =
      ValueKey<String>('v3_same_spend_add_again');
  static const ValueKey<String> dontAddButtonKey =
      ValueKey<String>('v3_same_spend_dont_add');

  final LocalExpense existingSpend;
  final V3HomeHeaderData header;
  final Duration? timeZoneOffset;
  final VoidCallback onAddAgain;
  final VoidCallback onDontAdd;

  const V3SameSpendSheet({
    super.key,
    required this.existingSpend,
    required this.header,
    this.timeZoneOffset,
    required this.onAddAgain,
    required this.onDontAdd,
  });

  static Future<V3SameSpendDecision?> show({
    required BuildContext context,
    required LocalExpense existingSpend,
    required V3HomeHeaderData header,
    Duration? timeZoneOffset,
  }) {
    return V3Sheet.show<V3SameSpendDecision>(
      context: context,
      barrierLabel: 'Don’t add',
      builder: (dialogContext) => V3SameSpendSheet(
        existingSpend: existingSpend,
        header: header,
        timeZoneOffset: timeZoneOffset,
        onAddAgain: () =>
            Navigator.of(dialogContext).pop(V3SameSpendDecision.addAgain),
        onDontAdd: () =>
            Navigator.of(dialogContext).pop(V3SameSpendDecision.dontAdd),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final byViewer = isSpendPaidByViewer(
      existingSpend,
      currentUserId: header.currentUserId,
      viewerName: header.viewer.name,
    );
    final partnerName = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : 'Partner';
    final actorLabel = byViewer ? 'You' : partnerName;
    final heading = '$actorLabel added this today';

    final canonicalCategory = resolveV3SpendCategory(existingSpend.category);
    final categoryLabel = resolveSpendCategoryLabel(existingSpend.category);
    final dotColor = canonicalCategory?.markColor ?? V3Colors.midMark;

    final localDate = timeZoneOffset != null
        ? existingSpend.expenseDate.toUtc().add(timeZoneOffset!)
        : existingSpend.expenseDate.toLocal();
    final timeStr = DateFormat('h:mm a').format(localDate);
    final metaLine = '$categoryLabel · $actorLabel · $timeStr';

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackButtons =
        textScale > 1.5 || MediaQuery.sizeOf(context).width < 300.0;

    final addBtn = V3Button.primary(
      key: addAgainButtonKey,
      label: 'Add it again',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onAddAgain,
    );

    final dontAddBtn = V3Button.secondary(
      key: dontAddButtonKey,
      label: 'Don’t add',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onDontAdd,
    );

    return V3Sheet(
      key: sheetKey,
      capsLabel: 'ADDED ALREADY?',
      onDismiss: onDontAdd,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              heading,
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.navPadding),
          Text(
            'Same name, same amount. Add it again only if you paid twice.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.md),
          Container(
            padding: const EdgeInsets.all(V3Space.md),
            decoration: CoveShape.decoration(
              V3Radius.card,
              color: V3Colors.paper,
              smoothing: V3Radius.smoothing,
            ),
            child: CoveReflowRow(
              leading: Container(
                width: V3Space.gridGap,
                height: V3Space.gridGap,
                decoration: CoveShape.decoration(
                  V3Radius.candle,
                  color: dotColor,
                  smoothing: V3Radius.smoothing,
                ),
              ),
              leadingGap: V3Space.gridGap,
              trailingGap: V3Space.gridGap,
              stackGap: V3Space.xs,
              allowStack: textScale > 1.3,
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    existingSpend.title,
                    style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  ),
                  const SizedBox(height: V3Space.xxs),
                  V3InlineMonoText(
                    text: metaLine,
                    proseStyle:
                        V3Text.small.copyWith(color: V3Colors.graphite),
                    monoStyle: V3Text.monoSmall.copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.graphite,
                    ),
                  ),
                ],
              ),
              trailing: CoveAmount(
                amount: existingSpend.amount,
                style: V3Text.monoAmount,
                color: V3Colors.ink,
              ),
            ),
          ),
          const SizedBox(height: V3Space.lg),
          if (stackButtons)
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                addBtn,
                const SizedBox(height: V3Space.gridGap),
                dontAddBtn,
              ],
            )
          else
            Row(
              children: [
                Expanded(child: addBtn),
                const SizedBox(width: V3Space.gridGap),
                Expanded(child: dontAddBtn),
              ],
            ),
        ],
      ),
    );
  }
}
