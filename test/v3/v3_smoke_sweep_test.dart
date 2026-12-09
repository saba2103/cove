// V3.13g item 5 (PROPOSED, flagged in the report): a smoke sweep. On each
// tab and main page, with fixture data, tap every visible button-like thing,
// one at a time from the page's resting state, and check nothing throws and
// the page does not end on an error screen. Things that open the system
// (share, camera, file pickers) are skipped. What it finds is written to
// build/reports/V3.13g_smoke.txt; findings outside this phase's pages are
// listed in the report, not fixed here, and kept in [_known] so the sweep
// still guards against new ones.
import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/income/v3_income_page.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:cove/v3/money/v3_money_page.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/v3_more_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_bought/time_bought_words.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/v3_time_tab.dart';
import 'package:cove/v3/widgets/v3_dropdown_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_documents_golden_test.dart' show documentsGoldenOverrides;
import '../golden/v3_mood_golden_test.dart'
    show moodFrameEntries, moodGoldenOverrides;
import '../golden/v3_profile_golden_test.dart' show profileOverrides;
import '../golden/v3_todo_page_golden_test.dart' show todoGoldenOverrides;
import 'time/habits_harness.dart';
import 'time/routines_harness.dart';
import 'time/calendar_day_harness.dart';

class _StubAppDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;

  @override
  Future<int> clearProfileActivityEvents() async => 0;

  @override
  Future<void> close() async {}
}

typedef _Page = ({
  String name,
  Widget page,
  List<Override> Function() overrides,
  DateTime now,
});

final _more = V3MoreFixture.today();

final _pages = <_Page>[
  (
    name: 'Home',
    page: const V3Home(),
    overrides: () => [
      ...V3SavingsFixtures.today().providerOverrides(),
      appDatabaseProvider.overrideWithValue(_StubAppDatabase()),
    ],
    now: V3SavingsFixtures.today().now,
  ),
  (
    name: 'Money',
    page: const V3MoneyPage(),
    overrides: () => V3MoneyFixtures.today().providerOverrides(),
    now: V3MoneyFixtures.today().now,
  ),
  (
    name: 'Spends',
    page: const V3SpendsPage(),
    overrides: () => V3SpendFixtures.today().providerOverrides(),
    now: V3SpendFixtures.today().now,
  ),
  (
    name: 'Bills',
    page: const V3BillsPage(),
    overrides: () => V3CommitmentFixtures.today().providerOverrides(),
    now: V3CommitmentFixtures.today().now,
  ),
  (
    name: 'Loans',
    page: const V3LoansPage(),
    overrides: () => V3CommitmentFixtures.today().providerOverrides(),
    now: V3CommitmentFixtures.today().now,
  ),
  (
    name: 'Savings',
    page: const V3SavingsPage(),
    overrides: () => V3SavingsFixtures.today().providerOverrides(),
    now: V3SavingsFixtures.today().now,
  ),
  (
    name: 'Income',
    page: const V3IncomePage(),
    overrides: () => V3IncomeFixtures.today().providerOverrides(),
    now: V3IncomeFixtures.today().now,
  ),
  (
    name: 'Time',
    page: const V3TimeTab(),
    overrides: () => calendarDayOverrides(),
    now: V3TimeFixture.now,
  ),
  (
    name: 'Routines',
    page: const V3RoutinesPage(),
    overrides: () => routinesOverrides(
      timeBought: timeBoughtFromRows(V3TimeFixture.today().bills),
    ),
    now: V3TimeFixture.now,
  ),
  (
    name: 'Habits',
    page: const V3HabitsPage(),
    overrides: () => habitsOverrides(),
    now: V3TimeFixture.now,
  ),
  (
    name: 'To-do',
    page: const V3TodoPage(),
    overrides: () => todoGoldenOverrides(_more),
    now: V3MoreFixture.now,
  ),
  (
    name: 'Mood',
    page: const V3MoodPage(),
    overrides: () => moodGoldenOverrides(moodFrameEntries()),
    now: V3MoreFixture.now,
  ),
  (
    name: 'More',
    page: const V3MorePage(),
    overrides: () => [
      ...V3AccountFixtures.today().providerOverrides(),
      v3MoreShowUnshippedProvider.overrideWithValue(true),
      v3DocumentsAccessProvider.overrideWithValue(V3DocumentsAccess.available),
      activeHomeAllListItemsProvider.overrideWithValue(
        AsyncData<List<LocalListItem>>(_more.items),
      ),
      v3MoreMoodEntriesProvider.overrideWithValue(
        AsyncData<List<LocalMoodEntry>>(_more.moodEntries),
      ),
      v3MorePapersProvider.overrideWithValue(
        AsyncData<List<LocalPaper>>(_more.papers),
      ),
    ],
    now: V3MoreFixture.now,
  ),
  (
    name: 'Documents',
    page: const V3DocumentsPage(),
    overrides: () => documentsGoldenOverrides(_more),
    now: V3MoreFixture.now,
  ),
  (
    name: 'Accounts and cards',
    page: const V3AccountsAndCardsPage(),
    overrides: () => V3AccountFixtures.today().providerOverrides(),
    now: V3AccountFixtures.today().now,
  ),
  (
    name: 'Profile',
    page: const V3ProfilePage(),
    overrides: () => profileOverrides(),
    now: V3MoreFixture.now,
  ),
  (
    name: 'Categories',
    page: const V3CategoriesPage(),
    overrides: () => V3SpendFixtures.today().providerOverrides(),
    now: V3SpendFixtures.today().now,
  ),
  (
    name: 'All loans',
    page: const V3AllLoansPage(),
    overrides: () => V3CommitmentFixtures.today().providerOverrides(),
    now: V3CommitmentFixtures.today().now,
  ),
];

/// Labels that open the system (share sheet, camera, file pickers).
final RegExp _system = RegExp(
  r'share|camera|photo|picture|scan|upload|choose a file|from files|'
  r'export|download|open in|call|email',
  caseSensitive: false,
);

/// Findings known on the day the sweep was added (page: label: error head).
/// Listed in build/reports/V3.13g.md; a new finding fails the sweep.
const Set<String> _known = {};

const int _maxTapsPerPage = 80;

bool _tappable(Widget w) =>
    (w is InkWell && w.onTap != null) ||
    (w is GestureDetector && w.onTap != null) ||
    (w is InkResponse && w.onTap != null);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

String _labelOf(WidgetTester tester, Finder f) {
  final texts = find.descendant(of: f, matching: find.byType(Text));
  final words = <String>[];
  for (final e in texts.evaluate().take(3)) {
    final t = e.widget as Text;
    words.add(t.data ?? t.textSpan?.toPlainText() ?? '');
  }
  if (words.isEmpty) {
    final s = tester.getSemantics(f);
    if (s.label.isNotEmpty) words.add(s.label);
  }
  return words.join(' ').replaceAll('\n', ' ').trim();
}

Future<void> _pump(WidgetTester tester, _Page p, Size size) async {
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: p.overrides(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        home: MediaQuery(
          data: MediaQueryData(size: size, disableAnimations: true),
          child: p.page,
        ),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  final found = <String>[];
  final gaps = <String>{};
  var tapped = 0;
  var skipped = 0;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDownAll(() {
    final out = File('build/reports/V3.13g_smoke.txt')
      ..createSync(recursive: true);
    out.writeAsStringSync(
      'Smoke sweep: ${_pages.length} pages, $tapped taps, $skipped skipped '
      '(system).\nFindings:\n${found.isEmpty ? 'none' : found.join('\n')}\n'
      'Fixture gaps (not app bugs):\n${gaps.join('\n')}\n',
    );
  });

  for (final p in _pages) {
    testWidgets('smoke: ${p.name}', (tester) async {
      await loadV3GoldenAssets(tester);
      const size = Size(393, 852);
      await withClock(Clock.fixed(p.now), () async {
        await _pump(tester, p, size);
        final start = tester.takeException();
        if (start != null) {
          found.add('${p.name}: (opening): ${'$start'.split('\n').first}');
        }
        final count = find
            .byWidgetPredicate(_tappable)
            .hitTestable()
            .evaluate()
            .length;
        final pageFindings = <String>[];
        for (var i = 0; i < count && i < _maxTapsPerPage; i++) {
          final all = find.byWidgetPredicate(_tappable).hitTestable();
          if (i >= all.evaluate().length) break;
          final target = all.at(i);
          final label = _labelOf(tester, target);
          if (_system.hasMatch(label)) {
            skipped++;
            continue;
          }
          tapped++;
          final errors = <Object>[];
          await runZonedGuarded(() async {
            try {
              await tester.tap(target, warnIfMissed: false);
              await _settle(tester);
            } catch (e) {
              errors.add(e);
            }
          }, (e, _) => errors.add(e));
          final thrown = tester.takeException();
          if (thrown != null) errors.add(thrown);
          for (final e in errors) {
            final head = '$e'.split('\n').first;
            // The fixtures have no active home, so a write stops there; the
            // tap did reach its writer. Noted, not a finding.
            if (head.contains('No active home')) {
              gaps.add('${p.name}: "$label": write reached ($head)');
            } else {
              pageFindings.add('${p.name}: "$label": $head');
            }
          }
          if (find.byType(ErrorWidget).evaluate().isNotEmpty) {
            pageFindings.add('${p.name}: "$label": ended on an error screen');
          } else if (find.textContaining("Can't show").evaluate().isNotEmpty) {
            // A page opened from here whose data this page's fixture does
            // not carry (Home has no Time fixture). Noted, not a finding.
            gaps.add('${p.name}: "$label": opened a page without its fixture');
          }
          // Back to the page's resting state.
          V3MenuHost.close();
          final nav = tester.state<NavigatorState>(
            find.byType(Navigator).first,
          );
          nav.popUntil((r) => r.isFirst);
          await _settle(tester);
          tester.takeException();
        }
        found.addAll(pageFindings);
        final fresh = pageFindings.where((f) => !_known.contains(f)).toList();
        expect(fresh, isEmpty, reason: fresh.join('\n'));
      });
    }, timeout: const Timeout(Duration(seconds: 60)));
  }
}
