import 'dart:convert';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../../core/utils/cove_currency_formatter.dart';

import '../../../features/subscriptions/subscription_controller.dart'
    show isSavingsCommitment;
import '../../../features/subscriptions/commitment_models.dart'
    show LocalSubscriptionCommitmentX;
import '../../../sync/db/app_database.dart';
import '../../commitments/commitment_data.dart' show isRealCommitmentUserId;
import '../../documents/paper_file_store.dart';
import '../../documents/papers_repository.dart' show paperVisibleTo;
import '../../income/income_data.dart'
    show formatIncomeMonthKey, resolveIncomeStatusForCreditMonth;
import '../../spends/spend_maths.dart' show resolveV3SpendCategory;
import 'cove_export_pdf.dart';

export 'cove_export_pdf.dart';

// Export (`V3.8j`): one .zip of plain CSV files, or one PDF (`V3.21h`).
// Mood is never read here. Nothing in this file sends anything anywhere; the
// sheet hands the bytes to the system save sheet.

enum ExportRange { thisMonth, thisYear, everything }

/// CSV (the default, unchanged) or PDF (`V3.21h`).
enum ExportFormat { csv, pdf }

/// What goes in (Figma `692:47382`): each kind and the CSV files it writes.
enum ExportKind {
  spends([ExportFiles.spends]),
  bills([ExportFiles.bills, ExportFiles.billPayments]),
  savings([ExportFiles.savings]),
  plans([ExportFiles.plans]),
  papers([ExportFiles.papers]);

  final List<String> files;
  const ExportKind(this.files);
}

/// The file an export makes: one CSV, or a zip when more than one file.
class ExportFile {
  final String name;
  final Uint8List bytes;
  final String mime;
  const ExportFile(this.name, this.bytes, this.mime);
}

/// The person stopped the export.
class ExportCancelledException implements Exception {
  const ExportCancelledException();
}

/// `[from, to)` for [range] around [now]; null for everything.
({DateTime from, DateTime to})? exportBounds(ExportRange range, DateTime now) =>
    switch (range) {
      ExportRange.thisMonth => (
        from: DateTime(now.year, now.month),
        to: DateTime(now.year, now.month + 1),
      ),
      ExportRange.thisYear => (
        from: DateTime(now.year),
        to: DateTime(now.year + 1),
      ),
      ExportRange.everything => null,
    };

String _two(int n) => n.toString().padLeft(2, '0');

/// yyyy-mm-dd.
String exportDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

String _time(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

/// Rupees with no symbol and no grouping: `1250`, `1250.5` reads `1250.50`.
String exportAmount(num? v) {
  if (v == null) return '';
  if (v == v.roundToDouble()) return v.round().toString();
  // A CSV value, not display code (AGENTS.md rule 4 covers display only).
  return v.toStringAsFixed(2);
}

/// One CSV field (RFC 4180): quoted when it holds a comma, quote or line
/// break; quotes doubled.
String csvField(Object? v) {
  final s = v?.toString() ?? '';
  if (s.contains(RegExp(r'[",\r\n]'))) return '"${s.replaceAll('"', '""')}"';
  return s;
}

/// An amount cell: rupees with no symbol in a CSV ([exportAmount]), the
/// app's format in a PDF.
class ExportMoney {
  final num? value;
  const ExportMoney(this.value);

  @override
  String toString() => exportAmount(value);
}

/// One file's header and rows, before it is written as CSV or PDF.
class ExportTable {
  final List<String> header;

  /// Lazy, as the query's rows are read: the CSV is written in one pass
  /// with no copy (the V3.8l stall budget).
  final Iterable<List<Object?>> rows;
  const ExportTable(this.header, this.rows);

  String get csv => csvOf(header, rows);
}

/// A CSV file: the header row, then [rows]; CRLF line ends.
String csvOf(List<String> header, Iterable<List<Object?>> rows) {
  final b = StringBuffer()..write('${header.map(csvField).join(',')}\r\n');
  for (final r in rows) {
    b.write('${r.map(csvField).join(',')}\r\n');
  }
  return b.toString();
}

/// Data rows in a CSV made by [csvOf] (fields never span lines unquoted).
int csvRowCount(String csv) {
  var rows = 0;
  var inQuotes = false;
  for (var i = 0; i < csv.length; i++) {
    final c = csv[i];
    if (c == '"') inQuotes = !inQuotes;
    if (c == '\n' && !inQuotes) rows++;
  }
  return rows - 1;
}

/// The CSV files in an export, in order.
abstract final class ExportFiles {
  static const spends = 'spends.csv';
  static const bills = 'bills_and_emis.csv';
  static const billPayments = 'bill_payments.csv';
  static const income = 'income.csv';
  static const savings = 'savings.csv';
  static const todos = 'todos.csv';
  static const plans = 'plans.csv';
  static const papers = 'papers.csv';
  static const readme = 'README.txt';
  static const paperFilesFolder = 'paper_files';

  static const all = [
    spends,
    bills,
    billPayments,
    income,
    savings,
    todos,
    plans,
    papers,
  ];
}

/// Reads one home's records into CSV files and packs them into a zip.
class CoveExportBuilder {
  final AppDatabase db;
  final String homeId;
  final String viewerId;

  /// Member id to name; ids without a name are written as they are.
  final Map<String, String> names;
  final DateTime now;

  /// Paper files; null where there is no private folder (web).
  final PaperFileStore? files;

  /// Packs the zip; the default runs in a background isolate.
  final Future<Uint8List> Function(List<(String, Uint8List)> entries) pack;

  /// The PDF's fonts (`V3.21h`); the default reads the app's own.
  final Future<ExportPdfFonts> Function() pdfFonts;

  /// Writes the PDF; the default runs in a background isolate that a cancel
  /// ends at once.
  final Future<Uint8List> Function(
    ExportPdfJob job, {
    bool Function()? isCancelled,
  })
  renderPdf;

  CoveExportBuilder({
    required this.db,
    required this.homeId,
    required this.viewerId,
    required this.now,
    this.names = const {},
    this.files,
    this.pack = packZipInBackground,
    this.pdfFonts = loadExportPdfFonts,
    this.renderPdf = renderExportPdfInBackground,
  });

  String _who(String? id) => id == null ? '' : (names[id] ?? id);

  bool _inRange(DateTime d, ({DateTime from, DateTime to})? b) =>
      b == null || (!d.isBefore(b.from) && d.isBefore(b.to));

  bool _keyInRange(String? key, ({DateTime from, DateTime to})? b) {
    if (key == null) return false;
    final d = DateTime.tryParse(key);
    return d != null && _inRange(d, b);
  }

  /// Every CSV file for [range], by file name.
  Future<Map<String, String>> csvFiles(
    ExportRange range, {
    Set<ExportKind>? kinds,
    void Function(int done, int total)? onStep,
    bool Function()? isCancelled,
  }) => _read(range, kinds, onStep, isCancelled, (_, t) => t.csv);

  /// Every table for [range], by CSV file name.
  Future<Map<String, ExportTable>> tables(
    ExportRange range, {
    Set<ExportKind>? kinds,
    void Function(int done, int total)? onStep,
    bool Function()? isCancelled,
  }) => _read(range, kinds, onStep, isCancelled, (_, t) => t);

  /// Reads each table and turns it into [T] at once, one table per step, so
  /// the UI isolate is never held for more than one table (V3.8l budget).
  Future<Map<String, T>> _read<T>(
    ExportRange range,
    Set<ExportKind>? kinds,
    void Function(int done, int total)? onStep,
    bool Function()? isCancelled,
    T Function(String file, ExportTable table) to,
  ) async {
    final b = exportBounds(range, now);
    final allSteps = <String, Future<ExportTable> Function()>{
      ExportFiles.spends: () => _spends(b),
      ExportFiles.bills: _bills,
      ExportFiles.billPayments: () => _billPayments(b),
      ExportFiles.income: () => _income(b),
      ExportFiles.savings: () => _savings(b),
      ExportFiles.todos: () => _todos(b),
      ExportFiles.plans: () => _plans(b),
      ExportFiles.papers: _papers,
    };
    final wanted = kinds?.expand((k) => k.files).toSet();
    final steps = {
      for (final e in allSteps.entries)
        if (wanted == null || wanted.contains(e.key)) e.key: e.value,
    };
    final out = <String, T>{};
    var done = 0;
    for (final e in steps.entries) {
      _stopIf(isCancelled);
      out[e.key] = to(e.key, await e.value());
      onStep?.call(++done, steps.length);
    }
    return out;
  }

  /// Data rows across every file for [range]; 0 means nothing to export.
  Future<int> rowCount(ExportRange range, {Set<ExportKind>? kinds}) async {
    final files = await csvFiles(range, kinds: kinds);
    return files.values.fold<int>(0, (n, csv) => n + csvRowCount(csv));
  }

  /// The README line.
  String readme(ExportRange range, {required bool withPaperFiles}) {
    final what = switch (range) {
      ExportRange.thisMonth => 'this month',
      ExportRange.thisYear => 'this year',
      ExportRange.everything => 'everything',
    };
    return 'Made by Cove on ${exportDate(now)} ($what). Amounts are in rupees. '
        'Dates are yyyy-mm-dd. Mood is never in an export.'
        '${withPaperFiles ? ' The document files in this zip are not encrypted.' : ''}\n';
  }

  /// The zip: README, the CSV files and, when [includePaperFiles], the
  /// decrypted files of this phone's own papers.
  Future<Uint8List> build(
    ExportRange range, {
    bool includePaperFiles = false,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final total = ExportFiles.all.length + (includePaperFiles ? 1 : 0) + 1;
    final csv = await csvFiles(
      range,
      onStep: (d, _) => onProgress?.call(d, total),
      isCancelled: isCancelled,
    );
    final entries = <(String, Uint8List)>[
      (
        ExportFiles.readme,
        utf8.encode(readme(range, withPaperFiles: includePaperFiles)),
      ),
      for (final e in csv.entries) (e.key, utf8.encode(e.value)),
    ];
    var done = ExportFiles.all.length;
    if (includePaperFiles) {
      _stopIf(isCancelled);
      entries.addAll(await _paperFiles(isCancelled));
      onProgress?.call(++done, total);
    }
    _stopIf(isCancelled);
    final zip = await pack(entries);
    _stopIf(isCancelled);
    onProgress?.call(total, total);
    return zip;
  }

  /// The file for [kinds] over [range] (`V3.20f`): one kind with one CSV is
  /// that CSV ("cove-oct-2026.csv"); anything more, or papers with their
  /// files, is a zip with a README. Null when there is nothing in it.
  /// [format] PDF (`V3.21h`) makes one PDF with a table per kind, never
  /// the paper files.
  Future<ExportFile?> make(
    ExportRange range,
    Set<ExportKind> kinds, {
    ExportFormat format = ExportFormat.csv,
    bool includePaperFiles = false,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (format == ExportFormat.pdf) {
      return _makePdf(
        range,
        kinds,
        onProgress: onProgress,
        isCancelled: isCancelled,
      );
    }
    final withFiles = includePaperFiles && kinds.contains(ExportKind.papers);
    final total = kinds.expand((k) => k.files).length + (withFiles ? 1 : 0) + 1;
    final csv = await csvFiles(
      range,
      kinds: kinds,
      onStep: (d, _) => onProgress?.call(d, total),
      isCancelled: isCancelled,
    );
    final rows = csv.values.fold<int>(0, (n, c) => n + csvRowCount(c));
    if (rows == 0) return null;
    final base = exportBaseName(now);
    if (csv.length == 1 && !withFiles) {
      _stopIf(isCancelled);
      onProgress?.call(total, total);
      return ExportFile(
        '$base.csv',
        Uint8List.fromList(utf8.encode(csv.values.single)),
        'text/csv',
      );
    }
    final entries = <(String, Uint8List)>[
      (
        ExportFiles.readme,
        utf8.encode(readme(range, withPaperFiles: withFiles)),
      ),
      for (final e in csv.entries) (e.key, utf8.encode(e.value)),
    ];
    if (withFiles) {
      _stopIf(isCancelled);
      entries.addAll(await _paperFiles(isCancelled));
    }
    _stopIf(isCancelled);
    final zip = await pack(entries);
    _stopIf(isCancelled);
    onProgress?.call(total, total);
    return ExportFile('$base.zip', zip, 'application/zip');
  }

  Future<ExportFile?> _makePdf(
    ExportRange range,
    Set<ExportKind> kinds, {
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final total = kinds.expand((k) => k.files).length + 1;
    final t = await _read(
      range,
      kinds,
      (d, _) => onProgress?.call(d, total),
      isCancelled,
      (file, table) => switch (_pdfColumns[file]) {
        final cols? => exportPdfTable(ExportPdfCopy.heading(file), cols, table),
        null => null,
      },
    );
    final pdfTables = t.values.nonNulls.toList();
    final rows = pdfTables.fold<int>(0, (n, x) => n + x.rows.length);
    if (rows == 0) return null;
    _stopIf(isCancelled);
    final job = ExportPdfJob(
      title: ExportPdfCopy.title,
      lines: [exportPdfRangeLine(range, now), ExportPdfCopy.made(now)],
      tables: pdfTables,
      fonts: await pdfFonts(),
      pageLine: ExportPdfCopy.page,
      emptyLine: ExportPdfCopy.empty,
    );
    _stopIf(isCancelled);
    final bytes = await renderPdf(job, isCancelled: isCancelled);
    _stopIf(isCancelled);
    onProgress?.call(total, total);
    return ExportFile(
      '${exportBaseName(now)}.pdf',
      bytes,
      ExportPdfCopy.mime,
    );
  }

  // --- the tables ------------------------------------------------------------

  Future<ExportTable> _spends(({DateTime from, DateTime to})? b) async {
    final rows =
        await (db.select(db.localExpenses)
              ..where(
                (t) => t.homeId.equals(homeId) & t.isTransfer.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.expenseDate)]))
            .get();
    return ExportTable(
      ['date', 'title', 'category', 'amount', 'paid_by', 'paid_with'],
      rows
          .where((e) => _inRange(e.expenseDate, b))
          .map(
            (e) => [
              exportDate(e.expenseDate),
              e.title,
              e.category,
              ExportMoney(e.amount),
              _who(e.paidBy),
              e.paymentMethod,
            ],
          ),
    );
  }

  Future<List<LocalSubscription>> _commitments() async {
    final rows =
        await (db.select(db.localSubscriptions)
              ..where((t) => t.homeId.equals(homeId))
              ..orderBy([(t) => OrderingTerm.asc(t.name)]))
            .get();
    return rows.where((s) => !isSavingsCommitment(s)).toList();
  }

  Future<ExportTable> _bills() async {
    final rows = await _commitments();
    return ExportTable(
      [
        'name',
        'kind',
        'amount',
        'repeats',
        'next_due',
        'due_day',
        'lender',
        'who_pays',
        'emis_paid',
        'emis_total',
        'status',
      ],
      rows.map(
        (s) => [
          s.name,
          s.kind ?? (s.isEmi ? 'loan' : 'bill'),
          ExportMoney(s.amount),
          s.billingCycle,
          exportDate(s.nextBillingDate),
          s.dueDay,
          s.lender ?? s.financedThrough,
          // The payer's name when the row has a real id (`V3.15a`).
          isRealCommitmentUserId(s.paidBy)
              ? _who(s.paidBy)
              : (s.whoPays ?? _who(s.paidBy)),
          s.paidInstallments,
          s.totalInstallments,
          s.closedAt != null ? 'closed' : (s.isActive ? 'active' : 'paused'),
        ],
      ),
    );
  }

  Future<ExportTable> _billPayments(({DateTime from, DateTime to})? b) async {
    final subs = {for (final s in await _commitments()) s.id: s};
    final rows = await (db.select(
      db.localCommitmentPayments,
    )..orderBy([(t) => OrderingTerm.asc(t.dueOn)])).get();
    return ExportTable(
      ['due_on', 'name', 'state', 'paid_on', 'amount'],
      rows
          .where(
            (p) =>
                subs.containsKey(p.subscriptionId) && _keyInRange(p.dueOn, b),
          )
          .map(
            (p) => [
              p.dueOn,
              subs[p.subscriptionId]!.name,
              p.state,
              p.paidOn,
              ExportMoney(p.amount ?? subs[p.subscriptionId]!.amount),
            ],
          ),
    );
  }

  Future<ExportTable> _income(({DateTime from, DateTime to})? b) async {
    final incomes = await (db.select(
      db.localIncomes,
    )..where((t) => t.homeId.equals(homeId))).get();
    final ids = incomes.map((i) => i.id).toList();
    final amounts = await (db.select(
      db.localIncomeAmounts,
    )..where((t) => t.incomeId.isIn(ids))).get();
    final receipts = await (db.select(
      db.localIncomeReceipts,
    )..where((t) => t.incomeId.isIn(ids))).get();
    final rows = <List<Object?>>[];
    for (final inc in incomes) {
      final first =
          DateTime.tryParse(inc.startsOn ?? inc.receivedOn ?? '') ??
          inc.createdAt;
      var m = DateTime(first.year, first.month);
      final last = DateTime(now.year, now.month);
      while (!m.isAfter(last)) {
        // One row per credit, on the day it arrived (`V3.10c`): a salary
        // paid for the month after is listed once, like the bank shows it.
        final creditMonth = formatIncomeMonthKey(m);
        final r = resolveIncomeStatusForCreditMonth(
          income: inc,
          month: creditMonth,
          today: now,
          amounts: amounts,
          receipts: receipts,
        );
        final date = r.landedOn ?? r.scheduledDate;
        if (r.isLanded && _keyInRange(date, b)) {
          rows.add([
            date,
            inc.name,
            inc.kind,
            inc.category,
            inc.source,
            _who(inc.whoUserId),
            ExportMoney(r.effectiveAmount),
          ]);
        }
        m = DateTime(m.year, m.month + 1);
      }
    }
    rows.sort((a, c) => (a[0] as String).compareTo(c[0] as String));
    return ExportTable([
      'date',
      'name',
      'kind',
      'category',
      'from',
      'who',
      'amount',
    ], rows);
  }

  Future<ExportTable> _savings(({DateTime from, DateTime to})? b) async {
    final kinds = {
      for (final k in await (db.select(
        db.localSavingKinds,
      )..where((t) => t.homeId.equals(homeId))).get())
        k.key: k.name,
    };
    final goals = {
      for (final g in await (db.select(
        db.localSavingGoals,
      )..where((t) => t.homeId.equals(homeId))).get())
        g.id: g.name,
    };
    final rows =
        await (db.select(db.localSavingEntries)
              ..where((t) => t.homeId.equals(homeId))
              ..orderBy([(t) => OrderingTerm.asc(t.onDate)]))
            .get();
    return ExportTable(
      [
        'date',
        'kind',
        'held_with',
        'amount',
        'how',
        'goal',
        'put_in_by',
        'matures_on',
        'note',
      ],
      rows
          .where((e) => _keyInRange(e.onDate, b))
          .map(
            (e) => [
              e.onDate,
              kinds[e.kindKey] ?? e.kindKey,
              e.heldWith,
              ExportMoney(e.amount),
              e.source,
              goals[e.goalRef],
              e.putInBy,
              e.maturesOn,
              e.note,
            ],
          ),
    );
  }

  Future<ExportTable> _todos(({DateTime from, DateTime to})? b) async {
    final lists = {
      for (final l in await (db.select(
        db.localLists,
      )..where((t) => t.homeId.equals(homeId))).get())
        l.id: l.name,
    };
    final rows =
        await (db.select(db.localListItems)
              ..where((t) => t.homeId.equals(homeId))
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();
    return ExportTable(
      [
        'list',
        'title',
        'notes',
        'due',
        'done',
        'done_on',
        'done_by',
        'who',
        'minutes',
        'added_on',
      ],
      rows
          .where((i) => _inRange(i.createdAt, b))
          .map(
            (i) => [
              lists[i.listId] ?? '',
              i.title,
              i.notes,
              i.dueDate == null ? null : exportDate(i.dueDate!),
              i.isCompleted ? 'yes' : 'no',
              i.completedAt == null ? null : exportDate(i.completedAt!),
              _who(i.completedBy),
              _who(i.owner),
              i.estimateMinutes,
              exportDate(i.createdAt),
            ],
          ),
    );
  }

  Future<ExportTable> _plans(({DateTime from, DateTime to})? b) async {
    final rows =
        await (db.select(db.localCalendarEvents)
              ..where((t) => t.homeId.equals(homeId))
              ..orderBy([(t) => OrderingTerm.asc(t.startTime)]))
            .get();
    return ExportTable(
      [
        'date',
        'start',
        'end',
        'title',
        'all_day',
        'repeats',
        'where',
        'who',
        'notes',
      ],
      rows
          .where((e) => _inRange(e.startTime, b))
          .map(
            (e) => [
              exportDate(e.startTime),
              e.isAllDay ? '' : _time(e.startTime),
              e.isAllDay ? '' : _time(e.endTime),
              e.title,
              e.isAllDay ? 'yes' : 'no',
              e.recurrence,
              e.location,
              e.owner == null || e.owner == 'both' ? e.owner : _who(e.owner),
              e.description,
            ],
          ),
    );
  }

  Future<List<LocalPaper>> _visiblePapers() async {
    final rows =
        await (db.select(db.localPapers)
              ..where((t) => t.homeId.equals(homeId) & t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.name)]))
            .get();
    return rows.where((p) => paperVisibleTo(p, viewerId)).toList();
  }

  Future<Map<String, String>> _folderNames() async => {
    for (final f in await (db.select(
      db.localDocFolders,
    )..where((t) => t.homeId.equals(homeId))).get())
      f.id: f.name,
  };

  /// The list of papers: name, folder, dates, who sees it. Never files.
  Future<ExportTable> _papers() async {
    final folders = await _folderNames();
    final rows = await _visiblePapers();
    return ExportTable(
      ['name', 'folder', 'kind', 'ends_on', 'who_sees', 'added_on'],
      rows.map(
        (p) => [
          p.name,
          folders[p.folderId] ?? '',
          p.kind,
          p.endsOn,
          p.visibility == 'both' ? 'Both of you' : 'Just you',
          exportDate(p.createdAt),
        ],
      ),
    );
  }

  /// Decrypted files of the current version of each paper this phone added.
  Future<List<(String, Uint8List)>> _paperFiles(
    bool Function()? isCancelled,
  ) async {
    final store = files;
    if (store == null) return const [];
    final folders = await _folderNames();
    final out = <(String, Uint8List)>[];
    final used = <String>{};
    for (final p in await _visiblePapers()) {
      if (p.ownerMemberId != viewerId) continue;
      final versions = await (db.select(
        db.localPaperVersions,
      )..where((t) => t.paperId.equals(p.id) & t.isCurrent.equals(true))).get();
      if (versions.isEmpty) continue;
      final pages =
          await (db.select(db.localPaperFiles)
                ..where((t) => t.versionId.equals(versions.first.id))
                ..orderBy([(t) => OrderingTerm.asc(t.position)]))
              .get();
      var dir =
          '${ExportFiles.paperFilesFolder}/${_safe(folders[p.folderId] ?? 'Documents')}/${_safe(p.name)}';
      for (var n = 2; used.contains(dir); n++) {
        dir =
            '${ExportFiles.paperFilesFolder}/${_safe(folders[p.folderId] ?? 'Documents')}/${_safe(p.name)} $n';
      }
      used.add(dir);
      for (var i = 0; i < pages.length; i++) {
        _stopIf(isCancelled);
        final bytes = await store.read(pages[i], homeId: p.homeId);
        out.add(('$dir/${i + 1}.${_ext(pages[i].mime)}', bytes));
      }
    }
    return out;
  }

  static String _safe(String s) {
    final t = s.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ').trim();
    return t.isEmpty || t == '.' || t == '..' ? 'Document' : t;
  }

  static String _ext(String mime) => switch (mime) {
    PaperFileLimits.pdf => 'pdf',
    PaperFileLimits.png => 'png',
    _ => 'jpg',
  };
}

// --- PDF (`V3.21h`) ------------------------------------------------------------

/// The PDF's words. NO-FRAME (PROPOSED 9): the headings are the Export
/// sheet's kinds; the rest is the README's and the viewer's words.
abstract final class ExportPdfCopy {
  static const title = 'Export';
  static const mime = 'application/pdf';
  static const page = 'Page {n} of {total}';
  static const empty = 'Nothing in these dates';
  static const everything = 'Everything';
  static String made(DateTime now) =>
      'Made by Cove on ${exportPdfDate(now)}. Amounts are in rupees. '
      'Mood is never in an export.';
  static String heading(String file) => switch (file) {
    ExportFiles.spends => 'Spends',
    ExportFiles.bills => 'Bills',
    ExportFiles.billPayments => 'Bill payments',
    ExportFiles.savings => 'Savings',
    ExportFiles.plans => 'Plans',
    ExportFiles.papers => 'Documents',
    _ => file,
  };
}

const List<String> _pdfMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "4 Dec 2026".
String exportPdfDate(DateTime d) =>
    '${d.day} ${_pdfMonths[d.month - 1]} ${d.year}';

/// The range on the first page: "1 Dec 2026 to 4 Dec 2026", "Everything".
String exportPdfRangeLine(ExportRange r, DateTime now) {
  final b = exportBounds(r, now);
  if (b == null) return ExportPdfCopy.everything;
  return '${exportPdfDate(b.from)} to ${exportPdfDate(now)}';
}

/// How a PDF cell is written.
enum ExportPdfCell { words, tag, date, time, money, category }

/// One PDF column: the CSV column it reads, its heading and its width.
typedef ExportPdfColumn = (String csv, String label, ExportPdfCell cell, double flex);

/// The columns each table shows in the PDF (PROPOSED 9: fewer than the CSV,
/// so a row fits the page). Documents are names, dates and folders only.
const Map<String, List<ExportPdfColumn>> _pdfColumns = {
  ExportFiles.spends: [
    ('date', 'Date', ExportPdfCell.date, 2.2),
    ('title', 'Title', ExportPdfCell.words, 4),
    ('category', 'Category', ExportPdfCell.category, 2),
    ('paid_by', 'Paid by', ExportPdfCell.words, 1.8),
    ('amount', 'Amount', ExportPdfCell.money, 2.2),
  ],
  ExportFiles.bills: [
    ('name', 'Name', ExportPdfCell.words, 3.4),
    ('kind', 'Kind', ExportPdfCell.tag, 1.3),
    ('repeats', 'Repeats', ExportPdfCell.tag, 1.6),
    ('next_due', 'Next due', ExportPdfCell.date, 2.2),
    ('who_pays', 'Who pays', ExportPdfCell.words, 1.8),
    ('status', 'Status', ExportPdfCell.tag, 1.4),
    ('amount', 'Amount', ExportPdfCell.money, 2.2),
  ],
  ExportFiles.billPayments: [
    ('due_on', 'Due on', ExportPdfCell.date, 2.2),
    ('name', 'Name', ExportPdfCell.words, 4),
    ('state', 'State', ExportPdfCell.tag, 1.6),
    ('paid_on', 'Paid on', ExportPdfCell.date, 2.2),
    ('amount', 'Amount', ExportPdfCell.money, 2.2),
  ],
  ExportFiles.savings: [
    ('date', 'Date', ExportPdfCell.date, 2.2),
    ('kind', 'Kind', ExportPdfCell.words, 2),
    ('held_with', 'Held with', ExportPdfCell.words, 2.2),
    ('goal', 'Goal', ExportPdfCell.words, 2.2),
    ('put_in_by', 'Put in by', ExportPdfCell.words, 1.8),
    ('amount', 'Amount', ExportPdfCell.money, 2.2),
  ],
  ExportFiles.plans: [
    ('date', 'Date', ExportPdfCell.date, 2.2),
    ('start', 'Start', ExportPdfCell.time, 1.2),
    ('title', 'Title', ExportPdfCell.words, 4),
    ('where', 'Where', ExportPdfCell.words, 2.4),
    ('who', 'Who', ExportPdfCell.words, 1.6),
  ],
  ExportFiles.papers: [
    ('name', 'Name', ExportPdfCell.words, 4),
    ('folder', 'Folder', ExportPdfCell.words, 2.4),
    ('ends_on', 'Ends on', ExportPdfCell.date, 2.2),
    ('added_on', 'Added on', ExportPdfCell.date, 2.2),
  ],
};

/// [t] as a PDF table: dates as "4 Dec 2026", amounts in the app's format
/// (`formatCoveAmount`, ₹ and Indian grouping).
ExportPdfTable exportPdfTable(
  String heading,
  List<ExportPdfColumn> cols,
  ExportTable t,
) {
  final at = [for (final c in cols) t.header.indexOf(c.$1)];
  String write(Object? v, ExportPdfCell cell) {
    if (v == null) return '';
    switch (cell) {
      case ExportPdfCell.money:
        final n = v is ExportMoney ? v.value : null;
        return n == null ? '' : formatCoveAmount(n, symbol: '₹');
      case ExportPdfCell.date:
        final d = v is DateTime ? v : DateTime.tryParse(v.toString());
        return d == null ? v.toString() : exportPdfDate(d);
      case ExportPdfCell.category:
        return resolveV3SpendCategory(v.toString())?.label ?? v.toString();
      case ExportPdfCell.tag:
        final s = v.toString().replaceAll('_', ' ');
        return s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
      case ExportPdfCell.words:
      case ExportPdfCell.time:
        return v.toString();
    }
  }

  return ExportPdfTable(
    heading: heading,
    header: [for (final c in cols) c.$2],
    flex: [for (final c in cols) c.$4],
    mono: {
      for (var i = 0; i < cols.length; i++)
        if (const {
          ExportPdfCell.date,
          ExportPdfCell.time,
          ExportPdfCell.money,
        }.contains(cols[i].$3))
          i,
    },
    right: {
      for (var i = 0; i < cols.length; i++)
        if (cols[i].$3 == ExportPdfCell.money) i,
    },
    rows: [
      for (final r in t.rows)
        [
          for (var i = 0; i < cols.length; i++)
            at[i] < 0 || at[i] >= r.length ? '' : write(r[at[i]], cols[i].$3),
        ],
    ],
  );
}

/// The app's fonts for the PDF: Urbanist and Space Mono Cove.
Future<ExportPdfFonts> loadExportPdfFonts() async {
  Future<Uint8List> read(String name) async =>
      Uint8List.sublistView(await rootBundle.load('assets/fonts/$name.ttf'));
  return ExportPdfFonts(
    words: await read('Urbanist-Regular'),
    wordsBold: await read('Urbanist-Bold'),
    mono: await read('SpaceMonoCove-Regular'),
  );
}

void _stopIf(bool Function()? isCancelled) {
  if (isCancelled?.call() ?? false) throw const ExportCancelledException();
}

/// Packs [entries] into a zip in a background isolate.
Future<Uint8List> packZipInBackground(List<(String, Uint8List)> entries) =>
    Isolate.run(() => packZip(entries));

/// Packs [entries] into a zip.
Uint8List packZip(List<(String, Uint8List)> entries) {
  final archive = Archive();
  for (final (name, bytes) in entries) {
    archive.addFile(ArchiveFile.bytes(name, bytes));
  }
  return ZipEncoder().encodeBytes(archive);
}

/// `cove-oct-2026`: the month the file was made.
String exportBaseName(DateTime now) {
  const m = [
    'jan', 'feb', 'mar', 'apr', 'may', 'jun',
    'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
  ];
  return 'cove-${m[now.month - 1]}-${now.year}';
}

/// `cove-export-2026-12-04.zip`.
String exportFileName(DateTime now) => 'cove-export-${exportDate(now)}.zip';
