import 'dart:io';

import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

/// V3.14c: the item sheet, view first then edit, for spends and categories
/// (the Mood day is covered in v3_mood_test.dart).
Future<void> _pumpSpends(
  WidgetTester tester, {
  Size size = const Size(393, 2400),
  double textScale = 1.0,
  Widget home = const V3SpendsPage(),
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final fixture = V3SpendFixtures.today();
  await tester.pumpWidget(
    ProviderScope(
      overrides: fixture.providerOverrides(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _inSheet(Finder f) =>
    find.descendant(of: find.byKey(V3ItemSheet.sheetKey), matching: f);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _openEatingOut(WidgetTester tester) =>
    _tap(tester, find.byKey(V3SpendsCategoriesTab.rowKey('Eating out')));

Future<void> _openToitFromEatingOut(WidgetTester tester) async {
  await _openEatingOut(tester);
  await _tap(tester, find.byKey(V3SpendCategorySheet.spendRowKey('s35')));
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('V3.14c — the item sheet', () {
    testWidgets('a category opens as a tall sheet over Spends, Spends drawn behind',
        (tester) async {
      await _pumpSpends(tester);
      await _openEatingOut(tester);

      expect(find.byKey(V3SpendCategorySheet.pageKey), findsOneWidget);
      expect(find.byKey(V3SpendsPage.pageKey), findsOneWidget);
      // Tall: 54 from the top, whatever its content.
      final sheet = tester.getRect(find.byKey(V3ItemSheet.sheetKey));
      expect(sheet.top, closeTo(V3Size.sheetTopClearance, 0.5));
      // A dialog named after the thing; close labelled "Close".
      expect(
        find.bySemanticsLabel('Eating out'),
        findsWidgets,
      );
      expect(tester.getSemantics(find.byKey(V3ItemSheet.closeKey)).label, 'Close');
      // V3.14g: the pencil opens Edit category.
      expect(
        tester.getSemantics(find.byKey(V3ItemSheet.editKey)).label,
        'Edit Eating out',
      );
    });

    testWidgets('a spend inside a category swaps in place with ‹ Eating out; back goes back one',
        (tester) async {
      await _pumpSpends(tester);
      await _openToitFromEatingOut(tester);

      expect(find.byKey(V3SpendSheet.pageKey), findsOneWidget);
      expect(find.byKey(V3SpendCategorySheet.pageKey), findsNothing);
      // One sheet, no second route.
      expect(find.byType(V3Sheet), findsOneWidget);
      expect(_inSheet(find.text('Eating out')), findsWidgets);
      expect(find.byKey(V3ItemSheet.backKey), findsOneWidget);

      await _tap(tester, find.byKey(V3ItemSheet.backKey));
      expect(find.byKey(V3SpendCategorySheet.pageKey), findsOneWidget);
      expect(find.byKey(V3ItemSheet.backKey), findsNothing);

      // Android back: stacked view -> back one; first view -> closes.
      await _tap(tester, find.byKey(V3SpendCategorySheet.spendRowKey('s35')));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendCategorySheet.pageKey), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
      expect(find.byKey(V3SpendsPage.pageKey), findsOneWidget);
    });

    testWidgets('the spend view is short, read only, no chevron and no Delete',
        (tester) async {
      await _pumpSpends(tester, size: const Size(393, 852));
      await tester.pumpWidget(const SizedBox());
      await _pumpSpends(
        tester,
        size: const Size(393, 852),
        home: V3ItemSheetPreview(
          background: const SizedBox.expand(),
          page: V3SpendSheet.pageById('s35', name: 'Toit'),
        ),
      );
      final sheet = tester.getRect(find.byKey(V3ItemSheet.sheetKey));
      expect(sheet.top, greaterThan(V3Size.sheetTopClearance));
      expect(find.byKey(V3SpendSheet.deleteButtonKey), findsNothing);
      expect(
        _inSheet(
          find.byWidgetPredicate(
            (w) => w is V3Icon && w.icon == V3IconKey.chevronRight,
          ),
        ),
        findsNothing,
      );
      expect(find.text('Not added'), findsOneWidget);
      // Pencil and close: 40 circles in 44+ targets, 8 apart.
      final pencil = tester.getRect(find.byKey(V3SpendSheet.editButtonKey));
      final close = tester.getRect(find.byKey(V3ItemSheet.closeKey));
      expect(pencil.width, greaterThanOrEqualTo(44));
      expect(close.height, greaterThanOrEqualTo(44));
      expect(close.left - pencil.right, closeTo(0, 0.5)); // circles 8 apart
      expect(tester.getSemantics(find.byKey(V3SpendSheet.editButtonKey)).label,
          'Edit Toit');
    });

    testWidgets('pencil: the same sheet becomes Edit spend; Cancel untouched lands on the view',
        (tester) async {
      await _pumpSpends(tester);
      await _openToitFromEatingOut(tester);
      final sheetState = tester.state(find.byType(V3ItemSheet));

      await _tap(tester, find.byKey(V3SpendSheet.editButtonKey));
      expect(find.byKey(V3EditSpendSheet.sheetKey), findsOneWidget);
      expect(find.byKey(V3SpendSheet.pageKey), findsNothing);
      // The same widget, no second sheet or route.
      expect(tester.state(find.byType(V3ItemSheet)), same(sheetState));
      expect(find.byType(V3Sheet), findsOneWidget);
      // One bar: Cancel · Edit spend · Save; no big title, no bottom Save.
      expect(find.byKey(V3ItemSheet.cancelKey), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
        'Edit spend',
      );
      expect(find.byKey(V3EditSpendSheet.saveButtonKey), findsNothing);
      expect(find.byKey(V3AddSheetFrame.backButtonKey), findsNothing);
      // Full height in edit.
      expect(
        tester.getRect(find.byKey(V3ItemSheet.sheetKey)).top,
        closeTo(V3Size.sheetTopClearance, 0.5),
      );
      // Delete this spend at the end of the form.
      expect(find.byKey(V3SpendSheet.deleteButtonKey), findsOneWidget);

      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(find.byKey(V3SpendSheet.pageKey), findsOneWidget);
      // The ‹ back row survives the edit round trip.
      expect(find.byKey(V3ItemSheet.backKey), findsOneWidget);
      // Save landing on the view with "Saved changes" runs through the real
      // writer in v3_spend_detail_edit_delete_test.dart (the fixture here has
      // no database).
    });

    testWidgets('a changed form asks Discard this? on Cancel, the dim, and Android back',
        (tester) async {
      await _pumpSpends(tester);
      await _openToitFromEatingOut(tester);
      await _tap(tester, find.byKey(V3SpendSheet.editButtonKey));
      await _tap(tester, find.byKey(V3EditSpendSheet.paymentChipKey('cash')));

      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.keepButtonKey));
      expect(find.byKey(V3EditSpendSheet.sheetKey), findsOneWidget);

      // Android back from a form = Cancel.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.discardButtonKey));
      expect(find.byKey(V3SpendSheet.pageKey), findsOneWidget);

      // The dim on a changed form asks, then closes the whole sheet.
      await _tap(tester, find.byKey(V3SpendSheet.editButtonKey));
      await _tap(tester, find.byKey(V3EditSpendSheet.paymentChipKey('cash')));
      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.discardButtonKey));
      expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
    });

    testWidgets('a tap on the dim closes a view; the page keeps its scroll position',
        (tester) async {
      await _pumpSpends(tester, size: const Size(393, 852));
      final scrollable = find
          .descendant(
            of: find.byKey(V3SpendsPage.pageKey),
            matching: find.byType(Scrollable),
          )
          .first;
      final row = find.byKey(V3SpendsCategoriesTab.rowKey('Eating out'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      final before =
          tester.state<ScrollableState>(scrollable).position.pixels;
      expect(before, greaterThan(0));
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendCategorySheet.pageKey), findsOneWidget);
      expect(
        tester.state<ScrollableState>(scrollable).position.pixels,
        before,
      );
      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();
      expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
      expect(
        tester.state<ScrollableState>(scrollable).position.pixels,
        before,
      );
    });

    testWidgets('Day sheet: close in the top row, no pencil; a spend swaps in place',
        (tester) async {
      await _pumpSpends(tester, home: const V3SpendsPage(initialTab: V3SpendsTab.daily));
      await _tap(tester, find.byKey(V3SpendsDailyTab.dayCellKey(20)));
      expect(find.byKey(V3DaySpendSheet.sheetKey), findsOneWidget);
      expect(find.byKey(V3ItemSheet.closeKey), findsOneWidget);
      expect(find.byKey(V3ItemSheet.editKey), findsNothing);
      await _tap(tester, find.byKey(V3DaySpendSheet.spendRowKey('s35')));
      expect(find.byKey(V3SpendSheet.pageKey), findsOneWidget);
      expect(_inSheet(find.text('Tue 20 Oct')), findsWidgets);
      await _tap(tester, find.byKey(V3ItemSheet.backKey));
      expect(find.byKey(V3DaySpendSheet.sheetKey), findsOneWidget);
    });

    testWidgets('Search opens the spend over Search (PROPOSED 1)', (tester) async {
      await _pumpSpends(
        tester,
        home: const V3SpendsSearchPage(initialQuery: 'Toit', autoFocus: false),
      );
      await _tap(tester, find.byKey(V3SpendsSearchPage.spendRowKey('s35')));
      expect(find.byKey(V3SpendSheet.pageKey), findsOneWidget);
      expect(find.byType(V3SpendsSearchPage), findsOneWidget);
      await _tap(tester, find.byKey(V3ItemSheet.closeKey));
      expect(find.byKey(V3SpendSheet.pageKey), findsNothing);
      expect(find.byType(V3SpendsSearchPage), findsOneWidget);
    });

    testWidgets('200% text on 320 x 568: the spend view, the form and the category hold',
        (tester) async {
      await _pumpSpends(
        tester,
        size: const Size(320, 568),
        textScale: 2.0,
        home: V3ItemSheetPreview(
          background: const SizedBox.expand(),
          page: V3SpendSheet.pageById('s35', name: 'Toit'),
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3ItemSheet.saveKey), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await _pumpSpends(
        tester,
        size: const Size(320, 568),
        textScale: 2.0,
        home: V3ItemSheetPreview(
          background: const SizedBox.expand(),
          page: V3SpendCategorySheet.page(categoryLabel: 'Eating out'),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  test('guard: no route pushes the old Spend or Category page', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      // Any use (a push, a constructor, a key); doc mentions of the old
      // names are fine.
      if (RegExp(r'\bV3Spend(Category)?DetailPage\s*[.(<]').hasMatch(src)) {
        offenders.add(f.path);
      }
    }
    expect(offenders, isEmpty, reason: 'items open as sheets (V3.14c)');
    expect(File('lib/v3/spends/v3_spend_detail_page.dart').existsSync(), isFalse);
    expect(
      File('lib/v3/spends/v3_spend_category_detail_page.dart').existsSync(),
      isFalse,
    );
  });
}
