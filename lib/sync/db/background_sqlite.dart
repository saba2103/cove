// The raw SQLite file connections the background isolates open (3.14c, 4.7a,
// widgets). Native only: `drift/native.dart` and `package:sqlite3` import
// `dart:ffi`, which a web build cannot compile, so `app_database.dart` imports
// this file through a conditional import (web gets
// `background_sqlite_web.dart`).
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' show OpenMode, sqlite3;

/// An unshared, strictly read-only connection to [path], no migrations.
QueryExecutor openReadOnlySqliteFile(String path) => NativeDatabase.opened(
      sqlite3.open(path, mode: OpenMode.readOnly),
      enableMigrations: false,
      closeUnderlyingOnClose: true,
      setup: (db) => db.execute('PRAGMA busy_timeout = 5000;'),
    );

/// An unshared connection to [path] (read-only unless [writable]), or `null`
/// when its `PRAGMA user_version` is not [schemaVersion] or it cannot be read.
QueryExecutor? openSqliteFileIfSchemaMatches(
  String path, {
  required bool writable,
  required int schemaVersion,
}) {
  final rawDb = sqlite3.open(
    path,
    mode: writable ? OpenMode.readWrite : OpenMode.readOnly,
  );
  try {
    rawDb.execute('PRAGMA busy_timeout = 5000;');
    final rows = rawDb.select('PRAGMA user_version;');
    final userVersion =
        rows.isNotEmpty ? (rows.first['user_version'] as int? ?? 0) : 0;
    if (userVersion != schemaVersion) {
      rawDb.close();
      return null;
    }
  } catch (_) {
    rawDb.close();
    return null;
  }
  return NativeDatabase.opened(
    rawDb,
    enableMigrations: false,
    closeUnderlyingOnClose: true,
    setup: (db) => db.execute('PRAGMA busy_timeout = 5000;'),
  );
}
