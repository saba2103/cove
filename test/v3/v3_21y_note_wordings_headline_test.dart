// V3.21y (Saba, 28 Dec): the account Note wraps, two wordings, and the Free
// together headline agrees with the widget.
// 1. A 40-character Note shows whole in Edit account at 393, 320 and 200%
//    text (two lines; a third only at 200% when two cannot hold it), the
//    limit still stops at 40, and Save can still be reached. Add account
//    has no Note (the frames draw it only in Edit, V3.21r).
// 2. "Files on documents marked Just you"; the share and zip fallback name
//    is "Document"; neither old string is left in lib/ or a wording list.
// 3. The headline inside a window names its end (12- and 24-hour), before
//    a window and after the last one it reads as before.
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/paper_share.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

/// 40 characters; the V3.21u render clipped it to "…EMI lanc…".
const kNote40 = 'Rent, school fees and car EMI lands here';

const _sizes = [Size(393, 852), Size(320, 568)];

Widget _sheet(Widget child) => Align(
  alignment: Alignment.bottomCenter,
  child: Builder(
    builder: (context) => ConstrainedBox(
      constraints: CoveMaxWidth.constraintsFor(context),
      child: child,
    ),
  ),
);

LocalAccount _withNote(V3AccountFixture f, String note) =>
    f.accountById('acc_bank_6015')!.copyWith(accountNote: Value(note));

RenderEditable _editable(WidgetTester tester) {
  final editable = find.descendant(
    of: find.byKey(V3AccountSheet.noteInputKey),
    matching: find.byType(EditableText),
  );
  RenderEditable? found;
  void visit(RenderObject o) {
    if (found != null) return;
    if (o is RenderEditable) {
      found = o;
    } else {
      o.visitChildren(visit);
    }
  }

  visit(tester.renderObject(editable));
  return found!;
}

int _lines(RenderEditable e) => (e.size.height / e.preferredLineHeight).round();

/// The full text, laid out at the field's width: how many lines it needs.
int _neededLines(RenderEditable e) {
  final tp = TextPainter(
    text: e.text,
    textDirection: TextDirection.ltr,
    textScaler: e.textScaler,
  )..layout(maxWidth: e.size.width);
  final n = tp.computeLineMetrics().length;
  tp.dispose();
  return n;
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3Sheet.resetTestState();
    V3AutoPaymentOpenGate.resetTestState();
  });

  group('1. the Note wraps', () {
    Future<void> each(
      WidgetTester tester,
      Future<void> Function(Size size, double scale) check,
    ) async {
      final f = V3AccountFixtures.passbooksWithFields();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_21y_note_unused',
        _sheet(V3AccountSheet(existingAccount: _withNote(f, kNote40))),
        widths: _sizes,
        textScales: const [1.0, 2.0],
        overrides: f.providerOverrides(),
        clock: Clock.fixed(f.now),
        onCapture: (tester, _, size, scale) => check(size, scale),
      );
    }

    testWidgets('a 40-character Note shows whole in Edit at 393, 320 and '
        '200% text', (tester) async {
      await each(tester, (size, scale) async {
        final field = tester.widget<TextField>(
          find.byKey(V3AccountSheet.noteInputKey),
        );
        expect(field.controller!.text, kNote40);
        expect(field.maxLines, isNull, reason: 'it grows as the text needs');
        final e = _editable(tester);
        final needed = _neededLines(e);
        // Every line the text needs is drawn: nothing is clipped.
        expect(_lines(e), needed, reason: '$size ${scale}x');
        if (scale == 1.0) {
          expect(needed, 2, reason: '$size: two lines at 100%');
        } else {
          // More than two only when two cannot hold it.
          expect(needed, greaterThan(2), reason: '$size at 200%');
        }
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('Save is reached on screen with the long Note', (tester) async {
      await each(tester, (size, scale) async {
        final save = find.byKey(V3AccountSheet.saveButtonKey);
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        final r = tester.getRect(save);
        expect(r.top, greaterThanOrEqualTo(0), reason: '$size ${scale}x');
        expect(
          r.bottom,
          lessThanOrEqualTo(size.height),
          reason: '$size ${scale}x',
        );
      });
    });

    testWidgets('a short Note stays on one line', (tester) async {
      final f = V3AccountFixtures.passbooksWithFields();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_21y_note_unused',
        _sheet(V3AccountSheet(existingAccount: _withNote(f, 'For the home'))),
        widths: _sizes,
        textScales: const [1.0],
        overrides: f.providerOverrides(),
        clock: Clock.fixed(f.now),
        onCapture: (tester, _, size, scale) async {
          expect(_lines(_editable(tester)), 1, reason: '$size');
        },
      );
    });

    testWidgets('the limit still stops at 40', (tester) async {
      final f = V3AccountFixtures.passbooksWithFields();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_21y_note_unused',
        _sheet(V3AccountSheet(existingAccount: _withNote(f, ''))),
        widths: const [Size(393, 852)],
        textScales: const [1.0],
        overrides: f.providerOverrides(),
        clock: Clock.fixed(f.now),
        onCapture: (tester, _, size, scale) async {
          await tester.enterText(
            find.byKey(V3AccountSheet.noteInputKey),
            '${kNote40}xxxxxxxxxx',
          );
          await tester.pump();
          final field = tester.widget<TextField>(
            find.byKey(V3AccountSheet.noteInputKey),
          );
          expect(kAccountNoteMax, 40);
          expect(field.controller!.text, kNote40);
        },
      );
    });

    testWidgets('Add account has no Note (the frames draw it only in Edit)', (
      tester,
    ) async {
      final f = V3AccountFixtures.passbooks();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_21y_note_unused',
        _sheet(const V3AccountSheet(initialKind: AccountKind.bank)),
        widths: const [Size(393, 852)],
        textScales: const [1.0],
        overrides: f.providerOverrides(),
        clock: Clock.fixed(f.now),
        onCapture: (tester, _, size, scale) async {
          expect(find.byKey(V3AccountSheet.noteInputKey), findsNothing);
        },
      );
    });

    test('the account page shows the Note in full', () {
      expect(
        V3AccountPageHelpers.bankPageSubtitleWithFields(
          ownerWord: 'Yours',
          note: kNote40,
        ),
        'Yours · Savings · $kNote40',
      );
    });
  });

  group('2. two wordings', () {
    // Built from pieces so this file is not itself a hit.
    const oldFiles =
        'Document '
        'files on documents marked Just you';

    test('the Privacy line', () {
      expect(
        V3PrivacyCopy.neverPaperFiles,
        'Files on documents marked Just you',
      );
      expect(V3PrivacyCopy.neverLines, contains(V3PrivacyCopy.neverPaperFiles));
    });

    test('the share fallback name is "Document"', () {
      for (final blank in ['', '  ', '///']) {
        expect(
          paperShareFileName(
            blank,
            index: 0,
            count: 1,
            mime: 'application/pdf',
          ),
          'Document.pdf',
        );
      }
      expect(
        paperShareFileName(
          'Car insurance',
          index: 1,
          count: 2,
          mime: 'image/jpeg',
        ),
        'Car insurance 2.jpg',
      );
    });

    test('the zip fallback name is "Document"; data names stay', () {
      final src = File(
        'lib/v3/more/export/cove_export.dart',
      ).readAsStringSync();
      expect(src, contains("t == '..' ? 'Document' : t"));
      expect(src, contains("paperFilesFolder = 'paper_files'"));
      expect(src, contains("papers = 'papers.csv'"));
    });

    test('neither old string is left in lib/ or a wording list', () {
      final hits = <String>[];
      final places = [
        Directory('lib'),
        File('build/reports/V3.21t_wording.md'),
        ...Directory('test/v3').listSync().whereType<File>().where(
          // A pinned phase test (V3.21ac) keeps its phase's history.
          (f) =>
              f.path.contains('privacy_tone_test') &&
              !f.readAsStringSync().contains('const _end = '),
        ),
      ];
      final oldName = RegExp(r"""\?\s*'Paper'\s*:""");
      for (final p in places) {
        final files = p is Directory
            ? p
                  .listSync(recursive: true)
                  .whereType<File>()
                  .where((f) => f.path.endsWith('.dart'))
            : [p as File];
        for (final f in files) {
          if (!f.existsSync()) continue;
          final t = f.readAsStringSync();
          if (t.contains(oldFiles)) hits.add('${f.path}: old Privacy line');
          if (f.path.startsWith('lib') && oldName.hasMatch(t)) {
            hits.add('${f.path}: fallback "Paper"');
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });
  });

  group('3. the Free together headline', () {
    // Busy 6 to 7 AM, 7:40 to 1 PM, 2 to 5 PM, 5:30 to 9 PM. Free windows:
    // 7 to 7:40 AM, 1 to 2 PM, 9 to 11 PM (5 to 5:30 PM is 30 min).
    const busy = <HomeBusyInterval>[
      BusySpan(startMinutes: 360, endMinutes: 420),
      BusySpan(startMinutes: 460, endMinutes: 780),
      BusySpan(startMinutes: 840, endMinutes: 1020),
      BusySpan(startMinutes: 1050, endMinutes: 1260),
    ];
    const s = HomeSignals(busyIntervalsToday: busy);
    DateTime at(int h, int m) => DateTime(2026, 10, 21, h, m);
    HomeHeadline h12(DateTime t) => composeHomeHeadline(s, t);
    HomeHeadline h24(DateTime t) => composeHomeHeadline(s, t, use24Hour: true);

    test('inside a morning window: its end', () {
      expect(h12(at(7, 10)), (
        'A full day ahead.',
        'Free together until 7:40 AM.',
      ));
      expect(h24(at(7, 10)), (
        'A full day ahead.',
        'Free together until 07:40.',
      ));
      // With less than 30 minutes left it still names this window.
      expect(h12(at(7, 25)).line2, 'Free together until 7:40 AM.');
    });

    test('inside an evening window: its end', () {
      expect(h12(at(17, 10)), ('Free until 5:30 PM.', 'Movie night?'));
      expect(h24(at(17, 10)), ('Free until 17:30.', 'Movie night?'));
      expect(h12(at(21, 30)), ('Free until 11 PM.', 'Movie night?'));
      expect(h24(at(21, 30)), ('Free until 23:00.', 'Movie night?'));
    });

    test('a window ending on the hour reads like the widget', () {
      const evening = HomeSignals(
        busyIntervalsToday: [BusySpan(startMinutes: 1020, endMinutes: 1320)],
        freeDayEndMinutes: 1380,
      );
      // Busy at 5 PM: not inside a window, so the next one counts from now.
      expect(composeHomeHeadline(evening, at(17, 0)).line1, 'Free at 10:00.');
      const morning = HomeSignals(
        busyIntervalsToday: [BusySpan(startMinutes: 600, endMinutes: 1380)],
      );
      expect(
        composeHomeHeadline(morning, at(9, 0)).line2,
        'Free together until 10 AM.',
      );
      expect(
        composeHomeHeadline(morning, at(9, 0), use24Hour: true).line2,
        'Free together until 10:00.',
      );
    });

    test('before a window: as today (12- and 24-hour)', () {
      expect(h12(at(6, 30)), ('A full day ahead.', 'Free together from 7:00.'));
      expect(h24(at(6, 30)), h12(at(6, 30)));
      expect(h12(at(8, 0)), ('A full day ahead.', 'Free together from 1:00.'));
      expect(h12(at(18, 0)), ('Free at 9:00.', 'Movie night?'));
      expect(h24(at(18, 0)), h12(at(18, 0)));
    });

    test('after the last window: the next rule, as today', () {
      const s2 = HomeSignals(
        busyIntervalsToday: [BusySpan(startMinutes: 1050, endMinutes: 1380)],
        remainingDailyHabitNames: ['Read before bed'],
      );
      expect(composeHomeHeadline(s2, at(18, 0)), (
        'One habit left.',
        'Read before bed?',
      ));
      expect(composeHomeHeadline(s2, at(18, 0), use24Hour: true), (
        'One habit left.',
        'Read before bed?',
      ));
    });

    test('every other headline line is unchanged', () {
      expect(HomeHeadlineCopy.morningLine1, 'A full day ahead.');
      expect(HomeHeadlineCopy.morningLine2('7:10'), 'Free together from 7:10.');
      expect(HomeHeadlineCopy.eveningLine1('6:10'), 'Free at 6:10.');
      expect(HomeHeadlineCopy.eveningLine2, 'Movie night?');
      expect(HomeHeadlineCopy.afternoonOnTrackLine1, 'Spends are on track.');
      expect(HomeHeadlineCopy.afternoonAheadLine2, 'One less takeaway?');
      expect(HomeHeadlineCopy.paydayLine1, 'Payday! A fresh month.');
      expect(HomeHeadlineCopy.allHabitsDoneLine2, 'Sleep well, you two.');
      expect(composeHomeHeadline(s, at(13, 30)), (
        'Spends are on track.',
        'Nice. Keep it going.',
      ));
      expect(composeHomeHeadline(s, at(23, 0)), (
        'All done for today.',
        'Sleep well, you two.',
      ));
    });

    test('the new lines use no banned word', () {
      for (final line in [
        HomeHeadlineCopy.morningInsideLine2('7:40 AM'),
        HomeHeadlineCopy.eveningInsideLine1('5 PM'),
      ]) {
        for (final w in [
          'overdue',
          'kept',
          'going out',
          'came in',
          'went out',
          'fixed costs',
          'nest',
        ]) {
          expect(line.toLowerCase(), isNot(contains(w)), reason: line);
        }
        expect(line, isNot(contains('—')));
        expect(line, isNot(contains('–')));
      }
    });
  });

  testWidgets('a 24-hour phone shows the 24-hour headline on Home', (
    tester,
  ) async {
    final c = ProviderContainer(
      overrides: [
        homeSignalsProvider.overrideWithValue(
          const HomeSignals(
            busyIntervalsToday: [
              BusySpan(startMinutes: 1050, endMinutes: 1260),
            ],
          ),
        ),
        homeClockNowProvider.overrideWithValue(DateTime(2026, 10, 21, 17, 10)),
      ],
    );
    addTearDown(c.dispose);
    expect(c.read(homeHeadlineProvider).line1, 'Free until 5:30 PM.');
    expect(c.read(homeHeadline24HourProvider).line1, 'Free until 17:30.');
  });
}
