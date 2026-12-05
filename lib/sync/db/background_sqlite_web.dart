// Web stand-in for `background_sqlite.dart`: a browser has no database file
// and no background isolate, so these are never reached on the web.
import 'package:drift/drift.dart';

QueryExecutor openReadOnlySqliteFile(String path) =>
    throw UnsupportedError('No database file on the web');

QueryExecutor? openSqliteFileIfSchemaMatches(
  String path, {
  required bool writable,
  required int schemaVersion,
}) =>
    null;
