import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';
import 'home_widget_registry.dart';
import 'v3_home_data.dart';

/// Visual block emitted by [V3HomeGrid]'s dense 2-column bin-packer.
sealed class _PackedGridBlock {
  const _PackedGridBlock();
}

final class _WideBlock extends _PackedGridBlock {
  final HomeWidgetKind kind;
  const _WideBlock(this.kind);
}

final class _SingleHalfBlock extends _PackedGridBlock {
  final HomeWidgetKind kind;
  final int column;
  const _SingleHalfBlock(this.kind, {required this.column});
}

final class _PairHalfBlock extends _PackedGridBlock {
  final HomeWidgetKind left;
  final HomeWidgetKind right;
  const _PairHalfBlock({required this.left, required this.right});
}

final class _TallSpanBlock extends _PackedGridBlock {
  final HomeWidgetKind tallKind;
  final int tallColumn; // 0 = left, 1 = right
  final List<HomeWidgetKind> companionHalfs; // 0, 1, or 2 half widgets

  const _TallSpanBlock({
    required this.tallKind,
    required this.tallColumn,
    required this.companionHalfs,
  });
}

/// Packs available [HomeWidgetKind] cards into a two-column Home grid (`486:11475`):
/// - At `393dp` viewport (`353dp` content width), two `half` columns sit `12dp`
///   ([V3Space.gridGap]) apart (`170.5dp` each), `wide` widgets span all
///   `353dp`, and `isTall` widgets (`Habit`) span two rows (`340dp`) alongside
///   up to two stacked `half` cards in the opposite column (`486:11481`).
/// - Under large accessibility text scales (`>= 1.5x`, e.g. `2.0x` WCAG 1.4.4),
///   all cards stack cleanly into single-column rows so enlarged figures never
///   clip or overflow.
class V3HomeGrid extends StatelessWidget {
  final V3HomeData data;
  final List<HomeWidgetKind>? order;

  const V3HomeGrid({
    super.key,
    required this.data,
    this.order,
  });

  static ValueKey<String> slotKey(HomeWidgetKind kind) =>
      ValueKey<String>('v3_home_slot_${kind.name}');

  /// Computes half-column card width for a given [contentWidth] (`(w - 12) / 2`).
  static double halfColumnWidthFor(double contentWidth) =>
      math.max(0.0, (contentWidth - V3Space.gridGap) / 2.0);

  /// Dense 2-column `(row, col)` placement matching `home.js` lines 111–114.
  static List<_PackedGridBlock> _packBlocks(
    List<HomeWidgetKind> kinds, {
    required bool stackHalfCards,
  }) {
    if (stackHalfCards) {
      return kinds.map(_WideBlock.new).toList(growable: false);
    }

    final grid = <List<HomeWidgetKind?>>[];
    final placements = <HomeWidgetKind, ({int r, int c, int w, int h})>{};

    bool isFree(int r, int c) {
      if (r >= grid.length) return true;
      return grid[r][c] == null;
    }

    void occupy(int r, int c, HomeWidgetKind kind) {
      while (grid.length <= r) {
        grid.add(<HomeWidgetKind?>[null, null]);
      }
      grid[r][c] = kind;
    }

    for (final kind in kinds) {
      final spec = HomeWidgetRegistry.specFor(kind);
      final w = spec.size == HomeWidgetSize.wide ? 2 : 1;
      var h = spec.isTall ? 2 : 1;

      // Avoid placing two tall widgets overlapping across staggered rows; if the
      // opposite column already holds an unaligned tall span at r, keep scanning.
      for (var r = 0; ; r++) {
        var placed = false;
        for (var c = 0; c + w <= 2; c++) {
          var fits = true;
          for (var dy = 0; dy < h; dy++) {
            for (var dx = 0; dx < w; dx++) {
              if (!isFree(r + dy, c + dx)) {
                fits = false;
                break;
              }
            }
            if (!fits) break;
          }
          // Prevent staggered 2-row overlap across rows (where one tall starts
          // at r-1 and another starts at r).
          if (fits && h == 2 && r > 0) {
            final otherCol = 1 - c;
            final aboveOther = grid.length > r ? grid[r][otherCol] : null;
            if (aboveOther != null) {
              final p = placements[aboveOther]!;
              if (p.h == 2 && p.r != r) {
                fits = false;
              }
            }
          }
          if (fits) {
            for (var dy = 0; dy < h; dy++) {
              for (var dx = 0; dx < w; dx++) {
                occupy(r + dy, c + dx, kind);
              }
            }
            placements[kind] = (r: r, c: c, w: w, h: h);
            placed = true;
            break;
          }
        }
        if (placed) break;
      }
    }

    final blocks = <_PackedGridBlock>[];
    var r = 0;
    while (r < grid.length) {
      final left = grid[r][0];
      final right = grid[r][1];

      if (left == null && right == null) {
        r++;
        continue;
      }

      if (left != null && left == right) {
        blocks.add(_WideBlock(left));
        r++;
        continue;
      }

      final leftP = left != null ? placements[left] : null;
      final rightP = right != null ? placements[right] : null;

      if (leftP != null && leftP.h == 2 && leftP.r == r) {
        final companions = <HomeWidgetKind>[];
        if (right != null) companions.add(right);
        if (r + 1 < grid.length) {
          final lowerRight = grid[r + 1][1];
          if (lowerRight != null && lowerRight != right) {
            companions.add(lowerRight);
          }
        }
        blocks.add(
          _TallSpanBlock(
            tallKind: left!,
            tallColumn: 0,
            companionHalfs: companions,
          ),
        );
        r += 2;
        continue;
      }

      if (rightP != null && rightP.h == 2 && rightP.r == r) {
        final companions = <HomeWidgetKind>[];
        if (left != null) companions.add(left);
        if (r + 1 < grid.length) {
          final lowerLeft = grid[r + 1][0];
          if (lowerLeft != null && lowerLeft != left) {
            companions.add(lowerLeft);
          }
        }
        blocks.add(
          _TallSpanBlock(
            tallKind: right!,
            tallColumn: 1,
            companionHalfs: companions,
          ),
        );
        r += 2;
        continue;
      }

      if (left != null && right != null) {
        blocks.add(_PairHalfBlock(left: left, right: right));
      } else if (left != null) {
        blocks.add(_SingleHalfBlock(left, column: 0));
      } else if (right != null) {
        blocks.add(_SingleHalfBlock(right, column: 1));
      }
      r++;
    }

    return blocks;
  }

  @override
  Widget build(BuildContext context) {
    final visibleKinds = HomeWidgetRegistry.resolveAvailableKinds(
      data,
      order: order ?? HomeWidgetRegistry.defaultOrder,
    );
    if (visibleKinds.isEmpty) {
      return const SizedBox.shrink();
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackHalfCards = textScale >= 1.5;
    final blocks = _packBlocks(
      visibleKinds,
      stackHalfCards: stackHalfCards,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : V3Size.contentDesignWidth;
        final halfWidth = halfColumnWidthFor(totalWidth);

        Widget buildSlot(HomeWidgetKind kind) {
          final spec = HomeWidgetRegistry.specFor(kind);
          return KeyedSubtree(
            key: slotKey(kind),
            child: spec.builder(context, data),
          );
        }

        final rowWidgets = <Widget>[];
        for (var i = 0; i < blocks.length; i++) {
          if (i > 0) {
            rowWidgets.add(const SizedBox(height: V3Space.gridGap));
          }
          final block = blocks[i];
          switch (block) {
            case _WideBlock(:final kind):
              rowWidgets.add(
                SizedBox(
                  width: totalWidth,
                  child: buildSlot(kind),
                ),
              );
            case _SingleHalfBlock(:final kind, :final column):
              rowWidgets.add(
                Align(
                  alignment:
                      column == 0 ? Alignment.topLeft : Alignment.topRight,
                  child: SizedBox(
                    width: halfWidth,
                    child: buildSlot(kind),
                  ),
                ),
              );
            case _PairHalfBlock(:final left, :final right):
              rowWidgets.add(
                _EqualHeightPairRow(
                  halfWidth: halfWidth,
                  gap: V3Space.gridGap,
                  left: buildSlot(left),
                  right: buildSlot(right),
                ),
              );
            case _TallSpanBlock(
                :final tallKind,
                :final tallColumn,
                :final companionHalfs,
              ):
              rowWidgets.add(
                _TallTwoRowBlock(
                  halfWidth: halfWidth,
                  gap: V3Space.gridGap,
                  tallInLeftColumn: tallColumn == 0,
                  tallChild: buildSlot(tallKind),
                  companionChildren: companionHalfs
                      .map(buildSlot)
                      .toList(growable: false),
                ),
              );
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: rowWidgets,
        );
      },
    );
  }
}

/// Lays out two half-width children side by side and stretches the shorter card
/// to match the taller card's height without speculative intrinsic passes.
class _EqualHeightPairRow extends MultiChildRenderObjectWidget {
  final double halfWidth;
  final double gap;

  _EqualHeightPairRow({
    required this.halfWidth,
    required this.gap,
    required Widget left,
    required Widget right,
  }) : super(children: <Widget>[left, right]);

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderEqualHeightPairRow(
      halfWidth: halfWidth,
      gap: gap,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderEqualHeightPairRow renderObject,
  ) {
    renderObject
      ..halfWidth = halfWidth
      ..gap = gap;
  }
}

class _PairParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderEqualHeightPairRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _PairParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _PairParentData> {
  _RenderEqualHeightPairRow({
    required double halfWidth,
    required double gap,
  }) {
    _halfWidth = halfWidth;
    _gap = gap;
  }

  late double _halfWidth;
  late double _gap;

  double get halfWidth => _halfWidth;
  set halfWidth(double value) {
    if (_halfWidth == value) return;
    _halfWidth = value;
    markNeedsLayout();
  }

  double get gap => _gap;
  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PairParentData) {
      child.parentData = _PairParentData();
    }
  }

  @override
  void performLayout() {
    final left = firstChild;
    final right = left == null ? null : childAfter(left);
    if (left == null || right == null) {
      size = constraints.smallest;
      return;
    }

    final looseCol = BoxConstraints(
      minWidth: _halfWidth,
      maxWidth: _halfWidth,
    );
    left.layout(looseCol, parentUsesSize: true);
    right.layout(looseCol, parentUsesSize: true);

    final rowHeight = math.max(left.size.height, right.size.height);
    final tightCol = BoxConstraints.tightFor(
      width: _halfWidth,
      height: rowHeight,
    );
    if ((left.size.height - rowHeight).abs() > 0.01) {
      left.layout(tightCol, parentUsesSize: true);
    }
    if ((right.size.height - rowHeight).abs() > 0.01) {
      right.layout(tightCol, parentUsesSize: true);
    }

    (left.parentData! as _PairParentData).offset = Offset.zero;
    (right.parentData! as _PairParentData).offset = Offset(_halfWidth + _gap, 0);

    size = constraints.constrain(Size(_halfWidth * 2 + _gap, rowHeight));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}

/// Lays out a two-row tall half-width child (`Habit`) in one column alongside
/// `0`, `1`, or `2` stacked `half` cards (`gap` apart) in the opposite column.
class _TallTwoRowBlock extends MultiChildRenderObjectWidget {
  final double halfWidth;
  final double gap;
  final bool tallInLeftColumn;

  _TallTwoRowBlock({
    required this.halfWidth,
    required this.gap,
    required this.tallInLeftColumn,
    required Widget tallChild,
    required List<Widget> companionChildren,
  }) : super(children: <Widget>[tallChild, ...companionChildren]);

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderTallTwoRowBlock(
      halfWidth: halfWidth,
      gap: gap,
      tallInLeftColumn: tallInLeftColumn,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderTallTwoRowBlock renderObject,
  ) {
    renderObject
      ..halfWidth = halfWidth
      ..gap = gap
      ..tallInLeftColumn = tallInLeftColumn;
  }
}

class _RenderTallTwoRowBlock extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _PairParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _PairParentData> {
  _RenderTallTwoRowBlock({
    required double halfWidth,
    required double gap,
    required bool tallInLeftColumn,
  }) {
    _halfWidth = halfWidth;
    _gap = gap;
    _tallInLeftColumn = tallInLeftColumn;
  }

  late double _halfWidth;
  late double _gap;
  late bool _tallInLeftColumn;

  double get halfWidth => _halfWidth;
  set halfWidth(double value) {
    if (_halfWidth == value) return;
    _halfWidth = value;
    markNeedsLayout();
  }

  double get gap => _gap;
  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  bool get tallInLeftColumn => _tallInLeftColumn;
  set tallInLeftColumn(bool value) {
    if (_tallInLeftColumn == value) return;
    _tallInLeftColumn = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PairParentData) {
      child.parentData = _PairParentData();
    }
  }

  @override
  void performLayout() {
    final tall = firstChild;
    if (tall == null) {
      size = constraints.smallest;
      return;
    }

    final looseCol = BoxConstraints(
      minWidth: _halfWidth,
      maxWidth: _halfWidth,
    );
    tall.layout(looseCol, parentUsesSize: true);

    final companions = <RenderBox>[];
    var cursor = childAfter(tall);
    while (cursor != null) {
      cursor.layout(looseCol, parentUsesSize: true);
      companions.add(cursor);
      cursor = childAfter(cursor);
    }

    var companionStackHeight = 0.0;
    for (var i = 0; i < companions.length; i++) {
      if (i > 0) companionStackHeight += _gap;
      companionStackHeight += companions[i].size.height;
    }

    final blockHeight = math.max(tall.size.height, companionStackHeight);
    if ((tall.size.height - blockHeight).abs() > 0.01) {
      tall.layout(
        BoxConstraints.tightFor(width: _halfWidth, height: blockHeight),
        parentUsesSize: true,
      );
    }

    // If two companion half cards sit beside a taller Habit card, stretch the
    // second companion so the bottom edges of both columns align flush.
    if (companions.length == 2 && companionStackHeight + 0.01 < blockHeight) {
      final secondTargetHeight =
          math.max(0.0, blockHeight - companions[0].size.height - _gap);
      companions[1].layout(
        BoxConstraints.tightFor(width: _halfWidth, height: secondTargetHeight),
        parentUsesSize: true,
      );
    }

    final tallX = _tallInLeftColumn ? 0.0 : _halfWidth + _gap;
    final compX = _tallInLeftColumn ? _halfWidth + _gap : 0.0;

    (tall.parentData! as _PairParentData).offset = Offset(tallX, 0);

    var compY = 0.0;
    for (var i = 0; i < companions.length; i++) {
      (companions[i].parentData! as _PairParentData).offset =
          Offset(compX, compY);
      compY += companions[i].size.height + _gap;
    }

    size = constraints.constrain(Size(_halfWidth * 2 + _gap, blockHeight));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}
