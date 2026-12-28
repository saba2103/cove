// V3.21aa: the server cleanup after Delete everything, read from the
// checked-in SQL. NOT APPLIED; this only reads the files.
//
// Tables that reference `public.homes` (Step 0), all ON DELETE CASCADE:
//   home_members, home_events, pairing_codes, invite_links (home_id),
//   event_deliveries (through home_events), pairing_requests (through
//   pairing_codes). Each is checked in 'every table that references a home
//   cascades' below and in supabase/tests/delete_home_data_test.sql.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _code(String raw) =>
    raw.split('\n').where((l) => !l.trimLeft().startsWith('--')).join('\n');

String _function(String sql, String name) => RegExp(
  'CREATE OR REPLACE FUNCTION public\\.$name\\(.*?\\n\\\$\\\$;',
  dotAll: true,
).firstMatch(sql)!.group(0)!;

void main() {
  const migrationPath =
      'supabase/migrations/20261228000000_v3_delete_home_data.sql';
  const sweepPath = 'supabase/sweep_old_homes.sql';
  final raw = File(migrationPath).readAsStringSync();
  final sql = _code(raw);
  final sweepRaw = File(sweepPath).readAsStringSync();
  final sweep = _code(sweepRaw);

  test('header says NOT APPLIED, what it removes and never touches', () {
    expect(
      raw,
      contains(
        'Cove V3.21aa: remove a home\'s rows after Delete everything. NOT APPLIED.',
      ),
    );
    expect(raw, contains('What it removes'));
    expect(raw, contains('What it never touches'));
    expect(raw, contains('Rollback'));
    expect(
      raw,
      contains(
        '-- DROP FUNCTION IF EXISTS public.delete_home_server_data(TEXT);',
      ),
    );
    expect(
      raw,
      contains('-- DROP FUNCTION IF EXISTS public._delete_home_rows(TEXT);'),
    );
    // V3.21ae: the third function, in the header and the rollback.
    expect(raw, contains('Three functions:'));
    expect(raw, contains('public.delete_home_server_data_alone(home id)'));
    expect(
      raw,
      contains(
        '-- DROP FUNCTION IF EXISTS public.delete_home_server_data_alone(TEXT);',
      ),
    );
  });

  test('V3.21ae: exactly three functions', () {
    final names = RegExp(
      r'CREATE OR REPLACE FUNCTION public\.(\w+)\(',
    ).allMatches(sql).map((m) => m[1]).toList();
    expect(names, [
      '_delete_home_rows',
      'delete_home_server_data',
      'delete_home_server_data_alone',
    ]);
  });

  test('V3.21ae: the alone function checks membership, locks the home, '
      'counts members, and removes only when the count is 1', () {
    final f = _function(sql, 'delete_home_server_data_alone');
    const zero =
        "jsonb_build_object('home', false, 'members', 0, 'events', 0, "
        "'deliveries', 0, 'alone', false)";
    final check = f.indexOf(
      'IF auth.uid() IS NULL OR p_home_id IS NULL OR NOT public.is_home_member(p_home_id) THEN',
    );
    final lock = f.indexOf(
      'PERFORM 1 FROM public.homes WHERE id = p_home_id FOR UPDATE;',
    );
    final count = f.indexOf(
      'SELECT count(*) INTO v_count FROM public.home_members WHERE home_id = p_home_id;',
    );
    final onlyOne = f.indexOf('IF v_count <> 1 THEN');
    final call = f.indexOf(
      "RETURN public._delete_home_rows(p_home_id) || jsonb_build_object('alone', true);",
    );
    expect(check, greaterThan(0));
    expect(lock, greaterThan(check));
    expect(count, greaterThan(lock));
    expect(onlyOne, greaterThan(count));
    expect(call, greaterThan(onlyOne));
    expect(zero.allMatches(f.substring(0, call)).length, 3);
    expect('_delete_home_rows'.allMatches(f).length, 1);
    expect(f, isNot(contains('RAISE')));
    expect(f, isNot(contains('DELETE')));
  });

  test('both functions: SECURITY DEFINER, fixed search_path, jsonb', () {
    for (final name in [
      '_delete_home_rows',
      'delete_home_server_data',
      'delete_home_server_data_alone',
    ]) {
      final f = _function(sql, name);
      expect(f, contains('(p_home_id TEXT)'), reason: name);
      expect(f, contains('RETURNS jsonb'), reason: name);
      expect(f, contains('SECURITY DEFINER'), reason: name);
      expect(f, contains('SET search_path = public'), reason: name);
    }
    expect(
      RegExp(r'CREATE FUNCTION').hasMatch(sql),
      isFalse,
      reason: 'CREATE OR REPLACE only',
    );
  });

  test('the wrapper checks sign-in and membership before anything', () {
    final f = _function(sql, 'delete_home_server_data');
    final check = f.indexOf(
      'IF auth.uid() IS NULL OR p_home_id IS NULL OR NOT public.is_home_member(p_home_id) THEN',
    );
    final call = f.indexOf('public._delete_home_rows(p_home_id)');
    expect(check, greaterThan(0));
    expect(call, greaterThan(check));
    expect(
      f.substring(check, call),
      contains(
        "jsonb_build_object('home', false, 'members', 0, 'events', 0, 'deliveries', 0)",
      ),
    );
    expect(f, isNot(contains('RAISE')), reason: 'no error leaks existence');
    expect(f, isNot(contains('DELETE')));
  });

  test(
    'grants: _delete_home_rows for the owner only, the wrapper for authenticated',
    () {
      for (final role in ['PUBLIC', 'anon', 'authenticated', 'service_role']) {
        expect(
          sql,
          contains(
            'REVOKE ALL ON FUNCTION public._delete_home_rows(TEXT) FROM $role;',
          ),
        );
      }
      expect(RegExp(r'GRANT[^;]*_delete_home_rows').hasMatch(sql), isFalse);
      expect(
        sql,
        contains(
          'REVOKE ALL ON FUNCTION public.delete_home_server_data(TEXT) FROM PUBLIC;',
        ),
      );
      expect(
        sql,
        contains(
          'REVOKE ALL ON FUNCTION public.delete_home_server_data(TEXT) FROM anon;',
        ),
      );
      final grants = RegExp(
        r'GRANT [^;]*;',
      ).allMatches(sql).map((m) => m[0]).toList();
      for (final role in ['PUBLIC', 'anon']) {
        expect(
          sql,
          contains(
            'REVOKE ALL ON FUNCTION public.delete_home_server_data_alone(TEXT) FROM $role;',
          ),
        );
      }
      expect(grants, [
        'GRANT EXECUTE ON FUNCTION public.delete_home_server_data(TEXT) TO authenticated;',
        'GRANT EXECUTE ON FUNCTION public.delete_home_server_data_alone(TEXT) TO authenticated;',
      ]);
    },
  );

  test(
    'never touches Storage, sign-in users or push tokens; no TRUNCATE or DROP TABLE',
    () {
      for (final banned in [
        'storage.objects',
        'storage.',
        'auth.users',
        'user_devices',
        'TRUNCATE',
        'DROP TABLE',
        'DROP FUNCTION',
        'ALTER TABLE',
        'INSERT',
      ]) {
        expect(
          sql.toUpperCase().contains(banned.toUpperCase()),
          isFalse,
          reason: banned,
        );
      }
      // FOR UPDATE locks the home row; no row is ever updated.
      expect(RegExp(r'\bUPDATE\s+public').hasMatch(sql), isFalse);
    },
  );

  test('the only DELETE removes the one homes row keyed by the home id', () {
    final deletes = RegExp(
      r'DELETE\b[^;]*;',
    ).allMatches(sql).map((m) => m[0]).toList();
    expect(deletes, ['DELETE FROM public.homes WHERE id = p_home_id;']);
  });

  test('no home: all zero and false, before any count or delete', () {
    final f = _function(sql, '_delete_home_rows');
    final early = f.indexOf('IF NOT v_home THEN');
    expect(early, greaterThan(0));
    expect(f.indexOf('DELETE'), greaterThan(early));
    expect(
      f.substring(early),
      startsWith(
        'IF NOT v_home THEN\n'
        "    RETURN jsonb_build_object('home', false, 'members', 0, 'events', 0, 'deliveries', 0);",
      ),
    );
    for (final t in ['home_members', 'home_events', 'event_deliveries']) {
      expect(f, contains('FROM public.$t'), reason: 'counts $t');
    }
  });

  test('every table that references a home cascades (Step 0)', () {
    final all = [
      File('supabase/schema.sql').readAsStringSync(),
      ...Directory('supabase/migrations')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.sql'))
          .map((f) => f.readAsStringSync()),
    ].map(_code).join('\n');
    final refs = all
        .split('\n')
        .where(
          (l) => RegExp(
            r'REFERENCES public\.(homes|home_events|pairing_codes)\(',
          ).hasMatch(l),
        )
        .toList();
    expect(refs, hasLength(6), reason: refs.join('\n'));
    for (final r in refs) {
      expect(r, contains('ON DELETE CASCADE'), reason: r);
    }
    // And the tables themselves, by name.
    for (final t in {
      'home_members':
          'home_id TEXT NOT NULL REFERENCES public.homes(id) ON DELETE CASCADE',
      'home_events':
          'home_id TEXT NOT NULL REFERENCES public.homes(id) ON DELETE CASCADE',
      'event_deliveries':
          'event_id TEXT NOT NULL REFERENCES public.home_events(id) ON DELETE CASCADE',
      'pairing_codes':
          'home_id TEXT NOT NULL REFERENCES public.homes(id) ON DELETE CASCADE',
      'pairing_requests':
          'code TEXT NOT NULL REFERENCES public.pairing_codes(code) ON DELETE CASCADE',
      'invite_links':
          'home_id TEXT NOT NULL REFERENCES public.homes(id) ON DELETE CASCADE',
    }.entries) {
      final table = RegExp(
        'CREATE TABLE IF NOT EXISTS public\\.${t.key} \\((.*?)\\n\\);',
        dotAll: true,
      ).firstMatch(all);
      expect(table, isNotNull, reason: t.key);
      expect(table![1], contains(t.value), reason: t.key);
    }
  });

  test('the SQL test covers each Step 0 table and Storage', () {
    final t = File(
      'supabase/tests/delete_home_data_test.sql',
    ).readAsStringSync();
    expect(t, contains('SCRATCH Supabase project only'));
    expect(t, startsWith('-- ='));
    expect(t.trimRight(), endsWith('ROLLBACK;'));
    for (final table in [
      'homes',
      'home_members',
      'home_events',
      'event_deliveries',
      'pairing_codes',
      'pairing_requests',
      'invite_links',
      'user_devices',
    ]) {
      expect(t, contains('FROM public.$table'), reason: table);
    }
    expect(t, contains('FROM storage.objects'));
  });

  test(
    'sweep: read only, its one delete line commented out, no list or wildcard',
    () {
      expect(sweepRaw, contains('Run by Saba by hand in the SQL editor'));
      expect(sweepRaw, contains('Never'));
      expect(sweepRaw, contains('Part A'));
      expect(sweepRaw, contains('Part B'));
      expect(sweepRaw, contains('NEVER the home in use now'));
      expect(sweepRaw, contains('One id at a time'));
      expect(sweepRaw, contains('run Part A again'));
      // Live SQL is the Part A SELECT only.
      final statements = sweep
          .split(';')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      expect(statements, hasLength(1));
      expect(statements.single, startsWith('SELECT'));
      for (final w in [
        'DELETE',
        'UPDATE',
        'INSERT',
        'TRUNCATE',
        'DROP',
        '_delete_home_rows',
      ]) {
        expect(
          sweep.toUpperCase().contains(w.toUpperCase()),
          isFalse,
          reason: w,
        );
      }
      // The one Part B line, commented, with a placeholder and no list or pattern.
      final calls = sweepRaw
          .split('\n')
          .where((l) => l.contains('_delete_home_rows('))
          .toList();
      expect(calls, ["-- SELECT public._delete_home_rows('<home id>');"]);
      for (final bad in [
        ' IN (',
        ' LIKE ',
        '%',
        'ANY(',
        'ARRAY[',
        'DELETE FROM',
      ]) {
        expect(sweepRaw.contains(bad), isFalse, reason: bad);
      }
      // No real id: nothing shaped like a uuid.
      expect(
        RegExp(
          r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
        ).hasMatch(sweepRaw),
        isFalse,
      );
    },
  );

  test(
    'sweep Part A lists name, date, creator, members, events, newest event',
    () {
      for (final col in [
        'AS home_id',
        'AS home_name',
        'AS created',
        'AS created_by',
        'AS members',
        'AS member_emails',
        'AS events',
        'AS newest_event',
      ]) {
        expect(sweep, contains(col));
      }
    },
  );
}
