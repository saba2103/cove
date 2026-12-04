// V3.9d: the last illustration places. One-time and New goal headers show
// their art in a 54 box (drawn about 43, as the frame) with no plate (486:25715, 486:25831); SIP keeps its line
// icon plate (486:25574, artwork missing). The grep test keeps "phase 9" out
// of lib/ and makes every ARTWORK MISSING line name its frame id.
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart' show loadV3GoldenAssets;

Future<void> _pumpSheet(WidgetTester tester, Widget sheet) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = const Size(393, 852)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final fixture = V3SavingsFixtures.today();
  await withClock(Clock.fixed(fixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: fixture.providerOverrides(),
        child: MaterialApp(
          home: Scaffold(
            body: Align(alignment: Alignment.bottomCenter, child: sheet),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

V3Illustration? _headerArt(WidgetTester tester) {
  final f = find.descendant(
    of: find.byKey(V3SavingSheetShell.iconPlateKey),
    matching: find.byType(V3Illustration),
  );
  return f.evaluate().isEmpty ? null : tester.widget<V3Illustration>(f);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  test('lib/ never says "phase 9"; ARTWORK MISSING names a frame id', () {
    final bad = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    for (final f in files) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final stale = line.toLowerCase().contains('phase 9');
        final unnamed = line.contains('ARTWORK MISSING') &&
            !RegExp(r'ARTWORK MISSING: 486:\d+').hasMatch(line);
        if (stale || unnamed) bad.add('${f.path}:${i + 1}: ${line.trim()}');
      }
    }
    expect(bad, isEmpty);
  });

  testWidgets('One-time header shows the savings art at 54, no plate', (
    tester,
  ) async {
    await _pumpSheet(
      tester,
      const V3SavingSheet(initialTab: V3SavingTab.oneTime),
    );
    final art = _headerArt(tester);
    expect(art?.name, V3Art.savings);
    expect(art?.size, V3Size.addHeaderArt);
    expect(art?.excludeFromSemantics, isTrue);
  });

  testWidgets('New goal header shows the target art at 54, no plate', (
    tester,
  ) async {
    await _pumpSheet(tester, const V3GoalSheet());
    final art = _headerArt(tester);
    expect(art?.name, V3Art.home);
    expect(art?.size, V3Size.addHeaderArt);
  });

  testWidgets('SIP header keeps the repeat line icon on its plate', (
    tester,
  ) async {
    await _pumpSheet(tester, const V3SavingSheet(initialTab: V3SavingTab.sip));
    expect(_headerArt(tester), isNull);
    final plate = find.byKey(V3SavingSheetShell.iconPlateKey);
    expect(
      find.descendant(
        of: plate,
        matching: find.byWidgetPredicate(
          (w) => w is V3Icon && w.icon == V3IconKey.repeat,
        ),
      ),
      findsOneWidget,
    );
  });
}
