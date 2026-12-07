import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

/// Starts the settings notifier with [initial] instead of SharedPreferences.
class _Settings extends V3CategorySettingsNotifier {
  final V3CategorySettings initial;
  _Settings(this.initial);

  @override
  V3CategorySettings build() {
    setV3CustomCategorySwatches({
      for (final c in initial.custom) v3CategoryKey(c.name): c.swatch,
    });
    return initial;
  }
}

LocalExpense _spend(String id, String category, double amount, DateTime on) =>
    LocalExpense(
      id: id,
      homeId: V3SpendFixture.homeId,
      title: id,
      amount: amount,
      currency: 'INR',
      paidBy: V3SpendFixture.viewerUserId,
      splitRatio: 0.5,
      expenseDate: on,
      category: category,
      isTransfer: false,
      createdAt: on,
    );

/// [base] with [extra] spends added.
V3SpendFixture _with(V3SpendFixture base, List<LocalExpense> extra) =>
    V3SpendFixture(
      scenario: base.scenario,
      now: base.now,
      activeMonth: base.activeMonth,
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: base.partnerProfile,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: base.budgetRows,
      expenses: [...base.expenses, ...extra],
      subscriptions: base.subscriptions,
    );

List<Override> _overrides(
  V3SpendFixture f, {
  V3CategorySettings settings = const V3CategorySettings(),
  List<String> v2Custom = const [],
}) => [
  ...f.providerOverrides(customCategories: v2Custom),
  v3CategorySettingsProvider.overrideWith(() => _Settings(settings)),
];

/// Today plus 3 Shopping, 1 Books (custom, fuel colour) and 2 General.
V3SpendFixture _todayWithOthers() {
  final base = V3SpendFixtures.today();
  final d = DateTime(2026, 10, 10, 12);
  return _with(base, [
    for (var i = 0; i < 3; i++) _spend('shop$i', 'Shopping', 500, d),
    _spend('book0', 'Books', 450, d),
    for (var i = 0; i < 2; i++) _spend('gen$i', 'General', 200, d),
  ]);
}

const _booksFuel = V3CategorySettings(
  custom: [V3CustomCategory(name: 'Books', swatch: V3SpendCategory.fuel)],
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3CategorySettingsNotifier.resetTestState();
  });

  group('One source (V3.9g item 1)', () {
    test('no screen builds its own category list', () {
      // Only these files may build or order the list; every screen reads
      // v3CategoriesProvider or v3PickerCategoriesProvider.
      const allowed = {
        'lib/v3/spends/spend_maths.dart',
        'lib/v3/spends/spend_providers.dart',
        'lib/v3/spends/category_settings.dart',
        // V3.10g: remove and rename edit the v2 custom list (no list built).
        'lib/v3/spends/category_edits.dart',
        'lib/v3/spends/spend_fixtures.dart',
        'lib/v3/money/money_fixtures.dart',
        // The colour palette (not a category list).
        'lib/v3/more/profile/v3_categories_page.dart',
      };
      final builders = RegExp(
        r'V3SpendCategory\.(values|chipOrder)|buildV3SpendCategoryOptions|'
        r'computeOrderedUnmappedSpendCategories|findUnmappedSpendCategories|'
        r'kLegacyV2PredefinedSpendCategories|customCategoriesProvider',
      );
      final offenders = <String>[];
      for (final f in Directory('lib/v3').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final path = f.path.replaceAll(r'\', '/');
        if (allowed.contains(path)) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i].trimLeft();
          if (line.startsWith('//')) continue;
          if (builders.hasMatch(line)) offenders.add('$path:${i + 1}');
        }
      }
      expect(offenders, isEmpty);
    });

    test('Add, Edit, Filter and Budget setup read the one provider', () {
      String read(String p) => File(p).readAsStringSync();
      expect(
        read('lib/v3/add/v3_add_spend_step1_sheet.dart'),
        contains('v3PickerCategoriesProvider'),
      );
      expect(
        read('lib/v3/spends/v3_spends_filter_sheet.dart'),
        contains('v3PickerCategoriesProvider'),
      );
      expect(
        read('lib/v3/spends/v3_edit_spend_sheet.dart'),
        contains('v3CategoriesProvider'),
      );
      expect(
        read('lib/v3/spends/v3_budget_setup_sheet.dart'),
        contains('v3CategoriesProvider'),
      );
    });
  });

  group('Order (item 2)', () {
    test('the eight in frame order, then others by spend count', () {
      final c = ProviderContainer(overrides: _overrides(_todayWithOthers()));
      addTearDown(c.dispose);
      final labels = [for (final o in c.read(v3CategoriesProvider)) o.label];
      expect(labels.take(8), [
        'Groceries',
        'Home',
        'Eating out',
        'Pets',
        'Health',
        'Fuel',
        'Travel',
        'Gifts',
      ]);
      final others = labels.skip(8).toList();
      expect(others.indexOf('Shopping'), lessThan(others.indexOf('General')));
      expect(others.indexOf('General'), lessThan(others.indexOf('Books')));
      expect(c.read(v3UnmappedSpendCategoriesProvider), others);
    });

    test("Saba's order wins for the ones after the eight", () {
      final c = ProviderContainer(
        overrides: _overrides(
          _todayWithOthers(),
          settings: const V3CategorySettings(order: ['books', 'general']),
        ),
      );
      addTearDown(c.dispose);
      final others = c.read(v3UnmappedSpendCategoriesProvider);
      expect(others.take(3), ['Books', 'General', 'Shopping']);
    });

    test('colours: v3, v2, custom pick, else mid', () {
      final c = ProviderContainer(
        overrides: _overrides(_todayWithOthers(), settings: _booksFuel),
      );
      addTearDown(c.dispose);
      final byLabel = {
        for (final o in c.read(v3CategoriesProvider)) o.label: o,
      };
      expect(byLabel['Groceries']!.color, V3Colors.categoryGroceries);
      expect(byLabel['General']!.color, V3Colors.mid);
      expect(byLabel['Books']!.color, V3SpendCategory.fuel.color);
      expect(byLabel['Books']!.markColor, V3SpendCategory.fuel.markColor);
    });
  });

  group('Hidden (item 2)', () {
    test('hidden is left out of pickers but counts in totals and the bar', () {
      final f = _todayWithOthers();
      final shown = ProviderContainer(overrides: _overrides(f));
      addTearDown(shown.dispose);
      final hidden = ProviderContainer(
        overrides: _overrides(
          f,
          settings: const V3CategorySettings(hidden: {'shopping', 'groceries'}),
        ),
      );
      addTearDown(hidden.dispose);

      final picker = [
        for (final o in hidden.read(v3PickerCategoriesProvider)) o.label,
      ];
      expect(picker, isNot(contains('Shopping')));
      expect(picker, isNot(contains('Groceries')));
      final all = hidden.read(v3CategoriesProvider);
      expect(all.firstWhere((o) => o.label == 'Shopping').hidden, isTrue);

      // Totals and the stacked bar rows are the same as with nothing hidden.
      expect(
        hidden.read(v3MonthSpendTotalsProvider('2026-10')).spent,
        shown.read(v3MonthSpendTotalsProvider('2026-10')).spent,
      );
      final rows = hidden.read(v3CategorySpendRowsForMonthProvider('2026-10'));
      expect(rows.map((r) => r.label), containsAll(['Shopping', 'Groceries']));
      expect(rows, shown.read(v3CategorySpendRowsForMonthProvider('2026-10')));
    });

    test('a hidden category stays on a spend being edited', () {
      final all = buildV3SpendCategoryOptions(
        expenses: const [],
        predefinedV2Categories: const [],
        hidden: const {'pets'},
      );
      expect(
        visibleV3Categories(all).map((o) => o.label),
        isNot(contains('Pets')),
      );
      expect(
        visibleV3Categories(all, keep: ['Pets']).map((o) => o.label),
        contains('Pets'),
      );
    });
  });

  group('Custom category (item 3)', () {
    test('add rejects blank and taken names; hide and show', () async {
      final c = ProviderContainer(overrides: _overrides(_todayWithOthers()));
      addTearDown(c.dispose);
      final n = c.read(v3CategorySettingsProvider.notifier);
      final labels = [for (final o in c.read(v3CategoriesProvider)) o.label];
      expect(await n.addCustom('  ', null, existing: labels), isFalse);
      expect(await n.addCustom('groceries', null, existing: labels), isFalse);
      expect(await n.addCustom('Shopping', null, existing: labels), isFalse);
      expect(
        await n.addCustom('Plants', V3SpendCategory.pets, existing: labels),
        isTrue,
      );
      expect(
        c.read(v3CategoriesProvider).map((o) => o.label),
        contains('Plants'),
      );
      await n.setHidden('Plants', true);
      expect(
        c.read(v3PickerCategoriesProvider).map((o) => o.label),
        isNot(contains('Plants')),
      );
      await n.setHidden('Plants', false);
      expect(
        c.read(v3PickerCategoriesProvider).map((o) => o.label),
        contains('Plants'),
      );
    });

    test('settings survive a restart on this phone', () async {
      final c = ProviderContainer(
        overrides: _todayWithOthers().providerOverrides(),
      );
      addTearDown(c.dispose);
      await c
          .read(v3CategorySettingsProvider.notifier)
          .addCustom('Plants', V3SpendCategory.pets);
      V3CategorySettingsNotifier.resetTestState();
      final again = ProviderContainer(
        overrides: _todayWithOthers().providerOverrides(),
      );
      addTearDown(again.dispose);
      again.read(v3CategorySettingsProvider);
      await Future<void>.delayed(Duration.zero);
      expect(
        again.read(v3CategorySettingsProvider).custom.single.name,
        'Plants',
      );
    });

    testWidgets('a custom category shows as an Add chip and is chosen', (
      tester,
    ) async {
      final f = _todayWithOthers();
      V3SpendStep1Draft? draft;
      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(f, settings: _booksFuel),
            child: MaterialApp(
              theme: CoveTheme.lightTheme,
              home: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: V3AddSpendStep1Sheet(
                    initialRawAmount: '450',
                    initialCategory: null,
                    onNext: (d) => draft = d,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final chip = find.byKey(V3AddSpendStep1Sheet.categoryChipKey('Books'));
        await tester.dragUntilVisible(
          chip,
          find.byKey(V3AddSpendStep1Sheet.categoryScrollKey),
          const Offset(-200, 0),
        );
        await tester.tap(chip);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
        await tester.pumpAndSettle();
      });
      expect(draft?.category, 'Books');
    });

    test('a custom category in the stacked bar uses its colour', () {
      final c = ProviderContainer(
        overrides: _overrides(_todayWithOthers(), settings: _booksFuel),
      );
      addTearDown(c.dispose);
      c.read(v3CategorySettingsProvider);
      final rows = c.read(v3CategorySpendRowsForMonthProvider('2026-10'));
      final books = rows.firstWhere((r) => r.label == 'Books');
      expect(books.color, V3SpendCategory.fuel.color);
      expect(books.total, 450);
    });

    test('Export writes the custom category as stored', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final d = DateTime(2026, 11, 2);
      await db
          .into(db.localHomes)
          .insert(
            LocalHomesCompanion.insert(
              id: 'h',
              name: 'Our home',
              createdAt: d,
              createdBy: 'u',
            ),
          );
      await db
          .into(db.localExpenses)
          .insert(
            LocalExpensesCompanion.insert(
              id: 'b1',
              homeId: 'h',
              title: 'Novel',
              amount: 450,
              paidBy: 'u',
              expenseDate: d,
              createdAt: d,
              category: const Value('Books'),
            ),
          );
      final csv = await CoveExportBuilder(
        db: db,
        homeId: 'h',
        viewerId: 'u',
        now: DateTime(2026, 11, 5),
      ).csvFiles(ExportRange.everything);
      final spends = csv[ExportFiles.spends]!;
      expect(spends, contains('Novel,Books,450'));
    });
  });

  test('a v2 database with unmapped categories is unchanged', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final d = DateTime(2026, 10, 2);
    await db
        .into(db.localHomes)
        .insert(
          LocalHomesCompanion.insert(
            id: 'h',
            name: 'Our home',
            createdAt: d,
            createdBy: 'u',
          ),
        );
    const cats = ['Entertainment', 'Dining Out', 'Home & Utilities', 'Misc'];
    for (var i = 0; i < cats.length; i++) {
      await db
          .into(db.localExpenses)
          .insert(
            LocalExpensesCompanion.insert(
              id: 'e$i',
              homeId: 'h',
              title: 't$i',
              amount: 100,
              paidBy: 'u',
              expenseDate: d,
              createdAt: d,
              category: Value(cats[i]),
            ),
          );
    }
    final before = await db.select(db.localExpenses).get();
    final options = buildV3SpendCategoryOptions(
      expenses: before,
      predefinedV2Categories: const [],
      hidden: const {'misc'},
      order: const ['misc'],
    );
    expect(options.skip(8).map((o) => o.label), [
      'Misc',
      'Entertainment',
      'Dining Out',
      'Home & Utilities',
    ]);
    // Nothing is renamed, merged or remapped: v2 names keep their v2 colour.
    final dining = options.firstWhere((o) => o.label == 'Dining Out');
    expect(dining.canonical, isNull);
    final after = await db.select(db.localExpenses).get();
    expect(after, before);
  });

  group('Categories page (item 4)', () {
    Future<void> pump(
      WidgetTester tester,
      V3SpendFixture f, {
      Size size = const Size(393, 852),
      double scale = 1.0,
      V3CategorySettings settings = _booksFuel,
    }) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: _overrides(f, settings: settings),
          child: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: CoveTheme.lightTheme,
              home: const V3ToastHost(
                autoDismiss: false,
                child: V3CategoriesPage(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final f in V3SpendFixtures.allFiveStates()) {
      for (final (size, scale) in [
        (const Size(393, 852), 1.0),
        (const Size(320, 568), 2.0),
      ]) {
        testWidgets(
          '${f.scenario.name} at ${size.width.toInt()} wide, ${scale}x',
          (tester) async {
            await withClock(Clock.fixed(f.now), () async {
              await pump(tester, f, size: size, scale: scale);
            });
            expect(tester.takeException(), isNull);
            expect(find.byKey(V3CategoriesPage.pageKey), findsOneWidget);
            expect(
              find.byKey(V3CategoriesPage.rowKey('Groceries')),
              findsOneWidget,
            );
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
          },
        );
      }
    }

    testWidgets('hide with Undo, reorder, add through the sheet', (
      tester,
    ) async {
      final f = _todayWithOthers();
      await withClock(Clock.fixed(f.now), () async {
        await pump(tester, f, size: const Size(393, 2400));
        await tester.tap(find.byKey(V3CategoriesPage.rowKey('Pets')));
        await tester.pumpAndSettle();
        expect(find.text('Pets hidden'), findsOneWidget);
        expect(find.textContaining('· Hidden'), findsOneWidget);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(find.textContaining('· Hidden'), findsNothing);

        await tester.tap(find.byKey(V3CategoriesPage.upKey('General')));
        await tester.pumpAndSettle();
        final general = tester.getTopLeft(
          find.byKey(V3CategoriesPage.rowKey('General')),
        );
        final shopping = tester.getTopLeft(
          find.byKey(V3CategoriesPage.rowKey('Shopping')),
        );
        expect(general.dy, lessThan(shopping.dy));

        await tester.tap(find.byKey(V3CategoriesPage.addKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3NewCategorySheet.nameKey),
          'Plants',
        );
        await tester.tap(
          find.byKey(V3NewCategorySheet.swatchKey(V3SpendCategory.pets)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3NewCategorySheet.addKey));
        await tester.pumpAndSettle();
        expect(find.text('Plants added'), findsOneWidget);
        expect(find.byKey(V3CategoriesPage.rowKey('Plants')), findsOneWidget);
      });
    });

    testWidgets('New category asks "Discard this?" once a name is typed '
        '(V3.14a)', (tester) async {
      final f = _todayWithOthers();
      await withClock(Clock.fixed(f.now), () async {
        await pump(tester, f, size: const Size(393, 2400));
        // Untouched: the dim closes it silently.
        await tester.tap(find.byKey(V3CategoriesPage.addKey));
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
        expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
        expect(find.byKey(V3NewCategorySheet.sheetKey), findsNothing);

        await tester.tap(find.byKey(V3CategoriesPage.addKey));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(V3NewCategorySheet.nameKey), 'Pl');
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
        expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
        await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3NewCategorySheet.sheetKey), findsOneWidget);
        expect(find.text('Pl'), findsOneWidget);
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3NewCategorySheet.sheetKey), findsNothing);
        expect(find.byKey(V3CategoriesPage.rowKey('Pl')), findsNothing);
      });
    });
  });
}
