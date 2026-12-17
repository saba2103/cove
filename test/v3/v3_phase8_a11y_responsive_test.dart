// V3.8l items 2 and 3: accessibility and responsive checks across every
// Phase 8 (More) screen and sheet.
//
// The guideline audit (tap targets, labelled targets, contrast) runs through
// `test/a11y/{screens,sheets}_a11y_test.dart` and the 1.3x / 2.0x text-scale
// guard through `test/golden/text_scale_52_golden_test.dart`, both fed by
// `test/a11y/v3_phase8_a11y_surfaces.dart`. This file covers what those don't:
// screen-reader names and order (the mood face scale and slider as one
// control, the week dots in order, paper dates with words and days, to-do
// rows), 200% text with bold and no mid-word breaks, 44 x 44 targets, reduce
// motion, words not colour, the three widths, 60-character names, 300 to-dos,
// 100 documents and a year of mood entries.
import 'dart:ui' show CheckedState, Tristate;

import 'package:clock/clock.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_folder_page.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/mood/v3_mood_widgets.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase7_a11y_surfaces.dart' show wrapV3Phase7Sheet;
import '../a11y/v3_phase8_a11y_surfaces.dart';
import '../golden/v3_mood_golden_test.dart' show moodGoldenOverrides;
import '../golden/v3_todo_page_golden_test.dart' show todoGoldenOverrides;
import 'paper_sheet_harness.dart';

const List<Size> _kWidths = <Size>[
  Size(320, 780),
  Size(411, 914),
  Size(840, 900),
];

/// 64 characters, for a to-do, a list, a paper and a folder.
const String _kLongName =
    'Renew the car insurance and the pollution certificate before Goa';

const String _insurance = 'doc_folder:${V3MoreFixture.homeId}:insurance';

Future<void> _pumpSurface(
  WidgetTester tester,
  A11ySurface surface, {
  Size size = const Size(411, 914),
  double textScale = 1.0,
  bool bold = false,
  bool disableAnimations = true,
  bool settle = true,
}) async {
  await ensureA11yFontsLoaded();
  // A fresh tree each time, so no state carries over between surfaces.
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await withClock(surface.clock ?? kDefaultGoldenClock, () async {
    final child = surface.build();
    await tester.pumpWidget(
      ProviderScope(
        overrides: surface.overrides(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: surface.themeOverride,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              boldText: bold,
              disableAnimations: disableAnimations,
            ),
            child: child!,
          ),
          home: surface.wrap != null ? surface.wrap!(child) : child,
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
    if (surface.afterPump != null) await surface.afterPump!(tester);
  });
}

Future<void> _pumpPage(
  WidgetTester tester,
  Widget page,
  List<Override> overrides, {
  Size size = const Size(411, 914),
  DateTime? now,
}) async {
  await ensureA11yFontsLoaded();
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(now ?? V3MoreFixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: page,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

SemanticsNode _root(WidgetTester tester) =>
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!;

List<String> _traversal(WidgetTester tester) {
  final out = <String>[];
  void walk(SemanticsNode n) {
    if (n.isInvisible) return;
    final l = n.label.trim();
    if (l.isNotEmpty) out.add(l);
    for (final c in n.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      walk(c);
    }
  }

  walk(_root(tester));
  return out;
}

/// Every node, depth first.
List<SemanticsNode> _nodes(WidgetTester tester) {
  final out = <SemanticsNode>[];
  void walk(SemanticsNode n) {
    out.add(n);
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(_root(tester));
  return out;
}

/// Asserts each matcher appears in [labels] in the given order.
void _expectInOrder(List<String> labels, List<bool Function(String)> steps) {
  var from = 0;
  for (var s = 0; s < steps.length; s++) {
    final i = labels.indexWhere(steps[s], from);
    expect(
      i,
      greaterThanOrEqualTo(0),
      reason: 'step $s not found after index $from in:\n${labels.join('\n')}',
    );
    from = i + 1;
  }
}

bool Function(String) _is(String s) =>
    (l) => l == s;
bool Function(String) _starts(String s) =>
    (l) => l.startsWith(s);
bool Function(String) _has(String s) =>
    (l) => l.contains(s);

/// Whether any paragraph holding [needle] is cut (ellipsis or clipped).
bool _cut(WidgetTester tester, String needle) {
  var any = false;
  void visit(RenderObject o) {
    if (o is RenderParagraph &&
        o.hasSize &&
        o.text.toPlainText().contains(needle) &&
        (o.didExceedMaxLines ||
            o.textSize.height > o.size.height + 1 ||
            o.textSize.width > o.size.width + 1)) {
      any = true;
    }
    o.visitChildren(visit);
  }

  visit(tester.binding.renderViews.first);
  return any;
}

/// Paragraphs whose lines break inside a word (a letter on both sides of a
/// line end), as "text @ break".
List<String> _midWordBreaks(WidgetTester tester) {
  final out = <String>[];
  final letter = RegExp(r'[A-Za-z]');
  void visit(RenderObject o) {
    if (o is RenderParagraph && o.hasSize && o.size.width > 0) {
      final text = o.text.toPlainText();
      // Lay the same text out at the same width to read its line ends.
      final painter = TextPainter(
        text: o.text,
        textDirection: o.textDirection,
        textAlign: o.textAlign,
        textScaler: o.textScaler,
        maxLines: o.maxLines,
        locale: o.locale,
        strutStyle: o.strutStyle,
        textWidthBasis: o.textWidthBasis,
        textHeightBehavior: o.textHeightBehavior,
      )..layout(maxWidth: o.size.width + 0.5);
      var start = 0;
      while (start < text.length) {
        final line = painter.getLineBoundary(TextPosition(offset: start));
        final end = line.end;
        if (end <= start) break;
        if (end < text.length &&
            letter.hasMatch(text[end - 1]) &&
            letter.hasMatch(text[end])) {
          out.add('"$text" @ $end');
          break;
        }
        start = end;
      }
      painter.dispose();
    }
    o.visitChildren(visit);
  }

  visit(tester.binding.renderViews.first);
  return out;
}

/// The page's vertical scrollable.
Finder _pageScrollable() => find
    .byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    )
    .first;

Future<void> _flingAround(WidgetTester tester, Finder scrollable) async {
  for (var i = 0; i < 6; i++) {
    await tester.fling(scrollable, const Offset(0, -3000), 8000);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pumpAndSettle();
  for (var i = 0; i < 6; i++) {
    await tester.fling(scrollable, const Offset(0, 3000), 8000);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pumpAndSettle();
}

// --- Fixtures -----------------------------------------------------------------

/// Today's to-dos with "Gas cylinder" and the "Goa packing" list renamed to
/// [_kLongName].
V3MoreFixture _longTodoNames() {
  final f = V3MoreFixture.today();
  return v3A11yWithTodos(
    [
      for (final l in f.lists)
        l.id == 'list_goa' ? l.copyWith(name: _kLongName) : l,
    ],
    [
      for (final i in f.items)
        i.id == 'todo_gas' || i.id == 'todo_swimwear'
            ? i.copyWith(title: _kLongName)
            : i,
    ],
  );
}

/// 300 to-dos in General: 200 open (some estimated, some owned), 100 done.
V3MoreFixture _threeHundredTodos() {
  final f = V3MoreFixture.today();
  final base = f.items.first;
  return v3A11yWithTodos(f.lists, [
    for (var i = 0; i < 300; i++)
      base.copyWith(
        id: 'bulk_$i',
        listId: 'list_general',
        title: 'To-do number ${i + 1}',
        sortOrder: Value(i),
        isCompleted: i >= 200,
        completedAt: Value(i >= 200 ? V3MoreFixture.now : null),
        completedBy: Value(i >= 200 ? V3MoreFixture.youId : null),
        owner: Value(i % 3 == 0 ? V3MoreFixture.ancyId : null),
        estimateMinutes: Value(i % 4 == 0 ? 15 : null),
      ),
  ]);
}

/// Today's papers with Car insurance and the Insurance folder renamed.
V3MoreFixture _longPaperNames() {
  final f = V3MoreFixture.today();
  return V3MoreFixture(
    lists: f.lists,
    items: f.items,
    moodEntries: f.moodEntries,
    goodThings: f.goodThings,
    moodAttachments: f.moodAttachments,
    folders: [
      for (final d in f.folders)
        d.id == _insurance ? d.copyWith(name: _kLongName) : d,
    ],
    papers: [
      for (final p in f.papers)
        p.id == 'paper_car_insurance' ? p.copyWith(name: _kLongName) : p,
    ],
    paperVersions: f.paperVersions,
    paperFiles: f.paperFiles,
  );
}

/// 100 documents in Insurance, one running out every few days from today.
V3MoreFixture _hundredPapers() {
  final base = V3MoreFixture.today().papers.firstWhere(
    (p) => p.id == 'paper_car_insurance',
  );
  String day(int n) {
    final d = DateTime(2026, 10, 21 + n);
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  return v3A11yWithPapers([
    for (var i = 0; i < 100; i++)
      base.copyWith(
        id: 'bulk_paper_$i',
        name: 'Paper number ${i + 1}',
        endsOn: Value(day(i * 3 - 10)),
        visibility: i % 5 == 0 ? 'justOwner' : 'both',
      ),
  ]);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  final screens = buildV3Phase8ScreenA11ySurfaces();
  final sheets = buildV3Phase8SheetA11ySurfaces();
  final all = [...screens, ...sheets];
  A11ySurface byId(String id) => all.firstWhere((s) => s.id == id);
  const tall = Size(411, 5000);

  group('Item 2 — screen reader names and order', () {
    testWidgets('More: title, Profile, the Statement check, the four doors', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_more_page'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('More'),
        _is('Profile and settings'),
        _starts('Statement check.'),
        _starts('Check '),
        _starts('Put off '),
        _starts('To-do lists. '),
        _starts('Mood. '),
        _starts('Documents. '),
        _starts('Accounts & cards. '),
        _starts('Profile and settings. '),
      ]);
      h.dispose();
    });

    testWidgets('To-do: chips with counts (selected list marked), each row is '
        'a tick with its title then the row with its details', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_todo_general'), size: tall);
      final labels = _traversal(tester);
      _expectInOrder(labels, [
        _is('To-do'),
        _is('Add a to-do'),
        _is('General, 1 open'),
        _is('Groceries, 1 open'),
        _is('Goa packing, 2 open'),
        _is('New list'),
        _is('General'),
        _is('1 of 2 done'),
        _is('General list options'),
        _is('Gas cylinder'),
        _is('Gas cylinder, 5 min, You'),
        _is('Add to General'),
        _is('Done'),
        _is('Return the Myntra parcel'),
      ]);
      final nodes = _nodes(tester);
      SemanticsData data(String label) =>
          nodes.firstWhere((n) => n.label == label).getSemanticsData();
      expect(
        data('General, 1 open').flagsCollection.isSelected,
        Tristate.isTrue,
      );
      expect(
        data('Groceries, 1 open').flagsCollection.isSelected,
        isNot(Tristate.isTrue),
      );
      // The tick says done or not in its state, never by colour alone.
      final gas = data('Gas cylinder');
      expect(gas.flagsCollection.isChecked, CheckedState.isFalse);
      final parcel = nodes
          .where((n) => n.label == 'Return the Myntra parcel')
          .map((n) => n.getSemanticsData())
          .firstWhere((d) => d.flagsCollection.isChecked != CheckedState.none);
      expect(parcel.flagsCollection.isChecked, CheckedState.isTrue);
      h.dispose();
    });

    testWidgets('To-do, Goa packing: the progress reads in words', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_todo_goa_packing'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('Goa packing'),
        _is('2 of 4 done'),
        _is('Swimwear'),
        _is('Swimwear, Ancy'),
        _is('Power bank'),
        _is('Power bank, You'),
        _is('Done'),
        _is('Sunscreen'),
        _is('Flip-flops'),
      ]);
      h.dispose();
    });

    testWidgets('Mood: the face scale and slider are ONE control with its '
        'value word; the faces are actions, not separate buttons', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      // V3.19f: the control lives on Add today's mood.
      await _pumpSurface(tester, byId('v3_mood_add_sheet'), size: tall);
      SemanticsData control() => _nodes(tester)
          .singleWhere(
            (n) =>
                n.label == 'How was today?' &&
                n.getSemanticsData().flagsCollection.isSlider,
          )
          .getSemanticsData();
      // Nothing chosen yet still reads as the control, with a word.
      expect(control().value, 'Not chosen');
      await tester.tap(find.byKey(V3MoodControl.faceKey(4)));
      await tester.pumpAndSettle();
      final d = control();
      expect(d.value, 'Good, 70 out of 100');
      expect(d.increasedValue, 'Good, 75 out of 100');
      expect(d.decreasedValue, 'Good, 65 out of 100');
      expect(d.hasAction(SemanticsAction.increase), isTrue);
      expect(d.hasAction(SemanticsAction.decrease), isTrue);
      expect(d.hasAction(SemanticsAction.customAction), isTrue);
      // No face or ruler is a node of its own.
      final nodes = _nodes(tester);
      for (final word in ['Low', 'Meh', 'Okay', 'Good', 'Great']) {
        expect(nodes.where((n) => n.label == word), isEmpty, reason: word);
      }
      h.dispose();
    });

    testWidgets('Mood: the order down the page, the week dots one row at a '
        'time, Thu to today', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_mood_page'), size: tall);
      final labels = _traversal(tester);
      // V3.19f: the page opens on insights, today on top.
      _expectInOrder(labels, [
        _is('Back'),
        _is('Mood'),
        _is('Today'),
        (l) => l.contains('You felt good'),
        (l) => l.contains('Ancy felt good'),
        _is('THIS WEEK, MOSTLY'),
        _is('Mostly Good'),
        _is('Day by day'),
        _is('Felt most'),
      ]);
      final dots = labels
          .where((l) => RegExp(r'^(You|Ancy), \w{3}: ').hasMatch(l))
          .toList();
      expect(dots, [
        'You, Thu: Good',
        'You, Fri: Okay',
        'You, Sat: Good',
        'You, Sun: Good',
        'You, Mon: Meh',
        'You, Tue: Good',
        'You, Wed: Good',
        'Ancy, Thu: Okay',
        'Ancy, Fri: not shared',
        'Ancy, Sat: Good',
        'Ancy, Sun: Good',
        'Ancy, Mon: Okay',
        'Ancy, Tue: Good',
        'Ancy, Wed: Good',
      ]);
      // A written line is read with its name in the form.
      await _pumpSurface(tester, byId('v3_mood_add_sheet'), size: tall);
      final field = _nodes(tester)
          .map((n) => n.getSemanticsData())
          .where((d) => d.label.contains('Today in a line'));
      expect(field, isNotEmpty);
      h.dispose();
    });

    testWidgets('Mood insights: Mostly, day by day, felt most, stands out', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_mood_insights'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('Mood'),
        _is('Mostly Good'),
        _is('Good or Great on 9 of them.'),
        _is('Day by day'),
        _is('You, Thu: Good'),
        _is('You, Wed: Good'),
        _is('Ancy, Thu: Okay'),
        _is('Felt most'),
        _is('Calm, 6 times'),
        _is('Saturday was your best day.'),
        _is('Three good things'),
      ]);
      h.dispose();
    });

    testWidgets('Documents: each folder in the stack reads its count and '
        'its next due date (V3.19a)', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_documents_page'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('Back'),
        _is('Documents'),
        _is('Add a document'),
        _is('IDs, 4 documents'),
        _is('Insurance, 3 documents'),
        _is('Vehicle, 2 documents, next due 14 Oct'),
        _is('Warranties, 2 documents, next due 1 May'),
        _is("Locked with your phone's lock. You pick who sees each document."),
        _is('Edit folders'),
      ]);
      h.dispose();
    });

    testWidgets('Paper: the date block says the days; ran out says how long '
        'ago; the details read name then value', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_paper_car_insurance'), size: tall);
      _expectInOrder(_traversal(tester), [
        // V3.14f: a tall item sheet; the pencil opens Edit document.
        _is('Edit Car insurance'),
        _is('Close'),
        _is('Car insurance'),
        _starts('Policy PDF, 3 pages · 704\u00A0KB. Tap to open'),
        _is('Renews 22 Nov 2026, in 32 days'),
        _is('Details'),
        _is('Insurer, ACKO'),
        _is('Renews on, 22 Nov 2026'),
        _is('Who sees it, Both of you'),
        _is('Add the new policy'),
      ]);
      await _pumpSurface(tester, byId('v3_paper_expired'), size: tall);
      // V3.19c: a renewing paper that ran out is the card (692:46763).
      expect(
        _traversal(tester),
        contains(
          'Ran out on 14 Oct 2026. This policy has ended. Add the new one so Cove reminds you next year.',
        ),
      );
      await _pumpSurface(tester, byId('v3_folder_insurance'), size: tall);
      // V3.19b: the folder open in place (the deep link, so its arrow says
      // Back); each paper is one sentence.
      _expectInOrder(_traversal(tester), [
        _is('Back'),
        _is('Insurance, 3 documents'),
        _is('Car insurance, both of you, renews 22 Nov 2026'),
        _is('Term life cover, just you, ends 30 Jun 2051'),
        _is('Add a document'),
      ]);
      h.dispose();
    });

    testWidgets('Lock gate: each state reads its line; nothing of the papers', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      for (final (id, line) in const [
        // V3.19c: each lock state is one sentence (692:46619, 692:46691).
        (
          'v3_documents_locked',
          'Your documents are locked. Unlock with your phone’s lock to see them.',
        ),
        (
          'v3_documents_no_screen_lock',
          'Set a screen lock first. Your phone has no lock, so anyone holding it could open your documents. '
              'Set one in your phone’s settings, then come back.',
        ),
        ('v3_documents_web', 'Available in the Cove Android app'),
      ]) {
        await _pumpSurface(tester, byId(id), size: tall);
        final labels = _traversal(tester);
        expect(labels, contains(line), reason: id);
        expect(labels.where(_has('Car insurance')), isEmpty, reason: id);
        expect(labels.where(_has('Coming up')), isEmpty, reason: id);
      }
      h.dispose();
    });

    testWidgets('Profile, day one pages and Joining read top to bottom', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_profile_page'), size: tall);
      final profile = _traversal(tester);
      _expectInOrder(profile, [
        _is('Back'),
        // V3.20e: the photo is one button, "Edit profile".
        _is('Edit profile'),
        _is('Saba'),
        _starts('Privacy. '),
        _starts('Reminders. '),
        _starts('More settings. '),
        _starts('Export. '),
        // V3.14b: Sign out and Leave this Cove sit in Your data, above the
        // Delete everything link.
        _starts('Sign out. '),
        _starts('Leave this Cove. '),
        _is('Delete everything'),
      ]);
      // The photo is read once (no stray initial after it).
      expect(profile[profile.indexOf('Edit profile') + 1], 'Saba');
      for (final (id, title) in const [
        ('v3_todo_day_one', 'To-do'),
        ('v3_mood_day_one', 'Mood'),
        ('v3_documents_day_one', 'Documents'),
      ]) {
        await _pumpSurface(tester, byId(id), size: tall);
        _expectInOrder(_traversal(tester), [
          _is(title),
          _is('START HERE'),
          _starts('Step 1 of '),
          _starts('Step 2 of '),
        ]);
      }
      // V3.19i (change 68): empty Routines and Habits read title, None yet,
      // headline, line, then the one action; the ghost is not read.
      for (final (id, title, headline, action) in const [
        ('v3_routines_day_one', 'Routines', 'No routines yet', 'Add a routine'),
        ('v3_habits_day_one', 'Habits', 'No habits yet', 'Add a habit'),
      ]) {
        await _pumpSurface(tester, byId(id), size: tall);
        final labels = _traversal(tester);
        _expectInOrder(labels, [
          _is(title),
          _is('None yet'),
          _is(headline),
          _starts(action),
        ]);
        expect(labels.where(_has('HOW IT SHOWS')), isEmpty, reason: id);
      }
      await _pumpSurface(tester, byId('v3_join_welcome'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('Welcome to'),
        _is('Cove'),
        _is('A shared diary for the two of you.'),
        _is('Start your shared diary'),
        _is('I have an invite'),
      ]);
      await _pumpSurface(tester, byId('v3_join_accept'), size: tall);
      // V3.20c: Type the code (692:47939).
      _expectInOrder(_traversal(tester), [
        _is('Type the code'),
        _starts('It’s on your partner’s phone'),
        _starts('digit 1 of 6'),
        _starts('digit 6 of 6'),
        _starts('Ran out?'),
        _is('Join'),
        _is('Not now'),
      ]);
      await _pumpSurface(tester, byId('v3_join_ancy_is_in'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('Ancy is in'),
        _is('Open Money'),
        _is('Later'),
      ]);
      h.dispose();
    });

    testWidgets('Sheets: the field or title first, then details, then the '
        'buttons; fields are named when they hold text', (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(tester, byId('v3_add_todo_general'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('What needs doing?'),
        _is('General'),
        _is('Goa packing'),
        _is('New list'),
        _is('Add'),
      ]);
      await _pumpSurface(tester, byId('v3_todo_delete_list_sheet'), size: tall);
      _expectInOrder(_traversal(tester), [
        // V3.14a: the confirm pop-up (frame 692:46201), Yes before No.
        _is('DELETE THIS LIST?'),
        _is('Goa packing'),
        _is('Its 2 open to-dos go too, for both of you.'),
        _is('Delete list'),
        _is('Keep it'),
      ]);
      await _pumpSurface(tester, byId('v3_add_paper_sheet'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('Add a document'),
        // V3.19d: with a page picked, the Pages row stands in for the tiles.
        _is('Pages, 1'),
        _is('Name'),
        _is('Insurance'),
        _is('Both of you'),
        _is('Save document'),
      ]);
      await _pumpSurface(tester, byId('v3_paper_choice_sheet'), size: tall);
      expect(
        _traversal(tester).where((l) => l == '14 days before'),
        hasLength(1),
      );
      await _pumpSurface(tester, byId('v3_paper_text_sheet'), size: tall);
      expect(
        _nodes(tester)
            .map((n) => n.getSemanticsData())
            .singleWhere((d) => d.value == 'Car insurance')
            .label,
        'Rename',
      );
      await _pumpSurface(tester, byId('v3_export_sheet'), size: tall);
      _expectInOrder(_traversal(tester), [
        // V3.20f: the frame's order (692:47382).
        _is('EXPORT'),
        _is('What goes in?'),
        _is('Spends'),
        _is('Documents'),
        _starts('Dates'),
        _is('CSV'),
        _is('Export'),
      ]);
      await _pumpSurface(
        tester,
        byId('v3_delete_everything_sheet'),
        size: tall,
      );
      _expectInOrder(_traversal(tester), [
        // V3.14b: the confirm pop-up, Yes before No.
        _is('DELETE EVERYTHING?'),
        _has('This cannot be undone.'),
        _has('DELETE'),
        _is('Delete everything'),
        _is('Keep it all'),
      ]);
      // V3.19f: Add today's mood, the title first and Save mood last.
      await _pumpSurface(tester, byId('v3_mood_add_sheet'), size: tall);
      _expectInOrder(_traversal(tester), [
        _is('How was today?'),
        // V3.19g: shared by default, Just me just above Save mood.
        _is('Ancy sees it once you save.'),
        _is('Record a voice note'),
        _is('Just me'),
        _is('Save mood'),
      ]);
      h.dispose();
    });

    testWidgets('Every Phase 8 button and field has a name', (tester) async {
      final h = tester.ensureSemantics();
      final issues = <String>[];
      for (final s in all) {
        await _pumpSurface(tester, s, size: const Size(411, 3000));
        final unnamed = <String>[
          for (final n in _nodes(tester))
            if (n.getSemanticsData().hasAction(SemanticsAction.tap) &&
                n.label.trim().isEmpty &&
                n.getSemanticsData().value.trim().isEmpty &&
                n.getSemanticsData().hint.trim().isEmpty &&
                n.getSemanticsData().tooltip.trim().isEmpty)
              n.toString(),
        ];
        if (unnamed.isNotEmpty) issues.add('${s.id}: $unnamed');
      }
      expect(issues, isEmpty);
      h.dispose();
    });
  });

  group('Item 2 — 200% text, tap targets, reduce motion, words', () {
    testWidgets('every screen and sheet holds at 200% + bold at 320 and 411, '
        'with no word broken across lines', (tester) async {
      final issues = <String>[];
      for (final s in all) {
        for (final size in const [Size(320, 780), Size(411, 914)]) {
          await _pumpSurface(tester, s, size: size, textScale: 2.0, bold: true);
          final e = tester.takeException();
          if (e != null) issues.add('${s.id} @ $size: $e');
          final breaks = _midWordBreaks(tester);
          if (breaks.isNotEmpty) issues.add('${s.id} @ $size: $breaks');
        }
      }
      expect(issues, isEmpty);
    });

    testWidgets('every tappable node is at least 44 x 44', (tester) async {
      final h = tester.ensureSemantics();
      const view = Size(411, 3000);
      final issues = <String>[];
      for (final s in all) {
        await _pumpSurface(tester, s, size: view);
        final small = <String>[];
        // A chip cut by the edge of a sideways list is measured when it
        // scrolls in.
        final scrollers = <Rect>[];
        void walk(SemanticsNode n, Matrix4 t) {
          final m = n.transform == null
              ? t
              : (t.clone()..multiply(n.transform!));
          final d = n.getSemanticsData();
          final r = MatrixUtils.transformRect(m, n.rect);
          final scroller = d.flagsCollection.hasImplicitScrolling;
          if (scroller) scrollers.add(r);
          if (d.hasAction(SemanticsAction.tap) && !n.isInvisible) {
            // Only targets wholly on screen (a row cut by the edge is
            // measured when it scrolls in).
            final screen = (Offset.zero & view).inflate(0.5);
            final onScreen =
                screen.contains(r.topLeft) && screen.contains(r.bottomRight);
            final cutByScroller = scrollers.any(
              (c) =>
                  c.overlaps(r) &&
                  ((r.right - c.right).abs() < 0.5 ||
                      (r.left - c.left).abs() < 0.5 ||
                      (r.top - c.top).abs() < 0.5 ||
                      (r.bottom - c.bottom).abs() < 0.5),
            );
            if (onScreen &&
                !cutByScroller &&
                (r.width < 43.5 || r.height < 43.5)) {
              small.add('${n.label} ${r.size}');
            }
          }
          n.visitChildren((c) {
            walk(c, m);
            return true;
          });
          if (scroller) scrollers.removeLast();
        }

        walk(_root(tester), Matrix4.identity());
        if (small.isNotEmpty) issues.add('${s.id}: $small');
      }
      expect(issues, isEmpty);
      h.dispose();
    });

    testWidgets('reduce motion: nothing is still animating after one frame', (
      tester,
    ) async {
      for (final id in const [
        'v3_more_page',
        'v3_todo_general',
        'v3_todo_goa_packing',
        'v3_mood_page',
        'v3_mood_insights',
        'v3_documents_page',
        'v3_folder_insurance',
        'v3_paper_car_insurance',
        'v3_profile_page',
        'v3_join_welcome',
        'v3_join_ancy_is_in',
        'v3_add_todo_general',
        'v3_add_paper_sheet',
        'v3_export_sheet',
      ]) {
        await _pumpSurface(tester, byId(id), settle: false);
        await tester.pump();
        await tester.pump();
        expect(tester.hasRunningAnimations, isFalse, reason: id);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('no colour-only meaning: mood levels carry their word, '
        'expiry carries the days, progress and done are in words or state', (
      tester,
    ) async {
      final h = tester.ensureSemantics();
      const levels = ['Low', 'Meh', 'Okay', 'Good', 'Great'];
      final dot = RegExp(r'^(You|Ancy), \w{3}: (.+)$');
      for (final id in const [
        'v3_mood_page',
        'v3_mood_insights',
        'v3_mood_insights_year',
      ]) {
        await _pumpSurface(tester, byId(id), size: tall);
        final dots = _traversal(tester).map(dot.firstMatch).nonNulls.toList();
        expect(dots, hasLength(14), reason: id);
        for (final m in dots) {
          expect(
            [...levels, 'no check-in', 'not shared'],
            contains(m.group(2)),
            reason: '$id: ${m.group(0)}',
          );
        }
      }
      await _pumpSurface(tester, byId('v3_mood_page_past_day'), size: tall);
      // V3.19f: a past day is the read-only view; its face says its word.
      expect(_nodes(tester).where((n) => n.label == 'Meh'), isNotEmpty);
      // V3.19a: a black due tab is also said in words on its folder.
      await _pumpSurface(tester, byId('v3_documents_page'), size: tall);
      final dated = _traversal(tester).where((l) => l.contains(', next due '));
      expect(dated, hasLength(2));
      await _pumpSurface(tester, byId('v3_todo_goa_packing'), size: tall);
      expect(_traversal(tester), contains('2 of 4 done'));
      h.dispose();
    });
  });

  group('Item 3 — responsive at 320 / 411 / 840', () {
    testWidgets('every Phase 8 screen and sheet: no overflow at three widths', (
      tester,
    ) async {
      final issues = <String>[];
      for (final s in all) {
        for (final size in _kWidths) {
          await _pumpSurface(tester, s, size: size);
          final e = tester.takeException();
          if (e != null) issues.add('${s.id} @ $size: $e');
        }
      }
      expect(issues, isEmpty);
    });

    testWidgets('a 64-character to-do and list name wrap uncut on the To-do '
        'page and the to-do sheet', (tester) async {
      expect(_kLongName.length, greaterThanOrEqualTo(60));
      final f = _longTodoNames();
      for (final size in _kWidths) {
        final view = Size(size.width, 3000);
        for (final (name, page) in <(String, Widget)>[
          ('General', const V3TodoPage(hasBottomNav: false)),
          (
            'Long list',
            const V3TodoPage(initialListId: 'list_goa', hasBottomNav: false),
          ),
          (
            'Item sheet',
            wrapV3Phase7Sheet(
              v3A11yTodoItemSheet(
                f.items.firstWhere((i) => i.id == 'todo_gas'),
                lists: f.lists,
              ),
            ),
          ),
        ]) {
          await _pumpPage(
            tester,
            Scaffold(body: page),
            todoGoldenOverrides(f),
            size: view,
          );
          expect(tester.takeException(), isNull, reason: '$name @ $size');
          expect(
            find.textContaining(_kLongName, findRichText: true),
            findsWidgets,
            reason: '$name @ $size',
          );
          expect(_cut(tester, _kLongName), isFalse, reason: '$name @ $size');
        }
      }
    });

    testWidgets('a 64-character paper and folder name wrap uncut on '
        'Documents, the folder and the paper', (tester) async {
      final f = _longPaperNames();
      for (final size in _kWidths) {
        final view = Size(size.width, 3000);
        // V3.19a: on the stack a folder's tab ellipsizes its name (the
        // prompt allows it); the folder's button still reads it whole.
        final h = tester.ensureSemantics();
        await _pumpPage(
          tester,
          const V3DocumentsPage(hasBottomNav: false),
          documentsGoldenOverrides(f),
          size: view,
        );
        expect(tester.takeException(), isNull, reason: 'Documents @ $size');
        expect(
          find.bySemanticsLabel(
            RegExp('^${RegExp.escape(_kLongName)}, 3 documents'),
          ),
          findsOneWidget,
          reason: 'Documents @ $size',
        );
        // V3.19b: open, the folder's tab ellipsizes as on the stack (V3.19a
        // item 7); its name reads whole to a screen reader.
        await _pumpPage(
          tester,
          const V3FolderPage(folderId: _insurance, hasBottomNav: false),
          documentsGoldenOverrides(f),
          size: view,
        );
        expect(tester.takeException(), isNull, reason: 'Folder @ $size');
        expect(
          find.bySemanticsLabel(
            RegExp('^${RegExp.escape(_kLongName)}, 3 documents'),
          ),
          findsOneWidget,
          reason: 'Folder @ $size',
        );
        h.dispose();
        for (final (name, page) in <(String, Widget)>[
          ('Paper', paperSheetPreview('paper_car_insurance')),
        ]) {
          await _pumpPage(
            tester,
            page,
            documentsGoldenOverrides(f),
            size: view,
          );
          expect(tester.takeException(), isNull, reason: '$name @ $size');
          expect(
            find.textContaining(_kLongName, findRichText: true),
            findsWidgets,
            reason: '$name @ $size',
          );
          expect(_cut(tester, _kLongName), isFalse, reason: '$name @ $size');
        }
      }
    });

    testWidgets('300 to-dos build and scroll at three widths', (tester) async {
      final overrides = todoGoldenOverrides(_threeHundredTodos());
      for (final size in _kWidths) {
        await _pumpPage(
          tester,
          const V3TodoPage(hasBottomNav: false),
          overrides,
          size: size,
        );
        expect(tester.takeException(), isNull, reason: '$size');
        final scrollable = _pageScrollable();
        await tester.scrollUntilVisible(
          find.byKey(V3TodoPage.doneSectionKey),
          500,
          scrollable: scrollable,
          maxScrolls: 400,
        );
        await _flingAround(tester, scrollable);
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });

    testWidgets('100 documents build and scroll on Documents and the folder', (
      tester,
    ) async {
      final overrides = documentsGoldenOverrides(_hundredPapers());
      for (final size in _kWidths) {
        await _pumpPage(
          tester,
          const V3DocumentsPage(hasBottomNav: false),
          overrides,
          size: size,
        );
        expect(tester.takeException(), isNull, reason: 'Documents @ $size');
        var scrollable = _pageScrollable();
        await tester.scrollUntilVisible(
          find.byKey(V3DocumentsPage.editFoldersKey),
          500,
          scrollable: scrollable,
          maxScrolls: 400,
        );
        await _flingAround(tester, scrollable);
        expect(tester.takeException(), isNull, reason: 'Documents @ $size');

        await _pumpPage(
          tester,
          const V3FolderPage(folderId: _insurance, hasBottomNav: false),
          overrides,
          size: size,
        );
        expect(find.text('100 documents'), findsWidgets, reason: '$size');
        scrollable = _pageScrollable();
        await tester.scrollUntilVisible(
          find.byKey(V3FolderPage.addKey),
          500,
          scrollable: scrollable,
          maxScrolls: 400,
        );
        await _flingAround(tester, scrollable);
        expect(tester.takeException(), isNull, reason: 'Folder @ $size');
      }
    });

    testWidgets('a year of mood entries builds and scrolls on Mood and '
        'Mood insights', (tester) async {
      final year = v3A11yYearOfMood();
      expect(year.length, greaterThan(600));
      for (final size in _kWidths) {
        await _pumpPage(
          tester,
          const V3MoodPage(hasBottomNav: false),
          moodGoldenOverrides(year),
          size: size,
        );
        expect(tester.takeException(), isNull, reason: 'Mood @ $size');
        var scrollable = _pageScrollable();
        await tester.scrollUntilVisible(
          find.byKey(V3MoodWeekInsights.footKey),
          500,
          scrollable: scrollable,
          maxScrolls: 100,
        );
        await _flingAround(tester, scrollable);
        expect(tester.takeException(), isNull, reason: 'Mood @ $size');

        await _pumpPage(
          tester,
          const V3MoodInsightsPage(hasBottomNav: false),
          v3A11yInsightsOverrides(year),
          size: size,
        );
        expect(tester.takeException(), isNull, reason: 'Insights @ $size');
        scrollable = _pageScrollable();
        await tester.scrollUntilVisible(
          find.byKey(V3MoodInsightsPage.footKey),
          500,
          scrollable: scrollable,
          maxScrolls: 100,
        );
        await _flingAround(tester, scrollable);
        expect(tester.takeException(), isNull, reason: 'Insights @ $size');
      }
    });
  });
}
