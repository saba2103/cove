// V3.21d: two pages scrolled, the top row pinned with the hairline under it
// (PROPOSED 1, NO-FRAME), at 393 and 320.
import 'package:clock/clock.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';
import 'v3_profile_golden_test.dart'
    show kProfileNow, profileActivityFixture, profileOverrides;

Future<void> _scrolled(
  WidgetTester tester,
  String path,
  Size size,
  double scale,
) async {
  final host = find.byType(V3PinnedHeaderSliver);
  final position = Scrollable.of(tester.element(host)).position;
  position.jumpTo(320);
  await tester.pumpAndSettle();
  expect(tester.renderObject<RenderV3PinnedHeader>(host).showsHairline, isTrue);
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const widths = [Size(393, 852), Size(320, 700)];

  testWidgets('Bills scrolled: back, title, pill and + stay', (tester) async {
    final f = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_21d_bills_scrolled',
      const V3BillsPage(),
      widths: widths,
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
      onCapture: _scrolled,
    );
  });

  testWidgets('Activity scrolled: back and title stay', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_21d_activity_scrolled',
      const V3ActivityPage(),
      // The fixture's days fit 852; a shorter phone scrolls them.
      widths: const [Size(393, 600), Size(320, 568)],
      textScales: const [1.0],
      overrides: [
        ...profileOverrides(),
        v3ActivityItemsProvider.overrideWith(
          (ref) => Stream.value(profileActivityFixture()),
        ),
      ],
      clock: Clock.fixed(kProfileNow),
      onCapture: _scrolled,
    );
  });
}
