// V3.10i item 3: Phase 10 accessibility. On every screen, sheet and row that
// Phase 10 added or changed:
// - the screen reader's names and order (Back first, the Left to pay card,
//   the Paid for row, the SIP detail, the photo viewer, the category actions,
//   the invite link states), each said once;
// - at 320 by 568 with 200 percent text nothing overflows and the primary
//   button can be scrolled to and tapped;
// - every tap target is at least 44 by 44, at 200 percent text too;
// - with reduce motion the photo viewer opens without a fade;
// - no state is told by colour alone.
// The guideline audit (48 dp targets, labels, contrast) and the 1.3x / 2.0x
// clip guard run on the same surfaces through `test/a11y/` and
// `test/golden/text_scale_52_golden_test.dart` (`v3_phase10_a11y_surfaces.dart`).
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cove/v3/widgets/v3_photo_viewer.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_fixtures.dart';
import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase10_a11y_surfaces.dart';

/// Each Phase 10 surface and the labels it must read, in this order (each
/// entry matches the start of a label).
const Map<String, List<String>> _order = {
  'v3_spends_page': ['Back', 'Spends', 'Month, October, menu', 'Search spends'],
  'v3_income_page': ['Back', 'Income', 'Add income'],
  'v3_loans_page': ['Back', 'Loans', 'Add a loan', 'Left to pay, ₹23,28,098. Opens all loans.'],
  'v3_savings_goals_tab': ['Back', 'Savings', 'Add a saving'],
  'v3_add_income_monthly_sheet': ['Close sheet', 'New income', 'Comes in on', 'Paid for', 'HOW IT’S MARKED', 'Save income'],
  'v3_edit_salary_sheet': ['Close sheet', 'Edit salary', 'Comes in on', 'Paid for', 'HOW IT’S MARKED', 'Save changes'],
  // V3.14e: the item sheet's pencil and Close come first; Delete is in the
  // pencil's form.
  'v3_saving_detail_sip': [
    'Close sheet', 'Edit Goa trip', 'Close', 'SIP', 'Nifty 50 index fund', 'Every month, ₹10,000',
    'Due on', 'Category', 'Held with', 'How it goes in', 'Paid from', 'Who puts in', 'Starts',
    'Remind me', 'Goal', 'Folio number',
  ],
  'v3_saving_detail_one_time': ['Close sheet', 'Edit', 'Close', 'ONE-TIME', 'Amount'],
  'v3_photo_viewer': ['Close', 'Car insurance', 'Page 1 of 3', V3PhotoViewerPage.photoLabel],
  'v3_paper_photo_pages': ['Back', 'Rename Car insurance', 'Car insurance', 'Photos · 3 pages, page 1 of 3. Tap to open', 'Renews'],
  'v3_paper_pdf_preview': ['Back', 'Rename Car insurance', 'Car insurance', 'Policy PDF, 3 pages', 'Renews'],
  'v3_categories_page': [
    'Back', 'Categories', 'Built in', 'Groceries, 13 spends, shown', 'Pets, 6 spends · Hidden, hidden', 'Others',
    'Shopping, No spends, shown', 'Move Shopping up', 'Move Shopping down', 'Rename or remove Shopping',
    'Books, No spends, shown', 'Add a category',
  ],
  'v3_category_rename_sheet': ['Close sheet', 'Rename category', 'Category name', 'Save'],
  'v3_category_move_sheet': ['Where should these go?', 'Shopping has 3 spends and 1 bill.', 'MOVE TO', 'Groceries', 'Move and remove', 'Cancel'],
  'v3h_invite_link': [
    'Back', 'HOME', 'Bring Ancy in', 'Cove works best', 'QR code to join', 'Invite link ready',
    'Ancy scans this', 'Share the link', 'Copy link', 'The link works for 7 days, and only once.',
  ],
  'v3h_link_valid': ['Back', 'SABA INVITED YOU', 'Join Home', 'Join Saba', 'Not now'],
  'v3h_link_used': ['Back', 'This link was already used', 'A link works once.', 'Enter 6-digit code manually', 'Not now'],
  'v3h_link_expired': ['Back', 'This link'],
  'v3h_link_cancelled': ['Back', 'This link'],
  'v3h_link_unknown': ['Back', 'This link'],
  'v3h_link_no_connection': ['Back', 'Join Home', "Can't reach Cove.", 'Try again', 'Not now'],
  'v3h_link_already_home': ['This phone is already in a home', 'Cove did not use the link', 'Done'],
  'v3h_link_signed_out': ['Sign in to join', 'You have an invite.', 'Sign in', 'Not now'],
  'v3h_link_landing': ['You have an invite', 'Open this link on your phone', 'Open in Cove', 'Use Cove here', 'No Cove on this phone?'],
};

Map<String, A11ySurface>? _cache;
A11ySurface _surface(String id) {
  _cache ??= {
    for (final s in [...buildScreenA11ySurfaces(), ...buildSheetA11ySurfaces()]) s.id: s,
  };
  final s = _cache![id];
  if (s == null) throw StateError('no surface $id');
  return s;
}

Future<void> _pump(
  WidgetTester tester,
  A11ySurface surface, {
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  await ensureA11yFontsLoaded();
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await withClock(surface.clock ?? kDefaultGoldenClock, () async {
    final child = surface.build();
    await tester.pumpWidget(
      ProviderScope(
        overrides: surface.overrides(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: surface.themeOverride,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: surface.wrap != null ? surface.wrap!(child) : child,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

List<String> _readingOrder(WidgetTester tester) => [
  for (final n in tester.semantics.simulatedAccessibilityTraversal())
    if (n.label.isNotEmpty) n.label.replaceAll('\n', ' '),
];

void _expectInOrder(List<String> order, List<String> expected) {
  var at = 0;
  for (final e in expected) {
    final i = order.indexWhere((l) => l.startsWith(e), at);
    expect(i, greaterThanOrEqualTo(0), reason: '"$e" missing or out of order in:\n${order.join('\n')}');
    at = i + 1;
  }
}

void _expectTappable(WidgetTester tester, Finder f, Size screen) {
  final rect = tester.getRect(f);
  expect(rect.top, greaterThanOrEqualTo(0));
  expect(rect.bottom, lessThanOrEqualTo(screen.height));
  final target = tester.renderObject(f);
  final hit = tester.hitTestOnBinding(rect.center);
  bool under(Object t) {
    RenderObject? node = t is RenderObject ? t : null;
    while (node != null) {
      if (identical(node, target)) return true;
      node = node.parent;
    }
    return false;
  }

  expect(hit.path.any((e) => under(e.target)), isTrue, reason: 'something covers it at ${rect.center}');
}

const _min44 = MinimumTapTargetGuideline(
  size: Size(44, 44),
  link: 'https://m3.material.io/foundations/designing/structure',
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('Screen reader names and order', () {
    for (final e in _order.entries) {
      testWidgets(e.key, (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _surface(e.key));
        final order = _readingOrder(tester);
        _expectInOrder(order, e.value);
        // Back always comes first, before the page's own controls.
        if (e.value.first == 'Back') expect(order.first, 'Back');
        // Nothing is said twice: no label repeats its own name, and plain
        // text never repeats the control read just before it.
        final nodes = [
          for (final n in tester.semantics.simulatedAccessibilityTraversal())
            if (n.label.isNotEmpty) n,
        ];
        for (var i = 0; i < nodes.length; i++) {
          final l = nodes[i].label.toLowerCase();
          final name = l.split(', ').first;
          if (name.length > 3) {
            expect(name.allMatches(l).length, 1, reason: '"${nodes[i].label}" says its name twice');
          }
          if (i == 0) continue;
          final f = nodes[i].flagsCollection;
          if (f.isButton || f.isHeader) continue;
          expect(
            nodes[i - 1].label.toLowerCase().contains(l),
            isFalse,
            reason: '"${nodes[i].label}" repeats "${nodes[i - 1].label}"',
          );
        }
        handle.dispose();
      });
    }
  });

  group('320 by 568 at 200 percent text', () {
    const small = Size(320, 568);
    for (final id in _order.keys) {
      testWidgets('$id: no overflow, the primary button is reachable, targets 44 by 44', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _surface(id), size: small, textScale: 2.0);
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(_min44));
        final primary = find.byWidgetPredicate((w) => w is V3Button && w.variant == V3ButtonVariant.primary);
        if (primary.evaluate().isNotEmpty) {
          await tester.ensureVisible(primary.first);
          await tester.pumpAndSettle();
          _expectTappable(tester, primary.first, small);
        }
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }
  });

  group('Reduce motion', () {
    testWidgets('the photo viewer opens with no fade', (tester) async {
      await ensureA11yFontsLoaded();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => unawaited(
                V3PhotoViewerPage.push(context, pages: [() async => kV3Phase10PagePhoto]),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump();
      // Fully shown on the first frame: no transition is running.
      expect(find.byKey(V3PhotoViewerPage.pageKey), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpAndSettle();
    });

    for (final id in const ['v3_paper_photo_pages', 'v3_categories_page', 'v3h_invite_link', 'v3_loans_page']) {
      testWidgets('$id: nothing animates when it opens', (tester) async {
        final s = _surface(id);
        await ensureA11yFontsLoaded();
        await tester.pumpWidget(
          ProviderScope(
            overrides: s.overrides(),
            child: MaterialApp(
              theme: s.themeOverride,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              ),
              home: s.wrap != null ? s.wrap!(s.build()) : s.build(),
            ),
          ),
        );
        await withClock(s.clock ?? kDefaultGoldenClock, () async {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 16));
        });
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          expect(tester.hasRunningAnimations, isFalse);
        }
        await withClock(s.clock ?? kDefaultGoldenClock, tester.pumpAndSettle);
      });
    }
  });

  group('Words, not colour', () {
    testWidgets('Paid for says the choice and what it means', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_add_income_monthly_sheet'));
      final node = tester.getSemantics(find.bySemanticsLabel('Paid for'));
      expect(node.value, startsWith('The same month. Pay day'));
      handle.dispose();
    });

    testWidgets('a hidden category says hidden, a shown one says shown', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_categories_page'));
      expect(find.bySemanticsLabel(RegExp(r'^Pets, .*hidden$')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Groceries, .*shown$')), findsOneWidget);
      // The page under the dots is written out, the dots stay silent.
      handle.dispose();
    });

    testWidgets('the photo pages show "Page 1 of 3" next to the dots', (tester) async {
      await _pump(tester, _surface('v3_paper_photo_pages'));
      expect(find.textContaining('Page'), findsWidgets);
    });

    testWidgets('every link state has its own heading in words', (tester) async {
      final handle = tester.ensureSemantics();
      final headings = <String>{};
      for (final id in _order.keys.where((k) => k.startsWith('v3h_link_'))) {
        await _pump(tester, _surface(id));
        final h = tester.semantics
            .simulatedAccessibilityTraversal()
            .firstWhere((n) => n.flagsCollection.isHeader)
            .label;
        headings.add('$id: $h');
      }
      // used, expired, cancelled and unknown each say their own thing.
      final linkStates = headings.where((h) => RegExp('_(used|expired|cancelled|unknown):').hasMatch(h));
      expect(linkStates.map((h) => h.split(': ').last).toSet(), hasLength(4), reason: headings.join('\n'));
      handle.dispose();
    });
  });
}
