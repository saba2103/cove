import 'package:clock/clock.dart';
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/paper_sheet_harness.dart';
import 'golden_harness.dart';
import 'v3_documents_golden_test.dart' show documentsGoldenOverrides;

/// V3.14f goldens at 393 and 320: the tall Paper view (692:44282 Car
/// insurance) and Edit document (692:46366).
void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const widths = [Size(393, 852), Size(320, 568)];
  final today = V3MoreFixture.today();

  Future<void> sheet(WidgetTester tester, String name, {bool edit = false}) =>
      v3ScreenGoldenMatrix(
        tester,
        name,
        paperSheetPreview('paper_car_insurance', name: 'Car insurance'),
        widths: widths,
        textScales: const [1.0],
        overrides: documentsGoldenOverrides(today),
        clock: Clock.fixed(V3MoreFixture.now),
        onCapture: (t, path, _, _) async {
          if (edit) {
            await t.tap(find.byKey(V3PaperView.editKey));
            await t.pumpAndSettle();
          }
          await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
          await t.pumpWidget(const SizedBox());
        },
      );

  testWidgets('Paper view (Car insurance)', (tester) async {
    await sheet(tester, 'v3_14f_paper_view');
  });

  testWidgets('Edit document (Car insurance)', (tester) async {
    await sheet(tester, 'v3_14f_edit_paper', edit: true);
  });
}
