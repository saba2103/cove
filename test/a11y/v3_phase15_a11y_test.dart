// V3.15j item 4: Phase 15 accessibility beyond the guideline runs.
// - Screen-reader names and order: the pill on every page with the switch,
//   the menu rows, the Who pays tiles, the who cards and the Spends toggles.
// - Text at 200 percent on 320 x 568 on every Phase 15 surface: no overflow
//   or other exception.
// - Tap targets of at least 44 x 44 on the new controls.
// - Reduce Motion on the menu: it fades in place, no slide.
// - No colour-only meaning: every picked state is also said.
// The surfaces are the ones in `v3_phase15_a11y_surfaces.dart`, which also run
// the tap-target, label and contrast guidelines and the 1.3x / 2.0x guard.
import 'dart:ui' show CheckedState, Tristate;

import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/commitments/v3_who_pays_tiles.dart';
import 'package:cove/v3/savings/v3_who_put_in_picker.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/widgets/v3_dropdown_menu.dart';
import 'package:cove/v3/widgets/v3_who_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'a11y_harness.dart';
import 'v3_phase15_a11y_surfaces.dart';

final Map<String, A11ySurface> _surfaces = {
  for (final s in buildV3Phase15ScreenA11ySurfaces()) s.id: s,
};

A11ySurface _s(String id) => _surfaces[id]!;

/// Pumps [surface] at [size] with [scale] text and, optionally, Reduce
/// Motion. Runs the surface's afterPump only when [interact] is true.
Future<void> _pump(
  WidgetTester tester,
  A11ySurface surface, {
  Size size = const Size(393, 852),
  double scale = 1.0,
  bool reduceMotion = false,
  bool interact = true,
}) async {
  await ensureA11yFontsLoaded();
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await withClock(
    surface.clock ?? Clock.fixed(DateTime(2026, 10, 21)),
    () async {
      final child = surface.build();
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: surface.overrides(),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: surface.themeOverride,
            builder: (context, navChild) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: reduceMotion,
              ),
              child: navChild!,
            ),
            home: surface.wrap != null ? surface.wrap!(child) : child,
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (interact && surface.afterPump != null) {
        await surface.afterPump!(tester);
      }
    },
  );
}

/// Every labelled node from the root, in screen-reader order.
List<SemanticsNode> _spoken(WidgetTester tester) {
  final nodes = <SemanticsNode>[];
  void walk(SemanticsNode n) {
    if (n.label.isNotEmpty) nodes.add(n);
    for (final c in n.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      walk(c);
    }
  }

  var root = tester.getSemantics(find.byType(Scaffold).first);
  while (root.parent != null) {
    root = root.parent!;
  }
  walk(root);
  return nodes;
}

SemanticsData _data(WidgetTester tester, Finder f) =>
    tester.getSemantics(f).getSemanticsData();

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('screen reader', () {
    // Each page with the switch, in Ancy's view: the pill is a button named
    // "View, Ancy", read once, after the page title and its sub-line and
    // just before the +.
    const pages = <String, String>{
      'v3_15j_money_ancy': 'Money',
      'v3_15j_income_ancy': 'Income',
      'v3_15j_bills_ancy': 'Bills',
      'v3_15j_loans_ancy': 'Loans',
      'v3_15j_savings_ancy': 'Savings',
      'v3_15j_calendar_day_ancy': '',
      'v3_15j_routines_ancy': 'Routines',
      'v3_15j_habits_ancy': 'Habits',
      'v3_15j_todo_ancy': 'To-do',
      'v3_15j_mood_ancy': 'Mood',
      'v3_15j_accounts_ancy': 'Accounts',
    };
    for (final p in pages.entries) {
      testWidgets('${p.key}: "View, Ancy", after the title', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _s(p.key));
        final pill = _data(tester, find.byKey(V3ViewKeys.pill));
        expect(pill.label, 'View, Ancy');
        expect(pill.flagsCollection.isButton, isTrue);
        final labels = [for (final n in _spoken(tester)) n.label];
        expect(
          labels.where((l) => l == 'View, Ancy').length,
          1,
          reason: '$labels',
        );
        final at = labels.indexOf('View, Ancy');
        if (p.value.isNotEmpty) {
          // The title, its sub-line (if any), then the pill, then the +.
          final title = labels.indexOf(p.value);
          expect(title, isNonNegative, reason: '$labels');
          expect(at - title, inInclusiveRange(1, 2), reason: '$labels');
        }
        // Money has the month pill there; Calendar and Ancy's Mood have no +.
        if (!{
          'v3_15j_money_ancy',
          'v3_15j_calendar_day_ancy',
          'v3_15j_mood_ancy',
          'v3_15j_habits_ancy',
        }.contains(p.key)) {
          expect(labels[at + 1], startsWith('Add'), reason: '$labels');
        }
        handle.dispose();
      });
    }

    testWidgets('the menu: Together, Saba, Ancy, radio rows, one checked', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _s('v3_15j_money_menu_open'));
      final rows = [
        for (final v in V3View.values)
          _data(tester, find.byKey(V3ViewKeys.row(v))),
      ];
      expect([for (final r in rows) r.label], ['Together', 'Saba', 'Ancy']);
      for (final r in rows) {
        expect(r.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      }
      expect(rows.first.flagsCollection.isChecked, CheckedState.isTrue);
      expect(rows[1].flagsCollection.isChecked, CheckedState.isFalse);
      expect(rows[2].flagsCollection.isChecked, CheckedState.isFalse);
      final labels = [for (final n in _spoken(tester)) n.label];
      final order = [
        labels.indexOf('Together'),
        labels.indexOf('Saba'),
        labels.indexOf('Ancy'),
      ];
      expect(order, orderedEquals([...order]..sort()), reason: '$labels');
      expect(labels.contains('You'), isFalse);
      handle.dispose();
    });

    for (final id in ['v3_15j_add_bill_both', 'v3_15j_add_loan_both']) {
      testWidgets('$id: Who pays is a group of three radio tiles', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _s(id));
        expect(find.bySemanticsLabel('Who pays'), findsOneWidget);
        final tiles = [
          for (final w in CommitmentWhoPays.values)
            _data(tester, find.byKey(V3WhoPaysKeys.tile(w))),
        ];
        expect([for (final t in tiles) t.label], ['You', 'Ancy', 'Both']);
        for (final t in tiles) {
          expect(t.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
          expect(t.flagsCollection.isButton, isTrue);
        }
        expect(tiles[2].flagsCollection.isChecked, CheckedState.isTrue);
        expect(tiles[0].flagsCollection.isChecked, CheckedState.isFalse);
        final labels = [for (final n in _spoken(tester)) n.label];
        final you = labels.indexOf('You');
        expect(labels.indexOf('Ancy'), you + 1, reason: '$labels');
        expect(labels.indexOf('Both'), you + 2, reason: '$labels');
        handle.dispose();
      });
    }

    for (final (id, caps) in [
      ('v3_15j_loans_together', 'WHO PAYS THE EMIS, A MONTH'),
      ('v3_15j_savings_together', 'WHO PUT IT IN'),
    ]) {
      testWidgets('$id: a caps header, then one stop per card', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _s(id));
        final cards = find.byType(V3WhoCard);
        expect(cards, findsNWidgets(2));
        final you = _data(tester, cards.at(0));
        final ancy = _data(tester, cards.at(1));
        expect(you.label, startsWith('You, ₹'));
        expect(ancy.label, startsWith('Ancy, ₹'));
        for (final c in [you, ancy]) {
          expect(c.label, contains('percent'));
        }
        // One node each: nothing inside a card is read on its own.
        for (var i = 0; i < 2; i++) {
          var count = 0;
          tester.getSemantics(cards.at(i)).visitChildren((_) {
            count++;
            return true;
          });
          expect(count, 0);
        }
        final nodes = _spoken(tester);
        final head = nodes.indexWhere(
          (n) =>
              n.label.toUpperCase() == caps &&
              n.getSemanticsData().flagsCollection.isHeader,
        );
        final first = nodes.indexWhere((n) => n.label == you.label);
        expect(head, isNonNegative, reason: caps);
        expect(first, head + 1);
        expect(nodes[first + 1].label, ancy.label);
        handle.dispose();
      });
    }

    testWidgets('Spends: the Who spent cards are toggles that say so', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _s('v3_15j_spends_ancy_picked'));
      final ancy = _data(
        tester,
        find.byKey(V3SpendsPage.whoSpentPartnerCardKey),
      );
      final you = _data(tester, find.byKey(V3SpendsPage.whoSpentYouCardKey));
      expect(ancy.flagsCollection.isButton, isTrue);
      expect(ancy.flagsCollection.isToggled, Tristate.isTrue);
      expect(you.flagsCollection.isToggled, Tristate.isFalse);
      expect(ancy.label, startsWith('Ancy, ₹'));
      expect(ancy.label, endsWith(', showing'));
      expect(you.label, endsWith(', not showing'));
      final labels = [for (final n in _spoken(tester)) n.label];
      expect(
        labels.indexOf(you.label),
        lessThan(labels.indexOf(ancy.label)),
        reason: '$labels',
      );
      handle.dispose();
    });
  });

  group('200 percent text on 320 x 568', () {
    for (final s in _surfaces.values) {
      testWidgets('${s.id}: no overflow', (tester) async {
        await _pump(tester, s, size: const Size(320, 568), scale: 2.0);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('tap targets of at least 44 x 44', () {
    void atLeast44(WidgetTester tester, Finder f) {
      final size = tester.getSize(f);
      expect(size.width, greaterThanOrEqualTo(44), reason: '$f');
      expect(size.height, greaterThanOrEqualTo(44), reason: '$f');
    }

    testWidgets('the pill and the menu rows', (tester) async {
      await _pump(tester, _s('v3_15j_money_menu_open'));
      atLeast44(tester, find.byKey(V3ViewKeys.pill));
      for (final v in V3View.values) {
        atLeast44(tester, find.byKey(V3ViewKeys.row(v)));
      }
    });

    testWidgets('the Who pays tiles, also at 200 percent on 320', (
      tester,
    ) async {
      for (final (size, scale) in [
        (const Size(393, 852), 1.0),
        (const Size(320, 568), 2.0),
      ]) {
        await _pump(
          tester,
          _s('v3_15j_add_bill_both'),
          size: size,
          scale: scale,
        );
        for (final w in CommitmentWhoPays.values) {
          final tile = find.byKey(V3WhoPaysKeys.tile(w));
          await tester.ensureVisible(tile);
          await tester.pumpAndSettle();
          atLeast44(tester, tile);
        }
      }
    });

    testWidgets('the Spends cards', (tester) async {
      await _pump(tester, _s('v3_15j_spends_ancy_picked'));
      atLeast44(tester, find.byKey(V3SpendsPage.whoSpentYouCardKey));
      atLeast44(tester, find.byKey(V3SpendsPage.whoSpentPartnerCardKey));
    });

    testWidgets('Bring in: the whole 44 high area focuses "What you put in"', (
      tester,
    ) async {
      await _pump(tester, _s('v3_15j_bring_in_both_set'));
      final area = find.byKey(V3WhoPutInKeys.yoursTapArea);
      await tester.ensureVisible(area);
      await tester.pumpAndSettle();
      atLeast44(tester, area);
      final field = tester.getRect(find.byKey(V3WhoPutInKeys.yoursField));
      final box = tester.getRect(area);
      expect(field.height, lessThan(box.height));
      // A tap above the drawn line, still inside the area, focuses it.
      await tester.tapAt(Offset(box.center.dx, box.top + 2));
      await tester.pump();
      final editable = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(V3WhoPutInKeys.yoursField),
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.focusNode.hasFocus, isTrue);
    });
  });

  group('Reduce Motion', () {
    testWidgets('the menu fades in place on Money: no slide', (tester) async {
      await _pump(
        tester,
        _s('v3_15j_money_menu_open'),
        reduceMotion: true,
        interact: false,
      );
      await tester.tap(find.byKey(V3ViewKeys.pill));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final card = find.byType(V3DropdownCard);
      final early = tester.getRect(card);
      expect(
        find.ancestor(of: card, matching: find.byType(SlideTransition)),
        findsNothing,
      );
      expect(
        find.ancestor(of: card, matching: find.byType(FadeTransition)),
        findsWidgets,
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(card), early, reason: 'it did not move');
    });
  });

  group('no colour-only meaning', () {
    testWidgets('a picked view, tile and card is said, not only drawn', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _s('v3_15j_money_menu_open'));
      expect(
        _data(
          tester,
          find.byKey(V3ViewKeys.row(V3View.together)),
        ).flagsCollection.isChecked,
        CheckedState.isTrue,
      );
      await _pump(tester, _s('v3_15j_add_bill_both'));
      expect(
        _data(
          tester,
          find.byKey(V3WhoPaysKeys.tile(CommitmentWhoPays.both)),
        ).flagsCollection.isChecked,
        CheckedState.isTrue,
      );
      // The half-each line says what the strip shows.
      expect(find.byKey(V3WhoPaysKeys.line), findsOneWidget);
      await _pump(tester, _s('v3_15j_spends_ancy_picked'));
      expect(find.byKey(V3SpendsPage.whoSpentNoteKey), findsOneWidget);
      handle.dispose();
    });
  });
}
