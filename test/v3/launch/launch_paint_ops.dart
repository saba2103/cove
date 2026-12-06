// V3.12n: counts what a painter asks of the canvas, and keeps the V3.12d
// reveal as the reference the new one is measured against.
import 'dart:ui' as ui;

import 'package:cove/v3/brand/cove_logo.dart';
import 'package:cove/v3/launch/v3_launch.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/painting.dart';

typedef _G = CoveLogoGeometry;

/// Records into a real canvas and counts the calls that cost.
class CountingCanvas implements Canvas {
  CountingCanvas(this._c);
  final Canvas _c;

  int saveLayers = 0;
  int clipPaths = 0;
  int clipRects = 0;
  int drawPaths = 0;
  final List<Rect?> layerBounds = [];

  @override
  void save() => _c.save();
  @override
  void saveLayer(Rect? bounds, Paint paint) {
    saveLayers++;
    layerBounds.add(bounds);
    _c.saveLayer(bounds, paint);
  }

  @override
  void restore() => _c.restore();
  @override
  int getSaveCount() => _c.getSaveCount();
  @override
  void translate(double dx, double dy) => _c.translate(dx, dy);
  @override
  void scale(double sx, [double? sy]) => _c.scale(sx, sy);
  @override
  void clipPath(Path path, {bool doAntiAlias = true}) {
    clipPaths++;
    _c.clipPath(path, doAntiAlias: doAntiAlias);
  }

  @override
  void clipRect(
    Rect rect, {
    ui.ClipOp clipOp = ui.ClipOp.intersect,
    bool doAntiAlias = true,
  }) {
    clipRects++;
    _c.clipRect(rect, clipOp: clipOp, doAntiAlias: doAntiAlias);
  }

  @override
  void drawPath(Path path, Paint paint) {
    drawPaths++;
    _c.drawPath(path, paint);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('CountingCanvas: ${invocation.memberName}');
}

/// The V3.12d reveal, verbatim: the loop in a layer, masked (dstIn) by a
/// butt-capped pen stroked on paths extracted every frame. Only the loop
/// part; the v and e are unchanged in shape.
class LegacyLoopPainter {
  LegacyLoopPainter(this.t);
  final double t;

  /// extractPath calls and their extracted conic/cubic segments.
  int extracts = 0;
  int segments = 0;
  int pathCombines = 0;

  /// Skia splits an arc into conics of at most 90°; the link is one cubic.
  static int _segmentsOf(int part, double length) {
    if (part == 1) return 1;
    final deg = 282 * length / CoveLaunchMotion.penParts[part].length;
    return (deg / 90).ceil();
  }

  void paint(Canvas canvas, Size size, {Color color = V3Colors.paper}) {
    final scale = size.width / _G.lockupSize.width;
    canvas.save();
    canvas.scale(scale);
    final fill = Paint()
      ..color = color
      ..isAntiAlias = true;
    _paintLoop(canvas, fill);
    canvas.restore();
  }

  void _paintLoop(Canvas canvas, Paint fill) {
    if (t >= CoveLaunchMotion.drawWindow.$2) {
      canvas.drawPath(_G.loop, fill);
      return;
    }
    final lengths = CoveLaunchMotion.penPartLengths(t);
    if (lengths.every((s) => s <= 0)) return;
    final bounds = (Offset.zero & _G.markSize).inflate(_G.penWidth);
    canvas.saveLayer(bounds, Paint());
    canvas.drawPath(_G.loop, fill);
    canvas.saveLayer(bounds, Paint()..blendMode = BlendMode.dstIn);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _G.penWidth
      ..strokeCap = StrokeCap.butt
      ..color = V3Colors.paper;
    for (var i = 0; i < lengths.length; i++) {
      if (lengths[i] <= 0) continue;
      extracts++;
      segments += _segmentsOf(i, lengths[i]);
      canvas.drawPath(
        CoveLaunchMotion.penParts[i].extractPath(0, lengths[i]),
        pen,
      );
    }
    canvas.restore();
    canvas.restore();
  }
}

/// The V3.12d v and e: one clip each, the e's built by Path.combine.
void legacyPaintVE(
  Canvas canvas,
  Size size,
  double t, {
  required void Function() onCombine,
}) {
  final scale = size.width / _G.lockupSize.width;
  canvas.save();
  canvas.scale(scale);
  final fill = Paint()
    ..color = V3Colors.paper
    ..isAntiAlias = true;
  if (t >= CoveLaunchMotion.vWindow.$2) {
    canvas.drawPath(_G.v, fill);
  } else {
    canvas.save();
    canvas.clipPath(CoveLaunchMotion.vVisible);
    canvas.translate(CoveLaunchMotion.vOffset(t), 0);
    canvas.drawPath(_G.v, fill);
    canvas.restore();
  }
  if (t >= CoveLaunchMotion.eWindow.$2) {
    canvas.drawPath(_G.e, fill);
  } else {
    canvas.save();
    onCombine();
    canvas.clipPath(CoveLaunchMotion.eVisible(CoveLaunchMotion.vOffset(t)));
    canvas.translate(CoveLaunchMotion.eOffset(t), 0);
    canvas.drawPath(_G.e, fill);
    canvas.restore();
  }
  canvas.restore();
}
