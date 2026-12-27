// V3.13g (7 Dec): no log line in lib/ carries a person's name, photo, amount,
// mood or paper. A grep over every debugPrint / print / log call: any
// interpolated value whose name looks personal fails, unless allowed below.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Interpolations that look personal but are not (file:needle).
const Set<String> _allowed = {
  // An enum's own name (the backup outcome), not a person's.
  'lib/features/backup/backup_scheduler.dart:result.outcome.name',
  // The realtime channel id, made of the home id, not a name.
  'lib/sync/sync_engine_impl.dart:channelName',
  // Enum names: why a fallback showed, and which module is muted.
  'lib/features/notifications/notification_pipeline.dart:reason.name',
  'lib/features/notifications/notification_service.dart:module.name',
};

final RegExp _call = RegExp(
  r'\b(debugPrint|print|log|developer\.log|logger\.\w+)\s*\(',
);
final RegExp _interp = RegExp(r'\$\{([^}]*)\}|\$([A-Za-z_][\w.]*)');
final RegExp _personal = RegExp(
  r'(name|displayName|fullName|avatar|photo|email|amount|mood|journal|paper|note|title)',
  caseSensitive: false,
);

void main() {
  test('no log line in lib/ carries a name or other personal data', () {
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!_call.hasMatch(lines[i])) continue;
        // A call can run over two lines; a closed one cannot.
        final closed = lines[i].trimRight().endsWith(');');
        final text =
            lines[i] + (!closed && i + 1 < lines.length ? lines[i + 1] : '');
        for (final m in _interp.allMatches(text)) {
          final expr = (m.group(1) ?? m.group(2))!;
          if (expr.endsWith('runtimeType')) continue;
          if (!_personal.hasMatch(expr)) continue;
          if (_allowed.contains('${f.path}:$expr')) continue;
          hits.add('${f.path}:${i + 1}: \$$expr');
        }
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  // V3.21p: when this phone last opened Activity stays on this phone.
  test('no log line carries the Activity last-opened time', () {
    final seen = RegExp(r'ActivitySeen|activity_seen|seenAt|lastOpened');
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!_call.hasMatch(lines[i])) continue;
        final text = lines[i] + (i + 1 < lines.length ? lines[i + 1] : '');
        if (seen.hasMatch(text)) hits.add('${f.path}:${i + 1}');
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  // V3.21q: an account's Type, Note and Joint owner are shared with the
  // partner like the rest of the account and never logged or reported.
  test('no log, analytics or crash-report line names an account Type, Note '
      'or Joint owner', () {
    final report = RegExp(
      r'\b(debugPrint|print|log|developer\.log|logger\.\w+|recordError|'
      r'logEvent|setCustomKey|addBreadcrumb|captureException|captureMessage)\s*\(',
    );
    final field = RegExp(
      r'accountNote|account_note|accountType|account_type|isJoint|is_joint',
    );
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('.g.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!report.hasMatch(lines[i])) continue;
        final text = lines[i] + (i + 1 < lines.length ? lines[i + 1] : '');
        if (field.hasMatch(text)) hits.add('${f.path}:${i + 1}');
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  // V3.21x: the Time picker's busy bands carry calendar event names; none
  // reaches a log, analytics event or crash report.
  test('no log, analytics or crash-report line names a busy band', () {
    final report = RegExp(
      r'\b(debugPrint|print|log|developer\.log|logger\.\w+|recordError|'
      r'logEvent|setCustomKey|addBreadcrumb|captureException|captureMessage)\s*\(',
    );
    final field = RegExp(
      r'V3BusyBand|V3RulerName|pickerBusyLine|pickerBandsAt|namesLine|'
      r'busy\b|band\.name|\bunder\b',
    );
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('.g.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!report.hasMatch(lines[i])) continue;
        final text = lines[i] + (i + 1 < lines.length ? lines[i + 1] : '');
        if (field.hasMatch(text)) hits.add('${f.path}:${i + 1}');
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('the partner profile log line has no name or id', () {
    final src = File(
      'lib/features/profile/partner_profile_controller.dart',
    ).readAsStringSync();
    expect(src, contains('Partner profile updated'));
    expect(src, isNot(contains(r'cache: $name')));
    expect(src, isNot(contains(r'($pUserId)')));
  });
}
