import 'package:clock/clock.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

void _noop() {}
void _noopPlace(V3NavPlace _) {}

Future<void> _pumpNavLightMatrix(
  WidgetTester tester,
  V3NavPlace selected,
) async {
  await loadCoveFonts();
  await tester.runAsync(
    () => V3Icons.precacheAll(const [
      V3IconKey.home,
      V3IconKey.money,
      V3IconKey.clock,
      V3IconKey.more,
      V3IconKey.plus,
    ]),
  );

  const widths = <(String, double)>[
    ('320dp', 320),
    ('411dp', 411),
    ('840dp', 840),
  ];

  await withClock(kDefaultGoldenClock, () async {
    for (final (tag, w) in widths) {
      final size = Size(w, 124);
      final originalOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exceptionAsString().contains('A RenderFlex overflowed by')) {
          fail(
            'Layout overflow in v3_nav_${selected.name}.$tag.light: ${details.exceptionAsString()}',
          );
        }
        originalOnError?.call(details);
      };

      try {
        tester.view
          ..physicalSize = size * 2
          ..devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.0),
            ),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: Material(
                type: MaterialType.transparency,
                child: ColoredBox(
                  color: V3Colors.bg,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: V3Nav(
                      selected: selected,
                      onSelect: _noopPlace,
                      onAdd: _noop,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/v3_nav_${selected.name}.$tag.light.png'),
        );
      } finally {
        FlutterError.onError = originalOnError;
      }
    }
  });
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets('1. V3Nav Active=Home at 320, 411, 840 (light)', (tester) async {
    await _pumpNavLightMatrix(tester, V3NavPlace.home);
  });

  testWidgets('2. V3Nav Active=Money at 320, 411, 840 (light)', (tester) async {
    await _pumpNavLightMatrix(tester, V3NavPlace.money);
  });

  testWidgets('3. V3Nav Active=Time at 320, 411, 840 (light)', (tester) async {
    await _pumpNavLightMatrix(tester, V3NavPlace.time);
  });

  testWidgets('4. V3Nav Active=More at 320, 411, 840 (light)', (tester) async {
    await _pumpNavLightMatrix(tester, V3NavPlace.more);
  });
}
