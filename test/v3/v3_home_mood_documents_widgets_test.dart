import 'dart:convert';
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_edit_sheets.dart';
import 'package:cove/v3/home/v3_home_layout_controller.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/documents_widget.dart';
import 'package:cove/v3/home/widgets/mood_widget.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

const _me = 'user_saba';
const _her = 'user_ancy';
const _saba = V3AvatarPerson(name: 'Saba');
const _ancy = V3AvatarPerson(name: 'Ancy');
final _today = DateTime(2026, 10, 21, 18, 30);

LocalMoodEntry _mood(String member, int level, {bool shared = true, String date = '2026-10-21'}) =>
    LocalMoodEntry(
      id: 'mood_${member}_$date',
      homeId: 'h',
      memberId: member,
      date: date,
      level: level,
      fine: level * 20 - 10,
      feelingsJson: '[]',
      line: 'a private line',
      isShared: shared,
      createdAt: DateTime(2026, 10, 21),
      updatedAt: DateTime(2026, 10, 21),
    );

V3MoodWidgetData _moodData(List<LocalMoodEntry> entries, {bool partner = true}) => buildMoodWidgetData(
      entries: entries,
      viewerId: _me,
      partnerId: partner ? _her : null,
      viewer: _saba,
      partner: partner ? _ancy : null,
      today: _today,
    );

LocalPaper _paper(
  String name,
  String? ends, {
  String kind = 'renews',
  String owner = _me,
  String vis = 'both',
}) =>
    LocalPaper(
      id: 'p_$name',
      homeId: 'h',
      folderId: 'f',
      name: name,
      ownerMemberId: owner,
      visibility: vis,
      endsOn: ends,
      kind: kind,
      remindDaysJson: '[30,7]',
      detailsJson: '{"policy":"SECRET-123","file":"scan_0001.jpg"}',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

V3DocumentsWidgetData _docs(List<LocalPaper> papers, {DateTime? today}) =>
    buildDocumentsWidgetData(papers: papers, viewerId: _me, today: today ?? _today);

Widget _at171(Widget child, {double textScale = 1}) => MediaQuery(
      data: MediaQueryData(
        size: const Size(393, 852),
        textScaler: TextScaler.linear(textScale),
        disableAnimations: true,
      ),
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        home: Scaffold(
          backgroundColor: V3Colors.bg,
          body: SingleChildScrollView(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 171, child: child),
            ),
          ),
        ),
      ),
    );

V3HomeData _homeData({V3MoodWidgetData? mood, V3DocumentsWidgetData? documents}) {
  final now = _today;
  return V3HomeData(
    viewer: _saba,
    partner: _ancy,
    headline: ('Free at 7:30.', 'Movie night?'),
    spent: const V3SpentWidgetData(spent: 38400, budget: 50000),
    bills: const V3BillsWidgetData.empty(monthName: 'October'),
    nextPlan: V3NextPlanWidgetData(now: now),
    todo: const V3TodoWidgetData(openCount: 0, items: <V3TodoItemEntry>[]),
    mood: mood,
    documents: documents,
    // V3.12j: the sheet now lists Routines and Free together too; a snapshot
    // keeps them off the providers.
    routines: const V3RoutinesWidgetData(hasRoutines: false),
    freeTogether: const V3FreeTogetherWidgetData(hasCalendar: false),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  group('registry', () {
    const added = [
      HomeWidgetKind.mood,
      HomeWidgetKind.documents,
      HomeWidgetKind.routines,
      HomeWidgetKind.freeTogether,
    ];

    test('has the four kinds, each small, none in defaultOrder', () {
      for (final k in added) {
        final spec = HomeWidgetRegistry.specFor(k);
        expect(spec.size, HomeWidgetSize.half);
        expect(spec.isTall, isFalse);
        expect(HomeWidgetRegistry.defaultOrder, isNot(contains(k)));
        expect(HomeLayoutState.defaults().orderedKinds, isNot(contains(k)));
      }
      expect(HomeWidgetRegistry.specFor(HomeWidgetKind.mood).displayName, 'Mood');
      expect(HomeWidgetRegistry.specFor(HomeWidgetKind.documents).displayName, 'Documents');
    });

    test('Add a widget order: the four after the others, Money left last', () {
      final order = HomeWidgetRegistry.addAWidgetOrder;
      expect(order.last, HomeWidgetKind.moneyLeft);
      expect(order.toSet(), HomeWidgetKind.values.toSet());
      final i = order.indexOf(HomeWidgetKind.mood);
      expect(order.sublist(i, i + 4), added);
    });

    test('all four are available (Routines and Free together since V3.12j)', () {
      final data = _homeData();
      expect(HomeWidgetRegistry.specFor(HomeWidgetKind.routines).isAvailable(data), isTrue);
      expect(HomeWidgetRegistry.specFor(HomeWidgetKind.freeTogether).isAvailable(data), isTrue);
      expect(HomeWidgetRegistry.specFor(HomeWidgetKind.mood).isAvailable(data), isTrue);
      expect(HomeWidgetRegistry.specFor(HomeWidgetKind.documents).isAvailable(data), isTrue);
    });

    test('addable kinds: Mood and Documents after Savings, gone once placed', () {
      final data = _homeData();
      final state = HomeLayoutState.defaults();
      expect(state.addableKindsFor(data), [
        HomeWidgetKind.mood,
        HomeWidgetKind.documents,
        HomeWidgetKind.routines,
        HomeWidgetKind.freeTogether,
      ]);
      final withMood = state.copyWith(items: [
        ...state.items,
        HomeLayoutItem(kind: HomeWidgetKind.mood, size: HomeWidgetSize.half),
      ]);
      expect(withMood.addableKindsFor(data), [
        HomeWidgetKind.documents,
        HomeWidgetKind.routines,
        HomeWidgetKind.freeTogether,
      ]);
      expect(withMood.visibleKindsFor(data).last, HomeWidgetKind.mood);
    });

    test('a saved layout with an unknown kind: no crash, the others kept', () {
      final raw = jsonEncode([
        {'kind': 'spent', 'size': 'half', 'options': {}},
        {'kind': 'someWidgetFromANewerBuild', 'size': 'half', 'options': {'x': 1}},
        {'kind': 'mood', 'size': 'half', 'options': {}},
        {'kind': 'bills', 'size': 'half', 'options': {}},
        {'kind': 42},
        'garbage',
      ]);
      final state = HomeLayoutState.fromLayoutJson(raw);
      expect(state.hasPersistedRow, isTrue);
      expect(state.orderedKinds, [HomeWidgetKind.spent, HomeWidgetKind.mood, HomeWidgetKind.bills]);
      // The unknown entry is not written back when this build saves.
      expect(state.toLayoutJson(), isNot(contains('someWidgetFromANewerBuild')));
    });

    test('move and remove keep Mood and Documents like the others', () {
      final items = [
        for (final k in [HomeWidgetKind.spent, HomeWidgetKind.mood, HomeWidgetKind.documents])
          HomeLayoutItem(kind: k, size: HomeWidgetSize.half),
      ];
      final moved = reorderVisibleLayoutItems(
        currentItems: items,
        availableKinds: HomeWidgetKind.values.toSet(),
        fromVisibleIndex: 2,
        toVisibleIndex: 0,
      );
      expect(moved.map((i) => i.kind), [HomeWidgetKind.documents, HomeWidgetKind.spent, HomeWidgetKind.mood]);
    });
  });

  group('Mood data', () {
    test('none', () {
      final d = _moodData([]);
      expect((d.myLevel, d.partnerLevel), (null, null));
      expect(d.line, 'How was today?');
      expect(d.label, 'Check in tonight');
      expect(d.semanticLabel, 'Mood: you not yet, Ancy not yet.');
    });

    test('mine only', () {
      final d = _moodData([_mood(_me, 4)]);
      expect(d.line, 'Today');
      expect(d.label, 'You Good · Ancy not yet');
      expect(d.semanticLabel, 'Mood: you good, Ancy not yet.');
    });

    test('hers shared', () {
      final d = _moodData([_mood(_her, 4)]);
      expect(d.partnerLevel, 4);
      expect(d.line, 'How was today?');
      expect(d.label, 'Ancy: Good');
      expect(d.semanticLabel, 'Mood: you not yet, Ancy good.');
    });

    test('hers not shared: the dashed ring, nothing said', () {
      final d = _moodData([_mood(_her, 2, shared: false)]);
      expect(d.partnerLevel, isNull);
      expect(d.label, 'Check in tonight');
    });

    test('both', () {
      final d = _moodData([_mood(_me, 4), _mood(_her, 5)]);
      expect(d.label, 'You Good · Ancy Great');
      expect(d.semanticLabel, 'Mood: you good, Ancy great.');
    });

    test('another day, or a line with no face yet, does not count', () {
      final d = _moodData([
        _mood(_me, 4, date: '2026-10-20'),
        _mood(_her, 0),
      ]);
      expect((d.myLevel, d.partnerLevel), (null, null));
    });

    test('solo: one face', () {
      expect(_moodData([_mood(_me, 3)], partner: false).label, 'You Okay');
      expect(_moodData([], partner: false).semanticLabel, 'Mood: you not yet.');
    });
  });

  group('Documents data', () {
    test('no papers', () {
      final d = _docs([]);
      expect(d.line, 'Nothing here yet');
      expect(d.label, 'Add a document');
    });

    test('papers, none due soon (the page\'s 90-day "Coming up" rule)', () {
      final d = _docs([_paper('Passport', '2027-08-01'), _paper('Will', null)]);
      expect(d.dueSoon, 0);
      expect(d.line, '2 documents');
      expect(d.label, 'Nothing due soon');
    });

    test('one due', () {
      final d = _docs([_paper('Car insurance', '2026-11-22')]);
      expect(d.line, '1 due soon · in 32 days');
      expect(d.label, 'Car insurance RENEWS');
      expect(d.nextDate, DateTime(2026, 11, 22));
      expect(d.semanticLabel, 'Documents: Car insurance renews 22 Nov 2026, in 32 days. 1 due soon.');
    });

    test('several due: the soonest, with its own verb', () {
      final d = _docs([
        _paper('Car insurance', '2026-11-22'),
        _paper('Lease', '2026-11-02', kind: 'ends'),
        _paper('Passport', '2027-08-01'),
      ]);
      expect(d.dueSoon, 2);
      expect(d.line, '2 due soon · in 12 days');
      expect(d.label, 'Lease ENDS');
    });

    test('day count across a month end', () {
      final d = _docs([_paper('Car insurance', '2027-03-01')], today: DateTime(2027, 1, 31));
      expect(d.line, '1 due soon · in 29 days');
      final e = _docs([_paper('Car insurance', '2026-11-01')], today: DateTime(2026, 10, 31, 23, 59));
      expect(e.line, '1 due soon · in 1 day');
    });

    test('past and today use the page\'s words', () {
      expect(_docs([_paper('PUC', '2026-10-18', kind: 'ends')]).label, 'PUC RAN OUT');
      expect(_docs([_paper('PUC', '2026-10-18', kind: 'ends')]).line, '1 due soon · 3 days ago');
      expect(_docs([_paper('PUC', '2026-10-21')]).line, '1 due soon · today');
    });

    test('a partner\'s private paper is not counted', () {
      final d = _docs([_paper('Her lease', '2026-11-02', owner: _her, vis: 'justOwner')]);
      expect(d.papers, 0);
      expect(d.dueSoon, 0);
    });

    test('only the name and the date: nothing from inside a paper', () {
      final d = _docs([_paper('Car insurance', '2026-11-22')]);
      final all = [d.line, d.label, d.semanticLabel].join(' ');
      expect(all, isNot(contains('SECRET')));
      expect(all, isNot(contains('scan_0001')));
    });
  });

  group('Mood widget', () {
    for (final (name, entries, mine, hers, label) in [
      ('none', <LocalMoodEntry>[], null, null, 'CHECK IN TONIGHT'),
      ('mine', [_mood(_me, 4)], 4, null, 'YOU GOOD · ANCY NOT YET'),
      ('hers shared', [_mood(_her, 4)], null, 4, 'ANCY: GOOD'),
      ('hers not shared', [_mood(_her, 4, shared: false)], null, null, 'CHECK IN TONIGHT'),
      ('both', [_mood(_me, 4), _mood(_her, 4)], 4, 4, 'YOU GOOD · ANCY GOOD'),
    ]) {
      testWidgets('faces and label: $name', (tester) async {
        await tester.pumpWidget(_at171(V3MoodWidget(data: _moodData(entries), onTap: () {})));
        expect(find.text(label), findsOneWidget);
        V3MoodWidgetFace face(Key k) => tester.widget<V3MoodWidgetFace>(find.byKey(k));
        expect(face(V3MoodWidget.myFaceKey).level, mine);
        expect(face(V3MoodWidget.partnerFaceKey).level, hers);
        final line = mine == null ? 'How was today?' : 'Today';
        final rich = tester.widget<RichText>(find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText() == line,
        ));
        Color? colour;
        rich.text.visitChildren((span) {
          if (span is TextSpan && span.text == line) colour = span.style?.color;
          return colour == null;
        });
        expect(colour, mine == null ? V3Colors.burnt : V3Colors.graphite);
      });
    }

    testWidgets('semantics spelled out; tap opens; 48 target', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(_at171(V3MoodWidget(
        data: _moodData([_mood(_me, 4), _mood(_her, 4)]),
        onTap: () => taps++,
      )));
      expect(find.bySemanticsLabel('Mood: you good, Ancy good.'), findsOneWidget);
      await tester.tap(find.byKey(V3MoodWidget.cardKey));
      expect(taps, 1);
      final size = tester.getSize(find.byKey(V3MoodWidget.cardKey));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      handle.dispose();
    });

    testWidgets('loading: the title only', (tester) async {
      await tester.pumpWidget(_at171(V3MoodWidget(data: null, onTap: () {})));
      expect(find.text('MOOD'), findsOneWidget);
      expect(find.byType(V3MoodWidgetFace), findsNothing);
    });

    testWidgets('text at 200 percent', (tester) async {
      await tester.pumpWidget(_at171(
        V3MoodWidget(data: _moodData([_mood(_me, 4), _mood(_her, 4)]), onTap: () {}),
        textScale: 2,
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('YOU GOOD · ANCY GOOD'), findsOneWidget);
    });
  });

  group('Documents widget', () {
    testWidgets('next date, line and label; tap opens', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(_at171(V3DocumentsWidget(
        data: _docs([_paper('Car insurance', '2026-11-22'), _paper('Lease', '2026-12-30', kind: 'ends')]),
        onTap: () => taps++,
      )));
      expect(find.text('2 due soon · in 32 days', findRichText: true), findsOneWidget);
      expect(find.text('22 Nov', findRichText: true), findsOneWidget);
      expect(find.text('CAR INSURANCE RENEWS'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Documents: Car insurance renews 22 Nov 2026, in 32 days. 2 due soon.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(V3DocumentsWidget.cardKey));
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('none and nothing due', (tester) async {
      await tester.pumpWidget(_at171(V3DocumentsWidget(data: _docs([]), onTap: () {})));
      expect(find.text('ADD A DOCUMENT'), findsOneWidget);
      await tester.pumpWidget(_at171(V3DocumentsWidget(data: _docs([_paper('Will', null)]), onTap: () {})));
      expect(find.text('NOTHING DUE SOON'), findsOneWidget);
      expect(find.text('1 document', findRichText: true), findsWidgets);
    });

    testWidgets('loading and text at 200 percent', (tester) async {
      await tester.pumpWidget(_at171(V3DocumentsWidget(data: null, onTap: () {})));
      expect(find.text('DOCUMENTS'), findsOneWidget);
      await tester.pumpWidget(_at171(
        V3DocumentsWidget(data: _docs([_paper('Car insurance', '2026-11-22')]), onTap: () {}),
        textScale: 2,
      ));
      expect(tester.takeException(), isNull);
    });

    testWidgets('no private content reaches a log', (tester) async {
      final logged = <String>[];
      final original = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => logged.add(m ?? '');
      try {
        await tester.pumpWidget(_at171(V3DocumentsWidget(
          data: _docs([_paper('Car insurance', '2026-11-22')]),
          onTap: () {},
        )));
        await tester.pumpWidget(_at171(V3MoodWidget(data: _moodData([_mood(_me, 4)]), onTap: () {})));
      } finally {
        debugPrint = original;
      }
      final all = logged.join('\n');
      expect(all, isNot(contains('Car insurance')));
      expect(all, isNot(contains('SECRET')));
      expect(all, isNot(contains('a private line')));
    });

    test('the new files never log or send analytics', () {
      for (final path in [
        'lib/v3/home/v3_home_more_widgets_data.dart',
        'lib/v3/home/widgets/mood_widget.dart',
        'lib/v3/home/widgets/documents_widget.dart',
        'lib/v3/home/widgets/home_small_widget.dart',
      ]) {
        final src = File(path).readAsStringSync();
        for (final bad in ['print(', 'log(', 'analytics', 'Analytics', 'logEvent']) {
          expect(src, isNot(contains(bad)), reason: '$path has $bad');
        }
      }
    });
  });

  group('Add a widget', () {
    Future<void> pumpSheet(WidgetTester tester, double width) async {
      await tester.binding.setSurfaceSize(Size(width, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final data = _homeData(
        mood: _moodData([_mood(_her, 4)]),
        documents: _docs([_paper('Car insurance', '2026-11-22'), _paper('Lease', '2026-12-30')]),
      );
      await tester.pumpWidget(MediaQuery(
        data: MediaQueryData(size: Size(width, 1400), disableAnimations: true),
        child: MaterialApp(
          theme: buildV3GoldenTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
              child: V3AddWidgetSheet(
                data: data,
                addableKinds: HomeLayoutState.defaults().addableKindsFor(data),
                onAddWidget: (_) {},
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('two to a row, 11 apart, 171 wide; no old note', (tester) async {
      await pumpSheet(tester, 393);
      final mood = tester.getRect(find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.mood)));
      final docs = tester.getRect(find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.documents)));
      expect(mood.top, docs.top);
      expect(mood.width, 171);
      expect(docs.width, 171);
      expect(docs.left - mood.right, 11);
      expect(find.text('More come with Routines, Mood and Documents.'), findsNothing);
    });

    testWidgets('previews say what a tap adds', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpSheet(tester, 320);
      expect(find.bySemanticsLabel('Add Mood'), findsOneWidget);
      expect(find.bySemanticsLabel('Add Documents'), findsOneWidget);
      handle.dispose();
    });
  });
}
