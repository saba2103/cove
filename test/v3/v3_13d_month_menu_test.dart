// V3.13d: the month list drops down from the pill (change log 45; Figma
// "Cove · Spends · Month dropdown (from the October pill)" 692:18226, menu
// 692:18379; prototype wave8.js `monthPill`, `moRows`, `ACT.moToggle`,
// `ACT.moPick`).
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:cove/v3/money/v3_money_page.dart';
import 'package:cove/v3/reports/v3_month_report_sheet.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_dropdown_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_spends_search_filter_month_picker_golden_test.dart'
    show buildFiveMonthMenuFixture;

Future<void> _pump(
  WidgetTester tester, {
  required Widget page,
  required List<Override> overrides,
  Size size = const Size(393, 852),
  double textScale = 1.0,
  bool reduceMotion = true,
  bool settle = true,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final scaler = TextScaler.linear(textScale);
  MediaQueryData data(MediaQueryData base) => base.copyWith(
        size: size,
        textScaler: scaler,
        disableAnimations: reduceMotion,
      );
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MediaQuery(
        data: data(const MediaQueryData()),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: data(MediaQuery.of(context)),
            child: child ?? const SizedBox.shrink(),
          ),
          home: page,
        ),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

final _spends = buildFiveMonthMenuFixture();

Future<void> _pumpSpends(
  WidgetTester tester, {
  Size size = const Size(393, 852),
  double textScale = 1.0,
  bool reduceMotion = true,
}) =>
    _pump(
      tester,
      page: const V3SpendsPage(),
      overrides: _spends.providerOverrides(),
      size: size,
      textScale: textScale,
      reduceMotion: reduceMotion,
    );

Finder get _menu => find.byKey(V3MonthMenu.menuKey);
Finder get _card => find.byType(V3DropdownCard);

Rect _pillRect(WidgetTester tester, Key pillKey) => tester.getRect(
      find
          .descendant(of: find.byKey(pillKey), matching: find.byType(Material))
          .first,
    );

Future<void> _open(WidgetTester tester, Key pillKey) async {
  await tester.tap(find.byKey(pillKey));
  await tester.pumpAndSettle();
  expect(_menu, findsOneWidget);
}

List<MonthPickerItem> _items(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(V3SpendsPage)))
        .read(v3MonthPickerItemsProvider);

MonthPickerItem _copy(
  MonthPickerItem base, {
  required String month,
  required String title,
  bool isCurrent = false,
  String statusLine = '',
  MonthPickerStatusTone tone = MonthPickerStatusTone.neutral,
}) =>
    MonthPickerItem(
      month: month,
      title: title,
      isCurrentMonth: isCurrent,
      spent: base.spent,
      budget: base.budget,
      totals: base.totals,
      statusLine: statusLine,
      statusTone: tone,
    );

Color? _spanColour(WidgetTester tester, String text) {
  final rich = tester.widget<RichText>(
    find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText() == text,
    ),
  );
  Color? found;
  rich.text.visitChildren((span) {
    if (span is TextSpan && (span.text ?? '').trim().isNotEmpty) {
      found ??= span.style?.color;
    }
    return found == null;
  });
  return found ?? rich.text.style?.color;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('V3.13d month menu: open and close', () {
    testWidgets('the pill opens it; the pill closes it again', (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        await _open(tester, V3SpendsPage.monthPillKey);
        await tester.tap(find.byKey(V3SpendsPage.monthPillKey));
        await tester.pumpAndSettle();
        expect(_menu, findsNothing);
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsNothing);
      });
    });

    testWidgets('an outside tap closes it and does nothing else',
        (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        await _open(tester, V3SpendsPage.monthPillKey);
        // Right on the search button: it must not open Search.
        await tester.tap(find.byKey(V3SpendsPage.searchButtonKey));
        await tester.pumpAndSettle();
        expect(_menu, findsNothing);
        expect(find.byType(V3SpendsSearchPage), findsNothing);
        expect(find.byType(V3SpendsPage), findsOneWidget);
      });
    });

    testWidgets('a drag on the page closes it; the page does not move',
        (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        final scrollable = tester.state<ScrollableState>(
          find
              .descendant(
                of: find.byKey(V3SpendsPage.pageKey),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await _open(tester, V3SpendsPage.monthPillKey);
        await tester.dragFrom(const Offset(30, 700), const Offset(0, -200));
        await tester.pumpAndSettle();
        expect(_menu, findsNothing);
        expect(scrollable.position.pixels, 0.0);
      });
    });

    testWidgets('the month you are in closes it, no report', (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        await _open(tester, V3SpendsPage.monthPillKey);
        await tester.tap(find.byKey(V3MonthMenu.rowKey('2026-10')));
        await tester.pumpAndSettle();
        expect(_menu, findsNothing);
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsNothing);
      });
    });

    testWidgets('Back closes it and the page stays', (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        await _open(tester, V3SpendsPage.monthPillKey);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_menu, findsNothing);
        expect(find.byType(V3SpendsPage), findsOneWidget);
      });
    });

    testWidgets('Spends: a past month opens its report', (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        await _open(tester, V3SpendsPage.monthPillKey);
        await tester.tap(find.byKey(V3MonthMenu.rowKey('2026-09')));
        await tester.pumpAndSettle();
        expect(_menu, findsNothing);
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
        expect(find.text('September report'), findsOneWidget);
      });
    });

    testWidgets('Money: the pill opens the same menu; a past month opens '
        'its report', (tester) async {
      final money = V3MoneyFixtures.today();
      await withClock(Clock.fixed(money.now), () async {
        await _pump(
          tester,
          page: const V3MoneyPage(),
          overrides: money.providerOverrides(),
        );
        await _open(tester, V3MoneyPage.monthPillKey);
        await tester.tap(find.byKey(V3MonthMenu.rowKey('2026-09')));
        await tester.pumpAndSettle();
        expect(_menu, findsNothing);
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
      });
    });
  });

  group('V3.13d month menu: look', () {
    testWidgets('272 wide, right edges aligned, 8 below the pill',
        (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        final pill = _pillRect(tester, V3SpendsPage.monthPillKey);
        expect(pill.height, V3Size.monthPillHeight);
        await _open(tester, V3SpendsPage.monthPillKey);
        final card = tester.getRect(_card);
        expect(card.width, 272);
        expect(card.right, closeTo(pill.right, 0.01));
        expect(card.top, closeTo(pill.bottom + 8, 0.01));
        // Never covers the pill.
        expect(card.overlaps(pill), isFalse);
        // Rows 56 high, padding 6.
        final row = tester.getRect(find.byKey(V3MonthMenu.rowKey('2026-09')));
        expect(row.height, 56);
        expect(row.left - card.left, 6);
      });
    });

    testWidgets('label, the current row on mist, the footer', (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        await _open(tester, V3SpendsPage.monthPillKey);
        expect(find.text('PICK A MONTH'), findsOneWidget);
        expect(find.text('Past months open their report.'), findsOneWidget);
        Color? fill(String month) => tester
            .widget<Material>(
              find
                  .descendant(
                    of: find.byKey(V3MonthMenu.rowKey(month)),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .color;
        expect(fill('2026-10'), V3Colors.mist);
        expect(fill('2026-09'), Colors.transparent);
        // Newest first: October, September, August, July, June.
        final tops = ['2026-10', '2026-09', '2026-08', '2026-07', '2026-06']
            .map((m) => tester.getTopLeft(find.byKey(V3MonthMenu.rowKey(m))).dy)
            .toList();
        expect(tops, [...tops]..sort());
      });
    });

    testWidgets('the three state lines and their colours', (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        final base = _items(tester).first;
        await _pump(
          tester,
          page: Scaffold(
            body: V3DropdownCard(
              child: V3MonthMenu(
                itemsOverride: [
                  _copy(base,
                      month: '2026-10',
                      title: 'October',
                      isCurrent: true,
                      statusLine: 'Now · runs out 27 Oct',
                      tone: MonthPickerStatusTone.burnt),
                  _copy(base,
                      month: '2026-09',
                      title: 'September',
                      statusLine: '₹3,820 under budget',
                      tone: MonthPickerStatusTone.good),
                  _copy(base,
                      month: '2026-08',
                      title: 'August',
                      statusLine: '₹1,200 over budget',
                      tone: MonthPickerStatusTone.burnt),
                  _copy(base, month: '2026-07', title: 'July'),
                ],
              ),
            ),
          ),
          overrides: _spends.providerOverrides(),
        );
        expect(_spanColour(tester, 'Now · runs out 27 Oct'), V3Colors.burnt);
        expect(_spanColour(tester, '₹3,820 under budget'), V3Colors.goodText);
        expect(_spanColour(tester, '₹1,200 over budget'), V3Colors.burnt);
        // Digits are Space Mono Cove.
        final rich = tester.widget<RichText>(find.byWidgetPredicate((w) =>
            w is RichText && w.text.toPlainText() == '₹3,820 under budget'));
        final families = <String?>[];
        rich.text.visitChildren((s) {
          if (s is TextSpan && (s.text ?? '').contains('3,820')) {
            families.add(s.style?.fontFamily);
          }
          return true;
        });
        expect(families, contains('SpaceMonoCove'));
        // A month with no budget shows only its total (PROPOSED).
        final july = find.byKey(V3MonthMenu.rowKey('2026-07'));
        expect(
          find.descendant(of: july, matching: find.byType(RichText)),
          findsNWidgets(2),
        );
      });
    });

    testWidgets('the chevron turns up while open', (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        double turns() => tester
            .widget<AnimatedRotation>(find.descendant(
              of: find.byKey(V3SpendsPage.monthPillKey),
              matching: find.byType(AnimatedRotation),
            ))
            .turns;
        expect(turns(), 0.0);
        await _open(tester, V3SpendsPage.monthPillKey);
        expect(turns(), 0.5);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(turns(), 0.0);
      });
    });

    testWidgets('more than six months scroll inside the menu',
        (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        final base = _items(tester).first;
        final nine = [
          for (var m = 10; m >= 2; m--)
            _copy(base,
                month: '2026-${m.toString().padLeft(2, '0')}',
                title: 'Month $m',
                isCurrent: m == 10),
        ];
        await _pump(
          tester,
          page: Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: SizedBox(
                width: 272,
                child: V3DropdownCard(child: V3MonthMenu(itemsOverride: nine)),
              ),
            ),
          ),
          overrides: _spends.providerOverrides(),
        );
        final list = tester.getRect(find.byKey(V3MonthMenu.listKey));
        expect(list.height, 6 * 56);
        final scroll = tester.state<ScrollableState>(find.descendant(
          of: find.byKey(V3MonthMenu.listKey),
          matching: find.byType(Scrollable),
        ));
        expect(scroll.position.maxScrollExtent, 3 * 56);
      });
    });
  });

  group('V3.13d month menu: one at a time, the old sheet', () {
    testWidgets('opening a second drop-down closes the first',
        (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        await _open(tester, V3SpendsPage.monthPillKey);
        expect(V3MenuHost.isOpen, isTrue);
        final ctx = tester.element(find.byType(V3SpendsPage));
        // Phase 15's view switch opens through the same host.
        final second = V3MenuHost.show<void>(
          context: ctx,
          anchor: const Rect.fromLTWH(200, 60, 100, 38),
          width: 220,
          builder: (_) => const SizedBox(key: Key('second'), height: 40),
        );
        await tester.pumpAndSettle();
        expect(_menu, findsNothing);
        expect(find.byKey(const Key('second')), findsOneWidget);
        expect(_card, findsOneWidget);
        V3MenuHost.close();
        await tester.pumpAndSettle();
        await second;
        expect(V3MenuHost.isOpen, isFalse);
        expect(_card, findsNothing);
      });
    });

    test('the old month sheet is gone', () {
      expect(
        File('lib/v3/spends/v3_spends_month_picker_sheet.dart').existsSync(),
        isFalse,
      );
      final hits = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) {
        final s = f.readAsStringSync();
        return s.contains('V3SpendsMonthPickerSheet') ||
            s.contains('Every month keeps its report');
      }).toList();
      expect(hits, isEmpty);
    });
  });

  group('V3.13d month menu: access', () {
    testWidgets('Reduce Motion: a fade, no slide', (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        Offset? midOffset() {
          final t = find.ancestor(
            of: _card,
            matching: find.byType(Transform),
          );
          for (final e in t.evaluate()) {
            final m = (e.widget as Transform).transform;
            final o = MatrixUtils.getAsTranslation(m);
            if (o != null && o != Offset.zero) return o;
          }
          return null;
        }

        await _pumpSpends(tester, reduceMotion: true);
        await tester.tap(find.byKey(V3SpendsPage.monthPillKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        expect(midOffset(), isNull);
        final fade = tester.widget<FadeTransition>(find
            .ancestor(of: _card, matching: find.byType(FadeTransition))
            .first);
        expect(fade.opacity.value, lessThan(1.0));
        await tester.pumpAndSettle();

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await _pumpSpends(tester, reduceMotion: false);
        await tester.tap(find.byKey(V3SpendsPage.monthPillKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        expect(midOffset(), isNotNull);
        await tester.pumpAndSettle();
      });
    });

    testWidgets('screen reader: the pill, the rows, focus in and back',
        (tester) async {
      final handle = tester.ensureSemantics();
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        final pill = find.byKey(V3SpendsPage.monthPillKey);
        expect(
          tester.getSemantics(pill),
          matchesSemantics(
            label: 'Month, October, menu',
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasExpandedState: true,
            isExpanded: false,
            hasTapAction: true,
          ),
        );
        await _open(tester, V3SpendsPage.monthPillKey);
        final october = _items(tester).first;
        expect(
          find.bySemanticsLabel(
            RegExp('^October, Now.*, ₹${RegExp.escape('38,420')}\$'),
          ),
          findsOneWidget,
        );
        expect(october.isCurrentMonth, isTrue);
        expect(find.bySemanticsLabel('Pick a month'), findsOneWidget);
        final sept = tester.getSemantics(find.byKey(V3MonthMenu.rowKey('2026-09')));
        expect(sept.label, startsWith('September, ₹3,820 under budget, ₹'));
        // Focus is inside the menu's route while it is open.
        final focused = FocusManager.instance.primaryFocus!.context!;
        expect(ModalRoute.of(focused), isA<V3DropdownRoute<String>>());
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        final back = FocusManager.instance.primaryFocus?.context;
        expect(back == null || ModalRoute.of(back) is! V3DropdownRoute,
            isTrue);
      });
      handle.dispose();
    });

    testWidgets('the spoken row: "October, Now, runs out 27 October, ₹…"',
        (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(tester);
        final base = _items(tester).first;
        final item = _copy(base,
            month: '2026-10',
            title: 'October',
            isCurrent: true,
            statusLine: 'Now · runs out 27 Oct',
            tone: MonthPickerStatusTone.burnt);
        expect(
          v3MonthMenuRowLabel(item),
          'October, Now, runs out 27 October, ₹38,420',
        );
      });
    });

    testWidgets('200% text on 320 x 568: rows grow, nothing clipped, inside '
        'the screen', (tester) async {
      await withClock(Clock.fixed(_spends.now), () async {
        await _pumpSpends(
          tester,
          size: const Size(320, 568),
          textScale: 2.0,
        );
        await _open(tester, V3SpendsPage.monthPillKey);
        expect(tester.takeException(), isNull);
        final card = tester.getRect(_card);
        expect(card.left, greaterThanOrEqualTo(0));
        expect(card.right, lessThanOrEqualTo(320));
        expect(card.bottom, lessThanOrEqualTo(568));
        expect(
          tester.getRect(find.byKey(V3MonthMenu.rowKey('2026-10'))).height,
          greaterThan(56),
        );
        final pill = _pillRect(tester, V3SpendsPage.monthPillKey);
        expect(card.overlaps(pill), isFalse);
      });
    });
  });
}
