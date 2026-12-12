import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/profile/delete_data_dialog.dart'
    show wipeThisPhoneData;
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/paper_share.dart';
import 'package:cove/v3/home/home_headline.dart' show homeClockNowProvider;
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:cove/v3/more/export/v3_export_sheet.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart' show loadV3GoldenAssets;

const _home = 'home_1';
const _you = 'user_saba';
const _ancy = 'user_ancy';
final _now = DateTime(2026, 12, 4, 10);
const _moodLine = 'SECRET MOOD LINE';
const _goodThing = 'SECRET GOOD THING';

Uint8List _jpeg(int seed) {
  final r = Random(seed);
  return Uint8List.fromList([
    0xFF,
    0xD8,
    0xFF,
    0xE0,
    ...List.generate(64, (_) => r.nextInt(256)),
  ]);
}

class _Phone {
  final AppDatabase db;
  final Directory root;
  final PaperFileStore files;
  _Phone(this.db, this.root, this.files);

  CoveExportBuilder builder() => CoveExportBuilder(
    db: db,
    homeId: _home,
    viewerId: _you,
    now: _now,
    files: files,
    names: const {_you: 'Saba', _ancy: 'Ancy'},
    pack: (e) async => packZip(e),
  );
}

/// A phone with one of every exported kind, a mood entry with a photo, and
/// papers: Saba's private passport (with a file), Ancy's shared car
/// insurance (file on her phone) and Ancy's private paper (never visible).
Future<_Phone> _phone() async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  final root = await Directory.systemTemp.createTemp('cove_export_');
  addTearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });
  final keys = HomeKeyStore();
  await keys.saveKey(_home, Uint8List.fromList(List.generate(32, (i) => i)));
  final files = PaperFileStore(db: db, keyStore: keys, root: () async => root);
  final c = DateTime(2026, 1, 1);

  await db
      .into(db.localHomes)
      .insert(
        LocalHomesCompanion.insert(
          id: _home,
          name: 'Our home',
          createdAt: c,
          createdBy: _you,
        ),
      );
  await db.ensureDefaultDocFolders(_home);

  Future<void> spend(
    String id,
    String title,
    double amount,
    DateTime on, {
    bool transfer = false,
  }) => db
      .into(db.localExpenses)
      .insert(
        LocalExpensesCompanion.insert(
          id: id,
          homeId: _home,
          title: title,
          amount: amount,
          paidBy: _you,
          expenseDate: on,
          createdAt: on,
          category: const Value('eatingOut'),
          paymentMethod: const Value('upi'),
          isTransfer: Value(transfer),
        ),
      );
  await spend('e1', 'Dinner, "Toit"', 1250.5, DateTime(2026, 12, 2, 20));
  await spend('e2', 'Groceries', 800, DateTime(2026, 11, 20));
  await spend('e3', 'Old', 100, DateTime(2025, 6, 1));
  await spend('e4', 'To savings', 9000, DateTime(2026, 12, 1), transfer: true);

  Future<void> sub(
    String id,
    String name,
    double amount, {
    String? kind,
    String? category,
  }) => db
      .into(db.localSubscriptions)
      .insert(
        LocalSubscriptionsCompanion.insert(
          id: id,
          homeId: _home,
          name: name,
          amount: amount,
          nextBillingDate: DateTime(2027, 1, 1),
          createdAt: c,
          kind: Value(kind),
          category: Value(category),
        ),
      );
  await sub('s1', 'Internet', 999, kind: 'bill');
  await sub('s2', 'Car loan', 15000, kind: 'loan');
  await sub('s3', 'Nifty SIP', 5000, category: 'sip');
  await db
      .into(db.localCommitmentPayments)
      .insert(
        LocalCommitmentPaymentsCompanion.insert(
          id: 'p1',
          subscriptionId: 's1',
          dueOn: '2026-12-01',
          state: 'paid',
          paidOn: const Value('2026-12-01'),
          source: 'exact',
          markedAt: c,
        ),
      );

  Future<void> income(
    String id,
    String name,
    String kind,
    double amount, {
    String? receivedOn,
    String? startsOn,
    int? day,
  }) async {
    await db
        .into(db.localIncomes)
        .insert(
          LocalIncomesCompanion.insert(
            id: id,
            homeId: _home,
            name: name,
            kind: kind,
            category: 'salary',
            whoUserId: _ancy,
            receivedOn: Value(receivedOn),
            startsOn: Value(startsOn),
            dayOfMonth: Value(day),
            createdAt: c,
            createdBy: _ancy,
            updatedAt: c,
            updatedBy: _ancy,
          ),
        );
    await db
        .into(db.localIncomeAmounts)
        .insert(
          LocalIncomeAmountsCompanion.insert(
            incomeId: id,
            effectiveFrom: startsOn ?? receivedOn!,
            amount: amount,
          ),
        );
  }

  await income(
    'i1',
    'Salary',
    'monthly',
    120000,
    startsOn: '2026-11-01',
    day: 1,
  );
  await income('i2', 'Bonus', 'one_time', 50000, receivedOn: '2026-12-03');

  await db
      .into(db.localSavingEntries)
      .insert(
        LocalSavingEntriesCompanion.insert(
          id: 'se1',
          homeId: _home,
          kindKey: 'ppf',
          amount: 5000,
          onDate: '2026-12-01',
          source: 'one_time',
          createdAt: c,
          createdBy: _you,
        ),
      );

  await db
      .into(db.localLists)
      .insert(
        LocalListsCompanion.insert(
          id: 'l1',
          homeId: _home,
          name: 'General',
          createdAt: c,
          createdBy: _you,
        ),
      );
  await db
      .into(db.localListItems)
      .insert(
        LocalListItemsCompanion.insert(
          id: 't1',
          homeId: _home,
          listId: 'l1',
          title: 'Buy milk, eggs',
          createdAt: DateTime(2026, 12, 1),
          createdBy: _you,
          owner: const Value(_you),
          estimateMinutes: const Value(5),
        ),
      );

  await db
      .into(db.localCalendarEvents)
      .insert(
        LocalCalendarEventsCompanion.insert(
          id: 'c1',
          homeId: _home,
          title: 'Dentist',
          startTime: DateTime(2026, 12, 10, 9, 30),
          endTime: DateTime(2026, 12, 10, 10),
          createdAt: c,
          createdBy: _you,
        ),
      );

  // Mood: one entry with a line, a good thing and a photo on disk.
  await db
      .into(db.localMoodEntries)
      .insert(
        LocalMoodEntriesCompanion.insert(
          id: 'm1',
          homeId: _home,
          memberId: _you,
          date: '2026-12-02',
          level: 4,
          fine: 70,
          line: const Value(_moodLine),
          createdAt: c,
          updatedAt: c,
        ),
      );
  await db
      .into(db.localGoodThings)
      .insert(
        LocalGoodThingsCompanion.insert(
          id: 'g1',
          entryId: 'm1',
          position: 1,
          body: _goodThing,
        ),
      );
  final photo = File('${root.path}/mood/m1.enc');
  await photo.parent.create(recursive: true);
  await photo.writeAsBytes(_jpeg(9));
  await db
      .into(db.localMoodAttachments)
      .insert(
        LocalMoodAttachmentsCompanion.insert(
          id: 'a1',
          entryId: 'm1',
          kind: 'photo',
          localPath: 'mood/m1.enc',
        ),
      );

  Future<void> paper(
    String id,
    String name,
    String owner,
    String visibility,
    String folder,
  ) async {
    await db
        .into(db.localPapers)
        .insert(
          LocalPapersCompanion.insert(
            id: id,
            homeId: _home,
            folderId: 'doc_folder:$_home:$folder',
            name: name,
            ownerMemberId: owner,
            visibility: Value(visibility),
            endsOn: const Value('2027-03-31'),
            createdAt: c,
            updatedAt: c,
          ),
        );
    await db
        .into(db.localPaperVersions)
        .insert(
          LocalPaperVersionsCompanion.insert(
            id: 'v_$id',
            paperId: id,
            addedAt: c,
          ),
        );
  }

  await paper('pp1', 'Passport', _you, 'justOwner', 'ids');
  await files.add(
    homeId: _home,
    paperId: 'pp1',
    versionId: 'v_pp1',
    position: 1,
    bytes: _jpeg(1),
  );
  await paper('pp2', 'Car insurance', _ancy, 'both', 'insurance');
  await paper('pp3', 'Ancy private', _ancy, 'justOwner', 'medical');
  return _Phone(db, root, files);
}

List<List<String>> _parse(String csv) {
  final rows = <List<String>>[];
  var row = <String>[];
  final f = StringBuffer();
  var q = false;
  for (var i = 0; i < csv.length; i++) {
    final ch = csv[i];
    if (q) {
      if (ch == '"' && i + 1 < csv.length && csv[i + 1] == '"') {
        f.write('"');
        i++;
      } else if (ch == '"') {
        q = false;
      } else {
        f.write(ch);
      }
    } else if (ch == '"') {
      q = true;
    } else if (ch == ',') {
      row.add(f.toString());
      f.clear();
    } else if (ch == '\r') {
      // part of CRLF
    } else if (ch == '\n') {
      row.add(f.toString());
      f.clear();
      rows.add(row);
      row = <String>[];
    } else {
      f.write(ch);
    }
  }
  return rows;
}

Map<String, List<int>> _unzip(Uint8List zip) => {
  for (final f in ZipDecoder().decodeBytes(zip).files)
    if (f.isFile) f.name: f.content,
};

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('CSV rules', () {
    test('quoting of commas, quotes and line breaks', () {
      expect(csvField('plain'), 'plain');
      expect(csvField('a, b'), '"a, b"');
      expect(csvField('say "hi"'), '"say ""hi"""');
      expect(csvField('two\nlines'), '"two\nlines"');
      expect(csvField(null), '');
    });
    test('rupees with no symbol, dates yyyy-mm-dd', () {
      expect(exportAmount(1250.5), '1250.50');
      expect(exportAmount(120000), '120000');
      expect(exportAmount(-300), '-300');
      expect(exportAmount(null), '');
      expect(exportDate(DateTime(2026, 3, 7, 23, 59)), '2026-03-07');
    });
    test('the ranges', () {
      final m = exportBounds(ExportRange.thisMonth, _now)!;
      expect((m.from, m.to), (DateTime(2026, 12), DateTime(2027, 1)));
      final y = exportBounds(ExportRange.thisYear, _now)!;
      expect((y.from, y.to), (DateTime(2026), DateTime(2027)));
      expect(exportBounds(ExportRange.everything, _now), isNull);
    });
  });

  group('each table from fixtures', () {
    late _Phone phone;
    late Map<String, String> month;
    setUp(() async {
      phone = await _phone();
      month = await phone.builder().csvFiles(ExportRange.thisMonth);
    });

    test('every file has its header row', () {
      expect(month.keys, ExportFiles.all);
      const headers = {
        ExportFiles.spends: 'date,title,category,amount,paid_by,paid_with',
        ExportFiles.bills:
            'name,kind,amount,repeats,next_due,due_day,lender,who_pays,emis_paid,emis_total,status',
        ExportFiles.billPayments: 'due_on,name,state,paid_on,amount',
        ExportFiles.income: 'date,name,kind,category,from,who,amount',
        ExportFiles.savings:
            'date,kind,held_with,amount,how,goal,put_in_by,matures_on,note',
        ExportFiles.todos:
            'list,title,notes,due,done,done_on,done_by,who,minutes,added_on',
        ExportFiles.plans:
            'date,start,end,title,all_day,repeats,where,who,notes',
        ExportFiles.papers: 'name,folder,kind,ends_on,who_sees,added_on',
      };
      for (final e in headers.entries) {
        expect(month[e.key]!.split('\r\n').first, e.value, reason: e.key);
      }
    });

    test('spends: the range, rupee values, quoting, no transfers', () async {
      final rows = _parse(month[ExportFiles.spends]!);
      expect(rows.skip(1).toList(), [
        ['2026-12-02', 'Dinner, "Toit"', 'eatingOut', '1250.50', 'Saba', 'upi'],
      ]);
      expect(month[ExportFiles.spends], contains('"Dinner, ""Toit"""'));
      final year = _parse(
        (await phone.builder().csvFiles(
          ExportRange.thisYear,
        ))[ExportFiles.spends]!,
      );
      expect(year.length - 1, 2);
      final all = _parse(
        (await phone.builder().csvFiles(
          ExportRange.everything,
        ))[ExportFiles.spends]!,
      );
      expect(all.skip(1).map((r) => r[1]), [
        'Old',
        'Groceries',
        'Dinner, "Toit"',
      ]);
    });

    test('bills and EMIs: no savings plans; payments in range', () {
      final bills = _parse(month[ExportFiles.bills]!).skip(1).toList();
      expect(bills.map((r) => (r[0], r[1], r[2], r[4])), [
        ('Car loan', 'loan', '15000', '2027-01-01'),
        ('Internet', 'bill', '999', '2027-01-01'),
      ]);
      expect(_parse(month[ExportFiles.billPayments]!).skip(1).toList(), [
        ['2026-12-01', 'Internet', 'paid', '2026-12-01', '999'],
      ]);
    });

    test('income: landed this month, monthly and one-time', () async {
      expect(_parse(month[ExportFiles.income]!).skip(1).toList(), [
        ['2026-12-01', 'Salary', 'monthly', 'salary', '', 'Ancy', '120000'],
        ['2026-12-03', 'Bonus', 'one_time', 'salary', '', 'Ancy', '50000'],
      ]);
      final year = _parse(
        (await phone.builder().csvFiles(
          ExportRange.thisYear,
        ))[ExportFiles.income]!,
      );
      expect(year.skip(1).map((r) => r[0]), [
        '2026-11-01',
        '2026-12-01',
        '2026-12-03',
      ]);
    });

    test('savings, to-dos, plans', () {
      expect(_parse(month[ExportFiles.savings]!)[1].take(5), [
        '2026-12-01',
        'ppf',
        '',
        '5000',
        'one_time',
      ]);
      expect(_parse(month[ExportFiles.todos]!)[1], [
        'General',
        'Buy milk, eggs',
        '',
        '',
        'no',
        '',
        '',
        'Saba',
        '5',
        '2026-12-01',
      ]);
      expect(month[ExportFiles.todos], contains('"Buy milk, eggs"'));
      expect(_parse(month[ExportFiles.plans]!)[1].take(5), [
        '2026-12-10',
        '09:30',
        '10:00',
        'Dentist',
        'no',
      ]);
    });

    test('papers: a list the viewer can see, never the other private one', () {
      expect(_parse(month[ExportFiles.papers]!).skip(1).toList(), [
        [
          'Car insurance',
          'Insurance',
          'ends',
          '2027-03-31',
          'Both of you',
          '2026-01-01',
        ],
        ['Passport', 'IDs', 'ends', '2027-03-31', 'Just you', '2026-01-01'],
      ]);
    });

    test('row count is 0 for a home with nothing', () async {
      final empty = CoveExportBuilder(
        db: phone.db,
        homeId: 'home_empty',
        viewerId: _you,
        now: _now,
      );
      expect(await empty.rowCount(ExportRange.everything), 0);
      expect(
        await phone.builder().rowCount(ExportRange.thisMonth),
        greaterThan(0),
      );
    });
  });

  group('the zip', () {
    test('opens, has the README and every CSV, and no mood anywhere', () async {
      final phone = await _phone();
      final zip = await phone.builder().build(ExportRange.everything);
      final files = _unzip(zip);
      expect(files.keys.toSet(), {ExportFiles.readme, ...ExportFiles.all});
      final readme = utf8.decode(files[ExportFiles.readme]!);
      expect(
        readme,
        'Made by Cove on 2026-12-04 (everything). Amounts are in rupees. '
        'Dates are yyyy-mm-dd. Mood is never in an export.\n',
      );
      for (final e in files.entries) {
        expect(e.key.toLowerCase(), isNot(contains('mood')));
        final text = utf8.decode(e.value, allowMalformed: true);
        expect(text, isNot(contains(_moodLine)), reason: e.key);
        expect(text, isNot(contains(_goodThing)), reason: e.key);
      }
    });

    test('packs in a background isolate', () async {
      final zip = await packZipInBackground([
        ('a.csv', Uint8List.fromList(utf8.encode('x\r\n'))),
      ]);
      expect(_unzip(zip).keys, ['a.csv']);
    });

    test(
      'paper files only when asked: the decrypted file of this phone\'s paper',
      () async {
        final phone = await _phone();
        final without = _unzip(
          await phone.builder().build(ExportRange.everything),
        );
        expect(
          without.keys.where((k) => k.startsWith(ExportFiles.paperFilesFolder)),
          isEmpty,
        );

        final withFiles = _unzip(
          await phone.builder().build(
            ExportRange.everything,
            includePaperFiles: true,
          ),
        );
        final papers = withFiles.keys
            .where((k) => k.startsWith(ExportFiles.paperFilesFolder))
            .toList();
        expect(papers, ['paper_files/IDs/Passport/1.jpg']);
        expect(withFiles[papers.single], _jpeg(1));
        expect(
          utf8.decode(withFiles[ExportFiles.readme]!),
          contains('not encrypted'),
        );
        // Mood photo bytes never go in.
        for (final v in withFiles.values) {
          expect(v, isNot(equals(_jpeg(9))));
        }
      },
    );

    test('progress runs to the end and cancelling stops it', () async {
      final phone = await _phone();
      final steps = <(int, int)>[];
      await phone.builder().build(
        ExportRange.thisMonth,
        onProgress: (d, t) => steps.add((d, t)),
      );
      expect(steps.last, (9, 9));
      var calls = 0;
      await expectLater(
        phone.builder().build(
          ExportRange.thisMonth,
          isCancelled: () => ++calls > 3,
        ),
        throwsA(isA<ExportCancelledException>()),
      );
    });

    test('no analytics or log package is reachable from the export code', () {
      for (final f in Directory(
        'lib/v3/more/export',
      ).listSync().whereType<File>()) {
        final src = f.readAsStringSync();
        for (final banned in [
          'analytics',
          'debugPrint',
          'print(',
          'http',
          'supabase',
          'Sentry',
          'log(',
        ]) {
          expect(src.contains(banned), isFalse, reason: '${f.path}: $banned');
        }
      }
    });
  });

  group('Delete everything (item 3)', () {
    test(
      'leaves no table row, paper file or mood attachment on disk',
      () async {
        final phone = await _phone();
        final before = phone.root
            .listSync(recursive: true)
            .whereType<File>()
            .toList();
        expect(before.length, 2); // the passport and the mood photo
        await wipeThisPhoneData(phone.db, () async => phone.root);
        expect(
          await phone.root.exists()
              ? phone.root.listSync(recursive: true).whereType<File>()
              : const <File>[],
          isEmpty,
        );
        for (final t in phone.db.allTables) {
          final n = await phone.db
              .customSelect('SELECT COUNT(*) AS n FROM ${t.actualTableName}')
              .getSingle();
          expect(n.data['n'], 0, reason: t.actualTableName);
        }
      },
    );
  });

  group('the sheet: the four frame states and the lock (V3.20f)', () {
    Future<(_Fake, _Share)> pumpSheet(
      WidgetTester tester, {
      int rows = 12,
      bool lockPasses = true,
      bool web = false,
    }) async {
      await loadV3GoldenAssets(tester);
      final fake = _Fake(rows);
      final share = _Share();
      final lock = _Lock(lockPasses);
      await tester.binding.setSurfaceSize(const Size(393, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            v3ExportBuilderProvider.overrideWithValue(fake),
            v3PaperShareProvider.overrideWithValue(share),
            deviceLockProvider.overrideWithValue(lock),
            paperLockIsWebProvider.overrideWithValue(web),
            homeClockNowProvider.overrideWithValue(_now),
          ],
          child: MaterialApp(
            theme: CoveTheme.lightTheme,
            home: V3ToastHost(
              autoDismiss: false,
              child: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () => V3ExportSheet.show(context),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return (fake, share);
    }

    Future<void> tapKey(WidgetTester tester, Key key) async {
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }

    V3Button button(WidgetTester tester, Key key) =>
        tester.widget<V3Button>(find.byKey(key));

    testWidgets('what goes in: five kinds, dates, as CSV, Export', (
      tester,
    ) async {
      await pumpSheet(tester);
      // V3.14a: a centred pop-up, not a bottom sheet.
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.byType(V3Sheet), findsNothing);
      expect(find.text(ExportCopy.label), findsOneWidget);
      expect(find.text(ExportCopy.goesIn), findsOneWidget);
      for (final k in ExportKind.values) {
        expect(find.byKey(V3ExportSheet.kindKey(k)), findsOneWidget);
      }
      expect(
        find.textContaining('1 Dec 2026 to today', findRichText: true),
        findsOneWidget,
      );
      expect(find.text(ExportCopy.as), findsOneWidget);
      expect(find.byKey(V3ExportSheet.csvKey), findsOneWidget);
      expect(find.text('PDF'), findsNothing);
      expect(find.text(ExportCopy.papersLine), findsOneWidget);
      expect(button(tester, V3ExportSheet.makeKey).label, ExportCopy.export);
      expect(button(tester, V3ExportSheet.makeKey).onPressed, isNotNull);
    });

    testWidgets('the default kinds reach the builder; none turns Export off', (
      tester,
    ) async {
      final (fake, _) = await pumpSheet(tester);
      await tapKey(tester, V3ExportSheet.makeKey);
      expect(fake.lastKinds, {
        ExportKind.spends,
        ExportKind.bills,
        ExportKind.savings,
      });
    });

    testWidgets('no kind picked: Export is off', (tester) async {
      await pumpSheet(tester);
      for (final k in [
        ExportKind.spends,
        ExportKind.bills,
        ExportKind.savings,
      ]) {
        await tapKey(tester, V3ExportSheet.kindKey(k));
      }
      expect(button(tester, V3ExportSheet.makeKey).onPressed, isNull);
    });

    testWidgets('empty: Nothing in these dates, then Change dates', (
      tester,
    ) async {
      await pumpSheet(tester, rows: 0);
      await tapKey(tester, V3ExportSheet.makeKey);
      expect(find.text(ExportCopy.empty), findsOneWidget);
      expect(find.text(ExportCopy.emptyLine), findsOneWidget);
      await tapKey(tester, V3ExportSheet.datesKey);
      expect(find.text(ExportCopy.goesIn), findsOneWidget);
    });

    testWidgets('working, then cancelled', (tester) async {
      final (fake, share) = await pumpSheet(tester);
      fake.gate = Completer<void>();
      await tapKey(tester, V3ExportSheet.makeKey);
      expect(find.byKey(V3ExportSheet.progressKey), findsOneWidget);
      await tapKey(tester, V3ExportSheet.stopKey);
      fake.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text(ExportCopy.cancelled), findsOneWidget);
      expect(share.shared, isNull);
    });

    testWidgets('ready: the file and its size, then Share', (tester) async {
      final (_, share) = await pumpSheet(tester);
      await tapKey(tester, V3ExportSheet.makeKey);
      expect(find.text(ExportCopy.ready), findsOneWidget);
      expect(
        find.textContaining('cove-dec-2026.csv · 2 KB', findRichText: true),
        findsOneWidget,
      );
      await tapKey(tester, V3ExportSheet.shareKey);
      expect(share.shared!.name, 'cove-dec-2026.csv');
      expect(share.shared!.mime, 'text/csv');
      await tapKey(tester, V3ExportSheet.closeKey);
      expect(find.byKey(V3ExportSheet.sheetKey), findsNothing);
    });

    testWidgets('a tap on the dim closes it (V3.14a)', (tester) async {
      await pumpSheet(tester);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byKey(V3ExportSheet.sheetKey), findsNothing);
    });

    testWidgets('failed, then try again', (tester) async {
      final (fake, _) = await pumpSheet(tester);
      fake.fail = true;
      await tapKey(tester, V3ExportSheet.makeKey);
      expect(find.text(ExportCopy.failed), findsOneWidget);
      expect(find.text(ExportCopy.failedLine), findsOneWidget);
      expect(find.text(ExportCopy.tryAgain), findsOneWidget);
      fake.fail = false;
      await tapKey(tester, V3ExportSheet.makeKey);
      expect(find.byKey(V3ExportSheet.shareKey), findsOneWidget);
    });

    testWidgets('the date range reaches the builder', (tester) async {
      final (fake, _) = await pumpSheet(tester);
      await tapKey(tester, V3ExportSheet.datesKey);
      await tapKey(tester, V3ExportSheet.rangeKey(ExportRange.everything));
      await tapKey(tester, V3ExportSheet.makeKey);
      expect(fake.lastRange, ExportRange.everything);
    });

    testWidgets('papers need the phone\'s lock; the warning shows', (
      tester,
    ) async {
      final (fake, _) = await pumpSheet(tester);
      await tapKey(tester, V3ExportSheet.filesKey);
      expect(find.text(ExportCopy.filesWarning), findsOneWidget);
      await tapKey(tester, V3ExportSheet.makeKey);
      expect(fake.lastFiles, isTrue);
      expect(fake.lastKinds, contains(ExportKind.papers));
    });

    testWidgets('a failed lock keeps papers out', (tester) async {
      final (fake, _) = await pumpSheet(tester, lockPasses: false);
      await tapKey(tester, V3ExportSheet.filesKey);
      expect(find.text(ExportCopy.filesWarning), findsNothing);
      await tapKey(tester, V3ExportSheet.makeKey);
      expect(fake.lastFiles, isFalse);
      expect(fake.lastKinds, isNot(contains(ExportKind.papers)));
    });

    testWidgets('on the web papers go in as a list, never with files', (
      tester,
    ) async {
      final (fake, _) = await pumpSheet(tester, web: true);
      await tapKey(tester, V3ExportSheet.filesKey);
      expect(find.text(ExportCopy.filesWarning), findsNothing);
      await tapKey(tester, V3ExportSheet.makeKey);
      expect(fake.lastKinds, contains(ExportKind.papers));
      expect(fake.lastFiles, isFalse);
    });
  });

  group('make (V3.20f)', () {
    test('one kind with one CSV is that CSV; more is a zip', () async {
      final phone = await _phone();
      final b = phone.builder();
      final one = await b.make(ExportRange.everything, {ExportKind.spends});
      expect(one!.name, 'cove-dec-2026.csv');
      expect(one.mime, 'text/csv');
      final many = await b.make(ExportRange.everything, {
        ExportKind.spends,
        ExportKind.savings,
      });
      expect(many!.name, 'cove-dec-2026.zip');
      expect(many.mime, 'application/zip');
    });
  });
}

class _Lock implements DeviceLock {
  final bool passes;
  _Lock(this.passes);
  @override
  Future<bool> hasScreenLock() async => true;
  @override
  Future<bool> authenticate(String reason) async => passes;
}

class _Share implements PaperShare {
  PaperShareFile? shared;
  @override
  Future<void> share(List<PaperShareFile> files, {required String title}) async {
    shared = files.single;
  }
}

/// A builder that never reads a database.
class _Fake extends CoveExportBuilder {
  final int rows;
  bool fail = false;
  Completer<void>? gate;
  ExportRange? lastRange;
  Set<ExportKind>? lastKinds;
  bool? lastFiles;
  final Uint8List csv = Uint8List.fromList(List.generate(2048, (i) => 97));

  _Fake(this.rows)
    : super(db: _NoDb.instance, homeId: _home, viewerId: _you, now: _now);

  @override
  Future<int> rowCount(ExportRange range, {Set<ExportKind>? kinds}) async =>
      rows;

  @override
  Future<ExportFile?> make(
    ExportRange range,
    Set<ExportKind> kinds, {
    bool includePaperFiles = false,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    lastRange = range;
    lastKinds = kinds;
    lastFiles = includePaperFiles;
    onProgress?.call(3, 10);
    await gate?.future;
    if (isCancelled?.call() ?? false) throw const ExportCancelledException();
    if (fail) throw StateError('disk full');
    if (rows == 0) return null;
    return ExportFile('cove-dec-2026.csv', csv, 'text/csv');
  }
}

abstract final class _NoDb {
  static final AppDatabase instance = AppDatabase(NativeDatabase.memory());
}
