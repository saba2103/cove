// V3.21ac item 4: what Export makes from the realistic phone, in CSV, zip
// and PDF, as plain JSON, so the alpha.13 build and this build can be
// compared. Written once in a temporary worktree of the alpha.13 release
// (3c5f4e5c) into test/v3/fixtures/phase21c_export_alpha13.json; read
// again by test/v3/v3_phase21c_data_safety_test.dart. Uses only APIs that
// alpha.13 has.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:pdfrx/pdfrx.dart';

import 'phase12_figures.dart' show p12Ancy, p12Home, p12Saba;

/// The home key the realistic phone's files are sealed with
/// (`phase20V23File`).
Uint8List phase21cHomeKey() =>
    Uint8List.fromList(List<int>.generate(32, (i) => i * 7 % 256));

String _sha(List<int> bytes) => sha256.convert(bytes).toString();

Map<String, String> _zipEntries(Uint8List zip) => {
  for (final f in ZipDecoder().decodeBytes(zip).files)
    if (f.isFile) f.name: _sha(f.content),
};

/// Every export of [file] (a v25 phone) at [now], with its files under [root].
Future<Map<String, Object?>> phase21cExportCapture(
  File file,
  Directory root,
  DateTime now,
) async {
  await pdfrxInitialize();
  final keys = HomeKeyStore();
  await keys.saveKey(p12Home, phase21cHomeKey());
  final db = AppDatabase(NativeDatabase(file));
  try {
    final b = CoveExportBuilder(
      db: db,
      homeId: p12Home,
      viewerId: p12Saba,
      now: now,
      names: const {p12Saba: 'Saba', p12Ancy: 'Ancy'},
      files: PaperFileStore(db: db, keyStore: keys, root: () async => root),
      pack: (e) async => packZip(e),
    );
    final kinds = ExportKind.values.toSet();
    final out = <String, Object?>{};
    for (final range in ExportRange.values) {
      final csv = await b.csvFiles(range, kinds: kinds);
      final zip = await b.make(range, kinds);
      final withFiles = await b.make(range, kinds, includePaperFiles: true);
      final pdf = await b.make(range, kinds, format: ExportFormat.pdf);
      Map<String, Object?>? pdfText;
      if (pdf != null) {
        final doc = await PdfDocument.openData(pdf.bytes);
        pdfText = {
          'pages': doc.pages.length,
          'text': [
            for (final p in doc.pages) (await p.loadText())?.fullText ?? '',
          ],
        };
        await doc.dispose();
      }
      out[range.name] = {
        'csv': csv,
        'csvRows': {for (final e in csv.entries) e.key: csvRowCount(e.value)},
        'readme': b.readme(range, withPaperFiles: false),
        'readmeWithFiles': b.readme(range, withPaperFiles: true),
        'zip': zip == null ? null : {'name': zip.name, 'entries': _zipEntries(zip.bytes)},
        'zipWithFiles': withFiles == null
            ? null
            : {'name': withFiles.name, 'entries': _zipEntries(withFiles.bytes)},
        'pdf': pdf == null ? null : {'name': pdf.name, 'mime': pdf.mime, ...?pdfText},
      };
    }
    // One kind alone is a bare CSV.
    final spends = await b.make(ExportRange.everything, {ExportKind.values.first});
    out['single'] = spends == null
        ? null
        : {'name': spends.name, 'sha': _sha(spends.bytes), 'mime': spends.mime};
    return jsonDecode(jsonEncode(out)) as Map<String, Object?>;
  } finally {
    await db.close();
  }
}
