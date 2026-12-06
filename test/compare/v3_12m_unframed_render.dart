// V3.12m item 5: 393-wide renders of the Phase 12 screens built without a
// design. Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run: flutter test --update-goldens test/compare/v3_12m_unframed_render.dart
import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_gate.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/bills/v3_bills_page.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/documents_widget.dart';
import 'package:cove/v3/home/widgets/free_together_widget.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/home/widgets/mood_widget.dart';
import 'package:cove/v3/home/widgets/routines_widget.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/launch/v3_launch.dart';
import 'package:cove/v3/launch/v3_launch_handoff.dart';
import 'package:cove/v3/savings/saving_fixtures.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../a11y/v3_phase12_a11y_surfaces.dart';
import '../golden/golden_harness.dart';
import '../v3/joining_harness.dart' show JoinScript, joiningOverrides;

const _out = '../../build/compare/V3.12m/unframed';
const _size = Size(393, 852);
const _me = 'user_saba';
const _her = 'user_ancy';
const _saba = V3AvatarPerson(name: 'Saba');
const _ancy = V3AvatarPerson(name: 'Ancy');
final _now = DateTime(2026, 10, 21, 18, 30);

class _On extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

LocalMoodEntry _mood(String member, int level) => LocalMoodEntry(
      id: 'mood_$member',
      homeId: 'h',
      memberId: member,
      date: '2026-10-21',
      level: level,
      fine: level * 20 - 10,
      feelingsJson: '[]',
      isShared: true,
      createdAt: _now,
      updatedAt: _now,
    );

V3MoodWidgetData _moodData(List<LocalMoodEntry> e, {bool partner = true}) => buildMoodWidgetData(
      entries: e,
      viewerId: _me,
      partnerId: partner ? _her : null,
      viewer: _saba,
      partner: partner ? _ancy : null,
      today: _now,
    );

LocalPaper _paper(String name, String? ends, {String kind = 'renews'}) => LocalPaper(
      id: 'p_$name',
      homeId: 'h',
      folderId: 'f',
      name: name,
      ownerMemberId: _me,
      visibility: 'both',
      endsOn: ends,
      kind: kind,
      remindDaysJson: '[30,7]',
      detailsJson: '{}',
      createdAt: _now,
      updatedAt: _now,
    );

V3DocumentsWidgetData _docs(List<LocalPaper> p) =>
    buildDocumentsWidgetData(papers: p, viewerId: _me, today: _now);

V3MissedStackItem _item(V3MissedStackKind kind, String name, double amount, int day) => V3MissedStackItem(
      kind: kind,
      id: '$name|2026-10-$day',
      name: name,
      amount: amount,
      dueDate: DateTime(2026, 10, day),
      dueOn: '2026-10-$day',
    );

Widget _page(Widget child) => Scaffold(
      backgroundColor: V3Colors.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(V3Space.pageMargin),
          child: child,
        ),
      ),
    );

Future<void> _shot(
  WidgetTester tester,
  String name,
  Widget home, {
  List<Override> overrides = const <Override>[],
  Clock? clock,
  Future<void> Function()? after,
  bool settle = true,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = _size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(clock ?? kV3Phase12Clock, () async {
    await tester.pumpWidget(ProviderScope(
      overrides: overrides,
      child: MediaQuery(
        data: const MediaQueryData(size: _size, devicePixelRatio: 2),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          home: home,
        ),
      ),
    ));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
    if (after != null) await after();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_out/$name.png'));
    await tester.pump(const Duration(seconds: 5));
  });
}

Future<void> _launch(WidgetTester tester, String name, Widget first, List<Override> overrides, double atMs,
    {bool shellFlag = true}) async {
  V3Launch.resetForTest();
  V3Launch.enabled = true;
  addTearDown(V3Launch.resetForTest);
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = _size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(kV3Phase12Clock, () async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...overrides,
        if (shellFlag) v3ShellProvider.overrideWith(_On.new),
        coveAppReadyProvider.overrideWith((ref) => true),
      ],
      child: MediaQuery(
        data: const MediaQueryData(size: _size, devicePixelRatio: 2),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => V3LaunchGate(
            exit: const V3LaunchHomeExit(),
            child: V3LaunchRise.page(child: child!),
          ),
          home: first,
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 1760));
    final h = tester.widget<V3LaunchScope>(find.byType(V3LaunchScope)).handoff;
    for (var i = 0; i < 6 && h.mode == V3LaunchMode.pending; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final d = atMs - h.ms;
    if (d > 0) await tester.pump(Duration(microseconds: (d * 1000).round()));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_out/$name.png'));
    await tester.pump(const Duration(seconds: 3));
  });
}

void main() {
  Widget tile(Widget w) => v3Phase12Tile(w);

  testWidgets('01 launch to Welcome, 120 ms into the fade', (t) async {
    await _launch(t, '01_launch_to_welcome_120ms', const V3WelcomeScreen(), joiningOverrides(JoinScript()), 120);
  });
  testWidgets('02 launch to another page, 300 ms into the rise', (t) async {
    await _launch(
      t,
      '02_launch_to_page_300ms',
      const V3BillsPage(hasBottomNav: false),
      V3SavingsFixtures.missedPayment().providerOverrides(),
      300,
      shellFlag: false, // the fixture already turns the v3 flag on
    );
  });
  testWidgets('04 Welcome, Restore and Sign out row', (t) async {
    await _shot(t, '04_welcome_restore_sign_out', const V3WelcomeScreen(),
        overrides: joiningOverrides(JoinScript()), after: () async {
      await t.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await t.pumpAndSettle();
    });
  });
  testWidgets('05 day one all set', (t) async {
    await _shot(
      t,
      '05_day_one_all_set',
      _page(V3DayOneBody(
        picture: V3Art.income,
        headline: 'Start with your money',
        line: 'Three steps and Cove can plan your month.',
        allSetLabel: 'See Money',
        onAllSet: () {},
        steps: [
          V3DayOneStep(title: 'Add your income', subtitle: 'Salary or freelance. Cove plans around it.', done: true, onTap: () {}),
          V3DayOneStep(title: 'Set a monthly budget', subtitle: 'Cove turns it into a daily amount.', done: true, onTap: () {}),
          V3DayOneStep(title: 'Add your first plan', subtitle: 'Dinner, a call, a trip.', done: true, onTap: () {}),
        ],
      )),
    );
  });
  testWidgets('06 day one, a done step', (t) async {
    await _shot(t, '06_day_one_done_step', v3Phase12DayOneDone());
  });

  final mood = <String, V3MoodWidgetData?>{
    'loading': null,
    'nobody': _moodData([]),
    'you_only': _moodData([_mood(_me, 4)]),
    'solo': _moodData([_mood(_me, 4)], partner: false),
  };
  for (final e in mood.entries) {
    testWidgets('mood ${e.key}', (t) async {
      await _shot(t, '10_mood_${e.key}', tile(V3MoodWidget(data: e.value, onTap: () {})), clock: Clock.fixed(_now));
    });
  }
  final docs = <String, V3DocumentsWidgetData?>{
    'loading': null,
    'no_papers': _docs([]),
    'nothing_due': _docs([_paper('Passport', '2028-01-10'), _paper('Will', null)]),
    'ran_out': _docs([_paper('PUC certificate', '2026-10-18', kind: 'ends')]),
  };
  for (final e in docs.entries) {
    testWidgets('docs ${e.key}', (t) async {
      await _shot(t, '11_documents_${e.key}', tile(V3DocumentsWidget(data: e.value, onTap: () {})), clock: Clock.fixed(_now));
    });
  }
  const routines = <String, V3RoutinesWidgetData?>{
    'loading': null,
    'none_set_up': V3RoutinesWidgetData(hasRoutines: false),
    'all_done': V3RoutinesWidgetData(hasRoutines: true, doneToday: 4),
    'none_today': V3RoutinesWidgetData(hasRoutines: true),
  };
  for (final e in routines.entries) {
    testWidgets('routines ${e.key}', (t) async {
      await _shot(t, '12_routines_${e.key}', tile(V3RoutinesWidget(data: e.value, onTap: () {})), clock: Clock.fixed(_now));
    });
  }
  const free = <String, V3FreeTogetherWidgetData?>{
    'loading': null,
    'no_calendar': V3FreeTogetherWidgetData(hasCalendar: false),
    'none_left': V3FreeTogetherWidgetData(hasCalendar: true, weekMinutes: 68 * 60),
  };
  for (final e in free.entries) {
    testWidgets('free ${e.key}', (t) async {
      await _shot(t, '13_free_together_${e.key}', tile(V3FreeTogetherWidget(data: e.value, onTap: () {})), clock: Clock.fixed(_now));
    });
  }

  testWidgets('20 Home with a stack of 2 and its headline', (t) async {
    await _shot(t, '20_home_missed_stack_2', v3Phase12HomeWithNav(), overrides: v3Phase12MissedHomeOverrides(2));
  });
  testWidgets('21 Home with a stack of 5', (t) async {
    await _shot(t, '21_home_missed_stack_5', v3Phase12HomeWithNav(), overrides: v3Phase12MissedHomeOverrides(5));
  });
  final cards = <String, V3MissedStackItem>{
    'bill': _item(V3MissedStackKind.bill, 'Laundry', 1500, 20),
    'saving': _item(V3MissedStackKind.saving, 'Amma & Appa’s gift', 4000, 25),
  };
  for (final e in cards.entries) {
    testWidgets('22 ${e.key} card', (t) async {
      await _shot(
        t,
        '22_stack_${e.key}_card',
        _page(V3MissedStack(items: [e.value], onOpen: (_) {}, onPrimary: (_) {}, onSecondary: (_) {})),
        clock: Clock.fixed(DateTime(2026, 10, 26, 9, 40)),
      );
    });
  }
}
