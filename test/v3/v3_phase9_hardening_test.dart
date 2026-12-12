// V3.9i: Phase 9 hardening. Every screen that shows an illustration is walked
// as a release build (no throw, no dashed placeholder); every name used in
// lib renders with the release guard on; the pictures stay out of the screen
// reader; the reading order on every Day one is title, headline, line,
// START HERE, the steps; at 320 by 568 with 200 percent text nothing
// overflows and the primary action can be scrolled to and tapped; with
// reduce motion nothing animates.
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/joining/v3_joined_screen.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_celebration_illustrations_golden_test.dart';
import '../golden/v3_give_it_a_job_and_home_golden_test.dart'
    show homeDayOneShellOverrides;
import 'joining_harness.dart';
import 'time/time_page_harness.dart' show kTimePageNow;
import 'v3_day_one_illustrations_test.dart' show dayOnePages;

/// One screen that shows a picture.
class _Screen {
  final String name;
  final List<String> art;
  final Widget Function() page;
  final List<Override> Function() overrides;
  final DateTime now;

  /// Gets the screen into the state that shows the picture.
  final Future<void> Function(WidgetTester tester)? reach;

  /// The heading the screen reader reaches first after the title.
  final String? heading;

  const _Screen(
    this.name,
    this.art,
    this.page,
    this.overrides,
    this.now, {
    this.reach,
    this.heading,
  });
}

final _dayOneTitles = <String, String>{
  V3Art.money: 'Money',
  V3Art.income: 'Income',
  V3Art.spends: 'Spends',
  V3Art.bills: 'Bills',
  V3Art.loans: 'Loans',
  V3Art.savings: 'Savings',
  V3Art.time: 'Time',
  V3Art.routines: 'Routines',
  V3Art.habits: 'Habits',
  V3Art.todo: 'To-do',
  V3Art.mood: 'Mood',
  V3Art.documents: 'Documents',
  V3Art.accounts: 'Accounts and cards',
};

/// Day ones with START HERE steps. Routines and Habits became empty pages
/// with HOW IT SHOWS in V3.19i (change 68); `v3_19i_empty_states_test.dart`
/// checks them at 200 percent and for reading order.
List<_Screen> _stepDayOnes() => [
  for (final s in _dayOnes())
    if (!s.art.contains(V3Art.routines) && !s.art.contains(V3Art.habits)) s,
];

List<_Screen> _dayOnes() {
  final home = V3MoneyFixtures.dayOne(viewerName: 'Saba', partnerName: 'Ancy');
  return [
    _Screen(
      'Home day one',
      [V3Art.home],
      () => V3Shell(
        selected: V3NavPlace.home,
        onSelect: (_) {},
        onAdd: () {},
        enableAutoReport: false,
      ),
      () => homeDayOneShellOverrides(home),
      home.now,
      heading: 'Welcome home, Saba.',
    ),
    for (final p in dayOnePages)
      _Screen(
        '${_dayOneTitles[p.art]} day one',
        [p.art],
        p.page,
        p.overrides,
        p.now ?? kTimePageNow,
        heading: p.headline,
      ),
  ];
}


List<_Screen> _joining() {
  final now = DateTime(2026, 6, 1, 9);
  return [
    _Screen(
      // V3.12g: the Welcome wheel has no picture (V3Art.welcome left it).
      'Welcome (692:47637)',
      const [],
      () => const V3WelcomeScreen(),
      () => joiningOverrides(JoinScript()),
      now,
      heading: 'Welcome to',
    ),
    _Screen(
      "On Ancy's phone (486:35448)",
      [V3Art.join],
      // V3.20c: a typed code joins at once; the accept page is the QR's or
      // the link's.
      () => const V3JoinScreen(inviteToken: kLinkToken),
      () => joiningOverrides(JoinScript()),
      now,
      heading: 'Join Saba on Cove',
    ),
    _Screen(
      'Waiting for the invite (no frame)',
      [V3Art.join],
      () => const V3JoinScreen(initialShowManualInput: true),
      () => joiningOverrides(JoinScript()),
      now,
      reach: typeJoinCode,
    ),
    _Screen(
      'Ancy is in (486:35512)',
      [V3Art.joined],
      () => const V3JoinedScreen(name: 'Ancy'),
      () => joiningOverrides(JoinScript()),
      now,
      heading: 'Ancy is in',
    ),
  ];
}

List<_Screen> _celebrations() => [
  for (final f in celebrationFrames())
    if (f.art != null)
      _Screen('${f.golden} (${f.node})', [f.art!], f.page, f.overrides, f.now),
];

Widget _sheetHost(Widget sheet) =>
    Scaffold(body: Align(alignment: Alignment.bottomCenter, child: sheet));

List<_Screen> _sheets() {
  final f = V3SavingsFixtures.today();
  return [
    _Screen(
      'Add one-time saving (486:25715)',
      [V3Art.savings],
      () => _sheetHost(const V3SavingSheet(initialTab: V3SavingTab.oneTime)),
      f.providerOverrides,
      f.now,
    ),
    _Screen(
      'New goal (486:25831)',
      [V3Art.home],
      () => _sheetHost(const V3GoalSheet()),
      f.providerOverrides,
      f.now,
    ),
  ];
}

Future<void> _pump(
  WidgetTester tester,
  _Screen s, {
  Size size = const Size(393, 852),
  double textScale = 1.0,
  bool settle = true,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(s.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: s.overrides(),
        child: MaterialApp(
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: s.page(),
        ),
      ),
    );
    if (!settle) return;
    await tester.pumpAndSettle();
    if (s.reach != null) await s.reach!(tester);
  });
}

/// The point at [f]'s centre lands on [f] (not on a bar floating over it).
void _expectTappable(WidgetTester tester, Finder f, Size screen) {
  final rect = tester.getRect(f);
  expect(rect.top, greaterThanOrEqualTo(0));
  expect(rect.bottom, lessThanOrEqualTo(screen.height));
  final target = tester.renderObject(f);
  final hit = tester.hitTestOnBinding(rect.center);
  bool under(Object t) {
    RenderObject? node = t is RenderObject ? t : null;
    while (node != null) {
      if (identical(node, target)) return true;
      node = node.parent;
    }
    return false;
  }

  expect(hit.path.any((e) => under(e.target)), isTrue,
      reason: 'something covers it at ${rect.center}');
}

List<String> _readingOrder(WidgetTester tester) => [
  for (final n in tester.semantics.simulatedAccessibilityTraversal())
    if (n.label.isNotEmpty) n.label.replaceAll('\n', ' '),
];

int _indexWhere(List<String> order, bool Function(String) test) =>
    order.indexWhere(test);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
    V3BudgetHeldSeenNotifier.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
  });

  final all = [..._dayOnes(), ..._joining(), ..._celebrations(), ..._sheets()];

  group('Release walk: every picture screen as a release build', () {
    setUp(() => V3Illustration.debugReleaseBuildOverride = true);
    tearDown(() => V3Illustration.debugReleaseBuildOverride = null);

    test('the walk covers every V3Art name used in lib/', () {
      final used = _artFieldsUsedInLib().map(_artValue).toSet();
      final walked = {for (final s in all) ...s.art};
      expect(used.difference(walked), isEmpty);
    });

    for (final s in all) {
      testWidgets('${s.name}: no throw, no placeholder, the art paints', (
        tester,
      ) async {
        await _pump(tester, s);
        expect(tester.takeException(), isNull);
        expect(find.byType(V3IllustrationPlaceholder), findsNothing);
        for (final name in s.art) {
          final art = find.byWidgetPredicate(
            (w) => w is V3Illustration && w.name == name,
          );
          expect(art, findsWidgets, reason: name);
          expect(
            find.descendant(of: art.first, matching: find.byType(SvgPicture)),
            findsOneWidget,
            reason: name,
          );
        }
      });
    }

    for (final field in _artFieldsUsedInLib()) {
      final name = _artValue(field);
      testWidgets('V3Art.$field ("$name") with isReleaseBuildOverride true', (
        tester,
      ) async {
        await loadV3GoldenAssets(tester);
        await tester.pumpWidget(
          Center(
            child: V3Illustration(name, isReleaseBuildOverride: true),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(V3IllustrationPlaceholder), findsNothing);
        expect(find.byType(SvgPicture), findsOneWidget);
      });
    }

    testWidgets('a name with no file still throws in release', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.pumpWidget(const Center(child: V3Illustration('no-such')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isA<FlutterError>());
    });
  });

  group('Screen reader', () {
    for (final s in all) {
      testWidgets('${s.name}: the picture is not read', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, s);
        for (final w in tester.widgetList<V3Illustration>(
          find.byType(V3Illustration),
        )) {
          expect(w.excludeFromSemantics, isTrue, reason: w.name);
        }
        final order = _readingOrder(tester);
        for (final name in s.art) {
          expect(order, isNot(contains(name)));
        }
        expect(order.where((l) => l.contains('Illustration')), isEmpty);
        handle.dispose();
      });
    }

    for (final s in _stepDayOnes()) {
      testWidgets('${s.name}: title, headline, line, START HERE, steps', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, s);
        final order = _readingOrder(tester);
        final heading = _indexWhere(order, (l) => l.startsWith(s.heading!));
        final start = order.indexOf('START HERE');
        final step1 = _indexWhere(order, (l) => l.startsWith('Step 1 of '));
        final step2 = _indexWhere(order, (l) => l.startsWith('Step 2 of '));
        expect(heading, greaterThanOrEqualTo(0), reason: order.join(' | '));
        expect(start, greaterThan(heading), reason: order.join(' | '));
        expect(step1, greaterThan(start), reason: order.join(' | '));
        expect(step2, greaterThan(step1), reason: order.join(' | '));
        final title = _dayOneTitles[s.art.single];
        if (title != null) {
          expect(order.indexOf(title), lessThan(heading));
        }
        handle.dispose();
      });
    }

    for (final s in [..._joining(), ..._celebrations()]) {
      testWidgets('${s.name}: the heading comes before the buttons', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, s);
        final order = _readingOrder(tester);
        final buttons = tester
            .widgetList<V3Button>(find.byType(V3Button))
            .map((b) => b.label)
            .toList();
        final firstButton = _indexWhere(order, buttons.contains);
        final headingLabel = s.heading ??
            tester
                .getSemantics(
                  find
                      .byWidgetPredicate(
                        (w) => w is Semantics && (w.properties.header ?? false),
                      )
                      .first,
                )
                .label;
        final heading = _indexWhere(order, (l) => l.contains(headingLabel));
        expect(heading, greaterThanOrEqualTo(0), reason: order.join(' | '));
        if (buttons.contains(headingLabel)) {
          // V3.20d: "Join Saba on Cove" is the title and the button; the
          // title is read first and the button last.
          expect(heading, lessThan(order.lastIndexOf(headingLabel)),
              reason: order.join(' | '));
        } else if (firstButton >= 0) {
          expect(heading, lessThan(firstButton), reason: order.join(' | '));
        }
        handle.dispose();
      });
    }
  });

  group('320 by 568 at 200 percent text', () {
    const small = Size(320, 568);

    for (final s in _stepDayOnes()) {
      testWidgets('${s.name}: no overflow, step 01 can be reached and tapped', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, s, size: small, textScale: 2.0);
        expect(tester.takeException(), isNull);
        final step1 = find.bySemanticsLabel(RegExp(r'^Step 1 of '));
        expect(step1, findsOneWidget);
        await tester.ensureVisible(step1);
        await tester.pumpAndSettle();
        _expectTappable(tester, step1, small);
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }

    for (final s in [..._joining(), ..._celebrations()]) {
      testWidgets('${s.name}: no overflow, the primary button is reachable', (
        tester,
      ) async {
        await _pump(tester, s, size: small, textScale: 2.0);
        expect(tester.takeException(), isNull);
        final primary = find.byWidgetPredicate(
          (w) => w is V3Button && w.variant == V3ButtonVariant.primary,
        );
        if (primary.evaluate().isEmpty) {
          // The waiting state has no button, only "Not now" as a quiet link.
          expect(s.name, startsWith('Waiting'));
          return;
        }
        await tester.ensureVisible(primary.first);
        await tester.pumpAndSettle();
        _expectTappable(tester, primary.first, small);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Reduce motion', () {
    for (final s in all) {
      testWidgets('${s.name}: nothing animates when it opens', (tester) async {
        await _pump(tester, s, settle: false);
        await withClock(Clock.fixed(s.now), () async {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 16));
        });
        // The waiting state shows a progress spinner, which is not motion
        // from the artwork.
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
            s.reach == null) {
          expect(tester.hasRunningAnimations, isFalse);
        }
        await withClock(Clock.fixed(s.now), tester.pumpAndSettle);
      });
    }
  });
}

/// `V3Art.<field>` names used anywhere in lib/ (the gallery included).
List<String> _artFieldsUsedInLib() {
  final names = <String>{};
  final pattern = RegExp(r'V3Art\.([a-zA-Z]+)\b');
  for (final f in Directory('lib').listSync(recursive: true)) {
    if (f is! File || !f.path.endsWith('.dart')) continue;
    if (f.path.endsWith('v3_illustration_names.dart')) continue;
    for (final m in pattern.allMatches(f.readAsStringSync())) {
      final field = m.group(1)!;
      if (field == 'all' || field == 'medium' || field == 'large') continue;
      names.add(field);
    }
  }
  return names.toList()..sort();
}

/// The file name behind a `V3Art` field, read from its declaration.
String _artValue(String field) {
  final src = File('lib/v3/widgets/v3_illustration_names.dart').readAsStringSync();
  final m = RegExp("static const String $field = '([^']+)'").firstMatch(src);
  if (m == null) throw StateError('V3Art.$field is not declared');
  return m.group(1)!;
}
