// V3.10g (findings 12 and 14): the Categories page's Rename and Remove, the
// Rename sheet and the "Where should these go?" sheet. The records side runs
// on real databases in v3_category_edit_test.dart; here a fake editor records
// what the page asks for.
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/more/profile/v3_category_edit_sheets.dart';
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
    setV3CustomCategorySwatches({'books': V3SpendCategory.fuel});
    return const V3CategorySettings(
      custom: [V3CustomCategory(name: 'Books', swatch: V3SpendCategory.fuel)],
      hidden: {'general'},
    );
  }
}

class _FakeEditor extends V3CategoryEditor {
  _FakeEditor(super.ref);
  final List<String> calls = [];
  int undos = 0;

  static const Map<String, V3CategoryUsage> usages = {
    'Shopping': V3CategoryUsage(spends: 3, bills: 1, budgetMonths: 2),
    'Books': V3CategoryUsage(),
    'General': V3CategoryUsage(spends: 1),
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
  Future<V3CategoryUndo?> rename(String label, String to) async {
    calls.add('rename $label -> $to');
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
  expenseDate: DateTime(2026, 10, 10, 12),
  category: category,
  isTransfer: false,
  createdAt: DateTime(2026, 10, 10, 12),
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
    expenses: [
      ...base.expenses,
      for (var i = 0; i < 3; i++) _spend('shop$i', 'Shopping'),
      _spend('gen0', 'General'),
    ],
    subscriptions: base.subscriptions,
  );
}

void main() {
  late _FakeEditor editor;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3CategorySettingsNotifier.resetTestState();
  });

  final overrides = [
    ..._fixture().providerOverrides(),
    v3CategorySettingsProvider.overrideWith(_Settings.new),
    v3CategoryEditorProvider.overrideWith((ref) => editor = _FakeEditor(ref)),
  ];

  Future<void> pump(
    WidgetTester tester, {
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
            home: const V3ToastHost(
              autoDismiss: false,
              child: V3CategoriesPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The editor is built lazily; read it once so `editor` is set.
    ProviderScope.containerOf(
      tester.element(find.byType(V3CategoriesPage)),
    ).read(v3CategoryEditorProvider);
  }

  Future<void> openActions(WidgetTester tester, String label) async {
    final edit = find.byKey(V3CategoriesPage.editKey(label));
    await tester.ensureVisible(edit);
    await tester.tap(edit);
    await tester.pumpAndSettle();
  }

  testWidgets('the eight show no actions; the others (hidden too) do', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await withClock(Clock.fixed(_fixture().now), () => pump(tester));
    for (final c in V3SpendCategory.chipOrder) {
      expect(find.byKey(V3CategoriesPage.editKey(c.label)), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('Rename ${c.label}|Remove ${c.label}')),
        findsNothing,
      );
    }
    for (final l in ['Shopping', 'Books', 'General']) {
      expect(find.byKey(V3CategoriesPage.editKey(l)), findsOneWidget);
      expect(find.bySemanticsLabel('Rename or remove $l'), findsOneWidget);
    }
    // Named screen-reader actions on the row.
    final node = tester.getSemantics(
      find.byKey(V3CategoriesPage.rowKey('Books')),
    );
    final actions = [
      for (final id in node.getSemanticsData().customSemanticsActionIds ?? [])
        CustomSemanticsAction.getAction(id)!.label,
    ];
    expect(actions, ['Rename Books', 'Remove Books']);
    final eight = tester.getSemantics(
      find.byKey(V3CategoriesPage.rowKey('Groceries')),
    );
    expect(eight.getSemanticsData().customSemanticsActionIds ?? [], isEmpty);
    handle.dispose();
  });

  testWidgets('rename: empty refused, a clash refused (case and spaces), '
      'then saved with a toast and Undo', (tester) async {
    await withClock(Clock.fixed(_fixture().now), () async {
      await pump(tester);
      await openActions(tester, 'Books');
      expect(find.byKey(V3CategoryActionsSheet.sheetKey), findsOneWidget);
      await tester.tap(find.byKey(V3CategoryActionsSheet.renameKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RenameCategorySheet.sheetKey), findsOneWidget);
      expect(find.text('Books'), findsWidgets);

      final field = find.byKey(V3RenameCategorySheet.nameKey);
      await tester.enterText(field, '   ');
      await tester.pumpAndSettle();
      final save = tester.widget<V3Button>(
        find.byKey(V3RenameCategorySheet.saveKey),
      );
      expect(save.onPressed, isNull);

      await tester.enterText(field, ' eating  OUT ');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3RenameCategorySheet.saveKey));
      await tester.pumpAndSettle();
      expect(find.text('That category already exists'), findsOneWidget);

      await tester.enterText(field, 'shop ping');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3RenameCategorySheet.saveKey));
      await tester.pumpAndSettle();
      expect(find.text('That category already exists'), findsOneWidget);
      expect(editor.calls, isEmpty);

      await tester.enterText(field, '  Novels ');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3RenameCategorySheet.saveKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RenameCategorySheet.sheetKey), findsNothing);
      expect(editor.calls, ['rename Books -> Novels']);
      expect(find.text('Renamed to Novels'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(editor.undos, 1);
    });
  });

  testWidgets('rename asks "Discard this?" once touched (V3.14a)', (
    tester,
  ) async {
    await withClock(Clock.fixed(_fixture().now), () async {
      await pump(tester);
      // Untouched: the dim closes it silently.
      await openActions(tester, 'Books');
      await tester.tap(find.byKey(V3CategoryActionsSheet.renameKey));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(find.byKey(V3RenameCategorySheet.sheetKey), findsNothing);

      // A tap in the field, then the dim: asks.
      await openActions(tester, 'Books');
      await tester.tap(find.byKey(V3CategoryActionsSheet.renameKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3RenameCategorySheet.nameKey));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RenameCategorySheet.sheetKey), findsOneWidget);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RenameCategorySheet.sheetKey), findsNothing);
      expect(editor.calls, isEmpty);
    });
  });

  testWidgets('remove with no records: at once, toast with Undo', (
    tester,
  ) async {
    await withClock(Clock.fixed(_fixture().now), () async {
      await pump(tester);
      await openActions(tester, 'Books');
      await tester.tap(find.byKey(V3CategoryActionsSheet.removeKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3MoveCategorySheet.sheetKey), findsNothing);
      expect(editor.calls, ['remove Books -> null']);
      expect(find.text('Books removed'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(editor.undos, 1);
    });
  });

  testWidgets('remove with records: Where should these go?, Cancel keeps '
      'it, a choice moves and removes with one Undo', (tester) async {
    await withClock(Clock.fixed(_fixture().now), () async {
      await pump(tester);
      await openActions(tester, 'Shopping');
      await tester.tap(find.byKey(V3CategoryActionsSheet.removeKey));
      await tester.pumpAndSettle();
      expect(find.text('Where should these go?'), findsOneWidget);
      // V3.14a: a centred pop-up, not a bottom sheet.
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.byType(V3Sheet), findsNothing);
      expect(find.text('Shopping has 3 spends and 1 bill.'), findsOneWidget);
      expect(find.text('Its budget goes with it.'), findsOneWidget);
      // Never the one being removed; the other categories are offered.
      expect(find.byKey(V3MoveCategorySheet.chipKey('Shopping')), findsNothing);
      expect(find.byKey(V3MoveCategorySheet.chipKey('Gifts')), findsOneWidget);
      expect(find.byKey(V3MoveCategorySheet.chipKey('Books')), findsOneWidget);
      final move = find.byKey(V3MoveCategorySheet.moveKey);
      expect(tester.widget<V3Button>(move).onPressed, isNull);

      await tester.tap(find.byKey(V3MoveCategorySheet.cancelKey));
      await tester.pumpAndSettle();
      expect(editor.calls, isEmpty);
      expect(find.text('Shopping removed'), findsNothing);

      await openActions(tester, 'Shopping');
      await tester.tap(find.byKey(V3CategoryActionsSheet.removeKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3MoveCategorySheet.chipKey('Gifts')));
      await tester.pumpAndSettle();
      await tester.tap(move);
      await tester.pumpAndSettle();
      expect(editor.calls, ['remove Shopping -> Gifts']);
      expect(find.text('Shopping removed'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(editor.undos, 1);
    });
  });

  testWidgets('the screen reader actions run Rename and Remove', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await withClock(Clock.fixed(_fixture().now), () async {
      await pump(tester);
      final row = find.byKey(V3CategoriesPage.rowKey('General'));
      final node = tester.getSemantics(row);
      final ids = node.getSemanticsData().customSemanticsActionIds!;
      final remove = ids.firstWhere(
        (id) => CustomSemanticsAction.getAction(id)!.label == 'Remove General',
      );
      node.owner!.performAction(node.id, SemanticsAction.customAction, remove);
      await tester.pumpAndSettle();
      expect(find.byKey(V3MoveCategorySheet.sheetKey), findsOneWidget);
      expect(find.text('General has 1 spend.'), findsOneWidget);
      await tester.tap(find.byKey(V3MoveCategorySheet.cancelKey));
      await tester.pumpAndSettle();
    });
    handle.dispose();
  });

  for (final (size, scale) in [
    (const Size(393, 852), 1.0),
    (const Size(320, 568), 2.0),
  ]) {
    testWidgets('sheets at ${size.width.toInt()} wide, ${scale}x: nothing '
        'clipped, buttons reachable, 44 by 44', (tester) async {
      await withClock(Clock.fixed(_fixture().now), () async {
        await pump(tester, size: size, scale: scale);
        await openActions(tester, 'Shopping');
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await tester.tap(find.byKey(V3CategoryActionsSheet.removeKey));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.byKey(V3MoveCategorySheet.moveKey));
        await tester.pumpAndSettle();
        expect(
          find.byKey(V3MoveCategorySheet.moveKey).hitTestable(),
          findsOneWidget,
        );
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await tester.tap(find.byKey(V3MoveCategorySheet.cancelKey));
        await tester.pumpAndSettle();
        await openActions(tester, 'Books');
        await tester.tap(find.byKey(V3CategoryActionsSheet.renameKey));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.byKey(V3RenameCategorySheet.saveKey));
        expect(
          find.byKey(V3RenameCategorySheet.saveKey).hitTestable(),
          findsOneWidget,
        );
      });
    });
  }
}
