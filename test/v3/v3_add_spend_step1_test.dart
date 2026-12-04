import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:cove/v3/money/money_sources.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

class _FixedStep1SavingsSource implements MoneySavingsSource {
  final MoneySavingsSnapshot snapshot;
  const _FixedStep1SavingsSource(this.snapshot);

  @override
  MoneySavingsSnapshot savingsForMonth({
    required String month,
    required DateTime now,
  }) =>
      snapshot;
}

Widget _buildStep1Harness({
  required V3SpendFixture fixture,
  List<String> customCategories = const <String>[],
  String initialRawAmount = '',
  String? initialCategory = V3AddSpendStep1Sheet.defaultInitialCategory,
  bool debugForceCaretBlink = false,
  bool disableAnimations = false,
  VoidCallback? onBack,
  VoidCallback? onClose,
  ValueChanged<V3SpendStep1Draft>? onNext,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: fixture.providerOverrides(customCategories: customCategories),
    child: MediaQuery(
      data: MediaQueryData(
        size: const Size(393, 852),
        disableAnimations: disableAnimations,
      ),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: CoveTheme.lightTheme.copyWith(
          scaffoldBackgroundColor: V3Colors.bg,
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: disableAnimations,
          ),
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          backgroundColor: V3Colors.bg,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: V3AddSpendStep1Sheet(
              initialRawAmount: initialRawAmount,
              initialCategory: initialCategory,
              debugForceCaretBlink: debugForceCaretBlink,
              onBack: onBack,
              onClose: onClose,
              onNext: onNext,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Fixture matching Figma `486:14477` (`Tue 20 Oct`, right before `s35` `Toit ₹620`
/// was logged, so `Eating out` stands at `₹3,730` against its `₹4,000` budget).
V3SpendFixture _beforeToitFixture() {
  final base = V3SpendFixtures.today();
  final filtered = base.expenses.where((e) => e.id != 's35').toList();
  return V3SpendFixture(
    scenario: base.scenario,
    now: DateTime(2026, 10, 20, 21, 35),
    activeMonth: base.activeMonth,
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: base.budgetRows,
    expenses: filtered,
    subscriptions: base.subscriptions,
  );
}

Future<void> _tapDigits(WidgetTester tester, Iterable<int> digits) async {
  for (final d in digits) {
    await tester.tap(find.byKey(V3Keypad.digitKey(d)));
    await tester.pump();
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
  });

  group('V3AddSpendStep1Sheet — Amount, Caret, Paise & ₹1 Crore Cap (Item 1)', () {
    testWidgets(
      'formats Indian grouping, keeps up to 2 paise digits, ignores leading zero and second decimal, and shakes quietly above ₹1 crore with no extra copy',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        V3SpendStep1Draft? submitted;
        final fixture = V3SpendFixtures.dayOne();

        await withClock(Clock.fixed(fixture.now), () async {
          await tester.pumpWidget(
            _buildStep1Harness(
              fixture: fixture,
              onNext: (d) => submitted = d,
            ),
          );
          await tester.pumpAndSettle();

          // Starts empty at ₹0 with Next disabled.
          expect(find.text('₹0'), findsOneWidget);
          expect(
            tester
                .widget<V3Button>(find.byKey(V3AddSpendStep1Sheet.nextButtonKey))
                .onPressed,
            isNull,
          );

          // Leading zero is ignored.
          await tester.tap(find.byKey(V3Keypad.digitKey(0)));
          await tester.pump();
          expect(find.text('₹0'), findsOneWidget);
          expect(
            tester
                .widget<V3Button>(find.byKey(V3AddSpendStep1Sheet.nextButtonKey))
                .onPressed,
            isNull,
          );

          // Type 12420.50 -> ₹12,420.50, second decimal and 3rd paise digit ignored.
          await _tapDigits(tester, const <int>[1, 2, 4, 2, 0]);
          expect(find.text('₹12,420'), findsOneWidget);

          await tester.tap(find.byKey(V3Keypad.decimalKey));
          await tester.pump();
          expect(find.text('₹12,420.'), findsOneWidget);

          // Second decimal point is ignored.
          await tester.tap(find.byKey(V3Keypad.decimalKey));
          await tester.pump();
          expect(find.text('₹12,420.'), findsOneWidget);

          await _tapDigits(tester, const <int>[5, 0, 9]);
          expect(find.text('₹12,420.50'), findsOneWidget);

          // Next captures exact paise in V3SpendStep1Draft.
          await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
          await tester.pump();
          expect(submitted, isNotNull);
          expect(submitted!.amount, 12420.50);
          expect(submitted!.rawAmount, '12420.50');
          expect(submitted!.category, 'Groceries');

          // Long-press backspace clears all, then type ₹1,00,00,000 (₹1 crore).
          await tester.longPress(find.byKey(V3Keypad.backspaceKey));
          await tester.pump();
          expect(find.text('₹0'), findsOneWidget);

          await _tapDigits(tester, const <int>[1, 0, 0, 0, 0, 0, 0, 0]);
          expect(find.text('₹1,00,00,000'), findsOneWidget);

          // Typing one more digit (above ₹1 crore) is refused with a quiet horizontal shake
          // and zero error copy / snackbar / toast.
          await tester.tap(find.byKey(V3Keypad.digitKey(5)));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));

          expect(find.text('₹1,00,00,000'), findsOneWidget);
          final transformMid = tester.widget<Transform>(
            find.byKey(V3KeypadAmountReadout.shakeTransformKey),
          );
          expect(transformMid.transform.getTranslation().x.abs(), greaterThan(0.0));

          await tester.pumpAndSettle();
          final transformDone = tester.widget<Transform>(
            find.byKey(V3KeypadAmountReadout.shakeTransformKey),
          );
          expect(transformDone.transform.getTranslation().x, 0.0);
          expect(find.byType(SnackBar), findsNothing);
          expect(find.byType(V3Toast), findsNothing);
          expect(find.byKey(V3AddSpendStep1Sheet.liveNoteKey), findsNothing);
        });
      },
    );

    testWidgets(
      'caret blinks every 500ms, resets on typing, and stays steady when Reduce Motion is enabled',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fixture = V3SpendFixtures.today();
        await withClock(Clock.fixed(fixture.now), () async {
          await tester.pumpWidget(
            _buildStep1Harness(
              fixture: fixture,
              debugForceCaretBlink: true,
              disableAnimations: false,
            ),
          );
          await tester.pump();

          Opacity caretOpacity() => tester.widget<Opacity>(
                find.ancestor(
                  of: find.byKey(V3KeypadAmountReadout.caretKey),
                  matching: find.byType(Opacity),
                ).first,
              );

          expect(caretOpacity().opacity, 1.0);

          await tester.pump(const Duration(milliseconds: 500));
          expect(caretOpacity().opacity, 0.0);

          // Typing a digit immediately restores caret visibility to 1.0.
          await tester.tap(find.byKey(V3Keypad.digitKey(8)));
          await tester.pump();
          expect(caretOpacity().opacity, 1.0);

          await tester.pump(const Duration(milliseconds: 500));
          expect(caretOpacity().opacity, 0.0);

          await tester.pump(const Duration(milliseconds: 500));
          expect(caretOpacity().opacity, 1.0);

          // With Reduce Motion enabled, caret stays solid at 1.0 and shake stays 0.0.
          await tester.pumpWidget(
            _buildStep1Harness(
              fixture: fixture,
              initialRawAmount: '10000000',
              debugForceCaretBlink: true,
              disableAnimations: true,
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          expect(caretOpacity().opacity, 1.0);

          await tester.tap(find.byKey(V3Keypad.digitKey(9)));
          await tester.pump(const Duration(milliseconds: 50));
          final transformReduced = tester.widget<Transform>(
            find.byKey(V3KeypadAmountReadout.shakeTransformKey),
          );
          expect(transformReduced.transform.getTranslation().x, 0.0);

          // Unmount cleanly so periodic timer is disposed.
          await tester.pumpWidget(const SizedBox.shrink());
        });
      },
    );
  });

  group('V3AddSpendStep1Sheet — Category Chips, Unified Source & Requirement (Item 2)', () {
    testWidgets(
      'shows 8 v3 categories in frame order with colour dots, then v2 & custom categories by spend count with v2/mid colours, and requires a category to proceed',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final base = V3SpendFixtures.today();
        final extraSpends = <LocalExpense>[
          ...base.expenses,
          LocalExpense(
            id: 'extra_shop_1',
            homeId: V3SpendFixture.homeId,
            title: 'Sneakers',
            amount: 1200,
            currency: 'INR',
            paidBy: V3SpendFixture.viewerUserId,
            splitRatio: 0.5,
            expenseDate: DateTime(2026, 10, 12, 14, 0),
            category: 'Shopping',
            paymentMethod: 'card',
            isTransfer: false,
            createdAt: DateTime(2026, 10, 12, 14, 0),
          ),
          LocalExpense(
            id: 'extra_shop_2',
            homeId: V3SpendFixture.homeId,
            title: 'T-shirt',
            amount: 600,
            currency: 'INR',
            paidBy: V3SpendFixture.viewerUserId,
            splitRatio: 0.5,
            expenseDate: DateTime(2026, 10, 13, 14, 0),
            category: 'Shopping',
            paymentMethod: 'card',
            isTransfer: false,
            createdAt: DateTime(2026, 10, 13, 14, 0),
          ),
          LocalExpense(
            id: 'extra_gen_1',
            homeId: V3SpendFixture.homeId,
            title: 'Postage',
            amount: 150,
            currency: 'INR',
            paidBy: V3SpendFixture.viewerUserId,
            splitRatio: 0.5,
            expenseDate: DateTime(2026, 10, 14, 14, 0),
            category: 'General',
            paymentMethod: 'cash',
            isTransfer: false,
            createdAt: DateTime(2026, 10, 14, 14, 0),
          ),
        ];

        final fixture = V3SpendFixture(
          scenario: base.scenario,
          now: base.now,
          activeMonth: base.activeMonth,
          home: base.home,
          authUser: base.authUser,
          viewerProfile: base.viewerProfile,
          partnerProfile: base.partnerProfile,
          hasPartner: base.hasPartner,
          viewerAvatar: base.viewerAvatar,
          partnerAvatar: base.partnerAvatar,
          budgetRows: base.budgetRows,
          expenses: extraSpends,
          subscriptions: base.subscriptions,
        );

        final container = ProviderContainer(
          overrides: fixture.providerOverrides(
            customCategories: const <String>['Books'],
          ),
        );
        addTearDown(container.dispose);

        final unmapped = container.read(v3UnmappedSpendCategoriesProvider);
        expect(unmapped.take(2).toList(), <String>['Shopping', 'General']);
        expect(unmapped, contains('Books'));
        // V3.9g: a v2 default with no spend is not in the data, so not listed.
        expect(unmapped, isNot(contains('Entertainment')));

        final allOptions = container.read(v3CategoriesProvider);
        expect(
          allOptions.take(8).map((c) => c.label).toList(),
          <String>[
            'Groceries',
            'Home',
            'Eating out',
            'Pets',
            'Health',
            'Fuel',
            'Travel',
            'Gifts',
          ],
        );
        expect(
          allOptions.skip(8).take(2).map((c) => c.label).toList(),
          <String>['Shopping', 'General'],
        );

        await withClock(Clock.fixed(fixture.now), () async {
          await tester.pumpWidget(
            _buildStep1Harness(
              fixture: fixture,
              customCategories: const <String>['Books'],
              initialRawAmount: '842',
            ),
          );
          await tester.pumpAndSettle();

          // Default selection is Groceries (selected = true), Next enabled.
          final groceriesChip = tester.widget<V3Chip>(
            find.byKey(V3AddSpendStep1Sheet.categoryChipKey('Groceries')),
          );
          expect(groceriesChip.selected, isTrue);
          expect(
            tester
                .widget<V3Button>(find.byKey(V3AddSpendStep1Sheet.nextButtonKey))
                .onPressed,
            isNotNull,
          );

          // Deselecting Groceries leaves no category selected -> Next disables!
          await tester.tap(
            find.byKey(V3AddSpendStep1Sheet.categoryChipKey('Groceries')),
          );
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<V3Button>(find.byKey(V3AddSpendStep1Sheet.nextButtonKey))
                .onPressed,
            isNull,
          );

          // Scroll the chip row right to reach Shopping, General, and Books.
          await tester.drag(
            find.byKey(V3AddSpendStep1Sheet.categoryScrollKey),
            const Offset(-600, 0),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(V3AddSpendStep1Sheet.categoryChipKey('Shopping')),
            findsOneWidget,
          );
          expect(
            find.byKey(V3AddSpendStep1Sheet.categoryChipKey('General')),
            findsOneWidget,
          );

          // Verify Shopping uses v2 colour and General uses neutral V3Colors.mid.
          final shoppingOption =
              allOptions.firstWhere((o) => o.label == 'Shopping');
          final generalOption =
              allOptions.firstWhere((o) => o.label == 'General');
          expect(shoppingOption.color, CoveTokens.light.categoryHealth);
          expect(generalOption.color, V3Colors.mid);

          // Selecting Shopping re-enables Next!
          await tester.tap(
            find.byKey(V3AddSpendStep1Sheet.categoryChipKey('Shopping')),
          );
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<V3Button>(find.byKey(V3AddSpendStep1Sheet.nextButtonKey))
                .onPressed,
            isNotNull,
          );
        });
      },
    );
  });

  group('V3AddSpendStep1Sheet — Live Notes, Money Left Gate & Frame States (Items 3 & 6 + V3.3h Part 3)', () {
    testWidgets(
      'covers plain, big-spend pause, month over, category over, category-wins-over-month, no budget, live updates on typing, and Money left absent when no income exists',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        // 1. Today fixture: plain -> big-spend -> category-wins-over-month -> month-over -> backspace live updates.
        final today = V3SpendFixtures.today();
        await withClock(Clock.fixed(today.now), () async {
          await tester.pumpWidget(_buildStep1Harness(fixture: today));
          await tester.pumpAndSettle();

          // "Money left" is strictly absent (Phase 3 Income).
          expect(find.text('Money left'), findsNothing);
          expect(find.textContaining('Money left'), findsNothing);

          // Type ₹842 on Groceries -> plain state, no live note.
          await _tapDigits(tester, const <int>[8, 4, 2]);
          expect(find.text('₹842'), findsOneWidget);
          expect(find.byKey(V3AddSpendStep1Sheet.liveNoteKey), findsNothing);
          expect(find.textContaining('Money left'), findsNothing);

          // Clear and select Gifts (scroll chip row to Gifts), then type ₹6,500 -> Big spend pause!
          await tester.longPress(find.byKey(V3Keypad.backspaceKey));
          await tester.pump();
          await tester.drag(
            find.byKey(V3AddSpendStep1Sheet.categoryScrollKey),
            const Offset(-500, 0),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(V3AddSpendStep1Sheet.categoryChipKey('Gifts')),
          );
          await tester.pumpAndSettle();

          await _tapDigits(tester, const <int>[6, 5, 0, 0]);
          expect(find.text('₹6,500'), findsOneWidget);
          expect(
            find.text('That’s 4 days of budget. Worth it? Then go ahead.'),
            findsOneWidget,
          );
          expect(find.textContaining('Money left'), findsNothing);

          // Backspace one zero (₹650) -> live note disappears immediately!
          await tester.tap(find.byKey(V3Keypad.backspaceKey));
          await tester.pump();
          expect(find.text('₹650'), findsOneWidget);
          expect(find.byKey(V3AddSpendStep1Sheet.liveNoteKey), findsNothing);

          // Clear and type ₹12,420 on Gifts (unbudgeted category) -> Month over budget!
          await tester.longPress(find.byKey(V3Keypad.backspaceKey));
          await tester.pump();
          await _tapDigits(tester, const <int>[1, 2, 4, 2, 0]);
          expect(find.text('₹12,420'), findsOneWidget);
          expect(
            find.text('This takes October ₹840 over budget.'),
            findsOneWidget,
          );

          // Scroll back left and pick Groceries (₹8,630 spent of ₹12,000 budget):
          // Both category AND month cross -> Category note wins (one note at a time)!
          await tester.drag(
            find.byKey(V3AddSpendStep1Sheet.categoryScrollKey),
            const Offset(500, 0),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(V3AddSpendStep1Sheet.categoryChipKey('Groceries')),
          );
          await tester.pumpAndSettle();

          expect(
            find.text('This takes Groceries ₹9,050 over its ₹12,000 budget.'),
            findsOneWidget,
          );
          expect(
            find.text('This takes October ₹840 over budget.'),
            findsNothing,
          );
        });

        // 2. Frame 486:14477: ₹620 on Eating out (at ₹3,730 of ₹4,000) -> "This takes Eating out ₹350 over its ₹4,000 budget."
        final beforeToit = _beforeToitFixture();
        await withClock(Clock.fixed(beforeToit.now), () async {
          await tester.pumpWidget(
            _buildStep1Harness(
              fixture: beforeToit,
              initialRawAmount: '620',
              initialCategory: 'Eating out',
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('₹620'), findsOneWidget);
          expect(
            find.text('This takes Eating out ₹350 over its ₹4,000 budget.'),
            findsOneWidget,
          );
          expect(find.textContaining('Money left'), findsNothing);
        });

        // 3. No budget set (Day one): typing ₹25,000 shows NO note at all.
        final dayOne = V3SpendFixtures.dayOne();
        await withClock(Clock.fixed(dayOne.now), () async {
          await tester.pumpWidget(
            _buildStep1Harness(
              fixture: dayOne,
              initialRawAmount: '25000',
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('₹25,000'), findsOneWidget);
          expect(find.byKey(V3AddSpendStep1Sheet.liveNoteKey), findsNothing);
          expect(find.textContaining('Money left'), findsNothing);
        });

        // 4. All five spend-only scenarios (no income rows) hide Money left cleanly with >= 44x44 targets.
        for (final stateFixture in V3SpendFixtures.allFiveStates()) {
          await withClock(Clock.fixed(stateFixture.now), () async {
            await tester.pumpWidget(
              _buildStep1Harness(
                fixture: stateFixture,
                initialRawAmount: '500',
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('How much?'), findsOneWidget);
            expect(find.textContaining('Money left'), findsNothing);
            final nextSize = tester.getSize(
              find.byKey(V3AddSpendStep1Sheet.nextButtonKey),
            );
            expect(nextSize.height, greaterThanOrEqualTo(44.0));
          });
        }
      },
    );

    testWidgets(
      'V3.3h Part 3: Money left renders ₹2,07,363 → ₹2,06,521 when income exists, hides when no income exists, and survives 320dp + 200% text scale',
      (tester) async {
        await loadV3GoldenAssets(tester);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        // 1. Absent when no income exists (`noIncomeAtAll`).
        final noIncome = V3MoneyFixtures.noIncomeAtAll();
        await tester.binding.setSurfaceSize(const Size(393, 852));
        await withClock(Clock.fixed(noIncome.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              key: UniqueKey(),
              overrides: noIncome.providerOverrides(),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: CoveTheme.lightTheme.copyWith(
                  scaffoldBackgroundColor: V3Colors.bg,
                ),
                home: const Scaffold(
                  backgroundColor: V3Colors.bg,
                  body: Align(
                    alignment: Alignment.bottomCenter,
                    child: V3AddSpendStep1Sheet(initialRawAmount: '842'),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(V3AddSpendStep1Sheet.moneyLeftRowKey), findsNothing);
          expect(find.text('Money left'), findsNothing);
        });

        // 2. Present when income exists (`today` + ₹19,000 savings -> exact Figma 486:15469: ₹2,07,363 → ₹2,06,521).
        final withIncome = V3MoneyFixtures.today();
        const savings19k = _FixedStep1SavingsSource(
          MoneySavingsSnapshot(
            savedThisMonth: 19000,
            savedSoFar: 648500,
            hasData: true,
          ),
        );
        await withClock(Clock.fixed(withIncome.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              key: UniqueKey(),
              overrides: withIncome.providerOverrides(
                savingsSource: savings19k,
              ),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: CoveTheme.lightTheme.copyWith(
                  scaffoldBackgroundColor: V3Colors.bg,
                ),
                home: const Scaffold(
                  backgroundColor: V3Colors.bg,
                  body: Align(
                    alignment: Alignment.bottomCenter,
                    child: V3AddSpendStep1Sheet(),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Empty keypad shows "Money left" and "₹2,07,363".
          expect(find.byKey(V3AddSpendStep1Sheet.moneyLeftRowKey), findsOneWidget);
          expect(find.text('Money left'), findsOneWidget);
          expect(find.text('₹2,07,363'), findsOneWidget);

          // Typing 842 updates live to "₹2,07,363 → ₹2,06,521".
          await _tapDigits(tester, const <int>[8, 4, 2]);
          expect(find.text('₹2,07,363 → ₹2,06,521'), findsOneWidget);

          // Check keypad at 320dp wide (`1.0x` and `2.0x` text scale): zero overflow & operable!
          for (final scale in const <double>[1.0, 2.0]) {
            await tester.binding.setSurfaceSize(const Size(320, 852));
            await tester.pumpWidget(
              ProviderScope(
                key: UniqueKey(),
                overrides: withIncome.providerOverrides(
                  savingsSource: savings19k,
                ),
                child: MediaQuery(
                  data: MediaQueryData(
                    size: const Size(320, 852),
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: CoveTheme.lightTheme.copyWith(
                      scaffoldBackgroundColor: V3Colors.bg,
                    ),
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        size: const Size(320, 852),
                        textScaler: TextScaler.linear(scale),
                      ),
                      child: child!,
                    ),
                    home: const Scaffold(
                      backgroundColor: V3Colors.bg,
                      body: Align(
                        alignment: Alignment.bottomCenter,
                        child: V3AddSpendStep1Sheet(initialRawAmount: '842'),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.text('Money left'), findsOneWidget);
            expect(find.text('₹2,07,363 → ₹2,06,521'), findsOneWidget);
          }
        });
      },
    );
  });

  group('V3AddFlow — Debug Step 2 Stub, Back to Picker & Discard Guard (Items 4 & 5)', () {
    testWidgets(
      'Next pushes debug "step 2" stub (preserving draft on back), < goes to picker, and closing with typed amount asks "Discard this?"',
      (tester) async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fixture = V3SpendFixtures.today();
        await withClock(Clock.fixed(fixture.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: fixture.providerOverrides(),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: CoveTheme.lightTheme.copyWith(
                  scaffoldBackgroundColor: V3Colors.bg,
                ),
                home: Scaffold(
                  backgroundColor: V3Colors.bg,
                  body: Builder(
                    builder: (innerCtx) => Center(
                      child: V3Button.primary(
                        key: const ValueKey('open_add_flow'),
                        label: 'Open',
                        onPressed: () => V3AddFlow.show(innerCtx),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Open picker -> tap Spend.
          await tester.tap(find.byKey(const ValueKey('open_add_flow')));
          await tester.pumpAndSettle();
          expect(find.text('What are you adding?'), findsOneWidget);

          await tester.tap(find.byKey(V3AddType.spend.tileKey));
          await tester.pumpAndSettle();
          expect(find.text('New spend · 1/2'), findsOneWidget);
          expect(find.text('How much?'), findsOneWidget);

          // Back chevron returns to picker.
          await tester.tap(find.byKey(V3AddSheetFrame.backButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('What are you adding?'), findsOneWidget);

          // Open Spend again, type ₹842 on Eating out, tap Next -> Step 2!
          await tester.tap(find.byKey(V3AddType.spend.tileKey));
          await tester.pumpAndSettle();
          await _tapDigits(tester, const <int>[8, 4, 2]);
          await tester.tap(
            find.byKey(V3AddSpendStep1Sheet.categoryChipKey('Eating out')),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('New spend · 2/2'), findsOneWidget);
          expect(find.text('₹842 on Eating out'), findsOneWidget);

          // Back from Step 2 returns to Step 1 with ₹842 and Eating out preserved!
          await tester.tap(find.byKey(V3AddSheetFrame.backButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('New spend · 1/2'), findsOneWidget);
          expect(find.text('₹842'), findsOneWidget);
          expect(
            tester
                .widget<V3Chip>(
                  find.byKey(V3AddSpendStep1Sheet.categoryChipKey('Eating out')),
                )
                .selected,
            isTrue,
          );

          // Closing with ₹842 typed prompts "Discard this?".
          await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
          await tester.pumpAndSettle();
          expect(find.text('Discard this?'), findsOneWidget);

          await tester.tap(find.byKey(V3DiscardConfirmSheet.keepButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('₹842'), findsOneWidget);

          await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3DiscardConfirmSheet.discardButtonKey));
          await tester.pumpAndSettle();
          expect(find.byType(V3AddSpendStep1Sheet), findsNothing);
        });
      },
    );
  });
}
