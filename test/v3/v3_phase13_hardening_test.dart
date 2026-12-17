// V3.13h item 2: Phase 13 accessibility. On every element Phase 13 added or
// changed (the back arrow beside the title on every page, the month menu,
// the Which day? picker, the round + buttons, the caps widget titles, the
// Delete links with their bin, the burnt Bills widget, the Habits tile, Big
// days, the week lists and the waiting card):
// - the screen reader's names and order: Back, then the title, then the
//   page's controls; each widget one named button that reads words, not caps;
// - at 320 by 568 with 200 percent text nothing overflows and every tap
//   target is at least 44 by 44;
// - with Reduce Motion the month menu fades in place with no rise;
// - no state is told by colour alone.
// The guideline audit and the 1.3x / 2.0x clip guard run on the same surfaces
// through `test/a11y/` and `test/golden/text_scale_52_golden_test.dart`
// (`v3_phase13_a11y_surfaces.dart`).
import 'dart:ui' show Tristate;

import 'package:clock/clock.dart';
import 'package:cove/v3/home/widgets/bills_widget.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_fixtures.dart';
import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase13_a11y_surfaces.dart';
import '../golden/v3_spends_search_filter_month_picker_golden_test.dart' show buildFiveMonthMenuFixture;

const _bar = ['Home', 'Money', 'Time', 'More', 'Add'];

/// Pages with the one back arrow beside the title (change 14, 72, 45), and
/// what follows the title, in order.
const Map<String, List<String>> _headers = {
  'v3_bills_page': ['Back', 'Bills', '₹1,45,907 a month', 'Add a bill'],
  'v3_loans_page': ['Back', 'Loans', 'Add a loan'],
  'v3_savings_goals_tab': ['Back', 'Savings', '3 goals', 'Add a saving'],
  'v3_income_page': ['Back', 'Income', 'Add income'],
  'v3_spends_page': ['Back', 'Spends', 'Month, October, menu', 'Search spends'],
  'v3_routines_page': ['Back', 'Routines', 'Jobs at home.', 'Add a routine'],
  'v3_habits_page': ['Back', 'Habits', '4 habits', 'View, Saba', 'Add a habit'],
  'v3_todo_general': ['Back', 'To-do', '4 open', 'Add a to-do'],
  'v3_mood_page': ['Back', 'Mood', 'Wed 21 Oct', 'View, Together'],
  'v3_documents_page': ['Back', 'Documents', '17 documents', 'Add a document'],
  'v3_accounts_and_cards_page': ['Back', 'Accounts', 'Add account'],
  'v3_categories_page': ['Back', 'Categories', '10 for spends and bills'],
  'v3_all_loans_page': ['Back', 'All loans'],
  'v3_close_early_page': ['Back', 'Close early', 'Tick what you could pay off.'],
  'v3_rest_days_page': ['Back', 'One miss is fine'],
  'v3_mood_insights': ['Back', 'Mood', 'Wed 21 Oct', 'View, Together'],
};

/// The round + of each page, and its name (V3.13e: ink on white).
const Map<String, String> _plus = {
  'v3_bills_page': 'Add a bill',
  'v3_loans_page': 'Add a loan',
  'v3_savings_goals_tab': 'Add a saving',
  'v3_income_page': 'Add income',
  'v3_routines_page': 'Add a routine',
  'v3_habits_page': 'Add a habit',
  'v3_todo_general': 'Add a to-do',
  'v3_documents_page': 'Add a document',
  'v3_accounts_and_cards_page': 'Add account',
};

/// The other Phase 13 surfaces and what they read, in order.
const Map<String, List<String>> _order = {
  'v3_spends_month_menu_open': [
    'Pick a month', 'October, Now, runs out 27 October, ₹38,420', 'September, ₹3,820 under budget, ₹46,180',
    'August, ₹1,200 over budget, ₹51,200', 'July', 'June', 'Past months open their report.', 'Close month menu',
  ],
  'v3_money_month_menu_open': ['Pick a month', 'October, Now', 'September', 'Past months open their report.'],
  'v3_home_every_widget_p13': [
    'Money left, ₹2,07,363', 'Spent ₹38.4K', 'Bills: ₹3.6K left of ₹1.46L', 'Next plan: Call with Amma',
    'Habit: Read before bed', 'Photo:', 'Big days: Diwali', 'Amma & Appa’s gift: ₹27,500', 'To-do: 0 open',
    'Savings: ₹6.49L', 'Mood:', 'Documents:', 'Routines:', 'Free together:',
  ],
  'v3_bills_widget_to_pay_171': ['Bills: ₹3.6K left of ₹1.46L this month, Bill due 22 Oct.'],
  'v3_habit_widget_171': ['Habit: Read before bed, day 17 streak'],
  'v3_big_days_long_171': ["Big days: Amma and Appa's wedding anniversary dinner, Sun 8 Nov, in 18 days."],
  'v3_delete_link_p13': ['Delete this loan'],
  'v3_waiting_card_p13': ['Waiting for Ancy. It goes on both calendars once Ancy says yes.'],
  'v3_calendar_week_last': ['12 Oct to 18 Oct', 'View, Together', 'Day', 'Week', 'Month', 'THE WEEK GONE', 'Last week', 'Next week'],
  'v3_calendar_week_next': ['26 Oct to 1 Nov', 'View, Together', 'Day', 'Week', 'Month', 'THE WEEK AHEAD', 'Last week', 'Next week'],
};

Map<String, A11ySurface>? _cache;
A11ySurface _surface(String id) {
  _cache ??= {
    for (final s in [...buildScreenA11ySurfaces(), ...buildSheetA11ySurfaces(), ...buildAddFlowA11ySurfaces()]) s.id: s,
  };
  final s = _cache![id];
  if (s == null) throw StateError('no surface $id');
  return s;
}

Future<void> _pump(
  WidgetTester tester,
  A11ySurface surface, {
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  await ensureA11yFontsLoaded();
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await withClock(surface.clock ?? kDefaultGoldenClock, () async {
    final child = surface.build();
    await tester.pumpWidget(
      ProviderScope(
        overrides: surface.overrides(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: surface.themeOverride,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: true),
            child: child!,
          ),
          home: surface.wrap != null ? surface.wrap!(child) : child,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (surface.afterPump != null) await surface.afterPump!(tester);
  });
}

List<SemanticsNode> _nodes(WidgetTester tester) => [
  for (final n in tester.semantics.simulatedAccessibilityTraversal())
    if (n.label.isNotEmpty || n.value.isNotEmpty) n,
];

List<String> _readingOrder(WidgetTester tester) => [
  for (final n in _nodes(tester)) (n.label.isEmpty ? n.value : n.label).replaceAll('\n', ' '),
];

void _expectInOrder(List<String> order, List<String> expected) {
  var at = 0;
  for (final e in expected) {
    final i = order.indexWhere((l) => l.startsWith(e), at);
    expect(i, greaterThanOrEqualTo(0), reason: '"$e" missing or out of order in:\n${order.join('\n')}');
    at = i + 1;
  }
}

SemanticsData _data(WidgetTester tester, String label) => _nodes(tester)
    .firstWhere((n) => n.label == label, orElse: () => throw StateError('no "$label" in ${_readingOrder(tester)}'))
    .getSemanticsData();

const _min44 = MinimumTapTargetGuideline(size: Size(44, 44), link: 'https://m3.material.io/foundations/designing/structure');

Widget _plain(Widget child, {double width = 393, bool reduceMotion = false}) => MaterialApp(
  theme: buildV3GoldenTheme(),
  builder: (context, c) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion), child: c!),
  home: Scaffold(
    backgroundColor: V3Colors.bg,
    body: SingleChildScrollView(
      child: Align(alignment: Alignment.topLeft, child: SizedBox(width: width, child: child)),
    ),
  ),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('Screen reader: Back, then the title, on every page', () {
    for (final e in _headers.entries) {
      testWidgets(e.key, (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _surface(e.key));
        final order = _readingOrder(tester);
        _expectInOrder(order, e.value);
        // The arrow is the first stop, read once, a 48 button; the title is a
        // heading right after it.
        expect(order.first, 'Back');
        expect(order.where((l) => l == 'Back'), hasLength(1));
        final back = _data(tester, 'Back');
        expect(back.flagsCollection.isButton, isTrue);
        expect(back.hasAction(SemanticsAction.tap), isTrue);
        final title = _nodes(tester)[1].getSemanticsData();
        expect(title.flagsCollection.isHeader, isTrue, reason: '${e.key}: the title is a heading');
        expect(title.label, e.value[1]);
        final rect = tester.getRect(find.bySemanticsLabel('Back'));
        expect(rect.width, greaterThanOrEqualTo(44));
        expect(rect.height, greaterThanOrEqualTo(44));
        handle.dispose();
      });
    }
  });

  group('Screen reader: the round + on each page is a named button', () {
    for (final e in _plus.entries) {
      testWidgets(e.key, (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _surface(e.key));
        final d = _data(tester, e.value);
        expect(d.flagsCollection.isButton, isTrue);
        expect(d.hasAction(SemanticsAction.tap), isTrue);
        expect(_readingOrder(tester).where((l) => l == e.value), hasLength(1));
        handle.dispose();
      });
    }

    testWidgets('the bar\'s + reads "Add" once, after the tabs', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_bills_page'));
      _expectInOrder(_readingOrder(tester), _bar);
      expect(_readingOrder(tester).where((l) => l == 'Add'), hasLength(1));
      handle.dispose();
    });
  });

  group('Screen reader: the other Phase 13 elements', () {
    for (final e in _order.entries) {
      testWidgets(e.key, (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _surface(e.key));
        _expectInOrder(_readingOrder(tester), e.value);
        handle.dispose();
      });
    }

    testWidgets('month pill: "Month, October, menu", a button with an expanded state', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_spends_page'));
      final closed = _data(tester, 'Month, October, menu');
      expect(closed.flagsCollection.isButton, isTrue);
      expect(closed.flagsCollection.isExpanded, Tristate.isFalse);
      handle.dispose();
    });

    testWidgets('month menu: the current month is selected; the rows are buttons; the page under it is not read', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_spends_month_menu_open'));
      final now = _data(tester, 'October, Now, runs out 27 October, ₹38,420');
      expect(now.flagsCollection.isSelected, Tristate.isTrue);
      expect(_data(tester, 'September, ₹3,820 under budget, ₹46,180').flagsCollection.isButton, isTrue);
      expect(_readingOrder(tester).where((l) => l.startsWith('Spent in October')), isEmpty);
      handle.dispose();
    });

    testWidgets('Which day? picker: the title, then seven days as "Monday 19 October", one selected', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_spend_when_picker_sheet'));
      final order = _readingOrder(tester);
      final days = order.where((l) => RegExp(r'^(Mon|Tues|Wednes|Thurs|Fri|Satur|Sun)day \d+ \w+$').hasMatch(l)).toList();
      expect(days, hasLength(7), reason: order.join('\n'));
      _expectInOrder(order, ['Which day?', days.first, days.last, 'Done']);
      final selected = [
        for (final n in _nodes(tester))
          if (days.contains(n.label) && n.getSemanticsData().flagsCollection.isSelected == Tristate.isTrue) n.label,
      ];
      expect(selected, hasLength(1));
      handle.dispose();
    });

    testWidgets('widget titles: caps words are not read; each widget is one button named in words', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_home_every_widget_p13'));
      final order = _readingOrder(tester);
      for (final caps in ['BILLS', 'NEXT PLAN', 'HABITS', 'BIG DAYS', 'GOALS', 'SAVINGS', 'MOOD', 'DOCUMENTS', 'ROUTINES', 'FREE TOGETHER']) {
        expect(order.where((l) => l.contains(caps)), isEmpty, reason: caps);
      }
      for (final n in _nodes(tester)) {
        expect(n.getSemanticsData().flagsCollection.isButton, isTrue, reason: n.label);
      }
      handle.dispose();
    });

    testWidgets('Delete link: one button, the words only (the bin is not read)', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_delete_link_p13'));
      expect(_readingOrder(tester), ['Delete this loan']);
      final d = _data(tester, 'Delete this loan');
      expect(d.flagsCollection.isButton, isTrue);
      expect(d.hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });

    testWidgets('every edit sheet Delete link reads its words once', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_loan_sheet_edit_loan'));
      await tester.scrollUntilVisible(find.byType(V3DeleteLink), 300, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      expect(_readingOrder(tester).where((l) => l.startsWith('Delete this loan')), hasLength(1));
      handle.dispose();
    });
  });

  group('320 by 568 at 200 percent text', () {
    const small = Size(320, 568);
    for (final id in <String>{..._headers.keys, ..._order.keys, 'v3_spend_when_picker_sheet', 'v3_spend_when_older_date_sheet', 'v3_edit_spend_sheet'}) {
      testWidgets('$id: no overflow, targets 44 by 44', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, _surface(id), size: small, textScale: 2.0);
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(_min44));
        // The back arrow stays on screen and first.
        if (_headers.containsKey(id)) {
          final back = tester.getRect(find.bySemanticsLabel('Back'));
          expect(back.top, greaterThanOrEqualTo(0));
          expect(back.left, greaterThanOrEqualTo(0));
        }
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }
  });

  group('Reduce Motion: the month menu', () {
    Future<Rect> openAndMeasure(WidgetTester tester, {required bool reduceMotion}) async {
      final f = buildFiveMonthMenuFixture();
      await ensureA11yFontsLoaded();
      tester.view
        ..physicalSize = const Size(393, 852)
        ..devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      Rect first = Rect.zero;
      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(ProviderScope(
          overrides: f.providerOverrides(),
          child: MaterialApp(
            theme: buildV3GoldenTheme(),
            builder: (context, c) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion), child: c!),
            home: const V3SpendsPage(),
          ),
        ));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3SpendsPage.monthPillKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        first = tester.getRect(find.byKey(V3MonthMenu.menuKey));
        await tester.pumpAndSettle();
      });
      return first;
    }

    testWidgets('with Reduce Motion the menu is in its final place from the first frame (no movement)', (tester) async {
      final first = await openAndMeasure(tester, reduceMotion: true);
      final settled = tester.getRect(find.byKey(V3MonthMenu.menuKey));
      expect(first.top, moreOrLessEquals(settled.top, epsilon: 0.01));
    });

    testWidgets('control: without Reduce Motion it moves into place', (tester) async {
      final first = await openAndMeasure(tester, reduceMotion: false);
      final settled = tester.getRect(find.byKey(V3MonthMenu.menuKey));
      expect((first.top - settled.top).abs(), greaterThan(1));
    });
  });

  group('Words, not colour', () {
    testWidgets('month menu: over and under budget are said in words', (tester) async {
      await _pump(tester, _surface('v3_spends_month_menu_open'));
      expect(find.textContaining('over budget', findRichText: true), findsWidgets);
      expect(find.textContaining('under budget', findRichText: true), findsWidgets);
    });

    testWidgets('burnt Bills: "left" and the day in words, not only the burnt card', (tester) async {
      await tester.pumpWidget(_plain(V3BillsWidget(data: kV3Phase13BillsToPay), width: 171));
      await tester.pumpAndSettle();
      expect(find.textContaining('left', findRichText: true), findsWidgets);
      expect(find.textContaining('22', findRichText: true), findsWidgets);
    });

    testWidgets('Delete link: the burnt bin always sits beside the words', (tester) async {
      await tester.pumpWidget(_plain(V3DeleteLink(label: 'Delete this loan', onPressed: () {})));
      await tester.pumpAndSettle();
      expect(find.text('Delete this loan'), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is V3Icon && w.icon == V3IconKey.trash), findsOneWidget);
    });

    testWidgets('the chosen day in Which day? is marked selected, not only by the ink tile', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _surface('v3_spend_when_picker_sheet'));
      expect(
        _nodes(tester).where((n) => n.getSemanticsData().flagsCollection.isSelected == Tristate.isTrue),
        hasLength(1),
      );
      handle.dispose();
    });
  });
}
