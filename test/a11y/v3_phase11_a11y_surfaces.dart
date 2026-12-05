// Phase 11 (V3.11g) accessibility and text-scale surfaces: the screens and
// sheets Phase 11 added. Edit salary (with Starts and Delete this salary),
// the Income page, Home and the paper page were already surfaces and now draw
// the Phase 11 changes.
//
// Each surface runs the Flutter accessibility guidelines (tap targets,
// labelled tap targets, text contrast) via `screens_a11y_test.dart` /
// `sheets_a11y_test.dart`, and the 1.3x / 2.0x overflow, clip and ellipsis
// guard via `test/golden/text_scale_52_golden_test.dart`.
import 'package:clock/clock.dart';
import 'package:cove/v3/home/v3_home_photos_page.dart';
import 'package:cove/v3/home/widgets/photo_widget.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_photo_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../helpers/fixed_home_photos.dart';
import 'a11y_harness.dart';
import 'v3_phase7_a11y_surfaces.dart' show wrapV3Phase7Sheet;

final Clock kV3Phase11Clock = Clock.fixed(DateTime(2026, 12, 5, 19));

final ImageProvider _photo = MemoryImage(kTinyPng);

A11ySurface _surface({
  required String id,
  required String title,
  required String category,
  required Widget Function() build,
  required List<Override> Function() overrides,
  Widget Function(Widget)? wrap,
}) => A11ySurface(
  id: id,
  title: title,
  category: category,
  build: build,
  overrides: overrides,
  wrap: wrap,
  clock: kV3Phase11Clock,
  modes: const <Brightness>[Brightness.light],
  themeOverride: buildV3GoldenTheme(),
);

/// A Home tile in the page's own width, as on Home (half width, 164 high).
Widget v3Phase11Tile(Widget child) => Scaffold(
  backgroundColor: V3Colors.bg,
  body: SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(V3Space.pageMargin),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 164, child: child),
      ),
    ),
  ),
);

/// The Phase 11 screens.
List<A11ySurface> buildV3Phase11ScreenA11ySurfaces() {
  A11ySurface screen(String id, String title, Widget Function() build, List<Override> Function() overrides) =>
      _surface(
        id: id,
        title: title,
        category: 'Screens',
        build: build,
        overrides: overrides,
        wrap: wrapInAppShellConstraint,
      );

  return <A11ySurface>[
    for (final (name, n, arriving, damaged) in const [
      ('empty', 0, 0, <String>[]),
      ('six', 6, 0, <String>[]),
      ('limit', 12, 0, <String>[]),
      ('arriving_failed', 3, 1, <String>['bad']),
    ])
      screen(
        'v3_home_photos_gallery_$name',
        'V3HomePhotosPage, $name (no frame)',
        () => const V3HomePhotosPage(),
        () => [
          fixedHomePhotosOverride(fixedHomePhotos(n, image: _photo, arriving: arriving, damagedIds: damaged)),
        ],
      ),
    screen(
      'v3_home_photo_carousel',
      'V3PhotoWidget, carousel of 3 photos with dots (486:11462 tile)',
      () => v3Phase11Tile(V3PhotoWidget(state: fixedHomePhotos(3, image: _photo), onOpenGallery: () {})),
      () => const <Override>[],
    ),
    screen(
      'v3_photo_loader',
      'V3PhotoLoading on a Home tile (no frame)',
      () => v3Phase11Tile(const SizedBox(height: 164, child: V3PhotoLoading())),
      () => const <Override>[],
    ),
    screen(
      'v3_photo_failed',
      'V3PhotoFailed on a Home tile (no frame)',
      () => v3Phase11Tile(const SizedBox(height: 164, child: V3PhotoFailed())),
      () => const <Override>[],
    ),
  ];
}

/// The Phase 11 sheets.
List<A11ySurface> buildV3Phase11SheetA11ySurfaces() {
  A11ySurface sheet(String id, String title, Widget Function() build) => _surface(
    id: id,
    title: title,
    category: 'Sheets',
    build: build,
    overrides: () => const <Override>[],
    wrap: wrapV3Phase7Sheet,
  );

  return <A11ySurface>[
    sheet(
      'v3_income_delete_confirm',
      'V3IncomeConfirmSheet, Delete this salary? (no frame)',
      () => V3IncomeConfirmSheet(
        key: V3IncomeConfirmSheet.deleteSheetKey,
        title: 'Delete this salary?',
        body: 'Salary and all its past records go from Money, reports and both '
            'phones. The months it counted in will change. You can undo right after.',
        confirmLabel: 'Delete',
        keepLabel: 'Cancel',
        onConfirm: () {},
        onKeep: () {},
      ),
    ),
    sheet(
      'v3_income_start_confirm',
      'V3IncomeConfirmSheet, Change the start date? (no frame)',
      () => V3IncomeConfirmSheet(
        key: V3IncomeConfirmSheet.startSheetKey,
        title: 'Change the start date?',
        body: 'September and October have marks that will be removed with the month. '
            'You can undo right after.',
        confirmLabel: 'Change it',
        keepLabel: 'Keep it',
        onConfirm: () {},
        onKeep: () {},
      ),
    ),
  ];
}
