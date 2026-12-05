// V3.11k item 5: 393-wide renders of the V3.11i and V3.11j screens built
// without a design. Not a test: no `_test` suffix, so tool/check.sh never
// runs it. Run by hand:
//   flutter test --update-goldens test/compare/v3_11k_unframed_render.dart
// Writes PNGs (light, 393 x 852, 1x, fixture data) to
// build/compare/V3.11k/unframed/.
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/features/profile/delete_data_dialog.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_photo_focus.dart';
import 'package:cove/v3/home/v3_home_photo_adjust_page.dart';
import 'package:cove/v3/home/v3_home_photo_controller.dart';
import 'package:cove/v3/home/v3_home_photos_page.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/widgets/v3_photo_viewer.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase11_a11y_surfaces.dart' show kV3Phase11Clock;
import '../golden/golden_harness.dart';
import '../golden/v3_profile_golden_test.dart' show profileOverrides;
import '../helpers/fixed_home_photos.dart';

const String kOut = '../../build/compare/V3.11k/unframed';
const Size kSize = Size(393, 852);

class _Pic extends ImageProvider<_Pic> {
  final ui.Image image;
  const _Pic(this.image);
  @override
  Future<_Pic> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_Pic>(this);
  @override
  ImageStreamCompleter loadImage(_Pic key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
        SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
      );
}

/// A wide picture with a light and a dark half, so the photo is visible.
Future<_Pic> _picture(WidgetTester tester) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, 600, 400), Paint()..color = const Color(0xFFCFCFCC));
  canvas.drawRect(const Rect.fromLTWH(600, 0, 600, 400), Paint()..color = const Color(0xFF5F5F5F));
  final picture = recorder.endRecording();
  final image = await tester.runAsync(() => picture.toImage(1200, 400));
  picture.dispose();
  return _Pic(image!);
}

class _Fake extends V3HomePhotoNotifier {
  final V3HomePhotoState initial;
  _Fake(this.initial);
  @override
  V3HomePhotoState build() => initial;
  @override
  Future<HomePhotoFocus?> setFocus(String id, HomePhotoFocus focus) async =>
      HomePhotoFocus.centre;
}

Future<void> _pump(WidgetTester tester, Widget page, List<Override> overrides) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = kSize
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MediaQuery(
        data: const MediaQueryData(size: kSize, disableAnimations: true),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          home: V3ToastHost(autoDismiss: false, child: page),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _shot(String name) => expectLater(
  find.byType(MaterialApp),
  matchesGoldenFile('$kOut/$name.png'),
);

void main() {
  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues(<String, Object>{
      V3ShellFlagNotifier.prefKey: true,
    });
    V3ShellFlagNotifier.cachedInitialValue = true;
  });
  tearDown(V3ShellFlagNotifier.resetTestState);
  setUpAll(ensureA11yFontsLoaded);

  Future<void> openGalleryViewer(WidgetTester tester) async {
    final pic = await _picture(tester);
    final fake = _Fake(V3HomePhotoState(
      imageOverride: pic,
      memoryBytes: kTinyPng,
      photos: [
        for (var i = 0; i < 3; i++)
          V3HomePhoto(id: 'p$i', order: i, updatedAt: DateTime.utc(2026, 12, 1), bytes: kTinyPng),
      ],
    ));
    await _pump(tester, const V3HomePhotosPage(), [
      v3HomePhotoProvider.overrideWith(() => fake),
    ]);
    await tester.tap(find.byKey(V3HomePhotosPage.tileKey('p1')));
    await tester.pumpAndSettle();
  }

  testWidgets('v3_home_photo_viewer_adjust', (tester) async {
    await withClock(kV3Phase11Clock, () async {
      await openGalleryViewer(tester);
      expect(find.byKey(V3PhotoViewerPage.adjustKey), findsOneWidget);
      await _shot('v3_home_photo_viewer_adjust');
    });
  });

  testWidgets('v3_home_photo_position_saved_toast', (tester) async {
    await withClock(kV3Phase11Clock, () async {
      await openGalleryViewer(tester);
      await tester.tap(find.byKey(V3PhotoViewerPage.adjustKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3HomePhotoAdjustPage.rightKey));
      await tester.pump();
      await tester.ensureVisible(find.byKey(V3HomePhotoAdjustPage.saveKey));
      await tester.tap(find.byKey(V3HomePhotoAdjustPage.saveKey));
      await tester.pumpAndSettle();
      expect(find.text(V3HomePhotoAdjustCopy.saved), findsOneWidget);
      await _shot('v3_home_photo_position_saved_toast');
    });
  });

  Future<void> openDeleteSheet(WidgetTester tester, V3DeleteEverythingSheet sheet) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await _pump(
      tester,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => V3Sheet.show<void>(context: context, builder: (_) => sheet),
            child: const Text('open'),
          ),
        ),
      ),
      [...profileOverrides(), appDatabaseProvider.overrideWithValue(db)],
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('v3_delete_everything_open_link', (tester) async {
    await openDeleteSheet(
      tester,
      V3DeleteEverythingSheet(onDelete: (_) async {}, hasOpenLink: (_) async => true),
    );
    expect(find.text(V3DeleteEverythingSheet.openLinkLine), findsOneWidget);
    await _shot('v3_delete_everything_open_link');
  });

  testWidgets('v3_delete_everything_link_may_work', (tester) async {
    await openDeleteSheet(
      tester,
      V3DeleteEverythingSheet(
        onDelete: (_) async {},
        hasOpenLink: (_) async => true,
        cancelLink: (_) async => InviteLinkBeforeWipe.failed,
      ),
    );
    await tester.enterText(find.byKey(V3DeleteEverythingSheet.fieldKey), 'DELETE');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(V3DeleteEverythingSheet.deleteKey));
    await tester.pumpAndSettle();
    expect(find.text(V3DeleteEverythingSheet.linkMayWorkLine), findsOneWidget);
    await _shot('v3_delete_everything_link_may_work');
  });
}
