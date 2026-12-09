import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../home/home_headline.dart';
import '../spends/budget_months.dart';
import '../spends/spend_category_guess.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../spends/v3_category_form.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_icons.dart';
import '../widgets/v3_sheet.dart';
import 'v3_inline_mono_text.dart';

/// This month's use of each category, keyed by [v3CategoryKey] (change 20).
final v3SpendCategoryUseThisMonthProvider = Provider<Map<String, int>>((ref) {
  final month = formatBudgetMonthKey(ref.watch(homeClockNowProvider));
  return countV3SpendCategoryUse(ref.watch(v3MonthSpendsProvider(month)));
});

/// Past spends' names for Cove's guess, built once per spends snapshot
/// (V3.16j item 7): a key in the name field looks up, it does not rescan.
final v3SpendNameIndexProvider = Provider<V3SpendNameIndex>((ref) {
  return V3SpendNameIndex.build(ref.watch(v3AllDayToDaySpendsProvider));
});

/// Every visible category, most used this month first (change 20).
final v3RankedSpendCategoriesProvider = Provider<List<String>>((ref) {
  return rankV3SpendCategories(
    categories: <String>[
      for (final c in ref.watch(v3PickerCategoriesProvider)) c.label,
    ],
    counts: ref.watch(v3SpendCategoryUseThisMonthProvider),
  );
});

/// One category square on New spend (change 20; `style.css` `.ct`): the
/// category colour (8, radius 2) before the name; picked = `paper` + 1.5
/// `ink`. The hit area is at least [V3Size.minTapTarget] high.
class V3SpendCategoryTile extends StatelessWidget {
  final String label;
  final bool selected;
  final bool suggested;
  final VoidCallback onTap;
  final double height;
  final int? count;
  final bool dashed;
  final Widget? trailing;
  final String? semanticLabel;

  const V3SpendCategoryTile({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.suggested = false,
    this.height = V3Size.categoryTileHeight,
    this.count,
    this.dashed = false,
    this.trailing,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final isCategory = trailing == null && !dashed;
    final labelStyle = (selected ? V3Text.pill : V3Text.secondary).copyWith(
      color: selected || !isCategory ? V3Colors.ink : V3Colors.graphite,
      fontWeight: isCategory ? null : FontWeight.w600,
    );
    final side = selected
        ? const BorderSide(color: V3Colors.ink, width: V3Size.iconStroke)
        : dashed
        ? BorderSide.none
        : const BorderSide(color: V3Colors.midMark, width: V3Size.hairline);
    final shape = CoveShape.border(
      V3Radius.categoryTile,
      smoothing: V3Radius.smoothing,
    );

    Widget body = Row(
      mainAxisAlignment: isCategory
          ? MainAxisAlignment.start
          : MainAxisAlignment.center,
      children: [
        if (isCategory) ...[
          Container(
            width: V3Space.sm,
            height: V3Space.sm,
            decoration: CoveShape.decoration(
              V3Space.xxs,
              color: resolveV3SpendCategoryColor(label),
              smoothing: V3Radius.smoothing,
            ),
          ),
          const SizedBox(width: V3Space.sm),
        ],
        if (count != null)
          Expanded(child: Text(label, style: labelStyle))
        else
          Flexible(child: Text(label, style: labelStyle)),
        if (count != null && count! > 0) ...[
          const SizedBox(width: V3Space.sm),
          Text(
            '$count',
            style: V3Text.monoSmall.copyWith(color: V3Colors.midText),
          ),
        ],
        ?trailing,
      ],
    );

    body = DecoratedBox(
      decoration: CoveShape.decoration(
        V3Radius.categoryTile,
        color: selected ? V3Colors.paper : Colors.transparent,
        side: side,
        smoothing: V3Radius.smoothing,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: V3Space.gridGap,
            vertical: V3Space.xs,
          ),
          child: Center(heightFactor: 1.0, child: body),
        ),
      ),
    );
    if (dashed) {
      body = CustomPaint(
        foregroundPainter: const _DashedTilePainter(color: V3Colors.midMark),
        child: body,
      );
    }

    final String semantics;
    if (semanticLabel != null) {
      semantics = semanticLabel!;
    } else {
      final countPart = count != null && count! > 0 ? ', $count this month' : '';
      semantics = 'Category, $label${suggested ? ', suggested' : ''}$countPart';
    }

    return Semantics(
      button: true,
      selected: isCategory ? selected : null,
      label: semantics,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.max(height, V3Size.minTapTarget),
            ),
            child: Center(heightFactor: 1.0, child: body),
          ),
        ),
      ),
    );
  }
}

/// `More ›` square closing the grid (`Chip/More` 692:18549).
class V3SpendCategoryMoreTile extends StatelessWidget {
  final VoidCallback onTap;

  const V3SpendCategoryMoreTile({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return V3SpendCategoryTile(
      label: 'More',
      onTap: onTap,
      semanticLabel: 'More categories',
      trailing: const Padding(
        padding: EdgeInsets.only(left: V3Space.xs),
        child: V3Icon(
          icon: V3IconKey.chevronRight,
          size: V3Space.cardPadding,
          color: V3Colors.ink,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

/// "1b More: every category" (692:19155; change 20, `wave6.js`
/// `SHEETS.catAll`): every category two to a row with this month's count,
/// and `+ New` opening the New category form. Pops with the picked label.
class V3SpendCategoryMoreSheet extends ConsumerWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_spend_category_more_sheet');
  static const ValueKey<String> newTileKey =
      ValueKey<String>('v3_spend_category_more_new');

  static ValueKey<String> tileKey(String label) =>
      ValueKey<String>('v3_spend_category_more_$label');

  final String? selected;

  /// Opens New category; defaults to [V3CategoryEdit.openNew].
  final Future<void> Function(BuildContext context)? openNewCategory;

  const V3SpendCategoryMoreSheet({
    super.key,
    this.selected,
    this.openNewCategory,
  });

  static Future<String?> show(
    BuildContext context, {
    String? selected,
  }) {
    return V3Sheet.show<String>(
      context: context,
      barrierLabel: 'Close',
      builder: (_) => V3SpendCategoryMoreSheet(selected: selected),
    );
  }

  Future<void> _addNew(BuildContext context, WidgetRef ref) async {
    final before = <String>{
      for (final c in ref.read(v3PickerCategoriesProvider))
        v3CategoryKey(c.label),
    };
    await (openNewCategory ?? V3CategoryEdit.openNew)(context);
    if (!context.mounted) return;
    for (final c in ref.read(v3PickerCategoriesProvider)) {
      if (!before.contains(v3CategoryKey(c.label))) {
        Navigator.of(context).pop(c.label);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(v3PickerCategoriesProvider);
    final counts = ref.watch(v3SpendCategoryUseThisMonthProvider);
    final oneWide = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;

    final tiles = <Widget>[
      for (final c in categories)
        V3SpendCategoryTile(
          key: tileKey(c.label),
          label: c.label,
          height: V3Size.categoryAllTileHeight,
          selected: selected != null &&
              v3CategoryKey(selected) == v3CategoryKey(c.label),
          count: counts[v3CategoryKey(c.label)] ?? 0,
          onTap: () => Navigator.of(context).pop(c.label),
        ),
      V3SpendCategoryTile(
        key: newTileKey,
        label: '+ New',
        height: V3Size.categoryAllTileHeight,
        dashed: true,
        semanticLabel: 'New category',
        onTap: () => _addNew(context, ref),
      ),
    ];

    return V3Sheet(
      key: sheetKey,
      capsLabel: 'CATEGORY',
      title: 'Pick one',
      semanticLabel: 'Pick a category',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: V3Space.gridGap),
          _V3TileGrid(
            columns: oneWide ? 1 : 2,
            rowGap: V3Space.sheetTopPadding,
            children: tiles,
          ),
          const SizedBox(height: V3Space.gridGap),
          V3InlineMonoText(
            text: 'The number is how many times you used it this month.',
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ],
      ),
    );
  }
}

/// Lays [children] out [columns] wide, each cell the same width.
class V3SpendCategoryGrid extends StatelessWidget {
  final int columns;
  final List<Widget> children;

  const V3SpendCategoryGrid({
    super.key,
    required this.columns,
    required this.children,
  });

  @override
  Widget build(BuildContext context) =>
      _V3TileGrid(columns: columns, children: children);
}

class _V3TileGrid extends StatelessWidget {
  final int columns;
  final double rowGap;
  final List<Widget> children;

  const _V3TileGrid({
    required this.columns,
    required this.children,
    this.rowGap = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      if (i > 0 && rowGap > 0) rows.add(SizedBox(height: rowGap));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = 0; j < columns; j++) ...[
              if (j > 0) const SizedBox(width: V3Space.sm),
              Expanded(
                child: i + j < children.length
                    ? children[i + j]
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _DashedTilePainter extends CustomPainter {
  final Color color;

  const _DashedTilePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    const strokeW = V3Size.hairline;
    const inset = strokeW / 2.0;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      math.max(0.0, size.width - strokeW),
      math.max(0.0, size.height - strokeW),
    );
    final outline = smoothCornerPath(
      rect,
      radius: V3Radius.categoryTile,
      smoothing: V3Radius.smoothing,
    );
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final metric in outline.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + V3Space.xs, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += V3Space.xs * 2;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedTilePainter oldDelegate) =>
      oldDelegate.color != color;
}
