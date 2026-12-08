// V3.15c: who pays as three photo tiles, half each, photos on the rows.
import 'dart:io';
import 'dart:ui' show CheckedState;

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/commitments/v3_who_pays_tiles.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

/// The same household, seen from Ancy's phone.
V3CommitmentFixture onAncysPhone(V3CommitmentFixture f) => V3CommitmentFixture(
      scenario: f.scenario,
      now: f.now,
      activeMonth: f.activeMonth,
      home: f.home,
      authUser: CoveUser(
        id: V3CommitmentFixture.partnerUserId,
        email: 'ancy@cove.app',
        displayName: f.partnerProfile.displayName,
      ),
      viewerProfile: UserProfileState(
        displayName: f.partnerProfile.displayName,
        email: 'ancy@cove.app',
      ),
      partnerProfile: PartnerProfileState(
        displayName: f.viewerProfile.displayName,
        userId: V3CommitmentFixture.viewerUserId,
      ),
      hasPartner: f.hasPartner,
      viewerAvatar: f.partnerAvatar ?? f.viewerAvatar,
      partnerAvatar: f.viewerAvatar,
      budgetRows: f.budgetRows,
      expenses: f.expenses,
      subscriptions: f.subscriptions,
      payments: f.payments,
      incomes: f.incomes,
      incomeAmounts: f.incomeAmounts,
      incomeReceipts: f.incomeReceipts,
    );

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required List<Override> overrides,
  Size size = const Size(393, 1400),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final scaler = TextScaler.linear(textScale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            size: size,
            textScaler: scaler,
            disableAnimations: true,
          ),
          child: c!,
        ),
        home: V3ToastHost(child: Scaffold(body: child)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _show(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
}

const _billDraft = V3AddBillDraft(
  name: 'Gardener',
  rawAmount: '1500',
  category: 'Home',
  dueDay: 5,
  markedHow: CommitmentMarkedHow.manual,
  remindDaysBefore: 2,
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage =
        const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
  });

  group('half each', () {
    test('the two halves always add up to the bill', () {
      for (final total in [0, 1, 2, 3, 150000, 150001, 99999, 1234567]) {
        final s = splitHalfEachPaise(total);
        expect(s.viewerPaise + s.otherPaise, total);
        expect(s.otherPaise - s.viewerPaise, inInclusiveRange(0, 1));
      }
    });

    test('an odd paisa: the viewer rounds down, the other takes the rest', () {
      final s = splitHalfEachPaise(150001);
      expect(s.viewerPaise, 75000);
      expect(s.otherPaise, 75001);
      final r = splitHalfEach(1500.01);
      expect(r.viewer, 750.0);
      expect(r.other, 750.01);
      expect(r.viewer + r.other, closeTo(1500.01, 1e-9));
    });
  });

  group('the lines', () {
    test('You and Ancy, from each phone', () {
      // Saba's phone: the partner is Ancy.
      expect(
        whoPaysOneLine(CommitmentWhoPays.you, 'Ancy'),
        'It’s on you. Ancy sees it too.',
      );
      expect(
        whoPaysOneLine(CommitmentWhoPays.ancy, 'Ancy'),
        'It’s on Ancy. You see it too.',
      );
      // Ancy's phone: the partner is Saba.
      expect(
        whoPaysOneLine(CommitmentWhoPays.you, 'Saba'),
        'It’s on you. Saba sees it too.',
      );
      expect(
        whoPaysOneLine(CommitmentWhoPays.ancy, 'Saba'),
        'It’s on Saba. You see it too.',
      );
    });

    test('the quiet line of a legacy split', () {
      expect(
        whoPaysLegacySplitLine(
          const CommitmentCustomSplit(youAmount: 900, ancyAmount: 600),
        ),
        'Saved with ₹900 and ₹600. Saving makes it half each.',
      );
    });
  });

  group('rows', () {
    const viewer = V3AvatarPerson(name: 'Saba');
    const partner = V3AvatarPerson(name: 'Ancy');
    test('photos in Together only, never without a partner', () {
      for (final who in CommitmentWhoPays.values) {
        final t = rowWhoFor(
          view: V3View.together,
          hasPartner: true,
          who: who,
          viewer: viewer,
          partner: partner,
        );
        expect(t, isNotNull);
        expect(t!.people.length, who == CommitmentWhoPays.both ? 2 : 1);
        for (final v in [V3View.viewer, V3View.partner]) {
          expect(
            rowWhoFor(
              view: v,
              hasPartner: true,
              who: who,
              viewer: viewer,
              partner: partner,
            ),
            isNull,
          );
        }
        expect(
          rowWhoFor(
            view: V3View.together,
            hasPartner: false,
            who: who,
            viewer: viewer,
            partner: null,
          ),
          isNull,
        );
      }
      expect(
        rowWhoFor(
          view: V3View.together,
          hasPartner: true,
          who: CommitmentWhoPays.ancy,
          viewer: viewer,
          partner: partner,
        )!.spoken,
        'Who pays, Ancy',
      );
    });
  });

  group('the tiles', () {
    testWidgets('Add bill: three tiles, a radio group, and each state',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pump(
        tester,
        const V3BillSheet(initialDraft: _billDraft),
        overrides: fixture.providerOverrides(),
      );
      final section = find.byKey(V3WhoPaysKeys.section);
      await _show(tester, section);
      expect(find.text('WHO PAYS'), findsOneWidget);
      for (final who in CommitmentWhoPays.values) {
        expect(find.byKey(V3WhoPaysKeys.tile(who)), findsOneWidget);
      }
      expect(find.text('You'), findsWidgets);
      expect(find.text('Ancy'), findsWidgets);
      expect(find.text('Both'), findsOneWidget);
      // Both by default with a partner: the strip, the amounts, half each.
      expect(find.byKey(V3WhoPaysKeys.strip), findsOneWidget);
      expect(find.text('Half each, the same for both of you.'), findsOneWidget);
      final amounts = tester.getSemantics(find.byKey(V3WhoPaysKeys.amounts));
      expect(amounts.label, 'You ₹750, Ancy ₹750');
      // The strip is 6 high, the tiles 48 at least.
      expect(tester.getSize(find.byKey(V3WhoPaysKeys.strip)).height, 6);
      for (final who in CommitmentWhoPays.values) {
        final size = tester.getSize(find.byKey(V3WhoPaysKeys.tile(who)));
        expect(size.height, greaterThanOrEqualTo(48));
        expect(size.width, greaterThanOrEqualTo(44));
      }

      // Radio group: each tile is checkable, mutually exclusive, named.
      final handle = tester.ensureSemantics();
      final both = tester.getSemantics(
        find.byKey(V3WhoPaysKeys.tile(CommitmentWhoPays.both)),
      );
      expect(both.label, 'Both');
      expect(both.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      expect(both.flagsCollection.isChecked, CheckedState.isTrue);
      expect(
        find.bySemanticsLabel('Who pays'),
        findsOneWidget,
      );
      handle.dispose();

      await tester.tap(find.byKey(V3WhoPaysKeys.tile(CommitmentWhoPays.you)));
      await tester.pumpAndSettle();
      expect(find.text('It’s on you. Ancy sees it too.'), findsOneWidget);
      expect(find.byKey(V3WhoPaysKeys.strip), findsNothing);

      await tester.tap(find.byKey(V3WhoPaysKeys.tile(CommitmentWhoPays.ancy)));
      await tester.pumpAndSettle();
      expect(find.text('It’s on Ancy. You see it too.'), findsOneWidget);
    });

    testWidgets('on Ancy’s phone the lines read from her side',
        (tester) async {
      final fixture = onAncysPhone(V3CommitmentFixtures.today());
      await _pump(
        tester,
        const V3BillSheet(
          initialDraft: V3AddBillDraft(
            name: 'Gardener',
            rawAmount: '1500',
            category: 'Home',
            dueDay: 5,
            markedHow: CommitmentMarkedHow.manual,
            whoPays: CommitmentWhoPays.you,
            remindDaysBefore: 2,
          ),
        ),
        overrides: fixture.providerOverrides(),
      );
      await _show(tester, find.byKey(V3WhoPaysKeys.section));
      expect(find.text('It’s on you. Saba sees it too.'), findsOneWidget);
      await tester.tap(find.byKey(V3WhoPaysKeys.tile(CommitmentWhoPays.ancy)));
      await tester.pumpAndSettle();
      expect(find.text('It’s on Saba. You see it too.'), findsOneWidget);
    });

    testWidgets('Add subscription, yearly bill and loan have the tiles',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      for (final sheet in <Widget>[
        const V3BillSheet(initialKind: CommitmentKind.subscription),
        const V3BillSheet(
          initialKind: CommitmentKind.subscription,
          initialDraft: V3AddBillDraft(
            name: 'Prime',
            rawAmount: '1499',
            category: 'Shopping',
            dueDay: 15,
            cycle: V3BillCycle.annual,
            annualMonth: 3,
            markedHow: CommitmentMarkedHow.manual,
            remindDaysBefore: 2,
          ),
        ),
        const V3LoanSheet(),
      ]) {
        await _pump(tester, sheet, overrides: fixture.providerOverrides());
        await _show(tester, find.byKey(V3WhoPaysKeys.section));
        for (final who in CommitmentWhoPays.values) {
          expect(find.byKey(V3WhoPaysKeys.tile(who)), findsOneWidget);
        }
        expect(find.text('Custom split'), findsNothing);
        expect(find.text('By pay'), findsNothing);
      }
    });

    testWidgets('without a partner the section is not shown', (tester) async {
      final fixture = V3CommitmentFixtures.dayOne();
      for (final sheet in <Widget>[
        const V3BillSheet(initialDraft: _billDraft),
        const V3LoanSheet(),
      ]) {
        await _pump(
          tester,
          sheet,
          overrides: fixture.providerOverrides(),
        );
        expect(find.byKey(V3WhoPaysKeys.section), findsNothing);
        expect(find.text('WHO PAYS'), findsNothing);
      }
    });

    testWidgets('a legacy custom split shows Both and the quiet line',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      final cook = fixture.subscriptions
          .firstWhere((s) => s.id == 'u9')
          .copyWith(
            splitJson: const Value<String?>('{"you":4500,"ancy":3000}'),
          );
      await _pump(
        tester,
        V3BillSheet(existingSubscription: cook),
        overrides: fixture.providerOverrides(),
      );
      await _show(tester, find.byKey(V3WhoPaysKeys.section));
      final both = tester.widget<Semantics>(
        find
            .descendant(
              of: find.byKey(V3WhoPaysKeys.tile(CommitmentWhoPays.both)),
              matching: find.byType(Semantics),
            )
            .first,
      );
      expect(both.properties.checked, isTrue);
      expect(
        find.text(
          'Saved with ₹4,500 and ₹3,000. Saving makes it half each.',
          findRichText: true,
        ),
        findsOneWidget,
      );

      // On Ancy's phone the same row reads from her side.
      await tester.pumpWidget(const SizedBox.shrink());
      await _pump(
        tester,
        V3BillSheet(existingSubscription: cook),
        overrides: onAncysPhone(fixture).providerOverrides(),
      );
      await _show(tester, find.byKey(V3WhoPaysKeys.section));
      expect(
        find.text(
          'Saved with ₹3,000 and ₹4,500. Saving makes it half each.',
          findRichText: true,
        ),
        findsOneWidget,
      );
    });

    testWidgets('200 percent on 320 x 568: names wrap, nothing clips',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pump(
        tester,
        const V3BillSheet(initialDraft: _billDraft),
        overrides: fixture.providerOverrides(),
        size: const Size(320, 568),
        textScale: 2.0,
      );
      await _show(tester, find.byKey(V3WhoPaysKeys.section));
      expect(tester.takeException(), isNull);
      for (final who in CommitmentWhoPays.values) {
        final tile = find.byKey(V3WhoPaysKeys.tile(who));
        final size = tester.getSize(tile);
        expect(size.height, greaterThanOrEqualTo(48));
        expect(size.width, greaterThanOrEqualTo(44));
        for (final p in tester.renderObjectList<RenderParagraph>(
          find.descendant(of: tile, matching: find.byType(RichText)),
        )) {
          expect(p.didExceedMaxLines, isFalse);
        }
      }
    });
  });

  group('photos on the rows', () {
    Future<void> setView(WidgetTester tester, V3View v) async {
      final container = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );
      container.read(v3ViewProvider.notifier).pick(v);
      await tester.pumpAndSettle();
    }

    testWidgets('Bills: in Together each row has photos; not in a person’s',
        (tester) async {
      final fixture =
          V3CommitmentFixtures.today(includeYearlySetAsideBills: true);
      await withClock(Clock.fixed(fixture.now), () async {
        await _pump(
          tester,
          const V3BillsPage(),
          overrides: fixture.providerOverrides(),
          size: const Size(393, 3200),
        );
        final all = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('v3_row_who_'),
        );
        expect(all, findsWidgets);
        for (final e in all.evaluate()) {
          final id = (e.widget.key! as ValueKey<String>).value.substring(
                'v3_row_who_'.length,
              );
          final sub = fixture.subscriptions.firstWhere((s) => s.id == id);
          final who = resolveEffectiveWhoPays(
            sub,
            homeCreatorId: fixture.home.createdBy,
          );
          expect(
            (e.widget as V3AvatarStack).people.length,
            who == CommitmentWhoPays.both ? 2 : 1,
          );
        }
        // Not on the yearly set-aside rows.
        final yearly = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith(
                    'v3_bills_yearly_row_',
                  ),
        );
        expect(yearly, findsWidgets);
        for (final e in yearly.evaluate()) {
          expect(
            find.descendant(
              of: find.byWidget(e.widget),
              matching: find.byType(V3AvatarStack),
            ),
            findsNothing,
          );
        }
        await setView(tester, V3View.viewer);
        expect(all, findsNothing);
      });
    });

    testWidgets('Loans: photos in Together only', (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await _pump(
          tester,
          const V3AllLoansPage(),
          overrides: fixture.providerOverrides(),
          size: const Size(393, 3200),
        );
        final photos = find.byWidgetPredicate(
          (w) =>
              w is V3AvatarStack &&
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('v3_row_who_'),
        );
        expect(photos, findsWidgets);
        await setView(tester, V3View.partner);
        expect(photos, findsNothing);
      });
    });
  });

  test('no By pay or Custom split string in lib/v3', () {
    final hits = <String>[];
    for (final f in Directory('lib/v3').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final banned in ['By pay', 'Custom split', 'by pay (']) {
        if (src.contains("'$banned") || src.contains('"$banned')) {
          hits.add('${f.path}: $banned');
        }
      }
    }
    expect(hits, isEmpty);
  });
}
