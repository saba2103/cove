// V3.14g (changes 34 and 47): the categories swipe with two round icons,
// Edit category, Delete with where the spends move, on Profile › Categories
// and the Spends Categories tab. The records side runs on real databases in
// v3_category_edit_test.dart; here a fake editor records what is asked for.
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

class _Settings extends V3CategorySettingsNotifier {
  @override
  V3CategorySettings build() {
    setV3CustomCategorySwatches({'books': V3CategorySwatch.fuel});
    return const V3CategorySettings(
      custom: [V3CustomCategory(name: 'Books', swatch: V3CategorySwatch.fuel)],
    );
  }
}

class _FakeEditor extends V3CategoryEditor {
  _FakeEditor(super.ref);
  final List<String> calls = [];
  int undos = 0;

  static const Map<String, V3CategoryUsage> usages = {
    'Shopping': V3CategoryUsage(spends: 3, bills: 1),
    'Books': V3CategoryUsage(),
    'Groceries': V3CategoryUsage(spends: 17),
    'Eating out': V3CategoryUsage(spends: 15),
  };

  @override
  Future<V3CategoryUsage> usage(String label) async =>
      usages[label] ?? const V3CategoryUsage();

  @override
  Future<V3CategoryUndo> remove(String label, {String? moveTo}) async {
    calls.add('remove $label -> $moveTo');
    return V3CategoryUndo(() async => undos++);
  }

  @override
  Future<V3CategoryUndo> edit(
    String label, {
    required String name,
    required V3CategorySwatch swatch,
    required double? budget,
  }) async {
    calls.add('edit $label -> $name ${swatch.id} $budget');
    return V3CategoryUndo(() async => undos++);
  }
}

LocalExpense _spend(String id, String category) => LocalExpense(
  id: id,
  homeId: V3SpendFixture.homeId,
  title: id,
  amount: 300,
  currency: 'INR',
  paidBy: V3SpendFixture.viewerUserId,
  splitRatio: 0.5,
  expenseDate: DateTime(2026, 9, 10, 12),
  category: category,
  isTransfer: false,
  createdAt: DateTime(2026, 9, 10, 12),
);

V3SpendFixture _fixture() {
  final base = V3SpendFixtures.today();
  return V3SpendFixture(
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
    // Shopping: three spends, all in an earlier month.
    expenses: [
      ...base.expenses,
      for (var i = 0; i < 3; i++) _spend('shop$i', 'Shopping'),
    ],
    subscriptions: base.subscriptions,
  );
}

void main() {
  late _FakeEditor editor;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3CategorySettingsNotifier.resetTestState();
    V3SwipeRow.closeAll();
  });

  final overrides = [
    ..._fixture().providerOverrides(),
    v3CategorySettingsProvider.overrideWith(_Settings.new),
    v3CategoryEditorProvider.overrideWith((ref) => editor = _FakeEditor(ref)),
  ];

  Future<void> pump(
    WidgetTester tester, {
    Widget page = const V3CategoriesPage(),
    Size size = const Size(393, 2400),
    double scale = 1.0,
  }) async {
    await loadV3GoldenAssets(tester);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: MaterialApp(
            theme: CoveTheme.lightTheme,
            home: V3ToastHost(autoDismiss: false, child: page),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    ProviderScope.containerOf(
      tester.element(find.byType(V3ToastHost).first),
    ).read(v3CategoryEditorProvider);
  }

  Future<void> swipe(WidgetTester tester, String name) async {
    await tester.drag(
      find.byKey(V3SwipeRow.frontKey(name)),
      const Offset(-150, 0),
    );
    await tester.pumpAndSettle();
  }

  Finder edit(String n) => find.byKey(V3SwipeRow.editKey(n));
  Finder bin(String n) => find.byKey(V3SwipeRow.deleteKey(n));

  group('the swipe', () {
    testWidgets('opens, narrows by 104, shows the two labelled buttons', (
      tester,
    ) async {
      await pump(tester);
      final front = find.byKey(V3SwipeRow.frontKey('Eating out'));
      final before = tester.getSize(front).width;
      final row = tester.getSize(
        find.byKey(V3CategoriesPage.rowKey('Eating out')),
      );
      expect(edit('Eating out'), findsNothing);

      await swipe(tester, 'Eating out');
      expect(tester.getSize(front).width, before - V3SwipeRow.actionsWidth);
      // The row (and its hairline) stays full width.
      expect(
        tester.getSize(find.byKey(V3CategoriesPage.rowKey('Eating out'))).width,
        row.width,
      );
      expect(edit('Eating out'), findsOneWidget);
      expect(bin('Eating out'), findsOneWidget);
      expect(find.bySemanticsLabel('Edit Eating out'), findsWidgets);
      expect(find.bySemanticsLabel('Delete Eating out'), findsWidgets);
      // Round 40 circles, 12 apart, centred on the row.
      final e = tester.getRect(
        find
            .descendant(
              of: edit('Eating out'),
              matching: find.byType(Container),
            )
            .first,
      );
      final d = tester.getRect(
        find
            .descendant(of: bin('Eating out'), matching: find.byType(Container))
            .first,
      );
      expect(e.size, const Size(40, 40));
      expect(d.left - e.right, 12);
      final r = tester.getRect(
        find.byKey(V3CategoriesPage.rowKey('Eating out')),
      );
      expect(d.right, r.right);
      // The name stays where it was.
      expect(find.text('Eating out'), findsOneWidget);
    });

    testWidgets('a short drag springs back; a tap elsewhere closes it', (
      tester,
    ) async {
      await pump(tester);
      await tester.drag(
        find.byKey(V3SwipeRow.frontKey('Home')),
        const Offset(-40, 0),
      );
      await tester.pumpAndSettle();
      expect(edit('Home'), findsNothing);

      await swipe(tester, 'Home');
      expect(edit('Home'), findsOneWidget);
      await tester.tap(find.text('Categories').first);
      await tester.pumpAndSettle();
      expect(edit('Home'), findsNothing);

      // A tap on the open row only closes it (no sheet).
      await swipe(tester, 'Home');
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(edit('Home'), findsNothing);
      expect(find.byType(V3ItemSheet), findsNothing);
    });

    testWidgets('one row open at a time', (tester) async {
      await pump(tester);
      await swipe(tester, 'Groceries');
      expect(edit('Groceries'), findsOneWidget);
      await swipe(tester, 'Home');
      expect(edit('Home'), findsOneWidget);
      expect(edit('Groceries'), findsNothing);
    });

    testWidgets('a screen reader gets Edit and Delete as row actions', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      final node = tester.getSemantics(
        find.descendant(
          of: find.byKey(V3CategoriesPage.rowKey('Pets')),
          matching: find.byType(V3CategoryListRow),
        ),
      );
      final labels = [
        for (final id
            in node.getSemanticsData().customSemanticsActionIds ?? <int>[])
          CustomSemanticsAction.getAction(id)!.label,
      ];
      expect(labels, containsAll(['Edit Pets', 'Delete Pets']));
      handle.dispose();
    });

    testWidgets('the same swipe on the Spends Categories tab', (tester) async {
      await pump(
        tester,
        page: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: V3SpendsCategoriesTab(onTapCategory: (_) {}),
          ),
        ),
      );
      expect(find.byKey(V3SpendsCategoriesTab.swipeHintKey), findsOneWidget);
      await swipe(tester, 'Groceries');
      expect(edit('Groceries'), findsOneWidget);
      expect(bin('Groceries'), findsOneWidget);
      await tester.tap(edit('Groceries'));
      await tester.pumpAndSettle();
      expect(find.byKey(V3CategoryForm.formKey), findsOneWidget);
    });

    testWidgets('at 200% on 320 x 568 the name stays and both buttons '
        'are on screen', (tester) async {
      await pump(tester, size: const Size(320, 568), scale: 2.0);
      await tester.scrollUntilVisible(
        find.byKey(V3SwipeRow.frontKey('Eating out')),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      // V3.21d: the last reveal keeps the row clear of the pinned row.
      await tester.pump();
      await swipe(tester, 'Eating out');
      final name = tester.getRect(find.text('Eating out'));
      expect(name.left, greaterThanOrEqualTo(0));
      expect(name.right, lessThanOrEqualTo(320 - 20 - V3SwipeRow.actionsWidth));
      for (final b in [edit('Eating out'), bin('Eating out')]) {
        final r = tester.getRect(b);
        expect(r.right, lessThanOrEqualTo(320));
        expect(r.left, greaterThanOrEqualTo(0));
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('Edit category', () {
    testWidgets('a tap opens the category view from Profile; its pencil '
        'opens the form', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Groceries'));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendCategorySheet.pageKey), findsOneWidget);
      await tester.tap(find.byKey(V3ItemSheet.editKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3CategoryForm.formKey), findsOneWidget);
      expect(find.text('Edit category'), findsOneWidget);
    });

    testWidgets('the swipe pencil opens the form filled in; Save sends '
        'the name, colour and budget', (tester) async {
      await pump(tester);
      await swipe(tester, 'Eating out');
      await tester.tap(edit('Eating out'));
      await tester.pumpAndSettle();
      expect(find.byKey(V3CategoryForm.formKey), findsOneWidget);
      expect(find.text(V3CategoryCopy.editLine), findsOneWidget);
      final name = tester.widget<TextField>(find.byKey(V3CategoryForm.nameKey));
      expect(name.controller!.text, 'Eating out');
      final budget = tester.widget<TextField>(
        find.byKey(V3CategoryForm.budgetKey),
      );
      expect(budget.controller!.text, isNotEmpty);
      expect(find.text(V3CategoryCopy.delete), findsOneWidget);
      expect(
        find.byKey(V3CategoryForm.swatchKey(V3CategorySwatch.slate)),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(V3CategoryForm.nameKey), 'Dining');
      await tester.tap(
        find.byKey(V3CategoryForm.swatchKey(V3CategorySwatch.slate)),
      );
      await tester.enterText(find.byKey(V3CategoryForm.budgetKey), '4500');
      await tester.pump();
      await tester.tap(find.byKey(V3ItemSheet.saveKey));
      await tester.pumpAndSettle();
      expect(editor.calls, ['edit Eating out -> Dining slate 4500.0']);
      // Opened from the swipe: Save closes the sheet.
      expect(find.byType(V3ItemSheet), findsNothing);
      expect(find.text(V3CategoryCopy.saved), findsOneWidget);
    });

    testWidgets('a name another category has is refused', (tester) async {
      await pump(tester);
      await swipe(tester, 'Books');
      await tester.tap(edit('Books'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(V3CategoryForm.nameKey), 'groceries');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ItemSheet.saveKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3CategoryForm.takenKey), findsOneWidget);
      expect(editor.calls, isEmpty);
    });

    testWidgets('+ adds a category with the same form', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(V3CategoriesPage.addKey));
      await tester.pumpAndSettle();
      expect(find.text(V3CategoryCopy.newTitle), findsOneWidget);
      expect(find.text(V3CategoryCopy.delete), findsNothing);
      await tester.enterText(find.byKey(V3CategoryForm.nameKey), 'Plants');
      await tester.pump();
      await tester.tap(find.byKey(V3CategoryForm.addKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3CategoriesPage.rowKey('Plants')), findsOneWidget);
      expect(find.text('Plants added'), findsOneWidget);
    });
  });

  group('Delete', () {
    testWidgets('with spends: asks where they move, moves them, Undo puts '
        'both back', (tester) async {
      await pump(tester);
      await swipe(tester, 'Eating out');
      await tester.tap(bin('Eating out'));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DeleteCategoryPopup.popupKey), findsOneWidget);
      expect(find.text('DELETE THIS CATEGORY?'), findsOneWidget);
      final line = tester.widget<V3InlineMonoText>(
        find.byKey(V3DeleteCategoryPopup.lineKey),
      );
      expect(
        line.text,
        matches(
          RegExp(r'^\d+ spends in \w+ are in Eating out\. Move them to:$'),
        ),
      );
      // Every other category is a choice; the first is picked.
      expect(
        find.byKey(V3DeleteCategoryPopup.toKey('Eating out')),
        findsNothing,
      );
      await tester.tap(find.byKey(V3DeleteCategoryPopup.toKey('Home')));
      await tester.pump();
      await tester.tap(find.byKey(V3DeleteCategoryPopup.yesKey));
      await tester.pumpAndSettle();
      expect(editor.calls, ['remove Eating out -> Home']);
      expect(find.text('Eating out deleted. 15 moved to Home'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(editor.undos, 1);
    });

    testWidgets('spends only in other months: the older line, still a move', (
      tester,
    ) async {
      await pump(tester);
      await swipe(tester, 'Shopping');
      await tester.tap(bin('Shopping'));
      await tester.pumpAndSettle();
      expect(
        find.text('Shopping has 3 spends and 1 bill. Move them to:'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(V3DeleteCategoryPopup.yesKey));
      await tester.pumpAndSettle();
      expect(editor.calls.single, startsWith('remove Shopping -> '));
      expect(editor.calls.single, isNot(endsWith('null')));
    });

    testWidgets('with none: the plain confirm', (tester) async {
      await pump(tester);
      await swipe(tester, 'Books');
      await tester.tap(bin('Books'));
      await tester.pumpAndSettle();
      expect(find.textContaining('uses it.'), findsOneWidget);
      expect(find.byType(V3Chip), findsNothing);
      await tester.tap(find.byKey(V3DeleteCategoryPopup.yesKey));
      await tester.pumpAndSettle();
      expect(editor.calls, ['remove Books -> null']);
      expect(find.text('Books deleted'), findsOneWidget);
    });

    testWidgets('Keep it changes nothing', (tester) async {
      await pump(tester);
      await swipe(tester, 'Books');
      await tester.tap(bin('Books'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DeleteCategoryPopup.noKey));
      await tester.pumpAndSettle();
      expect(editor.calls, isEmpty);
    });

    testWidgets('the original eight can be deleted, from the swipe and from '
        'Edit', (tester) async {
      await pump(tester);
      for (final c in V3SpendCategory.chipOrder) {
        expect(find.byKey(V3SwipeRow.frontKey(c.label)), findsOneWidget);
      }
      await swipe(tester, 'Groceries');
      expect(bin('Groceries'), findsOneWidget);
      await tester.tap(edit('Groceries'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(V3CategoryForm.deleteKey));
      await tester.tap(find.byKey(V3CategoryForm.deleteKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DeleteCategoryPopup.yesKey));
      await tester.pumpAndSettle();
      expect(editor.calls.single, startsWith('remove Groceries -> '));
      expect(find.byType(V3ItemSheet), findsNothing);
    });
  });
}
