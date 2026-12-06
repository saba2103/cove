// V3.11e: the Home photo carousel and the Home photos gallery.
import 'dart:convert';
import 'dart:io';

import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_photo_store.dart';
import 'package:cove/v3/home/v3_home_photo_controller.dart';
import 'package:cove/v3/home/v3_home_photos_page.dart';
import 'package:cove/v3/home/widgets/photo_carousel.dart';
import 'package:cove/v3/home/widgets/photo_widget.dart';
import 'package:cove/v3/widgets/v3_photo_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fixed_home_photos.dart';

final Uint8List _kPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
);

const Duration _slide = V3HomePhotoCarousel.slide;
const Duration _interval = V3HomePhotoCarousel.interval;

/// The gallery's data in memory: each change replaces the state, as the
/// real notifier does after the store reads back.
class _FakePhotos extends V3HomePhotoNotifier {
  V3HomePhotoState initial;
  _FakePhotos(this.initial);

  final List<List<String>> reorders = <List<String>>[];
  int picks = 0;
  int next = 100;

  @override
  V3HomePhotoState build() => initial;

  void show(List<String> ids, {int arriving = 0, List<String> damaged = const <String>[]}) {
    state = V3HomePhotoState(
      memoryBytes: ids.isEmpty ? null : kTinyPng,
      photos: [
        for (var i = 0; i < ids.length; i++)
          V3HomePhoto(id: ids[i], order: i, updatedAt: DateTime.utc(2026, 12, 1), bytes: kTinyPng),
      ],
      arriving: arriving,
      damagedIds: damaged,
      revision: state.revision + 1,
    );
  }

  List<String> get ids => [for (final p in state.photos) p.id];

  @override
  Future<V3HomePhotoAddResult?> pickAndAddPhotos() async {
    picks++;
    if (state.heldCount + 2 > HomePhotoStore.maxPhotos) {
      return const V3HomePhotoAddResult(added: 0, overLimit: true);
    }
    show([...ids, 'p${next++}', 'p${next++}'], damaged: state.damagedIds);
    return const V3HomePhotoAddResult(added: 2);
  }

  @override
  Future<RemovedV3HomePhoto?> remove(String id) async {
    final i = ids.indexOf(id);
    show([...ids]..remove(id), damaged: [...state.damagedIds]..remove(id));
    if (i < 0) return null;
    return RemovedV3HomePhoto(id: id, order: i, extension: 'jpg', bytes: kTinyPng);
  }

  @override
  Future<void> restore(RemovedV3HomePhoto removed) async {
    show([...ids]..insert(removed.order!, removed.id!));
  }

  @override
  Future<void> reorder(List<String> order) async {
    reorders.add(order);
    show(order.where(ids.contains).toList());
  }
}

V3HomePhotoState _photos(int n) => fixedHomePhotos(n);

Widget _app(Widget child, {List<Override> overrides = const [], MediaQueryData? media}) {
  return ProviderScope(
    overrides: overrides,
    child: MediaQuery(
      data: media ?? const MediaQueryData(size: Size(393, 852)),
      child: MaterialApp(home: child),
    ),
  );
}

Widget _tile(V3HomePhotoState state, {VoidCallback? onOpen, VoidCallback? onPick}) => Scaffold(
  body: Center(
    child: SizedBox(
      width: 170,
      child: V3PhotoWidget(state: state, onOpenGallery: onOpen, onPickPhoto: onPick),
    ),
  ),
);

/// V3.12b: no page dots anywhere on the Home tile.
void _expectNoDots() {
  expect(find.byKey(const ValueKey<String>('v3_home_photo_dots')), findsNothing);
  expect(find.byType(AnimatedContainer), findsNothing, reason: 'the dots were AnimatedContainers');
}

String _label(WidgetTester tester) =>
    tester.getSemantics(find.byKey(V3HomePhotoCarousel.carouselKey)).label;

Future<void> _pumpTile(
  WidgetTester tester,
  V3HomePhotoState state, {
  bool reduceMotion = false,
  bool screenReader = false,
  VoidCallback? onOpen,
}) async {
  await tester.pumpWidget(_app(
    _tile(state, onOpen: onOpen ?? () {}),
    media: MediaQueryData(
      size: const Size(393, 852),
      disableAnimations: reduceMotion,
      accessibleNavigation: screenReader,
    ),
  ));
  await tester.pump();
}

/// Disposes the carousel so no timer is left running.
Future<void> _done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
}

Future<_FakePhotos> _pumpGallery(
  WidgetTester tester,
  V3HomePhotoState state, {
  MediaQueryData? media,
}) async {
  final fake = _FakePhotos(state);
  await tester.pumpWidget(_app(
    const V3HomePhotosPage(),
    overrides: [v3HomePhotoProvider.overrideWith(() => fake)],
    media: media,
  ));
  await tester.pump();
  return fake;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3HomePhotoNotifier.resetTestState();
  });

  group('Carousel on Home', () {
    testWidgets('one photo: shown as before, no dots, no movement', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpTile(tester, _photos(1));
      expect(find.byKey(V3HomePhotoCarousel.carouselKey), findsNothing);
      _expectNoDots();
      expect(tester.getSemantics(find.byKey(V3PhotoWidget.cardKey)).label, 'Photo of the two of you on Home.');
      // The picture decodes and fades in (V3.11f); after that nothing moves.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 30));
      expect(tester.binding.hasScheduledFrame, isFalse);
      await _done(tester);
      h.dispose();
    });

    testWidgets('two photos: no dots, and a slide every 5 seconds that loops', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpTile(tester, _photos(2));
      expect(find.byKey(V3HomePhotoCarousel.carouselKey), findsOneWidget);
      _expectNoDots();
      expect(_label(tester), 'Photo 1 of 2');
      await tester.pump(_interval);
      await tester.pump(_slide);
      expect(_label(tester), 'Photo 2 of 2');
      await tester.pump(_interval - _slide);
      await tester.pump(_slide);
      expect(_label(tester), 'Photo 1 of 2', reason: 'the last slides on to the first');
      await _done(tester);
      h.dispose();
    });

    testWidgets('five photos: nothing moves before 5 s; a 400 ms slide after', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpTile(tester, _photos(5));
      _expectNoDots();
      await tester.pump(_interval - const Duration(milliseconds: 100));
      expect(_label(tester), 'Photo 1 of 5');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.binding.hasScheduledFrame, isTrue, reason: 'mid-slide');
      await tester.pump(const Duration(milliseconds: 200));
      expect(_label(tester), 'Photo 2 of 5');
      for (var i = 0; i < 3; i++) {
        await tester.pump(_interval - _slide);
        await tester.pump(_slide);
      }
      expect(_label(tester), 'Photo 5 of 5');
      await _done(tester);
      h.dispose();
    });

    testWidgets('twelve photos: no dots; the reader still hears n of 12', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpTile(tester, _photos(12));
      _expectNoDots();
      expect(_label(tester), 'Photo 1 of 12');
      expect(
        tester.getSemantics(find.byKey(V3HomePhotoCarousel.carouselKey)),
        isSemantics(
          label: 'Photo 1 of 12',
          isButton: true,
          hasTapAction: true,
          hasIncreaseAction: true,
          hasDecreaseAction: true,
          hasScrollLeftAction: true,
          hasScrollRightAction: true,
        ),
      );
      tester.semantics.decrease(find.semantics.byLabel('Photo 1 of 12'));
      await tester.pumpAndSettle();
      expect(_label(tester), 'Photo 12 of 12', reason: 'back from the first goes to the last');
      await _done(tester);
      h.dispose();
    });

    testWidgets('paused while a finger is on it', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpTile(tester, _photos(3));
      final finger = await tester.startGesture(tester.getCenter(find.byKey(V3HomePhotoCarousel.carouselKey)));
      await tester.pump(const Duration(seconds: 12));
      expect(_label(tester), 'Photo 1 of 3');
      await finger.up();
      await tester.pump(_interval);
      await tester.pump(_slide);
      expect(_label(tester), 'Photo 2 of 3');
      await _done(tester);
      h.dispose();
    });

    testWidgets('swipe by hand moves it, then it rests 8 s', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpTile(tester, _photos(5));
      await tester.fling(find.byKey(V3HomePhotoCarousel.carouselKey), const Offset(-150, 0), 800);
      await tester.pumpAndSettle();
      expect(_label(tester), 'Photo 2 of 5');
      await tester.fling(find.byKey(V3HomePhotoCarousel.carouselKey), const Offset(150, 0), 800);
      await tester.pumpAndSettle();
      expect(_label(tester), 'Photo 1 of 5', reason: 'swipe right goes back');
      await tester.fling(find.byKey(V3HomePhotoCarousel.carouselKey), const Offset(-150, 0), 800);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 7));
      expect(_label(tester), 'Photo 2 of 5', reason: 'still resting after the swipe');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(_slide);
      expect(_label(tester), 'Photo 3 of 5');
      await _done(tester);
      h.dispose();
    });

    testWidgets('Reduce Motion: never moves on its own; swipe still works, no dots', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpTile(tester, _photos(3), reduceMotion: true);
      _expectNoDots();
      await tester.pump(const Duration(seconds: 30));
      expect(_label(tester), 'Photo 1 of 3');
      await tester.fling(find.byKey(V3HomePhotoCarousel.carouselKey), const Offset(-150, 0), 800);
      await tester.pumpAndSettle();
      expect(_label(tester), 'Photo 2 of 3');
      await tester.pump(const Duration(seconds: 30));
      expect(_label(tester), 'Photo 2 of 3');
      await _done(tester);
      h.dispose();
    });

    testWidgets('stops in the background and starts again on return', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpTile(tester, _photos(3));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 30));
      expect(_label(tester), 'Photo 1 of 3');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(_interval);
      await tester.pump(_slide);
      expect(_label(tester), 'Photo 2 of 3');
      await _done(tester);
      h.dispose();
    });

    testWidgets('stops while another page covers Home', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpTile(tester, _photos(3));
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Covering'))));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 30));
      nav.pop();
      await tester.pumpAndSettle();
      expect(_label(tester), 'Photo 1 of 3', reason: 'no slide while covered');
      await tester.pump(_interval);
      await tester.pump(_slide);
      expect(_label(tester), 'Photo 2 of 3');
      await _done(tester);
      h.dispose();
    });

    testWidgets('screen reader: no auto-advance; adjust actions move it; names say n of m', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpTile(tester, _photos(5), screenReader: true);
      await tester.pump(const Duration(seconds: 30));
      expect(_label(tester), 'Photo 1 of 5', reason: 'the reader keeps its place');
      final node = tester.getSemantics(find.byKey(V3HomePhotoCarousel.carouselKey));
                        expect(node, isSemantics(isButton: true, hasTapAction: true, hasIncreaseAction: true, hasDecreaseAction: true));
      tester.semantics.increase(find.semantics.byLabel('Photo 1 of 5'));
      await tester.pumpAndSettle();
      expect(_label(tester), 'Photo 2 of 5');
      tester.semantics.decrease(find.semantics.byLabel('Photo 2 of 5'));
      await tester.pumpAndSettle();
      expect(_label(tester), 'Photo 1 of 5');
      await _done(tester);
      h.dispose();
    });

    testWidgets('a photo arriving keeps the one in view', (tester) async {
      final h = tester.ensureSemantics();
      final notifier = ValueNotifier<V3HomePhotoState>(_photos(3));
      await tester.pumpWidget(_app(
        ValueListenableBuilder<V3HomePhotoState>(
          valueListenable: notifier,
          builder: (_, s, _) => _tile(s, onOpen: () {}),
        ),
        media: const MediaQueryData(size: Size(393, 852), disableAnimations: true),
      ));
      await tester.fling(find.byKey(V3HomePhotoCarousel.carouselKey), const Offset(-150, 0), 800);
      await tester.pumpAndSettle();
      expect(_label(tester), 'Photo 2 of 3');
      notifier.value = _photos(4);
      await tester.pump();
      expect(_label(tester), 'Photo 2 of 4');
      await _done(tester);
      h.dispose();
    });

    testWidgets('tap opens the gallery', (tester) async {
      await tester.pumpWidget(_app(
        _tile(_photos(3)),
        overrides: [fixedHomePhotosOverride(_photos(3))],
        media: const MediaQueryData(size: Size(393, 852), disableAnimations: true),
      ));
      await tester.tap(find.byKey(V3HomePhotoCarousel.carouselKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3HomePhotosPage.pageKey), findsOneWidget);
      expect(find.text(V3HomePhotosCopy.title), findsOneWidget);
      await _done(tester);
    });

    testWidgets('one photo: tap opens the gallery too', (tester) async {
      await tester.pumpWidget(_app(
        _tile(_photos(1)),
        overrides: [fixedHomePhotosOverride(_photos(1))],
      ));
      await tester.tap(find.byKey(V3PhotoWidget.cardKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3HomePhotosPage.pageKey), findsOneWidget);
    });

    testWidgets('no photo yet: tap opens the picker', (tester) async {
      var picked = 0;
      await tester.pumpWidget(_app(
        _tile(const V3HomePhotoState()),
        overrides: [
          fixedHomePhotosOverride(const V3HomePhotoState()),
          v3PhotoPickerProvider.overrideWithValue(() async {
            picked++;
            return null;
          }),
        ],
      ));
      await tester.tap(find.byKey(V3PhotoWidget.emptyTileKey));
      await tester.pumpAndSettle();
      expect(picked, 1);
      expect(find.byKey(V3HomePhotosPage.pageKey), findsNothing);
    });

    testWidgets('Edit mode still shows Replace and Remove, not the carousel', (tester) async {
      await tester.pumpWidget(_app(Scaffold(
        body: SizedBox(width: 170, child: V3PhotoWidget(state: _photos(3), isEditing: true)),
      )));
      expect(find.byKey(V3HomePhotoCarousel.carouselKey), findsNothing);
      expect(find.byKey(V3PhotoWidget.replaceButtonKey), findsOneWidget);
    });
  });

  group('Gallery', () {
    testWidgets('empty: the add card opens the picker', (tester) async {
      final fake = await _pumpGallery(tester, _photos(0));
      expect(find.byKey(V3HomePhotosPage.emptyKey), findsOneWidget);
      expect(find.byKey(V3HomePhotosPage.countKey), findsNothing);
      await tester.tap(find.byKey(V3HomePhotosPage.emptyKey));
      await tester.pump();
      expect(fake.picks, 1);
      expect(find.byKey(V3HomePhotosPage.gridKey), findsOneWidget);
    });

    testWidgets('add: several at once, with a toast', (tester) async {
      final fake = await _pumpGallery(tester, _photos(2));
      expect(find.text('2 of 12 photos', findRichText: true), findsOneWidget);
      await tester.tap(find.byKey(V3HomePhotosPage.addKey));
      await tester.pump();
      expect(fake.picks, 1);
      expect(fake.ids, hasLength(4));
      expect(find.text('2 photos added to Home'), findsOneWidget);
      expect(find.text('4 of 12 photos', findRichText: true), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('at the limit: a plain line, and Add does nothing', (tester) async {
      final h = tester.ensureSemantics();
      final fake = await _pumpGallery(tester, _photos(12));
      expect(find.byKey(V3HomePhotosPage.limitKey), findsOneWidget);
      expect(find.text(kV3HomePhotoLimitMessage, findRichText: true), findsOneWidget);
      expect(tester.getSemantics(find.byKey(V3HomePhotosPage.addKey)), isSemantics(isEnabled: false));
      await tester.tap(find.byKey(V3HomePhotosPage.addKey));
      await tester.pump();
      expect(fake.picks, 0);
      h.dispose();
    });

    testWidgets('a pick past the limit says so', (tester) async {
      final fake = await _pumpGallery(tester, _photos(11));
      await tester.tap(find.byKey(V3HomePhotosPage.addKey));
      await tester.pump();
      expect(fake.picks, 1);
      expect(fake.ids, hasLength(11));
      expect(find.text(kV3HomePhotoLimitMessage), findsWidgets);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('remove: gone at once, with a toast and Undo that puts it back in place', (tester) async {
      final fake = await _pumpGallery(tester, _photos(3));
      await tester.tap(find.byKey(V3HomePhotosPage.removeKey('p1')));
      await tester.pump();
      expect(find.byKey(V3HomePhotosPage.tileKey('p1')), findsNothing);
      expect(find.text(V3HomePhotosCopy.removed), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
      await tester.pump();
      expect(fake.ids, ['p0', 'p1', 'p2']);
      expect(find.byKey(V3HomePhotosPage.tileKey('p1')), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('reorder: long-press and drag onto another photo', (tester) async {
      final fake = await _pumpGallery(tester, _photos(3));
      final from = tester.getCenter(find.byKey(V3HomePhotosPage.tileKey('p0')));
      final to = tester.getCenter(find.byKey(V3HomePhotosPage.tileKey('p2')));
      final g = await tester.startGesture(from);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await g.moveTo(Offset.lerp(from, to, 0.5)!);
      await tester.pump();
      await g.moveTo(to);
      await tester.pump();
      await g.up();
      await tester.pump();
      expect(fake.reorders.single, ['p1', 'p2', 'p0']);
      expect(find.text(V3HomePhotosCopy.moved), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('reorder: Move earlier and Move later for a screen reader', (tester) async {
      final h = tester.ensureSemantics();
      final fake = await _pumpGallery(tester, _photos(3));
      tester.semantics.customAction(
        find.semantics.byLabel('Photo 2 of 3'),
        const CustomSemanticsAction(label: V3HomePhotosCopy.moveEarlier),
      );
      await tester.pump();
      expect(fake.reorders.last, ['p1', 'p0', 'p2']);
      tester.semantics.customAction(
        find.semantics.byLabel('Photo 1 of 3'),
        const CustomSemanticsAction(label: V3HomePhotosCopy.moveLater),
      );
      await tester.pump();
      expect(fake.reorders.last, ['p0', 'p1', 'p2']);
      await tester.pump(const Duration(seconds: 4));
      h.dispose();
    });

    testWidgets('reorder and remove from the keyboard', (tester) async {
      final fake = await _pumpGallery(tester, _photos(3));
      final inTile = tester.element(find.descendant(
        of: find.byKey(V3HomePhotosPage.tileKey('p0')),
        matching: find.byType(V3HomePhotoImage),
      ));
      Focus.of(inTile).requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pump();
      expect(fake.reorders.last, ['p1', 'p0', 'p2']);
      final again = tester.element(find.descendant(
        of: find.byKey(V3HomePhotosPage.tileKey('p2')),
        matching: find.byType(V3HomePhotoImage),
      ));
      Focus.of(again).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      expect(fake.ids, ['p1', 'p0']);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('screen reader names and actions on each photo', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpGallery(tester, _photos(3));
      expect(find.semantics.byLabel('Photo 1 of 3'), findsOne);
      expect(find.semantics.byLabel('Photo 3 of 3'), findsOne);
      final middle = find.semantics.byLabel('Photo 2 of 3').evaluate().single;
      final actions = middle.getSemanticsData().customSemanticsActionIds ?? const <int>[];
      expect(actions, hasLength(4), reason: 'Move earlier, Move later, Adjust position (V3.11i), Remove');
      final firstActions =
          find.semantics.byLabel('Photo 1 of 3').evaluate().single.getSemanticsData().customSemanticsActionIds;
      expect(firstActions, hasLength(3), reason: 'no Move earlier on the first');
      expect(find.semantics.byLabel('Remove photo, Photo 2 of 3'), findsOne);
      expect(find.semantics.byLabel('Add photos'), findsOne);
      h.dispose();
    });

    testWidgets('tap a photo: full screen in the shared viewer, swipe between them', (tester) async {
      await _pumpGallery(tester, _photos(3));
      await tester.tap(find.byKey(V3HomePhotosPage.tileKey('p1')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3PhotoViewerPage.pageKey), findsOneWidget);
      expect(find.text('Photo 2 of 3', findRichText: true), findsOneWidget);
      await tester.fling(find.byKey(V3PhotoViewerPage.pageKey), const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Photo 3 of 3', findRichText: true), findsOneWidget);
      await tester.tap(find.byKey(V3PhotoViewerPage.closeKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3PhotoViewerPage.pageKey), findsNothing);
    });

    testWidgets('changes from the other phone show without a reload', (tester) async {
      final fake = await _pumpGallery(tester, _photos(2));
      fake.show(['p0', 'p1'], arriving: 1);
      await tester.pump();
      expect(find.byKey(V3HomePhotosPage.arrivingKey(0)), findsOneWidget);
      expect(find.text(V3HomePhotosCopy.arriving), findsOneWidget);
      fake.show(['p0', 'p1', 'p9']);
      await tester.pump();
      expect(find.byKey(V3HomePhotosPage.arrivingKey(0)), findsNothing);
      expect(find.byKey(V3HomePhotosPage.tileKey('p9')), findsOneWidget);
      fake.show(['p1', 'p9']);
      await tester.pump();
      expect(find.byKey(V3HomePhotosPage.tileKey('p0')), findsNothing);
    });

    testWidgets('a photo that will not open: a calm tile that can be removed', (tester) async {
      final fake = await _pumpGallery(tester, fixedHomePhotos(1, damagedIds: const ['bad']));
      expect(find.byKey(V3HomePhotosPage.damagedKey('bad')), findsOneWidget);
      expect(find.text(kV3PhotoCannotOpen), findsOneWidget);
      expect(find.text('2 of 12 photos', findRichText: true), findsOneWidget);
      await tester.tap(find.byKey(V3HomePhotosPage.removeKey('bad')));
      await tester.pump();
      expect(fake.state.damagedIds, isEmpty);
      expect(find.byKey(V3HomePhotosPage.damagedKey('bad')), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });

    for (final (w, h, scale) in [(320.0, 568.0, 1.0), (320.0, 568.0, 2.0), (393.0, 852.0, 2.0)]) {
      testWidgets('fits at ${w.toInt()} by ${h.toInt()}, text at ${(scale * 100).toInt()} percent', (tester) async {
        tester.view
          ..physicalSize = Size(w, h)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final media = MediaQueryData(size: Size(w, h), textScaler: TextScaler.linear(scale), disableAnimations: true);
        await _pumpGallery(tester, fixedHomePhotos(12, arriving: 1, damagedIds: const []), media: media);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await _pumpGallery(tester, _photos(0), media: media);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(_app(_tile(_photos(12)), media: media));
        expect(tester.takeException(), isNull);
        await _done(tester);
      });
    }
  });

  group('Gallery on the real store', () {
    testWidgets('a photo sent by the other phone appears; its removal takes it away', (tester) async {
      final tmp = Directory.systemTemp.createTempSync('cove_v3_11e_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final keys = _Keys();
      await keys.saveKey('home_v3', Uint8List.fromList(List<int>.generate(32, (i) => i)));
      final other = HomePhotoStore(keyStore: keys, root: () async => Directory('${tmp.path}/other'));

      await tester.pumpWidget(_app(
        const V3HomePhotosPage(),
        overrides: [
          activeHomeIdProvider.overrideWith(_Home.new),
          homeKeyStoreProvider.overrideWithValue(keys),
          v3PhotoDocumentsDirProvider.overrideWithValue(() async => tmp),
          coveEmitActionProvider.overrideWithValue(({
            required String eventType,
            required Map<String, dynamic> payload,
            String? targetHomeId,
          }) async {}),
        ],
        media: const MediaQueryData(size: Size(393, 852), disableAnimations: true),
      ));
      Future<void> io(bool Function() done) async {
        for (var i = 0; i < 100 && !done(); i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump();
        }
      }

      await io(() => find.byKey(V3HomePhotosPage.emptyKey).evaluate().isNotEmpty);
      expect(find.byKey(V3HomePhotosPage.emptyKey), findsOneWidget);
      final container = ProviderScope.containerOf(tester.element(find.byKey(V3HomePhotosPage.pageKey)));
      final mine = container.read(v3HomePhotoStoreProvider);

      late HomePhotoStamp stamp;
      await tester.runAsync(() async {
        final (s, sealed) = (await other.saveLocal('home_v3', _kPng))!;
        stamp = s;
        for (final p in HomePhotoStore.setPayloads(s, sealed)) {
          await mine.applyInbound(homeId: 'home_v3', eventType: HomePhotoEventTypes.set, payload: p);
        }
      });
      await io(() => find.byKey(V3HomePhotosPage.tileKey(stamp.id)).evaluate().isNotEmpty);
      expect(find.byKey(V3HomePhotosPage.tileKey(stamp.id)), findsOneWidget);

      await tester.runAsync(() async {
        final gone = (await other.removeLocal('home_v3', id: stamp.id))!;
        await mine.applyInbound(
          homeId: 'home_v3',
          eventType: HomePhotoEventTypes.removed,
          payload: HomePhotoStore.removedPayload(gone),
        );
      });
      await io(() => find.byKey(V3HomePhotosPage.tileKey(stamp.id)).evaluate().isEmpty);
      expect(find.byKey(V3HomePhotosPage.tileKey(stamp.id)), findsNothing);
    });

    testWidgets('a part-received photo shows as on its way, never half', (tester) async {
      final tmp = Directory.systemTemp.createTempSync('cove_v3_11e_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final keys = _Keys();
      await keys.saveKey('home_v3', Uint8List.fromList(List<int>.generate(32, (i) => i)));
      final store = HomePhotoStore(keyStore: keys, root: () async => Directory('${tmp.path}/cove_private'));
      final other = HomePhotoStore(keyStore: keys, root: () async => Directory('${tmp.path}/other'));
      final big = Uint8List.fromList(List<int>.generate(150000, (i) => i % 251));
      final count = await tester.runAsync(() async {
        final (s, sealed) = (await other.saveLocal('home_v3', big))!;
        final parts = HomePhotoStore.setPayloads(s, sealed);
        expect(parts.length, greaterThan(1));
        await store.applyInbound(homeId: 'home_v3', eventType: HomePhotoEventTypes.set, payload: parts.first);
        return (arriving: await store.arrivingCount('home_v3'), shown: (await store.readAll('home_v3')).length);
      });
      expect(count!.arriving, 1);
      expect(count.shown, 0);
    });

    testWidgets('two photos arriving in parts at once: finishing one keeps the other\'s parts', (tester) async {
      final tmp = Directory.systemTemp.createTempSync('cove_v3_11e_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final keys = _Keys();
      await keys.saveKey('home_v3', Uint8List.fromList(List<int>.generate(32, (i) => i)));
      final store = HomePhotoStore(keyStore: keys, root: () async => Directory('${tmp.path}/cove_private'));
      final other = HomePhotoStore(keyStore: keys, root: () async => Directory('${tmp.path}/other'));
      final shown = await tester.runAsync(() async {
        final big = Uint8List.fromList(List<int>.generate(150000, (i) => i % 251));
        final (a, sa) = (await other.saveLocal('home_v3', big))!;
        final (b, sb) = (await other.saveLocal('home_v3', big))!;
        final pa = HomePhotoStore.setPayloads(a, sa);
        final pb = HomePhotoStore.setPayloads(b, sb);
        Future<void> apply(Map<String, dynamic> p) =>
            store.applyInbound(homeId: 'home_v3', eventType: HomePhotoEventTypes.set, payload: p);
        await apply(pb.first);
        for (final p in pa) {
          await apply(p);
        }
        expect(await store.arrivingCount('home_v3'), 1);
        for (final p in pb.skip(1)) {
          await apply(p);
        }
        return (await store.readAll('home_v3')).length;
      });
      expect(shown, 2);
    });
  });
}

class _Keys extends HomeKeyStore {
  final Map<String, Uint8List> _keys = <String, Uint8List>{};
  @override
  Future<void> saveKey(String homeId, Uint8List key) async => _keys[homeId] = key;
  @override
  Future<Uint8List?> getKey(String homeId) async => _keys[homeId];
}

class _Home extends Notifier<String?> implements ActiveHomeNotifier {
  @override
  String? build() => 'home_v3';
  @override
  void setActiveHome(String homeId) => state = homeId;
}
