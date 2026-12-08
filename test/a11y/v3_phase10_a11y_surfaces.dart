// Phase 10 (V3.10i) accessibility and text-scale surfaces: the screens and
// sheets Phase 10 added. The Money pages with Back, Left to pay, the Income
// sheets with Paid for, the Home photo and the paper page itself were already
// surfaces (phases 3 to 8) and now draw the Phase 10 changes.
//
// Each surface runs the Flutter accessibility guidelines (tap targets,
// labelled tap targets, text contrast) via `screens_a11y_test.dart` /
// `sheets_a11y_test.dart`, and the 1.3x / 2.0x overflow, clip and ellipsis
// guard via `test/golden/text_scale_52_golden_test.dart`.
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/sync/key_management/invite_link.dart';
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:cove/v3/joining/v3_invite_link_screens.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/more/profile/v3_category_edit_sheets.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart'
    show V3ItemSheetPreview, V3ToastHost;
import 'package:cove/v3/widgets/v3_photo_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:image/image.dart' as img;

import '../golden/v3_documents_golden_test.dart' show documentsGoldenOverrides;
import '../v3/joining_harness.dart';
import 'a11y_harness.dart';
import 'v3_phase7_a11y_surfaces.dart' show wrapV3Phase7Sheet;
import '../v3/paper_sheet_harness.dart';

final Clock kV3Phase10JoinClock = Clock.fixed(DateTime.utc(2026, 12, 5, 9));

/// A photo of a page, for the paper previews and the full-screen viewer.
final Uint8List kV3Phase10PagePhoto = () {
  final i = img.Image(width: 600, height: 800);
  img.fill(i, color: img.ColorRgb8(236, 234, 228));
  img.fillRect(i, x1: 40, y1: 40, x2: 560, y2: 760, color: img.ColorRgb8(255, 255, 255));
  return Uint8List.fromList(img.encodePng(i));
}();

class _Pdf extends PaperPdfRenderer {
  const _Pdf();
  @override
  Widget firstPage(Uint8List bytes, String id, Widget Function(Widget? page, int? pageCount) builder) =>
      builder(Image.memory(kV3Phase10PagePhoto, fit: BoxFit.cover), 3);
}

/// Categories: one custom category with spends ("Shopping" from the spend
/// fixture) and one without ("Books"), "pets" hidden.
class V3Phase10CategorySettings extends V3CategorySettingsNotifier {
  @override
  V3CategorySettings build() {
    const s = V3CategorySettings(
      custom: [V3CustomCategory(name: 'Books', swatch: V3SpendCategory.fuel)],
      hidden: {'pets'},
    );
    setV3CustomCategorySwatches({'books': V3SpendCategory.fuel});
    return s;
  }
}

List<Override> v3Phase10CategoryOverrides() => [
  ...V3SpendFixtures.today().providerOverrides(customCategories: const ['Shopping']),
  v3CategorySettingsProvider.overrideWith(V3Phase10CategorySettings.new),
];

Widget v3Phase10MoveSheet() => Consumer(
  builder: (context, ref, _) => V3MoveCategorySheet(
    label: 'Shopping',
    usage: const V3CategoryUsage(spends: 3, bills: 1, budgetMonths: 2),
    options: [
      for (final o in ref.watch(v3PickerCategoriesProvider))
        if (o.label != 'Shopping') o,
    ],
  ),
);

A11ySurface _surface({
  required String id,
  required String title,
  required String category,
  required Widget Function() build,
  required List<Override> Function() overrides,
  required Clock clock,
  Widget Function(Widget)? wrap,
}) => A11ySurface(
  id: id,
  title: title,
  category: category,
  build: build,
  overrides: overrides,
  wrap: wrap,
  clock: clock,
  modes: const <Brightness>[Brightness.light],
  themeOverride: buildV3GoldenTheme(),
);

/// The Phase 10 screens.
List<A11ySurface> buildV3Phase10ScreenA11ySurfaces() {
  A11ySurface screen(
    String id,
    String title,
    Widget Function() build,
    List<Override> Function() overrides,
    Clock clock,
  ) => _surface(
    id: id,
    title: title,
    category: 'Screens',
    build: build,
    overrides: overrides,
    clock: clock,
    wrap: wrapInAppShellConstraint,
  );

  List<Override> join(JoinScript s) => joiningOverrides(s);
  final docsClock = Clock.fixed(V3MoreFixture.now);
  final spendsClock = Clock.fixed(V3SpendFixtures.today().now);

  return <A11ySurface>[
    screen(
      'v3h_invite_link',
      'V3InviteScreen with the link (486:35379)',
      () => V3InviteScreen(payload: kJoinPayload),
      () => join(JoinScript()..linkMade = true),
      kV3Phase10JoinClock,
    ),
    screen(
      'v3h_link_valid',
      "V3JoinScreen, link valid (Ancy's phone · 486:35448)",
      () => const V3JoinScreen(inviteToken: kLinkToken),
      () => join(JoinScript()),
      kV3Phase10JoinClock,
    ),
    for (final state in const [
      InviteLinkState.used,
      InviteLinkState.expired,
      InviteLinkState.cancelled,
      InviteLinkState.unknown,
    ])
      screen(
        'v3h_link_${state.name}',
        'V3JoinScreen, link ${state.name} (no frame)',
        () => const V3JoinScreen(inviteToken: kLinkToken),
        () => join(JoinScript()..linkPreviewError = InviteLinkException(state)),
        kV3Phase10JoinClock,
      ),
    screen(
      'v3h_link_no_connection',
      'V3JoinScreen, link with no connection (no frame)',
      () => const V3JoinScreen(inviteToken: kLinkToken),
      () => join(
        JoinScript()..linkPreviewError = const SocketException('Failed host lookup'),
      ),
      kV3Phase10JoinClock,
    ),
    screen(
      'v3h_link_already_home',
      'V3InviteAlreadyHomeScreen (no frame)',
      () => const V3InviteAlreadyHomeScreen(),
      () => join(JoinScript()),
      kV3Phase10JoinClock,
    ),
    screen(
      'v3h_link_signed_out',
      'V3InviteSignedOutScreen (no frame)',
      () => const V3InviteSignedOutScreen(),
      () => join(JoinScript()),
      kV3Phase10JoinClock,
    ),
    screen(
      'v3h_link_landing',
      'V3InviteLandingPage on the web (no frame)',
      () => V3InviteLandingPage(token: kLinkToken, onUseHere: () {}),
      () => join(JoinScript()),
      kV3Phase10JoinClock,
    ),
    screen(
      'v3_categories_page',
      'V3CategoriesPage with rename and remove (no frame)',
      () => const V3CategoriesPage(),
      v3Phase10CategoryOverrides,
      spendsClock,
    ),
    screen(
      'v3_paper_photo_pages',
      "V3PaperView sheet, a photo paper's pages (no frame)",
      () => paperSheetPreview('paper_car_insurance', name: 'Car insurance'),
      () => documentsGoldenOverrides(V3MoreFixture.today(), filesMime: 'image/png'),
      docsClock,
    ),
    screen(
      'v3_paper_pdf_preview',
      'V3PaperView sheet, the PDF card with its first page (no frame)',
      () => paperSheetPreview('paper_car_insurance', name: 'Car insurance'),
      () => documentsGoldenOverrides(V3MoreFixture.today(), pdfRenderer: const _Pdf()),
      docsClock,
    ),
    screen(
      'v3_photo_viewer',
      'V3PhotoViewerPage, three pages (no frame)',
      () => V3PhotoViewerPage(
        title: 'Car insurance',
        pages: [for (var i = 0; i < 3; i++) () async => kV3Phase10PagePhoto],
      ),
      () => const <Override>[],
      docsClock,
    ),
  ];
}

/// The Phase 10 sheets.
List<A11ySurface> buildV3Phase10SheetA11ySurfaces() {
  A11ySurface sheet(
    String id,
    String title,
    Widget Function() build,
    List<Override> Function() overrides,
    Clock clock,
  ) => _surface(
    id: id,
    title: title,
    category: 'Sheets',
    build: build,
    overrides: overrides,
    clock: clock,
    wrap: wrapV3Phase7Sheet,
  );

  final savings = V3SavingsFixtures.today();
  final savingsClock = Clock.fixed(savings.now);
  final spendsClock = Clock.fixed(V3SpendFixtures.today().now);

  return <A11ySurface>[
    sheet(
      'v3_saving_detail_sip',
      'V3SavingDetailSheet, SIP (no frame), as its item sheet',
      () => V3ToastHost(
        child: V3ItemSheetPreview(
          background: const ColoredBox(color: V3Colors.bg),
          page: V3SavingItem.pageById(
            V3SavingsFixture.goaSipId,
            name: 'Goa trip',
          ),
        ),
      ),
      () => V3SavingsFixtures.today().providerOverrides(),
      savingsClock,
    ),
    sheet(
      'v3_saving_detail_one_time',
      'V3SavingDetailSheet, one-time (no frame), as its item sheet',
      () => V3ToastHost(
        child: V3ItemSheetPreview(
          background: const ColoredBox(color: V3Colors.bg),
          page: V3SavingItem.pageById(
            'ot_gift_2026_04_10',
            name: 'Amma & Appa’s gift',
          ),
        ),
      ),
      () => V3SavingsFixtures.today().providerOverrides(),
      savingsClock,
    ),
    sheet(
      'v3_category_rename_sheet',
      'V3RenameCategorySheet (no frame)',
      () => const V3RenameCategorySheet(
        label: 'Books',
        existing: ['Groceries', 'Books', 'Shopping'],
      ),
      v3Phase10CategoryOverrides,
      spendsClock,
    ),
    sheet(
      'v3_category_move_sheet',
      'V3MoveCategorySheet, Where should these go (no frame)',
      v3Phase10MoveSheet,
      v3Phase10CategoryOverrides,
      spendsClock,
    ),
  ];
}
