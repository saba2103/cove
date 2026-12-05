// V3.11h item 5: 393-wide renders of the Phase 11 screens built without a
// design. Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run by hand:
//   flutter test --update-goldens test/compare/v3_phase11_unframed_render.dart
// Writes PNGs (light, 393 x 852, 1x, fixture data) to
// build/compare/V3.11h/unframed/. The Edit salary lines and the loader sheet
// come from the V3.11b, V3.11c and V3.11f renders (copied by hand).
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/v3_home_photos_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/widgets/v3_photo_viewer.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase11_a11y_surfaces.dart';
import '../golden/golden_harness.dart';
import '../golden/v3_profile_golden_test.dart' show profileOverrides;
import '../helpers/fixed_home_photos.dart';

const String kOut = '../../build/compare/V3.11h/unframed';
const Size kSize = Size(393, 852);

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

void _surface(A11ySurface s) {
  testWidgets(s.id, (tester) async {
    await withClock(s.clock ?? kDefaultGoldenClock, () async {
      final child = s.build();
      await _pump(tester, s.wrap != null ? s.wrap!(child) : child, s.overrides());
      await _shot(s.id);
    });
  });
}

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

  for (final s in buildV3Phase11ScreenA11ySurfaces()) {
    _surface(s);
  }
  for (final s in buildV3Phase11SheetA11ySurfaces()) {
    _surface(s);
  }

  testWidgets('v3_home_photos_viewer', (tester) async {
    await withClock(kV3Phase11Clock, () async {
      await _pump(tester, const V3HomePhotosPage(), [
        fixedHomePhotosOverride(fixedHomePhotos(6, image: MemoryImage(kTinyPng))),
      ]);
      await tester.tap(find.byKey(V3HomePhotosPage.tileKey('p1')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3PhotoViewerPage.counterKey), findsOneWidget);
      await _shot('v3_home_photos_viewer');
    });
  });

  Future<void> openProfileRow(WidgetTester tester, V3ProfileRow row) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await _pump(tester, const V3ProfilePage(), [
      ...profileOverrides(),
      appDatabaseProvider.overrideWithValue(db),
    ]);
    await tester.scrollUntilVisible(
      find.byKey(V3ProfilePage.rowKey(row)),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(V3ProfilePage.rowKey(row)));
    await tester.pumpAndSettle();
  }

  testWidgets('v3_profile_privacy_plural', (tester) async {
    await openProfileRow(tester, V3ProfileRow.privacy);
    expect(find.textContaining('photos of you two on Home'), findsOneWidget);
    await _shot('v3_profile_privacy_plural');
  });

  testWidgets('v3_profile_delete_everything_plural', (tester) async {
    await openProfileRow(tester, V3ProfileRow.deleteEverything);
    expect(find.textContaining('the Home photos'), findsWidgets);
    await _shot('v3_profile_delete_everything_plural');
  });
}
