import 'dart:async';
import 'dart:io';

import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_photo_loading.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A picture that decodes when the test says so.
class _HeldImage extends ImageProvider<_HeldImage> {
  final Completer<ImageInfo> done = Completer<ImageInfo>();

  @override
  Future<_HeldImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture<_HeldImage>(this);

  @override
  ImageStreamCompleter loadImage(_HeldImage key, ImageDecoderCallback decode) => OneFrameImageStreamCompleter(done.future);
}

/// V3.11f items 5 and 7: the calm loader where a photo decrypts.
void main() {
  Widget box(Widget child, {bool reduceMotion = false}) => MediaQuery(
    data: MediaQueryData(size: const Size(393, 852), disableAnimations: reduceMotion),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: SizedBox(width: 120, height: 90, child: child)),
    ),
  );

  final sweep = find.byKey(V3PhotoLoading.sweepKey);

  testWidgets('nothing before 120 ms, the loader after', (tester) async {
    await tester.pumpWidget(box(const V3PhotoReveal(image: null)));
    expect(sweep, findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(sweep, findsNothing, reason: 'a fast load never flashes it');
    await tester.pump(const Duration(milliseconds: 30));
    expect(sweep, findsOneWidget);
    expect(tester.getSize(sweep), const Size(120, 90), reason: "the thumbnail's own size");
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.binding.hasScheduledFrame, isTrue, reason: 'the sweep moves');
  });

  testWidgets('a picture ready before 120 ms never shows the loader', (tester) async {
    final image = _HeldImage();
    await tester.pumpWidget(box(V3PhotoReveal(image: image)));
    final pic = await tester.runAsync(() => createTestImage(width: 8, height: 6));
    image.done.complete(ImageInfo(image: pic!));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(sweep, findsNothing);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('the picture fades in over the loader in 150 ms', (tester) async {
    final image = _HeldImage();
    await tester.pumpWidget(box(V3PhotoReveal(image: image)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(sweep, findsOneWidget);
    expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 0);
    final pic = await tester.runAsync(() => createTestImage(width: 8, height: 6));
    image.done.complete(ImageInfo(image: pic!));
    await tester.pump();
    expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 1);
    expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).duration, V3Motion.quick);
    await tester.pump(const Duration(milliseconds: 75));
    final mid = tester.widget<FadeTransition>(find.descendant(of: find.byType(AnimatedOpacity), matching: find.byType(FadeTransition))).opacity.value;
    expect(mid, inExclusiveRange(0, 1), reason: 'half way through the fade');
    expect(sweep, findsOneWidget, reason: 'the picture fades in over the loader');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(sweep, findsNothing, reason: 'gone once the picture covers it');
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('Reduce Motion: the same shape, still; the picture shows at once', (tester) async {
    final image = _HeldImage();
    await tester.pumpWidget(box(V3PhotoReveal(image: image), reduceMotion: true));
    await tester.pump(const Duration(milliseconds: 130));
    expect(sweep, findsOneWidget);
    expect(tester.getSize(sweep), const Size(120, 90));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'no motion');
    final pic = await tester.runAsync(() => createTestImage(width: 8, height: 6));
    image.done.complete(ImageInfo(image: pic!));
    await tester.pump();
    expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).duration, Duration.zero);
    await tester.pump();
    await tester.pump();
    expect(sweep, findsNothing);
  });

  testWidgets('the sweep comes to rest; never a loader that moves for ever', (tester) async {
    await tester.pumpWidget(box(const V3PhotoReveal(image: null)));
    await tester.pump(const Duration(milliseconds: 130));
    // A frame starts each sweep and a frame ends it.
    for (var i = 0; i < kV3PhotoLoaderSweeps * 2 + 2; i++) {
      await tester.pump(kV3PhotoLoaderSweep);
    }
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('failed: the quiet failed state, not a loader', (tester) async {
    await tester.pumpWidget(box(const V3PhotoReveal(image: null, failed: true)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(V3PhotoFailed.failedKey), findsOneWidget);
    expect(sweep, findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a picture that will not decode shows the failed state', (tester) async {
    final image = _HeldImage();
    await tester.pumpWidget(box(V3PhotoReveal(image: image, failedChild: const Text('x', key: Key('failed')))));
    await tester.pump(const Duration(milliseconds: 300));
    image.done.completeError(StateError('bad bytes'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('failed')), findsOneWidget);
    expect(sweep, findsNothing);
  });

  test('guard: every place a photo thumbnail decrypts uses the loader', () {
    // V3.11f item 6: the places found by grep (Image.memory, a FutureBuilder
    // over decrypted bytes, the still picture placeholders).
    const places = <String, String>{
      'lib/v3/documents/v3_paper_page.dart': 'V3PhotoReveal(', // strip and paper viewer
      'lib/v3/widgets/v3_photo_viewer.dart': 'V3PhotoReveal(', // Mood, paper and gallery viewer
      'lib/v3/more/mood/v3_mood_page.dart': 'V3PhotoReveal(', // Mood thumbnail
      'lib/v3/home/widgets/photo_carousel.dart': 'V3PhotoReveal(', // Home carousel and gallery tiles
      'lib/v3/home/widgets/photo_widget.dart': 'V3HomePhotoImage(', // Home single photo
      'lib/v3/home/v3_home_photos_page.dart': 'V3HomePhotoImage(', // gallery tiles
    };
    for (final e in places.entries) {
      expect(File(e.key).readAsStringSync(), contains(e.value), reason: e.key);
    }
    expect(File('lib/v3/documents/v3_paper_page.dart').readAsStringSync(), contains('_card(const V3PhotoLoading()'),
        reason: 'the PDF card thumbnail');
    // No decrypted picture is drawn any other way in v3.
    final offenders = <String>[];
    for (final f in Directory('lib/v3').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final src = f.readAsStringSync();
      if (src.contains('Image.memory(')) offenders.add('${f.path}: Image.memory');
      if (src.contains('FutureBuilder<Uint8List') && !places.containsKey(f.path)) offenders.add('${f.path}: FutureBuilder over bytes');
    }
    expect(offenders, isEmpty);
  });
}
