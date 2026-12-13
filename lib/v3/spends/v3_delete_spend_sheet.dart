import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'budget_months.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import '../view/partner_words.dart';

/// Confirmation pop-up for deleting a spend (`V3.2i` item 3, V3.14a;
/// Figma `486:14128` `Cove · Spends · Delete this spend? (Toit)` and
/// `03-prototype/src/spends.js` `SHEETS.delSpend`):
///
/// - Uppercase `"DELETE THIS SPEND?"` label (`V3Text.tinyCaps` `12dp` Bold
///   `+8%` tracking, [V3Colors.graphite]).
/// - Full Indian-grouped amount (`SpaceMonoCove` Regular `26dp` via [CoveAmount]).
/// - Attribution & impact sentence:
///   `"<Title> · <Dow d Mon> · by <you|Partner>. It comes off <Month> and <Category>, for both of you."`
///   (omitting `", for both of you"` in solo homes or for private spends).
/// - Rendered as a [V3ConfirmPopup] in a [V3Popup] (V3.14a): `"Delete"`
///   (`burnt` primary) and `"Keep it"` (`paper` secondary) side by side.
/// - Optional category budget drop footnote when the spend's category has a
///   positive budget in that month (`486:14149`, `spends.js:195`):
///   - Crossing back to or under budget:
///     `"<Category> drops to ₹<after>, back under its ₹<budget> budget."`
///   - Otherwise:
///     `"<Category> drops to ₹<after>."`
class V3DeleteSpendSheet extends ConsumerWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_delete_spend_sheet');
  static const ValueKey<String> capsLabelKey =
      ValueKey<String>('v3_delete_spend_caps');
  static const ValueKey<String> amountKey =
      ValueKey<String>('v3_delete_spend_amount');
  static const ValueKey<String> summaryKey =
      ValueKey<String>('v3_delete_spend_summary');
  static const ValueKey<String> deleteButtonKey =
      ValueKey<String>('v3_delete_spend_confirm');
  static const ValueKey<String> keepButtonKey =
      ValueKey<String>('v3_delete_spend_keep');
  static const ValueKey<String> budgetDropKey =
      ValueKey<String>('v3_delete_spend_budget_drop');

  final LocalExpense expense;
  final VoidCallback onConfirmDelete;
  final VoidCallback onKeepIt;

  const V3DeleteSpendSheet({
    super.key,
    required this.expense,
    required this.onConfirmDelete,
    required this.onKeepIt,
  });

  /// Presents [V3DeleteSpendSheet] over [V3Colors.scrim] and resolves to `true`
  /// when the user confirms `"Delete"` (or `false` when `"Keep it"` / dismissed).
  static Future<bool> show({
    required BuildContext context,
    required LocalExpense expense,
  }) async {
    final confirmed = await V3Popup.show<bool>(
      context: context,
      barrierLabel: 'Keep spend',
      builder: (sheetContext) => V3DeleteSpendSheet(
        expense: expense,
        onConfirmDelete: () => Navigator.of(sheetContext).pop(true),
        onKeepIt: () => Navigator.of(sheetContext).pop(false),
      ),
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final hasPartner =
        ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
    final partnerLabel = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : kYourPartner;

    final zonedDate = tzOffset != null
        ? expense.expenseDate.toUtc().add(tzOffset)
        : (now.isUtc
            ? expense.expenseDate.toUtc()
            : expense.expenseDate.toLocal());
    final monthKey = formatBudgetMonthKey(zonedDate);
    final monthSpends = ref.watch(v3MonthSpendsProvider(monthKey));
    final monthBudget = ref.watch(v3BudgetForMonthProvider(monthKey));

    final detail = computeSpendDetailViewData(
      expense: expense,
      monthSpends: monthSpends,
      monthBudget: monthBudget,
      now: now,
      currentUserId: header.currentUserId,
      viewerLabel: 'You',
      partnerLabel: partnerLabel,
      viewerProfileName: header.viewer.name,
      hasPartner: hasPartner,
      timeZoneOffset: tzOffset,
    );

    final proseMeta = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final monoMeta = V3Text.secondary.copyWith(
      fontFamily: V3Text.monoFamily,
      fontWeight: FontWeight.w400,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: V3Colors.graphite,
    );

    return V3ConfirmPopup(
      key: sheetKey,
      question: 'Delete this spend?',
      questionKey: capsLabelKey,
      titleWidget: V3MonoFloorBox.figureOnly(
        child: CoveAmount(
          key: amountKey,
          amount: detail.amount,
          compact: false,
          style: V3Text.monoCard,
          color: V3Colors.ink,
        ),
      ),
      line: detail.deleteSummaryLine,
      lineKey: summaryKey,
      yesLabel: 'Delete',
      noLabel: 'Keep it',
      yesKey: deleteButtonKey,
      noKey: keepButtonKey,
      onYes: onConfirmDelete,
      onNo: onKeepIt,
      footer: detail.deleteBudgetDropLine == null
          ? null
          : V3InlineMonoText(
              key: budgetDropKey,
              text: detail.deleteBudgetDropLine!,
              proseStyle: proseMeta,
              monoStyle: monoMeta,
            ),
    );
  }
}
