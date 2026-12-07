// V3.11g item 2: Phase 11 accessibility. On every row, sheet and screen
// Phase 11 added (Starts and Delete this salary on Edit salary, both income
// confirms, the carousel, the gallery with Move earlier / Move
// later, the loader and the failed state):
// - the screen reader's names and order, each said once;
// - at 320 by 568 with 200 percent text nothing overflows, the primary
//   button can be reached, and every tap target is at least 44 by 44;
// - with Reduce Motion the loader is still and the carousel does not move;
// - when a page is not visible (tickers off) the loader and the carousel do
//   no work;
// - no state is told by colour alone.
// The guideline audit and the 1.3x / 2.0x clip guard run on the same surfaces
// through `test/a11y/` and `test/golden/text_scale_52_golden_test.dart`
// (`v3_phase11_a11y_surfaces.dart`).
import 'package:clock/clock.dart';
import 'package:cove/v3/home/v3_home_photos_page.dart';
import 'package:cove/v3/widgets/v3_photo_loading.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_fixtures.dart';
import '../a11y/a11y_harness.dart';

/// Each Phase 11 surface and the labels it must read, in this order (each
/// entry matches the start of a label).
const Map<String, List<String>> _order = {
  'v3_edit_salary_sheet': [
    'Close sheet', 'Edit salary', 'Comes in on', 'Paid for', 'Starts, Mon 1 Jun', 'New amount from',
    'Save changes', 'Stop this salary', 'Delete this salary',
  ],
  // Change 49: pop-ups, the question in caps, no grabber.
  'v3_income_delete_confirm': ['DELETE THIS SALARY?', 'Salary and all its past records', 'Delete', 'Cancel'],
  'v3_income_start_confirm': ['CHANGE THE START DATE?', 'September and October have marks', 'Change it', 'Keep it'],
  'v3_home_photo_carousel': ['Photo 1 of 3'],
  'v3_home_photos_gallery_empty': ['Back', 'Add photos', 'Photos of the two of you', 'Add a photo of you two.', 'Home'],
  'v3_home_photos_gallery_six': [
    'Back', 'Add photos', 'Photos of the two of you', '6 of 12 photos', 'Photo 1 of 6', 'Remove photo, Photo 1 of 6',
    'Photo 6 of 6', 'Remove photo, Photo 6 of 6', 'Home',
  ],
  'v3_home_photos_gallery_limit': ['Back', 'Add photos', 'Photos of the two of you', '12 of 12 photos', 'Home holds up to 12 photos.', 'Photo 1 of 12'],
  'v3_home_photos_gallery_arriving_failed': [
    'Back', 'Add photos', 'Photos of the two of you', 'Photo 1 of 3', "Can't open this file",
    "Remove photo, Can't open this file", 'A photo on its way from the other phone',
  ],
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

Future<void> _pumpPlain(WidgetTester tester, Widget child, {bool reduceMotion = false, bool tickers = true}) async {
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: c!,
      ),
      home: TickerMode(
        enabled: tickers,
        child: Center(child: SizedBox(width: 164, height: 164, child: child)),
      ),
    ),
  );
}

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
        if (e.value.first == 'Back') expect(order.first, 'Back');
        final nodes = [
          for (final n in tester.semantics.simulatedAccessibilityTraversal())
            if (n.label.isNotEmpty) n,
        ];
        for (var i = 0; i < nodes.length; i++) {
          final l = nodes[i].label.toLowerCase();
          final name = l.split(', ').first;
          if (name.length > 3 && !name.startsWith('remove photo')) {
            expect(name.allMatches(l).length, 1, reason: '"${nodes[i].label}" says its name twice');
          }
        }
        handle.dispose();
      });
    }

    testWidgets('the gallery tiles carry Move earlier, Move later, Adjust position (V3.11i) and Remove photo', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_home_photos_gallery_six'));
      List<String> actions(String label) {
        final data = tester.getSemantics(find.bySemanticsLabel(label)).getSemanticsData();
        return [
          for (final id in data.customSemanticsActionIds ?? const <int>[])
            CustomSemanticsAction.getAction(id)!.label!,
        ];
      }

      expect(actions('Photo 1 of 6').toSet(), {V3HomePhotosCopy.moveLater, V3HomePhotosCopy.adjust, V3HomePhotosCopy.remove});
      expect(actions('Photo 3 of 6').toSet(), {V3HomePhotosCopy.moveEarlier, V3HomePhotosCopy.moveLater, V3HomePhotosCopy.adjust, V3HomePhotosCopy.remove});
      expect(actions('Photo 6 of 6').toSet(), {V3HomePhotosCopy.moveEarlier, V3HomePhotosCopy.adjust, V3HomePhotosCopy.remove});
      handle.dispose();
    });

    testWidgets('the carousel has no dots; the slide says which photo in words', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_home_photo_carousel'));
      expect(_readingOrder(tester), ['Photo 1 of 3']);
      final data = tester.getSemantics(find.bySemanticsLabel('Photo 1 of 3')).getSemanticsData();
      expect(data.hasAction(SemanticsAction.increase), isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });

    testWidgets('the loader and the failed mark say nothing on their own', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_photo_loader'));
      expect(_readingOrder(tester), isEmpty);
      await _pump(tester, _surface('v3_photo_failed'));
      expect(_readingOrder(tester), isEmpty);
      handle.dispose();
    });
  });

  group('320 by 568 at 200 percent text', () {
    const small = Size(320, 568);
    for (final id in [..._order.keys, 'v3_photo_loader', 'v3_photo_failed']) {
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

  group('Reduce Motion and work in the background', () {
    testWidgets('the loader sweeps after its delay, is still with Reduce Motion', (tester) async {
      await _pumpPlain(tester, const V3PhotoLoading());
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.hasRunningAnimations, isTrue);
      await _pumpPlain(tester, const V3PhotoLoading(), reduceMotion: true);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('the loader does no work while its page is not visible (tickers off)', (tester) async {
      await _pumpPlain(tester, const V3PhotoLoading(), tickers: false);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('the carousel does not move with Reduce Motion', (tester) async {
      final s = _surface('v3_home_photo_carousel');
      await _pump(tester, s); // _pump turns Reduce Motion on
      await withClock(s.clock!, () async {
        await tester.pump(const Duration(seconds: 12));
      });
      final handle = tester.ensureSemantics();
      await tester.pump();
      expect(find.bySemanticsLabel('Photo 1 of 3'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      handle.dispose();
    });
  });

  group('Words, not colour', () {
    testWidgets('a photo that will not open says so in words in the gallery', (tester) async {
      await _pump(tester, _surface('v3_home_photos_gallery_arriving_failed'));
      expect(find.text(V3HomePhotosCopy.arriving), findsOneWidget);
      final handle = tester.ensureSemantics();
      await tester.pump();
      expect(find.bySemanticsLabel("Can't open this file"), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the limit is said in words, not only by a greyed button', (tester) async {
      await _pump(tester, _surface('v3_home_photos_gallery_limit'));
      expect(find.textContaining('Home holds up to 12 photos.'), findsOneWidget);
    });
  });
}
