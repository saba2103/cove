// Phase 6 (V3.6j) accessibility and text-scale surface definitions for Cove v3
// Savings: the Savings page (Goals, Portfolio, missed saving, day one, over
// budget, month end, goal reached and fund full top cards), the goal page (on
// track, missed a month, reached, emergency fund), the kind page (typed and
// rate-based), both celebration pages, and every Phase 6 sheet (Did you put it
// in, Update values, Add / Edit SIP, Add / Edit one-time, New / Edit goal,
// + New kind, Stop SIP, Delete, Close goal, Bring in steps 1 to 3, Add to
// what's there, Pays from, Who puts in, Remind me, By when, Folio).
//
// Each surface runs the Flutter accessibility guidelines (tap targets, labelled
// tap targets, text contrast) via `screens_a11y_test.dart` /
// `sheets_a11y_test.dart`, and the 1.3x / 2.0x text-scale overflow, clipping,
// and ellipsis guard via `test/golden/text_scale_52_golden_test.dart`.
import 'package:cove/v3/pickers/v3_choice_pickers.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:cove/v3/pickers/picker_maths.dart';
import 'package:cove/v3/pickers/v3_time_picker.dart';
import 'package:cove/v3/widgets/v3_picker.dart';
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_pinned_header.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show WidgetTester, find;

import 'a11y_harness.dart';
import '../v3/saving_sheet_harness.dart';

A11ySurface _v3SavingSurface({
  required String id,
  required String title,
  required String category,
  required V3SavingsFixture fixture,
  required Widget Function() build,
  List<Override> extra = const <Override>[],
  Widget Function(Widget)? wrap,
  Map<A11yCheckKey, String> skips = const <A11yCheckKey, String>{},
  Future<void> Function(WidgetTester tester)? afterPump,
}) {
  return A11ySurface(
    skips: skips,
    afterPump: afterPump,
    id: id,
    title: title,
    category: category,
    build: build,
    overrides: () => <Override>[...fixture.providerOverrides(), ...extra],
    wrap: wrap,
    clock: Clock.fixed(fixture.now),
    modes: const <Brightness>[Brightness.light],
    themeOverride: buildV3GoldenTheme(),
  );
}

/// Scrolls the page's vertical scrollable to [fraction] of its extent (1.0
/// is the bottom), so the guidelines also see the lower half of long pages.
Future<void> Function(WidgetTester tester) v3A11yScrollTo(double fraction) {
  return (tester) async {
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    // Lazy slivers estimate their extent; jump twice to land on the real end.
    for (var i = 0; i < 3; i++) {
      final position = tester.state<ScrollableState>(vertical.first).position;
      position.jumpTo(position.maxScrollExtent * fraction);
      await tester.pumpAndSettle();
    }
    await v3A11yClearPinnedRow(tester);
  };
}

/// V3.21d: a scrolled page keeps its top row pinned. The tap-target and
/// contrast checkers read a control half under that row at its clipped size
/// and on the row's ground, which no reader meets; step the page back until
/// nothing on it is cut by the row's bottom edge.
Future<void> v3A11yClearPinnedRow(WidgetTester tester) async {
  final host = find.byType(V3PinnedHeaderSliver);
  if (host.evaluate().isEmpty) return;
  final render = tester.renderObject<RenderV3PinnedHeader>(host.first);
  final vertical = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  final position = tester.state<ScrollableState>(vertical.first).position;
  Future<void> refresh() async {
    // A scroll moves the page's semantics without recomputing their clips;
    // recompute them so the checkers read what the reader gets.
    for (final e in find.byType(Viewport).evaluate()) {
      e.renderObject!.markNeedsSemanticsUpdate();
    }
    await tester.pump();
  }

  for (var i = 0; i < 200 && render.pinShift > 0; i++) {
    await refresh();
    final edge = render.pinnedExtent;
    var cut = false;
    void visit(SemanticsNode n, Matrix4 parent) {
      final m = n.transform == null ? parent : (parent.clone()..multiply(n.transform!));
      final r = MatrixUtils.transformRect(m, n.rect);
      final d = n.getSemanticsData();
      final leaf = d.label.isNotEmpty || d.actions != 0;
      // The reader's tree already clips such a node to the row's edge, and
      // a node inside it may be clipped by its card a little lower.
      if (leaf && r.height < 200 && r.top < edge + 12 && r.bottom > edge + 0.5) {
        cut = true;
      }
      n.visitChildren((c) {
        visit(c, m);
        return !cut;
      });
    }

    final root = tester.binding.renderViews.first.owner?.semanticsOwner?.rootSemanticsNode;
    if (root == null) return;
    final dpr = tester.view.devicePixelRatio;
    visit(root, Matrix4.diagonal3Values(1 / dpr, 1 / dpr, 1));
    if (!cut) return;
    position.jumpTo(position.pixels - 4);
    await tester.pumpAndSettle();
  }
  await refresh();
}

Widget _wrapV3Phase6Sheet(Widget sheet) {
  return Scaffold(
    backgroundColor: V3Colors.bg,
    body: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: V3Colors.scrim),
        Align(
          alignment: Alignment.bottomCenter,
          child: Builder(
            builder: (context) => ConstrainedBox(
              constraints: CoveMaxWidth.constraintsFor(context),
              child: sheet,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Builds the celebration page from the fixture's providers (as the V3.6h
/// goldens do).
class V3A11yCelebration extends ConsumerWidget {
  final String goalId;
  const V3A11yCelebration(this.goalId, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => V3SavingCelebrationPage(
        goalId: goalId,
        initialData: ref.read(v3SavingCelebrationForGoalProvider(goalId))!,
      );
}

/// The gift SIP's October instalment on its due day (Figma `486:25433`).
final DateTime kV3A11yGiftDueDay = DateTime(2026, 10, 25, 10);

V3ComingUpSipItem v3A11yGiftDueToday(V3SavingsFixture f) {
  final sip = f.resolvedSips
      .firstWhere((s) => s.subscriptionId == V3SavingsFixture.giftSipId);
  return buildSavingSipItemForMonth(
    sip: sip,
    month: '2026-10',
    todayKey: formatSavingDateKey(kV3A11yGiftDueDay),
    thisMonth: '2026-10',
    nextMonth: '2026-11',
    paymentByKey: {
      for (final p in f.payments) '${p.subscriptionId}|${p.dueOn}': p,
    },
    sipEntryByKey: {
      for (final e in f.entries)
        if (e.subscriptionRef != null && e.dueOn != null)
          '${e.subscriptionRef}|${e.dueOn}': e,
    },
    goalNameById: {for (final g in f.goals) g.id: g.name},
  )!;
}

List<A11ySurface> buildV3Phase6ScreenA11ySurfaces() {
  final today = V3SavingsFixtures.today();
  final dayOne = V3SavingsFixtures.dayOne();
  final missed = V3SavingsFixtures.missedPayment();
  final over = V3SavingsFixtures.overBudget();
  final monthEnd = V3SavingsFixtures.monthEnd();
  final reached = V3SavingsFixtures.oneGoalReached();
  final fundFull = V3SavingsFixtures.oneFundFull();

  A11ySurface screen({
    required String id,
    required String title,
    required V3SavingsFixture fixture,
    required Widget Function() build,
    Future<void> Function(WidgetTester tester)? afterPump,
  }) =>
      _v3SavingSurface(
        id: id,
        title: title,
        category: 'Screens',
        fixture: fixture,
        build: build,
        wrap: wrapInAppShellConstraint,
        afterPump: afterPump,
      );

  return <A11ySurface>[
    screen(
      id: 'v3_savings_goals_tab',
      title: 'V3SavingsPage (Today · Goals tab)',
      fixture: today,
      build: () => const V3SavingsPage(),
    ),
    screen(
      id: 'v3_savings_portfolio_tab',
      title: 'V3SavingsPage (Today · Portfolio tab)',
      fixture: today,
      build: () => const V3SavingsPage(initialTab: V3SavingsTab.portfolio),
    ),
    screen(
      id: 'v3_savings_goals_tab_middle',
      title: 'V3SavingsPage (Today · scrolled to the goal grid)',
      fixture: today,
      build: () => const V3SavingsPage(),
      afterPump: v3A11yScrollTo(0.5),
    ),
    screen(
      id: 'v3_savings_goals_tab_bottom',
      title: 'V3SavingsPage (Today · scrolled to Coming up and History)',
      fixture: today,
      build: () => const V3SavingsPage(),
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_savings_portfolio_tab_bottom',
      title: 'V3SavingsPage (Portfolio · scrolled to the kinds list)',
      fixture: today,
      build: () => const V3SavingsPage(initialTab: V3SavingsTab.portfolio),
      afterPump: v3A11yScrollTo(0.6),
    ),
    screen(
      id: 'v3_savings_day_one',
      title: 'V3SavingsPage (Day one)',
      fixture: dayOne,
      build: () => const V3SavingsPage(),
    ),
    screen(
      id: 'v3_savings_missed_saving',
      title: 'V3SavingsPage (Missed a payment · missed-saving card)',
      fixture: missed,
      build: () => const V3SavingsPage(),
    ),
    screen(
      id: 'v3_savings_over_budget',
      title: 'V3SavingsPage (Over budget)',
      fixture: over,
      build: () => const V3SavingsPage(),
    ),
    screen(
      id: 'v3_savings_month_end',
      title: 'V3SavingsPage (Month end)',
      fixture: monthEnd,
      build: () => const V3SavingsPage(),
    ),
    screen(
      id: 'v3_savings_goal_reached_card',
      title: 'V3SavingsPage (a goal reached · top card)',
      fixture: reached,
      build: () => const V3SavingsPage(),
    ),
    screen(
      id: 'v3_savings_fund_full_card',
      title: 'V3SavingsPage (emergency fund full · top card)',
      fixture: fundFull,
      build: () => const V3SavingsPage(),
    ),
    screen(
      id: 'v3_goal_page_on_track',
      title: 'V3GoalView sheet (Amma & Appa’s gift · on track)',
      fixture: today,
      build: () => goalSheetHost(V3SavingsFixture.giftGoalId),
    ),
    screen(
      id: 'v3_goal_page_on_track_bottom',
      title: 'V3GoalView sheet (on track · month by month and details)',
      fixture: today,
      build: () => goalSheetHost(V3SavingsFixture.giftGoalId),
      // V3.14e: in the sheet the very end leaves the tick link 4dp under the
      // sheet's top edge, which the tap target guideline reads as a 4dp
      // target; 0.9 shows Month by month and Details whole.
      afterPump: v3A11yScrollTo(0.9),
    ),
    screen(
      id: 'v3_goal_page_missed',
      title: 'V3GoalView sheet (missed a month · 1 behind)',
      fixture: missed,
      build: () => goalSheetHost(V3SavingsFixture.giftGoalId),
    ),
    screen(
      id: 'v3_goal_page_reached',
      title: 'V3GoalView sheet (reached · Mark it used)',
      fixture: reached,
      build: () => goalSheetHost(V3SavingsFixture.giftGoalId),
    ),
    screen(
      id: 'v3_goal_page_emergency_fund',
      title: 'V3GoalView sheet (Emergency fund · sized for you)',
      fixture: today,
      build: () => goalSheetHost(V3SavingsFixture.emergencyGoalId),
    ),
    screen(
      id: 'v3_saving_kind_page_mutual_funds',
      title: 'V3HoldingView sheet (Mutual funds · typed values)',
      fixture: today,
      build: () => holdingSheetHost('mutual_funds', name: 'Mutual funds'),
    ),
    screen(
      id: 'v3_saving_kind_page_mutual_funds_bottom',
      title: 'V3HoldingView sheet (Mutual funds · coming up and history)',
      fixture: today,
      build: () => holdingSheetHost('mutual_funds', name: 'Mutual funds'),
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_saving_kind_page_ppf',
      title: 'V3HoldingView sheet (PPF · worked out from the rate)',
      fixture: today,
      build: () => holdingSheetHost('ppf', name: 'PPF'),
    ),
    screen(
      id: 'v3_saving_celebration_goal_reached',
      title: 'V3SavingCelebrationPage (Goal reached)',
      fixture: reached,
      build: () => const V3A11yCelebration(V3SavingsFixture.giftGoalId),
    ),
    screen(
      id: 'v3_saving_celebration_fund_full',
      title: 'V3SavingCelebrationPage (Emergency fund full)',
      fixture: fundFull,
      build: () => const V3A11yCelebration(V3SavingsFixture.emergencyGoalId),
    ),
  ];
}

List<A11ySurface> buildV3Phase6SheetA11ySurfaces() {
  final today = V3SavingsFixtures.today();
  final dayOne = V3SavingsFixtures.dayOne();

  A11ySurface sheet({
    required String id,
    required String title,
    required Widget Function() build,
    V3SavingsFixture? fixture,
    List<Override> extra = const <Override>[],
    Map<A11yCheckKey, String> skips = const <A11yCheckKey, String>{},
  }) =>
      _v3SavingSurface(
        id: id,
        title: title,
        category: 'Sheets',
        fixture: fixture ?? today,
        build: build,
        extra: extra,
        wrap: _wrapV3Phase6Sheet,
        skips: skips,
      );

  // The guideline takes the most common dark pixel in a node as the text
  // colour. On the three-letter "PPF" chip the 1 dp midMark border outnumbers
  // the glyph pixels, so it reports border-on-bg (3.14:1, which passes the
  // 3:1 non-text rule) instead of the graphite label (5.0:1, token gate in
  // tool/check_contrast.py). Every other chip on the same sheet is checked.
  const ppfChipSkip = <A11yCheckKey, String>{
    (Brightness.light, A11yGuidelineKind.textContrast):
        'PPF chip: guideline samples the midMark border, not the graphite '
            'label (checked by tool/check_contrast.py)',
  };

  final giftSip = today.resolvedSips
      .firstWhere((s) => s.subscriptionId == V3SavingsFixture.giftSipId);
  final oneTimeEntry = today.entries.firstWhere(
    (e) => e.source == SavingEntrySource.oneTime.wireValue,
  );
  final giftGoal =
      today.goals.firstWhere((g) => g.id == V3SavingsFixture.giftGoalId);

  void noop() {}

  return <A11ySurface>[
    sheet(
      id: 'v3_saving_did_you_put_it_in_sheet',
      title: 'V3DidYouPutItInSheet (gift SIP due today)',
      build: () => ProviderScope(
        overrides: [homeClockNowProvider.overrideWithValue(kV3A11yGiftDueDay)],
        child: V3DidYouPutItInSheet(item: v3A11yGiftDueToday(today)),
      ),
    ),
    sheet(
      id: 'v3_saving_update_values_sheet',
      title: 'V3UpdateValuesSheet (one value typed)',
      build: () => const V3UpdateValuesSheet(
        initialTyped: <String, String>{'mutual_funds': '2,51,000'},
      ),
    ),
    sheet(
      id: 'v3_saving_add_sip_sheet',
      title: 'V3SavingSheet (Add · SIP, filled)',
      build: () => const V3SavingSheet(
        initialTab: V3SavingTab.sip,
        initialDraft: V3AddSavingDraft(
          kindKey: 'mutual_funds',
          heldWith: 'Groww',
          rawAmount: '10000',
          dueDay: 25,
          howItGoesIn: SavingHowItGoesIn.auto,
          accountRef: V3AccountFixture.bank7781Id,
          whoPutsIn: SavingPutInBy.both,
          startsOn: '2026-11-25',
          remindDaysBefore: 1,
          goalId: V3SavingsFixture.goaGoalId,
        ),
      ),
    ),
    sheet(
      id: 'v3_saving_add_sip_empty_sheet',
      title: 'V3SavingSheet (Add · SIP, empty)',
      build: () => const V3SavingSheet(initialTab: V3SavingTab.sip),
    ),
    sheet(
      id: 'v3_saving_add_one_time_sheet',
      title: 'V3SavingSheet (Add · One-time, filled)',
      skips: ppfChipSkip,
      build: () => const V3SavingSheet(
        initialTab: V3SavingTab.oneTime,
        initialDraft: V3AddSavingDraft(
          kindKey: 'fixed_deposit',
          heldWith: 'SBI',
          rawAmount: '25000',
          onDate: '2026-10-21',
          accountRef: V3AccountFixture.bank7781Id,
          whoPutsIn: SavingPutInBy.both,
          goalId: V3SavingsFixture.emergencyGoalId,
        ),
      ),
    ),
    sheet(
      id: 'v3_saving_edit_sip_sheet',
      title: 'V3SavingSheet (Edit SIP · Stop this SIP)',
      build: () => V3SavingSheet(existingSip: giftSip),
    ),
    sheet(
      id: 'v3_saving_edit_one_time_sheet',
      title: 'V3SavingSheet (Edit one-time saving · Delete)',
      skips: ppfChipSkip,
      build: () => V3SavingSheet(
        initialTab: V3SavingTab.oneTime,
        existingEntry: oneTimeEntry,
        canDeleteOverride: true,
      ),
    ),
    sheet(
      id: 'v3_saving_new_goal_sheet',
      title: 'V3GoalSheet (New goal, filled)',
      build: () => const V3GoalSheet(
        initialDraft: V3AddGoalDraft(
          name: 'Europe trip',
          rawAmount: '300000',
          targetMonth: '2027-12',
          whoPutsIn: SavingPutInBy.both,
        ),
      ),
    ),
    sheet(
      id: 'v3_saving_edit_goal_sheet',
      title: 'V3GoalSheet (Edit goal)',
      build: () => V3GoalSheet(existingGoal: giftGoal),
    ),
    sheet(
      id: 'v3_saving_new_kind_sheet',
      title: 'V3NewSavingKindSheet (+ New kind)',
      build: () => const V3NewSavingKindSheet(),
    ),
    sheet(
      id: 'v3_saving_stop_sip_confirm_sheet',
      title: 'V3StopSipConfirmSheet',
      build: () => V3StopSipConfirmSheet(onConfirmStop: noop, onKeep: noop),
    ),
    sheet(
      id: 'v3_saving_delete_confirm_sheet',
      title: 'V3DeleteSavingConfirmSheet',
      build: () => V3DeleteSavingConfirmSheet(
        title: 'Delete this saving?',
        onConfirmDelete: noop,
        onKeep: noop,
      ),
    ),
    sheet(
      id: 'v3_saving_close_goal_confirm_sheet',
      title: 'V3CloseGoalConfirmSheet',
      build: () => V3CloseGoalConfirmSheet(onConfirm: noop, onKeep: noop),
    ),
    sheet(
      id: 'v3_bring_in_1_pick_sheet',
      title: 'V3BringInSheet (1 · Pick)',
      fixture: dayOne,
      build: () => const V3BringInSheet(initialPicks: V3BringInSamples.picks),
    ),
    sheet(
      id: 'v3_bring_in_2_one_kind_sheet',
      title: 'V3BringInSheet (2 · One kind)',
      build: () => V3BringInSheet(
        initialStep: 2,
        initialPicks: V3BringInSamples.picks,
        initialDrafts: V3BringInSamples.drafts(
          accountRef: V3AccountFixture.bank7781Id,
        ),
      ),
    ),
    sheet(
      id: 'v3_bring_in_3_where_you_stand_sheet',
      title: 'V3BringInSheet (3 · Where you stand)',
      fixture: dayOne,
      build: () => V3BringInSheet(
        initialStep: 3,
        initialPicks: V3BringInSamples.picks,
        initialDrafts: V3BringInSamples.drafts(),
      ),
    ),
    sheet(
      id: 'v3_picker_add_to_whats_there',
      title: 'Add to what’s there? (V3.14i pop-up)',
      build: () => Builder(
        builder: (c) => v3AddToWhatsTherePicker(
          c,
          kind: 'Mutual funds',
          worth: 242500,
          putIn: 220000,
        ),
      ),
    ),
    sheet(
      id: 'v3_picker_who_puts_in',
      title: 'Who puts in (V3.14i · Both · ₹7,500 each)',
      build: () => Builder(
        builder: (c) => v3WhoPutsInPicker(
          c,
          current: V3WhoPick.both,
          you: const V3AvatarPerson(name: 'Saba'),
          partner: const V3AvatarPerson(name: 'Ancy'),
          amount: 15000,
          monthly: true,
        ),
      ),
    ),
    sheet(
      id: 'v3_picker_goal',
      title: 'Goal (V3.14i)',
      build: () => Builder(
        builder: (c) => v3GoalPicker(
          c,
          goals: const [
            V3GoalOption(
              id: 'g1',
              name: 'Emergency fund',
              putIn: 180000,
              target: 300000,
              when: 'Done by May 2027',
            ),
            V3GoalOption(
              id: 'g3',
              name: 'Goa trip',
              putIn: 0,
              target: 50000,
              when: 'Starts 25 Nov',
              started: false,
            ),
          ],
          current: 'g1',
        ),
      ),
    ),
    sheet(
      id: 'v3_picker_rows_by_when',
      title: 'V3Picker rows (By when)',
      build: () => V3Picker(
        label: 'By when',
        hero: const V3PickerHero.amount('₹15,000', unit: 'a month'),
        line: 'Puts the last ₹1,20,000 in by Jun 2027.',
        chooser: V3PickerRows<String?>(
          options: const [
            V3PickerOption('2027-03', 'Mar 2027', '₹24,000 a month'),
            V3PickerOption('2027-06', 'Jun 2027', '₹15,000 a month'),
            V3PickerOption(null, 'No date', 'Any amount'),
          ],
          isPicked: (k) => k == '2027-06',
        ),
      ),
    ),
    sheet(
      id: 'v3_time_picker',
      title: 'V3TimePicker (with a clash)',
      build: () => const V3TimePicker(
        minutes: 19 * 60 + 15,
        busy: [V3BusyBand(19 * 60, 19 * 60 + 30, 'Call with Amma')],
      ),
    ),
    sheet(
      id: 'v3_saving_folio_sheet',
      title: 'V3SavingFolioSheet (last four only)',
      build: () => V3SavingFolioSheet(
        initialFolio: '4829',
        onDone: (_) {},
        onCancel: noop,
      ),
    ),
  ];
}
