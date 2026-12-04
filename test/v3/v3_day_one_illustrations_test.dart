// V3.9b: every Day one page and the Joining pages show their illustration
// (decorative, no line icon in the picture place), the headline stays on a
// 320 by 568 screen at 200 percent text, and no file still says "phase 9".
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/income/v3_income_page.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/joining/v3_joined_screen.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/v3_time_page.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_documents_golden_test.dart' show documentsGoldenOverrides;
import '../golden/v3_mood_golden_test.dart' show moodGoldenOverrides;
import '../golden/v3_todo_page_golden_test.dart' show todoGoldenOverrides;
import 'joining_harness.dart';
import 'time/habits_harness.dart';
import 'time/routines_harness.dart';
import 'time/time_page_harness.dart';

class DayOnePage {
  final String art;
  final String headline;
  final Widget Function() page;
  final List<Override> Function() overrides;
  final DateTime? now;
  const DayOnePage(this.art, this.headline, this.page, this.overrides, [this.now]);
}

final List<DayOnePage> dayOnePages = [
  DayOnePage(V3Art.money, 'One look at your month', () => const V3MoneyPage(hasBottomNav: false),
      () => V3MoneyFixtures.dayOne().providerOverrides(), V3MoneyFixtures.dayOne().now),
  DayOnePage(V3Art.income, 'Your pay plans the month', () => const V3IncomePage(),
      () => V3IncomeFixtures.dayOne().providerOverrides(), V3IncomeFixtures.dayOne().now),
  DayOnePage(V3Art.spends, 'Nothing spent yet. Three steps and Cove keeps count for both of you.', () => const V3SpendsPage(),
      () => V3SpendFixtures.dayOne().providerOverrides(), V3SpendFixtures.dayOne().now),
  DayOnePage(V3Art.bills, 'Every bill, never late', () => const V3BillsPage(hasBottomNav: false),
      () => V3CommitmentFixtures.dayOne().providerOverrides(), V3CommitmentFixtures.dayOne().now),
  DayOnePage(V3Art.loans, 'See the day you’re loan-free', () => const V3LoansPage(hasBottomNav: false),
      () => V3CommitmentFixtures.dayOne().providerOverrides(), V3CommitmentFixtures.dayOne().now),
  DayOnePage(V3Art.savings, 'Watch it grow', () => const V3SavingsPage(),
      () => V3SavingsFixtures.dayOne().providerOverrides(), V3SavingsFixtures.dayOne().now),
  DayOnePage(V3Art.time, 'Your time, together', () => const V3TimePage(),
      () => timePageOverrides(sources: AsyncValue.data(V3TimeFixture.dayOne().toSources()))),
  DayOnePage(V3Art.routines, 'Jobs at home, shared fairly', () => const V3RoutinesPage(hasBottomNav: false),
      () => routinesOverrides(sources: const V3TimeSources())),
  DayOnePage(V3Art.habits, 'Small things, every day', () => const V3HabitsPage(hasBottomNav: false),
      () => habitsOverrides(sources: const V3TimeSources())),
  DayOnePage(V3Art.todo, 'Nothing to do. Nice.', () => const V3TodoPage(),
      () => todoGoldenOverrides(V3MoreFixture.dayOne()), V3MoreFixture.now),
  DayOnePage(V3Art.mood, 'How was today?', () => const V3MoodPage(),
      () => moodGoldenOverrides(const []), V3MoreFixture.now),
  DayOnePage(V3Art.documents, 'Papers, safe and findable', () => const V3DocumentsPage(),
      () => documentsGoldenOverrides(V3MoreFixture.dayOne()), V3MoreFixture.now),
  DayOnePage(V3Art.accounts, 'Know what goes out', () => const V3AccountsAndCardsPage(),
      () => V3AccountFixtures.dayOne().providerOverrides(), V3AccountFixtures.dayOne().now),
];

Future<void> _pump(
  WidgetTester tester,
  Widget page,
  List<Override> overrides, {
  DateTime? now,
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(now ?? kTimePageNow), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: MaterialApp(
            theme: buildV3GoldenTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: size,
                textScaler: TextScaler.linear(textScale),
              ),
              child: child!,
            ),
            home: page,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Finder _art(String name) =>
    find.byWidgetPredicate((w) => w is V3Illustration && w.name == name);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  group('Day one pages show their illustration', () {
    for (final p in dayOnePages) {
      testWidgets('${p.art}: at 140, decorative, no line icon in its place', (
        tester,
      ) async {
        await _pump(tester, p.page(), p.overrides(), now: p.now);
        final picture = find.byType(V3DayOnePicture);
        expect(picture, findsOneWidget);
        expect(tester.widget<V3DayOnePicture>(picture).name, p.art);
        final art = _art(p.art);
        expect(art, findsOneWidget);
        final widget = tester.widget<V3Illustration>(art);
        expect(widget.size, V3Size.illustrationMedium);
        expect(widget.excludeFromSemantics, isTrue);
        expect(
          find.descendant(of: picture, matching: find.byType(V3Icon)),
          findsNothing,
        );
        // The picture sits above the headline.
        expect(
          tester.getBottomLeft(art).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.text(p.headline).first).dy),
        );
      });

      testWidgets('${p.art}: 320 by 568 at 200% text keeps the headline on screen', (
        tester,
      ) async {
        await _pump(
          tester,
          p.page(),
          p.overrides(),
          now: p.now,
          size: const Size(320, 568),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        // The picture scales down to a fifth of the height.
        expect(tester.widget<V3Illustration>(_art(p.art)).size, 568 / 5);
        expect(
          tester.getTopLeft(find.text(p.headline).first).dy,
          lessThan(568),
        );
      });
    }
  });

  group('Joining', () {
    testWidgets('Welcome (486:35319): welcome at 200', (tester) async {
      await _pump(tester, const V3WelcomeScreen(), joiningOverrides(JoinScript()));
      expect(tester.widget<V3Illustration>(_art(V3Art.welcome)).size,
          V3Size.illustrationLarge);
    });

    testWidgets("On Ancy's phone (486:35448): join at 200", (tester) async {
      await _pump(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
        joiningOverrides(JoinScript()),
      );
      await tester.enterText(find.byKey(V3JoinScreen.codeFieldKey), kJoinCode);
      await tester.pumpAndSettle();
      expect(tester.widget<V3Illustration>(_art(V3Art.join)).size,
          V3Size.illustrationLarge);
    });

    testWidgets('Ancy is in (486:35512): joined at 200', (tester) async {
      await _pump(
        tester,
        const V3JoinedScreen(name: 'Ancy'),
        joiningOverrides(JoinScript()),
      );
      expect(tester.widget<V3Illustration>(_art(V3Art.joined)).size,
          V3Size.illustrationLarge);
    });

    testWidgets('Invite (486:35379) has no picture', (tester) async {
      await _pump(
        tester,
        V3InviteScreen(payload: kJoinPayload),
        joiningOverrides(JoinScript()),
      );
      expect(find.byType(V3Illustration), findsNothing);
    });

    testWidgets('320 by 568 at 200% text keeps the title on screen', (
      tester,
    ) async {
      await _pump(
        tester,
        const V3WelcomeScreen(),
        joiningOverrides(JoinScript()),
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.getTopLeft(find.text('Welcome to Cove')).dy, lessThan(568));
    });
  });

  test('no Day one or Joining file still says "phase 9"', () {
    const files = [
      'lib/v3/widgets/v3_day_one.dart',
      'lib/v3/home/v3_home.dart',
      'lib/v3/home/widgets/home_day_one_body.dart',
      'lib/v3/money/v3_money_page.dart',
      'lib/v3/income/v3_income_page.dart',
      'lib/v3/spends/v3_spends_page.dart',
      'lib/v3/bills/v3_bills_page.dart',
      'lib/v3/loans/v3_loans_page.dart',
      'lib/v3/savings/v3_savings_page_sections.dart',
      'lib/v3/time/v3_time_page.dart',
      'lib/v3/time/routines/v3_routines_page.dart',
      'lib/v3/time/habits/v3_habits_page.dart',
      'lib/v3/more/v3_todo_page.dart',
      'lib/v3/more/mood/v3_mood_page.dart',
      'lib/v3/documents/v3_documents_page.dart',
      'lib/v3/accounts/v3_accounts_and_cards_page.dart',
      'lib/v3/joining/v3_join_layout.dart',
      'lib/v3/joining/v3_welcome_screen.dart',
      'lib/v3/joining/v3_join_screen.dart',
      'lib/v3/joining/v3_joined_screen.dart',
      'lib/v3/joining/v3_invite_screen.dart',
    ];
    final hits = <String>[
      for (final path in files)
        for (final (i, line) in File(path).readAsLinesSync().indexed)
          if (line.toLowerCase().contains('phase 9')) '$path:${i + 1}: $line',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });
}
