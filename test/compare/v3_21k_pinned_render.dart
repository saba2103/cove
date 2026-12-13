// V3.21k item 3: a scrolled screenshot at 393 wide of each kind of page in
// build/reports/V3.21d_pages.md, with the top row pinned (PROPOSED 1,
// NO-FRAME). Pages and fixtures as the V3.21d tests and the page goldens.
// Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run: flutter test --update-goldens test/compare/v3_21k_pinned_render.dart
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/v3_income_page.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/profile/v3_about_page.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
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
import '../v3/time/calendar_day_harness.dart';
import '../v3/time/habits_harness.dart';
import '../v3/time/routines_harness.dart';
import '../v3/time/time_page_harness.dart' show kTimePageNow;
import '../v3/v3_15d_view_money_test.dart' show viewFixture;

const _out = '../../build/compare/V3.21k';

typedef _Case = (String, Widget, List<Override> Function(), DateTime);

final _more = V3MoreFixture.today();

final List<_Case> _cases = [
  ('money', const V3MoneyPage(hasBottomNav: false), () => viewFixture().providerOverrides(), viewFixture().now),
  ('spends', const V3SpendsPage(), () => V3SpendFixtures.today().providerOverrides(), V3SpendFixtures.today().now),
  ('income', const V3IncomePage(), () => V3IncomeFixtures.today().providerOverrides(), V3IncomeFixtures.today().now),
  ('bills', const V3BillsPage(), () => V3CommitmentFixtures.today().providerOverrides(), V3CommitmentFixtures.today().now),
  ('loans', const V3LoansPage(), () => V3CommitmentFixtures.today().providerOverrides(), V3CommitmentFixtures.today().now),
  ('all_loans', const V3AllLoansPage(), () => V3CommitmentFixtures.today().providerOverrides(), V3CommitmentFixtures.today().now),
  ('savings', const V3SavingsPage(), () => V3SavingsFixtures.today().providerOverrides(), V3SavingsFixtures.today().now),
  ('savings_history', const V3SavingsHistoryPage(), () => V3SavingsFixtures.today().providerOverrides(), V3SavingsFixtures.today().now),
  ('accounts', const V3AccountsAndCardsPage(), () => V3AccountFixtures.today().providerOverrides(), V3AccountFixtures.today().now),
  ('calendar_day', const V3CalendarDayPage(hasBottomNav: false), () => calendarDayOverrides(sources: AsyncValue.data(V3TimeFixture.today().toSources())), kTimePageNow),
  ('calendar_week', const V3CalendarWeekPage(hasBottomNav: false), () => calendarDayOverrides(), V3TimeFixture.now),
  ('calendar_month', const V3CalendarMonthPage(hasBottomNav: false), () => calendarDayOverrides(), V3TimeFixture.now),
  ('habits', const V3HabitsPage(hasBottomNav: false), () => habitsOverrides(), kTimePageNow),
  ('routines', const V3RoutinesPage(hasBottomNav: false), () => routinesOverrides(), V3TimeFixture.now),
  ('todo', const V3TodoPage(), () => todoGoldenOverrides(_more), V3MoreFixture.now),
  ('mood', const V3MoodPage(), () => moodGoldenOverrides(moodFrameEntries()), V3MoreFixture.now),
  ('mood_insights', const V3MoodInsightsPage(), () => moodGoldenOverrides(moodFrameEntries()), V3MoreFixture.now),
  ('profile', const V3ProfilePage(), profileOverrides, kProfileNow),
  ('privacy', const V3PrivacyPage(), profileOverrides, kProfileNow),
  ('reminders', const V3RemindersPage(), profileOverrides, kProfileNow),
  ('about', const V3AboutPage(), profileOverrides, kProfileNow),
  ('categories', const V3CategoriesPage(), () => V3SpendFixtures.today().providerOverrides(), V3SpendFixtures.today().now),
  ('activity', const V3ActivityPage(), () => [
    ...profileOverrides(),
    v3ActivityItemsProvider.overrideWith((ref) => Stream.value(profileActivityFixture())),
  ], kProfileNow),
];

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  for (final (name, page, overrides, now) in _cases) {
    testWidgets(name, (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        'v3_21k_$name',
        page,
        widths: const [Size(393, 600)],
        textScales: const [1.0],
        overrides: overrides(),
        clock: Clock.fixed(now),
        onCapture: (tester, path, size, scale) async {
          final host = find.byType(V3PinnedHeaderSliver);
          expect(host, findsOneWidget, reason: name);
          final pin = find.descendant(of: host, matching: find.byType(V3Pinned)).first;
          final pos = Scrollable.of(tester.element(pin)).position;
          pos.jumpTo(math.min(pos.maxScrollExtent, 320));
          await tester.pumpAndSettle();
          final r = tester.renderObject<RenderV3PinnedHeader>(host);
          // ignore: avoid_print
          print('V3.21k|$name|scrolled ${pos.pixels.round()}|hairline ${r.showsHairline}');
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_out/$name.393.png'));
        },
      );
    });
  }
}
