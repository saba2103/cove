import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';

// NO-FRAME: pinned top row (V3.21d, PROPOSED 1). No frame shows a page
// scrolled; the row's ground and the hairline under it are Cove's own.

/// The page header as the first sliver of a page's scroll view, with its top
/// row pinned (`V3.21d`, Saba 13 Dec 2026: "only the top row").
///
/// The header scrolls as before, except the parts marked [V3Pinned] (the back
/// arrow, the title and the row's own controls): they stay where they sit at
/// the top of the page. Everything else in the header (the sub-line, a text
/// action) slides away under them. While anything is under the row, the row
/// gets the page's [color] behind it and a [V3Colors.line] hairline under it;
/// at offset zero it paints exactly as a plain [SliverToBoxAdapter].
///
/// A header with no [V3Pinned] in it (Home) is a plain box sliver.
class V3PinnedHeaderSliver extends SingleChildRenderObjectWidget {
  final Color color;

  const V3PinnedHeaderSliver({
    super.key,
    required this.color,
    required Widget super.child,
  });

  @override
  RenderV3PinnedHeader createRenderObject(BuildContext context) =>
      RenderV3PinnedHeader(color);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderV3PinnedHeader renderObject,
  ) {
    renderObject.color = color;
  }
}

/// Marks one part of a page header's top row as pinned. Outside a
/// [V3PinnedHeaderSliver] it is a plain pass-through.
///
/// With [onlyWhenRowDrops] the part pins only when the nearest
/// [V3PinCondition] above it says so (the title row's sub-line, when the
/// controls drop under it at large text or on 320).
class V3Pinned extends SingleChildRenderObjectWidget {
  final bool onlyWhenRowDrops;

  const V3Pinned({
    super.key,
    this.onlyWhenRowDrops = false,
    required Widget super.child,
  });

  @override
  RenderV3Pinned createRenderObject(BuildContext context) =>
      RenderV3Pinned(onlyWhenRowDrops);

  @override
  void updateRenderObject(BuildContext context, RenderV3Pinned renderObject) {
    renderObject.onlyWhenRowDrops = onlyWhenRowDrops;
  }
}

/// A layout that can move its controls under the title ([V3PageHeader]).
abstract interface class V3PinCondition {
  bool get pinsDroppedParts;
}

class RenderV3Pinned extends RenderProxyBox {
  RenderV3Pinned(this._onlyWhenRowDrops);

  bool _onlyWhenRowDrops;
  set onlyWhenRowDrops(bool v) {
    if (v == _onlyWhenRowDrops) return;
    _onlyWhenRowDrops = v;
    _host?.markNeedsLayout();
  }

  RenderV3PinnedHeader? _host;
  V3PinCondition? _condition;

  /// Whether this part pins at all (always, unless it waits for the drop).
  bool get isActive =>
      !_onlyWhenRowDrops || (_condition?.pinsDroppedParts ?? false);

  /// How far the host has slid the header; this part is drawn that much
  /// lower, so it stays put.
  double get _shift =>
      (_host != null && isActive) ? _host!.pinShift : 0.0;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    RenderObject? p = parent;
    while (p != null && p is! RenderV3PinnedHeader) {
      // Inside another pinned part: that one carries this one.
      if (p is RenderV3Pinned) return;
      if (_condition == null && p is V3PinCondition) {
        _condition = p as V3PinCondition;
      }
      p = p.parent;
    }
    _host = p as RenderV3PinnedHeader?;
    _host?._pins.add(this);
    _host?.markNeedsLayout();
  }

  @override
  void detach() {
    final host = _host;
    host?._pins.remove(this);
    if (host != null && host.attached) host.markNeedsLayout();
    _host = null;
    _condition = null;
    super.detach();
  }

  /// Read by the host during its layout (it is not this box's parent).
  double _height = 0.0;

  @override
  void performLayout() {
    super.performLayout();
    _height = size.height;
  }

  @override
  void markNeedsPaint() {
    super.markNeedsPaint();
    // The host draws this part while pinned; a repaint boundary between them
    // must not leave the host's copy stale.
    if (_shift > 0) _host?.markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_shift > 0) return; // The host draws it, above the sliding content.
    super.paint(context, offset);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (_shift > 0) return false; // The host hit-tests it where it is drawn.
    return super.hitTest(result, position: position);
  }

  /// Where this part is drawn: its layout place plus the shift, so anything
  /// that measures it (a menu's anchor, a test's tap) finds it on screen.
  @override
  Matrix4 getTransformTo(RenderObject? target) {
    final m = super.getTransformTo(target);
    final shift = _shift;
    if (shift > 0) m.translateByDouble(0.0, shift, 0.0, 1.0);
    return m;
  }

  /// Its place in the header's own layout, without the shift.
  Matrix4 _layoutTransformTo(RenderObject target) => super.getTransformTo(target);

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    super.applyPaintTransform(child, transform);
    final shift = _shift;
    if (shift > 0) transform.translateByDouble(0.0, shift, 0.0, 1.0);
  }
}

class RenderV3PinnedHeader extends RenderSliverSingleBoxAdapter {
  RenderV3PinnedHeader(this._color);

  final Set<RenderV3Pinned> _pins = <RenderV3Pinned>{};

  Color _color;
  set color(Color v) {
    if (v == _color) return;
    _color = v;
    markNeedsPaint();
  }

  double _pinShift = 0.0;
  double _childShift = 0.0;
  double _band = 0.0;

  /// How far the header has slid while its row stays put (0 at the top).
  double get pinShift => _pinShift;

  /// The pinned row's bottom, from the top of the page (0 with no row).
  double get pinnedExtent => _band;

  /// The hairline shows only while content is under the row.
  bool get showsHairline => _pinShift > 0;

  Iterable<RenderV3Pinned> get _activePins =>
      _pins.where((p) => p.attached && p.child != null && p.isActive);

  Offset _offsetOf(RenderV3Pinned pin) =>
      MatrixUtils.getAsTranslation(pin._layoutTransformTo(child!)) ??
      Offset.zero;

  @override
  void performLayout() {
    final box = child;
    if (box == null) {
      geometry = SliverGeometry.zero;
      return;
    }
    assert(constraints.axisDirection == AxisDirection.down);
    final c = constraints;
    box.layout(c.asBoxConstraints(), parentUsesSize: true);
    final extent = box.size.height;

    var band = 0.0;
    for (final pin in _activePins) {
      band = math.max(band, _offsetOf(pin).dy + pin._height);
    }
    band = math.min(band, extent);
    final s = c.scrollOffset;
    final double newShift;
    if (band <= 0) {
      newShift = 0.0;
      _childShift = s;
    } else {
      newShift = s.clamp(0.0, extent - band);
      _childShift = newShift;
    }
    if (newShift != _pinShift || band != _band) {
      _pinShift = newShift;
      _band = band;
      markNeedsSemanticsUpdate();
    }

    if (band <= 0) {
      final painted = calculatePaintOffset(c, from: 0.0, to: extent);
      geometry = SliverGeometry(
        scrollExtent: extent,
        paintExtent: painted,
        cacheExtent: calculateCacheOffset(c, from: 0.0, to: extent),
        maxPaintExtent: extent,
        hitTestExtent: painted,
        hasVisualOverflow: extent > c.remainingPaintExtent || s > 0.0,
      );
    } else {
      final paintExtent = math.min(extent - newShift, c.remainingPaintExtent);
      final layoutExtent = (extent - s).clamp(0.0, paintExtent);
      geometry = SliverGeometry(
        scrollExtent: extent,
        paintExtent: paintExtent,
        layoutExtent: layoutExtent,
        cacheExtent: math.max(
          paintExtent,
          calculateCacheOffset(c, from: 0.0, to: extent),
        ),
        maxPaintExtent: extent,
        maxScrollObstructionExtent: band,
        hitTestExtent: paintExtent,
        hasVisualOverflow: true,
      );
    }
    (box.parentData! as SliverPhysicalParentData).paintOffset =
        Offset(0.0, -_childShift);
  }

  @override
  double childMainAxisPosition(RenderBox child) => -_childShift;

  /// While the row is pinned over content, the header is read before the
  /// page (as at the top), not after whatever slid under it.
  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    if (_pinShift > 0) {
      config.addTagForChildren(RenderViewport.excludeFromScrolling);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final box = child;
    if (box == null || !geometry!.visible) return;
    context.paintChild(box, offset + Offset(0.0, -_childShift));
    if (_pinShift <= 0) return;
    final width = constraints.crossAxisExtent;
    final canvas = context.canvas;
    canvas.drawRect(
      Rect.fromLTWH(offset.dx, offset.dy, width, _band),
      Paint()..color = _color,
    );
    canvas.drawRect(
      Rect.fromLTWH(offset.dx, offset.dy + _band, width, V3Size.hairline),
      Paint()..color = V3Colors.line,
    );
    for (final pin in _activePins) {
      context.paintChild(pin.child!, offset + _offsetOf(pin));
    }
  }

  @override
  bool hitTestChildren(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) {
    if (_pinShift > 0) {
      final boxResult = BoxHitTestResult.wrap(result);
      final at = Offset(crossAxisPosition, mainAxisPosition);
      for (final pin in _activePins.toList().reversed) {
        final hit = boxResult.addWithPaintOffset(
          offset: _offsetOf(pin),
          position: at,
          hitTest: (r, p) {
            if (!pin.child!.hitTest(r, position: p)) return false;
            r.add(BoxHitTestEntry(pin, p));
            return true;
          },
        );
        if (hit) return true;
      }
      // What slid under the row cannot be tapped through it.
      if (mainAxisPosition < _band) return false;
    }
    return super.hitTestChildren(
      result,
      mainAxisPosition: mainAxisPosition,
      crossAxisPosition: crossAxisPosition,
    );
  }

  @override
  bool hitTestSelf({
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) =>
      _pinShift > 0 && mainAxisPosition < _band;
}
