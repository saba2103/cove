// V3.12m item 2: the 3.1.0-alpha.1 real-data check.
// 1. A lived-in v22 phone (`phase12V22File`: V3.10i's seed plus a missed
//    by-you bill, EMI and SIP and an over-budget November; no phone database
//    was read) opened by this build: nothing lost, and the new Home draws
//    from it with real numbers: Spent over budget (28 Nov) and under (20
//    Dec), the missed stack with a bill, an EMI and a saving, and the Mood,
//    Documents, Routines and Free together widgets once added.
// 2. A fresh database: every tab shows day one ("START HERE").
// 3. A fresh install (signed in, no home) shows Welcome.
// Set COVE_SHOTS=1 to also write 393-wide screenshots of Home to
// build/compare/V3.12m/real_data/.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/auth/auth_gate.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts_and_cards_page.dart';
import 'package:cove/v3/bills/v3_bills_page.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/documents_widget.dart';
import 'package:cove/v3/home/widgets/free_together_widget.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/home/widgets/mood_widget.dart';
import 'package:cove/v3/home/widgets/routines_widget.dart';
import 'package:cove/v3/income/v3_income_page.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/loans/v3_loans_page.dart';
import 'package:cove/v3/money/v3_money_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/savings/v3_savings_page.dart';
import 'package:cove/v3/shell/v3_nav.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/spends/category_settings.dart';
import 'package:cove/v3/spends/v3_spends_page.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/v3_time_tab.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/v3_documents_common.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../helpers/phase12_figures.dart';

final DateTime _nov28 = p12Clocks[1];
final DateTime _dec20 = p12Clocks[3];
const Size _size = Size(393, 852);
final bool _shots = Platform.environment['COVE_SHOTS'] == '1';

class _On extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

Future<void> _wait(WidgetTester tester, bool Function() done, {int tries = 80}) async {
  for (var i = 0; i < tries && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (!_shots) return;
  final ro = tester.binding.renderViews.first;
  final layer = ro.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & (ro.size * 2));
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final f = File('build/compare/V3.12m/real_data/$name.png')..createSync(recursive: true);
    f.writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void _view(WidgetTester tester) {
  tester.view
    ..physicalSize = _size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

Widget _app(ProviderContainer c, Widget home) => UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        home: V3ToastHost(autoDismiss: false, child: home),
      ),
    );

Widget _homeWithNav() => Scaffold(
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

const List<HomeWidgetKind> _four = <HomeWidgetKind>[
  HomeWidgetKind.mood,
  HomeWidgetKind.documents,
  HomeWidgetKind.routines,
  HomeWidgetKind.freeTogether,
];

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3CategorySettingsNotifier.resetTestState();
    V3HomeLayoutNotifier.resetTestState();
  });

  /// Opens the lived-in v22 copy at [now], adds the four new widgets the way
  /// Add a widget does, draws Home, and returns what it read.
  Future<void> drawHome(WidgetTester tester, DateTime now, String shot,
      Future<void> Function(ProviderContainer c) check) async {
    late Directory dir;
    late AppDatabase db;
    late ProviderContainer c;
    late int rowsBefore;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('cove_v312m_');
      final file = await phase12V22File(dir, 'phone.sqlite');
      db = AppDatabase(NativeDatabase(file));
      rowsBefore = await _rows(db);
      c = await phase12Container(db, now);
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        c.dispose();
        await db.close();
        await dir.delete(recursive: true);
      });
    });

    await loadV3GoldenAssets(tester);
    _view(tester);
    await withClock(Clock.fixed(now), () async {
      await tester.pumpWidget(_app(c, _homeWithNav()));
      await _wait(tester, () => find.byType(V3MissedStack).evaluate().isNotEmpty ||
          find.textContaining('SPENT').evaluate().isNotEmpty);
      for (final k in _four) {
        unawaited(c.read(v3HomeLayoutProvider.notifier).addWidgetAtEnd(k));
        await _wait(tester, () => c.read(v3HomeLayoutProvider).orderedKinds.contains(k));
      }
      await _wait(tester, () => find.byType(V3FreeTogetherWidget).evaluate().isNotEmpty);
      await _wait(tester, () => false, tries: 10);
      await check(c);
      await _shot(tester, '${shot}_top');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await tester.pump(const Duration(milliseconds: 400));
      await _shot(tester, '${shot}_widgets');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000));
      await tester.pump(const Duration(milliseconds: 400));
      await _shot(tester, '${shot}_new_widgets');
    });
    await tester.runAsync(() async {
      // Nothing lost: adding the widgets wrote one layout row; nothing else.
      expect(await _rows(db), rowsBefore + 1);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 1));
  }

  group('1. the lived-in v22 phone', () {
    testWidgets('28 Nov: Spent over budget, as an error, with real numbers', (tester) async {
      await drawHome(tester, _nov28, 'nov28', (c) async {
        expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(22),
        reason: 'no migration in Phase 12; v23 came in V3.18b');
        final spent = c.read(v3SpentWidgetDataProvider);
        expect(spent.isOverBudget, isTrue);
        expect(spent.spent, greaterThan(spent.budget!));
        expect(find.textContaining('over'), findsWidgets);
        printOnFailure('Spent ${spent.spent} of ${spent.budget}');
      });
    });

    testWidgets('20 Dec: Spent under budget; the stack holds a bill, an EMI and '
        'a saving; the four new widgets draw from the records', (tester) async {
      await drawHome(tester, _dec20, 'dec20', (c) async {
        final spent = c.read(v3SpentWidgetDataProvider);
        expect(spent.isOverBudget, isFalse);
        expect(spent.spent, greaterThan(0));

        final stack = c.read(v3HomeMissedStackProvider);
        expect(stack.map((i) => i.kind).toSet(), containsAll(V3MissedStackKind.values));
        expect(find.byType(V3MissedStack), findsOneWidget);

        final mood = c.read(v3MoodWidgetDataProvider);
        final docs = c.read(v3DocumentsWidgetDataProvider);
        final routines = c.read(v3RoutinesWidgetDataProvider);
        final free = c.read(v3FreeTogetherWidgetDataProvider);
        expect(mood, isNotNull);
        expect(docs, isNotNull);
        expect(docs!.papers, greaterThan(0), reason: 'the seed holds papers');
        expect(routines, isNotNull);
        expect(routines!.hasRoutines, isTrue, reason: 'the seed holds routines');
        expect(free, isNotNull);
        expect(free!.hasCalendar, isTrue, reason: 'the seed holds plans');
        for (final t in [V3MoodWidget, V3DocumentsWidget, V3RoutinesWidget, V3FreeTogetherWidget]) {
          expect(find.byType(t), findsOneWidget, reason: '$t');
        }
        // ignore: avoid_print
        print('V3.12m real data 20 Dec: spent ${spent.spent} of ${spent.budget}; '
            'stack ${stack.length} (${stack.map((i) => i.kind.name).join(', ')}); '
            'mood mine ${mood!.myLevel} partner ${mood.partnerLevel}; papers ${docs.papers} due ${docs.dueSoon}; '
            'routines left ${routines.left} done ${routines.doneToday}; '
            'free windows ${free.windowsToday} week ${free.weekMinutes} min');
      });
    });
  });

  group('2. a fresh database: day one on every tab', () {
    final pages = <String, Widget Function()>{
      'Home': () => const V3Home(),
      'Money': () => const V3MoneyPage(hasBottomNav: false),
      'Income': () => const V3IncomePage(hasBottomNav: false),
      'Spends': () => const V3SpendsPage(hasBottomNav: false),
      'Bills': () => const V3BillsPage(hasBottomNav: false),
      'Loans': () => const V3LoansPage(hasBottomNav: false),
      'Savings': () => const V3SavingsPage(hasBottomNav: false),
      'Time': () => const V3TimeTab(),
      'Routines': () => const V3RoutinesPage(hasBottomNav: false),
      'Habits': () => const V3HabitsPage(hasBottomNav: false),
      'To-do': () => const V3TodoPage(hasBottomNav: false),
      'Mood': () => const V3MoodPage(hasBottomNav: false),
      'Documents': () => const V3DocumentsPage(hasBottomNav: false),
      'Accounts and cards': () => const V3AccountsAndCardsPage(hasBottomNav: false),
    };
    for (final e in pages.entries) {
      testWidgets(e.key, (tester) async {
        late AppDatabase db;
        late ProviderContainer c;
        await tester.runAsync(() async {
          db = AppDatabase(NativeDatabase.memory());
          await db.into(db.localHomes).insert(LocalHome(
                id: p12Home,
                name: 'Our home',
                currency: 'INR',
                createdAt: _dec20,
                createdBy: p12Saba,
              ));
          c = await phase12Container(db, _dec20, extra: [
            deviceLockProvider.overrideWithValue(_Lock()),
            paperLockIsWebProvider.overrideWithValue(false),
          ]);
        });
        addTearDown(() async {
          await tester.runAsync(() async {
            c.dispose();
            await db.close();
          });
        });
        await loadV3GoldenAssets(tester);
        _view(tester);
        await withClock(Clock.fixed(_dec20), () async {
          await tester.pumpWidget(_app(c, e.value()));
          // V3.19i: Routines and Habits are empty pages (change 68): HOW IT SHOWS.
          final mark = const {'Routines', 'Habits'}.contains(e.key) ? 'HOW IT SHOWS' : 'START HERE';
          await _wait(tester, () => find.text(mark).evaluate().isNotEmpty ||
              find.byKey(V3DocumentsLockGate.unlockKey).evaluate().isNotEmpty);
          if (find.byKey(V3DocumentsLockGate.unlockKey).evaluate().isNotEmpty) {
            // Documents is behind the phone's lock: unlock it, as on a phone.
            await tester.tap(find.byKey(V3DocumentsLockGate.unlockKey));
            await _wait(tester, () => find.text('START HERE').evaluate().isNotEmpty);
          }
          expect(find.text(mark), findsWidgets,
              reason: '${e.key} day one: ${[for (final t in tester.widgetList<Text>(find.byType(Text))) t.data].join(' | ')}');
        });
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 1));
      });
    }
  });

  testWidgets('3. a fresh install, signed in with no home, shows Welcome', (tester) async {
    late AppDatabase db;
    late ProviderContainer c;
    await tester.runAsync(() async {
      db = AppDatabase(NativeDatabase.memory());
      c = await phase12Container(db, _dec20, extra: [
        v3ShellProvider.overrideWith(_On.new),
      ]);
    });
    final scoped = c;
    addTearDown(() async {
      await tester.runAsync(() async {
        c.dispose();
        await db.close();
      });
    });
    await loadV3GoldenAssets(tester);
    _view(tester);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: scoped,
      child: MaterialApp(theme: buildV3GoldenTheme(), home: const AuthGate()),
    ));
    await _wait(tester, () => find.byType(V3WelcomeScreen).evaluate().isNotEmpty);
    expect(find.byType(V3WelcomeScreen), findsOneWidget);
    expect(find.byKey(V3WelcomeScreen.startKey), findsOneWidget);
    expect(c.read(authProvider).value?.id, p12Saba);
    expect(await tester.runAsync(() => scoped.read(userHomesProvider.future)), isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 1));
  });
}

class _Lock implements DeviceLock {
  @override
  Future<bool> hasScreenLock() async => true;
  @override
  Future<bool> authenticate(String reason) async => true;
}

Future<int> _rows(AppDatabase db) async {
  var n = 0;
  for (final r in await db
      .customSelect("SELECT name FROM sqlite_master WHERE type='table' "
          "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%';")
      .get()) {
    n += (await db.customSelect('SELECT COUNT(*) AS n FROM "${r.read<String>('name')}";').getSingle())
        .read<int>('n');
  }
  return n;
}
