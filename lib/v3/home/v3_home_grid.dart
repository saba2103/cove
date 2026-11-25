import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';
import 'home_widget_registry.dart';
import 'v3_home_data.dart';

/// Packs available [HomeWidgetKind] cards into a two-column Home grid (`486:11475`):
/// - At `393dp` viewport (`353dp` content width), two `half` columns sit `12dp`
///   ([V3Space.gridGap]) apart (`170.5dp` each) and `wide` widgets span all
///   `353dp`.
/// - Rows pack densely top to bottom (`12dp` vertical gap); a solo `half`
///   widget in an unpaired row keeps its half-column width (`486:11634`).
/// - Under large accessibility text scales (`>= 1.5x`, e.g. `2.0x` WCAG 1.4.4),
///   `half` cards stack to full width so enlarged figures never clip or overflow.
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

  /// Packs [kinds] into ordered rows: either a full-width `[wide]` row or a
  /// one/two-item `[half, half?]` row (dense bin-packing matching `home.js`).
  static List<List<HomeWidgetKind>> packRows(
    List<HomeWidgetKind> kinds, {
    bool stackHalfCards = false,
  }) {
    if (stackHalfCards) {
      return kinds.map((k) => <HomeWidgetKind>[k]).toList(growable: false);
    }

    final rows = <List<HomeWidgetKind>>[];
    int? openHalfRowIndex;

    for (final kind in kinds) {
      final size = HomeWidgetRegistry.specFor(kind).size;
      if (size == HomeWidgetSize.wide) {
        rows.add(<HomeWidgetKind>[kind]);
      } else {
        if (openHalfRowIndex != null) {
          rows[openHalfRowIndex].add(kind);
          openHalfRowIndex = null;
        } else {
          openHalfRowIndex = rows.length;
          rows.add(<HomeWidgetKind>[kind]);
        }
      }
    }

    return rows;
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
    final packedRows = packRows(
      visibleKinds,
      stackHalfCards: stackHalfCards,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : V3Size.contentDesignWidth;
        final halfWidth = halfColumnWidthFor(totalWidth);

        final rowWidgets = <Widget>[];
        for (var i = 0; i < packedRows.length; i++) {
          if (i > 0) {
            rowWidgets.add(const SizedBox(height: V3Space.gridGap));
          }
          final rowKinds = packedRows[i];
          if (rowKinds.length == 1) {
            final kind = rowKinds.first;
            final spec = HomeWidgetRegistry.specFor(kind);
            final child = KeyedSubtree(
              key: slotKey(kind),
              child: spec.builder(context, data),
            );
            if (spec.size == HomeWidgetSize.wide || stackHalfCards) {
              rowWidgets.add(
                SizedBox(
                  width: totalWidth,
                  child: child,
                ),
              );
            } else {
              rowWidgets.add(
                Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: halfWidth,
                    child: child,
                  ),
                ),
              );
            }
          } else {
            final leftKind = rowKinds[0];
            final rightKind = rowKinds[1];
            final leftSpec = HomeWidgetRegistry.specFor(leftKind);
            final rightSpec = HomeWidgetRegistry.specFor(rightKind);

            rowWidgets.add(
              _EqualHeightPairRow(
                halfWidth: halfWidth,
                gap: V3Space.gridGap,
                left: KeyedSubtree(
                  key: slotKey(leftKind),
                  child: leftSpec.builder(context, data),
                ),
                right: KeyedSubtree(
                  key: slotKey(rightKind),
                  child: rightSpec.builder(context, data),
                ),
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
/// to match the taller card's height without invoking speculative intrinsic
/// dimension passes (compatible with `LayoutBuilder` children such as `V3TickBar`).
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
