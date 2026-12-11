// V3.15f: To-do, Mood and Accounts read the view (change log 36 and 79).
//
// Saba created the home; Ancy did not. To-do and Mood use the More fixture
// (to-dos added by each, owned by each and by nobody; a week of moods with
// "Just me" days on both sides), Accounts the accounts fixture (Bank ··7781
// is Saba's, Bank ··2290 Ancy's).
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/v3/accounts/account_page_helpers.dart';
import 'package:cove/v3/accounts/account_providers.dart';
import 'package:cove/v3/accounts/v3_accounts_and_cards_page.dart';
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_widgets.dart';
import 'package:cove/v3/more/todo_data.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'v3_15f_harness.dart';

const _phones = {"Saba's phone": false, "Ancy's phone": true};

String _inlineText(WidgetTester tester, Key key) =>
    tester.widget<V3InlineMonoText>(find.byKey(key)).text;

Future<ProviderContainer> _pumpAccounts(
  WidgetTester tester, {
  V3View view = V3View.together,
  Size size = const Size(393, 1400),
  double textScale = 1,
}) async {
  final fixture = V3AccountFixtures.today();
  late ProviderContainer container;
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
            home: const V3ToastHost(
              autoDismiss: false,
              child: V3AccountsAndCardsPage(hasBottomNav: false),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(
      tester.element(find.byType(V3AccountsAndCardsPage)),
    );
  });
  return container;
}

/// A widget test that unmounts the page and lets drift close its streams.
void _testWidgets(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  // ---------------------------------------------------------------- To-do
  group('To-do', () {
    final items = V3MoreFixture.today().items;
    Set<String> shown(String person, {required bool onAncyPhone}) {
      final view = moreViewOf(person, onAncyPhone: onAncyPhone);
      return {
        for (final i in items)
          if (todoInView(
            i,
            personId: person == 'Saba' ? moreSaba : moreAncy,
            isViewer: view == V3View.viewer,
          ))
            i.id,
      };
    }

    for (final MapEntry(key: phone, value: onAncy) in _phones.entries) {
      test("each person's to-dos, the shared and nobody's, on $phone", () {
        // Saba added or was given the gas cylinder and the power bank;
        // Ancy the swimwear. Nobody owns the rest, so both views show them.
        expect(shown('Saba', onAncyPhone: onAncy), {
          'todo_gas',
          'todo_parcel',
          'todo_atta',
          'todo_powerbank',
          'todo_sunscreen',
          'todo_flipflops',
        });
        expect(shown('Ancy', onAncyPhone: onAncy), {
          'todo_parcel',
          'todo_atta',
          'todo_swimwear',
          'todo_sunscreen',
          'todo_flipflops',
        });
        // Together shows all: every item is in one view or the other.
        expect(
          shown('Saba', onAncyPhone: onAncy)
              .union(shown('Ancy', onAncyPhone: onAncy)),
          {for (final i in items) i.id},
        );
      });
    }

    test('an item given to the other person by its adder shows for both', () {
      final given = items
          .firstWhere((i) => i.id == 'todo_gas')
          .copyWith(owner: const Value<String?>(moreAncy));
      expect(todoInView(given, personId: moreSaba, isViewer: true), isTrue);
      expect(todoInView(given, personId: moreAncy, isViewer: false), isTrue);
    });

    for (final MapEntry(key: phone, value: onAncy) in _phones.entries) {
      _testWidgets("Ancy's view on $phone: the pill, her line, her rows",
          (tester) async {
        final db = await moreDb();
        addTearDown(db.close);
        await pumpMorePage(
          tester,
          overrides: moreOverrides(
            db,
            onAncyPhone: onAncy,
            view: moreViewOf('Ancy', onAncyPhone: onAncy),
          ),
          page: const V3TodoPage(hasBottomNav: false),
        );
        expect(find.byKey(V3ViewKeys.pill), findsOneWidget);
        expect(
          _inlineText(tester, V3TodoPage.countLineKey),
          '2 open · added by Ancy',
        );
        // General: the gas cylinder is Saba's; the done parcel is nobody's.
        expect(find.byKey(V3TodoPage.rowKey('todo_gas')), findsNothing);
        expect(find.byKey(V3TodoPage.rowKey('todo_parcel')), findsOneWidget);
      });
    }

    _testWidgets("Saba's view and Together on Saba's phone", (tester) async {
      final db = await moreDb();
      addTearDown(db.close);
      for (final (view, line) in [
        (V3View.viewer, '3 open · added by both of you'),
        (V3View.together, '4 open · added by both of you'),
      ]) {
        await pumpMorePage(
          tester,
          overrides: moreOverrides(db, onAncyPhone: false, view: view),
          page: const V3TodoPage(hasBottomNav: false),
        );
        expect(_inlineText(tester, V3TodoPage.countLineKey), line);
        expect(find.byKey(V3TodoPage.rowKey('todo_gas')), findsOneWidget);
      }
    });
  });

  // ----------------------------------------------------------------- Mood
  group('Mood', () {
    Future<ProviderContainer> pumpMood(
      WidgetTester tester, {
      required bool onAncyPhone,
      String? person,
      Size size = const Size(393, 1100),
      double textScale = 1,
      Widget page = const V3MoodPage(hasBottomNav: false),
    }) async {
      final db = await moreDb();
      addTearDown(db.close);
      return pumpMorePage(
        tester,
        overrides: moreOverrides(
          db,
          onAncyPhone: onAncyPhone,
          view: moreViewOf(person, onAncyPhone: onAncyPhone),
        ),
        page: page,
        size: size,
        textScale: textScale,
      );
    }

    String dotLabel(WidgetTester tester, String who, int i) =>
        tester.widget<V3MoodDotView>(find.byKey(V3MoodWeekView.dotKey(who, i)))
            .semanticLabel;

    _testWidgets("Ancy's view on Saba's phone: read only, no Add",
        (tester) async {
      await pumpMood(tester, onAncyPhone: false, person: 'Ancy');
      expect(find.byKey(V3MoodPage.partnerViewKey), findsOneWidget);
      expect(find.byType(V3MoodControl), findsNothing);
      expect(find.text('HOW WAS TODAY?'), findsNothing);
      expect(find.byKey(V3MoodPage.addKey), findsNothing);
      expect(find.text("Ancy's week"), findsOneWidget);
      expect(find.byKey(V3ViewKeys.pill), findsOneWidget);
      // Only her row; Fri 16 was "Just me", so it never shows.
      expect(find.byKey(V3MoodWeekView.dotKey('you', 0)), findsNothing);
      expect(dotLabel(tester, 'partner', 1), 'Ancy, Fri: not shared');
      expect(dotLabel(tester, 'partner', 0), 'Ancy, Thu: Okay');
    });

    _testWidgets("Saba's view on Ancy's phone: read only, his Just me days "
        'never cross', (tester) async {
      await pumpMood(tester, onAncyPhone: true, person: 'Saba');
      expect(find.byKey(V3MoodPage.partnerViewKey), findsOneWidget);
      expect(find.byType(V3MoodControl), findsNothing);
      expect(find.text("Saba's week"), findsOneWidget);
      // Saba kept Sat 17 and Tue 20 to himself.
      expect(dotLabel(tester, 'partner', 2), 'Saba, Sat: not shared');
      expect(dotLabel(tester, 'partner', 5), 'Saba, Tue: not shared');
      expect(dotLabel(tester, 'partner', 3), 'Saba, Sun: Good');
    });

    for (final MapEntry(key: phone, value: onAncy) in _phones.entries) {
      _testWidgets('your own view on $phone: the check-in, your row only',
          (tester) async {
        final me = onAncy ? 'Ancy' : 'Saba';
        await pumpMood(tester, onAncyPhone: onAncy, person: me);
        // V3.19f: your view adds today; the check-in is its sheet.
        expect(find.byKey(V3MoodPage.partnerViewKey), findsNothing);
        expect(find.text("$me's week"), findsOneWidget);
        expect(find.byKey(V3MoodWeekView.dotKey('you', 0)), findsOneWidget);
        expect(
          find.byKey(V3MoodWeekView.dotKey('partner', 0)),
          findsNothing,
        );
        expect(find.byKey(V3MoodPage.partnerLineKey), findsNothing);
      });
    }

    _testWidgets('Together is the shared week, as today', (tester) async {
      await pumpMood(tester, onAncyPhone: false);
      expect(find.byKey(V3MoodPage.partnerViewKey), findsNothing);
      expect(find.byKey(V3MoodWeekView.dotKey('you', 0)), findsOneWidget);
      expect(find.byKey(V3MoodWeekView.dotKey('partner', 0)), findsOneWidget);
      expect(find.text('Wed 21 Oct · this week', findRichText: true), findsOneWidget);
      expect(find.byKey(V3MoodPage.viewSubKey), findsNothing);
    });

    for (final MapEntry(key: phone, value: onAncy) in _phones.entries) {
      _testWidgets('insights count only that person on $phone',
          (tester) async {
        Future<int> checkIns(String? person) async {
          final c = await pumpMood(
            tester,
            onAncyPhone: onAncy,
            person: person,
            page: const V3MoodInsightsPage(hasBottomNav: false),
          );
          return c.read(v3MoodInsightsProvider).value!.checkIns;
        }

        // Each person sees all of their own days, and only the other
        // person's shared ones: Saba shared 5 of 7, Ancy 6 of 7.
        final saba = await checkIns('Saba');
        final ancy = await checkIns('Ancy');
        final together = await checkIns(null);
        expect(saba, onAncy ? 5 : 7);
        expect(ancy, onAncy ? 7 : 6);
        expect(saba + ancy, together);
      });
    }
  });

  // ------------------------------------------------------------- Accounts
  group('Accounts', () {
    _testWidgets('each view: their own accounts and cards, totals add up',
        (tester) async {
      final c = await _pumpAccounts(tester);
      final all = c.read(v3AccountsOverviewProvider);
      final saba = accountsInView(all, viewer: true);
      final ancy = accountsInView(all, viewer: false);

      expect(
        saba.allEntries.length + ancy.allEntries.length,
        all.allEntries.length,
      );
      expect(saba.allEntries.every((e) => !e.isPartnerOwned), isTrue);
      expect(ancy.allEntries.every((e) => e.isPartnerOwned), isTrue);
      expect(
        saba.totalCardsSoFarPaise + ancy.totalCardsSoFarPaise,
        all.totalCardsSoFarPaise,
      );
      int keep(V3AccountsOverview o) =>
          V3AccountPageHelpers.keepForAutoDebitsPaise(o.activeBankEntries);
      expect(keep(saba) + keep(ancy), keep(all));
      expect(keep(all), 13097000);
    });

    for (final (view, amount, note) in [
      (V3View.together, 130970.0, "Yours ₹1,14,459 · Ancy's ₹16,511"),
      (V3View.viewer, 114459.0, 'From Bank ··7781. Salary lands on 1 Nov.'),
      (V3View.partner, 16511.0, null),
    ]) {
      _testWidgets('the hero follows the view: ${view.name}', (tester) async {
        await _pumpAccounts(tester, view: view);
        expect(
          tester
              .widget<CoveAmount>(
                find.byKey(V3AccountsAndCardsPage.heroAmountKey),
              )
              .amount,
          amount,
        );
        final line = _inlineText(tester, V3AccountsAndCardsPage.heroSublineKey);
        if (note != null) {
          expect(line, note);
        } else {
          expect(line, startsWith('From Bank ··2290.'));
        }
        final otherBank = view == V3View.partner
            ? V3AccountFixture.bank7781Id
            : V3AccountFixture.bank2290Id;
        expect(
          find.byKey(V3AccountsAndCardsPage.bankRowKey(otherBank)),
          view == V3View.together ? findsOneWidget : findsNothing,
        );
      });
    }

    _testWidgets('the old header is gone: one shared pill, no sub-line',
        (tester) async {
      await _pumpAccounts(tester);
      expect(find.byType(V3ViewPill), findsOneWidget);
      expect(find.byKey(V3AccountsAndCardsPage.subtitleKey), findsNothing);
      expect(
        find.text('Only what Cove needs. Never your bank login.'),
        findsNothing,
      );
      expect(find.text('Accounts and cards'), findsNothing);
    });
  });

  // ------------------------------------------------------- The view holds
  _testWidgets('the view holds from To-do into Mood, and resets on a tab',
      (tester) async {
    final db = await moreDb();
    addTearDown(db.close);
    final c = await pumpMorePage(
      tester,
      overrides: moreOverrides(db, onAncyPhone: false),
      page: const V3TodoPage(hasBottomNav: false),
    );
    await tester.tap(find.byKey(V3ViewKeys.pill));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(V3ViewKeys.row(V3View.partner)));
    await tester.pumpAndSettle();
    expect(c.read(v3ViewProvider), V3View.partner);

    Navigator.of(tester.element(find.byType(V3TodoPage))).push(
      MaterialPageRoute<void>(
        builder: (_) => const V3MoodPage(hasBottomNav: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(V3MoodPage.partnerViewKey), findsOneWidget);

    c.read(v3ViewProvider.notifier).tabChanged();
    await tester.pumpAndSettle();
    expect(find.byKey(V3MoodPage.partnerViewKey), findsNothing);
    expect(find.byKey(V3MoodPage.pageKey), findsOneWidget);
  });

  // -------------------------------------------------------- Accessibility
  group('200 percent on 320 x 568', () {
    const small = Size(320, 568);
    Future<void> check(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      final pill = tester.getSize(find.byKey(V3ViewKeys.pill));
      expect(pill.height, greaterThanOrEqualTo(44));
      expect(
        tester.widget<Semantics>(
          find
              .descendant(
                of: find.byKey(V3ViewKeys.pill),
                matching: find.byType(Semantics),
              )
              .first,
        ).properties.label,
        startsWith('View, '),
      );
    }

    _testWidgets("To-do in Ancy's view", (tester) async {
      final db = await moreDb();
      addTearDown(db.close);
      await pumpMorePage(
        tester,
        overrides: moreOverrides(db, onAncyPhone: false, view: V3View.partner),
        page: const V3TodoPage(hasBottomNav: false),
        size: small,
        textScale: 2,
      );
      await check(tester);
    });

    _testWidgets("Mood in Ancy's view", (tester) async {
      final db = await moreDb();
      addTearDown(db.close);
      await pumpMorePage(
        tester,
        overrides: moreOverrides(db, onAncyPhone: false, view: V3View.partner),
        page: const V3MoodPage(hasBottomNav: false),
        size: small,
        textScale: 2,
      );
      await check(tester);
    });

    _testWidgets("Accounts in Ancy's view", (tester) async {
      await _pumpAccounts(
        tester,
        view: V3View.partner,
        size: small,
        textScale: 2,
      );
      await check(tester);
    });
  });
}
