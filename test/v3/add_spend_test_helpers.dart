import 'package:cove/v3/add/v3_add.dart';
import 'package:flutter_test/flutter_test.dart';

/// Picks [label] on New spend step 1: its square when it is in the five,
/// else through More (change 20).
Future<void> pickSpendCategory(WidgetTester tester, String label) async {
  final tile = find.byKey(V3AddSpendStep1Sheet.categoryChipKey(label));
  if (tile.evaluate().isNotEmpty) {
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    return;
  }
  final more = find.byKey(V3AddSpendStep1Sheet.moreTileKey);
  await tester.ensureVisible(more);
  await tester.pumpAndSettle();
  await tester.tap(more);
  await tester.pumpAndSettle();
  final pick = find.byKey(V3SpendCategoryMoreSheet.tileKey(label));
  await tester.ensureVisible(pick);
  await tester.pumpAndSettle();
  await tester.tap(pick);
  await tester.pumpAndSettle();
}

/// Whether [label]'s square is the picked one.
bool isSpendCategoryPicked(WidgetTester tester, String label) => tester
    .widget<V3SpendCategoryTile>(
      find.byKey(V3AddSpendStep1Sheet.categoryChipKey(label)),
    )
    .selected;
