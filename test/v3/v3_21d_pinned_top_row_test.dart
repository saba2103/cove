// V3.21d: the top row (back, title, the row's own controls) stays put while
// a page scrolls, on every page except Home. One shared mechanism
// (V3PinnedHeaderSliver + V3Pinned); the sub-line scrolls away; a hairline
// shows only while content is under the row (PROPOSED 1, NO-FRAME).
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/income/v3_income_page.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_mood_golden_test.dart'
    show moodFrameEntries, moodGoldenOverrides;
import '../golden/v3_profile_golden_test.dart'
    show kProfileNow, profileActivityFixture, profileOverrides;
import '../golden/v3_todo_page_golden_test.dart' show todoGoldenOverrides;
import 'one_arrow_audit.dart';
import 'time/calendar_day_harness.dart';
import 'time/time_page_harness.dart';
import 'v3_15d_view_money_test.dart' show viewFixture;

typedef _Case = ({
  String name,
  String? title,
  Widget page,
  List<Override> Function() overrides,
  DateTime now,
});

final _more = V3MoreFixture.today();

final List<_Case> _cases = [
  // Title row, V3Scaffold (box body), sub-line at the margin, pill and +.
  (
    name: 'bills',
    title: 'Bills',
    page: const V3BillsPage(),
    overrides: () => V3CommitmentFixtures.today().providerOverrides(),
    now: V3CommitmentFixtures.today().now,
  ),
  (
    name: 'loans',
    title: 'Loans',
    page: const V3LoansPage(),
    overrides: () => V3CommitmentFixtures.today().providerOverrides(),
    now: V3CommitmentFixtures.today().now,
  ),
  (
    name: 'income',
    title: 'Income',
    page: const V3IncomePage(),
    overrides: () => V3IncomeFixtures.today().providerOverrides(),
    now: V3IncomeFixtures.today().now,
  ),
  // Title row, V3Scaffold.slivers, month pill and search.
  (
    name: 'spends',
    title: 'Spends',
    page: const V3SpendsPage(),
    overrides: () => V3SpendFixtures.today().providerOverrides(),
    now: V3SpendFixtures.today().now,
  ),
  (
    name: 'savings',
    title: 'Savings',
    page: const V3SavingsPage(),
    overrides: () => V3SavingsFixtures.today().providerOverrides(),
    now: V3SavingsFixtures.today().now,
  ),
  (
    name: 'accounts',
    title: 'Accounts',
    page: const V3AccountsAndCardsPage(),
    overrides: () => V3AccountFixtures.today().providerOverrides(),
    now: V3AccountFixtures.today().now,
  ),
  (
    name: 'todo',
    title: 'To-do',
    page: const V3TodoPage(),
    overrides: () => todoGoldenOverrides(_more),
    now: V3MoreFixture.now,
  ),
  (
    name: 'mood',
    title: 'Mood',
    page: const V3MoodPage(),
    overrides: () => moodGoldenOverrides(moodFrameEntries()),
    now: V3MoreFixture.now,
  ),
  // Settings pages (V3SettingsPageShell): box body with a +, and lazy.
  (
    name: 'categories',
    title: 'Categories',
    page: const V3CategoriesPage(),
    overrides: () => V3SpendFixtures.today().providerOverrides(),
    now: V3SpendFixtures.today().now,
  ),
  (
    name: 'activity',
    title: 'Activity',
    page: const V3ActivityPage(),
    overrides: () => [
      ...profileOverrides(),
      v3ActivityItemsProvider.overrideWith(
        (ref) => Stream.value(profileActivityFixture()),
      ),
    ],
    now: kProfileNow,
  ),
  // A bare back on its own row (V3DocumentsTopBar).
  (
    name: 'profile',
    title: null,
    page: const V3ProfilePage(),
    overrides: profileOverrides,
    now: kProfileNow,
  ),
  // Tab pages: title with its controls, no back.
  (
    name: 'money',
    title: 'Money',
    page: const V3MoneyPage(hasBottomNav: false),
    overrides: () => viewFixture().providerOverrides(),
    now: viewFixture().now,
  ),
  (
    name: 'calendar_day',
    title: null,
    page: const V3CalendarDayPage(hasBottomNav: false),
    overrides: () => calendarDayOverrides(
      sources: AsyncValue.data(V3TimeFixture.today().toSources()),
    ),
    now: kTimePageNow,
  ),
];

Finder get _host => find.byType(V3PinnedHeaderSliver);

RenderV3PinnedHeader _render(WidgetTester tester) =>
    tester.renderObject<RenderV3PinnedHeader>(_host);

/// The page's own (vertical) scroll position: the one the header sits in.
ScrollPosition _position(WidgetTester tester) => Scrollable.of(
      tester.element(find.descendant(of: _host, matching: find.byType(V3Pinned)).first),
    ).position;

List<Element> _activePins(WidgetTester tester) => [
      for (final e in find
          .descendant(of: _host, matching: find.byType(V3Pinned))
          .evaluate())
        if ((e.renderObject! as RenderV3Pinned).isActive) e,
    ];

Finder? _backFinder() {
  final a = find.descendant(of: _host, matching: find.byType(V3BackButton));
  if (a.evaluate().isNotEmpty) return a;
  final b = find.descendant(of: _host, matching: find.byType(V3SavingBackButton));
  if (b.evaluate().isNotEmpty) return b;
  return null;
}

/// Scrolls the page and checks the row did not move, is still tappable, is
/// drawn once, and the reading order still starts Back, title.
Future<void> _expectRowStays(WidgetTester tester, _Case c) async {
  expect(_host, findsOneWidget, reason: '${c.name}: one pinned header');
  expect(find.byType(V3PageHeader).evaluate().length, lessThanOrEqualTo(1),
      reason: '${c.name}: the row is not drawn twice');
  final render = _render(tester);
  expect(render.pinShift, 0.0);
  expect(render.showsHairline, isFalse,
      reason: '${c.name}: nothing under the row at the top');

  final pins = _activePins(tester);
  expect(pins, isNotEmpty, reason: '${c.name}: the row has pinned parts');
  final before = [for (final e in pins) tester.getRect(find.byElementPredicate((x) => x == e))];
  final titleFinder = c.title == null
      ? null
      : find.descendant(of: _host, matching: find.text(c.title!));
  final titleBefore = titleFinder == null ? null : tester.getRect(titleFinder.first);

  final pos = _position(tester);
  expect(pos.maxScrollExtent, greaterThan(0), reason: '${c.name} scrolls');
  pos.jumpTo(math.min(pos.maxScrollExtent, 400));
  await tester.pump();

  expect(render.pinShift, greaterThan(0), reason: '${c.name}: header slid');
  expect(render.showsHairline, isTrue,
      reason: '${c.name}: the hairline shows while content is under the row');
  for (var i = 0; i < pins.length; i++) {
    final now = tester.getRect(find.byElementPredicate((x) => x == pins[i]));
    expect(now, before[i], reason: '${c.name}: pinned part $i stayed put');
  }
  if (titleFinder != null) {
    expect(titleFinder, findsOneWidget, reason: '${c.name}: one title');
    expect(tester.getRect(titleFinder), titleBefore);
    expect(titleFinder.hitTestable(), findsOneWidget);
  }
  // Every control on the row still takes its tap where it is drawn.
  for (final e in pins) {
    final pin = find.byElementPredicate((x) => x == e);
    final controls = find.descendant(of: pin, matching: find.byType(InkWell));
    final n = controls.evaluate().length;
    expect(controls.hitTestable().evaluate().length, n,
        reason: '${c.name}: all $n controls in ${e.widget.runtimeType} tappable');
    if (n == 0) {
      // Words on the row (the title) are hit where they are drawn.
      final words = find.descendant(of: pin, matching: find.byType(RichText));
      expect(words.hitTestable().evaluate().length, words.evaluate().length,
          reason: '${c.name}: the row\'s words are on top');
    }
  }
  final back = _backFinder();
  if (back != null) {
    expect(back.hitTestable(), findsOneWidget,
        reason: '${c.name}: back still tappable');
  }
  if (back != null && c.title != null) {
    expectBackFirstInHeader(tester, c.title!);
  }
  // Back to the top: nothing differs from before.
  pos.jumpTo(0);
  await tester.pump();
  expect(render.showsHairline, isFalse);
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('every kind of page keeps its top row', () {
    for (final c in _cases) {
      testWidgets('${c.name} at 393', (tester) async {
        final semantics = tester.ensureSemantics();
        await v3ScreenGoldenMatrix(
          tester,
          'v3_21d_${c.name}',
          c.page,
          widths: const [Size(393, 600)],
          textScales: const [1.0],
          overrides: c.overrides(),
          clock: Clock.fixed(c.now),
          onCapture: (tester, path, size, scale) => _expectRowStays(tester, c),
        );
        semantics.dispose();
      });
    }
    for (final c in _cases.where((c) =>
        const {'bills', 'spends', 'categories', 'money', 'activity'}.contains(c.name))) {
      testWidgets('${c.name}: 200% text on 320 x 568', (tester) async {
        await v3ScreenGoldenMatrix(
          tester,
          'v3_21d_${c.name}',
          c.page,
          widths: const [Size(320, 568)],
          textScales: const [2.0],
          overrides: c.overrides(),
          clock: Clock.fixed(c.now),
          onCapture: (tester, path, size, scale) async {
            expect(tester.takeException(), isNull);
            final render = _render(tester);
            // The row never covers content at the top: it is part of the
            // header's own height.
            final header = tester.getRect(find.descendant(
                of: _host, matching: find.byType(Padding)).first);
            expect(render.pinnedExtent, lessThanOrEqualTo(header.height));
            expect(render.pinnedExtent, lessThan(size.height / 2),
                reason: 'the row leaves room for the page');
            await _expectRowStays(tester, c);
            expect(tester.takeException(), isNull);
          },
        );
      });
    }
  });

  testWidgets('Home has no pinned row', (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_21d_home',
      const V3ToastHost(child: V3Home()),
      widths: const [Size(393, 852)],
      textScales: const [1.0],
      overrides: [
        ...f.providerOverrides(),
        appDatabaseProvider.overrideWithValue(_StubAppDatabase()),
        v3TimeSourcesProvider.overrideWithValue(
          AsyncValue.data(V3TimeFixture.today().toSources()),
        ),
        v3TimePeopleProvider.overrideWithValue(kTimePagePeople),
      ],
      clock: Clock.fixed(f.now),
      onCapture: (tester, path, size, scale) async {
        expect(find.byType(V3Home), findsOneWidget);
        expect(find.byType(V3PinnedHeaderSliver), findsNothing);
      },
    );
  });

  group('the shared mechanism', () {
    testWidgets('back and the controls still work while scrolled',
        (tester) async {
      var adds = 0;
      await _pumpPage(tester, onAdd: () => adds++, push: true);
      final pos = _position(tester);
      pos.jumpTo(600);
      await tester.pump();
      expect(_render(tester).pinShift, greaterThan(0));
      await tester.tap(find.byKey(const ValueKey('add')));
      await tester.pump();
      expect(adds, 1);
      // A tap on the row does not reach the row of the list under it.
      final under = find.text('Row 0');
      expect(under.hitTestable(), findsNothing);
      await tester.tap(find.byType(V3BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(V3PinnedHeaderSliver), findsNothing,
          reason: 'back popped the page');
    });

    testWidgets('the sub-line scrolls away; the row keeps its height',
        (tester) async {
      await _pumpPage(tester);
      final render = _render(tester);
      final titleRect = tester.getRect(find.text('Things'));
      final subRect = tester.getRect(find.text('A short line'));
      expect(render.pinnedExtent, lessThan(subRect.bottom),
          reason: 'the sub-line is not part of the pinned row');
      _position(tester).jumpTo(200);
      await tester.pump();
      expect(tester.getRect(find.text('Things')), titleRect);
      expect(tester.getRect(find.text('A short line')).top,
          lessThan(subRect.top), reason: 'the sub-line slid up');
      expect(find.text('A short line').hitTestable(), findsNothing,
          reason: 'it is under the row');
    });

    testWidgets('scroll position survives a rebuild', (tester) async {
      final sub = ValueNotifier<String>('A short line');
      await _pumpPage(tester, sub: sub);
      _position(tester).jumpTo(321);
      await tester.pump();
      sub.value = 'Another line';
      await tester.pump();
      expect(_position(tester).pixels, 321);
      expect(_render(tester).pinShift, greaterThan(0));
    });

    testWidgets('scroll to an item puts it below the row, not under it',
        (tester) async {
      await _pumpPage(tester);
      final row = find.byKey(const ValueKey('row-30'));
      await tester.scrollUntilVisible(row, 200);
      // Back up so row 30 is well under the row, then reveal it at the top.
      _position(tester).jumpTo(_position(tester).pixels + 600);
      await tester.pump();
      await Scrollable.ensureVisible(tester.element(row));
      await tester.pump();
      expect(tester.getRect(row).top,
          greaterThanOrEqualTo(_render(tester).pinnedExtent - 0.5));
    });

    testWidgets('pull to refresh still runs', (tester) async {
      var refreshed = 0;
      await _pumpPage(tester, onRefresh: () async => refreshed++);
      await tester.fling(find.text('Row 1'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(refreshed, 1);
    });

    testWidgets('a focused field below shows above the keyboard, row kept',
        (tester) async {
      await _pumpPage(tester, field: true);
      final title = tester.getRect(find.text('Things'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      addTearDown(tester.view.resetViewInsets);
      await tester.showKeyboard(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('Things')), title,
          reason: 'the keyboard does not move the row');
      final field = tester.getRect(find.byType(TextField));
      expect(field.top, greaterThanOrEqualTo(_render(tester).pinnedExtent - 0.5));
    });

    testWidgets('320 wide: controls dropped under the title pin with it',
        (tester) async {
      await _pumpPage(tester, size: const Size(320, 568), textScale: 2.0);
      final render = _render(tester);
      final add = tester.getRect(find.byKey(const ValueKey('add')));
      expect(render.pinnedExtent, greaterThanOrEqualTo(add.bottom - 0.5));
      _position(tester).jumpTo(300);
      await tester.pump();
      expect(tester.getRect(find.byKey(const ValueKey('add'))), add);
      expect(find.byKey(const ValueKey('add')).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

Future<void> _pumpPage(
  WidgetTester tester, {
  VoidCallback? onAdd,
  bool push = false,
  ValueNotifier<String>? sub,
  RefreshCallback? onRefresh,
  bool field = false,
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final line = sub ?? ValueNotifier<String>('A short line');
  Widget page(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: line,
        builder: (context, text, _) => V3Scaffold(
          hasBottomNav: false,
          onRefresh: onRefresh,
          header: V3PageHeader(
            title: 'Things',
            subtitle: text,
            onBack: () => Navigator.of(context).maybePop(),
            trailing: V3HeaderIconButton.add(
              key: const ValueKey('add'),
              onTap: onAdd ?? () {},
            ),
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < 40; i++)
                SizedBox(
                  key: ValueKey('row-$i'),
                  height: 56,
                  child: Text('Row $i'),
                ),
              if (field) const TextField(),
            ],
          ),
        ),
      );
  await tester.pumpWidget(
    MaterialApp(
      theme: buildV3GoldenTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: push
          ? Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: page)),
                    child: const Text('Open'),
                  ),
                ),
              ),
            )
          : Builder(builder: page),
    ),
  );
  await tester.pumpAndSettle();
  if (push) {
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }
}

/// Home's layout reads the database; a stub keeps it on the default layout.
class _StubAppDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;

  @override
  Future<int> clearProfileActivityEvents() async => 0;

  @override
  Future<void> close() async {}
}
