// V3.6j items 4 and 5: accessibility and responsive checks across every
// Phase 6 (Savings) screen and sheet.
//
// The guideline audit (tap targets, labelled targets, contrast) runs through
// `test/a11y/{screens,sheets}_a11y_test.dart` and the 1.3x / 2.0x text-scale
// guard through `test/golden/text_scale_52_golden_test.dart`, both fed by
// `test/a11y/v3_phase6_a11y_surfaces.dart`. This file covers what those don't:
// screen-reader names and order, 200% text with bold, reduce motion, gains and
// losses in words, the three widths, long goal names, and 15 goals with 400
// history rows.
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/a11y_harness.dart';
import '../a11y/v3_phase6_a11y_surfaces.dart';
import 'saving_sheet_harness.dart';

const List<Size> _kWidths = <Size>[
  Size(320, 780),
  Size(411, 914),
  Size(840, 900),
];

const String _kLongName =
    'Amma & Appa’s fortieth wedding anniversary trip to Kashi';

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
          home: surface.wrap != null
              ? surface.wrap!(surface.build())
              : surface.build(),
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
    if (surface.afterPump != null) await surface.afterPump!(tester);
  });
}

Future<void> _pumpPage(
  WidgetTester tester,
  V3SavingsFixture f,
  Widget page, {
  Size size = const Size(411, 914),
  List<Override> extra = const <Override>[],
}) async {
  await ensureA11yFontsLoaded();
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(f.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...f.providerOverrides(), ...extra],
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

  walk(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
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

bool Function(String) _is(String s) => (l) => l == s;
bool Function(String) _starts(String s) => (l) => l.startsWith(s);
bool Function(String) _has(String s) => (l) => l.contains(s);

V3SavingsFixture _copy(
  V3SavingsFixture b, {
  List<LocalSavingGoal>? goals,
  List<LocalSavingEntry>? entries,
}) =>
    V3SavingsFixture(
      scenario: b.scenario,
      accountBase: b.accountBase,
      kindRows: b.kindRows,
      goals: goals ?? b.goals,
      plans: b.plans,
      entries: entries ?? b.entries,
      values: b.values,
      subscriptions: b.subscriptions,
      payments: b.payments,
    );

V3SavingsFixture _renameGift(V3SavingsFixture b) => _copy(
      b,
      goals: [
        for (final g in b.goals)
          g.id == V3SavingsFixture.giftGoalId ? g.copyWith(name: _kLongName) : g,
      ],
    );

/// Today's household with 15 goals and 400 one-time entries spread over them.
V3SavingsFixture _fifteenGoalsFourHundredRows() {
  final base = V3SavingsFixtures.today();
  final template =
      base.goals.firstWhere((g) => g.id == V3SavingsFixture.goaGoalId);
  final goals = [
    ...base.goals,
    for (var i = 0; i < 12; i++)
      template.copyWith(id: 'goal_bulk_$i', name: 'Goal number ${i + 4}'),
  ];
  final entryTemplate = base.entries.first;
  final entries = [
    ...base.entries,
    for (var i = 0; i < 400; i++)
      entryTemplate.copyWith(
        id: 'bulk_$i',
        kindKey: 'mutual_funds',
        amount: 1000.0 + i,
        onDate:
            '2026-${i.isEven ? '10' : '09'}-${(i % 20 + 1).toString().padLeft(2, '0')}',
        subscriptionRef: const Value<String?>(null),
        dueOn: const Value<String?>(null),
        goalRef: Value<String?>(goals[i % goals.length].id),
        source: 'one_time',
      ),
  ];
  return _copy(base, goals: goals, entries: entries);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  final screens = buildV3Phase6ScreenA11ySurfaces();
  final sheets = buildV3Phase6SheetA11ySurfaces();
  final all = [...screens, ...sheets];
  A11ySurface byId(String id) => all.firstWhere((s) => s.id == id);

  group('Item 4 — screen reader names and order', () {
    testWidgets('Savings: chart is one sentence, then rings and lists in order',
        (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(
        tester,
        byId('v3_savings_goals_tab'),
        size: const Size(411, 6000),
      );
      final labels = _traversal(tester);
      final chart = labels.where(
        (l) => RegExp(
          r'^Savings worth ₹[\d,]+ now, from .+\. At this pace, ₹[\d.]+L by .+\.$',
        ).hasMatch(l),
      );
      expect(chart, hasLength(1), reason: labels.join('\n'));
      // Nothing inside the chart is read on its own.
      expect(labels.where((l) => l == 'At this pace'), isEmpty);
      _expectInOrder(labels, [
        // V3.13c: Back, the title beside it, then Add on the right.
        _is('Back'),
        _is('Savings'),
        _is('Add a saving'),
        _starts('Saved from pay in October: ₹'),
        _starts('Worth now ₹'),
        _starts('Savings worth ₹'),
        _starts('Grown +₹'),
        _is('Goals'),
        _is('Portfolio'),
        _is('Emergency fund. ₹1.8L of ₹3L. 60%. By May 2027.'),
        _is('Amma & Appa’s gift. ₹27.5K of ₹40K. 69%. By Jan 2027.'),
        _is('Goa trip. ₹0 of ₹50K. 0%. Starts 25 Nov.'),
        _is('Coming up'),
        _is('History'),
      ]);
      h.dispose();
    });

    testWidgets('Missed saving: card first, rings read with "1 behind"',
        (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(
        tester,
        byId('v3_savings_missed_saving'),
        size: const Size(411, 6000),
      );
      final labels = _traversal(tester);
      _expectInOrder(labels, [
        _starts('Missed ₹4,000 for Amma & Appa’s gift.'),
        _is('Put it in for Amma & Appa’s gift'),
        _is('Skip this month for Amma & Appa’s gift'),
        _is('SAVED TOGETHER'),
        _has('% grew'),
        // V3.15g: "You, ₹3,39,500, 55 percent".
        _starts('You, ₹'),
        _starts('Ancy, ₹'),
        _is('Goals'),
        _starts('Amma & Appa’s gift. ₹27.5K of ₹40K. 69%. 1 behind'),
      ]);
      h.dispose();
    });

    testWidgets('Portfolio: every kind row says its gain or loss in words',
        (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(
        tester,
        byId('v3_savings_portfolio_tab'),
        size: const Size(411, 6000),
      );
      final rows = _traversal(tester)
          .where((l) => RegExp(r'^[A-Z][^.]*\. Worth ₹').hasMatch(l))
          .toList();
      expect(rows, hasLength(9));
      for (final r in rows) {
        final gain = RegExp(r'\+₹[\d,]+ · \+\d+% grew\.$').hasMatch(r);
        final loss =
            RegExp(r'−₹[\d,]+ · −\d+% down, for now\.$').hasMatch(r);
        expect(gain || loss, isTrue, reason: r);
      }
      expect(rows.where((r) => r.contains('down, for now')), hasLength(2));
      h.dispose();
    });

    testWidgets('Goal page: title, hero, month circles in order, details',
        (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(
        tester,
        byId('v3_goal_page_on_track'),
        size: const Size(411, 6000),
      );
      final labels = _traversal(tester);
      // V3.14e: the sheet's pencil and close come first (was Back).
      _expectInOrder(labels, [
        _is('Edit Amma & Appa’s gift'),
        _is('Close'),
        _is('Amma & Appa’s gift'),
        _is('₹27,500'),
        _is('69% of the goal put in'),
        _is('Next'),
        _is('Month by month'),
        _is('5 of 9 in'),
        _is('May, put in'),
        _is('Jun, put in'),
        _is('Jul, put in'),
        _is('Aug, put in'),
        _is('Sep, put in'),
        _is('Oct, now'),
        _is('Nov, ahead'),
        _is('Dec, ahead'),
        _is('Jan, ahead'),
        _is('Details'),
        _starts('Used the money? Close the goal'),
      ]);
      h.dispose();
    });

    testWidgets('Goal page, missed a month: the missed circle says so',
        (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(
        tester,
        byId('v3_goal_page_missed'),
        size: const Size(411, 6000),
      );
      final labels = _traversal(tester);
      expect(labels.where((l) => RegExp(r'^\w{3}, missed').hasMatch(l)),
          isNotEmpty,
          reason: labels.join('\n'));
      h.dispose();
    });

    testWidgets('Kind page: hero, put in with its label, growth in words',
        (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(
        tester,
        byId('v3_saving_kind_page_mutual_funds'),
        size: const Size(411, 6000),
      );
      _expectInOrder(_traversal(tester), [
        _is('Edit Mutual funds'),
        _is('Close'),
        _is('Mutual funds'),
        _is('WORTH NOW'),
        _is('₹2,42,500'),
        _is('PUT IN\n₹2,20,000'),
        _is('+₹22,500 · +10% grew'),
        _is('Coming up'),
        _is('History'),
      ]);
      h.dispose();
    });

    testWidgets('Celebrations: eyebrow, title, proof, card, buttons, footer',
        (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(
        tester,
        byId('v3_saving_celebration_goal_reached'),
        size: const Size(411, 2000),
      );
      _expectInOrder(_traversal(tester), [
        _is('Back'),
        _starts('GOAL REACHED · '),
        _is('The gift is ready'),
        _starts('Amma & Appa’s gift: ₹40,000 put in'),
        _starts('Bought it?'),
        _is('Mark it used'),
        _is('Not yet'),
        _is('Ancy’s goal. You both see this.'),
      ]);
      await _pumpSurface(
        tester,
        byId('v3_saving_celebration_fund_full'),
        size: const Size(411, 2000),
      );
      _expectInOrder(_traversal(tester), [
        _starts('EMERGENCY FUND · '),
        _is('Your emergency fund is full'),
        _starts('₹3,00,000 put away.'),
        _starts('Go for three months?'),
        _starts('Raise it to ₹'),
        _is('Keep ₹3L'),
        _is('Ancy sees this too.'),
      ]);
      h.dispose();
    });

    testWidgets('Did you put it in: title, month circles, then the answers',
        (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(
        tester,
        byId('v3_saving_did_you_put_it_in_sheet'),
        size: const Size(411, 2000),
      );
      _expectInOrder(_traversal(tester), [
        _is('Did you put in ₹4,000?'),
        _starts('Amma & Appa’s gift · due today'),
        _is('May, put in'),
        _is('Oct, this one'),
        _is('Yes, I put it in'),
        _is('Not yet'),
        _is('Skip this month'),
        _is('Put in a different amount'),
      ]);
      h.dispose();
    });

    testWidgets('Update values: each kind is read before its field',
        (tester) async {
      final h = tester.ensureSemantics();
      await _pumpSurface(
        tester,
        byId('v3_saving_update_values_sheet'),
        size: const Size(411, 3000),
      );
      final labels = _traversal(tester);
      for (final kind in const [
        'Mutual funds',
        'Indian stocks',
        'NPS',
        'International stocks',
        'Gold',
        'Silver',
        'Crypto',
      ]) {
        final name = labels.indexWhere((l) => l.startsWith('$kind\n'));
        final field = labels.indexWhere(
          (l) => l.startsWith('What $kind is worth today, in rupees'),
        );
        expect(name, greaterThanOrEqualTo(0), reason: kind);
        expect(field, greaterThan(name), reason: kind);
      }
      h.dispose();
    });

    testWidgets('Every Phase 6 button and field has a name', (tester) async {
      final h = tester.ensureSemantics();
      for (final s in all) {
        await _pumpSurface(tester, s, size: const Size(411, 3000));
        final unnamed = <String>[];
        void walk(SemanticsNode n) {
          final d = n.getSemanticsData();
          final tappable = d.hasAction(SemanticsAction.tap);
          if (tappable && n.label.trim().isEmpty && d.value.trim().isEmpty &&
              d.hint.trim().isEmpty) {
            unnamed.add(n.toString());
          }
          n.visitChildren((c) {
            walk(c);
            return true;
          });
        }

        walk(
          tester.binding.renderViews.first.owner!.semanticsOwner!
              .rootSemanticsNode!,
        );
        expect(unnamed, isEmpty, reason: s.id);
      }
      h.dispose();
    });
  });

  group('Item 4 — text at 200% with bold, reduce motion, words not colour',
      () {
    testWidgets('every screen and sheet holds at 200% + bold at 320 and 411',
        (tester) async {
      for (final s in all) {
        for (final size in const [Size(320, 780), Size(411, 914)]) {
          await _pumpSurface(tester, s, size: size, textScale: 2.0, bold: true);
          expect(tester.takeException(), isNull, reason: '${s.id} @ $size');
        }
      }
    });

    testWidgets('reduce motion: nothing is still animating after one frame',
        (tester) async {
      for (final id in const [
        'v3_savings_goals_tab',
        'v3_savings_portfolio_tab',
        'v3_goal_page_on_track',
        'v3_saving_kind_page_mutual_funds',
        'v3_saving_celebration_goal_reached',
        'v3_saving_celebration_fund_full',
        'v3_saving_did_you_put_it_in_sheet',
      ]) {
        await _pumpSurface(tester, byId(id), settle: false);
        await tester.pump();
        expect(tester.hasRunningAnimations, isFalse, reason: id);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('losses carry the minus sign and the calm words',
        (tester) async {
      final f = V3SavingsFixtures.today();
      await _pumpPage(tester, f, holdingSheetHost('crypto', name: 'Crypto'),
          size: const Size(411, 3000));
      expect(find.text('−₹4,000 · −33% down, for now'), findsOneWidget);
      expect(find.text(kNegativeMarketGrowthLine), findsOneWidget);
      await _pumpPage(
        tester,
        f,
        holdingSheetHost('mutual_funds', name: 'Mutual funds'),
        size: const Size(411, 3000),
      );
      expect(find.text('+₹22,500 · +10% grew'), findsOneWidget);
      expect(find.text(kNegativeMarketGrowthLine), findsNothing);
    });

    testWidgets('a behind goal says "1 behind" and missed months say missed',
        (tester) async {
      final f = V3SavingsFixtures.missedPayment();
      await _pumpPage(tester, f, const V3SavingsPage(),
          size: const Size(411, 6000));
      expect(find.textContaining('1 behind'), findsWidgets);
      expect(find.textContaining('overdue'), findsNothing);
    });
  });

  group('Item 5 — responsive at 320 / 411 / 840', () {
    testWidgets('every Phase 6 screen and sheet: no overflow at three widths',
        (tester) async {
      for (final s in all) {
        for (final size in _kWidths) {
          await _pumpSurface(tester, s, size: size);
          expect(tester.takeException(), isNull, reason: '${s.id} @ $size');
        }
      }
    });

    testWidgets('a long goal name wraps in full on cards, pages and chips',
        (tester) async {
      bool cut(String needle) {
        var any = false;
        void visit(RenderObject o) {
          if (o is RenderParagraph &&
              o.text.toPlainText().contains(needle) &&
              o.didExceedMaxLines) {
            any = true;
          }
          o.visitChildren(visit);
        }

        visit(tester.binding.renderViews.first);
        return any;
      }

      final today = _renameGift(V3SavingsFixtures.today());
      final missed = _renameGift(V3SavingsFixtures.missedPayment());
      final reached = _renameGift(V3SavingsFixtures.oneGoalReached());
      for (final size in _kWidths) {
        final tall = Size(size.width, 6000);
        for (final (f, page) in <(V3SavingsFixture, Widget)>[
          (today, const V3SavingsPage()),
          (missed, const V3SavingsPage()),
          (today, goalSheetHost(V3SavingsFixture.giftGoalId)),
          (missed, goalSheetHost(V3SavingsFixture.giftGoalId)),
          (
            today,
            const V3SavingSheet(
              initialTab: V3SavingTab.sip,
              initialDraft: V3AddSavingDraft(
                kindKey: 'gold',
                goalId: V3SavingsFixture.giftGoalId,
              ),
            ),
          ),
          (reached, const V3A11yCelebration(V3SavingsFixture.giftGoalId)),
        ]) {
          await _pumpPage(tester, f, Scaffold(body: page), size: tall);
          expect(tester.takeException(), isNull, reason: '$page @ $size');
          expect(find.textContaining(_kLongName), findsWidgets,
              reason: '$page @ $size');
          // The goal's own name is never cut. (The celebration's decorative
          // photo caption is the one place it may end in an ellipsis; the
          // proof line below it carries the full name.)
          if (page is! V3A11yCelebration) {
            expect(cut(_kLongName), isFalse, reason: '$page @ $size');
          }
        }
      }
    });

    testWidgets('15 goals and 400 history rows build lazily and scroll',
        (tester) async {
      final f = _fifteenGoalsFourHundredRows();
      for (final size in _kWidths) {
        await _pumpPage(tester, f, const V3SavingsPage(), size: size);
        expect(find.text('15 goals'), findsOneWidget);
        bool isHistoryRow(Widget w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>)
                .value
                .startsWith(V3SavingsPage.historyRowKey('bulk_').value);
        final built = find
            .byWidgetPredicate(isHistoryRow, skipOffstage: false)
            .evaluate()
            .length;
        expect(built, lessThan(60), reason: 'history must build lazily');
        final scrollable = find
            .descendant(
              of: find.byKey(V3SavingsPage.pageKey),
              matching: find.byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              ),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(V3SavingsPage.allHistoryKey),
          2000,
          scrollable: scrollable,
          maxScrolls: 400,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3SavingsPage.allHistoryKey), findsOneWidget);
        for (var i = 0; i < 15; i++) {
          await tester.fling(scrollable, const Offset(0, 3000), 8000);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });
  });
}
