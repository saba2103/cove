import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../add/v3_inline_mono_text.dart';
import '../reports/report_providers.dart';
import '../reports/v3_month_report_sheet.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';

/// Bottom sheet opened by the Spends page's month pill (`V3.2j` item 3 &
/// `V3.3g` item 2; Figma `486:14713` `Cove · Spends · Month picker (from the
/// October pill)` and `03-prototype/src/spends.js` `SHEETS.monthPick`):
///
/// - Offers every month `<= currentMonth` that has spends or a budget (`V3.2a`
///   reading rule, so an old month always shows the budget it had).
/// - The current month is always present (never left blank, even on Day one).
/// - Future months (`> currentMonth`) are never offered.
/// - Tapping a month selects it (`onSelectMonth`) and dismisses the sheet.
/// - Completed months (`!isCurrentMonth`) expose a `"Report"` entry (`V3.3g`
///   item 2) that opens [V3MonthReportSheet] for that month.
class V3SpendsMonthPickerSheet extends ConsumerWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_spends_month_picker_sheet');
  static const ValueKey<String> footerKey =
      ValueKey<String>('v3_spends_month_picker_footer');

  static ValueKey<String> monthRowKey(String monthKey) =>
      ValueKey<String>('v3_spends_month_picker_row_$monthKey');

  static ValueKey<String> monthReportButtonKey(String monthKey) =>
      ValueKey<String>('v3_spends_month_picker_report_$monthKey');

  final ValueChanged<MonthPickerItem>? onSelectMonth;
  final ValueChanged<MonthPickerItem>? onOpenReport;
  final VoidCallback? onDismiss;
  final List<MonthPickerItem>? itemsOverride;
  final BuildContext? hostContext;

  const V3SpendsMonthPickerSheet({
    super.key,
    this.onSelectMonth,
    this.onOpenReport,
    this.onDismiss,
    this.itemsOverride,
    this.hostContext,
  });

  /// Presents [V3SpendsMonthPickerSheet] over [V3Colors.scrim], returning the
  /// chosen [MonthPickerItem] (or `null` when dismissed or when `"Report"` is
  /// tapped to open [V3MonthReportSheet]).
  static Future<MonthPickerItem?> show({
    required BuildContext context,
  }) {
    return V3Sheet.show<MonthPickerItem>(
      context: context,
      barrierLabel: 'Dismiss month picker',
      builder: (sheetContext) => V3SpendsMonthPickerSheet(
        hostContext: context,
        onDismiss: () => Navigator.of(sheetContext).pop(),
        onSelectMonth: (item) => Navigator.of(sheetContext).pop(item),
        onOpenReport: (item) {
          Navigator.of(sheetContext).pop();
          if (context.mounted) {
            unawaited(
              V3MonthReportSheet.show(
                context: context,
                month: item.month,
              ),
            );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<MonthPickerItem> items =
        itemsOverride ?? ref.watch(v3MonthPickerItemsProvider);
    final selectedMonth = ref.watch(v3EffectiveSpendMonthProvider);
    final reachableReports = itemsOverride != null
        ? null
        : ref.watch(v3ReachableReportMonthsProvider).toSet();

    void handleOpenReport(MonthPickerItem item) {
      if (onOpenReport != null) {
        onOpenReport!(item);
        return;
      }
      onDismiss?.call();
      final targetCtx =
          (hostContext != null && hostContext!.mounted) ? hostContext! : context;
      if (targetCtx.mounted) {
        unawaited(
          V3MonthReportSheet.show(
            context: targetCtx,
            month: item.month,
          ),
        );
      }
    }

    return V3Sheet(
      key: sheetKey,
      onDismiss: onDismiss,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'PICK A MONTH',
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            ),
          ),
          const SizedBox(height: V3Space.navPadding),
          for (final item in items)
            _V3MonthPickerRow(
              key: monthRowKey(item.month),
              item: item,
              isSelected: item.month == selectedMonth,
              onTap: onSelectMonth == null
                  ? null
                  : () => onSelectMonth!(item),
              onOpenReport: (!item.isCurrentMonth &&
                      (reachableReports == null ||
                          reachableReports.contains(item.month)))
                  ? () => handleOpenReport(item)
                  : null,
            ),
          const SizedBox(height: V3Space.cardPadding),
          Text(
            'Every month keeps its report. Tap one to open it.',
            key: footerKey,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ],
      ),
    );
  }
}

class _V3MonthPickerRow extends StatelessWidget {
  final MonthPickerItem item;
  final bool isSelected;
  final VoidCallback? onTap;
  final VoidCallback? onOpenReport;

  const _V3MonthPickerRow({
    super.key,
    required this.item,
    required this.isSelected,
    this.onTap,
    this.onOpenReport,
  });

  Color _statusColor() {
    switch (item.statusTone) {
      case MonthPickerStatusTone.burnt:
        return V3Colors.burnt;
      case MonthPickerStatusTone.good:
        return V3Colors.goodTextOnBg;
      case MonthPickerStatusTone.neutral:
        return V3Colors.graphite;
    }
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final statusColor = _statusColor();
    final spentStr = '₹${formatCoveAmount(item.spent)}';
    final semanticLabel = '${item.title}, $spentStr, ${item.statusLine}.';

    final bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3InlineMonoText(
          text: item.title,
          proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
          monoStyle: V3Text.monoAmount.copyWith(
            fontWeight: FontWeight.w600,
            color: V3Colors.ink,
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: item.statusLine,
          proseStyle: V3Text.small.copyWith(color: statusColor),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: statusColor,
          ),
        ),
      ],
    );

    final trailingAmount = CoveAmount(
      amount: item.spent,
      compact: false,
      style: V3Text.monoAmount,
      color: V3Colors.ink,
    );

    final rowBody = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
        child: Align(
          alignment: Alignment.centerLeft,
          child: CoveReflowRow(
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            allowStack: textScale > 1.35,
            body: bodyColumn,
            trailing: trailingAmount,
          ),
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColoredBox(
          color: V3Colors.line,
          child: SizedBox(height: V3Size.hairline, width: double.infinity),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Semantics(
                button: onTap != null,
                selected: isSelected,
                enabled: onTap != null,
                onTap: onTap,
                label: semanticLabel,
                excludeSemantics: true,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    customBorder: CoveShape.border(
                      V3Radius.iconPlate,
                      smoothing: V3Radius.smoothing,
                    ),
                    onTap: onTap,
                    child: rowBody,
                  ),
                ),
              ),
            ),
            if (onOpenReport != null) ...[
              const SizedBox(width: V3Space.xs),
              Semantics(
                button: true,
                enabled: true,
                onTap: onOpenReport,
                label: '${item.title} report',
                excludeSemantics: true,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: V3SpendsMonthPickerSheet.monthReportButtonKey(
                      item.month,
                    ),
                    customBorder: CoveShape.border(
                      V3Radius.pill,
                      smoothing: V3Radius.smoothing,
                    ),
                    onTap: onOpenReport,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: V3Size.minTapTarget,
                        minHeight: V3Size.minTapTarget,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: V3Space.sm,
                        ),
                        child: Center(
                          child: Text(
                            'Report',
                            style: V3Text.small.copyWith(
                              fontWeight: FontWeight.w600,
                              color: V3Colors.graphite,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
