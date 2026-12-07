// V3.13c: the one title row (change log 14, 45, 72): the back arrow beside
// the title, the sub-line 46 in, a long sub-line under the whole row, a
// balanced two-line title, a text action on the sub-line's row, the controls
// on the right, large text, reading order, and where back goes.
import 'dart:async';

import 'package:cove/v3/spends/v3_spends_page.dart';
import 'package:cove/v3/spends/spend_fixtures.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:clock/clock.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';
import 'one_arrow_audit.dart';

const _backKey = ValueKey('back');

Future<void> _pump(
  WidgetTester tester,
  Widget header, {
  Size size = const Size(393, 400),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildV3GoldenTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
          child: Align(alignment: Alignment.topLeft, child: header),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Widget _plus() => V3HeaderIconButton.add(
    key: const ValueKey('plus'), semanticLabel: 'Add', onTap: () {});

Widget _view() => const SizedBox(
    key: ValueKey('view'), width: 64, height: V3Size.minTapTarget);

double _backLeft(WidgetTester tester) =>
    tester.getCenter(find.descendant(
            of: find.byKey(_backKey), matching: find.byType(V3Icon))).dx -
    V3Size.iconPlate / 2;

void main() {
  testWidgets('short sub-line sits under the title, 46 in', (tester) async {
    await _pump(
      tester,
      V3PageHeader(
        title: 'Savings',
        subtitle: '3 goals',
        onBack: () {},
        backButtonKey: _backKey,
        trailing: _plus(),
      ),
    );
    expectOneArrowBesideTitle(tester, title: 'Savings');
    final title = tester.getRect(find.text('Savings'));
    final sub = tester.getRect(find.text('3 goals'));
    expect(sub.left, closeTo(title.left, 0.5));
    expect(sub.left - _backLeft(tester), closeTo(46, 1));
    expect(sub.top, greaterThan(title.bottom - 1));
    // The + on the right of the same row, centred on the arrow.
    final plus = tester.getCenter(find.byKey(const ValueKey('plus')));
    expect(plus.dx, greaterThan(title.right));
    expect(
      plus.dy,
      closeTo(tester.getCenter(find.byKey(_backKey)).dy, 1),
    );
  });

  testWidgets('a long sub-line runs under the whole row, still 46 in',
      (tester) async {
    const line = 'Jobs at home. One owner each, from noticing to done.';
    await _pump(
      tester,
      V3PageHeader(
        title: 'Routines',
        subtitle: line,
        onBack: () {},
        backButtonKey: _backKey,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [_view(), _plus()]),
      ),
    );
    expectOneArrowBesideTitle(tester, title: 'Routines');
    final sub = tester.getRect(find.text(line));
    final plus = tester.getRect(find.byKey(const ValueKey('plus')));
    expect(sub.left - _backLeft(tester), closeTo(46, 1));
    // Under the row: below the controls, and free to run under them.
    expect(sub.top, greaterThanOrEqualTo(plus.bottom - 1));
    expect(sub.width, greaterThan(353 - 46 - plus.width - 64 - 12));
    // View switch then +, on the right.
    expect(tester.getRect(find.byKey(const ValueKey('view'))).right,
        lessThanOrEqualTo(plus.left + 0.5));
  });

  testWidgets('Bills: the sub-line stays at the page margin', (tester) async {
    await _pump(
      tester,
      V3PageHeader(
        title: 'Bills',
        subtitle: '₹1,45,907 a month',
        subtitleAtMargin: true,
        onBack: () {},
        backButtonKey: _backKey,
        trailing: _plus(),
      ),
    );
    expectOneArrowBesideTitle(tester, title: 'Bills');
    expect(tester.getRect(find.text('₹1,45,907 a month')).left,
        closeTo(V3Space.pageMargin, 0.5));
  });

  testWidgets('a long title wraps onto two balanced lines', (tester) async {
    await _pump(
      tester,
      V3PageHeader(
        title: 'Accounts and cards',
        onBack: () {},
        backButtonKey: _backKey,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [_view(), _plus()]),
      ),
    );
    expectOneArrowBesideTitle(tester, title: 'Accounts and cards');
    final rect = tester.getRect(find.text('Accounts and cards'));
    final lineHeight = V3Text.pageTitle.fontSize! * V3Text.pageTitle.height!;
    expect(rect.height, closeTo(lineHeight * 2, 1), reason: 'two lines');
    // Balanced: "Accounts / and cards", not "Accounts and / cards".
    final painter = TextPainter(
      text: TextSpan(text: 'Accounts', style: V3Text.pageTitle),
      textDirection: TextDirection.ltr,
    )..layout();
    expect(rect.width, lessThan(painter.width + 40));
    painter.dispose();
  });

  testWidgets('a text action sits on the sub-line row, on the right',
      (tester) async {
    await _pump(
      tester,
      V3PageHeader(
        title: 'Notifications',
        subtitle: '3 new',
        onBack: () {},
        backButtonKey: _backKey,
        action: TextButton(
          key: const ValueKey('action'),
          onPressed: () {},
          child: const Text('Mark all read'),
        ),
      ),
    );
    expectOneArrowBesideTitle(tester, title: 'Notifications');
    final sub = tester.getRect(find.text('3 new'));
    final action = tester.getRect(find.byKey(const ValueKey('action')));
    expect(sub.left - _backLeft(tester), closeTo(46, 1));
    expect(action.center.dy, closeTo(sub.center.dy, 1));
    expect(action.right, closeTo(393 - V3Space.pageMargin, 1));
    expect(action.top, greaterThan(tester.getRect(find.text('Notifications')).bottom - 1));
  });

  testWidgets('reading order: Back, the title, the sub-line, the controls',
      (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      V3PageHeader(
        title: 'Savings',
        subtitle: '3 goals',
        onBack: () {},
        backButtonKey: _backKey,
        trailing: _plus(),
      ),
    );
    expectBackFirstInHeader(tester, 'Savings');
    expect(
      tester.getSemantics(find.byKey(_backKey)),
      matchesSemantics(
        label: 'Back',
        isButton: true,
        hasTapAction: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('200% text on 320 x 568: controls drop, the arrow stays beside',
      (tester) async {
    await _pump(
      tester,
      V3PageHeader(
        title: 'Spends',
        onBack: () {},
        backButtonKey: _backKey,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          V3HeaderMonthPill(label: 'October', onTap: () {}),
          _plus(),
        ]),
      ),
      size: const Size(320, 568),
      textScale: 2.0,
    );
    expect(tester.takeException(), isNull);
    expectOneArrowBesideTitle(tester, title: 'Spends');
    final title = tester.getRect(find.text('Spends'));
    final pill = tester.getRect(find.text('October'));
    expect(pill.top, greaterThan(title.bottom - 1), reason: 'controls dropped');
    expect(pill.right, lessThanOrEqualTo(320));
  });

  group('where back goes', () {
    Future<void> pumpApp(WidgetTester tester, Widget home) async {
      final f = V3SpendFixtures.today();
      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 852) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(ProviderScope(
          overrides: f.providerOverrides(),
          child: MaterialApp(theme: buildV3GoldenTheme(), home: home),
        ));
        await tester.pumpAndSettle();
      });
    }

    testWidgets('opened from a page: the arrow and Android back pop',
        (tester) async {
      await pumpApp(tester, const Scaffold(body: Text('Money')));
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(nav.push(CupertinoPageRoute<void>(
          builder: (_) => const V3SpendsPage(hasBottomNav: false))));
      await tester.pumpAndSettle();
      expectOneArrowBesideTitle(tester, title: 'Spends');
      await tester.tap(find.byKey(V3SpendsPage.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendsPage), findsNothing);
      expect(find.text('Money'), findsOneWidget);

      unawaited(nav.push(CupertinoPageRoute<void>(
          builder: (_) => const V3SpendsPage(hasBottomNav: false))));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendsPage), findsNothing);
    });

    testWidgets('the Cupertino swipe-back still works', (tester) async {
      await pumpApp(tester, const Scaffold(body: Text('Money')));
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(nav.push(CupertinoPageRoute<void>(
          builder: (_) => const V3SpendsPage(hasBottomNav: false))));
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(const Offset(4, 400));
      for (var x = 0.0; x < 300; x += 24) {
        await gesture.moveBy(const Offset(24, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendsPage), findsNothing);
      expect(find.text('Money'), findsOneWidget);
    });

    testWidgets('nothing under it: back does not pop the root', (tester) async {
      // Inside the app shell this goes to Money (AppShell.maybeNavigateTo);
      // without a shell it must not pop the only route.
      await pumpApp(tester, const V3SpendsPage(hasBottomNav: false));
      await tester.tap(find.byKey(V3SpendsPage.backButtonKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(V3SpendsPage), findsOneWidget);
    });
  });
}
