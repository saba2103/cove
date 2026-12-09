import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'account_sheet_harness.dart';
import 'item_sheet_harness.dart';

/// V3.14e: cards and bank accounts as tall item sheets (changes 27, 44;
/// Figma 692:44807, 692:45081, 692:32715, 692:32767, 692:32876). The writes
/// (Save, Stop tracking, Delete and Undo) run on a live database in
/// `v3_accounts_pages_test.dart` ("V3.14e live" group).
Future<void> _pump(
  WidgetTester tester, {
  required V3AccountFixture fixture,
  required Widget home,
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: fixture.providerOverrides(),
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: home,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('guard: no lib code names V3CardPage or V3BankAccountPage', () {
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      if (RegExp(r'\bV3CardPage\b|\bV3BankAccountPage\b').hasMatch(src)) {
        hits.add(f.path);
      }
    }
    expect(hits, isEmpty);
    expect(File('lib/v3/accounts/v3_card_page.dart').existsSync(), isFalse);
    expect(
      File('lib/v3/accounts/v3_bank_account_page.dart').existsSync(),
      isFalse,
    );
  });

  final today = V3AccountFixtures.today();

  testWidgets(
    'card view is read only; the pencil makes the same sheet Edit card',
    (tester) async {
      await withClock(Clock.fixed(today.now), () async {
        await _pump(
          tester,
          fixture: today,
          home: cardSheetHost(V3AccountFixture.cardRegaliaId),
        );
        // Over the page behind, as a tall sheet.
        expect(find.byKey(itemSheetHostPageKey), findsOneWidget);
        expect(find.byKey(V3ItemSheet.sheetKey), findsOneWidget);
        expect(find.byKey(V3CardView.pageKey), findsOneWidget);
        // Read only: no Delete, no Save, no form.
        expect(find.byKey(V3AccountSheet.deleteButtonKey), findsNothing);
        expect(find.byKey(V3AccountSheet.sheetKey), findsNothing);
        expect(find.text('Delete this card'), findsNothing);

        final sheetBefore = tester.state(find.byKey(V3ItemSheet.sheetKey));
        await tester.tap(find.byKey(V3CardView.editButtonKey));
        await tester.pumpAndSettle();
        // The same sheet (no second route) is now the form.
        expect(find.byKey(V3ItemSheet.sheetKey), findsOneWidget);
        expect(tester.state(find.byKey(V3ItemSheet.sheetKey)), sheetBefore);
        expect(find.byKey(V3CardView.pageKey), findsNothing);
        expect(find.byKey(V3AccountSheet.sheetKey), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
          'Edit card',
        );
        // The form's big title and bottom Save are gone; Delete is at the end.
        expect(find.byKey(V3AccountSheet.titleKey), findsNothing);
        expect(find.byKey(V3AccountSheet.saveButtonKey), findsNothing);
        await tester.ensureVisible(find.byKey(V3AccountSheet.deleteButtonKey));
        expect(find.text('Delete this card'), findsOneWidget);

        // Cancel with nothing changed lands on the view without a confirm.
        await tester.tap(find.byKey(V3ItemSheet.cancelKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
        expect(find.byKey(V3CardView.pageKey), findsOneWidget);
      });
    },
  );

  testWidgets(
    'a changed Edit account asks Discard this? on Cancel and Android back',
    (tester) async {
      await withClock(Clock.fixed(today.now), () async {
        await _pump(
          tester,
          fixture: today,
          home: bankSheetHost(V3AccountFixture.bank7781Id),
        );
        await tester.tap(find.byKey(V3BankAccountView.editButtonKey));
        await tester.pumpAndSettle();
        expect(
          tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
          'Edit account',
        );
        await tester.enterText(
          find.byKey(V3AccountSheet.nicknameInputKey),
          'Salary bank',
        );
        await tester.pump();

        await tester.tap(find.byKey(V3ItemSheet.cancelKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
        await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3AccountSheet.sheetKey), findsOneWidget);

        // Android back in a form is Cancel.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
        await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BankAccountView.pageKey), findsOneWidget);
        expect(find.text('Salary bank'), findsNothing);

        // Android back from the view closes the sheet.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
        expect(find.byKey(itemSheetHostPageKey), findsOneWidget);
      });
    },
  );

  testWidgets('a stopped account is a read-only view with no pencil', (
    tester,
  ) async {
    final stopped = V3AccountFixtures.stoppedAccounts();
    await withClock(Clock.fixed(stopped.now), () async {
      await _pump(
        tester,
        fixture: stopped,
        home: bankSheetHost(V3AccountFixture.bank2290Id),
      );
      expect(find.byKey(V3BankAccountView.pageKey), findsOneWidget);
      expect(find.byKey(V3BankAccountView.stoppedCapsKey), findsOneWidget);
      expect(find.byKey(V3BankAccountView.editButtonKey), findsNothing);
      expect(find.byKey(V3ItemSheet.closeKey), findsOneWidget);

      await _pump(
        tester,
        fixture: stopped,
        home: cardSheetHost(V3AccountFixture.cardSbiId),
      );
      expect(find.byKey(V3CardView.stoppedCardKey), findsOneWidget);
      expect(find.byKey(V3CardView.editButtonKey), findsNothing);
    });
  });

  testWidgets(
    'Accounts and cards opens a card and an account over itself; totals do not change',
    (tester) async {
      await withClock(Clock.fixed(today.now), () async {
        await _pump(
          tester,
          fixture: today,
          size: const Size(393, 1400),
          home: const V3ToastHost(child: V3AccountsAndCardsPage()),
        );
        num hero() => tester
            .widget<CoveAmount>(
              find.byKey(V3AccountsAndCardsPage.heroAmountKey),
            )
            .amount;
        final before = hero();
        // V3.15f (change 79): every bank's auto-debits, Saba's and Ancy's.
        expect(before, 114459.0 + 16511.0);

        await tester.tap(
          find.byKey(
            V3AccountsAndCardsPage.cardRowKey(V3AccountFixture.cardRegaliaId),
          ),
        );
        await tester.pumpAndSettle();
        // The page stays drawn behind the sheet.
        expect(find.byKey(V3CardView.pageKey), findsOneWidget);
        expect(
          find.byKey(V3AccountsAndCardsPage.pageKey, skipOffstage: false),
          findsOneWidget,
        );
        expect(
          tester
              .widget<CoveAmount>(find.byKey(V3CardView.cycleTotalKey))
              .amount,
          17039.0,
        );
        await tester.tap(find.byKey(V3ItemSheet.closeKey));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(
            V3AccountsAndCardsPage.bankRowKey(V3AccountFixture.bank7781Id),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3BankAccountView.pageKey), findsOneWidget);
        expect(
          tester
              .widget<CoveAmount>(find.byKey(V3BankAccountView.heroAmountKey))
              .amount,
          114459.0,
        );
        await tester.tap(find.byKey(V3ItemSheet.closeKey));
        await tester.pumpAndSettle();
        expect(hero(), before);
      });
    },
  );

  testWidgets(
    '200% text on 320 x 568: the view scrolls and Delete is reachable in the form',
    (tester) async {
      await withClock(Clock.fixed(today.now), () async {
        await _pump(
          tester,
          fixture: today,
          size: const Size(320, 568),
          textScale: 2.0,
          home: cardSheetHost(V3AccountFixture.cardRegaliaId),
        );
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.byKey(V3CardView.footerKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3CardView.footerKey), findsOneWidget);

        await tester.ensureVisible(find.byKey(V3CardView.editButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3CardView.editButtonKey));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(V3AccountSheet.deleteButtonKey));
        await tester.pumpAndSettle();
        expect(
          find.byKey(V3AccountSheet.deleteButtonKey).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    },
  );
}
