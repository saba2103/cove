// V3.11a (finding 17): no stray lines under the bottom bar while a page
// slides.
//
// While one bar page slides over another, V3NavHost draws the bar above the
// Navigator. Before V3.11a that bar had no Material above it, so its labels
// took WidgetsApp's fallback text style (a yellow double underline). These
// tests pin the host bar's text style to the in-route bar's, and check that
// exactly one indicator is drawn, at the same place, through the hand-over.
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart' show loadV3GoldenAssets;
import 'one_bar_harness.dart';

Finder _inHost(Finder f) =>
    find.descendant(of: find.byKey(V3NavHost.barKey), matching: f);

/// The text style each on-stage label in the host bar is painted with.
List<TextStyle> _hostLabelStyles(WidgetTester tester) => [
      for (final e in _inHost(find.byType(Text)).evaluate())
        DefaultTextStyle.of(e).style.merge((e.widget as Text).style),
    ];

Rect _rect(WidgetTester tester, Finder f) => tester.getRect(f);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<OneBarApp> slideHalfway(
    WidgetTester tester, {
    Size size = const Size(393, 852),
    double textScale = 1.0,
    V3NavPlace page = V3NavPlace.more,
  }) async {
    await loadV3GoldenAssets(tester);
    final app = await pumpOneBarApp(
      tester,
      size: size,
      textScaler: TextScaler.linear(textScale),
    );
    app.navigator.push(
      v3PageRoute(StandInShell(selected: page), reduceMotion: false),
    );
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 160));
    expect(app.host.hostDrawsForTest, isTrue);
    return app;
  }

  testWidgets('the host bar labels carry no decoration mid-slide', (
    tester,
  ) async {
    await slideHalfway(tester);
    final styles = _hostLabelStyles(tester);
    expect(styles, isNotEmpty, reason: 'the host bar shows the More label');
    for (final s in styles) {
      expect(s.decoration ?? TextDecoration.none, TextDecoration.none,
          reason: 'label style: ${s.debugLabel}');
    }
  });

  testWidgets('the host bar labels use the in-route bar text style', (
    tester,
  ) async {
    final app = await slideHalfway(tester);
    final label = V3Nav.labelKey(V3NavPlace.more);
    final hostStyle =
        DefaultTextStyle.of(tester.element(_inHost(find.byKey(label)))).style;
    await tester.pumpAndSettle();
    expect(app.host.hostDrawsForTest, isFalse);
    final pageStyle =
        DefaultTextStyle.of(tester.element(find.byKey(label).last)).style;
    expect(hostStyle, pageStyle);
  });

  testWidgets(
      'one indicator, under the selected place, at the same place, '
      'through push and pop', (tester) async {
    await loadV3GoldenAssets(tester);
    final app = await pumpOneBarApp(tester);
    final atRest = _rect(tester, find.byKey(V3Nav.indicatorKey));

    Future<void> checkFrames(String what) async {
      // Three points of the slide: early, middle, late.
      var at = 0;
      for (final ms in [48, 200, 360]) {
        await tester.pump(Duration(milliseconds: ms - at));
        at = ms;
        expect(app.host.hostDrawsForTest, isTrue, reason: '$what at $ms ms');
        final drawn = find.byKey(V3Nav.indicatorKey); // on stage only
        expect(drawn, findsOneWidget, reason: '$what at $ms ms');
        expect(_inHost(find.byKey(V3Nav.indicatorKey)), findsOneWidget,
            reason: '$what at $ms ms: the host draws it');
        expect(_rect(tester, drawn), atRest, reason: '$what at $ms ms');
        // The indicator sits on the selected place, around its label.
        final pill = _rect(tester, drawn);
        final more = _inHost(find.byKey(V3Nav.placeKey(V3NavPlace.more)));
        expect(_rect(tester, more).contains(pill.center), isTrue,
            reason: '$what at $ms ms');
        final label = _inHost(find.byKey(V3Nav.labelKey(V3NavPlace.more)));
        expect(pill.inflate(0.5).contains(_rect(tester, label).topLeft) &&
            pill.inflate(0.5).contains(_rect(tester, label).bottomRight),
            isTrue, reason: '$what at $ms ms');
      }
      await tester.pumpAndSettle();
      expect(app.host.hostDrawsForTest, isFalse);
      expect(find.byKey(V3Nav.indicatorKey), findsOneWidget);
      expect(_rect(tester, find.byKey(V3Nav.indicatorKey)), atRest,
          reason: '$what at rest');
    }

    app.navigator.push(
      v3PageRoute(const StandInShell(), reduceMotion: false),
    );
    await tester.pump();
    await checkFrames('push');
    app.navigator.pop();
    await tester.pump();
    await checkFrames('pop');
  });

  group('goldens: the host bar mid-slide', () {
    for (final (name, size, scale) in [
      ('393dp', const Size(393, 852), 1.0),
      ('320dp', const Size(320, 700), 1.0),
      ('393dp.compact', const Size(393, 852), 2.0),
    ]) {
      testWidgets(name, (tester) async {
        await slideHalfway(tester, size: size, textScale: scale);
        final labels = _inHost(find.byKey(V3Nav.labelKey(V3NavPlace.more)));
        expect(labels, scale == 1.0 && size.width > 360
            ? findsOneWidget
            : findsNothing,
            reason: 'compact mode drops the label');
        await expectLater(
          find.byKey(kAppBoundaryKey),
          matchesGoldenFile(
            '../golden/goldens/v3_nav_host_mid_slide.$name.light.png',
          ),
        );
      });
    }
  });
}
