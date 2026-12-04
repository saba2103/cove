// V3.10f: the full-screen photo (Mood's photo and a photo paper's pages).

import 'dart:async';
import 'dart:typed_data';

import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/v3/widgets/v3_photo_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../golden/golden_harness.dart' show loadV3GoldenAssets;

/// A real PNG, [w] × [h].
Uint8List v3TestPng(int w, int h, {int shade = 120}) {
  final i = img.Image(width: w, height: h);
  img.fill(i, color: img.ColorRgb8(shade, shade + 20, shade + 40));
  return Uint8List.fromList(img.encodePng(i));
}

const Key _open = ValueKey('open');

Future<void> _pump(
  WidgetTester tester, {
  required List<V3PhotoLoader> pages,
  String? title,
  Size size = const Size(393, 852),
  double textScale = 1,
  bool reduceMotion = true,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.pumpWidget(const SizedBox());
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: CoveTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: reduceMotion),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              key: _open,
              onPressed: () => unawaited(V3PhotoViewerPage.push(context, pages: pages, title: title)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(_open));
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
  }
}

double _scale(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byType(InteractiveViewer).first)
    .transformationController!
    .value
    .getMaxScaleOnAxis();

List<String> _labels(WidgetTester tester) {
  final out = <String>[];
  void walk(SemanticsNode n) {
    if (n.label.isNotEmpty) out.add(n.label);
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
  return out;
}

void main() {
  final png = v3TestPng(400, 300);
  Future<Uint8List?> load() async => png;

  testWidgets('opens fitted on ink, with Close and no share', (tester) async {
    await _pump(tester, pages: [load]);
    expect(find.byKey(V3PhotoViewerPage.pageKey), findsOneWidget);
    expect(find.byKey(V3PhotoViewerPage.closeKey), findsOneWidget);
    expect(find.textContaining('Share'), findsNothing);
    expect(find.byKey(V3PhotoViewerPage.counterKey), findsNothing, reason: 'one photo has no counter');
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.contain);
    expect(tester.getSize(find.byType(InteractiveViewer)), const Size(393, 852), reason: 'fitted to the screen');
  });

  testWidgets('Close, swipe down and system back each close it', (tester) async {
    await _pump(tester, pages: [load]);
    await tester.tap(find.byKey(V3PhotoViewerPage.closeKey));
    await _settle(tester);
    expect(find.byKey(V3PhotoViewerPage.pageKey), findsNothing);

    await tester.tap(find.byKey(_open));
    await _settle(tester);
    // A short drag springs back.
    await tester.drag(find.byType(InteractiveViewer), const Offset(0, 30));
    await _settle(tester);
    expect(find.byKey(V3PhotoViewerPage.pageKey), findsOneWidget);
    await tester.drag(find.byType(InteractiveViewer), const Offset(0, 300));
    await _settle(tester);
    expect(find.byKey(V3PhotoViewerPage.pageKey), findsNothing);

    await tester.tap(find.byKey(_open));
    await _settle(tester);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byKey(V3PhotoViewerPage.pageKey), findsNothing);
  });

  testWidgets('double tap zooms in and out; pinch zooms', (tester) async {
    await _pump(tester, pages: [load]);
    expect(_scale(tester), 1);
    final c = tester.getCenter(find.byType(InteractiveViewer));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(c);
    await tester.pumpAndSettle();
    expect(_scale(tester), closeTo(2.5, 0.01), reason: 'Reduce Motion: zooms at once');
    // Zoomed: a drag pans the photo, it does not close.
    await tester.drag(find.byType(InteractiveViewer), const Offset(0, 300));
    await _settle(tester);
    expect(find.byKey(V3PhotoViewerPage.pageKey), findsOneWidget);
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(c);
    await tester.pumpAndSettle();
    expect(_scale(tester), 1);

    final a = await tester.startGesture(c - const Offset(20, 0));
    final b = await tester.startGesture(c + const Offset(20, 0), pointer: 7);
    for (var i = 1; i <= 10; i++) {
      await a.moveTo(c - Offset(20.0 + i * 10, 0));
      await b.moveTo(c + Offset(20.0 + i * 10, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(_scale(tester), greaterThan(1.5));
  });

  testWidgets('with motion on, double tap animates to the same zoom', (tester) async {
    await _pump(tester, pages: [load], reduceMotion: false);
    final c = tester.getCenter(find.byType(InteractiveViewer));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(c);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(_scale(tester), inExclusiveRange(1, 2.5));
    await tester.pumpAndSettle();
    expect(_scale(tester), closeTo(2.5, 0.01));
  });

  testWidgets('pages: a title, "Page 1 of 3", swipe to the next', (tester) async {
    await _pump(tester, pages: [load, load, load], title: 'Car insurance');
    expect(find.text('Car insurance'), findsOneWidget);
    expect(find.text('Page 1 of 3', findRichText: true), findsOneWidget);
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await _settle(tester);
    expect(find.text('Page 2 of 3', findRichText: true), findsOneWidget);
  });

  testWidgets("a photo that cannot be read says Can't open this file", (tester) async {
    await _pump(tester, pages: [() async => null]);
    expect(find.byKey(V3PhotoViewerPage.errorKey), findsOneWidget);
    expect(find.text("Can't open this file"), findsOneWidget);
    await _pump(
      tester,
      pages: [
        () async => Uint8List.fromList([1, 2, 3, 4]),
      ],
    );
    expect(find.text("Can't open this file"), findsOneWidget, reason: 'bytes that do not decode');
  });

  testWidgets('screen reader: "Photo, full screen" and "Close"', (tester) async {
    final h = tester.ensureSemantics();
    await _pump(tester, pages: [load]);
    final labels = _labels(tester);
    expect(labels, containsAllInOrder(['Photo, full screen', 'Close']));
    h.dispose();
  });

  testWidgets('200 percent text at 320 wide with a long title: no overflow', (tester) async {
    await _pump(
      tester,
      pages: [load, load],
      title: 'Health insurance for both of us, family floater policy 2026',
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(V3PhotoViewerPage.titleKey), findsOneWidget);
  });

  testWidgets('decoded at the screen size, not the full picture', (tester) async {
    await _pump(tester, pages: [load]);
    final provider = tester.widget<Image>(find.byType(Image)).image as ResizeImage;
    expect((provider.width, provider.height), (393 * 2, 852 * 2));
    expect(provider.policy, ResizeImagePolicy.fit);
    expect(provider.allowUpscaling, isFalse);
  });

  testWidgets('hidden while the app is away (app switcher)', (tester) async {
    await _pump(tester, pages: [load]);
    expect(find.byType(Image), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.byType(Image), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
  });

  test('decode box: before and after for a 12 MP photo on a 393 wide phone', () {
    const photo = (w: 4000, h: 3000);
    const dpr = 2.75;
    int fitBytes(({int width, int height}) box) {
      final s = [box.width / photo.w, box.height / photo.h, 1.0].reduce((a, b) => a < b ? a : b);
      return (photo.w * s).round() * (photo.h * s).round() * 4;
    }

    final before = photo.w * photo.h * 4; // Image.memory with no size: 48 MB
    final inline = fitBytes(v3PhotoDecodeBox(const Size(353, 353 * 3 / 4), dpr));
    final viewer = fitBytes(v3PhotoDecodeBox(const Size(393, 852), dpr, zoom: 2));
    expect(before, 48000000);
    expect(inline, lessThan(3 * 1024 * 1024));
    expect(viewer, lessThan(before ~/ 3));
  });
}
