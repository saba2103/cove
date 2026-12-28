// V3.21ab: the done page with and without the one extra line (PROPOSED 4,
// NO-FRAME) at 393 and 320. Without the line it must match V3.20i's done
// page pixel for pixel.
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/v3/more/profile/v3_delete_ask_pages.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

const _sizes = [Size(393, 852), Size(320, 568)];

class _Opener extends StatefulWidget {
  final bool leftovers;
  const _Opener(this.leftovers);
  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => V3Popup.show<void>(
        context: context,
        builder: (_) => V3DeleteAskDonePage(
          partner: 'Ancy',
          serverLeftovers: widget.leftovers,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: V3Colors.bg, body: SizedBox.expand());
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  for (final leftovers in [false, true]) {
    final name = leftovers ? 'v3_21ab_done_leftovers' : 'v3_21ab_done';
    testWidgets(name, (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        name,
        _Opener(leftovers),
        widths: _sizes,
        textScales: const [1.0],
        clock: Clock.fixed(DateTime.utc(2026, 12, 12, 10, 30)),
      );
    });
  }

  test('without the line, the done page is V3.20i\'s, byte for byte', () {
    for (final w in ['393', '320']) {
      final a = File('test/golden/goldens/v3_21ab_done.${w}dp.light.png');
      final b = File('test/golden/goldens/v3_20i_done.${w}dp.light.png');
      expect(a.readAsBytesSync(), b.readAsBytesSync(), reason: w);
    }
  });
}
