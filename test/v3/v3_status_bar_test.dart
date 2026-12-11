// V3.10a (finding 3): the area behind the status bar is the screen's own
// background. Every v3 screen surface (top-level pages, pushed pages, Day
// one pages, the celebrations, Joining) is scrolled under a 40 dp top inset
// and every pixel of the strip at the top must be the canvas grey; the five
// pages of the goldens are also checked at 24 dp and 0 dp, and the header
// must not move.
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/commitment_providers.dart'
    show V3AutoPaymentOpenGate;
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase2_a11y_surfaces.dart';
import '../a11y/v3_phase3_a11y_surfaces.dart';
import '../a11y/v3_phase4_a11y_surfaces.dart';
import '../a11y/v3_phase5_a11y_surfaces.dart';
import '../a11y/v3_phase6_a11y_surfaces.dart';
import '../a11y/v3_phase7_a11y_surfaces.dart';
import '../a11y/v3_phase8_a11y_surfaces.dart';
import 'one_bar_harness.dart';

List<A11ySurface> v3ScreenSurfaces() => [
      ...buildV3Phase2ScreenA11ySurfaces(),
      ...buildV3Phase3ScreenA11ySurfaces(),
      ...buildV3Phase4ScreenA11ySurfaces(),
      ...buildV3Phase5ScreenA11ySurfaces(),
      ...buildV3Phase6ScreenA11ySurfaces(),
      ...buildV3Phase7ScreenA11ySurfaces(),
      ...buildV3Phase8ScreenA11ySurfaces(),
    ];

/// V3.14c: these open as item sheets now; the dim covers the status bar
/// like every other sheet.
const Set<String> kItemSheetSurfaceIds = {
  // V3.19f: a past mood day is an item sheet's view now.
  'v3_mood_page_past_day',
  'v3_spend_category_detail_page',
  'v3_spend_detail_page',
  'v3_spend_detail_with_card',
  // V3.14d: loans are tall item sheets.
  'v3_loan_page_wedding_by_you',
  'v3_loan_page_iphone_card_emi',
  'v3_loan_page_car_auto_debit',
  'v3_loan_page_wedding_missed',
  'v3_loan_page_iphone_linked_card',
  'v3_loan_page_personal_linked_bank',
  // V3.14e: goals, holdings, cards and accounts are tall item sheets.
  'v3_goal_page_on_track',
  'v3_goal_page_on_track_bottom',
  'v3_goal_page_missed',
  'v3_goal_page_reached',
  'v3_goal_page_emergency_fund',
  'v3_saving_kind_page_mutual_funds',
  'v3_saving_kind_page_mutual_funds_bottom',
  'v3_saving_kind_page_ppf',
  'v3_card_page_statement_in',
  'v3_card_page_checked',
  'v3_card_page_nothing_yet',
  'v3_card_page_stopped',
  'v3_bank_account_page',
  'v3_bank_account_page_stopped',
  // V3.14f: habits are tall item sheets.
  'v3_habit_page_morning_walk',
  'v3_habit_page_morning_walk_bottom',
  'v3_habit_page_gym',
  // V3.14f: papers are tall item sheets.
  'v3_paper_car_insurance',
  'v3_paper_car_insurance_bottom',
  'v3_paper_expired',
  'v3_paper_partner',
};

/// The pages of the scrolled goldens.
const List<String> kGoldenSurfaceIds = [
  'v3_home_payday_card',
  'v3_money_page',
  'v3_spends_page',
  'v3_loans_page',
  'v3_profile_page',
];

/// Scrolls the page's main (vertical) list as far as one drag goes.
Future<void> scrollPage(WidgetTester tester) async {
  final lists = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  if (lists.evaluate().isEmpty) return;
  await tester.drag(lists.first, const Offset(0, -600), warnIfMissed: false);
  await tester.pumpAndSettle();
}

/// The colours drawn in the top [inset] logical pixels, sampled every 3 px.
Future<Set<Color>> topStripColors(WidgetTester tester, double inset) async {
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(kAppBoundaryKey));
  final data = await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return (bytes!, image.width);
  });
  final (bytes, width) = data!;
  final out = <Color>{};
  for (var y = 0; y < inset.floor(); y += 3) {
    for (var x = 0; x < width; x += 3) {
      final i = (y * width + x) * 4;
      out.add(Color.fromARGB(
        bytes.getUint8(i + 3),
        bytes.getUint8(i),
        bytes.getUint8(i + 1),
        bytes.getUint8(i + 2),
      ));
    }
  }
  return out;
}

Future<void> _pumpSurface(
  WidgetTester tester,
  A11ySurface s,
  double top,
) async {
  await ensureA11yFontsLoaded();
  await withClock(s.clock ?? Clock.fixed(DateTime(2026, 10, 15, 10, 30)),
      () async {
    final page = s.build();
    await pumpOneBarApp(
      tester,
      overrides: s.overrides(),
      insets: EdgeInsets.only(top: top, bottom: 16),
      home: s.wrap != null ? s.wrap!(page) : page,
    );
    await scrollPage(tester);
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  group('Scrolled under a 40 dp status bar, the strip is the canvas', () {
    for (final s in v3ScreenSurfaces()) {
      if (kItemSheetSurfaceIds.contains(s.id)) continue;
      testWidgets(s.id, (tester) async {
        await _pumpSurface(tester, s, 40);
        final strip = find.byKey(V3StatusBarBackdrop.stripKey);
        expect(strip, findsWidgets, reason: '${s.id} has no backdrop');
        expect(tester.getSize(strip.last).height, 40);
        final colours = await topStripColors(tester, 40);
        expect(colours, {V3Colors.bg},
            reason: '${s.id} shows other colours behind the status bar');
      });
    }
  });

  group('Display cutouts: 24, 40 and 0 dp', () {
    final byId = {for (final s in v3ScreenSurfaces()) s.id: s};
    for (final id in kGoldenSurfaceIds) {
      for (final top in [24.0, 40.0, 0.0]) {
        testWidgets('$id at $top dp', (tester) async {
          final s = byId[id]!;
          await _pumpSurface(tester, s, top);
          if (top > 0) {
            expect(await topStripColors(tester, top), {V3Colors.bg});
          }
          expect(
            tester.getSize(find.byKey(V3StatusBarBackdrop.stripKey).last).height,
            top,
          );
        });
      }
    }
  });

  testWidgets('the header does not move and hidden content cannot be tapped', (
    tester,
  ) async {
    var tapped = 0;
    await pumpOneBarApp(
      tester,
      insets: const EdgeInsets.only(top: 40),
      home: V3Scaffold(
        hasBottomNav: false,
        header: const Text('Header', key: ValueKey('h')),
        body: GestureDetector(
          onTap: () => tapped++,
          child: Container(color: V3Colors.paper, height: 3000),
        ),
      ),
    );
    // Header sits where V3Scaffold always put it: max(64, 40 + 16).
    expect(tester.getTopLeft(find.byKey(const ValueKey('h'))).dy, 64);
    await scrollPage(tester);
    // A tap on the strip does not reach the content under it.
    await tester.tapAt(const Offset(200, 20));
    await tester.pump();
    expect(tapped, 0);
    // The strip is above the scrolled content: only grey shows there.
    expect(await topStripColors(tester, 40), {V3Colors.bg});
  });
}
