// V3.18a: the file sync bucket and its rules, read from the checked-in SQL.
// The migration is NOT APPLIED; this only reads the file.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const path = 'supabase/migrations/20261210000000_v3_file_sync.sql';
  final raw = File(path).readAsStringSync();
  // SQL without comment lines, so the rollback block does not count.
  final sql = raw
      .split('\n')
      .where((l) => !l.trimLeft().startsWith('--'))
      .join('\n');
  final policies = RegExp(
    r'CREATE POLICY\s+"[^"]+"\s+ON storage\.objects(.*?);',
    dotAll: true,
  ).allMatches(sql).map((m) => m.group(0)!).toList();

  test('header says NOT APPLIED and what the relay can and cannot see', () {
    expect(raw, contains('Cove V3.18: file sync. NOT APPLIED.'));
    expect(raw, contains('What the relay can see'));
    expect(raw, contains('What it never sees'));
    expect(raw, contains('Rollback'));
  });

  test('bucket is private with an 11 MB limit and octet-stream only', () {
    final insert = RegExp(
      r'INSERT INTO storage\.buckets.*?ON CONFLICT \(id\) DO NOTHING;',
      dotAll: true,
    ).firstMatch(sql);
    expect(insert, isNotNull);
    final b = insert!.group(0)!;
    expect(b, contains("'cove-files'"));
    expect(RegExp(r"'cove-files',\s*false,").hasMatch(b), isTrue,
        reason: 'public must be false');
    expect(b, contains('11534336'));
    expect(b, contains("ARRAY['application/octet-stream']"));
    expect(RegExp(r'\btrue\b').hasMatch(b), isFalse);
  });

  test('select, insert and delete for authenticated; no update, no anon', () {
    expect(policies, hasLength(3));
    String forOf(String p) =>
        RegExp(r'FOR (\w+)').firstMatch(p)!.group(1)!.toUpperCase();
    expect(policies.map(forOf).toSet(), {'SELECT', 'INSERT', 'DELETE'});
    expect(policies.any((p) => forOf(p) == 'UPDATE' || forOf(p) == 'ALL'),
        isFalse);
    for (final p in policies) {
      expect(RegExp(r'\banon\b').hasMatch(p), isFalse);
      expect(RegExp(r'\bpublic\s*$|TO public', multiLine: true).hasMatch(p),
          isFalse);
      expect(p, contains('TO authenticated'));
    }
    expect(RegExp(r'\banon\b').hasMatch(sql), isFalse);
  });

  test('every policy names cove-files, checks the name shape and membership',
      () {
    const shape =
        r"name ~ '^[A-Za-z0-9_-]{1,128}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'";
    for (final p in policies) {
      expect(p, contains("bucket_id = 'cove-files'"));
      expect(p, contains(shape));
      expect(p, contains("public.is_home_member(split_part(name, '/', 1))"));
    }
    // The shape regex accepts a real name and refuses bad ones.
    final re = RegExp(
        r'^[A-Za-z0-9_-]{1,128}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
    expect(re.hasMatch('home_nest/0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e'),
        isTrue);
    for (final bad in [
      '0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e',
      'h/0B9F1C2E-4D5A-4B6C-8D7E-9F0A1B2C3D4E',
      'h/x/0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e',
      'h/passport.pdf',
      '../0b9f1c2e-4d5a-4b6c-8d7e-9f0a1b2c3d4e',
    ]) {
      expect(re.hasMatch(bad), isFalse, reason: bad);
    }
  });

  test('idempotent: DROP POLICY IF EXISTS before each CREATE POLICY', () {
    final names = RegExp(r'CREATE POLICY\s+"([^"]+)"')
        .allMatches(sql)
        .map((m) => m.group(1)!);
    for (final n in names) {
      final drop = sql.indexOf('DROP POLICY IF EXISTS "$n" ON storage.objects;');
      expect(drop, greaterThanOrEqualTo(0), reason: n);
      expect(drop, lessThan(sql.indexOf('CREATE POLICY "$n"')), reason: n);
    }
  });

  test('touches no data', () {
    final upper = raw.toUpperCase();
    expect(upper, isNot(contains('DROP TABLE')));
    expect(upper, isNot(contains('DELETE FROM')));
    expect(upper, isNot(contains('TRUNCATE')));
    expect(RegExp(r'^\s*UPDATE\s', multiLine: true, caseSensitive: false)
        .hasMatch(sql), isFalse);
  });

  test('the policy test file and the design note are checked in', () {
    final t =
        File('supabase/tests/file_sync_policies_test.sql').readAsStringSync();
    expect(t, contains('BEGIN;'));
    expect(t.trimRight(), endsWith('ROLLBACK;'));
    final note = File('product/FILE_SYNC.md').readAsStringSync();
    expect(note, contains('20261210000000_v3_file_sync.sql'));
    expect(note, contains("Couldn't send"));
  });
}
