import 'dart:ui' as ui;

import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

// V3.12q: where two avatars overlap, the second one's ring is drawn outside
// its photo, so both photos are the full nominal diameter (Figma 692:12686:
// two 28 photos, the frame's render is 52×32 because the ring spills out).

class _SolidImage extends ImageProvider<_SolidImage> {
  final ui.Image image;
  final String id;
  const _SolidImage(this.image, this.id);

  @override
  Future<_SolidImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_SolidImage>(this);

  @override
  ImageStreamCompleter loadImage(_SolidImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
        SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
      );

  @override
  bool operator ==(Object other) => other is _SolidImage && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

Future<ui.Image> _solid(WidgetTester tester, Color color) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 64, 64),
    Paint()..color = color,
  );
  final picture = recorder.endRecording();
  final image = await tester.runAsync(() => picture.toImage(64, 64));
  picture.dispose();
  return image!;
}

const _page = Color(0xFF00FF00);
const _first = Color(0xFF0000FF);
const _second = Color(0xFFFF0000);
const _dpr = 4.0;
final _boundary = GlobalKey();
final _stackKey = GlobalKey();

Future<void> _pump(
  WidgetTester tester,
  V3AvatarStack stack,
) async {
  tester.view
    ..physicalSize = const Size(200, 200) * _dpr
    ..devicePixelRatio = _dpr;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        key: _boundary,
        child: ColoredBox(
          color: _page,
          child: Center(child: KeyedSubtree(key: _stackKey, child: stack)),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<Color> Function(Offset) _prober(WidgetTester tester) {
  ByteData? bytes;
  late int width;
  return (Offset p) async {
    if (bytes == null) {
      final ro =
          _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = (await tester.runAsync(() => ro.toImage(pixelRatio: _dpr)))!;
      width = image.width;
      bytes = await tester.runAsync<ByteData?>(
        () async => image.toByteData(format: ui.ImageByteFormat.rawRgba),
      );
      image.dispose();
    }
    final x = (p.dx * _dpr).floor();
    final y = (p.dy * _dpr).floor();
    final i = (y * width + x) * 4;
    final b = bytes!;
    return Color.fromARGB(
      b.getUint8(i + 3),
      b.getUint8(i),
      b.getUint8(i + 1),
      b.getUint8(i + 2),
    );
  };
}

List<Rect> _photoRects(WidgetTester tester) => tester
    .widgetList<ClipOval>(
      find.descendant(of: find.byKey(_stackKey), matching: find.byType(ClipOval)),
    )
    .map((w) => tester.getRect(find.byWidget(w)))
    .toList();

void main() {
  // The old widget's layout numbers (before V3.12q), at the default 6 dp
  // overlap: one person d × d; two people (2d − 6) × d; with onTap the box
  // grows to at least 48 × 48.
  Size oldBox(double d, {required bool two, required bool tap}) {
    final w = two ? d * 2 - V3Space.navPadding : d;
    if (!tap) return Size(w, d);
    return Size(
      w < V3Size.minTapTarget ? V3Size.minTapTarget : w,
      d < V3Size.minTapTarget ? V3Size.minTapTarget : d,
    );
  }

  for (final size in V3AvatarSize.values) {
    final d = size.diameter;
    group('${d.toInt()} dp', () {
      for (final photos in const [true, false]) {
        final kind = photos ? 'photos' : 'initials';
        for (final ring in const [V3Colors.bg, V3Colors.paper]) {
          final ringName = ring == V3Colors.bg ? 'bg' : 'paper';
          testWidgets('two $kind, $ringName ring: both photos are $d, the ring is outside',
              (tester) async {
            final people = photos
                ? [
                    V3AvatarPerson(
                      name: 'Saba',
                      imageProvider: _SolidImage(await _solid(tester, _first), 'a'),
                    ),
                    V3AvatarPerson(
                      name: 'Ancy',
                      imageProvider: _SolidImage(await _solid(tester, _second), 'b'),
                    ),
                  ]
                : const [V3AvatarPerson(name: 'Saba'), V3AvatarPerson(name: 'Ancy')];
            await _pump(
              tester,
              V3AvatarStack(
                people: people,
                size: size,
                ringColor: ring,
                grayscale: false,
              ),
            );

            final box = tester.getRect(find.byKey(_stackKey));
            expect(box.size, oldBox(d, two: true, tap: false));

            final rects = _photoRects(tester);
            expect(rects, hasLength(2));
            for (final r in rects) {
              expect(r.width, d);
              expect(r.height, d);
            }
            // Neither photo moved: the first at the box's left, the second's
            // centre where it always was (d − overlap from the left).
            expect(rects[0].topLeft, box.topLeft);
            expect(rects[1].topLeft, box.topLeft + Offset(d - V3Space.navPadding, 0));

            final secondFill = photos ? _second : V3Colors.graphite;
            final firstFill = photos ? _first : V3Colors.ink;
            final probe = _prober(tester);
            final c = rects[1].center;
            final r = d / 2;
            // Right edge of the second photo: inside it is the photo, 1 dp
            // beyond it is the ring, 3 dp beyond it is the page.
            expect(await probe(c + Offset(r - 0.5, 0)), secondFill);
            expect(await probe(c + Offset(r + 1, 0)), ring);
            expect(await probe(c + Offset(r + 3, 0)), _page);
            // Top edge too (the ring spills above the box).
            expect(await probe(c + Offset(0, -r + 0.5)), secondFill);
            expect(await probe(c + Offset(0, -r - 1)), ring);
            // Left edge, over the first photo: the ring is above it.
            expect(await probe(c + Offset(-r + 0.5, 0)), secondFill);
            expect(await probe(c + Offset(-r - 1, 0)), ring);
            expect(await probe(rects[0].centerLeft + const Offset(2, 0)), firstFill);
          });
        }
      }

      for (final two in const [false, true]) {
        for (final tap in const [false, true]) {
          testWidgets('layout box ${two ? 'two' : 'one'}${tap ? ' with tap' : ''} is unchanged',
              (tester) async {
            await _pump(
              tester,
              V3AvatarStack(
                people: [
                  const V3AvatarPerson(name: 'Saba'),
                  if (two) const V3AvatarPerson(name: 'Ancy'),
                ],
                size: size,
                onTap: tap ? () {} : null,
              ),
            );
            expect(
              tester.getSize(find.byKey(_stackKey)),
              oldBox(d, two: two, tap: tap),
            );
            for (final r in _photoRects(tester)) {
              expect(r.size, Size(d, d));
            }
          });
        }
      }
    });
  }

  testWidgets('one person with a ring colour draws no ring', (tester) async {
    await _pump(
      tester,
      const V3AvatarStack(people: [V3AvatarPerson(name: 'Saba')]),
    );
    final probe = _prober(tester);
    final r = _photoRects(tester).single;
    expect(await probe(r.centerRight + const Offset(1, 0)), _page);
  });

  testWidgets('a two-person tap target still takes taps on the ring band', (tester) async {
    var taps = 0;
    await _pump(
      tester,
      V3AvatarStack(
        people: const [V3AvatarPerson(name: 'Saba'), V3AvatarPerson(name: 'Ancy')],
        onTap: () => taps++,
      ),
    );
    await tester.tap(find.byKey(_stackKey));
    expect(taps, 1);
  });
}
