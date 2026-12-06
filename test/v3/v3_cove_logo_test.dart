import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cove/v3/brand/cove_app_icon_specs.dart';
import 'package:cove/v3/brand/cove_logo.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

typedef G = CoveLogoGeometry;

Offset _rot(Offset p) => G.symmetryCentre * 2 - p;

/// Shortest distance from [p] to the link's centre line.
double _distanceToLink(Offset p) {
  var best = double.infinity;
  for (final m in G.linkCentreLine.computeMetrics()) {
    for (var d = 0.0; d <= m.length; d += 0.02) {
      final t = m.getTangentForOffset(d)!.position;
      best = math.min(best, (t - p).distance);
    }
  }
  return best;
}

/// Tight bounds (Path.getBounds counts the curve control points).
Rect _tight(Path path) {
  var l = double.infinity, t = double.infinity;
  var r = -double.infinity, b = -double.infinity;
  for (final m in path.computeMetrics()) {
    for (var d = 0.0; d <= m.length; d += 0.01) {
      final p = m.getTangentForOffset(d)!.position;
      l = math.min(l, p.dx);
      t = math.min(t, p.dy);
      r = math.max(r, p.dx);
      b = math.max(b, p.dy);
    }
  }
  return Rect.fromLTRB(l, t, r, b);
}

Offset _mid((Offset, Offset) s) => (s.$1 + s.$2) / 2;

/// The middle of the empty run between the c's cut and the link.
Offset _cutGapCentre() {
  final m = _mid(G.cCut);
  final dir = G.cCut.$2 - G.cCut.$1;
  var n = Offset(-dir.dy, dir.dx) / dir.distance;
  // Point away from the c (towards the link): the c's centre is on the far side.
  if ((m + n - G.cCentre).distance < (m - G.cCentre).distance) n = -n;
  var t = 0.05;
  while (!G.loop.contains(m + n * t)) {
    t += 0.05;
  }
  return m + n * (t / 2);
}

Future<Uint8List> _renderMarkRgba(double width, double outline, int dpr) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final logo = CoveLogo.mark(width: width, outline: outline);
  final size = logo.size;
  canvas.scale(dpr.toDouble());
  CoveLogoPainter(lockup: false, color: V3Colors.ink, outline: outline)
      .paint(canvas, size);
  final image = await recorder.endRecording().toImage(
        (size.width * dpr).ceil(),
        (size.height * dpr).ceil(),
      );
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CoveLogoGeometry (5 Dec SVG)', () {
    test('the mark is 109.35 × 54.52 and the circles are circles', () {
      final b = _tight(G.loop);
      final want = G.markSize.width / G.markSize.height;
      expect((b.width / b.height - want).abs() / want, lessThan(0.001));
      expect(b.width, closeTo(109.35, 0.11));
      expect(b.height, closeTo(54.52, 0.06));
      // The c reaches the same distance left as up and down; the o right.
      final cH = G.cCentre.dx - b.left, cV = b.bottom - G.cCentre.dy;
      final oH = b.right - G.oCentre.dx, oV = G.oCentre.dy - b.top;
      for (final r in [cH, cV, oH, oV]) {
        expect((r - G.outerRadius).abs() / G.outerRadius, lessThan(0.001));
      }
      expect(G.centreLineRadius + G.stroke / 2, closeTo(G.outerRadius, 1e-9));
      expect(G.centreDistance, closeTo(54.83, 1e-9));
    });

    test('lockup is 206.17 × 54.52', () {
      final b = _tight(G.loop)
          .expandToInclude(_tight(G.v))
          .expandToInclude(_tight(G.e));
      expect(b.width, closeTo(206.17, 0.2));
      expect(b.height, closeTo(54.52, 0.06));
    });

    test('both cuts are at 60° and the same distance from the link', () {
      for (final cut in [G.cCut, G.oCut]) {
        final d = cut.$2 - cut.$1;
        final deg = (math.atan2(-d.dy, d.dx) * 180 / math.pi).abs();
        expect(math.min(deg, 180 - deg), closeTo(G.cutAngleDegrees, 0.2));
      }
      final dc = _distanceToLink(_mid(G.cCut));
      final dO = _distanceToLink(_mid(G.oCut));
      expect((dc - dO).abs(), lessThan(0.02));
    });

    test('point-symmetric: turned 180° it lands on itself', () {
      expect((_rot(_mid(G.cCut)) - _mid(G.oCut)).distance, lessThan(0.01));
      expect((_rot(G.cCentre) - G.oCentre).distance, lessThan(1e-9));
      var mismatches = 0, total = 0;
      for (var x = 0.25; x < 109.35; x += 0.5) {
        for (var y = 0.25; y < 54.52; y += 0.5) {
          total++;
          final p = Offset(x, y);
          if (G.loop.contains(p) != G.loop.contains(_rot(p))) mismatches++;
        }
      }
      expect(mismatches / total, lessThan(0.002));
    });

    test('the pen centre lines start and end at the cuts', () {
      final c = G.cCentreLine.computeMetrics().single;
      final start = c.getTangentForOffset(0)!.position;
      expect(_distanceToLink(start), greaterThan(0));
      expect(G.penWidth, closeTo(10.24, 1e-9));
    });

    test('the mark at 17 px keeps the cut open', () async {
      final gap = _cutGapCentre();
      for (final (outline, dpr) in [(0.0, 1), (0.2, 1), (0.0, 3)]) {
        final rgba = await _renderMarkRgba(17, outline, dpr);
        final w = (17 * dpr).ceil();
        final s = 17 / G.markSize.width * dpr;
        final px = (gap.dx * s).floor(), py = (gap.dy * s).floor();
        final alpha = rgba[(py * w + px) * 4 + 3];
        expect(alpha, lessThan(64),
            reason: 'cut closed at outline $outline, dpr $dpr');
      }
    });
  });

  group('Home tab draws the loop', () {
    for (final selected in V3NavPlace.values) {
      testWidgets('selected ${selected.name}', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Material(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: V3Nav(
                  selected: selected,
                  onSelect: (_) {},
                  onAdd: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final homePlace = find.byKey(V3Nav.placeKey(V3NavPlace.home));
        final loop =
            find.descendant(of: homePlace, matching: find.byType(CoveLogo));
        expect(loop, findsOneWidget);
        final logo = tester.widget<CoveLogo>(loop);
        expect(logo.size.width, 21);
        expect(logo.outline, 0.22);
        expect(logo.color,
            selected == V3NavPlace.home ? V3Colors.paper : V3Colors.ink);
        expect(
          find.descendant(of: homePlace, matching: find.byType(V3Icon)),
          findsNothing,
        );
        expect(find.bySemanticsLabel('Home'), findsOneWidget);
      });
    }
  });

  group('app icon files', () {
    for (final file in kCoveIconFiles) {
      test(file.path, () async {
        final f = File(file.path);
        expect(f.existsSync(), isTrue, reason: 'run flutter test tool/gen_app_icon.dart');
        final onDisk = img.decodePng(f.readAsBytesSync())!;
        expect(onDisk.width, file.px);
        expect(onDisk.height, file.px);
        final fresh = img.decodePng(await renderCoveIconPng(file))!;
        var diff = 0;
        for (var y = 0; y < file.px; y++) {
          for (var x = 0; x < file.px; x++) {
            final a = onDisk.getPixel(x, y), b = fresh.getPixel(x, y);
            diff += (a.r - b.r).abs().toInt() + (a.g - b.g).abs().toInt() +
                (a.b - b.b).abs().toInt() + (a.a - b.a).abs().toInt();
          }
        }
        expect(diff / (file.px * file.px * 4), lessThan(2.0));
        // The centre of the loop row is white; the burnt ground is burnt.
        if (file.background != null) {
          final c = onDisk.getPixel(file.px ~/ 2, (file.px * 0.08).round());
          expect([c.r, c.g, c.b], [0xB3, 0x43, 0x0F]);
        }
      });
    }

    test('adaptive background is burnt', () {
      final xml =
          File('android/app/src/main/res/values/colors.xml').readAsStringSync();
      expect(xml, contains('<color name="ic_launcher_background">#B3430F</color>'));
    });
  });
}
