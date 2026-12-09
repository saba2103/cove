// V3.16g: Accounts and cards from the entry 53 frames: Add a card / Add an
// account (692:32584, 692:32663), Link EMIs (692:32631), Edit card / Edit
// account (692:32715, 692:32767), Stop tracking (692:32829), Stopped at the
// foot (692:32843) and a stopped account, read only (692:32876). The live
// Stop / Track it again test is in `v3_accounts_pages_test.dart` ("V3.16g").
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'account_sheet_harness.dart';

final DateTime _t0 = DateTime.utc(2026, 10, 1, 9);

LocalAccount _account(String id, {String kind = 'bank', DateTime? closedAt}) =>
    LocalAccount(
      id: id,
      homeId: V3AccountFixture.homeId,
      kind: kind,
      nickname: 'SBI',
      last4: '4410',
      ownerUserId: V3AccountFixture.viewerUserId,
      statementDay: kind == 'card' ? 12 : null,
      dueDay: null,
      topUpDay: 28,
      createdAt: _t0,
      createdBy: V3AccountFixture.viewerUserId,
      updatedAt: _t0,
      closedAt: closedAt,
    );

LocalSubscription _emi(
  String id,
  String name,
  double amount,
  int total,
  int paid,
) => LocalSubscription(
  id: id,
  homeId: V3AccountFixture.homeId,
  name: name,
  amount: amount,
  currency: 'INR',
  billingCycle: 'monthly',
  nextBillingDate: DateTime.utc(2026, 11, 18),
  isActive: true,
  isPrivate: false,
  kind: 'loan',
  loanType: 'card_emi',
  lender: 'Amazon Pay ICICI',
  dueDay: 18,
  markedHow: 'manual',
  whoPays: 'you',
  totalInstallments: total,
  paidInstallments: paid,
  createdAt: _t0,
  createdBy: V3AccountFixture.viewerUserId,
);

CardEmiLinkOffer _offer() => CardEmiLinkOffer(
  card: _account(
    'card_3390',
    kind: 'card',
  ).copyWith(nickname: 'Amazon Pay ICICI', last4: '3390'),
  matchingEmis: [
    _emi('emi_phone', 'Phone EMI', 4165, 12, 4),
    _emi('emi_sofa', 'Sofa EMI', 2500, 10, 5),
  ],
);

Future<void> _pump(
  WidgetTester tester, {
  required Widget home,
  V3AccountFixture? fixture,
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final f = fixture ?? V3AccountFixtures.today();
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: f.providerOverrides(),
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(child: home),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// A page with one button that runs [onTap] with its context.
Widget _launcher(Future<void> Function(BuildContext) onTap) => Scaffold(
  body: Builder(
    builder: (context) => Center(
      child: TextButton(
        key: const ValueKey<String>('go'),
        onPressed: () => onTap(context),
        child: const Text('go'),
      ),
    ),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('maths', () {
    test('the last due day on or before the stop, clamped to the month', () {
      final stop = DateTime(2026, 12, 5);
      expect(lastDueOnOrBefore(2, stop), DateTime(2026, 12, 2));
      expect(lastDueOnOrBefore(5, stop), DateTime(2026, 12, 5));
      expect(lastDueOnOrBefore(20, stop), DateTime(2026, 11, 20));
      expect(lastDueOnOrBefore(31, stop), DateTime(2026, 11, 30));
      expect(
        lastDueOnOrBefore(15, DateTime(2027, 1, 3)),
        DateTime(2026, 12, 15),
      );
    });

    test('the stopped lines read as the frames', () {
      expect(
        formatStoppedTrackingOn(DateTime(2026, 12, 5)),
        'Stopped tracking on 5 Dec 2026',
      );
      expect(
        formatStoppedRowLine(DateTime(2026, 12, 5)),
        'Stopped 5 Dec · read only',
      );
      final rows = buildStoppedAccountHistory(
        autoDebits: [
          BankAutoDebitItem(
            subscription: _emi('car', 'Car loan EMI', 25201, 60, 10),
            kind: null,
            dueOn: '2026-12-05',
            dueDate: DateTime(2026, 12, 5),
            dayOfMonth: 5,
            subtitle: '',
            amountPaise: 2520100,
          ),
          BankAutoDebitItem(
            subscription: _emi('rent', 'Rent', 85000, 0, 0),
            kind: null,
            dueOn: '2026-12-02',
            dueDate: DateTime(2026, 12, 2),
            dayOfMonth: 2,
            subtitle: '',
            amountPaise: 8500000,
          ),
        ],
        stoppedOn: DateTime(2026, 12, 5),
      );
      expect(rows.map((r) => r.title), ['Rent', 'Car loan EMI']);
      expect(rows.map((r) => r.value), ['₹85,000 · 2 Dec', '₹25,201 · 5 Dec']);
    });

    test('a new item copied from an old one skips a stopped account', () {
      final byId = {
        'live': _account('live'),
        'gone': _account('gone', closedAt: _t0),
      };
      expect(trackedAccountRefOrNull('live', byId), 'live');
      expect(trackedAccountRefOrNull('gone', byId), isNull);
      expect(trackedAccountRefOrNull('unknown', byId), 'unknown');
      expect(trackedAccountRefOrNull(null, byId), isNull);
    });

    test('a stopped account is out of every picker, kept on an old item', () {
      final accounts = [
        _account('live'),
        _account('gone', closedAt: _t0),
        _account('card_gone', kind: 'card', closedAt: _t0),
      ];
      for (final place in AccountChipPlace.values) {
        final ids = buildAccountChipsForPlace(
          place: place,
          accounts: accounts,
        ).map((e) => e.account?.id).toSet();
        expect(ids.contains('gone'), isFalse, reason: '$place');
        expect(ids.contains('card_gone'), isFalse, reason: '$place');
      }
      final old = buildAccountChipsForPlace(
        place: AccountChipPlace.autoBill,
        accounts: accounts,
        selectedAccountId: 'gone',
      );
      expect(old.any((e) => e.account?.id == 'gone' && e.isSelected), isTrue);
    });

    test('no field takes more than four digits of a number', () {
      AccountFormValidation check(String nickname, String last4) =>
          evaluateAccountForm(
            kind: AccountKind.card,
            rawNickname: nickname,
            rawLast4: last4,
            statementDay: 12,
            dueDay: null,
            topUpDay: 28,
          );
      expect(check('HDFC Regalia', '4821').isValid, isTrue);
      expect(check('HDFC Regalia', '48211').isValid, isFalse);
      expect(check('HDFC Regalia', '4111111111111111').isValid, isFalse);
      expect(check('HDFC 4111 1111 1111 1111', '1111').isValid, isFalse);
      expect(check('HDFC 4111-1111', '1111').isValid, isFalse);
      expect(check('Card 2024', '1111').isValid, isTrue);
    });

    test('Link EMIs words', () {
      expect(
        formatEmiLinkRowMeta(_emi('a', 'Phone EMI', 4165, 12, 4)),
        '₹4,165 a month · 8 left',
      );
      expect(
        formatEmiLinkRowMeta(_emi('a', 'Phone EMI', 4165, 0, 0)),
        '₹4,165 a month',
      );
      expect(formatLinkEmisButton(2), 'Link 2 EMIs');
      expect(formatLinkEmisButton(1), 'Link 1 EMI');
    });
  });

  group('screens', () {
    testWidgets('the + asks A card / An account, then the frame fields', (
      tester,
    ) async {
      final fixture = V3AccountFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await _pump(
          tester,
          fixture: fixture,
          home: _launcher((c) => openAddAccount(c)),
        );
        await tester.tap(find.byKey(const ValueKey<String>('go')));
        await tester.pumpAndSettle();
        expect(find.text('ADD'), findsOneWidget);
        await tester.tap(find.text('A card'));
        await tester.pumpAndSettle();
        expect(find.text('Add a card'), findsOneWidget);
        expect(find.text('New card'), findsOneWidget);
        expect(find.text('NICKNAME'), findsOneWidget);
        expect(find.text('LAST 4'), findsOneWidget);
        expect(find.text('Statement on'), findsOneWidget);
        expect(find.text('Pay by'), findsOneWidget);
        expect(find.text('Add card'), findsOneWidget);

        // 16 digits are refused: Add card stays off.
        await tester.enterText(
          find.byKey(V3AccountSheet.nicknameInputKey),
          'Amazon Pay ICICI',
        );
        await tester.enterText(
          find.byKey(V3AccountSheet.last4InputKey),
          '4111111111111111',
        );
        await tester.pump();
        expect(
          tester
              .widget<V3Button>(find.byKey(V3AccountSheet.saveButtonKey))
              .onPressed,
          isNull,
        );
        await tester.enterText(
          find.byKey(V3AccountSheet.last4InputKey),
          '3390',
        );
        await tester.pump();
        expect(
          tester
              .widget<V3Button>(find.byKey(V3AccountSheet.saveButtonKey))
              .onPressed,
          isNotNull,
        );
      });
    });

    testWidgets('An account: BANK and Add account', (tester) async {
      final fixture = V3AccountFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await _pump(
          tester,
          fixture: fixture,
          home: _launcher((c) => openAddAccount(c)),
        );
        await tester.tap(find.byKey(const ValueKey<String>('go')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('An account'));
        await tester.pumpAndSettle();
        expect(find.text('Add an account'), findsOneWidget);
        expect(find.text('New account'), findsOneWidget);
        expect(find.text('BANK'), findsOneWidget);
        expect(find.text('NICKNAME'), findsNothing);
        expect(find.text('Add account'), findsOneWidget);
      });
    });

    testWidgets('Link EMIs: the frame words, untick one, Link 1 EMI', (
      tester,
    ) async {
      List<String>? picked;
      await _pump(
        tester,
        home: _launcher((c) async {
          picked = await V3EmiLinkOfferSheet.show(context: c, offer: _offer());
        }),
      );
      await tester.tap(find.byKey(const ValueKey<String>('go')));
      await tester.pumpAndSettle();
      expect(find.text('CARD ADDED'), findsOneWidget);
      expect(
        find.text('Link EMIs to Amazon Pay ICICI?', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'EMIs that ride on a card bill',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(
        find.text('₹4,165 a month · 8 left', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Link 2 EMIs'), findsOneWidget);

      await tester.tap(find.byKey(V3EmiLinkOfferSheet.emiRowKey('emi_sofa')));
      await tester.pumpAndSettle();
      expect(find.text('Link 1 EMI'), findsOneWidget);
      await tester.tap(find.byKey(V3EmiLinkOfferSheet.linkThemButtonKey));
      await tester.pumpAndSettle();
      expect(picked, ['emi_phone']);
    });

    testWidgets('Not now links nothing', (tester) async {
      List<String>? picked = const ['x'];
      await _pump(
        tester,
        home: _launcher((c) async {
          picked = await V3EmiLinkOfferSheet.show(context: c, offer: _offer());
        }),
      );
      await tester.tap(find.byKey(const ValueKey<String>('go')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3EmiLinkOfferSheet.notNowButtonKey));
      await tester.pumpAndSettle();
      expect(picked, isNull);
    });

    testWidgets('a card has no Stop tracking; an account has the link', (
      tester,
    ) async {
      final fixture = V3AccountFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await _pump(
          tester,
          fixture: fixture,
          size: const Size(393, 1200),
          home: cardSheetHost(V3AccountFixture.cardRegaliaId),
        );
        await tester.tap(find.byKey(V3CardView.editButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3AccountSheet.stopTrackingButtonKey), findsNothing);
        expect(find.text('Delete this card'), findsOneWidget);

        await _pump(
          tester,
          fixture: fixture,
          size: const Size(393, 1200),
          home: bankSheetHost(V3AccountFixture.bank7781Id),
        );
        await tester.tap(find.byKey(V3BankAccountView.editButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('BANK'), findsOneWidget);
        expect(find.text('Stop tracking this account'), findsOneWidget);
        expect(find.text('Delete this account'), findsOneWidget);
      });
    });

    testWidgets('a stopped account is read only, and Accounts lists it last', (
      tester,
    ) async {
      final stopped = V3AccountFixtures.stoppedAccounts();
      await withClock(Clock.fixed(stopped.now), () async {
        await _pump(
          tester,
          fixture: stopped,
          home: bankSheetHost(V3AccountFixture.bank2290Id),
        );
        expect(find.text('STOPPED · READ ONLY'), findsOneWidget);
        expect(
          find.text('Stopped tracking on 20 Oct 2026', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Track it again'), findsOneWidget);
        expect(find.byKey(V3BankAccountView.editButtonKey), findsNothing);
        expect(
          find.byKey(V3BankAccountView.keepInHereSectionKey),
          findsNothing,
        );

        await _pump(
          tester,
          fixture: stopped,
          size: const Size(393, 1600),
          home: const V3AccountsAndCardsPage(),
        );
        expect(
          find.descendant(
            of: find.byKey(
              V3AccountsAndCardsPage.stoppedRowKey(V3AccountFixture.bank2290Id),
            ),
            matching: find.text(
              'Stopped 20 Oct · read only',
              findRichText: true,
            ),
          ),
          findsOneWidget,
        );
      });
    });

    testWidgets('200 percent on 320 x 568: no overflow', (tester) async {
      final stopped = V3AccountFixtures.stoppedAccounts();
      await withClock(Clock.fixed(stopped.now), () async {
        await _pump(
          tester,
          fixture: stopped,
          size: const Size(320, 568),
          textScale: 2.0,
          home: bankSheetHost(V3AccountFixture.bank2290Id),
        );
        expect(tester.takeException(), isNull);

        await _pump(
          tester,
          fixture: stopped,
          size: const Size(320, 568),
          textScale: 2.0,
          home: _launcher((c) => openAddAccount(c)),
        );
        await tester.tap(find.byKey(const ValueKey<String>('go')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('A card'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await _pump(
          tester,
          fixture: stopped,
          size: const Size(320, 568),
          textScale: 2.0,
          home: _launcher(
            (c) => V3EmiLinkOfferSheet.show(context: c, offer: _offer()),
          ),
        );
        await tester.tap(find.byKey(const ValueKey<String>('go')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    });
  });
}
