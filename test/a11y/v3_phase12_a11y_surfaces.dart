// Phase 12 (V3.12l) accessibility and text-scale surfaces: the screens and
// sheets Phase 12 added or changed. Welcome ('v3_join_welcome'), every tab's
// day one ('*_day_one', 'v3_home_day_one_v3') and the pages' own missed cards
// were already surfaces and now draw the Phase 12 design.
//
// Each surface runs the Flutter accessibility guidelines (tap targets,
// labelled tap targets, text contrast) via `screens_a11y_test.dart` /
// `sheets_a11y_test.dart`, and the 1.3x / 2.0x overflow, clip and ellipsis
// guard via `test/golden/text_scale_52_golden_test.dart` (none of these ids
// is a golden id there, so no new golden files).
import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_gate.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/documents_widget.dart';
import 'package:cove/v3/home/widgets/free_together_widget.dart';
import 'package:cove/v3/home/widgets/mood_widget.dart';
import 'package:cove/v3/home/widgets/routines_widget.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/joining/v3_welcome_wheel.dart';
import 'package:cove/v3/launch/v3_launch.dart';
import 'package:cove/v3/savings/saving_fixtures.dart';
import 'package:cove/v3/shell/v3_nav.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show WidgetTester, find;

import 'a11y_harness.dart';
import 'v3_phase7_a11y_surfaces.dart' show v3A11yHomeTimeOverrides, wrapV3Phase7Sheet;
import '../v3/joining_harness.dart' show JoinScript, joiningOverrides;

/// Wed 21 Oct 2026, 18:30 (the frames' evening; the Time fixture's today).
final Clock kV3Phase12Clock = Clock.fixed(V3SavingsFixtures.today().now);

const V3AvatarPerson _saba = V3AvatarPerson(name: 'Saba');
const V3AvatarPerson _ancy = V3AvatarPerson(name: 'Ancy');

// --- The four widgets' data (set and empty) ---------------------------------

const V3MoodWidgetData kV3Phase12MoodSet =
    V3MoodWidgetData(viewer: _saba, partner: _ancy, myLevel: 5, partnerLevel: 4);
const V3MoodWidgetData kV3Phase12MoodEmpty = V3MoodWidgetData(viewer: _saba, partner: _ancy);

final V3DocumentsWidgetData kV3Phase12DocsSet = V3DocumentsWidgetData(
  papers: 3,
  dueSoon: 2,
  nextName: 'Car insurance',
  nextDate: DateTime(2026, 11, 22),
  nextDaysLeft: 32,
  nextVerbCaps: 'RENEWS',
);
const V3DocumentsWidgetData kV3Phase12DocsEmpty = V3DocumentsWidgetData(papers: 0);

const V3RoutinesWidgetData kV3Phase12RoutinesSet = V3RoutinesWidgetData(
  hasRoutines: true,
  left: 4,
  nextTitle: "Lyla and Cabo's dinner",
  nextStartMinute: 18 * 60 + 35,
  nextOwner: V3TimeOwner.partner,
  ownerPeople: [_ancy],
  partnerName: 'Ancy',
);
const V3RoutinesWidgetData kV3Phase12RoutinesEmpty = V3RoutinesWidgetData(hasRoutines: false);

const V3FreeTogetherWidgetData kV3Phase12FreeSet = V3FreeTogetherWidgetData(
  hasCalendar: true,
  windowsToday: [30, 30, 60],
  startMinute: 19 * 60,
  endMinute: 19 * 60 + 30,
  weekMinutes: 70 * 60,
);
const V3FreeTogetherWidgetData kV3Phase12FreeEmpty = V3FreeTogetherWidgetData(hasCalendar: false);

// --- The missed stack -------------------------------------------------------

V3MissedStackItem _missed(V3MissedStackKind kind, String name, double amount, int day) => V3MissedStackItem(
  kind: kind,
  id: '$name|2026-10-$day',
  name: name,
  amount: amount,
  dueDate: DateTime(2026, 10, day),
  dueOn: '2026-10-${day.toString().padLeft(2, '0')}',
);

/// The demo's five missed payments, oldest kinds first (EMI, saving, bills).
final List<V3MissedStackItem> kV3Phase12MissedFive = <V3MissedStackItem>[
  _missed(V3MissedStackKind.emi, 'Wedding loan', 25201, 15),
  _missed(V3MissedStackKind.saving, 'Amma & Appa’s gift', 4000, 16),
  _missed(V3MissedStackKind.bill, 'Laundry', 1500, 17),
  _missed(V3MissedStackKind.bill, 'Car insurance', 3600, 18),
  _missed(V3MissedStackKind.bill, 'Pet daycare', 8000, 19),
];

/// Home (Time fixture, Wed 21 Oct) with [items] in the missed stack.
List<Override> v3Phase12MissedHomeOverrides(int n) {
  final sub = V3SavingsFixtures.today().subscriptions.first;
  return <Override>[
    ...v3A11yHomeTimeOverrides(),
    v3HomeMissedPaymentProvider.overrideWithValue(
      V3MissedPaymentCardData(oldestCommitment: sub, dueDate: DateTime(2026, 10, 15), totalCount: n),
    ),
    v3HomeMissedStackProvider.overrideWithValue(kV3Phase12MissedFive.take(n).toList()),
  ];
}

// --- Edit Home with the four added -------------------------------------------

class _FourAddedLayout extends V3HomeLayoutNotifier {
  @override
  HomeLayoutState build() {
    final base = HomeLayoutState.defaults();
    return base.copyWith(items: [
      ...base.items,
      for (final k in kV3Phase12FourKinds) HomeLayoutItem(kind: k, size: HomeWidgetSize.half),
    ]);
  }
}

class _Editing extends V3HomeEditingNotifier {
  @override
  bool build() => true;
}

const List<HomeWidgetKind> kV3Phase12FourKinds = <HomeWidgetKind>[
  HomeWidgetKind.mood,
  HomeWidgetKind.documents,
  HomeWidgetKind.routines,
  HomeWidgetKind.freeTogether,
];

List<Override> _fourWidgetOverrides() => <Override>[
  v3MoodWidgetDataProvider.overrideWithValue(kV3Phase12MoodSet),
  v3DocumentsWidgetDataProvider.overrideWithValue(kV3Phase12DocsSet),
  v3RoutinesWidgetDataProvider.overrideWithValue(kV3Phase12RoutinesSet),
  v3FreeTogetherWidgetDataProvider.overrideWithValue(kV3Phase12FreeSet),
];

/// The Add a widget sheet's preview data, with the four set.
V3HomeData v3Phase12AddWidgetData() => V3HomeData(
  viewer: _saba,
  partner: _ancy,
  headline: ('Free at 7:30.', 'Movie night?'),
  spent: const V3SpentWidgetData(spent: 38400, budget: 50000),
  bills: const V3BillsWidgetData.empty(monthName: 'October'),
  nextPlan: V3NextPlanWidgetData(now: DateTime(2026, 10, 21, 18, 30)),
  todo: const V3TodoWidgetData(openCount: 0, items: <V3TodoItemEntry>[]),
  mood: kV3Phase12MoodSet,
  documents: kV3Phase12DocsSet,
  routines: kV3Phase12RoutinesSet,
  freeTogether: kV3Phase12FreeSet,
);

// --- Wrappers ----------------------------------------------------------------

A11ySurface _surface({
  required String id,
  required String title,
  required String category,
  required Widget Function() build,
  required List<Override> Function() overrides,
  Widget Function(Widget)? wrap,
  Future<void> Function(WidgetTester tester)? afterPump,
}) => A11ySurface(
  id: id,
  title: title,
  category: category,
  build: build,
  overrides: overrides,
  wrap: wrap,
  afterPump: afterPump,
  clock: kV3Phase12Clock,
  modes: const <Brightness>[Brightness.light],
  themeOverride: buildV3GoldenTheme(),
);

/// A Home tile 171 wide (the frames' half width at 393).
Widget v3Phase12Tile(Widget child) => Scaffold(
  backgroundColor: V3Colors.bg,
  body: SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(V3Space.pageMargin),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 171, child: child),
      ),
    ),
  ),
);

/// Home with the bottom bar (Home selected), as in the shell.
Widget v3Phase12HomeWithNav() => Scaffold(
  backgroundColor: V3Colors.bg,
  body: Stack(
    fit: StackFit.expand,
    children: [
      const Positioned.fill(child: V3Home()),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: V3Nav(selected: V3NavPlace.home, onSelect: (_) {}, onAdd: () {}),
      ),
    ],
  ),
);

/// A day-one page whose first step is done (a check and "Done").
Widget v3Phase12DayOneDone() => Scaffold(
  backgroundColor: V3Colors.bg,
  body: SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(V3Space.pageMargin),
      child: V3DayOneBody(
        picture: V3Art.income,
        headline: 'Start with your money',
        line: 'Three steps and Cove can plan your month.',
        steps: [
          V3DayOneStep(title: 'Add your income', subtitle: 'Salary or freelance. Cove plans around it.', done: true, onTap: () {}),
          V3DayOneStep(title: 'Set a monthly budget', subtitle: 'Cove turns it into a daily amount.', onTap: () {}),
          V3DayOneStep(title: 'Add your first plan', subtitle: 'Dinner, a call, a trip.', onTap: () {}),
        ],
      ),
    ),
  ),
);

Future<void> Function(WidgetTester) _turnWheel(int steps) => (tester) async {
  tester.state<V3WelcomeWheelState>(find.byType(V3WelcomeWheel)).turn(steps, byUser: true);
  await tester.pumpAndSettle();
};

/// The Phase 12 screens.
List<A11ySurface> buildV3Phase12ScreenA11ySurfaces() {
  A11ySurface screen(
    String id,
    String title,
    Widget Function() build, {
    List<Override> Function()? overrides,
    Future<void> Function(WidgetTester tester)? afterPump,
  }) => _surface(
    id: id,
    title: title,
    category: 'Screens',
    build: build,
    overrides: overrides ?? () => const <Override>[],
    wrap: wrapInAppShellConstraint,
    afterPump: afterPump,
  );

  return <A11ySurface>[
    screen(
      'v3_launch_page',
      'V3LaunchPage, the still lockup on burnt (692:47771)',
      () => const V3LaunchPage(t: CoveLaunchMotion.totalMs),
      overrides: () => [coveAppReadyProvider.overrideWithValue(true)],
    ),
    for (final (n, page) in const [(2, 'v3_join_welcome_2'), (3, 'v3_join_welcome_3')])
      screen(
        page,
        'V3WelcomeScreen, wheel on feature $n (${n == 2 ? '692:47678' : '692:47720'})',
        () => const V3WelcomeScreen(),
        overrides: () => joiningOverrides(JoinScript()),
        afterPump: _turnWheel(n - 1),
      ),
    screen(
      'v3_home_names_nav',
      'V3Home with the bar: Saba ∞ Ancy, the Home loop (692:12683)',
      v3Phase12HomeWithNav,
      overrides: v3A11yHomeTimeOverrides,
    ),
    for (final n in const [3, 5])
      screen(
        'v3_home_missed_stack_$n',
        'V3Home, missed stack of $n (${n == 3 ? '692:12915' : 'no frame'})',
        v3Phase12HomeWithNav,
        overrides: () => v3Phase12MissedHomeOverrides(n),
      ),
    screen(
      'v3_home_spent_over_budget_v312',
      'V3Home, Spent over budget: warning and words (692:12702)',
      v3Phase12HomeWithNav,
      overrides: () => [
        ...v3A11yHomeTimeOverrides(),
        v3SpentWidgetDataProvider.overrideWithValue(
          const V3SpentWidgetData(spent: 52340, budget: 50000, isAheadOfPace: true),
        ),
      ],
    ),
    screen(
      'v3_home_edit_four_added',
      'V3Home, Edit Home with Mood, Documents, Routines, Free together (692:12819)',
      v3Phase12HomeWithNav,
      overrides: () => [
        ...v3A11yHomeTimeOverrides(),
        ..._fourWidgetOverrides(),
        v3HomeLayoutProvider.overrideWith(_FourAddedLayout.new),
        v3HomeEditingProvider.overrideWith(_Editing.new),
      ],
    ),
    screen('v3_day_one_done_step', 'V3DayOneBody, first step done (692:47975)', v3Phase12DayOneDone),
    screen(
      'v3_spent_widget_over_budget_171',
      'V3SpentWidget over budget at 171 (692:12702)',
      () => v3Phase12Tile(
        const V3SpentWidget(data: V3SpentWidgetData(spent: 52340, budget: 50000, isAheadOfPace: true)),
      ),
    ),
    screen(
      'v3_mood_widget_set_171',
      'V3MoodWidget, both checked in (692:12910)',
      () => v3Phase12Tile(V3MoodWidget(data: kV3Phase12MoodSet, onTap: () {})),
    ),
    screen(
      'v3_mood_widget_empty_171',
      'V3MoodWidget, nobody yet (no frame)',
      () => v3Phase12Tile(V3MoodWidget(data: kV3Phase12MoodEmpty, onTap: () {})),
    ),
    screen(
      'v3_documents_widget_set_171',
      'V3DocumentsWidget, 2 due soon (692:12911)',
      () => v3Phase12Tile(V3DocumentsWidget(data: kV3Phase12DocsSet, onTap: () {})),
    ),
    screen(
      'v3_documents_widget_empty_171',
      'V3DocumentsWidget, no papers (no frame)',
      () => v3Phase12Tile(V3DocumentsWidget(data: kV3Phase12DocsEmpty, onTap: () {})),
    ),
    screen(
      'v3_routines_widget_set_171',
      'V3RoutinesWidget, next and 4 left (692:12912)',
      () => v3Phase12Tile(V3RoutinesWidget(data: kV3Phase12RoutinesSet, onTap: () {})),
    ),
    screen(
      'v3_routines_widget_empty_171',
      'V3RoutinesWidget, nothing set up (no frame)',
      () => v3Phase12Tile(V3RoutinesWidget(data: kV3Phase12RoutinesEmpty, onTap: () {})),
    ),
    screen(
      'v3_free_together_widget_set_171',
      'V3FreeTogetherWidget, 3 short gaps (692:12913)',
      () => v3Phase12Tile(V3FreeTogetherWidget(data: kV3Phase12FreeSet, onTap: () {})),
    ),
    screen(
      'v3_free_together_widget_empty_171',
      'V3FreeTogetherWidget, no plans (no frame)',
      () => v3Phase12Tile(V3FreeTogetherWidget(data: kV3Phase12FreeEmpty, onTap: () {})),
    ),
  ];
}

/// The Phase 12 sheets.
List<A11ySurface> buildV3Phase12SheetA11ySurfaces() => <A11ySurface>[
  _surface(
    id: 'v3_add_widget_sheet_four',
    title: 'V3AddWidgetSheet listing Mood, Documents, Routines, Free together (692:12858)',
    category: 'Sheets',
    build: () => V3Sheet(
      onDismiss: () {},
      child: V3AddWidgetSheet(
        data: v3Phase12AddWidgetData(),
        addableKinds: kV3Phase12FourKinds,
        onAddWidget: (_) {},
      ),
    ),
    overrides: () => const <Override>[],
    wrap: wrapV3Phase7Sheet,
  ),
];
