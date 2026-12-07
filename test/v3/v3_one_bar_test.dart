// V3.10a (finding 1): one bottom bar on every frame.
//
// Every v3 page that draws a bar is pushed over the shell's bar, popped, and
// swiped back from the left edge; on every frame exactly one bar shows. The
// list below must stay in step with `grep` over lib/v3: a new file that
// builds a bar fails the first test until it is listed here, and a listed
// page fails by name if no walk proves it.
//
// `ONE_BAR_BASELINE=1 flutter test test/v3/v3_one_bar_test.dart` prints what
// each page did before V3.10a (no host), for the report.
import 'dart:async';
import 'dart:io';

import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_folder_page.dart';
import 'package:cove/v3/documents/v3_paper_page.dart';
import 'package:cove/v3/gallery/v3_gallery_screen.dart';
import 'package:cove/v3/home/v3_home_photo_adjust_page.dart';
import 'package:cove/v3/home/v3_home_photos_page.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/savings/v3_savings.dart' show V3SavingsFixture;
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/v3_habit_page.dart';
import 'package:cove/v3/time/habits/v3_habit_sticks_page.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/commitments/commitment_providers.dart' show V3AutoPaymentOpenGate;
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_popup.dart';
import 'package:cove/v3/widgets/v3_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase2_a11y_surfaces.dart';
import '../a11y/v3_phase3_a11y_surfaces.dart';
import '../a11y/v3_phase4_a11y_surfaces.dart';
import '../a11y/v3_phase5_a11y_surfaces.dart';
import '../a11y/v3_phase6_a11y_surfaces.dart' show V3A11yCelebration, buildV3Phase6ScreenA11ySurfaces;
import '../a11y/v3_phase7_a11y_surfaces.dart';
import '../a11y/v3_phase8_a11y_surfaces.dart';
import '../golden/golden_harness.dart' show loadV3GoldenAssets;
import '../helpers/fixed_home_photos.dart';
import 'one_bar_harness.dart';

/// Every file in lib/v3 that builds a bottom bar, and the pages it draws one
/// on. Keep in step with:
/// `grep -rlE "V3Nav\(|v3DocumentsBottomBar\(|calendarBottomNav\(" lib/v3`
const Map<String, List<String>> kBarPages = {
  'lib/v3/accounts/v3_accounts_and_cards_page.dart': ['V3AccountsAndCardsPage'],
  'lib/v3/accounts/v3_bank_account_page.dart': ['V3BankAccountPage'],
  'lib/v3/accounts/v3_card_page.dart': ['V3CardPage'],
  'lib/v3/bills/v3_all_bills_paid_celebration.dart': [
    'V3AllBillsPaidCelebrationPage',
  ],
  'lib/v3/bills/v3_bills_page.dart': ['V3BillsPage'],
  'lib/v3/documents/v3_documents_common.dart': [], // the shared helper
  'lib/v3/documents/v3_documents_page.dart': ['V3DocumentsPage'],
  'lib/v3/documents/v3_folder_page.dart': ['V3FolderPage'],
  'lib/v3/documents/v3_paper_page.dart': ['V3PaperPage'],
  'lib/v3/gallery/v3_gallery_screen.dart': ['V3GalleryScreen'],
  'lib/v3/home/v3_home_photo_adjust_page.dart': ['V3HomePhotoAdjustPage'],
  'lib/v3/home/v3_home_photos_page.dart': ['V3HomePhotosPage'],
  'lib/v3/income/v3_income_page.dart': ['V3IncomePage'],
  'lib/v3/loans/v3_all_loans_page.dart': ['V3AllLoansPage'],
  'lib/v3/loans/v3_close_early_page.dart': ['V3CloseEarlyPage'],
  'lib/v3/loans/v3_loan_celebrations.dart': [
    'V3LoanClosedCelebrationPage',
    'V3LoanFreeCelebrationPage',
  ],
  'lib/v3/loans/v3_loan_detail_sheets.dart': ['V3LoanAllEmisPage'],
  'lib/v3/loans/v3_loan_page.dart': ['V3LoanPage'],
  'lib/v3/loans/v3_loans_page.dart': ['V3LoansPage'],
  'lib/v3/money/v3_money_page.dart': ['V3MoneyPage'],
  'lib/v3/more/mood/v3_mood_insights_page.dart': ['V3MoodInsightsPage'],
  'lib/v3/more/mood/v3_mood_page.dart': ['V3MoodPage'],
  'lib/v3/more/profile/v3_profile_page.dart': ['V3ProfilePage'],
  'lib/v3/more/profile/v3_profile_pages.dart': [
    'V3PrivacyPage',
    'V3RemindersPage',
    'V3NotificationsPage',
    'V3BackupPage',
  ],
  'lib/v3/more/v3_todo_page.dart': ['V3TodoPage'],
  'lib/v3/savings/v3_goal_page.dart': ['V3GoalPage'],
  'lib/v3/savings/v3_saving_celebration_page.dart': ['V3SavingCelebrationPage'],
  'lib/v3/savings/v3_saving_kind_page.dart': ['V3SavingKindPage'],
  'lib/v3/savings/v3_savings_page.dart': ['V3SavingsPage'],
  'lib/v3/shell/v3_nav.dart': [], // the bar itself
  'lib/v3/shell/v3_shell.dart': [], // the shell's own bar
  'lib/v3/spends/v3_budget_held_celebration_page.dart': [
    'V3BudgetHeldCelebrationPage',
  ],
  'lib/v3/spends/v3_spend_category_detail_page.dart': [
    'V3SpendCategoryDetailPage',
  ],
  'lib/v3/spends/v3_spend_detail_page.dart': ['V3SpendDetailPage'],
  'lib/v3/spends/v3_spends_page.dart': ['V3SpendsPage'],
  'lib/v3/spends/v3_spends_search_page.dart': ['V3SpendsSearchPage'],
  'lib/v3/time/calendar/calendar_header.dart': [], // the shared helper
  'lib/v3/time/calendar/v3_calendar_day_page.dart': ['V3CalendarDayPage'],
  'lib/v3/time/calendar/v3_calendar_month_page.dart': ['V3CalendarMonthPage'],
  'lib/v3/time/calendar/v3_calendar_week_page.dart': ['V3CalendarWeekPage'],
  'lib/v3/time/habits/v3_habit_page.dart': ['V3HabitPage'],
  'lib/v3/time/habits/v3_habit_sticks_page.dart': ['V3HabitSticksPage'],
  'lib/v3/time/habits/v3_habits_page.dart': ['V3HabitsPage'],
  'lib/v3/time/routines/v3_routines_page.dart': ['V3RoutinesPage'],
};

final RegExp _barCall =
    RegExp(r'V3Nav\(|v3DocumentsBottomBar\(|calendarBottomNav\(');

List<A11ySurface> _allScreens() => [
      ...buildV3Phase2ScreenA11ySurfaces(),
      ...buildV3Phase3ScreenA11ySurfaces(),
      ...buildV3Phase4ScreenA11ySurfaces(),
      ...buildV3Phase5ScreenA11ySurfaces(),
      ...buildV3Phase6ScreenA11ySurfaces(),
      ...buildV3Phase7ScreenA11ySurfaces(),
      ...buildV3Phase8ScreenA11ySurfaces(),
      A11ySurface(
        id: 'v3_gallery',
        title: 'Gallery',
        category: 'debug',
        build: () => const V3GalleryScreen(),
        overrides: () => const [],
      ),
      // V3.11e: the Home photos gallery, with Home's bar.
      A11ySurface(
        id: 'v3_home_photos',
        title: 'Home photos',
        category: 'home',
        build: () => const V3HomePhotosPage(),
        overrides: () => [fixedHomePhotosOverride(fixedHomePhotos(0))],
      ),
      // V3.11i: the adjust screen, with Home's bar like the gallery.
      A11ySurface(
        id: 'v3_home_photo_adjust',
        title: 'Adjust a Home photo',
        category: 'home',
        build: () => const V3HomePhotoAdjustPage(photoId: 'p0'),
        overrides: () => [fixedHomePhotosOverride(fixedHomePhotos(1))],
      ),
    ];

/// Pages whose screen surface is built with `hasBottomNav: false` (a page
/// opened with no bar): the walk borrows that surface's data and clock and
/// builds the page with its bar, as it is pushed from Money, Time or More.
final Map<String, (String, Widget Function())> _withBar = {
  'V3SpendCategoryDetailPage': (
    'v3_spend_category_detail_page',
    () => const V3SpendCategoryDetailPage(categoryLabel: 'Eating out'),
  ),
  'V3SpendDetailPage': (
    'v3_spend_detail_page',
    () {
      final today = V3SpendFixtures.today();
      final toit = today.expenses.firstWhere((e) => e.id == 's35');
      return V3SpendDetailPage(expenseId: toit.id, fallbackExpense: toit);
    },
  ),
  'V3SpendsSearchPage': (
    'v3_spends_search_page',
    () => const V3SpendsSearchPage(initialQuery: 'auto', autoFocus: false),
  ),
  'V3BudgetHeldCelebrationPage': (
    'v3_budget_held_celebration_page',
    () => V3BudgetHeldCelebrationPage(
          data: BudgetHeldCelebrationData.fromTotals(
            totals: V3SpendFixtures.monthEnd().snapshotForMonth('2026-09').totals,
            hasPartner: true,
            partnerLabel: 'Ancy',
          ),
        ),
  ),
  'V3SavingCelebrationPage': (
    'v3_saving_celebration_goal_reached',
    () => const V3A11yCelebration(V3SavingsFixture.giftGoalId),
  ),
  'V3CalendarDayPage': (
    'v3_calendar_day_both',
    v3A11yCalendar(() => const V3CalendarDayPage()),
  ),
  'V3CalendarWeekPage': (
    'v3_calendar_week_both',
    v3A11yCalendar(() => const V3CalendarWeekPage()),
  ),
  'V3CalendarMonthPage': (
    'v3_calendar_month_both',
    v3A11yCalendar(() => const V3CalendarMonthPage()),
  ),
  'V3RoutinesPage': ('v3_routines_page', () => const V3RoutinesPage()),
  'V3HabitsPage': ('v3_habits_page', () => const V3HabitsPage()),
  'V3HabitPage': (
    'v3_habit_page_morning_walk',
    () => const V3HabitPage(habitId: 'h_walk'),
  ),
  'V3HabitSticksPage': (
    'v3_habit_sticks_page',
    () => V3HabitSticksPage(moment: v3A11yStickMoment()),
  ),
  'V3TodoPage': ('v3_todo_general', () => const V3TodoPage()),
  'V3MoodPage': ('v3_mood_page', () => const V3MoodPage()),
  'V3MoodInsightsPage': ('v3_mood_insights', () => const V3MoodInsightsPage()),
  'V3DocumentsPage': ('v3_documents_page', () => const V3DocumentsPage()),
  'V3FolderPage': (
    'v3_folder_insurance',
    () => const V3FolderPage(folderId: kV3A11yInsurance),
  ),
  'V3PaperPage': (
    'v3_paper_car_insurance',
    () => const V3PaperPage(paperId: 'paper_car_insurance'),
  ),
};

/// One surface per page that draws a bar: the first whose page is built with
/// its default `hasBottomNav: true`, or a [_withBar] entry.
Map<String, A11ySurface> _surfaceByPage() {
  final out = <String, A11ySurface>{};
  final all = _allScreens();
  final byId = {for (final s in all) s.id: s};
  final wanted = kBarPages.values.expand((v) => v).toSet();
  for (final s in all) {
    final type = s.build().runtimeType.toString();
    if (wanted.contains(type) && !_withBar.containsKey(type)) {
      out.putIfAbsent(type, () => s);
    }
  }
  for (final e in _withBar.entries) {
    final base = byId[e.value.$1];
    if (base == null) continue;
    out[e.key] = A11ySurface(
      id: base.id,
      title: base.title,
      category: base.category,
      build: e.value.$2,
      overrides: base.overrides,
      wrap: base.wrap,
      clock: base.clock,
    );
  }
  return out;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  test('every file in lib/v3 that builds a bar is listed', () {
    final files = Directory('lib/v3')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => _barCall.hasMatch(f.readAsStringSync()))
        .map((f) => f.path)
        .toSet();
    final missing = files.difference(kBarPages.keys.toSet()).toList()..sort();
    final gone = kBarPages.keys.toSet().difference(files).toList()..sort();
    expect(missing, isEmpty,
        reason: 'These files build a bottom bar; add their pages to '
            'kBarPages so the one-bar walk covers them: $missing');
    expect(gone, isEmpty,
        reason: 'These files no longer build a bar; remove them: $gone');
  });

  test('every listed page has a surface to walk', () {
    final found = _surfaceByPage().keys.toSet();
    final missing = kBarPages.values
        .expand((v) => v)
        .where((p) => !found.contains(p))
        .toList();
    expect(missing, isEmpty,
        reason: 'No screen surface builds these pages; add one: $missing');
  });

  group('Before V3.10a: the double bar (reproduction)', () {
    testWidgets('Profile pushed over the shell shows two bars mid-slide', (
      tester,
    ) async {
      final s = _surfaceByPage()['V3ProfilePage']!;
      final app =
          await pumpOneBarApp(tester, overrides: s.overrides(), withHost: false);
      final walk = await walkPage(tester, app, s.build, clock: s.clock);
      expect(walk.pageHasBar, isTrue);
      expect(walk.most, 2, reason: 'push ${walk.push} pop ${walk.pop}');
    });

    testWidgets('Habits pushed over the shell shows two bars mid-slide', (
      tester,
    ) async {
      final s = _surfaceByPage()['V3HabitsPage']!;
      final app =
          await pumpOneBarApp(tester, overrides: s.overrides(), withHost: false);
      final walk = await walkPage(tester, app, s.build, clock: s.clock);
      expect(walk.most, 2, reason: 'push ${walk.push} pop ${walk.pop}');
    });
  });

  final baseline = Platform.environment['ONE_BAR_BASELINE'] == '1';
  for (final reduceMotion in [false, true]) {
    group(
        'One bar on every frame${reduceMotion ? ' (Reduce Motion)' : ''}', () {
      for (final entry in kBarPages.entries) {
        for (final page in entry.value) {
          testWidgets(page, (tester) async {
            // Real fonts, so the selected place shows its label (V3.11a).
            await loadV3GoldenAssets(tester);
            final s = _surfaceByPage()[page];
            expect(s, isNotNull, reason: '$page has no surface');
            final app = await pumpOneBarApp(
              tester,
              overrides: s!.overrides(),
              reduceMotion: reduceMotion,
              withHost: !baseline,
            );
            final walk = await walkPage(
              tester,
              app,
              () => s.wrap != null ? s.wrap!(s.build()) : s.build(),
              clock: s.clock,
              reduceMotion: reduceMotion,
            );
            if (baseline) {
              // ignore: avoid_print
              print('BASELINE $page most=${walk.most} '
                  'push=${walk.push} pop=${walk.pop} swipe=${walk.swipe}');
              return;
            }
            expect(walk.pageHasBar, isTrue, reason: '$page drew no bar');
            expect(walk.push.every((c) => c == 1), isTrue,
                reason: '$page push: ${walk.push}');
            expect(walk.pop.every((c) => c == 1), isTrue,
                reason: '$page pop: ${walk.pop}');
            expect(walk.swipe.every((c) => c == 1), isTrue,
                reason: '$page swipe back: ${walk.swipe}');
            // V3.11a: no bar label is underlined on any frame.
            expect(walk.labelsChecked, greaterThan(0),
                reason: '$page: no bar label was checked');
            expect(walk.decorated, isEmpty,
                reason: '$page: bar labels with a decoration');
          });
        }
      }
    });
  }

  testWidgets('Profile via its own push keeps More selected and taps pop', (
    tester,
  ) async {
    final s = _surfaceByPage()['V3ProfilePage']!;
    final app = await pumpOneBarApp(tester, overrides: s.overrides());
    V3NavPlace? picked;
    final shellCtx = tester.element(find.byKey(StandInShell.key0));
    final pushed = V3ProfilePage.push(shellCtx, onSelectNavPlace: (p) => picked = p);
    final frames = await pumpFrames(tester, app);
    expect(frames.every((c) => c == 1), isTrue, reason: '$frames');
    await tester.pumpAndSettle();
    // The page's own bar is the one on screen, read once, and it says More.
    final bars = find.byType(V3Nav);
    final onTop = tester.widgetList<V3Nav>(bars).last;
    expect(onTop.selected, V3NavPlace.more);
    expect(app.host.hostDrawsForTest, isFalse);
    await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)).last);
    await tester.pumpAndSettle();
    expect(picked, V3NavPlace.money);
    expect(app.navigator.canPop(), isFalse);
    await pushed;
  });

  testWidgets('a page with no bar slides over the shell as before', (
    tester,
  ) async {
    final app = await pumpOneBarApp(tester);
    app.navigator.push(v3PageRoute(
      const Scaffold(backgroundColor: V3Colors.bg, body: SizedBox.expand()),
      reduceMotion: false,
    ));
    final frames = <int>[];
    final hostDrew = <bool>[];
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      frames.add(visibleBars(tester, app));
      hostDrew.add(app.host.hostDrawsForTest);
      if (!tester.binding.hasScheduledFrame) break;
    }
    expect(frames.every((c) => c <= 1), isTrue, reason: '$frames');
    expect(frames.last, 0, reason: 'the page covers the shell bar at rest');
    expect(hostDrew.contains(true), isFalse);
  });

  testWidgets('a sheet over a bar page covers the page bar; the host stays out', (
    tester,
  ) async {
    final s = _surfaceByPage()['V3ProfilePage']!;
    final app = await pumpOneBarApp(tester, overrides: s.overrides());
    app.navigator.push(v3PageRoute(s.build(), reduceMotion: false));
    await tester.pumpAndSettle();
    final ctx = tester.element(find.byType(V3Nav).last);
    V3Sheet.show<void>(
      context: ctx,
      builder: (_) => const SizedBox(height: 600, child: Text('Sheet')),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(app.host.hostDrawsForTest, isFalse);
      expect(visibleBars(tester, app), lessThanOrEqualTo(1));
    }
    await tester.pumpAndSettle();
    expect(find.text('Sheet'), findsOneWidget);
  });

  testWidgets('a pop-up over a bar page covers the page bar; the host stays out (V3.14a)', (
    tester,
  ) async {
    final s = _surfaceByPage()['V3ProfilePage']!;
    final app = await pumpOneBarApp(tester, overrides: s.overrides());
    app.navigator.push(v3PageRoute(s.build(), reduceMotion: false));
    await tester.pumpAndSettle();
    final ctx = tester.element(find.byType(V3Nav).last);
    unawaited(V3Popup.show<void>(
      context: ctx,
      builder: (_) => const V3Popup(child: Text('Pop-up')),
    ));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(app.host.hostDrawsForTest, isFalse);
      expect(visibleBars(tester, app), lessThanOrEqualTo(1));
    }
    await tester.pumpAndSettle();
    expect(find.text('Pop-up'), findsOneWidget);
    expect(V3Sheet.hasOpenModalSheet, isTrue);
    app.navigator.pop();
    await tester.pumpAndSettle();
    expect(V3Sheet.hasOpenModalSheet, isFalse);
  });

  testWidgets('the bar is read once, last, at rest and mid-slide', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final s = _surfaceByPage()['V3ProfilePage']!;
    final app = await pumpOneBarApp(tester, overrides: s.overrides());
    app.navigator.push(v3PageRoute(s.build(), reduceMotion: false));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 160));
    expect(app.host.hostDrawsForTest, isTrue);
    expect(find.bySemanticsLabel('Add').evaluate().length, lessThanOrEqualTo(1));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Add'), findsOneWidget);
    expect(find.bySemanticsLabel('Time'), findsOneWidget);
    handle.dispose();
  });
}
