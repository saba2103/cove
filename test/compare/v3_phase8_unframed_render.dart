// V3.8m item 5: 393-wide renders of the Phase 8 screens built without a
// design. Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run by hand:
//   flutter test --update-goldens test/compare/v3_phase8_unframed_render.dart
// It writes one PNG per V3.8l a11y surface (light, 393 x 852, 1x, placeholder
// fixture data) to build/compare/V3.8m/unframed/<surface id>.png.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';

import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase8_a11y_surfaces.dart';
import '../v3/joining_harness.dart';

const String kOut = '../../build/compare/V3.8m/unframed';
const Size kSize = Size(393, 852);

Future<void> render(WidgetTester tester, A11ySurface s) async {
  await ensureA11yFontsLoaded();
  SharedPreferences.setMockInitialValues(const {});
  tester.view
    ..physicalSize = kSize
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await withClock(s.clock ?? kDefaultGoldenClock, () async {
    final child = s.build();
    await tester.pumpWidget(
      ProviderScope(
        overrides: s.overrides(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: s.themeOverride,
          home: s.wrap != null ? s.wrap!(child) : child,
        ),
      ),
    );
    // Twice: the first pass lets avatars settle into monograms.
    if (s.customPumpDuration != null) {
      await tester.pump(s.customPumpDuration);
    } else {
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
    }
    if (s.afterPump != null) await s.afterPump!(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$kOut/${s.id}.png'),
    );
  });
}

/// The Joining states with no frame (V3.8k), driven as `v3_joining_test`.
List<A11ySurface> joiningStates() {
  A11ySurface join(
    String id,
    Widget Function() build,
    JoinScript script, {
    Future<void> Function(WidgetTester t)? after,
  }) => A11ySurface(
    id: id,
    title: id,
    category: 'Joining',
    build: build,
    overrides: () => joiningOverrides(script),
    afterPump: after,
    modes: const [Brightness.light],
    themeOverride: buildV3GoldenTheme(),
  );
  Future<void> typeCode(WidgetTester t) async {
    await t.enterText(find.byKey(V3JoinScreen.codeFieldKey), kJoinCode);
    await t.pumpAndSettle();
  }

  final words = JoinScript();
  return [
    join(
      'join_scan_or_type',
      () => const V3JoinScreen(initialShowManualInput: true),
      JoinScript(),
    ),
    join(
      'join_two_word_check',
      () => V3InviteScreen(payload: kJoinPayload),
      words,
      after: (t) async {
        words.requests.add([joinRequest()]);
        await t.pumpAndSettle();
      },
    ),
    join(
      'join_invite_no_connection',
      () => V3InviteScreen(payload: kJoinPayload),
      JoinScript()..codeError = const SocketException('Failed host lookup'),
    ),
    join(
      'join_error_line',
      () => const V3JoinScreen(initialShowManualInput: true),
      JoinScript()
        ..joinError = StateError('Join request was declined by the home owner.'),
      after: (t) async {
        await typeCode(t);
        await t.tap(find.byKey(V3JoinScreen.joinKey));
        await t.pumpAndSettle();
      },
    ),
    join(
      'join_no_connection',
      () => const V3JoinScreen(initialShowManualInput: true),
      JoinScript()
        ..previewError = StateError('Authentication service is not connected.'),
      after: typeCode,
    ),
    join(
      'join_waiting',
      () => const V3JoinScreen(initialShowManualInput: true),
      JoinScript(),
      after: (t) async {
        await typeCode(t);
        await t.tap(find.byKey(V3JoinScreen.joinKey));
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
      },
    ),
  ];
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);
  for (final s in [
    ...buildV3Phase8ScreenA11ySurfaces(),
    ...buildV3Phase8SheetA11ySurfaces(),
    ...joiningStates(),
  ]) {
    testWidgets(s.id, (t) => render(t, s));
  }
}
