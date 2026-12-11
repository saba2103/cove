// V3.19e: Accounts & cards as passbooks, with the chip (change 09, 65, 79).
//
// The passbooks fixture: HDFC Bank ··7781 (Saba, 19 auto-debits, salary),
// SBI ··4410 and Kotak ··6015 (Saba, no auto-debits), ICICI Bank ··2290
// (Ancy, 1 auto-debit), and the six cards (three each).
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'account_sheet_harness.dart';

Future<void> _pump(
  WidgetTester tester,
  V3AccountFixture fixture, {
  Widget page = const V3AccountsAndCardsPage(hasBottomNav: false),
  V3View view = V3View.together,
  Size size = const Size(393, 1600),
  double textScale = 1,
}) async {
  await withClock(Clock.fixed(fixture.now), () async {
    await loadV3GoldenAssets(tester);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...fixture.providerOverrides(),
          v3ViewProvider.overrideWith(() => V3ViewController(view)),
        ],
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: CoveTheme.lightTheme,
            home: V3ToastHost(autoDismiss: false, child: page),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Set<String> _passbookLast4(WidgetTester tester) => {
  for (final p in tester.widgetList<V3Passbook>(find.byType(V3Passbook)))
    p.last4,
};

String _heroNote(WidgetTester tester) => tester
    .widget<V3InlineMonoText>(find.byKey(V3AccountsAndCardsPage.heroSublineKey))
    .text;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  group('the three views, 4 accounts and 6 cards', () {
    testWidgets('Together: every passbook and card, one-line note', (
      tester,
    ) async {
      await _pump(tester, V3AccountFixtures.passbooks());
      expect(find.text('Accounts'), findsWidgets);
      expect(find.byKey(V3AccountsAndCardsPage.subtitleKey), findsNothing);
      expect(_passbookLast4(tester), {'7781', '4410', '2290', '6015'});
      expect(find.byType(V3CardFace), findsNWidgets(6));
      expect(_heroNote(tester), "Yours ₹1,14,459 · Ancy's ₹16,511");
      expect(find.text('FOR NOVEMBER'), findsOneWidget);
    });

    testWidgets("Saba's view: Saba's accounts and cards", (tester) async {
      await _pump(
        tester,
        V3AccountFixtures.passbooks(),
        view: V3View.viewer,
      );
      expect(_passbookLast4(tester), {'7781', '4410', '6015'});
      expect(find.byType(V3CardFace), findsNWidgets(3));
      expect(
        _heroNote(tester),
        'From HDFC Bank ··7781. Salary lands on 1 Nov.',
      );
    });

    testWidgets("Ancy's view: Ancy's account and cards", (tester) async {
      await _pump(
        tester,
        V3AccountFixtures.passbooks(),
        view: V3View.partner,
      );
      expect(_passbookLast4(tester), {'2290'});
      expect(find.byType(V3CardFace), findsNWidgets(3));
      // Ancy's salary lands in ICICI in the fixture, so the note says so
      // (the frame's "From ICICI ••2290." has no salary there).
      expect(
        _heroNote(tester),
        'From ICICI Bank ··2290. Salary lands on 1 Nov.',
      );
    });
  });

  testWidgets('a passbook: details only, one button, opens the account', (
    tester,
  ) async {
    final opened = <String>[];
    await _pump(
      tester,
      V3AccountFixtures.passbooks(),
      page: V3AccountsAndCardsPage(
        hasBottomNav: false,
        onOpenEntry: (e) => opened.add(e.id),
      ),
    );
    final book = find.byKey(
      V3AccountsAndCardsPage.bankRowKey(V3AccountFixture.bank7781Id),
    );
    expect(
      find.descendant(of: book, matching: find.text('PASSBOOK')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: book, matching: find.text('HDFC Bank')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: book, matching: find.text('•••• 7781')),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(book),
      matchesSemantics(
        label: 'Salary account, HDFC Bank, ending 7781, Saba',
        isButton: true,
        hasTapAction: true,
      ),
    );
    // About 128 high, 10 apart.
    expect(tester.getSize(book).height, inInclusiveRange(118, 138));
    await tester.tap(book);
    expect(opened, [V3AccountFixture.bank7781Id]);
  });

  testWidgets('a card face: name, last 4, the chip, this cycle, dates', (
    tester,
  ) async {
    await _pump(tester, V3AccountFixtures.passbooks());
    final face = find.byKey(
      V3AccountsAndCardsPage.cardRowKey(V3AccountFixture.cardRegaliaId),
    );
    expect(tester.getSize(face), const Size(272, 170));
    expect(
      find.descendant(of: face, matching: find.byType(V3CardChip)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: face, matching: find.text('•••• •••• 4821')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: face, matching: find.text('STATEMENT · PAY BY')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: face, matching: find.text('12 Nov · 2 Dec')),
      findsOneWidget,
    );
  });

  testWidgets('an account with no auto-debits says so in the frame words', (
    tester,
  ) async {
    await _pump(
      tester,
      V3AccountFixtures.passbooks(),
      page: bankSheetHost('acc_bank_4410'),
    );
    expect(find.text(kNoAutoDebitsLine), findsOneWidget);
    expect(find.text('Yours · Savings', findRichText: true), findsOneWidget);
    expect(find.text('None'), findsOneWidget);
  });

  testWidgets('a single account: one passbook, no cards', (tester) async {
    await _pump(tester, V3AccountFixtures.oneBankOnly());
    expect(find.byType(V3Passbook), findsOneWidget);
    expect(find.byType(V3CardFace), findsNothing);
  });

  testWidgets('0 accounts hands over to the day-one page', (tester) async {
    await _pump(tester, V3AccountFixtures.dayOne());
    expect(find.byKey(V3AccountsAndCardsPage.dayOneBodyKey), findsOneWidget);
    expect(find.text('Accounts & cards'), findsOneWidget);
    expect(find.byType(V3Passbook), findsNothing);
  });

  testWidgets('V3.19i: only stopped accounts still count as something', (
    tester,
  ) async {
    final full = V3AccountFixtures.stoppedAccounts();
    final stoppedOnly = V3AccountFixture(
      scenario: V3AccountScenario.today,
      base: full.base,
      accounts: [
        for (final a in full.accounts)
          a.copyWith(closedAt: Value<DateTime?>(DateTime.utc(2026, 10, 20))),
      ],
      statementChecks: const [],
      expenses: full.expenses,
      subscriptions: full.subscriptions,
      payments: full.payments,
      incomes: full.incomes,
      incomeAmounts: full.incomeAmounts,
      incomeReceipts: full.incomeReceipts,
    );
    await _pump(tester, stoppedOnly);
    expect(find.byKey(V3AccountsAndCardsPage.dayOneBodyKey), findsNothing);
    expect(find.byKey(V3AccountsAndCardsPage.stoppedSectionKey), findsOneWidget);
  });

  testWidgets('V3.19i: one card makes day one vanish', (tester) async {
    await _pump(tester, V3AccountFixtures.oneCardOnly());
    expect(find.byKey(V3AccountsAndCardsPage.dayOneBodyKey), findsNothing);
  });

  test('the More card counts 6 cards and 4 accounts', () {
    final fixture = V3AccountFixtures.passbooks();
    final container = ProviderContainer(
      overrides: fixture.providerOverrides(),
    );
    addTearDown(container.dispose);
    final counts = withClock(
      Clock.fixed(fixture.now),
      () => container.read(v3MoreAccountCountsProvider),
    );
    expect(counts, (cards: 6, banks: 4));
  });

  testWidgets('200 percent on 320 x 568: no clipping, the switch reachable', (
    tester,
  ) async {
    await _pump(
      tester,
      V3AccountFixtures.passbooks(),
      size: const Size(320, 568),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    final pill = find.byType(V3ViewPill);
    expect(pill, findsOneWidget);
    expect(tester.getSize(pill).height, greaterThanOrEqualTo(44));
    await tester.tap(pill);
    await tester.pumpAndSettle();
    expect(find.text('Together'), findsWidgets);
    await tester.tapAt(const Offset(10, 560));
    await tester.pumpAndSettle();

    // The cards' labels sit inside the face at 200 percent.
    final face = find.byKey(
      V3AccountsAndCardsPage.cardRowKey(V3AccountFixture.cardRegaliaId),
    );
    await tester.scrollUntilVisible(
      face,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final faceRect = tester.getRect(face);
    for (final label in ['THIS CYCLE', 'STATEMENT · PAY BY']) {
      final r = tester.getRect(
        find.descendant(of: face, matching: find.text(label)),
      );
      expect(faceRect.contains(r.topLeft) && faceRect.contains(r.bottomRight),
          isTrue, reason: label);
    }
    expect(tester.takeException(), isNull);
  });
}
