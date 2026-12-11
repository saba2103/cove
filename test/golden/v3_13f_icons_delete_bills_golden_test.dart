// V3.13f (changes 40, 46, 65): the Mood and Documents icons, a bin on every
// Delete link, and the burnt Bills widget in its To pay state.
import 'dart:io';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/widgets/bills_widget.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

final _now = DateTime(2026, 10, 18, 10);

final _car = V3CommitmentFixtures.today().subscriptions.firstWhere(
  (s) => s.name == 'Car insurance',
);

final _states = <String, V3BillsWidgetData>{
  'to_pay': V3BillsWidgetData(
    state: V3BillsState.toPay,
    leftAmount: 3600,
    totalMonthAmount: 146000,
    monthName: 'October',
    nextCommitment: _car,
    dueDate: DateTime(2026, 10, 22),
  ),
  'paid': V3BillsWidgetData(
    state: V3BillsState.paid,
    totalMonthAmount: 146000,
    monthName: 'October',
    nextCommitment: _car,
    dueDate: DateTime(2026, 10, 22),
  ),
  'all_paid': V3BillsWidgetData(
    state: V3BillsState.allPaid,
    totalMonthAmount: 146000,
    monthName: 'October',
    dueDate: DateTime(2026, 11, 2),
  ),
  'upcoming': V3BillsWidgetData(
    state: V3BillsState.upcoming,
    totalMonthAmount: 146000,
    monthName: 'October',
    dueDate: DateTime(2026, 11, 1),
    upcomingBillCount: 6,
    firstUpcomingBillName: 'Rent',
  ),
  'nothing_due': V3BillsWidgetData(
    state: V3BillsState.nothingDue,
    monthName: 'October',
    dueDate: DateTime(2026, 11, 2),
  ),
  'day_one': const V3BillsWidgetData.empty(monthName: 'October'),
};

Widget _bills(String s) => V3BillsWidget(
  data: _states[s]!,
  onTap: () {},
  onMarkPaid: s == 'to_pay' ? () {} : null,
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 171,
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(393, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(393, 900),
            textScaler: TextScaler.linear(scale),
          ),
          child: Scaffold(
            backgroundColor: V3Colors.bg,
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: width, child: child),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

double _lum(Color c) {
  double f(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

double _ratio(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// [c] (with alpha) laid over [bg].
Color _over(Color c, Color bg) => Color.from(
  alpha: 1,
  red: c.r * c.a + bg.r * (1 - c.a),
  green: c.g * c.a + bg.g * (1 - c.a),
  blue: c.b * c.a + bg.b * (1 - c.a),
);

/// Every "Delete this …" link: (file, the key on its ink).
const _deleteLinks = <(String, String)>[
  ('lib/v3/loans/v3_loan_sheet.dart', 'V3LoanSheet.deleteButtonKey'),
  ('lib/v3/income/v3_income_sheets.dart', 'V3EditSalarySheet.deleteButtonKey'),
  (
    'lib/v3/income/v3_income_sheets.dart',
    'V3EditOneTimeIncomeSheet.deleteButtonKey',
  ),
  ('lib/v3/savings/v3_saving_sheets.dart', 'V3SavingSheet.deleteButtonKey'),
  ('lib/v3/savings/v3_saving_sheets.dart', 'V3GoalSheet.deleteButtonKey'),
  ('lib/v3/accounts/v3_account_sheets.dart', 'V3AccountSheet.deleteButtonKey'),
  ('lib/v3/more/v3_todo_sheets.dart', 'V3TodoItemSheet.deleteKey'),
  ('lib/v3/documents/v3_add_paper_sheet.dart', 'V3AddPaperSheet.deleteKey'),
  (
    'lib/v3/spends/v3_edit_spend_sheet.dart',
    'V3EditSpendSheet.deleteButtonKey',
  ),
];

void main() {
  group('V3.13f — Mood and Documents icons', () {
    for (final k in [V3PrimaryIconKey.mood, V3PrimaryIconKey.document]) {
      testWidgets('${k.name} draws at its sizes', (tester) async {
        await tester.runAsync(() => V3PrimaryIcons.precacheAll(subset: [k]));
        for (final size in const [V3Size.primaryIcon, 96.0]) {
          await _pump(
            tester,
            Center(
              child: V3PrimaryIcon(icon: k, size: size),
            ),
          );
          // V3.19d: drawn from the SVG, so it stays crisp at any size.
          expect(find.byType(SvgPicture), findsOneWidget);
          expect(tester.getSize(find.byType(SvgPicture)), Size(size, size));
        }
      });
    }

    test('V3.19d: the icons are the exported SVGs (icon1-document, icon1-mood)', () {
      final doc = File('assets/v3/icons_primary/document.svg').readAsStringSync();
      // Two papers in the clipboard's plane, the grey side under the front.
      expect('matrix(0.87 -0.49 0.66 0.75 4.6 17.2)'.allMatches(doc).length, 3);
      expect(doc, contains('fill="#D0D0CD"'));
      // The folded corner, three grey lines, one burnt seal with a keyhole.
      expect(doc, contains('M15.2 0V5.8H21'));
      expect(doc, contains('M3.4 7.2H11.4M3.4 11.2H16.8M3.4 15.2H14'));
      expect('#B3430F'.allMatches(doc).length, 1);
      expect(doc, contains('viewBox="0 0 48 48"'));
      final mood = File('assets/v3/icons_primary/mood.svg').readAsStringSync();
      expect('#B3430F'.allMatches(mood).length, 5);
      expect(mood, contains('viewBox="0 0 48 48"'));
    });

    test('the day-one art is the new drawing, the old is gone', () {
      final mood = File('assets/v3/illustrations/mood.svg').readAsStringSync();
      final docs = File(
        'assets/v3/illustrations/documents.svg',
      ).readAsStringSync();
      // The face: two eyes, burnt cheeks and three burnt sparks.
      expect('#B3430F'.allMatches(mood).length, 5);
      expect(mood, contains('viewBox="0 0 140 140"'));
      // The sealed papers: a burnt seal with a white keyhole.
      expect(
        docs,
        contains('<circle cx="15.2" cy="21.2" r="3.9" fill="#B3430F"'),
      );
      expect(docs, contains('viewBox="0 0 140 140"'));
      // The old report chart (mood) and isometric folder (documents) had
      // dark #111111 fill blocks; neither new drawing does.
      for (final s in [mood, docs]) {
        expect(s, isNot(contains('M73.4452 123.145')));
      }
    });

    test('Mood and Documents pages use the art, not the Report icon', () {
      for (final f in [
        'lib/v3/more/mood/v3_mood_page.dart',
        'lib/v3/documents/v3_documents_page.dart',
        'lib/v3/more/v3_more_page.dart',
      ]) {
        final s = File(f).readAsStringSync();
        expect(s, isNot(contains('V3PrimaryIconKey.report')), reason: f);
      }
      expect(
        File('lib/v3/more/mood/v3_mood_page.dart').readAsStringSync(),
        contains('V3Art.mood'),
      );
      expect(
        File('lib/v3/documents/v3_documents_page.dart').readAsStringSync(),
        contains('V3Art.documents'),
      );
    });
  });

  group('V3.13f — trash and receipt', () {
    for (final k in [V3IconKey.trash, V3IconKey.receipt]) {
      for (final size in const [16.0, 20.0, 24.0]) {
        testWidgets('${k.name} at $size takes colour', (tester) async {
          await _pump(
            tester,
            Center(
              child: V3Icons.of(
                k,
                size: size,
                color: V3Colors.burnt,
                excludeFromSemantics: true,
              ),
            ),
          );
          final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
          expect(
            svg.colorFilter,
            const ColorFilter.mode(V3Colors.burnt, BlendMode.srcIn),
          );
          expect(tester.getSize(find.byType(SvgPicture)), Size(size, size));
        });
      }
      testWidgets('${k.name} defaults to ink like its neighbours', (
        tester,
      ) async {
        await _pump(
          tester,
          Center(child: V3Icons.of(k, excludeFromSemantics: true)),
        );
        final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
        expect(
          svg.colorFilter,
          const ColorFilter.mode(V3Colors.ink, BlendMode.srcIn),
        );
        expect(k.assetPath, 'assets/v3/icons/${k.name}.svg');
        expect(File(k.assetPath!).existsSync(), isTrue);
      });
    }
  });

  group('V3.13f — Delete links', () {
    test('every Delete link goes through V3DeleteLink (guard)', () {
      for (final (file, key) in _deleteLinks) {
        final s = File(file).readAsStringSync();
        final at = s.indexOf('buttonKey: $key');
        expect(at, greaterThan(0), reason: '$key in $file');
        final before = s.substring(math.max(0, at - 80), at);
        expect(before, contains('V3DeleteLink('), reason: '$key in $file');
      }
    });

    test('no "Delete this …" link is drawn any other way', () {
      final hits = <String>[];
      for (final f
          in Directory('lib/v3')
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))) {
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (!RegExp(r"label:\s*'Delete this").hasMatch(lines[i])) continue;
          final ctx = lines.sublist(math.max(0, i - 3), i).join('\n');
          if (!ctx.contains('V3DeleteLink(')) hits.add('${f.path}:${i + 1}');
        }
      }
      expect(hits, isEmpty);
    });

    testWidgets('an 18 burnt bin, 6 from the words, centred', (tester) async {
      final semantics = tester.ensureSemantics();
      const key = ValueKey<String>('del');
      await _pump(
        tester,
        V3DeleteLink(
          buttonKey: key,
          label: 'Delete this loan',
          onPressed: () {},
        ),
        width: 353,
      );
      final bin = find.byType(V3Icon);
      final icon = tester.widget<V3Icon>(bin);
      expect(icon.icon, V3IconKey.trash);
      expect(icon.color, V3Colors.burnt);
      expect(tester.getSize(bin), const Size(18, 18));
      final text = find.text('Delete this loan');
      final t = tester.widget<Text>(text);
      expect(t.style!.color, V3Colors.burnt);
      expect(t.style!.fontSize, V3Text.rowTitle.fontSize);
      expect(t.style!.fontWeight, FontWeight.w600);
      final b = tester.getRect(bin), w = tester.getRect(text);
      expect(w.left - b.right, closeTo(6, 0.01));
      final link = tester.getRect(find.byKey(key));
      expect((b.left + w.right) / 2, closeTo(link.center.dx, 0.5));
      expect(link.width, 353);
      expect(link.height, greaterThanOrEqualTo(V3Size.minTapTarget));
      // The screen reader reads the words, not "bin".
      expect(find.bySemanticsLabel('Delete this loan'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('bin|trash', caseSensitive: false)),
        findsNothing,
      );
      semantics.dispose();
    });

    testWidgets('Delete link at 393 (golden)', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_13f_delete_link',
        () => V3DeleteLink(label: 'Delete this bill', onPressed: () {}),
        widths: const [Size(393, 88)],
      );
    });
  });

  group('V3.13f — Bills widget', () {
    testWidgets('To pay is burnt with white and 72% words', (tester) async {
      await _pump(tester, _bills('to_pay'));
      final m = tester
          .widgetList<Material>(
            find.descendant(
              of: find.byKey(V3BillsWidget.cardKey),
              matching: find.byType(Material),
            ),
          )
          .first;
      expect(m.color, V3Colors.burnt);

      final label = tester.widget<V3WidgetCapsLabel>(
        find.byType(V3WidgetCapsLabel),
      );
      expect(label.icon, V3IconKey.receipt);
      expect(label.color, V3Colors.paper);

      final spans = <String, Color?>{};
      for (final rt in tester.widgetList<RichText>(find.byType(RichText))) {
        rt.text.visitChildren((s) {
          if (s is TextSpan && s.text != null) spans[s.text!] = s.style?.color;
          return true;
        });
      }
      expect(spans['₹3.6K'], V3Colors.paper);
      expect(spans[' left '], V3Colors.paper);
      expect(spans['of '], V3BillsWidget.onBurntQuiet);
      expect(spans['₹1.46L'], V3BillsWidget.onBurntQuiet);
      expect(spans['22'], V3Colors.paper);
      expect(spans[' Oct'], V3BillsWidget.onBurntQuiet);
      final name = tester.widget<Text>(find.text('CAR INSURANCE'));
      expect(name.style!.color, V3BillsWidget.onBurntQuiet);
      expect(V3BillsWidget.onBurntQuiet.a, closeTo(0.72, 0.005));
    });

    testWidgets('the tick: a white ring at 85%, check at 50%', (tester) async {
      await _pump(tester, _bills('to_pay'));
      final ring = tester.widget<Container>(
        find.descendant(
          of: find.byKey(V3BillsWidget.markPaidButtonKey),
          matching: find.byType(Container),
        ),
      );
      final side =
          ((ring.decoration! as ShapeDecoration).shape as CircleBorder).side;
      expect(side.color, V3BillsWidget.onBurntRing);
      expect(side.color.a, closeTo(0.85, 0.005));
      final check = tester.widget<V3Icon>(
        find.descendant(
          of: find.byKey(V3BillsWidget.markPaidButtonKey),
          matching: find.byType(V3Icon),
        ),
      );
      expect(check.color, V3BillsWidget.onBurntCheck);
      expect(check.color!.a, closeTo(0.5, 0.005));
    });

    test('contrast on burnt', () {
      expect(_ratio(V3Colors.paper, V3Colors.burnt), closeTo(5.64, 0.01));
      // 72% white: 3.67:1, below 4.5:1 for small text (flagged; 85% passes
      // at 4.52:1). Kept at the design's value for Saba to decide.
      final quiet = _over(V3BillsWidget.onBurntQuiet, V3Colors.burnt);
      expect(_ratio(quiet, V3Colors.burnt), closeTo(3.67, 0.02));
      final pass = _over(
        V3Colors.paper.withValues(alpha: 0.85),
        V3Colors.burnt,
      );
      expect(_ratio(pass, V3Colors.burnt), greaterThanOrEqualTo(4.5));
      // The ring is a mark: 3:1.
      final ring = _over(V3BillsWidget.onBurntRing, V3Colors.burnt);
      expect(_ratio(ring, V3Colors.burnt), greaterThanOrEqualTo(3.0));
    });

    for (final s in [
      'paid',
      'all_paid',
      'upcoming',
      'nothing_due',
      'day_one',
    ]) {
      testWidgets('$s keeps its look', (tester) async {
        await _pump(tester, _bills(s));
        final card = tester.widget<V3WidgetCard>(find.byType(V3WidgetCard));
        expect(
          card.variant,
          s == 'all_paid' ? V3CardVariant.goodTint : V3CardVariant.mist,
        );
        final label = tester.widget<V3WidgetCapsLabel>(
          find.byType(V3WidgetCapsLabel),
        );
        expect(label.color, isNull);
        expect(label.icon, V3IconKey.receipt);
      });
    }

    for (final s in _states.keys) {
      testWidgets('$s at 171, 200% text: nothing overflows', (tester) async {
        await _pump(tester, SingleChildScrollView(child: _bills(s)), scale: 2);
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(V3BillsWidget)).width, 171);
      });
    }

    for (final s in _states.keys) {
      testWidgets('$s at 171 (golden)', (tester) async {
        await v3AtomGoldenMatrix(
          tester,
          'v3_13f_bills_$s',
          () => _bills(s),
          widths: const [Size(171, 168)],
          padding: EdgeInsets.zero,
          constrainMaxWidth: false,
          clock: Clock.fixed(_now),
        );
      });
    }
  });
}
