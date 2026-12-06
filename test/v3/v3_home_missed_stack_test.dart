import 'package:clock/clock.dart';
import 'package:cove/v3/bills/v3_bills_page.dart';
import 'package:cove/v3/commitments/commitment_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/loans/v3_loan_page.dart';
import 'package:cove/v3/savings/saving_fixtures.dart';
import 'package:cove/v3/savings/saving_providers.dart';
import 'package:cove/v3/savings/v3_goal_page.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

/// Missed on Mon 26 Oct (the demo): Wedding loan EMI ₹25,201, Amma & Appa's
/// gift ₹4,000, Laundry ₹1,500 (Tue 20 Oct, paid by hand).
V3SavingsFixture _demoFixture({bool laundryMissed = true}) {
  final f = V3SavingsFixtures.missedPayment();
  final subs = laundryMissed
      ? f.subscriptions
          .map(
            (s) => s.id == 'u20'
                ? s.copyWith(nextBillingDate: DateTime(2026, 10, 20))
                : s,
          )
          .toList()
      : f.subscriptions;
  final pays = laundryMissed
      ? f.payments
          .where((p) => !(p.subscriptionId == 'u20' && p.dueOn == '2026-10-20'))
          .toList()
      : f.payments;
  return V3SavingsFixture(
    scenario: f.scenario,
    accountBase: f.accountBase,
    kindRows: f.kindRows,
    goals: f.goals,
    plans: f.plans,
    entries: f.entries,
    values: f.values,
    subscriptions: subs,
    payments: pays,
  );
}

final DateTime _now = DateTime(2026, 10, 26, 9, 40);

/// The headline's signals the way `homeSignalsProvider` builds them (same
/// evaluator and viewer rule, plus the missed-saving count).
HomeSignals _signalsFor(V3SavingsFixture f, ProviderContainer c) =>
    HomeSignals.fromRecords(
      now: _now,
      subscriptions: f.subscriptions,
      commitmentPayments: f.payments,
      viewerCommitmentRole: c.read(v3ViewerCommitmentRoleProvider),
      onlyMissedWhenPayableByViewer: true,
      homeCreatorId: c.read(v3SafeActiveHomeCreatorIdProvider),
      missedSavingCount:
          oneMissedSavingPerSip(c.read(v3MissedSavingItemsProvider)).length,
      isDayOneOverride: false,
    );

V3MissedStackItem _item(
  V3MissedStackKind kind,
  String name,
  double amount, {
  int day = 25,
}) =>
    V3MissedStackItem(
      kind: kind,
      id: '$name|2026-10-$day',
      name: name,
      amount: amount,
      dueDate: DateTime(2026, 10, day),
      dueOn: '2026-10-$day',
    );

final List<V3MissedStackItem> _five = <V3MissedStackItem>[
  _item(V3MissedStackKind.emi, 'Wedding loan', 25201),
  _item(V3MissedStackKind.saving, 'Amma & Appa’s gift', 4000),
  _item(V3MissedStackKind.bill, 'Laundry', 1500, day: 20),
  _item(V3MissedStackKind.bill, 'Car insurance', 3600, day: 21),
  _item(V3MissedStackKind.bill, 'Pet daycare', 8000, day: 22),
];

/// Holds the list so actions can clear a card, the way the providers do.
class _Harness extends StatefulWidget {
  final List<V3MissedStackItem> items;
  final ValueChanged<V3MissedStackItem>? onOpen;
  const _Harness({super.key, required this.items, this.onOpen});

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late List<V3MissedStackItem> items = widget.items;

  @override
  Widget build(BuildContext context) {
    return V3MissedStack(
      items: items,
      onOpen: widget.onOpen ?? (_) {},
      onPrimary: (i) => setState(
        () => items = items.where((x) => x.id != i.id).toList(),
      ),
      onSecondary: (_) {},
    );
  }
}

Future<void> _pumpStack(
  WidgetTester tester,
  List<V3MissedStackItem> items, {
  Size size = const Size(393, 852),
  double textScale = 1.0,
  bool reduceMotion = false,
  ValueChanged<V3MissedStackItem>? onOpen,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          home: Scaffold(
            backgroundColor: V3Colors.bg,
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(V3Space.pageMargin),
              child: _Harness(
                key: UniqueKey(),
                items: items,
                onOpen: onOpen,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

String _title(V3MissedStackItem i) =>
    'Missed ₹${i.amount == 25201 ? '25,201' : i.amount == 4000 ? '4,000' : i.amount == 1500 ? '1,500' : i.amount == 3600 ? '3,600' : '8,000'} for ${i.name}';

Finder _titleOf(V3MissedStackItem i) =>
    find.text(_title(i), findRichText: true);

bool _atRest(WidgetTester tester) => find
    .ancestor(
      of: find.byKey(V3MissedStack.topCardKey),
      matching: find.byType(Opacity),
    )
    .evaluate()
    .isEmpty &&
    find
        .descendant(
          of: find.byKey(V3MissedStack.topCardKey),
          matching: find.byType(Opacity),
        )
        .evaluate()
        .isEmpty;

void main() {
  group('headline counts them', () {
    test('one EMI, one saving, one bill', () {
      final now = _now;
      expect(
        composeHomeHeadline(const HomeSignals(slippedEmiCount: 1), now),
        ('One EMI slipped by.', 'Sort it today.'),
      );
      expect(
        composeHomeHeadline(const HomeSignals(slippedSavingCount: 1), now),
        ('One saving slipped by.', 'Sort it today.'),
      );
      expect(
        composeHomeHeadline(const HomeSignals(slippedPaymentCount: 1), now),
        ('One bill slipped by.', 'Sort it today.'),
      );
    });

    test('two (PROPOSED), three and five count payments', () {
      expect(
        composeHomeHeadline(const HomeSignals(slippedEmiCount: 2), _now),
        ('Two payments slipped by.', 'Sort them today.'),
      );
      expect(
        composeHomeHeadline(
          const HomeSignals(
            slippedEmiCount: 1,
            slippedSavingCount: 1,
            slippedPaymentCount: 1,
          ),
          _now,
        ),
        ('Three payments slipped by.', 'Sort them today.'),
      );
      expect(
        composeHomeHeadline(
          const HomeSignals(slippedEmiCount: 2, slippedPaymentCount: 3),
          _now,
        ),
        ('Five payments slipped by.', 'Sort them today.'),
      );
    });

    test('never says overdue', () {
      for (var n = 1; n <= 5; n++) {
        final (a, b) = composeHomeHeadline(
          HomeSignals(slippedPaymentCount: n),
          _now,
        );
        expect('$a $b'.toLowerCase(), isNot(contains('overdue')));
      }
    });
  });

  group('one missed list', () {
    test('the demo: EMI, saving, bill; headline and pages agree', () {
      final container = ProviderContainer(
        overrides: _demoFixture().providerOverrides(),
      );
      addTearDown(container.dispose);
      final items = container.read(v3HomeMissedStackProvider);
      expect(items.map((i) => i.kind).toList(), <V3MissedStackKind>[
        V3MissedStackKind.emi,
        V3MissedStackKind.saving,
        V3MissedStackKind.bill,
      ]);
      expect(items.map((i) => i.name).toList(), <String>[
        'Wedding loan',
        'Amma & Appa’s gift',
        'Laundry',
      ]);
      expect(items[2].dueLabel, 'Tue 20 Oct');

      expect(
        composeHomeHeadline(_signalsFor(_demoFixture(), container), _now),
        ('Three payments slipped by.', 'Sort them today.'),
      );
      expect(_signalsFor(_demoFixture(), container).totalSlippedCount, 3);
      final due = container.read(v3ViewerCommitmentsDueProvider);
      expect(
        items
            .where((i) => i.kind == V3MissedStackKind.bill)
            .map((i) => i.subscription!.id),
        due.missedBills.map((i) => i.subscription.id),
      );
      expect(
        items
            .where((i) => i.kind == V3MissedStackKind.emi)
            .map((i) => i.subscription!.id),
        due.missedLoans.map((i) => i.subscription.id),
      );
      expect(
        items.where((i) => i.kind == V3MissedStackKind.saving).length,
        oneMissedSavingPerSip(container.read(v3MissedSavingItemsProvider))
            .length,
      );
    });

    test('two missed (no Laundry): headline says two payments', () {
      final fixture = _demoFixture(laundryMissed: false);
      final container = ProviderContainer(
        overrides: fixture.providerOverrides(),
      );
      addTearDown(container.dispose);
      expect(container.read(v3HomeMissedStackProvider), hasLength(2));
      expect(
        composeHomeHeadline(_signalsFor(fixture, container), _now),
        ('Two payments slipped by.', 'Sort them today.'),
      );
    });
  });

  group('the stack', () {
    testWidgets('1, 2, 3 and 5 missed draw at most three layers',
        (tester) async {
      for (final n in <int>[1, 2, 3, 5]) {
        await _pumpStack(tester, _five.take(n).toList());
        expect(find.byKey(V3MissedStack.topCardKey), findsOneWidget);
        expect(
          find.byKey(V3MissedStack.peek1Key),
          n >= 2 ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(V3MissedStack.peek2Key),
          n >= 3 ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(V3MissedStack.peekHitKey),
          n >= 2 ? findsOneWidget : findsNothing,
        );
        expect(find.byKey(V3MissedStack.chevronKey), findsOneWidget);
      }
    });

    testWidgets('geometry: 9 down at 95%, 18 down at 90% and 70% opacity',
        (tester) async {
      await _pumpStack(tester, _five.take(3).toList());
      final top = tester.getRect(
        find.descendant(
          of: find.byKey(V3MissedStack.topCardKey),
          matching: find.byType(DecoratedBox),
        ).first,
      );
      final p1 = tester.getRect(find.byKey(V3MissedStack.peek1Key));
      final p2 = tester.getRect(find.byKey(V3MissedStack.peek2Key));
      expect(p1.top - top.top, moreOrLessEquals(9.0));
      expect(p1.bottom - top.bottom, moreOrLessEquals(9.0));
      expect(p1.width / top.width, moreOrLessEquals(0.95));
      expect(p1.center.dx, moreOrLessEquals(top.center.dx));
      expect(p2.top - top.top, moreOrLessEquals(18.0));
      expect(p2.bottom - top.bottom, moreOrLessEquals(18.0));
      expect(p2.width / top.width, moreOrLessEquals(0.90));
      final fade = tester.widget<Opacity>(
        find.descendant(
          of: find.byKey(V3MissedStack.peek2Key),
          matching: find.byType(Opacity),
        ),
      );
      expect(fade.opacity, 0.7);
      expect(
        find.descendant(
          of: find.byKey(V3MissedStack.peek1Key),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      // The peeking edge is a 44 x 44 target at least.
      final hit = tester.getSize(find.byKey(V3MissedStack.peekHitKey));
      expect(hit.height, greaterThanOrEqualTo(V3Size.minTapTarget));
      expect(hit.width, greaterThanOrEqualTo(V3Size.minTapTarget));
    });

    testWidgets('tap the edge: drops in 160 ms, the next rises in 260 ms',
        (tester) async {
      await _pumpStack(tester, _five.take(3).toList());
      expect(_titleOf(_five[0]), findsOneWidget);
      await tester.tap(find.byKey(V3MissedStack.peekHitKey));
      await tester.pump(); // the ticker starts on this frame
      await tester.pump(const Duration(milliseconds: 150));
      // Still the first card, dropping and fading.
      expect(_titleOf(_five[0]), findsOneWidget);
      expect(_atRest(tester), isFalse);
      await tester.pump(const Duration(milliseconds: 20)); // 170 ms: dropped
      await tester.pump(); // the rise starts
      expect(_titleOf(_five[1]), findsOneWidget);
      expect(_titleOf(_five[0]), findsNothing);
      expect(_atRest(tester), isFalse);
      await tester.pump(const Duration(milliseconds: 240));
      expect(_atRest(tester), isFalse);
      await tester.pump(const Duration(milliseconds: 40)); // 280 ms: risen
      expect(_atRest(tester), isTrue);
      // Wraps round to the first after the last.
      for (var k = 0; k < 2; k++) {
        await tester.tap(find.byKey(V3MissedStack.peekHitKey));
        await tester.pumpAndSettle();
      }
      expect(_titleOf(_five[0]), findsOneWidget);
    });

    testWidgets('Mark as paid clears its card, the next rises, the last '
        'clears the whole card', (tester) async {
      await _pumpStack(tester, _five.take(3).toList());
      await tester.tap(find.byKey(V3MissedStack.primaryButtonKey));
      await tester.pump();
      expect(_titleOf(_five[1]), findsOneWidget);
      expect(_atRest(tester), isFalse);
      await tester.pumpAndSettle();
      expect(find.byKey(V3MissedStack.peek2Key), findsNothing);
      expect(find.byKey(V3MissedStack.peek1Key), findsOneWidget);
      await tester.tap(find.byKey(V3MissedStack.primaryButtonKey));
      await tester.pumpAndSettle();
      expect(_titleOf(_five[2]), findsOneWidget);
      expect(find.byKey(V3MissedStack.peek1Key), findsNothing);
      await tester.tap(find.byKey(V3MissedStack.primaryButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3MissedStack.topCardKey), findsNothing);
    });

    testWidgets('actions per kind: bill Mark as paid only, EMI and saving '
        'keep theirs', (tester) async {
      await _pumpStack(tester, _five.take(3).toList());
      expect(find.text('Mark it paid'), findsOneWidget);
      expect(find.text('Remind me tonight'), findsOneWidget);
      await tester.tap(find.byKey(V3MissedStack.peekHitKey));
      await tester.pumpAndSettle();
      expect(find.text('Put it in'), findsOneWidget);
      expect(find.text('Skip this month'), findsOneWidget);
      await tester.tap(find.byKey(V3MissedStack.peekHitKey));
      await tester.pumpAndSettle();
      expect(find.text('Mark as paid'), findsOneWidget);
      expect(find.byKey(V3MissedStack.secondaryButtonKey), findsNothing);
      expect(
        find.text('Due Tue 20 Oct. Pay it, then mark it paid.',
            findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('tapping the card opens that payment', (tester) async {
      final opened = <V3MissedStackItem>[];
      await _pumpStack(tester, _five.take(3).toList(), onOpen: opened.add);
      await tester.tap(_titleOf(_five[0]));
      expect(opened.single.name, 'Wedding loan');
    });

    testWidgets('reduce motion: a short cross-fade, no slide', (tester) async {
      await _pumpStack(tester, _five.take(3).toList(), reduceMotion: true);
      await tester.tap(find.byKey(V3MissedStack.peekHitKey));
      await tester.pump();
      expect(_titleOf(_five[1]), findsOneWidget);
      expect(find.byType(AnimatedSwitcher), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(V3MissedStack.topCardKey),
          matching: find.byType(Transform),
        ),
        findsNothing,
      );
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(V3MissedStack.kReducedFade);
      expect(_titleOf(_five[0]), findsNothing);
    });

    testWidgets('semantics: one stop per card, next is an action',
        (tester) async {
      final handle = tester.ensureSemantics();
      final opened = <V3MissedStackItem>[];
      await _pumpStack(tester, _five.take(3).toList(), onOpen: opened.add);
      const label = 'Missed payment 1 of 3, Wedding loan EMI, ₹25,201';
      expect(
        tester.getSemantics(find.bySemanticsLabel(label)),
        matchesSemantics(
          label: label,
          isButton: true,
          hasTapAction: true,
          customActions: const <CustomSemanticsAction>[
            CustomSemanticsAction(label: 'Show next missed payment'),
          ],
        ),
      );
      final node = tester.getSemantics(find.bySemanticsLabel(label));
      final owner = node.owner!;
      owner.performAction(node.id, SemanticsAction.tap);
      expect(opened.single.name, 'Wedding loan');
      final id = CustomSemanticsAction.getIdentifier(
        const CustomSemanticsAction(label: 'Show next missed payment'),
      );
      owner.performAction(node.id, SemanticsAction.customAction, id);
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(
          'Missed payment 2 of 3, Amma & Appa’s gift saving, ₹4,000',
        ),
        findsOneWidget,
      );
      // The peeks are not stops of their own.
      expect(
        find.descendant(
          of: find.byKey(V3MissedStack.peek1Key),
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.label != null,
          ),
        ),
        findsNothing,
      );
      handle.dispose();
    });

    testWidgets('one alone reads without a count', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpStack(tester, _five.take(1).toList());
      expect(
        find.bySemanticsLabel('Missed payment, Wedding loan EMI, ₹25,201'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('text at 200% on 320 x 568 lays out', (tester) async {
      final errors = <FlutterErrorDetails>[];
      final old = FlutterError.onError;
      FlutterError.onError = errors.add;
      await _pumpStack(
        tester,
        _five,
        size: const Size(320, 568),
        textScale: 2.0,
      );
      FlutterError.onError = old;
      expect(errors, isEmpty);
      final hit = tester.getSize(find.byKey(V3MissedStack.peekHitKey));
      expect(hit.height, greaterThanOrEqualTo(V3Size.minTapTarget));
    });
  });

  group('opens where it lives', () {
    Future<void> pumpLive(
      WidgetTester tester, {
      required List<Override> overrides,
      bool reduceMotion = false,
    }) async {
      await loadV3GoldenAssets(tester);
      const size = Size(393, 852);
      tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides,
          child: MediaQuery(
            data: MediaQueryData(size: size, disableAnimations: reduceMotion),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildV3GoldenTheme(),
              home: Scaffold(
                backgroundColor: V3Colors.bg,
                body: Consumer(
                  builder: (context, ref, _) => SingleChildScrollView(
                    padding: const EdgeInsets.all(V3Space.pageMargin),
                    child: V3MissedStack(
                      items: ref.watch(v3HomeMissedStackProvider),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('a bill opens Bills scrolled to it, marked for 2.4 s under '
        '"20 OCT · MISSED"; Back returns with the stack as it was',
        (tester) async {
      final logs = <String>[];
      final oldPrint = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');

      await withClock(Clock.fixed(_now), () async {
        await pumpLive(
          tester,
          overrides: _demoFixture().providerOverrides(),
        );
        // Bring Laundry up (third).
        await tester.tap(find.byKey(V3MissedStack.peekHitKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3MissedStack.peekHitKey));
        await tester.pumpAndSettle();
        expect(
          find.text('Missed ₹1,500 for Laundry', findRichText: true),
          findsOneWidget,
        );
        await tester.tap(
          find.text('Missed ₹1,500 for Laundry', findRichText: true),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(V3BillsPage), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 400));
        // ~0.4 s into the mark: glowing, scrolled to, under its missed day.
        expect(find.byKey(V3BillsPage.focusGlowKey), findsOneWidget);
        expect(
          find.text('20 OCT · MISSED', findRichText: true),
          findsWidgets,
        );
        final row = tester.getRect(find.byKey(V3BillsPage.billRowKey('u20')));
        expect(row.center.dy, inInclusiveRange(0.0, 852.0));
        // Still marked just before 2.4 s, gone after.
        await tester.pump(const Duration(milliseconds: 1900));
        expect(find.byKey(V3BillsPage.focusGlowKey), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump();
        expect(find.byKey(V3BillsPage.focusGlowKey), findsNothing);

        Navigator.of(tester.element(find.byType(V3BillsPage))).pop();
        await tester.pumpAndSettle();
        expect(find.byType(V3BillsPage), findsNothing);
        expect(
          find.text('Missed ₹1,500 for Laundry', findRichText: true),
          findsOneWidget,
        );
        expect(find.byKey(V3MissedStack.peek2Key), findsOneWidget);
      });

      debugPrint = oldPrint;
      for (final l in logs) {
        expect(l, isNot(contains('Laundry')));
        expect(l, isNot(contains('Wedding')));
        expect(l, isNot(contains('1,500')));
        expect(l, isNot(contains('25,201')));
      }
    });

    testWidgets('an EMI opens its loan, a saving opens its goal',
        (tester) async {
      await withClock(Clock.fixed(_now), () async {
        await pumpLive(
          tester,
          overrides: _demoFixture().providerOverrides(),
        );
        await tester.tap(
          find.text('Missed ₹25,201 for Wedding loan', findRichText: true),
        );
        await tester.pumpAndSettle();
        expect(find.byType(V3LoanPage), findsOneWidget);
        expect(
          tester.widget<V3LoanPage>(find.byType(V3LoanPage)).subscriptionId,
          'e1',
        );
        Navigator.of(tester.element(find.byType(V3LoanPage))).pop();
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3MissedStack.peekHitKey));
        await tester.pumpAndSettle();
        await tester.tap(
          find.text('Missed ₹4,000 for Amma & Appa’s gift',
              findRichText: true),
        );
        await tester.pumpAndSettle();
        expect(find.byType(V3GoalPage), findsOneWidget);
        expect(tester.widget<V3GoalPage>(find.byType(V3GoalPage)).goalId, 'g2');
      });
    });
  });

  group('goldens', () {
    const widths = <Size>[Size(393, 420), Size(320, 460)];
    for (final n in <int>[1, 3, 5]) {
      testWidgets('stack of $n', (tester) async {
        await v3AtomGoldenMatrix(
          tester,
          'v3_home_missed_stack_$n',
          () => V3MissedStack(
            items: _five.take(n).toList(),
            onOpen: (_) {},
            onPrimary: (_) {},
            onSecondary: (_) {},
          ),
          widths: widths,
          goldenDirectory: '../golden/goldens',
          clock: Clock.fixed(_now),
        );
      });
    }

    testWidgets('Bills scrolled to a missed bill with the glow',
        (tester) async {
      await loadV3GoldenAssets(tester);
      const size = Size(393, 852);
      tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await withClock(Clock.fixed(_now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: _demoFixture().providerOverrides(),
            child: MediaQuery(
              data: const MediaQueryData(size: size),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildV3GoldenTheme(),
                home: const V3BillsPage(
                  hasBottomNav: false,
                  focusSubscriptionId: 'u20',
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(V3BillsPage.focusDelay);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byKey(V3BillsPage.focusGlowKey), findsOneWidget);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            '../golden/goldens/v3_bills_missed_focus_glow.393dp.light.png',
          ),
        );
        await tester.pump(const Duration(seconds: 3));
      });
    });
  });
}
