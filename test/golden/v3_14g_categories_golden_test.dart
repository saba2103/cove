import 'package:clock/clock.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

class _Editor extends V3CategoryEditor {
  _Editor(super.ref);
  @override
  Future<V3CategoryUsage> usage(String label) async =>
      const V3CategoryUsage(spends: 15);
}

/// V3.14g: Categories with Eating out swiped open (Figma `692:13295`), Edit
/// category (`692:13363`), Delete this category with spends (`692:13408`)
/// and the Spends Categories tab swiped, at 393 and 320, 1x and 2x.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3CategorySettingsNotifier.resetTestState();
    V3SwipeRow.closeAll();
  });

  final f = V3SpendFixtures.today();
  final overrides = [
    ...f.providerOverrides(),
    v3CategoryEditorProvider.overrideWith(_Editor.new),
  ];
  const widths = [Size(393, 852), Size(320, 568)];

  Future<void> open(WidgetTester tester, String name) async {
    final front = find.byKey(V3SwipeRow.frontKey(name));
    // Clear of the floating nav bar.
    await Scrollable.ensureVisible(tester.element(front), alignment: 0.3);
    await tester.pumpAndSettle();
    await tester.drag(front, const Offset(-150, 0));
    await tester.pumpAndSettle();
  }

  // Then a clean tree, so a sheet left open does not carry into the next
  // size.
  Future<void> shoot(WidgetTester tester, String path) async {
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
    V3SwipeRow.closeAll();
    await tester.pumpWidget(const SizedBox());
  }

  const page = V3ToastHost(autoDismiss: false, child: V3CategoriesPage());

  testWidgets('v3_14g_categories_swiped', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14g_categories_swiped',
      page,
      widths: widths,
      overrides: overrides,
      clock: Clock.fixed(f.now),
      onCapture: (tester, path, size, scale) async {
        await open(tester, 'Eating out');
        await shoot(tester, path);
      },
    );
  });

  testWidgets('v3_14g_edit_category', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14g_edit_category',
      page,
      widths: widths,
      overrides: overrides,
      clock: Clock.fixed(f.now),
      onCapture: (tester, path, size, scale) async {
        await open(tester, 'Eating out');
        await tester.tap(find.byKey(V3SwipeRow.editKey('Eating out')));
        await tester.pumpAndSettle();
        await shoot(tester, path);
      },
    );
  });

  testWidgets('v3_14g_delete_category', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14g_delete_category',
      page,
      widths: widths,
      overrides: overrides,
      clock: Clock.fixed(f.now),
      onCapture: (tester, path, size, scale) async {
        await open(tester, 'Eating out');
        await tester.tap(find.byKey(V3SwipeRow.deleteKey('Eating out')));
        await tester.pumpAndSettle();
        await shoot(tester, path);
      },
    );
  });

  testWidgets('v3_14g_spends_categories_swiped', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14g_spends_categories_swiped',
      Scaffold(
        backgroundColor: V3Colors.bg,
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            V3Space.pageMargin,
            V3Space.xl,
            V3Space.pageMargin,
            V3Space.pageMargin,
          ),
          child: V3SpendsCategoriesTab(onTapCategory: (_) {}),
        ),
      ),
      widths: widths,
      overrides: overrides,
      clock: Clock.fixed(f.now),
      onCapture: (tester, path, size, scale) async {
        await open(tester, 'Eating out');
        await shoot(tester, path);
      },
    );
  });
}
