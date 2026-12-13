// V3.11i: move a Home photo inside its crop (Saba's finding 23). The crop
// maths, the shared image widget and the adjust screen.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cove/v3/home/home_photo_focus.dart';
import 'package:cove/v3/home/v3_home_photo_adjust_page.dart';
import 'package:cove/v3/home/v3_home_photo_controller.dart';
import 'package:cove/v3/home/v3_home_photos_page.dart';
import 'package:cove/v3/home/widgets/photo_carousel.dart';
import 'package:cove/v3/home/widgets/photo_widget.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_photo_viewer.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fixed_home_photos.dart';

/// A picture of a given size, decoded at once.
class _Sized extends ImageProvider<_Sized> {
  final ui.Image image;
  final String tag;
  const _Sized(this.image, this.tag);

  @override
  Future<_Sized> obtainKey(ImageConfiguration configuration) => SynchronousFuture<_Sized>(this);

  @override
  ImageStreamCompleter loadImage(_Sized key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())));

  @override
  bool operator ==(Object other) => other is _Sized && other.tag == tag;

  @override
  int get hashCode => tag.hashCode;
}

/// A picture with a light left half and a dark right half, a band across the
/// top, so a moved crop draws differently.
Future<_Sized> _picture(WidgetTester tester, int w, int h) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(Rect.fromLTWH(0, 0, w / 2, h.toDouble()), Paint()..color = const Color(0xFFEEEEEE));
  canvas.drawRect(Rect.fromLTWH(w / 2, 0, w / 2, h.toDouble()), Paint()..color = const Color(0xFF222222));
  canvas.drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h / 5), Paint()..color = const Color(0xFF888888));
  final picture = recorder.endRecording();
  final image = await tester.runAsync(() => picture.toImage(w, h));
  picture.dispose();
  return _Sized(image!, 'pic_${w}x$h');
}

/// The gallery's and adjust screen's data in memory.
class _Fake extends V3HomePhotoNotifier {
  V3HomePhotoState initial;
  _Fake(this.initial);
  final List<(String, HomePhotoFocus)> saves = <(String, HomePhotoFocus)>[];

  @override
  V3HomePhotoState build() => initial;

  @override
  Future<HomePhotoFocus?> setFocus(String id, HomePhotoFocus focus) async {
    saves.add((id, focus));
    final before = state.photos.firstWhere((p) => p.id == id).focus ?? HomePhotoFocus.centre;
    state = V3HomePhotoState(
      imageOverride: state.imageOverride,
      memoryBytes: state.memoryBytes,
      photos: [
        for (final p in state.photos)
          V3HomePhoto(
            id: p.id,
            order: p.order,
            updatedAt: p.updatedAt,
            bytes: p.bytes,
            focus: p.id == id ? focus : p.focus,
          ),
      ],
      revision: state.revision + 1,
    );
    return before;
  }
}

V3HomePhotoState _state(ImageProvider image, {int n = 1, HomePhotoFocus? focus}) => V3HomePhotoState(
  imageOverride: image,
  memoryBytes: kTinyPng,
  photos: [
    for (var i = 0; i < n; i++)
      V3HomePhoto(id: 'p$i', order: i, updatedAt: DateTime.utc(2026, 12, 1), bytes: kTinyPng, focus: focus),
  ],
);

Widget _app(Widget child, _Fake fake, {MediaQueryData? media}) => ProviderScope(
  overrides: [v3HomePhotoProvider.overrideWith(() => fake)],
  child: MediaQuery(
    data: media ?? const MediaQueryData(size: Size(393, 852)),
    child: MaterialApp(home: child),
  ),
);

/// The tile shape at 393 wide, so tests do not depend on Home drawn earlier.
const Size _tile = Size(170.5, 163);

Future<_Fake> _pumpAdjust(
  WidgetTester tester,
  ImageProvider image, {
  HomePhotoFocus? focus,
  MediaQueryData? media,
  Size tile = _tile,
}) async {
  final fake = _Fake(_state(image, focus: focus));
  final size = media?.size ?? const Size(393, 852);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(_app(
    V3HomePhotoAdjustPage(photoId: 'p0', hasBottomNav: false, tileSize: tile),
    fake,
    media: media,
  ));
  await tester.pump();
  await tester.pump();
  return fake;
}

Alignment _alignment(WidgetTester tester) => tester.widget<Image>(find.byType(Image).first).alignment as Alignment;

Size _frame(WidgetTester tester) => tester.getSize(find.byKey(V3HomePhotoAdjustPage.frameKey));

bool _enabled(WidgetTester tester, Key key) => tester.getSemantics(find.byKey(key)).flagsCollection.isEnabled == ui.Tristate.isTrue;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3HomePhotoNotifier.resetTestState();
    V3PhotoWidget.lastTileSize = null;
  });

  group('the crop maths', () {
    bool inside(Rect r, Size image) =>
        r.left >= -1e-9 && r.top >= -1e-9 && r.right <= image.width + 1e-9 && r.bottom <= image.height + 1e-9;

    test('centre: the middle of the photo, and Alignment.center', () {
      const image = Size(400, 300);
      const box = Size(100, 100);
      expect(homePhotoCropRect(image, box, null), const Rect.fromLTWH(50, 0, 300, 300));
      expect(homePhotoCropRect(image, box, HomePhotoFocus.centre), const Rect.fromLTWH(50, 0, 300, 300));
      expect(homePhotoAlignment(image, box, null), Alignment.center);
      expect(homePhotoAlignment(image, box, HomePhotoFocus.centre), Alignment.center);
    });

    test('corners: the cut stops at the edge of the photo', () {
      const image = Size(400, 300);
      const box = Size(100, 100);
      expect(homePhotoCropRect(image, box, const HomePhotoFocus(0, 0)), const Rect.fromLTWH(0, 0, 300, 300));
      expect(homePhotoCropRect(image, box, const HomePhotoFocus(1, 1)), const Rect.fromLTWH(100, 0, 300, 300));
      expect(homePhotoAlignment(image, box, const HomePhotoFocus(0, 0)), const Alignment(-1, 0));
      expect(homePhotoAlignment(image, box, const HomePhotoFocus(1, 1)), const Alignment(1, 0));
      expect(homePhotoAlignment(image, box, const HomePhotoFocus(0, 1)), const Alignment(-1, 0));
    });

    test('tall: moves up and down only', () {
      const image = Size(300, 600);
      const box = Size(170.5, 163);
      final r = homePhotoFocusRange(image, box);
      expect(r.minX, 0.5);
      expect(r.maxX, 0.5);
      expect(r.minY, lessThan(0.5));
      expect(r.maxY, greaterThan(0.5));
      final top = homePhotoCropRect(image, box, const HomePhotoFocus(0.9, 0));
      expect(top.top, 0);
      expect(top.left, 0);
      expect(top.width, 300);
      expect(top.height, closeTo(300 * 163 / 170.5, 1e-9));
      final bottom = homePhotoCropRect(image, box, const HomePhotoFocus(0.5, 1));
      expect(bottom.bottom, closeTo(600, 1e-9));
      expect(homePhotoAlignment(image, box, const HomePhotoFocus(0.2, 0.25)).x, 0);
    });

    test('wide: moves left and right only; a point near the middle is centred', () {
      const image = Size(1000, 400);
      const box = Size(170.5, 163);
      final r = homePhotoFocusRange(image, box);
      expect(r.minY, 0.5);
      expect(r.maxY, 0.5);
      final cut = homePhotoCropRect(image, box, const HomePhotoFocus(0.4, 0.5));
      expect(cut.center.dx, closeTo(400, 1e-9));
      expect(cut.height, 400);
    });

    test('square photo in a square box, and one that fits exactly: no room to move', () {
      for (final (image, box) in [(const Size(500, 500), const Size(100, 100)), (const Size(341, 326), const Size(170.5, 163))]) {
        final r = homePhotoFocusRange(image, box);
        expect(r.maxX - r.minX, closeTo(0, 1e-9));
        expect(r.maxY - r.minY, closeTo(0, 1e-9));
        expect(homePhotoCropRect(image, box, const HomePhotoFocus(0, 1)), Offset.zero & image);
        expect(homePhotoAlignment(image, box, const HomePhotoFocus(0, 1)), Alignment.center);
      }
    });

    test('tiny photo and empty sizes never leave the photo', () {
      expect(homePhotoCropRect(const Size(1, 1), _tile, const HomePhotoFocus(1, 0)), isA<Rect>());
      expect(inside(homePhotoCropRect(const Size(1, 1), _tile, const HomePhotoFocus(1, 0)), const Size(1, 1)), isTrue);
      expect(homePhotoCropRect(Size.zero, _tile, HomePhotoFocus.centre), Rect.zero);
      expect(homePhotoCropRect(const Size(10, 10), Size.zero, HomePhotoFocus.centre), const Rect.fromLTWH(0, 0, 10, 10));
      expect(homePhotoAlignment(Size.zero, _tile, const HomePhotoFocus(0, 0)), Alignment.center);
    });

    test('any photo, box and point: the cut stays inside and keeps the box shape', () {
      final rnd = math.Random(11);
      for (var k = 0; k < 2000; k++) {
        final image = Size(1 + rnd.nextDouble() * 2000, 1 + rnd.nextDouble() * 2000);
        final box = Size(1 + rnd.nextDouble() * 400, 1 + rnd.nextDouble() * 400);
        final f = HomePhotoFocus(rnd.nextDouble(), rnd.nextDouble());
        final r = homePhotoCropRect(image, box, f);
        expect(inside(r, image), isTrue, reason: '$image $box');
        expect(r.width / r.height, closeTo(box.width / box.height, 1e-6 * (box.width / box.height)));
        final a = homePhotoAlignment(image, box, f);
        expect(a.x.abs() <= 1 + 1e-9 && a.y.abs() <= 1 + 1e-9, isTrue);
        final c = clampHomePhotoFocus(f, image, box);
        // Inside the range, the cut is centred on the point.
        final rc = homePhotoCropRect(image, box, c);
        expect(rc.center.dx, closeTo(c.x * image.width, 1e-6 * image.width));
        expect(rc.center.dy, closeTo(c.y * image.height, 1e-6 * image.height));
      }
    });

    test('a focus read from a file or an event: two numbers from 0 to 1', () {
      expect(HomePhotoFocus.fromJson(const {'x': 0.2, 'y': 1}), const HomePhotoFocus(0.2, 1));
      for (final bad in <Object?>[null, 3, const {'x': 0.2}, const {'x': -0.1, 'y': 0.5}, const {'x': 'a', 'y': 0.5}, {'x': double.nan, 'y': 0.5}]) {
        expect(HomePhotoFocus.fromJson(bad), isNull, reason: '$bad');
      }
      expect(HomePhotoFocus.fromJson(const HomePhotoFocus(0.3, 0.6).toJson()), const HomePhotoFocus(0.3, 0.6));
    });
  });

  group('the shared Home photo widget', () {
    Future<Uint8List> render(WidgetTester tester, ImageProvider image, HomePhotoFocus? focus) async {
      final key = GlobalKey();
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(width: 170, height: 163, child: V3HomePhotoImage(image: image, focus: focus)),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return (await tester.runAsync(() async {
        final im = await boundary.toImage();
        final data = await im.toByteData();
        im.dispose();
        return data!.buffer.asUint8List();
      }))!;
    }

    testWidgets('no focus point and the centre draw exactly as before', (tester) async {
      final image = await _picture(tester, 800, 400);
      final none = await render(tester, image, null);
      expect(_alignment(tester), Alignment.center);
      final centre = await render(tester, image, HomePhotoFocus.centre);
      expect(_alignment(tester), Alignment.center);
      expect(centre, none, reason: 'pixel-identical');
      final moved = await render(tester, image, const HomePhotoFocus(0, 0.5));
      expect(moved, isNot(none));
    });

    testWidgets('a moved photo is cut around its point, as the maths says', (tester) async {
      final image = await _picture(tester, 800, 400);
      const f = HomePhotoFocus(0.3, 0.5);
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: SizedBox(width: 170, height: 163, child: V3HomePhotoImage(image: image, focus: f))),
      ));
      await tester.pump();
      expect(_alignment(tester), homePhotoAlignment(const Size(800, 400), const Size(170, 163), f));
      expect(_alignment(tester).x, lessThan(0));
    });

    testWidgets('the gallery tiles and the carousel use the focus point', (tester) async {
      final image = await _picture(tester, 800, 400);
      final fake = _Fake(_state(image, n: 2, focus: const HomePhotoFocus(0, 0.5)));
      await tester.pumpWidget(_app(const V3HomePhotosPage(hasBottomNav: false), fake));
      await tester.pump();
      final tiles = tester.widgetList<V3HomePhotoImage>(find.byType(V3HomePhotoImage)).toList();
      expect(tiles, hasLength(2));
      expect(tiles.every((t) => t.focus == const HomePhotoFocus(0, 0.5)), isTrue);
      for (final im in tester.widgetList<Image>(find.byType(Image))) {
        expect(im.alignment, const Alignment(-1, 0));
      }

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 170,
            child: V3PhotoWidget(state: fake.state, onOpenGallery: () {}),
          ),
        ),
      ));
      await tester.pump();
      final slide = tester.widget<V3HomePhotoImage>(find.byType(V3HomePhotoImage).first);
      expect(slide.focus, const HomePhotoFocus(0, 0.5));
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('the adjust screen', () {
    testWidgets('a wide photo moves left and right only; the buttons nudge by '
        '5 percent and say where it is', (tester) async {
      final announcements = <String>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (m) async {
        if (m is Map && m['type'] == 'announce') announcements.add((m['data'] as Map)['message'] as String);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null));
      final h = tester.ensureSemantics();
      final image = await _picture(tester, 1200, 400);
      final fake = await _pumpAdjust(tester, image);

      final frame = _frame(tester);
      expect(frame.width / frame.height, closeTo(_tile.width / _tile.height, 1e-6), reason: 'the Home tile shape');
      expect(find.text(V3HomePhotoAdjustCopy.hint), findsOneWidget);
      expect(_enabled(tester, V3HomePhotoAdjustPage.upKey), isFalse);
      expect(_enabled(tester, V3HomePhotoAdjustPage.downKey), isFalse);
      expect(_enabled(tester, V3HomePhotoAdjustPage.leftKey), isTrue);
      expect(_enabled(tester, V3HomePhotoAdjustPage.rightKey), isTrue);
      expect(_enabled(tester, V3HomePhotoAdjustPage.resetKey), isFalse, reason: 'already centred');

      await tester.tap(find.byKey(V3HomePhotoAdjustPage.rightKey));
      await tester.pump();
      expect(announcements.last, 'Position: 55 percent across, 50 percent down');
      await tester.tap(find.byKey(V3HomePhotoAdjustPage.leftKey));
      await tester.tap(find.byKey(V3HomePhotoAdjustPage.leftKey));
      await tester.pump();
      expect(announcements.last, 'Position: 45 percent across, 50 percent down');
      expect(_alignment(tester).x, lessThan(0));
      expect(fake.saves, isEmpty, reason: 'nothing kept before Save');
      h.dispose();
    });

    testWidgets('a tall photo moves up and down only', (tester) async {
      final image = await _picture(tester, 400, 1200);
      await _pumpAdjust(tester, image);
      expect(_enabled(tester, V3HomePhotoAdjustPage.upKey), isTrue);
      expect(_enabled(tester, V3HomePhotoAdjustPage.downKey), isTrue);
      expect(_enabled(tester, V3HomePhotoAdjustPage.leftKey), isFalse);
      expect(_enabled(tester, V3HomePhotoAdjustPage.rightKey), isFalse);
      await tester.tap(find.byKey(V3HomePhotoAdjustPage.upKey));
      await tester.pump();
      expect(_alignment(tester).y, lessThan(0));
      expect(_alignment(tester).x, 0);
    });

    testWidgets('drag: the photo follows the finger and stops at its edge', (tester) async {
      final image = await _picture(tester, 1200, 400);
      final fake = await _pumpAdjust(tester, image);
      final frame = _frame(tester);
      final range = homePhotoFocusRange(const Size(1200, 400), frame);

      // Finger to the left: the photo goes left, more of its right side shows.
      await tester.drag(find.byKey(V3HomePhotoAdjustPage.frameKey), const Offset(-60, 0));
      await tester.pump();
      expect(_alignment(tester).x, greaterThan(0));
      // Far past the edge, and down too: no empty edge, no vertical move.
      await tester.drag(find.byKey(V3HomePhotoAdjustPage.frameKey), const Offset(-5000, 300));
      await tester.pump();
      expect(_alignment(tester), const Alignment(1, 0));
      expect(_enabled(tester, V3HomePhotoAdjustPage.rightKey), isFalse);

      await tester.ensureVisible(find.byKey(V3HomePhotoAdjustPage.saveKey));
      await tester.tap(find.byKey(V3HomePhotoAdjustPage.saveKey));
      await tester.pumpAndSettle();
      expect(fake.saves.single.$1, 'p0');
      expect(fake.saves.single.$2.x, closeTo(range.maxX, 1e-9));
      expect(fake.saves.single.$2.y, 0.5);
    });

    testWidgets('Reset goes back to the centre; Cancel keeps nothing', (tester) async {
      final image = await _picture(tester, 1200, 400);
      final fake = await _pumpAdjust(tester, image, focus: const HomePhotoFocus(0.2, 0.5));
      expect(_alignment(tester).x, lessThan(0), reason: 'opens where it was');
      await tester.tap(find.byKey(V3HomePhotoAdjustPage.resetKey));
      await tester.pump();
      expect(_alignment(tester), Alignment.center);
      await tester.ensureVisible(find.byKey(V3HomePhotoAdjustPage.cancelKey));
      await tester.tap(find.byKey(V3HomePhotoAdjustPage.cancelKey));
      await tester.pumpAndSettle();
      expect(fake.saves, isEmpty);
    });

    testWidgets('a photo that fits exactly cannot move and says so', (tester) async {
      final image = await _picture(tester, 341, 326);
      await _pumpAdjust(tester, image);
      expect(find.text(V3HomePhotoAdjustCopy.fits), findsOneWidget);
      expect(find.text(V3HomePhotoAdjustCopy.hint), findsNothing);
      for (final k in [
        V3HomePhotoAdjustPage.upKey,
        V3HomePhotoAdjustPage.downKey,
        V3HomePhotoAdjustPage.leftKey,
        V3HomePhotoAdjustPage.rightKey,
      ]) {
        expect(_enabled(tester, k), isFalse);
      }
    });

    testWidgets('320 by 568 at 200 percent text: Save is reachable; every '
        'target is at least 44 by 44', (tester) async {
      final image = await _picture(tester, 1200, 400);
      final fake = await _pumpAdjust(
        tester,
        image,
        media: const MediaQueryData(size: Size(320, 568), textScaler: TextScaler.linear(2)),
        tile: V3PhotoWidget.tileSizeFor(320, textScale: 2),
      );
      expect(tester.takeException(), isNull);
      for (final k in [
        V3HomePhotoAdjustPage.upKey,
        V3HomePhotoAdjustPage.downKey,
        V3HomePhotoAdjustPage.leftKey,
        V3HomePhotoAdjustPage.rightKey,
        V3HomePhotoAdjustPage.resetKey,
        V3HomePhotoAdjustPage.saveKey,
        V3HomePhotoAdjustPage.cancelKey,
      ]) {
        final s = tester.getSize(find.byKey(k));
        expect(s.width >= 44 && s.height >= 44, isTrue, reason: '$k $s');
      }
      await tester.scrollUntilVisible(find.byKey(V3HomePhotoAdjustPage.saveKey), 100);
      // V3.21d: the last reveal keeps Save clear of the pinned row; let it land.
      await tester.pump();
      await tester.tap(find.byKey(V3HomePhotoAdjustPage.saveKey));
      await tester.pumpAndSettle();
      expect(fake.saves, hasLength(1));
    });

    testWidgets('Reduce Motion: nothing animates on the screen', (tester) async {
      final image = await _picture(tester, 1200, 400);
      await _pumpAdjust(
        tester,
        image,
        media: const MediaQueryData(size: Size(393, 852), disableAnimations: true),
      );
      // The photo moves at once: no tween between positions.
      expect(tester.hasRunningAnimations, isFalse);
      final before = _alignment(tester);
      await tester.drag(find.byKey(V3HomePhotoAdjustPage.frameKey), const Offset(-40, 0));
      await tester.pump();
      expect(_alignment(tester).x, greaterThan(before.x));
      // The drag's end settles in the next frame; nothing glides after it.
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.tap(find.byKey(V3HomePhotoAdjustPage.leftKey));
      await tester.pump();
      expect(_alignment(tester).x, lessThan(1));
      expect(find.byType(AnimatedAlign), findsNothing);
    });

    testWidgets('Home records the tile it draws; the screen takes that shape', (tester) async {
      final image = await _picture(tester, 1200, 400);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 150, height: 200, child: V3PhotoWidget(state: _state(image), onOpenGallery: () {})),
          ),
        ),
      ));
      await tester.pump();
      expect(V3PhotoWidget.lastTileSize, const Size(150, 200));
      final fake = _Fake(_state(image));
      await tester.pumpWidget(_app(const V3HomePhotoAdjustPage(photoId: 'p0', hasBottomNav: false), fake));
      await tester.pump();
      final frame = _frame(tester);
      expect(frame.width / frame.height, closeTo(150 / 200, 1e-9));
    });

    testWidgets('the fallback shape is Home\'s tile: half the content width, or '
        'the whole width when Home stacks its cards', (tester) async {
      expect(V3PhotoWidget.tileSizeFor(393), const Size(170.5, 163));
      expect(V3PhotoWidget.tileSizeFor(320), const Size(134, 163));
      expect(V3PhotoWidget.tileSizeFor(320, textScale: 2), const Size(280, 163));
      expect(V3PhotoWidget.tileSizeFor(290), const Size(250, 163));
    });
  });

  group('from the gallery', () {
    testWidgets('Adjust in the viewer opens the screen; Save shows a toast with '
        'Undo, and Undo puts the old point back', (tester) async {
      final image = await _picture(tester, 1200, 400);
      final fake = _Fake(_state(image, n: 2));
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(const V3HomePhotosPage(hasBottomNav: false), fake));
      await tester.pump();
      await tester.tap(find.byKey(V3HomePhotosPage.tileKey('p1')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3PhotoViewerPage.adjustKey), findsOneWidget);
      await tester.tap(find.byKey(V3PhotoViewerPage.adjustKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3PhotoViewerPage.pageKey), findsNothing, reason: 'the viewer closed');
      expect(find.byKey(V3HomePhotoAdjustPage.pageKey), findsOneWidget);
      await tester.tap(find.byKey(V3HomePhotoAdjustPage.rightKey));
      await tester.pump();
      await tester.ensureVisible(find.byKey(V3HomePhotoAdjustPage.saveKey));
      await tester.tap(find.byKey(V3HomePhotoAdjustPage.saveKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3HomePhotosPage.pageKey), findsOneWidget);
      expect(find.text(V3HomePhotoAdjustCopy.saved), findsOneWidget);
      expect(fake.saves.single.$1, 'p1');
      expect(fake.saves.single.$2.x, closeTo(0.55, 1e-9));
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(fake.saves.last, ('p1', HomePhotoFocus.centre));
      await tester.pumpAndSettle(const Duration(seconds: 4));
    });

    testWidgets('a screen reader gets Adjust position on each tile', (tester) async {
      final h = tester.ensureSemantics();
      final image = await _picture(tester, 1200, 400);
      final fake = _Fake(_state(image, n: 2));
      await tester.pumpWidget(_app(const V3HomePhotosPage(hasBottomNav: false), fake));
      await tester.pump();
      final node = find.semantics.byLabel('Photo 1 of 2').evaluate().single;
      final ids = node.getSemanticsData().customSemanticsActionIds ?? const <int>[];
      final labels = [for (final id in ids) CustomSemanticsAction.getAction(id)!.label];
      expect(labels, contains(V3HomePhotosCopy.adjust));
      tester.semantics.customAction(
        find.semantics.byLabel('Photo 1 of 2'),
        const CustomSemanticsAction(label: V3HomePhotosCopy.adjust),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3HomePhotoAdjustPage.pageKey), findsOneWidget);
      expect(V3Size.minTapTarget, greaterThanOrEqualTo(44));
      h.dispose();
    });
  });
}
