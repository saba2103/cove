import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';

/// Scales mono figures down with [FittedBox] only down to [minScale] (never
/// shrinking digits below the floor or truncating a number) and wraps any
/// accompanying caption onto a second line once [minScale] is reached.
///
/// Three constructors cover Home's readout patterns:
/// 1. [V3MonoFloorBox] — wraps a `Text.rich` readout containing a mono figure
///    and short inline word (`"22 Oct"`, `"Aug ’29"`). At widths where the
///    single line fits at `>= minScale`, [FittedBox] scales down smoothly; once
///    `minScale` is reached, `maxWidth / minScale` wraps at the word boundary
///    onto a second line while keeping the figure at `>= minScale`.
/// 2. [V3MonoFloorBox.figureOnly] — scales a standalone mono readout
///    (`CoveAmount` or streak count) down to [minScale] without ever wrapping
///    or truncating mid-number.
/// 3. [V3MonoFloorBox.figureWithCaption] — lays out [figure] and [caption] on
///    one row down to [minScale], then holds [figure] at `>= minScale` and
///    wraps [caption] onto the next line.
class V3MonoFloorBox extends StatelessWidget {
  /// Default minimum scale factor (`65%` of nominal size) before wrapping.
  static const double defaultMinScale = 0.65;

  final Widget child;
  final Widget? _caption;
  final double minScale;
  final AlignmentGeometry alignment;
  final bool _constrainForWordWrap;
  final double inlineGap;
  final double wrapGap;

  /// Wraps a `Text.rich` readout (`"22 Oct"`, `"Aug ’29"`) so it scales down
  /// to [minScale] and then wraps at word boundaries rather than shrinking
  /// further or truncating.
  const V3MonoFloorBox({
    super.key,
    required this.child,
    this.minScale = defaultMinScale,
    this.alignment = Alignment.centerLeft,
  })  : assert(minScale > 0.0 && minScale <= 1.0),
        _caption = null,
        _constrainForWordWrap = true,
        inlineGap = V3Space.xs,
        wrapGap = V3Space.xxs;

  /// Scales a standalone mono figure (`CoveAmount`, streak digits) down with
  /// [FittedBox] without ever breaking mid-digits or truncating.
  const V3MonoFloorBox.figureOnly({
    super.key,
    required this.child,
    this.minScale = defaultMinScale,
    this.alignment = Alignment.centerLeft,
  })  : assert(minScale > 0.0 && minScale <= 1.0),
        _caption = null,
        _constrainForWordWrap = false,
        inlineGap = V3Space.xs,
        wrapGap = V3Space.xxs;

  /// Lays out [figure] alongside [caption] down to [minScale]; once the inline
  /// pair would shrink below [minScale], keeps [figure] at `>= minScale` and
  /// wraps [caption] onto the line below.
  const V3MonoFloorBox.figureWithCaption({
    super.key,
    required Widget figure,
    required Widget this._caption,
    this.minScale = defaultMinScale,
    this.alignment = Alignment.centerLeft,
    this.inlineGap = V3Space.xs,
    this.wrapGap = V3Space.xxs,
  })  : assert(minScale > 0.0 && minScale <= 1.0),
        child = figure,
        _constrainForWordWrap = false;

  @override
  Widget build(BuildContext context) {
    if (_caption != null) {
      return _V3FigureCaptionReflow(
        figure: child,
        caption: _caption,
        minScale: minScale,
        inlineGap: inlineGap,
        wrapGap: wrapGap,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.maxWidth.isFinite || constraints.maxWidth <= 0) {
          return Align(
            alignment: alignment,
            widthFactor: 1.0,
            heightFactor: 1.0,
            child: child,
          );
        }

        if (!_constrainForWordWrap) {
          return FittedBox(
            fit: BoxFit.scaleDown,
            alignment: alignment,
            child: child,
          );
        }

        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignment,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: constraints.maxWidth / minScale,
            ),
            child: child,
          ),
        );
      },
    );
  }
}

class _V3FigureCaptionReflow extends MultiChildRenderObjectWidget {
  final double minScale;
  final double inlineGap;
  final double wrapGap;

  _V3FigureCaptionReflow({
    required Widget figure,
    required Widget caption,
    required this.minScale,
    required this.inlineGap,
    required this.wrapGap,
  }) : super(children: <Widget>[figure, caption]);

  @override
  RenderObject createRenderObject(BuildContext context) {
    return RenderV3MonoFloorBox(
      minScale: minScale,
      inlineGap: inlineGap,
      wrapGap: wrapGap,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderV3MonoFloorBox renderObject,
  ) {
    renderObject
      ..minScale = minScale
      ..inlineGap = inlineGap
      ..wrapGap = wrapGap;
  }
}

class _MonoFloorParentData extends ContainerBoxParentData<RenderBox> {
  double scale = 1.0;
}

/// Render object backing [V3MonoFloorBox.figureWithCaption].
///
/// Exposes [effectiveFigureScale] and [didWrapCaption] for deterministic layout
/// verification in accessibility tests.
class RenderV3MonoFloorBox extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _MonoFloorParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _MonoFloorParentData> {
  RenderV3MonoFloorBox({
    required double minScale,
    required double inlineGap,
    required double wrapGap,
  }) {
    _minScale = minScale;
    _inlineGap = inlineGap;
    _wrapGap = wrapGap;
  }

  late double _minScale;
  late double _inlineGap;
  late double _wrapGap;
  double _effectiveFigureScale = 1.0;
  bool _didWrapCaption = false;

  double get minScale => _minScale;
  set minScale(double value) {
    if (_minScale == value) return;
    _minScale = value;
    markNeedsLayout();
  }

  double get inlineGap => _inlineGap;
  set inlineGap(double value) {
    if (_inlineGap == value) return;
    _inlineGap = value;
    markNeedsLayout();
  }

  double get wrapGap => _wrapGap;
  set wrapGap(double value) {
    if (_wrapGap == value) return;
    _wrapGap = value;
    markNeedsLayout();
  }

  /// Scale factor applied to the mono figure on the most recent layout pass.
  double get effectiveFigureScale => _effectiveFigureScale;

  /// Whether the caption wrapped onto its own line because inline scaling would
  /// have dropped below [minScale].
  bool get didWrapCaption => _didWrapCaption;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _MonoFloorParentData) {
      child.parentData = _MonoFloorParentData();
    }
  }

  @override
  void performLayout() {
    final figure = firstChild;
    final caption = figure == null ? null : childAfter(figure);
    if (figure == null || caption == null) {
      size = constraints.smallest;
      return;
    }

    final maxW = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : double.infinity;

    // Measure figure at its natural single-line width so digits never truncate.
    figure.layout(const BoxConstraints(), parentUsesSize: true);
    final figSize = figure.size;
    final figPd = figure.parentData! as _MonoFloorParentData;
    final capPd = caption.parentData! as _MonoFloorParentData;

    // Measure caption unconstrained first to test inline fit >= minScale.
    caption.layout(const BoxConstraints(), parentUsesSize: true);
    final naturalCapSize = caption.size;
    final naturalInlineW = figSize.width + _inlineGap + naturalCapSize.width;

    if (!maxW.isFinite ||
        naturalInlineW <= 0 ||
        naturalInlineW * _minScale <= maxW) {
      final scale = (!maxW.isFinite || naturalInlineW <= maxW)
          ? 1.0
          : (maxW / naturalInlineW).clamp(_minScale, 1.0);
      _effectiveFigureScale = scale;
      _didWrapCaption = false;

      figPd.scale = scale;
      capPd.scale = scale;

      final scaledFigH = figSize.height * scale;
      final scaledCapH = naturalCapSize.height * scale;
      final rowH = math.max(scaledFigH, scaledCapH);

      figPd.offset = Offset(0.0, (rowH - scaledFigH) / 2.0);
      capPd.offset = Offset(
        (figSize.width + _inlineGap) * scale,
        rowH - scaledCapH,
      );

      final rowW = maxW.isFinite
          ? math.min(maxW, naturalInlineW * scale)
          : naturalInlineW * scale;
      size = constraints.constrain(Size(rowW, rowH));
      return;
    }

    // Inline pair would drop below minScale: hold figure at >= minScale (unless
    // the viewport itself is narrower than figSize * minScale) and wrap caption.
    final rawFigScale = figSize.width <= 0 ? 1.0 : (maxW / figSize.width);
    final figScale = rawFigScale >= _minScale
        ? rawFigScale.clamp(_minScale, 1.0)
        : rawFigScale.clamp(0.0, 1.0);
    _effectiveFigureScale = figScale;
    _didWrapCaption = true;

    caption.layout(BoxConstraints(maxWidth: maxW), parentUsesSize: true);
    final wrappedCapSize = caption.size;

    figPd.scale = figScale;
    figPd.offset = Offset.zero;

    capPd.scale = 1.0;
    final scaledFigH = figSize.height * figScale;
    capPd.offset = Offset(0.0, scaledFigH + _wrapGap);

    final totalW = math.min(
      maxW,
      math.max(figSize.width * figScale, wrappedCapSize.width),
    );
    final totalH = scaledFigH + _wrapGap + wrappedCapSize.height;
    size = constraints.constrain(Size(totalW, totalH));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    var child = firstChild;
    while (child != null) {
      final pd = child.parentData! as _MonoFloorParentData;
      if (pd.scale == 1.0) {
        context.paintChild(child, offset + pd.offset);
      } else {
        context.pushTransform(
          needsCompositing,
          offset + pd.offset,
          Matrix4.diagonal3Values(pd.scale, pd.scale, 1.0),
          (innerContext, innerOffset) {
            innerContext.paintChild(child!, innerOffset);
          },
        );
      }
      child = childAfter(child);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    var child = lastChild;
    while (child != null) {
      final pd = child.parentData! as _MonoFloorParentData;
      final currentChild = child;
      final isHit = result.addWithPaintTransform(
        transform: Matrix4.translationValues(pd.offset.dx, pd.offset.dy, 0.0)
          ..multiply(Matrix4.diagonal3Values(pd.scale, pd.scale, 1.0)),
        position: position,
        hitTest: (result, transformed) {
          return currentChild.hitTest(result, position: transformed);
        },
      );
      if (isHit) return true;
      child = childBefore(child);
    }
    return false;
  }
}
