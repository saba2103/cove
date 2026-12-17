// V3.13e (change 70): one burnt + per screen, and caps widget titles with icons.
//
// - Every page-level round + draws its plus in ink on the white circle; the
//   nav's Add circle is the one burnt + (pixel probes on the rendered page).
// - Every Home widget title is the caps label (widgetCaps, graphite, 14 icon).
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_edit_sheets.dart';
import 'package:cove/v3/home/v3_home_grid.dart';
import 'package:cove/v3/home/v3_home_money_left_data.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/home/v3_home_photo_controller.dart';
import 'package:cove/v3/home/v3_home_photos_page.dart';
import 'package:cove/v3/home/v3_home_savings_data.dart';
import 'package:cove/v3/home/v3_home_time.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/big_days_widget.dart';
import 'package:cove/v3/home/widgets/bills_widget.dart';
import 'package:cove/v3/home/widgets/documents_widget.dart';
import 'package:cove/v3/home/widgets/free_together_widget.dart';
import 'package:cove/v3/home/widgets/goal_widget.dart';
import 'package:cove/v3/home/widgets/habit_widget.dart';
import 'package:cove/v3/home/widgets/mood_widget.dart';
import 'package:cove/v3/home/widgets/next_plan_widget.dart';
import 'package:cove/v3/home/widgets/routines_widget.dart';
import 'package:cove/v3/home/widgets/savings_widget.dart';
import 'package:cove/v3/income/v3_income_page.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/shell/v3_nav.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_bought/time_bought_words.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/charts/v3_week_dots.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fixed_home_photos.dart';
import '../v3/time/habits_harness.dart';
import '../v3/time/routines_harness.dart';
import 'golden_harness.dart';
import 'v3_documents_golden_test.dart' show documentsGoldenOverrides;
import 'v3_todo_page_golden_test.dart' show todoGoldenOverrides;

// ---------------------------------------------------------------- pixels

typedef _Pixels = ({List<int> rgba, int width, double dpr});

Future<_Pixels> _capture(WidgetTester tester) async {
  final dpr = tester.view.devicePixelRatio;
  return (await tester.runAsync(() async {
    final image =
        await captureImage(find.byType(MaterialApp).evaluate().first);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = image.width;
    image.dispose();
    return (rgba: data!.buffer.asUint8List().toList(), width: w, dpr: dpr);
  }))!;
}

int _off(_Pixels p, Offset g, Color c) {
  final x = (g.dx * p.dpr).floor(), y = (g.dy * p.dpr).floor();
  final i = (y * p.width + x) * 4;
  int d(int a, double b) => (a - (b * 255).round()).abs();
  return [d(p.rgba[i], c.r), d(p.rgba[i + 1], c.g), d(p.rgba[i + 2], c.b)]
      .reduce((a, b) => a > b ? a : b);
}

/// Pixels inside [r] within [tol] of [c].
int _count(_Pixels p, Rect r, Color c, {int tol = 40}) {
  var n = 0;
  for (var y = r.top; y < r.bottom; y += 1 / p.dpr) {
    for (var x = r.left; x < r.right; x += 1 / p.dpr) {
      if (_off(p, Offset(x, y), c) < tol) n++;
    }
  }
  return n;
}

/// The round add buttons on screen: a button whose name starts "Add" and
/// whose box is a 48 tap square (buttons with words are wider).
List<Rect> _roundAdds(WidgetTester tester) {
  final rects = <Rect>[];
  for (final e in find.bySemanticsLabel(RegExp(r'^Add')).evaluate()) {
    final r = tester.getRect(find.byElementPredicate((x) => x == e));
    if (r.width <= 56 && r.height <= 56) rects.add(r);
  }
  return rects;
}

/// The page's round + draws ink, no burnt; the nav's Add circle is burnt.
Future<void> _expectOneBurntPlus(WidgetTester tester,
    {required int pagePluses, bool navShown = true}) async {
  final p = await _capture(tester);
  final adds = _roundAdds(tester);
  expect(adds, hasLength(pagePluses), reason: 'page-level round + buttons');
  for (final r in adds) {
    expect(_count(p, r, V3Colors.burnt), 0, reason: 'no burnt in the + at $r');
    expect(_count(p, r, V3Colors.ink, tol: 30), greaterThan(8),
        reason: 'the plus at $r is ink');
  }
  final nav = find.byKey(V3Nav.addKey);
  expect(nav, navShown ? findsOneWidget : findsNothing);
  if (navShown) {
    expect(_count(p, tester.getRect(nav), V3Colors.burnt, tol: 8),
        greaterThan(200),
        reason: 'the nav Add circle stays burnt');
  }
}

// ---------------------------------------------------------------- pages

typedef _Page = ({
  String name,
  Widget page,
  List<Override> Function() overrides,
  DateTime now,
  int pluses,
});

final _more = V3MoreFixture.today();
final _pages = <_Page>[
  (
    name: 'bills',
    page: const V3BillsPage(),
    overrides: () => V3CommitmentFixtures.today().providerOverrides(),
    now: V3CommitmentFixtures.today().now,
    pluses: 1,
  ),
  (
    name: 'loans',
    page: const V3LoansPage(),
    overrides: () => V3CommitmentFixtures.today().providerOverrides(),
    now: V3CommitmentFixtures.today().now,
    pluses: 1,
  ),
  (
    name: 'savings',
    page: const V3SavingsPage(),
    overrides: () => V3SavingsFixtures.today().providerOverrides(),
    now: V3SavingsFixtures.today().now,
    pluses: 1,
  ),
  (
    name: 'income',
    page: const V3IncomePage(),
    overrides: () => V3IncomeFixtures.today().providerOverrides(),
    now: V3IncomeFixtures.today().now,
    pluses: 1,
  ),
  (
    name: 'documents',
    page: const V3DocumentsPage(),
    overrides: () => documentsGoldenOverrides(_more),
    now: V3MoreFixture.now,
    pluses: 1,
  ),
  // Categories has no round +: its add is the "Add a category" button.
  (
    name: 'categories',
    page: const V3CategoriesPage(),
    overrides: () => V3SpendFixtures.today().providerOverrides(),
    now: V3SpendFixtures.today().now,
    pluses: 0,
  ),
  (
    name: 'spends',
    page: const V3SpendsPage(),
    overrides: () => V3SpendFixtures.today().providerOverrides(),
    now: V3SpendFixtures.today().now,
    pluses: 0,
  ),
  (
    name: 'habits',
    page: const V3HabitsPage(),
    overrides: () => habitsOverrides(),
    now: V3TimeFixture.now,
    pluses: 1,
  ),
  (
    name: 'routines',
    page: const V3RoutinesPage(),
    overrides: () => routinesOverrides(
        timeBought: timeBoughtFromRows(V3TimeFixture.today().bills)),
    now: V3TimeFixture.now,
    pluses: 1,
  ),
  (
    name: 'todo',
    page: const V3TodoPage(),
    overrides: () => todoGoldenOverrides(_more),
    now: V3MoreFixture.now,
    pluses: 1,
  ),
  (
    name: 'accounts',
    page: const V3AccountsAndCardsPage(),
    overrides: () => V3AccountFixtures.today().providerOverrides(),
    now: V3AccountFixtures.today().now,
    pluses: 1,
  ),
];

const _headerGoldens = {
  'bills', 'loans', 'savings', 'income', 'documents', 'categories',
};

// ---------------------------------------------------------------- widgets

const _saba = V3AvatarPerson(name: 'Saba');
const _ancy = V3AvatarPerson(name: 'Ancy');
final _now = DateTime(2026, 10, 21, 18, 30);

const _read = V3HabitOptionItem(
  id: 'h_read',
  name: 'Read before bed',
  streak: 17,
  isDoneToday: false,
  isDueToday: true,
);

final _habit = V3HabitWidgetData(
  now: _now,
  habits: const [_read],
  selectedHabit: _read,
  weekStates: const [
    V3WeekDotState.ticked,
    V3WeekDotState.ticked,
    V3WeekDotState.today,
    V3WeekDotState.empty,
    V3WeekDotState.empty,
    V3WeekDotState.empty,
    V3WeekDotState.empty,
  ],
);

final _goals = V3GoalWidgetData(goals: const [
  V3GoalWidgetItem(
    goalId: 'g1',
    name: 'Amma & Appa’s gift',
    putIn: 27500,
    target: 40000,
    progress: 0.69,
    nextShare: null,
    byWhenLabel: 'Jan 2027',
  ),
]);

final _plan = V3NextPlanWidgetData(
  now: _now,
  nextPlan: V3PlanItem(
    id: 'p1',
    title: 'Call with Amma',
    startTime: DateTime(2026, 10, 21, 19),
    endTime: DateTime(2026, 10, 21, 19, 30),
    people: const [_saba, _ancy],
  ),
);

final _bigDays = V3BigDaysWidgetData(
  planId: 'b1',
  title: 'Diwali',
  day: DateTime(2026, 11, 8),
  daysAway: 18,
);

const _savings =
    V3SavingsWidgetData(savedSoFar: 649000, savedThisMonth: 19000);

const _mood =
    V3MoodWidgetData(viewer: _saba, partner: _ancy, partnerLevel: 4);

final _docs = V3DocumentsWidgetData(
  papers: 3,
  dueSoon: 2,
  nextName: 'Car insurance',
  nextDate: DateTime.utc(2026, 11, 22),
  nextDaysLeft: 32,
  nextVerbCaps: 'RENEWS',
);

final _routines = buildRoutinesWidgetData(
  hasRoutines: true,
  left: const [
    V3RoutineToday(
      routineEventId: 'r1',
      title: "Lyla and Cabo's dinner",
      startMinute: 18 * 60 + 35,
      owner: V3TimeOwner.partner,
    ),
  ],
  doneToday: 0,
  nowMinute: 18 * 60 + 30,
  viewer: _saba,
  partner: _ancy,
  partnerName: 'Ancy',
);

const _free = V3FreeTogetherWidgetData(
  hasCalendar: true,
  windowsToday: [60, 30, 45],
  startMinute: 19 * 60,
  endMinute: 20 * 60,
  weekMinutes: 23 * 60 + 20,
);

final _bills = V3BillsWidgetData(
  state: V3BillsState.toPay,
  leftAmount: 3600,
  totalMonthAmount: 145907,
  monthName: 'October',
  dueDate: DateTime(2026, 10, 22),
);

V3HomeData _homeData({bool editing = false}) => V3HomeData(
      viewer: _saba,
      partner: _ancy,
      headline: ('Free at 7:30.', 'Movie night?'),
      spent: const V3SpentWidgetData(spent: 38400, budget: 50000),
      bills: _bills,
      nextPlan: _plan,
      habit: _habit,
      todo: const V3TodoWidgetData(openCount: 0, items: <V3TodoItemEntry>[]),
      photo: const V3HomePhotoState(),
      bigDays: _bigDays,
      goals: _goals,
      savings: _savings,
      moneyLeft: const V3MoneyLeftWidgetData(
        left: 207363,
        hasIncome: true,
        expenses: 323637,
        saved: 19000,
        daysToPayday: 11,
      ),
      mood: _mood,
      documents: _docs,
      routines: _routines,
      freeTogether: _free,
      isEditing: editing,
    );

const _everyWidget = <HomeWidgetKind>[
  HomeWidgetKind.moneyLeft,
  HomeWidgetKind.spent,
  HomeWidgetKind.bills,
  HomeWidgetKind.nextPlan,
  HomeWidgetKind.habit,
  HomeWidgetKind.photo,
  HomeWidgetKind.bigDays,
  HomeWidgetKind.goal,
  HomeWidgetKind.todo,
  HomeWidgetKind.loanFree,
  HomeWidgetKind.savings,
  HomeWidgetKind.mood,
  HomeWidgetKind.documents,
  HomeWidgetKind.routines,
  HomeWidgetKind.freeTogether,
];

/// Each widget: its caps words, the icon before it (null: the 18 icon sits
/// top right, per its frame), the top-right icon, and how to build it.
typedef _W = ({
  String name,
  String caps,
  V3IconKey? lead,
  V3IconKey? topRight,
  String semantics,
  Widget Function() build,
});

final _widgets = <_W>[
  (
    name: 'next_plan',
    caps: 'NEXT PLAN',
    lead: V3IconKey.calendar,
    topRight: null,
    semantics: 'Next plan',
    build: () => V3NextPlanWidget(data: _plan),
  ),
  (
    name: 'savings',
    caps: 'SAVINGS',
    lead: V3IconKey.savings,
    topRight: null,
    semantics: 'Savings',
    build: () => V3SavingsWidget(data: _savings, onTap: () {}),
  ),
  (
    name: 'big_days',
    caps: 'BIG DAYS',
    lead: V3IconKey.gift,
    topRight: null,
    semantics: 'Big days',
    build: () => V3BigDaysWidget(data: _bigDays, onTap: () {}),
  ),
  (
    name: 'bills',
    caps: 'BILLS',
    lead: V3IconKey.receipt,
    topRight: null,
    semantics: 'Bills',
    build: () => V3BillsWidget(data: _bills),
  ),
  (
    name: 'routines',
    caps: 'ROUTINES',
    lead: V3IconKey.repeat,
    topRight: null,
    semantics: 'Routines',
    build: () => V3RoutinesWidget(data: _routines, onTap: () {}),
  ),
  (
    name: 'mood',
    caps: 'MOOD',
    lead: null,
    topRight: V3IconKey.smile,
    semantics: 'Mood',
    build: () => V3MoodWidget(data: _mood, onTap: () {}),
  ),
  (
    name: 'documents',
    caps: 'DOCUMENTS',
    lead: null,
    topRight: V3IconKey.doc,
    semantics: 'Documents',
    build: () => V3DocumentsWidget(data: _docs, onTap: () {}),
  ),
  (
    name: 'free_together',
    caps: 'FREE TOGETHER',
    lead: null,
    topRight: V3IconKey.clock,
    semantics: 'Free together',
    build: () => V3FreeTogetherWidget(data: _free, onTap: () {}),
  ),
  (
    name: 'habits',
    caps: 'HABITS',
    lead: V3IconKey.flame,
    topRight: null,
    semantics: 'Read before bed',
    build: () => V3HabitWidget(data: _habit),
  ),
  (
    name: 'goals',
    caps: 'GOALS',
    lead: V3IconKey.flag,
    topRight: null,
    semantics: 'Amma & Appa’s gift',
    build: () => V3GoalWidget(data: _goals),
  ),
];

Future<void> _pumpWidgetAt(
  WidgetTester tester,
  Widget child, {
  double width = 171,
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(393, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    child: MaterialApp(
      theme: buildV3GoldenTheme(),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(393, 900),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(
          backgroundColor: V3Colors.bg,
          body: SingleChildScrollView(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: width, child: child),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('V3.13e — one burnt + per screen', () {
    for (final c in _pages) {
      testWidgets('${c.name}: the page + is ink, the nav + is burnt', (tester) async {
        final semantics = tester.ensureSemantics();
        await v3ScreenGoldenMatrix(
          tester,
          'v3_13e_${c.name}',
          c.page,
          widths: const [Size(393, 852)],
          textScales: const [1.0],
          overrides: c.overrides(),
          clock: Clock.fixed(c.now),
          onCapture: (tester, path, size, scale) async {
            await _expectOneBurntPlus(tester, pagePluses: c.pluses);
            if (_headerGoldens.contains(c.name)) {
              await expectLater(
                  find.byType(MaterialApp), matchesGoldenFile(path));
            }
          },
        );
        semantics.dispose();
      });
    }

    testWidgets('Bills opened from Home (no nav): the + is ink as well',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_13e_bills_no_nav',
        const V3BillsPage(hasBottomNav: false),
        widths: const [Size(393, 852)],
        textScales: const [1.0],
        overrides: V3CommitmentFixtures.today().providerOverrides(),
        clock: Clock.fixed(V3CommitmentFixtures.today().now),
        onCapture: (tester, path, size, scale) async {
          await _expectOneBurntPlus(tester, pagePluses: 1, navShown: false);
        },
      );
      semantics.dispose();
    });

    for (final (name, n) in [('empty', 0), ('full', 12)]) {
      testWidgets('Home photos ($name): the + is ink, ghost when full',
          (tester) async {
        final semantics = tester.ensureSemantics();
        await v3ScreenGoldenMatrix(
          tester,
          'v3_13e_home_photos_$name',
          const V3HomePhotosPage(),
          widths: const [Size(393, 852)],
          textScales: const [1.0],
          overrides: [
            fixedHomePhotosOverride(
                fixedHomePhotos(n, image: MemoryImage(kTinyPng))),
          ],
          clock: Clock.fixed(_now),
          onCapture: (tester, path, size, scale) async {
            final p = await _capture(tester);
            final add = tester.getRect(find.byKey(V3HomePhotosPage.addKey));
            expect(_count(p, add, V3Colors.burnt), 0);
            expect(
              _count(p, add, n == 0 ? V3Colors.ink : V3Colors.ghost, tol: 12),
              greaterThan(8),
            );
          },
        );
        semantics.dispose();
      });
    }

    testWidgets('the shared header + is ink; the nav Add circle is burnt',
        (tester) async {
      final plus = V3HeaderIconButton.add(onTap: () {});
      expect(plus.foregroundColor, V3Colors.ink);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: V3Nav(
              selected: V3NavPlace.money, onSelect: (_) {}, onAdd: () {}),
        ),
      ));
      final p = await _capture(tester);
      expect(
        _count(p, tester.getRect(find.byKey(V3Nav.addKey)), V3Colors.burnt,
            tol: 8),
        greaterThan(200),
      );
    });

    testWidgets('primary buttons with words stay burnt', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(child: V3Button.primary(label: 'Save', onPressed: () {})),
        ),
      ));
      final p = await _capture(tester);
      expect(_count(p, tester.getRect(find.byType(V3Button)), V3Colors.burnt,
              tol: 8),
          greaterThan(500));
    });
  });

  group('V3.13e — caps widget titles', () {
    for (final w in _widgets) {
      testWidgets('${w.name}: ${w.caps} in widgetCaps, graphite, icon',
          (tester) async {
        final semantics = tester.ensureSemantics();
        await _pumpWidgetAt(tester, w.build(), width: 353);
        final label = find.byType(V3WidgetCapsLabel);
        expect(label, findsOneWidget);
        final text = find.descendant(of: label, matching: find.byType(Text));
        final t = tester.widget<Text>(text);
        expect(t.data, w.caps);
        final style = t.style!;
        expect(style.fontFamily, 'Urbanist');
        expect(style.fontSize, V3Text.widgetCaps.fontSize);
        expect(style.fontWeight, FontWeight.w700);
        expect(style.letterSpacing,
            closeTo(0.08 * V3Text.widgetCaps.fontSize!, 0.01));
        // The Bills To pay card is burnt, its label white (V3.13f).
        expect(style.color,
            w.name == 'bills' ? V3Colors.paper : V3Colors.graphite);

        final icons =
            find.descendant(of: label, matching: find.byType(V3Icon));
        if (w.lead == null) {
          expect(icons, findsNothing);
        } else {
          final i = tester.widget<V3Icon>(icons);
          expect(i.icon, w.lead);
          expect(i.size, V3Size.linkArrow);
          expect(tester.getRect(icons).right,
              lessThanOrEqualTo(tester.getRect(text).left));
        }
        if (w.topRight != null) {
          final top = find.byWidgetPredicate(
              (x) => x is V3Icon && x.icon == w.topRight);
          expect(tester.widget<V3Icon>(top).size, 18);
        }
        // The screen reader reads the title as words, not letters.
        expect(find.bySemanticsLabel(RegExp(w.caps)), findsNothing);
        expect(find.bySemanticsLabel(RegExp(RegExp.escape(w.semantics))),
            findsWidgets);
        semantics.dispose();
      });

      for (final scale in const [1.0, 2.0]) {
        // Next plan and Goals are wide widgets (never 171): they are checked
        // at their narrowest real width, the card on a 320 phone.
        final wide = w.name == 'next_plan' || w.name == 'goals';
        testWidgets(
            '${w.name} at ${wide ? 280 : 171} wide, ${scale}x text: nothing clips',
            (tester) async {
          await _pumpWidgetAt(tester, w.build(),
              width: wide ? 280 : 171, scale: scale);
          expect(tester.takeException(), isNull);
          final label = find.byType(V3WidgetCapsLabel);
          final text =
              find.descendant(of: label, matching: find.byType(Text));
          final card = tester.getRect(find.byType(SizedBox).first);
          final r = tester.getRect(text);
          expect(r.right, lessThanOrEqualTo(card.right + 0.5));
          final icons =
              find.descendant(of: label, matching: find.byType(V3Icon));
          if (icons.evaluate().isNotEmpty) {
            expect(tester.getRect(icons).right, lessThanOrEqualTo(r.left));
          }
          // Every word of the title is laid out (wraps, never cut).
          final para = tester.renderObject<RenderParagraph>(text);
          expect(para.didExceedMaxLines, isFalse);
        });
      }
    }

    for (final t in const ['Next plan', 'Free together']) {
      testWidgets('the $t label alone at 171, 2x text wraps, no clip',
          (tester) async {
        await _pumpWidgetAt(
          tester,
          V3WidgetCapsLabel(title: t, icon: V3IconKey.calendar),
          scale: 2,
        );
        expect(tester.takeException(), isNull);
        final text = find.byType(Text);
        expect(tester.getRect(text).right, lessThanOrEqualTo(171));
        expect(tester.getRect(find.byType(V3Icon)).right,
            lessThanOrEqualTo(tester.getRect(text).left));
      });
    }

    testWidgets("Big days' second gift is hidden", (tester) async {
      await _pumpWidgetAt(tester, V3BigDaysWidget(data: _bigDays, onTap: () {}));
      final gifts = find.byWidgetPredicate(
          (x) => x is V3Icon && x.icon == V3IconKey.gift);
      expect(gifts, findsOneWidget);
      expect(tester.widget<V3Icon>(gifts).size, V3Size.linkArrow);
    });

    testWidgets('Habits and Goal labels (NO-FRAME)', (tester) async {
      await _pumpWidgetAt(tester, V3HabitWidget(data: _habit), width: 171);
      expect(find.byKey(V3HabitWidget.labelKey), findsOneWidget);
      await _pumpWidgetAt(tester, V3GoalWidget(data: _goals), width: 353);
      expect(find.byKey(V3GoalWidget.labelKey), findsOneWidget);
    });

    testWidgets('Add a widget names stay as they are (not caps)', (tester) async {
      for (final k in _everyWidget) {
        final n = HomeWidgetRegistry.specFor(k).displayName;
        expect(n, isNot(n.toUpperCase()), reason: k.name);
      }
    });
  });

  group('V3.13e — goldens', () {
    const card171 = <Size>[Size(171, 168)];
    for (final w in _widgets) {
      if (w.name == 'next_plan' || w.name == 'goals') continue; // wide widgets
      testWidgets('${w.name} at 171', (tester) async {
        await v3AtomGoldenMatrix(
          tester,
          'v3_13e_widget_${w.name}',
          w.build,
          widths: w.name == 'habits' ? const [Size(171, 380)] : card171,
          padding: EdgeInsets.zero,
          constrainMaxWidth: false,
          clock: Clock.fixed(_now),
        );
      });
    }

    testWidgets('Home with every widget at 393', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_13e_home_every_widget',
        () => V3HomeGrid(data: _homeData(), order: _everyWidget),
        widths: const [Size(393, 852)],
        height: 2000,
        clock: Clock.fixed(_now),
      );
    });

    testWidgets('Edit Home at 393', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_13e_home_edit',
        () => V3HomeGrid(
          data: _homeData(editing: true),
          order: _everyWidget,
          isEditing: true,
        ),
        widths: const [Size(393, 852)],
        height: 2100,
        clock: Clock.fixed(_now),
      );
    });

    testWidgets('Add a widget at 393', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_13e_add_a_widget',
        () => V3Sheet(
          onDismiss: () {},
          child: V3AddWidgetSheet(
            data: _homeData(),
            addableKinds: const [
              HomeWidgetKind.nextPlan,
              HomeWidgetKind.savings,
              HomeWidgetKind.bigDays,
              HomeWidgetKind.habit,
              HomeWidgetKind.goal,
            ],
            onAddWidget: (_) {},
          ),
        ),
        widths: const [Size(393, 852)],
        height: 852,
        clock: Clock.fixed(_now),
      );
    });
  });
}
