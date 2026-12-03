import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';

/// Grows the hit area and the screen-reader box of a small control to
/// [V3Size.minTapTarget] square without changing the layout, so a 36dp tab or
/// a 44dp tick keeps its frame size (rule 6) and still meets the 48dp target.
///
/// The control's own [Semantics] merges into this node. Taps in the grown
/// ring go to the control's centre. The ring only reaches as far as the
/// parents let a tap through.
class V3MinTapArea extends SingleChildRenderObjectWidget {
  const V3MinTapArea({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderV3MinTapArea();
}

class _RenderV3MinTapArea extends RenderProxyBox {
  Rect get _area {
    final dx = math.max(0.0, V3Size.minTapTarget - size.width) / 2;
    final dy = math.max(0.0, V3Size.minTapTarget - size.height) / 2;
    return Rect.fromLTRB(-dx, -dy, size.width + dx, size.height + dy);
  }

  @override
  Rect get semanticBounds => _area;

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = true
      ..isMergingSemanticsOfDescendants = true;
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null || !_area.contains(position)) return false;
    final inside = size.contains(position)
        ? position
        : size.center(Offset.zero);
    if (!child.hitTest(result, position: inside)) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}
