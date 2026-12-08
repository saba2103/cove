import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/cove_currency_formatter.dart';
import '../../../core/widgets/cove_reflow_row.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../home/home_headline.dart';
import '../../shell/v3_nav.dart';
import '../../spends/budget_months.dart';
import '../../spends/spend_maths.dart';
import '../../spends/spend_providers.dart';
import '../../spends/v3_category_form.dart';
import '../../spends/v3_spend_category_sheet.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import 'v3_profile_pages.dart' show V3SettingsPageShell;

/// Words on the Categories page (Figma `692:13295`, prototype `SCREENS.cats`).
abstract final class V3CategoriesCopy {
  static const String title = 'Categories';
  static const String yours = 'Yours';
  static const String newCategory = 'New category';
  static String line(int n) => '$n for spends and bills';

  /// "10 spends in October · budget ₹12,000", "1 spend in October",
  /// "Not used in October".
  static String meta(int n, String month, double? budget) {
    final count = n == 0
        ? 'Not used in $month'
        : '${n == 1 ? '1 spend' : '$n spends'} in $month';
    return budget == null || budget <= 0
        ? count
        : '$count · budget ₹${formatCoveAmount(budget)}';
  }

  // V3.9g's word for a hidden one (the switch is gone, V3.14g).
  static const String hidden = 'Hidden';
}

/// Profile › Categories (V3.14g; Figma `692:13295` "Cove · More · Categories
/// (a row swiped open)", prototype `wave7.js` `SCREENS.cats`): every
/// category with its spends and budget this month. A tap opens the category
/// (V3.14c's tall sheet); a swipe left shows the pencil and the bin; + adds
/// one with the same form.
class V3CategoriesPage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_categories_page');
  static const ValueKey<String> addKey = ValueKey('v3_categories_add');
  static const ValueKey<String> hintKey = ValueKey('v3_categories_hint');
  static ValueKey<String> rowKey(String label) =>
      ValueKey('v3_categories_row_${label.toLowerCase()}');

  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3CategoriesPage({super.key, this.onSelectNavPlace});

  static Future<void> push(
    BuildContext context, {
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) => Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      settings: const RouteSettings(name: '/v3/profile/categories'),
      builder: (_) => V3CategoriesPage(onSelectNavPlace: onSelectNavPlace),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(v3CategoriesProvider);
    final now = ref.watch(homeClockNowProvider);
    final month = formatBudgetMonthKey(now);
    final monthName = fullSpendMonthName(now.month);
    final rows = {
      for (final r in ref.watch(v3CategorySpendRowsForMonthProvider(month)))
        v3CategoryKey(r.label): r,
    };
    final budget = ref.watch(v3BudgetForMonthProvider(month));
    final canDelete = V3CategoryEdit.canDelete(ref);
    final line = V3CategoriesCopy.line(all.length);
    final secondary = V3Text.secondary.copyWith(color: V3Colors.graphite);
    return V3SettingsPageShell(
      pageKey: pageKey,
      title: V3CategoriesCopy.title,
      line: line,
      lineChild: V3InlineMonoText(text: line, proseStyle: secondary),
      trailing: V3HeaderIconButton.add(
        key: addKey,
        semanticLabel: V3CategoriesCopy.newCategory,
        onTap: () => unawaited(V3CategoryEdit.openNew(context)),
      ),
      onSelectNavPlace: onSelectNavPlace,
      children: [
        V3Section(label: V3CategoriesCopy.yours, readout: '${all.length}'),
        for (var i = 0; i < all.length; i++)
          V3SwipeRow(
            key: rowKey(all[i].label),
            name: all[i].label,
            showSeparator: i < all.length - 1,
            onEdit: () =>
                unawaited(V3CategoryEdit.openEdit(context, all[i].label)),
            onDelete: canDelete
                ? () => unawaited(V3CategoryEdit.delete(context, all[i].label))
                : null,
            builder: (context, actions) => V3CategoryListRow(
              semanticActions: actions,
              label: all[i].label,
              meta: [
                V3CategoriesCopy.meta(
                  rows[v3CategoryKey(all[i].label)]?.spendCount ?? 0,
                  monthName,
                  lookupCategoryBudget(budget, rawLabel: all[i].label),
                ),
                if (all[i].hidden) V3CategoriesCopy.hidden,
              ].join(' · '),
              total: rows[v3CategoryKey(all[i].label)]?.total ?? 0,
              onTap: () => unawaited(
                V3SpendCategorySheet.show(context, categoryLabel: all[i].label),
              ),
            ),
          ),
        const SizedBox(height: V3Space.md),
        Text(V3CategoryCopy.swipeHint, key: hintKey, style: secondary),
      ],
    );
  }
}

/// One row of the Categories page (Figma `692:13308`): the 12 square, the
/// name, the meta (it wraps when the row narrows) and the month's amount.
class V3CategoryListRow extends StatelessWidget {
  final String label;
  final String meta;
  final double total;
  final VoidCallback onTap;

  /// The swipe's Edit and Delete, for a screen reader.
  final Map<CustomSemanticsAction, VoidCallback>? semanticActions;

  const V3CategoryListRow({
    super.key,
    this.semanticActions,
    required this.label,
    required this.meta,
    required this.total,
    required this.onTap,
  });

  // Figma 692:13308: the square and the amount sit on the name's line; at
  // large text the amount goes under the words.
  Widget _layout(double textScale, bool hasTotal) {
    final square = Padding(
      padding: const EdgeInsets.only(top: V3Space.xs + V3Space.xxs),
      child: V3CategorySquare(label: label),
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: V3Text.rowTitle.copyWith(color: V3Colors.ink)),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: meta,
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
    final amount = hasTotal
        ? CoveAmount(
            amount: total,
            compact: false,
            style: V3Text.monoAmount,
            color: V3Colors.ink,
          )
        : null;
    if (textScale > 1.35) {
      return CoveReflowRow(
        leading: square,
        leadingGap: V3Space.gridGap,
        trailingGap: V3Space.gridGap,
        stackGap: V3Space.xs,
        allowStack: true,
        body: body,
        trailing: amount,
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        square,
        const SizedBox(width: V3Space.gridGap),
        Expanded(child: body),
        if (amount != null) ...[const SizedBox(width: V3Space.gridGap), amount],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final hasTotal = total > 0;
    return Semantics(
      container: true,
      button: true,
      onTap: onTap,
      customSemanticsActions: semanticActions,
      label: hasTotal
          ? '$label, ₹${formatCoveAmount(total)}, $meta'
          : '$label, $meta',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
              child: _layout(textScale, hasTotal),
            ),
          ),
        ),
      ),
    );
  }
}
