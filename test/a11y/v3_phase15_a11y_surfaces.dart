// Phase 15 (V3.15j) accessibility and text-scale surfaces: the view pill and
// its menu, the Who pays tiles, Who pays the EMIs, Who put it in, a holding
// that says who put in what, Bring in's Who put it in, the Spends Who spent
// toggles, and every page that carries the switch in Ancy's view.
//
// Each surface runs the Flutter accessibility guidelines (tap targets,
// labelled tap targets, text contrast) via `screens_a11y_test.dart`, and the
// 1.3x / 2.0x overflow, clip and ellipsis guard via
// `test/golden/text_scale_52_golden_test.dart` (none is a golden id there).
// Screen-reader names and order, 200 percent at 320 x 568 and Reduce Motion
// are in `v3_phase15_a11y_test.dart`.
import 'package:clock/clock.dart';
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/v3/accounts/v3_accounts_and_cards_page.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../golden/v3_mood_golden_test.dart'
    show moodFrameEntries, moodGoldenOverrides;
import '../golden/v3_todo_page_golden_test.dart' show todoGoldenOverrides;
import '../v3/time/calendar_day_harness.dart';
import '../v3/time/habits_harness.dart';
import '../v3/time/routines_harness.dart';
import '../v3/time/time_page_harness.dart' show kTimePageNow;
import '../v3/v3_15d_view_money_test.dart' show viewFixture;
import '../v3/v3_15e_view_loans_savings_test.dart' show loansViewFixture;
import 'a11y_harness.dart';

Override _view(V3View v) =>
    v3ViewProvider.overrideWith(() => V3ViewController(v));

/// A form or sheet on its own, on the grey page, at the foot of the screen.
Widget _sheet(Widget sheet) => Scaffold(
  backgroundColor: V3Colors.bg,
  body: Align(alignment: Alignment.bottomCenter, child: sheet),
);

Future<void> _tapPill(WidgetTester t) async {
  await t.tap(find.byKey(V3ViewKeys.pill));
  await t.pumpAndSettle();
}

A11ySurface _screen(
  String id,
  String title,
  Widget Function() build, {
  List<Override> Function()? overrides,
  Future<void> Function(WidgetTester tester)? afterPump,
  required Clock clock,
  Map<A11yCheckKey, String> skips = const <A11yCheckKey, String>{},
}) => A11ySurface(
  skips: skips,
  id: id,
  title: title,
  category: 'Screens',
  build: build,
  overrides: overrides ?? () => const <Override>[],
  wrap: wrapInAppShellConstraint,
  afterPump: afterPump,
  clock: clock,
  modes: const <Brightness>[Brightness.light],
  themeOverride: buildV3GoldenTheme(),
);

V3AddBillDraft _billDraft() => const V3AddBillDraft(
  name: 'Gardener',
  rawAmount: '1500',
  category: 'Home',
  dueDay: 5,
  markedHow: CommitmentMarkedHow.manual,
  whoPays: CommitmentWhoPays.both,
  remindDaysBefore: 2,
);

/// The Phase 15 screens.
List<A11ySurface> buildV3Phase15ScreenA11ySurfaces() {
  final money = viewFixture();
  final loans = loansViewFixture();
  final commitments = V3CommitmentFixtures.today();
  final savings = V3SavingsFixtures.today();
  final spends = V3SpendFixtures.today();
  final accounts = V3AccountFixtures.today();
  return <A11ySurface>[
    // The pill and the menu.
    _screen(
      'v3_15j_money_menu_open',
      'Money with the view menu open (692:13784)',
      () => const V3MoneyPage(hasBottomNav: false),
      overrides: () => [...money.providerOverrides(), _view(V3View.together)],
      afterPump: _tapPill,
      clock: Clock.fixed(money.now),
    ),
    _screen(
      'v3_15j_habits_menu_open',
      'Habits with the view menu open (692:41137)',
      () => const V3HabitsPage(hasBottomNav: false),
      overrides: habitsOverrides,
      afterPump: _tapPill,
      clock: Clock.fixed(kTimePageNow),
    ),
    // Who pays tiles, Both picked.
    _screen(
      'v3_15j_add_bill_both',
      'Add a bill, Who pays Both (692:19555)',
      () => _sheet(V3BillSheet(initialDraft: _billDraft())),
      overrides: commitments.providerOverrides,
      clock: Clock.fixed(commitments.now),
    ),
    _screen(
      'v3_15j_add_loan_both',
      'Add a loan, Who pays Both (692:25650)',
      () => _sheet(
        const V3LoanSheet(
          initialDraft: V3AddLoanDraft(
            name: 'Car loan',
            rawAmount: '18465',
            loanType: CommitmentLoanType.bank,
            lender: 'SBI',
            dueDay: 10,
            markedHow: CommitmentMarkedHow.auto,
            whoPays: CommitmentWhoPays.both,
          ),
        ),
      ),
      overrides: commitments.providerOverrides,
      clock: Clock.fixed(commitments.now),
    ),
    // Who pays the EMIs and Who put it in (Together).
    _screen(
      'v3_15j_loans_together',
      'Loans with Who pays the EMIs (692:20507)',
      () => const V3LoansPage(hasBottomNav: false),
      overrides: () => [
        ...commitments.providerOverrides(),
        _view(V3View.together),
      ],
      clock: Clock.fixed(commitments.now),
    ),
    _screen(
      'v3_15j_savings_together',
      'Savings with Who put it in (692:28678)',
      () => const V3SavingsPage(hasBottomNav: false),
      overrides: () => [...savings.providerOverrides(), _view(V3View.together)],
      clock: Clock.fixed(savings.now),
    ),
    _screen(
      'v3_15j_mutual_funds',
      'Mutual funds, who put in what (692:30542)',
      () => V3ToastHost(
        child: V3ItemSheetPreview(
          background: const ColoredBox(color: V3Colors.bg),
          page: V3HoldingItem.pageById('mutual_funds', name: 'Mutual funds'),
        ),
      ),
      overrides: savings.providerOverrides,
      clock: Clock.fixed(savings.now),
    ),
    _screen(
      'v3_15j_bring_in_both_set',
      'Bring in, Who put it in, Both, Set amounts (692:32156)',
      () {
        final drafts = V3BringInSamples.drafts(
          accountRef: V3AccountFixture.bank7781Id,
        );
        drafts['mutual_funds'] = [
          drafts['mutual_funds']!.first.copyWith(
            who: const V3WhoPutInDraft(
              split: V3PutInSplit.setAmounts,
              rawYours: '70,000',
            ),
          ),
        ];
        return _sheet(
          V3BringInSheet(
            initialStep: 2,
            initialPicks: V3BringInSamples.picks,
            initialDrafts: drafts,
          ),
        );
      },
      overrides: savings.providerOverrides,
      clock: Clock.fixed(savings.now),
      skips: const {
        (Brightness.light, A11yGuidelineKind.androidTapTarget):
            'The underlined "What you put in" field is drawn 22 high to '
            'match 692:32156; a 44 high GestureDetector around it focuses it '
            '(V3.15j), but the checker measures the TextField\'s own node. '
            'The 44 x 44 tap area is proved in v3_phase15_a11y_test.dart.',
      },
    ),
    // Spends, Ancy's card picked.
    _screen(
      'v3_15j_spends_ancy_picked',
      "Spends with Ancy's card picked (692:16118)",
      () => const V3SpendsPage(),
      overrides: () => [
        ...spends.providerOverrides(),
        v3SpendsWhoPickProvider.overrideWith(
          () => V3SpendsWhoPickNotifier(initial: V3SpendsWhoPick.partner),
        ),
      ],
      clock: Clock.fixed(spends.now),
    ),
    // Every page with the switch, in Ancy's view.
    _screen(
      'v3_15j_money_ancy',
      "Money in Ancy's view (692:13559)",
      () => const V3MoneyPage(hasBottomNav: false),
      overrides: () => [...money.providerOverrides(), _view(V3View.partner)],
      clock: Clock.fixed(money.now),
    ),
    _screen(
      'v3_15j_income_ancy',
      "Income in Ancy's view (692:14603)",
      () => const V3IncomePage(hasBottomNav: false),
      overrides: () => [...money.providerOverrides(), _view(V3View.partner)],
      clock: Clock.fixed(money.now),
    ),
    _screen(
      'v3_15j_bills_ancy',
      "Bills in Ancy's view (692:19967)",
      () => const V3BillsPage(),
      overrides: () => [...money.providerOverrides(), _view(V3View.partner)],
      clock: Clock.fixed(money.now),
      skips: const {
        (Brightness.light, A11yGuidelineKind.textContrast):
            'The checker samples the "19 OCT · PAID" day header at its '
            'scroll-local rect and reads bg on bg (1.14:1). The header is '
            'graphite and goodTextOnBg on bg, both passing pairs in '
            'tool/check_contrast.py; the same header passes on v3_bills_page.',
      },
    ),
    _screen(
      'v3_15j_loans_ancy',
      "Loans in Ancy's view (692:20429)",
      () => const V3LoansPage(hasBottomNav: false),
      overrides: () => [...loans.providerOverrides(), _view(V3View.partner)],
      clock: Clock.fixed(loans.now),
    ),
    _screen(
      'v3_15j_savings_ancy',
      "Savings in Ancy's view (692:28297)",
      () => const V3SavingsPage(hasBottomNav: false),
      overrides: () => [...savings.providerOverrides(), _view(V3View.partner)],
      clock: Clock.fixed(savings.now),
    ),
    _screen(
      'v3_15j_calendar_day_ancy',
      "Calendar Day in Ancy's view (692:41837)",
      () => const V3CalendarDayPage(hasBottomNav: false),
      overrides: () => calendarDayOverrides(who: V3View.partner),
      clock: Clock.fixed(V3TimeFixture.now),
    ),
    _screen(
      'v3_15j_routines_ancy',
      "Routines in Ancy's view (692:38905)",
      () => const V3RoutinesPage(hasBottomNav: false),
      overrides: () => [...routinesOverrides(), _view(V3View.partner)],
      clock: Clock.fixed(kTimePageNow),
    ),
    _screen(
      'v3_15j_habits_ancy',
      "Habits in Ancy's view, read only (692:40878)",
      () => const V3HabitsPage(hasBottomNav: false, initialWho: V3View.partner),
      overrides: habitsOverrides,
      clock: Clock.fixed(kTimePageNow),
    ),
    _screen(
      'v3_15j_habits_together',
      'Habits in Together (692:41137)',
      () =>
          const V3HabitsPage(hasBottomNav: false, initialWho: V3View.together),
      overrides: habitsOverrides,
      clock: Clock.fixed(kTimePageNow),
    ),
    _screen(
      'v3_15j_todo_ancy',
      "To-do in Ancy's view (692:42849)",
      () => const V3TodoPage(),
      overrides: () => [
        ...todoGoldenOverrides(V3MoreFixture.today()),
        _view(V3View.partner),
      ],
      clock: Clock.fixed(V3MoreFixture.now),
    ),
    _screen(
      'v3_15j_mood_ancy',
      "Mood in Ancy's view, read only (NO-FRAME, V3.15f)",
      () => const V3MoodPage(),
      overrides: () => [
        ...moodGoldenOverrides(moodFrameEntries()),
        _view(V3View.partner),
      ],
      clock: Clock.fixed(V3MoreFixture.now),
    ),
    _screen(
      'v3_15j_accounts_ancy',
      "Accounts in Ancy's view (692:44630)",
      () => const V3AccountsAndCardsPage(),
      overrides: () => [...accounts.providerOverrides(), _view(V3View.partner)],
      clock: Clock.fixed(accounts.now),
    ),
  ];
}
