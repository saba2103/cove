import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../theme/v3_tokens.dart' show V3Colors;
import 'cove_export.dart' show ExportCancelledException;

// PDF export (`V3.21h`, PROPOSED 9, NO-FRAME: the PDF itself has no frame).
// One plain document: a title and the dates on the first page, a heading and
// a table per kind, page numbers, no graphics. Pure Dart (the `pdf` package),
// built in a background isolate; nothing here sends anything anywhere.

/// One kind's table: the cells are already words (amounts formatted).
class ExportPdfTable {
  final String heading;
  final List<String> header;
  final List<List<String>> rows;

  /// Columns written in the mono face (dates, amounts).
  final Set<int> mono;

  /// Columns set to the right (amounts).
  final Set<int> right;

  /// Relative widths, one per column.
  final List<double> flex;

  const ExportPdfTable({
    required this.heading,
    required this.header,
    required this.rows,
    required this.flex,
    this.mono = const {},
    this.right = const {},
  });
}

/// The fonts: Urbanist for words, Space Mono Cove for numbers (rule 4).
class ExportPdfFonts {
  final Uint8List words;
  final Uint8List wordsBold;
  final Uint8List mono;
  const ExportPdfFonts({
    required this.words,
    required this.wordsBold,
    required this.mono,
  });
}

/// Everything the isolate needs; plain values only.
class ExportPdfJob {
  final String title;
  final List<String> lines;
  final List<ExportPdfTable> tables;
  final ExportPdfFonts fonts;

  /// "Page {n} of {total}".
  final String pageLine;

  /// Under a heading whose table has no rows.
  final String emptyLine;

  const ExportPdfJob({
    required this.title,
    required this.lines,
    required this.tables,
    required this.fonts,
    required this.pageLine,
    required this.emptyLine,
  });
}

/// The PDF's own type scale, in points on an A4 page (a document, not a
/// screen, so not the app's dp steps).
abstract final class ExportPdfType {
  static const double title = 20;
  static const double heading = 14;
  static const double line = 10;
  static const double cell = 9;
  static const double monoCell = 8.5;
  static const double footer = 8;
}

/// A cell longer than this is cut, so a row always fits on one page.
const int kExportPdfCellMax = 400;

/// Stands in for a character none of the fonts can draw.
const String kExportPdfMissing = '?';

/// Writes [job] as a PDF.
Future<Uint8List> renderExportPdf(ExportPdfJob job) async {
  final words = pw.Font.ttf(ByteData.sublistView(job.fonts.words));
  final bold = pw.Font.ttf(ByteData.sublistView(job.fonts.wordsBold));
  final mono = pw.Font.ttf(ByteData.sublistView(job.fonts.mono));
  final drawable = <int>{
    ...TtfParser(
      ByteData.sublistView(job.fonts.words),
    ).charToGlyphIndexMap.keys,
    ...TtfParser(ByteData.sublistView(job.fonts.mono)).charToGlyphIndexMap.keys,
  };

  // Characters no font has (Devanagari, Tamil, emoji ...) become "?", so the
  // writer never meets them (it would leave a gap and print the character).
  String safe(String s) {
    final t = s.length > kExportPdfCellMax
        ? '${s.substring(0, kExportPdfCellMax)}...'
        : s;
    final b = StringBuffer();
    for (final r in t.runes) {
      if (r == 0x0A || r == 0x20 || drawable.contains(r)) {
        b.writeCharCode(r);
      } else if (r == 0x0D || r == 0x09) {
        b.write(' ');
      } else {
        b.write(kExportPdfMissing);
      }
    }
    return b.toString();
  }

  final ink = PdfColor.fromInt(V3Colors.ink.toARGB32());
  final graphite = PdfColor.fromInt(V3Colors.graphite.toARGB32());
  final line = PdfColor.fromInt(V3Colors.line.toARGB32());
  final body = pw.TextStyle(font: words, fontSize: ExportPdfType.cell, color: ink);
  final monoBody = pw.TextStyle(font: mono, fontSize: ExportPdfType.monoCell, color: ink);
  final head = pw.TextStyle(font: bold, fontSize: ExportPdfType.cell, color: graphite);

  pw.Widget cell(String text, pw.TextStyle style, bool right) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
    child: pw.Text(
      safe(text),
      style: style,
      textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
    ),
  );

  pw.Widget table(ExportPdfTable t) => pw.Table(
    columnWidths: {
      for (var i = 0; i < t.flex.length; i++) i: pw.FlexColumnWidth(t.flex[i]),
    },
    border: pw.TableBorder(
      horizontalInside: pw.BorderSide(color: line, width: 0.5),
      bottom: pw.BorderSide(color: line, width: 0.5),
    ),
    children: [
      pw.TableRow(
        repeat: true,
        decoration: pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: ink, width: 0.8)),
        ),
        children: [
          for (var i = 0; i < t.header.length; i++)
            cell(t.header[i], head, t.right.contains(i)),
        ],
      ),
      for (final r in t.rows)
        pw.TableRow(
          children: [
            for (var i = 0; i < t.header.length; i++)
              cell(
                i < r.length ? r[i] : '',
                t.mono.contains(i) ? monoBody : body,
                t.right.contains(i),
              ),
          ],
        ),
    ],
  );

  final doc = pw.Document(creator: 'Cove', producer: 'Cove');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 32),
      theme: pw.ThemeData.withFont(
        base: words,
        bold: bold,
        fontFallback: [mono],
      ),
      maxPages: 1 << 20,
      footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          job.pageLine
              .replaceAll('{n}', '${c.pageNumber}')
              .replaceAll('{total}', '${c.pagesCount}'),
          style: pw.TextStyle(font: words, fontSize: ExportPdfType.footer, color: graphite),
        ),
      ),
      build: (_) => [
        pw.Text(
          safe(job.title),
          style: pw.TextStyle(font: bold, fontSize: ExportPdfType.title, color: ink),
        ),
        pw.SizedBox(height: 4),
        for (final l in job.lines)
          pw.Text(
            safe(l),
            style: pw.TextStyle(font: words, fontSize: ExportPdfType.line, color: graphite),
          ),
        for (final t in job.tables) ...[
          pw.SizedBox(height: 16),
          pw.Text(
            safe(t.heading),
            style: pw.TextStyle(font: bold, fontSize: ExportPdfType.heading, color: ink),
          ),
          pw.SizedBox(height: 6),
          if (t.rows.isEmpty)
            pw.Text(
              safe(job.emptyLine),
              style: pw.TextStyle(font: words, fontSize: ExportPdfType.line, color: graphite),
            )
          else
            table(t),
        ],
      ],
    ),
  );
  return doc.save();
}

/// Writes [job] in a background isolate. [isCancelled] is asked every
/// 50 ms; a yes ends the isolate at once and throws
/// [ExportCancelledException].
Future<Uint8List> renderExportPdfInBackground(
  ExportPdfJob job, {
  bool Function()? isCancelled,
}) async {
  final port = ReceivePort();
  final done = Completer<Uint8List>();
  Isolate? iso;
  Timer? poll;
  void finish(Object result) {
    if (done.isCompleted) return;
    poll?.cancel();
    port.close();
    if (result is Uint8List) {
      done.complete(result);
    } else {
      done.completeError(result);
    }
  }

  port.listen((m) {
    if (m is TransferableTypedData) {
      finish(m.materialize().asUint8List());
    } else {
      // An error inside: only its type crosses, never the records.
      finish(StateError('pdf'));
    }
  });
  iso = await Isolate.spawn(
    _renderEntry,
    (job, port.sendPort),
    onError: port.sendPort,
    onExit: port.sendPort,
    errorsAreFatal: true,
  );
  poll = Timer.periodic(const Duration(milliseconds: 50), (_) {
    if (isCancelled?.call() ?? false) {
      iso?.kill(priority: Isolate.immediate);
      finish(const ExportCancelledException());
    }
  });
  return done.future;
}

Future<void> _renderEntry((ExportPdfJob, SendPort) msg) async {
  final (job, send) = msg;
  final bytes = await renderExportPdf(job);
  send.send(TransferableTypedData.fromList([bytes]));
}
