import 'dart:ui' show CheckedState;

import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/commitment_backfill.dart'
    show CommitmentWhoPays;
import 'package:cove/v3/commitments/commitment_data.dart'
    show CommitmentCustomSplit;
import 'package:cove/v3/commitments/view_share.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/habits/habits_data.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/routines_data.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_bought/time_bought_words.dart';
import 'package:cove/v3/time/time_bought/v3_time_bought_block.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:cove/v3/widgets/v3_dropdown_menu.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../time/calendar_day_harness.dart';
import '../time/habits_harness.dart';
import '../time/routines_harness.dart';
import '../time/time_page_harness.dart';

// V3.15b: the view switch, the share rule, and Time, Calendar, Routines and
// Habits on it.

Future<void> _pumpPill(
  WidgetTester tester, {
  V3View initial = V3View.together,
  bool reduceMotion = false,
}) async {
  tester.view
    ..physicalSize = const Size(393, 600) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...timePageOverrides(),
        v3ViewProvider.overrideWith(() => V3ViewController(initial)),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.only(top: 80, right: 20),
            child: Align(alignment: Alignment.topRight, child: V3ViewPill()),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

V3View _view(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byKey(V3ViewKeys.pill)),
).read(v3ViewProvider);

int _pillPhotos(WidgetTester tester) => tester
    .widget<V3AvatarStack>(
      find.descendant(
        of: find.byKey(V3ViewKeys.pill),
        matching: find.byType(V3AvatarStack),
      ),
    )
    .people
    .length;

void main() {
  group('the state', () {
    test('Together by default; a pick holds; a new tab resets', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(v3ViewProvider), V3View.together);
      c.read(v3ViewProvider.notifier).pick(V3View.partner);
      expect(c.read(v3ViewProvider), V3View.partner);
      // Moving about inside the tab changes nothing.
      expect(c.read(v3ViewProvider), V3View.partner);
      c.read(v3ViewProvider.notifier).tabChanged();
      expect(c.read(v3ViewProvider), V3View.together);
    });

    testWidgets('Habits opens on yours and puts back the view on leaving', (
      tester,
    ) async {
      final List<Override> overrides = [
        ...habitsOverrides(),
        v3ViewProvider.overrideWith(() => V3ViewController(V3View.partner)),
      ];
      await withClock(Clock.fixed(kTimePageNow), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides,
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(context).push<void>(
                      CupertinoPageRoute<void>(
                        builder: (_) => const V3HabitsPage(hasBottomNav: false),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        // Yours: your streak, Add is there.
        expect(find.text('YOUR STREAK'), findsOneWidget);
        expect(find.byKey(V3HabitsPage.addKey), findsOneWidget);
        // Pick Together on Habits; the tab's view stays Ancy.
        await tester.tap(find.byKey(V3ViewKeys.pill));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ViewKeys.row(V3View.together)));
        await tester.pumpAndSettle();
        expect(find.byKey(V3HabitsPage.togetherKey), findsOneWidget);
        final c = ProviderScope.containerOf(
          tester.element(find.byKey(V3HabitsPage.pageKey)),
        );
        expect(c.read(v3ViewProvider), V3View.partner);
        await tester.tap(find.byKey(V3HabitsPage.backKey));
        await tester.pumpAndSettle();
        expect(c.read(v3ViewProvider), V3View.partner);
      });
    });
  });

  group('the pill', () {
    testWidgets('photos: two for Together, one for a person; 40 high', (
      tester,
    ) async {
      for (final (v, n) in [
        (V3View.together, 2),
        (V3View.viewer, 1),
        (V3View.partner, 1),
      ]) {
        await _pumpPill(tester, initial: v);
        expect(_pillPhotos(tester), n, reason: v.name);
      }
      final pill = find.descendant(
        of: find.byKey(V3ViewKeys.pill),
        matching: find.byType(Container),
      );
      expect(tester.getSize(pill.first).height, V3Size.viewPillHeight);
      // The tap area is bigger than the pill.
      final tap = tester.getSize(find.byKey(V3ViewKeys.pill));
      expect(tap.height, greaterThanOrEqualTo(44));
      expect(tap.width, greaterThanOrEqualTo(44));
      expect(find.text('Together'), findsNothing);
    });

    testWidgets('the screen reader hears "View, Together"', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpPill(tester);
      expect(find.bySemanticsLabel('View, Together'), findsOneWidget);
      await _pumpPill(tester, initial: V3View.partner);
      expect(find.bySemanticsLabel('View, Ancy'), findsOneWidget);
      handle.dispose();
    });
  });

  group('the menu', () {
    testWidgets('three rows by name, a check and mist on the one showing, '
        '220 wide, no dim', (tester) async {
      await _pumpPill(tester);
      await tester.tap(find.byKey(V3ViewKeys.pill));
      await tester.pumpAndSettle();
      expect(find.text('Together'), findsOneWidget);
      expect(find.text('Saba'), findsOneWidget);
      expect(find.text('Ancy'), findsOneWidget);
      expect(find.text('You'), findsNothing);
      expect(
        tester.getSize(find.byType(V3DropdownCard)).width,
        V3Size.whoMenuWidth,
      );
      for (final v in V3View.values) {
        final row = find.byKey(V3ViewKeys.row(v));
        expect(tester.getSize(row).height, V3Size.viewMenuRowHeight);
        final box = tester.widget<Container>(
          find.descendant(of: row, matching: find.byType(Container)).first,
        );
        final check = find.descendant(
          of: row,
          matching: find.byWidgetPredicate(
            (w) => w.runtimeType.toString().contains('Svg'),
          ),
        );
        if (v == V3View.together) {
          expect((box.decoration! as ShapeDecoration).color, V3Colors.mist);
          expect(check, findsWidgets);
        } else {
          expect(box.decoration, isNull);
        }
      }
      final route = ModalRoute.of(tester.element(find.byType(V3DropdownCard)))!;
      expect((route as PopupRoute).barrierColor, isNull);
      expect(route.transitionDuration, V3Motion.menu);
    });

    testWidgets('a row switches the view and closes the menu', (tester) async {
      await _pumpPill(tester);
      await tester.tap(find.byKey(V3ViewKeys.pill));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ViewKeys.row(V3View.viewer)));
      await tester.pumpAndSettle();
      expect(find.byKey(V3ViewKeys.menu), findsNothing);
      expect(_view(tester), V3View.viewer);
      expect(_pillPhotos(tester), 1);
    });

    testWidgets('a tap anywhere else closes it and changes nothing', (
      tester,
    ) async {
      await _pumpPill(tester);
      await tester.tap(find.byKey(V3ViewKeys.pill));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 560));
      await tester.pumpAndSettle();
      expect(find.byKey(V3ViewKeys.menu), findsNothing);
      expect(_view(tester), V3View.together);
    });

    testWidgets('Reduce Motion: a plain fade, no slide', (tester) async {
      await _pumpPill(tester, reduceMotion: true);
      await tester.tap(find.byKey(V3ViewKeys.pill));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final card = find.byType(V3DropdownCard);
      expect(
        find.ancestor(of: card, matching: find.byType(Transform)),
        findsNothing,
      );
      expect(
        find.ancestor(of: card, matching: find.byType(FadeTransition)),
        findsWidgets,
      );
      await tester.pumpAndSettle();
    });

    testWidgets('rows are radio buttons for the screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpPill(tester);
      await tester.tap(find.byKey(V3ViewKeys.pill));
      await tester.pumpAndSettle();
      final on = tester.getSemantics(
        find.byKey(V3ViewKeys.row(V3View.together)),
      );
      final off = tester.getSemantics(
        find.byKey(V3ViewKeys.row(V3View.partner)),
      );
      expect(on.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      expect(on.flagsCollection.isChecked, CheckedState.isTrue);
      expect(off.flagsCollection.isChecked, CheckedState.isFalse);
      handle.dispose();
    });

    testWidgets('200% text on 320 x 568: the pill stays 40, the menu fits', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, 568) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: timePageOverrides(),
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.only(top: 60, right: 20),
                child: Align(
                  alignment: Alignment.topRight,
                  child: V3ViewPill(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(V3ViewKeys.pill));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final card = tester.getRect(find.byType(V3DropdownCard));
      expect(card.bottom, lessThanOrEqualTo(568));
      expect(card.left, greaterThanOrEqualTo(0));
    });
  });

  group('the share rule', () {
    // Bills, loans and savings, some joint, one with odd paise, one legacy
    // split, one with a real split (V3.15h's hook).
    final items = <V3ShareItem>[
      const V3ShareItem(who: CommitmentWhoPays.you, amount: 1299),
      const V3ShareItem(who: CommitmentWhoPays.ancy, amount: 650),
      const V3ShareItem(who: CommitmentWhoPays.both, amount: 9000),
      const V3ShareItem(who: CommitmentWhoPays.both, amount: 44201.01),
      const V3ShareItem(who: CommitmentWhoPays.ancy, amount: 31500), // EMI
      const V3ShareItem(who: CommitmentWhoPays.both, amount: 18999), // EMI
      const V3ShareItem(who: CommitmentWhoPays.both, amount: 5000), // SIP
      const V3ShareItem(
        who: CommitmentWhoPays.both,
        amount: 3000,
        legacySplit: CommitmentCustomSplit(youAmount: 2000, ancyAmount: 1000),
      ),
      const V3ShareItem(
        who: CommitmentWhoPays.both,
        amount: 120000,
        realSplit: CommitmentCustomSplit(youAmount: 80000, ancyAmount: 40000),
      ),
    ];

    for (final creator in [true, false]) {
      test('Saba + Ancy = Together (viewer is home creator: $creator)', () {
        double t(V3View v) => viewTotal(items, v, viewerIsHomeCreator: creator);
        expect(
          ((t(V3View.viewer) + t(V3View.partner)) * 100).round(),
          (t(V3View.together) * 100).round(),
        );
      });
    }

    test('Together counts all; a person their own and half the joint', () {
      V3ViewShare s(V3ShareItem i, V3View v) =>
          viewShare(i, v, viewerIsHomeCreator: true);
      expect(s(items[0], V3View.together).amount, 1299);
      expect(s(items[0], V3View.viewer).amount, 1299);
      expect(s(items[0], V3View.partner).shows, isFalse);
      expect(s(items[1], V3View.viewer).shows, isFalse);
      expect(s(items[2], V3View.viewer).amount, 4500);
      expect(s(items[2], V3View.viewer).isPart, isTrue);
      expect(s(items[7], V3View.viewer).amount, 2000); // legacy split kept
      expect(s(items[8], V3View.partner).amount, 40000); // real split
    });

    test('the odd paisa goes to the home creator on both phones', () {
      const bill = V3ShareItem(who: CommitmentWhoPays.both, amount: 100.01);
      // Saba's phone (creator) and Ancy's phone read the same halves.
      final sabaOnHers = viewShare(
        bill,
        V3View.partner,
        viewerIsHomeCreator: false,
      ).amount;
      final sabaOnHis = viewShare(
        bill,
        V3View.viewer,
        viewerIsHomeCreator: true,
      ).amount;
      expect(sabaOnHis, 50.01);
      expect(sabaOnHers, 50.01);
    });

    test('viewSub names a person, says nothing in Together', () {
      expect(
        viewSub(V3View.viewer, viewerName: 'Saba', partnerName: 'Ancy'),
        "Saba's share",
      );
      expect(
        viewSub(
          V3View.partner,
          viewerName: 'Saba',
          partnerName: 'Ancy',
          rest: '2 goals',
        ),
        "Ancy's share · 2 goals",
      );
      expect(
        viewSub(V3View.together, viewerName: 'Saba', partnerName: 'Ancy'),
        isNull,
      );
    });
  });

  group('Calendar', () {
    testWidgets('the old saved choice is ignored: it opens on Together', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues(
        calendarPrefs(savedWho: V3View.viewer),
      );
      final handle = tester.ensureSemantics();
      tester.view
        ..physicalSize = const Size(411, 2600) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await withClock(Clock.fixed(V3TimeFixture.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: calendarDayOverrides(),
            child: const MaterialApp(
              home: V3CalendarDayPage(hasBottomNav: false),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
      expect(find.bySemanticsLabel('View, Together'), findsOneWidget);
      handle.dispose();
    });

    testWidgets("Ancy's view shows Ancy's photo on the pill", (tester) async {
      SharedPreferences.setMockInitialValues(calendarPrefs());
      tester.view
        ..physicalSize = const Size(411, 2600) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await withClock(Clock.fixed(V3TimeFixture.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: calendarDayOverrides(who: V3View.partner),
            child: const MaterialApp(
              home: V3CalendarDayPage(hasBottomNav: false),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
      expect(_pillPhotos(tester), 1);
      expect(
        tester
            .widget<V3AvatarStack>(
              find.descendant(
                of: find.byKey(V3ViewKeys.pill),
                matching: find.byType(V3AvatarStack),
              ),
            )
            .people
            .single
            .name,
        'Ancy',
      );
    });
  });

  group('Routines', () {
    test("a person's view: their jobs plus the shared ones", () {
      final s = V3TimeFixture.today().toSources();
      List<String> ids(V3View v) => [
        for (final (_, rows) in computeRoutinesPage(
          sources: s,
          people: kTimePagePeople,
          today: DateTime.utc(2026, 10, 21),
          now: kTimePageNow,
          view: v,
        ).groups)
          for (final r in rows) r.id,
      ];
      expect(ids(V3View.together), contains('re_walk'));
      expect(ids(V3View.viewer), containsAll(['re_walk', 're_coffee']));
      expect(ids(V3View.viewer), isNot(contains('re_breakfast')));
      expect(ids(V3View.partner), containsAll(['re_breakfast', 're_coffee']));
      expect(ids(V3View.partner), isNot(contains('re_walk')));
      expect(
        ids(V3View.viewer).length + ids(V3View.partner).length,
        greaterThanOrEqualTo(ids(V3View.together).length),
      );
      expect(
        routinesViewSub(V3View.viewer, 7, name: 'Saba'),
        "Saba's 7, with the shared ones",
      );
      expect(routinesViewSub(V3View.together, 7, name: 'Saba'), isNull);
    });

    for (final v in V3View.values) {
      testWidgets('Time bought shows in Together only (${v.name})', (
        tester,
      ) async {
        tester.view
          ..physicalSize = const Size(411, 2400) * 2
          ..devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await withClock(Clock.fixed(kTimePageNow), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                ...routinesOverrides(
                  timeBought: timeBoughtFromRows(V3TimeFixture.today().bills),
                ),
                v3ViewProvider.overrideWith(() => V3ViewController(v)),
              ],
              child: const MaterialApp(
                home: V3RoutinesPage(hasBottomNav: false),
              ),
            ),
          );
          await tester.pumpAndSettle();
        });
        expect(
          find.byType(V3TimeBoughtBlock),
          v == V3View.together ? findsOneWidget : findsNothing,
        );
        expect(find.byKey(V3ViewKeys.pill), findsOneWidget);
      });
    }
  });

  group('Habits', () {
    Future<void> pump(WidgetTester tester, V3View v) async {
      tester.view
        ..physicalSize = const Size(411, 1600) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await withClock(Clock.fixed(kTimePageNow), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: habitsOverrides(),
            child: MaterialApp(
              home: V3HabitsPage(hasBottomNav: false, initialWho: v),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
    }

    testWidgets('Saba: the page as it was, with Add', (tester) async {
      await pump(tester, V3View.viewer);
      expect(find.text('YOUR STREAK'), findsOneWidget);
      expect(find.byKey(V3HabitsPage.addKey), findsOneWidget);
    });

    testWidgets("Ancy: hers, read only, no Add", (tester) async {
      await pump(tester, V3View.partner);
      expect(find.text("ANCY'S STREAK"), findsOneWidget);
      expect(find.byKey(V3HabitsPage.addKey), findsNothing);
      expect(
        find.textContaining('· read only', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('Together: both cards, a photo per person, checks', (
      tester,
    ) async {
      await pump(tester, V3View.together);
      expect(find.byKey(V3HabitsPage.togetherKey), findsOneWidget);
      expect(
        find.byKey(V3HabitsPage.togetherCardKey(V3View.viewer)),
        findsOneWidget,
      );
      expect(
        find.byKey(V3HabitsPage.togetherCardKey(V3View.partner)),
        findsOneWidget,
      );
      expect(find.text('SABA'), findsOneWidget);
      expect(find.text('ANCY'), findsOneWidget);
      expect(
        find.byKey(V3HabitsPage.togetherMarkKey('h_walk', V3View.viewer)),
        findsOneWidget,
      );
      expect(
        find.byKey(V3HabitsPage.togetherMarkKey('h_walk', V3View.partner)),
        findsOneWidget,
      );
      expect(
        find.textContaining('Both of you ·', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Pick Saba or Ancy above for the month and each streak.'),
        findsOneWidget,
      );
      // No marking from Together: no circles.
      expect(find.byKey(V3HabitsPage.circleKey('h_walk')), findsNothing);
    });

    test('Together data: rows for both, done marks per person', () {
      final d = computeHabitsTogether(
        sources: HabitsFixture.sources(),
        people: kTimePagePeople,
        partnerId: V3TimeFixture.ancyId,
        viewerName: 'Saba',
        partnerName: 'Ancy',
        today: HabitsFixture.today,
      );
      final rows = [for (final (_, r) in d.groups) ...r];
      final walk = rows.firstWhere((r) => r.id == 'h_walk');
      expect(walk.line, endsWith('· together'));
      expect(walk.viewerDone, isNotNull);
      expect(walk.partnerDone, isNotNull);
      expect(d.sharedLine, contains('you do together.'));
      expect(d.habitCount, rows.length);
    });
  });
}
