// V3.10e, V3.14e: the SIP / saving detail as a short item sheet (no frame;
// flagged) at 320, 393 and
// 840 wide, 1x and 2x text.
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

const List<Size> _kWidths = <Size>[
  Size(320, 780),
  Size(393, 852),
  Size(840, 900),
];

/// V3.14e: the detail is a short item sheet (pencil and close on top).
Widget _host(String id, String name) {
  return V3ToastHost(
    child: Builder(
      builder: (context) => ConstrainedBox(
        constraints: CoveMaxWidth.constraintsFor(context),
        child: V3ItemSheetPreview(
          background: const ColoredBox(color: V3Colors.bg),
          page: V3SavingItem.pageById(id, name: name),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('SIP detail at 320/393/840 (1x + 2x)', (tester) async {
    final fixture = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_saving_detail_sip',
      _host(V3SavingsFixture.goaSipId, 'Goa trip'),
      widths: _kWidths,
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets('One-time saving detail at 320/393/840 (1x + 2x)', (tester) async {
    final fixture = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_saving_detail_one_time',
      _host('ot_gift_2026_04_10', 'Amma & Appa’s gift'),
      widths: _kWidths,
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
