import 'dart:convert';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';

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

// Export (`V3.8j`): one .zip of plain CSV files. Mood is never read here.
// Nothing in this file sends anything anywhere; the sheet hands the bytes to
// the system save sheet.

enum ExportRange { thisMonth, thisYear, everything }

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

  CoveExportBuilder({
    required this.db,
    required this.homeId,
    required this.viewerId,
    required this.now,
    this.names = const {},
    this.files,
    this.pack = packZipInBackground,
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
  }) async {
    final b = exportBounds(range, now);
    final allSteps = <String, Future<String> Function()>{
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
    final out = <String, String>{};
    var done = 0;
    for (final e in steps.entries) {
      _stopIf(isCancelled);
      out[e.key] = await e.value();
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
        '${withPaperFiles ? ' The paper files in this zip are not encrypted.' : ''}\n';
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
  Future<ExportFile?> make(
    ExportRange range,
    Set<ExportKind> kinds, {
    bool includePaperFiles = false,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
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

  // --- the tables ------------------------------------------------------------

  Future<String> _spends(({DateTime from, DateTime to})? b) async {
    final rows =
        await (db.select(db.localExpenses)
              ..where(
                (t) => t.homeId.equals(homeId) & t.isTransfer.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.expenseDate)]))
            .get();
    return csvOf(
      ['date', 'title', 'category', 'amount', 'paid_by', 'paid_with'],
      rows
          .where((e) => _inRange(e.expenseDate, b))
          .map(
            (e) => [
              exportDate(e.expenseDate),
              e.title,
              e.category,
              exportAmount(e.amount),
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

  Future<String> _bills() async {
    final rows = await _commitments();
    return csvOf(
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
          exportAmount(s.amount),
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

  Future<String> _billPayments(({DateTime from, DateTime to})? b) async {
    final subs = {for (final s in await _commitments()) s.id: s};
    final rows = await (db.select(
      db.localCommitmentPayments,
    )..orderBy([(t) => OrderingTerm.asc(t.dueOn)])).get();
    return csvOf(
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
              exportAmount(p.amount ?? subs[p.subscriptionId]!.amount),
            ],
          ),
    );
  }

  Future<String> _income(({DateTime from, DateTime to})? b) async {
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
            exportAmount(r.effectiveAmount),
          ]);
        }
        m = DateTime(m.year, m.month + 1);
      }
    }
    rows.sort((a, c) => (a[0] as String).compareTo(c[0] as String));
    return csvOf([
      'date',
      'name',
      'kind',
      'category',
      'from',
      'who',
      'amount',
    ], rows);
  }

  Future<String> _savings(({DateTime from, DateTime to})? b) async {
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
    return csvOf(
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
              exportAmount(e.amount),
              e.source,
              goals[e.goalRef],
              e.putInBy,
              e.maturesOn,
              e.note,
            ],
          ),
    );
  }

  Future<String> _todos(({DateTime from, DateTime to})? b) async {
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
    return csvOf(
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

  Future<String> _plans(({DateTime from, DateTime to})? b) async {
    final rows =
        await (db.select(db.localCalendarEvents)
              ..where((t) => t.homeId.equals(homeId))
              ..orderBy([(t) => OrderingTerm.asc(t.startTime)]))
            .get();
    return csvOf(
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
  Future<String> _papers() async {
    final folders = await _folderNames();
    final rows = await _visiblePapers();
    return csvOf(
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
    return t.isEmpty || t == '.' || t == '..' ? 'Paper' : t;
  }

  static String _ext(String mime) => switch (mime) {
    PaperFileLimits.pdf => 'pdf',
    PaperFileLimits.png => 'png',
    _ => 'jpg',
  };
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
