import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_dropdown_menu.dart';
import '../widgets/v3_page_header.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';

/// The month pill on Spends and Money, with its drop-down (`V3.13d`, change
/// 45; Figma "Cove · Spends · Month dropdown (from the October pill)"
/// `692:18226`, menu `692:18379`; prototype `wave8.js` `monthPill`).
///
/// Tapping the pill opens [V3MonthMenu] right under it. A past month closes
/// the menu and calls [onOpenReport] with its `'YYYY-MM'`; the month you are
/// in, an outside tap or Back just close it.
class V3MonthMenuButton extends StatefulWidget {
  final String label;
  final ValueChanged<String> onOpenReport;

  const V3MonthMenuButton({
    super.key,
    required this.label,
    required this.onOpenReport,
  });

  @override
  State<V3MonthMenuButton> createState() => _V3MonthMenuButtonState();
}

class _V3MonthMenuButtonState extends State<V3MonthMenuButton> {
  final GlobalKey _anchorKey = GlobalKey();
  bool _open = false;

  Future<void> _toggle() async {
    if (_open) {
      V3MenuHost.close();
      return;
    }
    final box = _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _open = true);
    final picked = await V3MenuHost.show<String>(
      context: context,
      anchor: anchor,
      width: V3Size.monthMenuWidth,
      // NO-FRAME: the screen reader's close action for the month menu
      // (V3.13d; words modelled on the old month picker's dismiss label).
      barrierLabel: 'Close month menu',
      builder: (_) => UncontrolledProviderScope(
        container: ProviderScope.containerOf(context, listen: false),
        child: const V3MonthMenu(),
      ),
    );
    if (!mounted) return;
    setState(() => _open = false);
    if (picked != null) widget.onOpenReport(picked);
  }

  @override
  Widget build(BuildContext context) {
    return V3HeaderMonthPill(
      label: widget.label,
      anchorKey: _anchorKey,
      expanded: _open,
      semanticLabel: 'Month, ${widget.label}, menu',
      onTap: _toggle,
    );
  }
}

/// The month drop-down's content: **Pick a month**, one row per month
/// (newest first), the footer. Pops the picked past month's `'YYYY-MM'`;
/// the month you are in pops nothing.
class V3MonthMenu extends ConsumerWidget {
  static const ValueKey<String> menuKey = ValueKey<String>('v3_month_menu');
  static const ValueKey<String> listKey =
      ValueKey<String>('v3_month_menu_list');
  static const ValueKey<String> footerKey =
      ValueKey<String>('v3_month_menu_footer');
  static ValueKey<String> rowKey(String month) =>
      ValueKey<String>('v3_month_menu_row_$month');

  /// Test seam: the rows to show instead of [v3MonthPickerItemsProvider].
  final List<MonthPickerItem>? itemsOverride;

  const V3MonthMenu({super.key, this.itemsOverride});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<MonthPickerItem> items =
        itemsOverride ?? ref.watch(v3MonthPickerItemsProvider);
    // PROPOSED 1 (V3.13d): past six rows the list scrolls inside the menu.
    // NO-FRAME: the menu with more than six months, and at 200 percent text
    // (the frame shows three rows at 1x; rows grow, the list scrolls).
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final maxListHeight = items.length > V3Size.monthMenuMaxRows
        ? V3Size.monthMenuMaxRows * V3Size.monthMenuRowHeight * scale
        : double.infinity;

    return Semantics(
      key: menuKey,
      container: true,
      explicitChildNodes: true,
      label: 'Pick a month',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              V3Space.gridGap,
              V3Space.sheetTopPadding,
              V3Space.gridGap,
              V3Space.navPadding,
            ),
            child: ExcludeSemantics(
              child: Text(
                'PICK A MONTH',
                style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              ),
            ),
          ),
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxListHeight),
              child: SingleChildScrollView(
                key: listKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Semantics(
                        sortKey: OrdinalSortKey(i.toDouble()),
                        child: _V3MonthMenuRow(
                          key: rowKey(items[i].month),
                          item: items[i],
                          onTap: () => Navigator.of(context).pop(
                            items[i].isCurrentMonth ? null : items[i].month,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const ColoredBox(
            color: V3Colors.line,
            child: SizedBox(height: V3Size.hairline, width: double.infinity),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              V3Space.gridGap,
              V3Space.sm,
              V3Space.gridGap,
              V3Space.sm,
            ),
            child: Text(
              'Past months open their report.',
              key: footerKey,
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
          ),
        ],
      ),
    );
  }
}

/// The state line's colour (`.mo-m.burnt`, `.mo-m.good` = `status/good-text`).
Color v3MonthMenuStateColour(MonthPickerStatusTone tone) => switch (tone) {
  MonthPickerStatusTone.burnt => V3Colors.burnt,
  MonthPickerStatusTone.good => V3Colors.goodText,
  MonthPickerStatusTone.neutral => V3Colors.graphite,
};

/// What the screen reader says for a row: "October, Now, runs out 27
/// October, ₹38,420".
String v3MonthMenuRowLabel(MonthPickerItem item) {
  final parts = <String>[item.title];
  if (item.statusLine.isNotEmpty) {
    var spoken = item.statusLine.replaceAll(' · ', ', ');
    final short = ' ${item.totals.monthShort}';
    if (spoken.endsWith(short)) {
      spoken =
          '${spoken.substring(0, spoken.length - short.length)} '
          '${fullSpendMonthName(parseSpendMonthKey(item.month).month)}';
    }
    parts.add(spoken);
  }
  parts.add('₹${formatCoveAmount(item.spent)}');
  return parts.join(', ');
}

class _V3MonthMenuRow extends StatelessWidget {
  final MonthPickerItem item;
  final VoidCallback onTap;

  const _V3MonthMenuRow({
    super.key,
    required this.item,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colour = v3MonthMenuStateColour(item.statusTone);
    final shape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      button: true,
      selected: item.isCurrentMonth,
      label: v3MonthMenuRowLabel(item),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: item.isCurrentMonth ? V3Colors.mist : Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: V3Size.monthMenuRowHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: V3Space.gridGap,
                vertical: V3Space.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        V3InlineMonoText(
                          text: item.title,
                          proseStyle: V3Text.pill.copyWith(
                            color: V3Colors.ink,
                          ),
                          monoStyle: V3Text.monoRow.copyWith(
                            color: V3Colors.ink,
                          ),
                        ),
                        if (item.statusLine.isNotEmpty) ...[
                          const SizedBox(height: V3Space.xxs),
                          V3InlineMonoText(
                            text: item.statusLine,
                            proseStyle: V3Text.small.copyWith(color: colour),
                            monoStyle: V3Text.monoSmall.copyWith(
                              color: colour,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: V3Space.sheetTopPadding),
                  CoveAmount(
                    amount: item.spent,
                    style: V3Text.monoRow.copyWith(
                      fontWeight: FontWeight.w400,
                    ),
                    color: V3Colors.ink,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
