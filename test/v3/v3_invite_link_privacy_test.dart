// V3.10h item 5 (extends the V3.10f grep test): no invite token or link
// reaches a log, an analytics event or a crash report.
import 'dart:io';

import 'package:cove/sync/key_management/invite_link.dart';
import 'package:flutter_test/flutter_test.dart';

final _logCall = RegExp(
  r'\b(debugPrint|print|developer\.log|log|debugPrintStack|reportError|recordError|logEvent|captureException)\(|'
  r'\b(Logger|logger|talker|_log|FirebaseCrashlytics|FirebaseAnalytics|Sentry)\b\s*[.(]',
);

/// Code only: comments and doc comments dropped.
List<String> _code(String path) => [
  for (final l in File(path).readAsLinesSync())
    if (!l.trimLeft().startsWith('//')) l,
];

/// The lines between [from] and the first [to] after it.
List<String> _section(String path, String from, String to) {
  final all = File(path).readAsLinesSync();
  final start = all.indexWhere((l) => l.contains(from));
  expect(start, greaterThanOrEqualTo(0), reason: '$path: $from');
  final end = all.indexWhere((l) => l.contains(to), start + 1);
  return [
    for (final l in all.sublist(start, end < 0 ? all.length : end))
      if (!l.trimLeft().startsWith('//')) l,
  ];
}

void main() {
  test(
    'no log, print or report call in the link code or the Joining screens',
    () {
      final files = [
        'lib/sync/key_management/invite_link.dart',
        for (final f in Directory('lib/v3/joining').listSync())
          if (f is File && f.path.endsWith('.dart')) f.path,
      ];
      final hits = <String>[
        for (final f in files)
          for (final l in _code(f))
            if (_logCall.hasMatch(l)) '$f: ${l.trim()}',
      ];
      expect(hits, isEmpty, reason: hits.join('\n'));
    },
  );

  test('no log call in the link parts of the controller and the relay', () {
    final parts = {
      'controller': _section(
        'lib/features/home/home_controller.dart',
        '// --- Invite link (V3.10h)',
        'static bool _bytesEqual',
      ),
      'relay (Supabase)': _section(
        'lib/sync/key_management/pairing_relay.dart',
        'Future<InviteLinkRecord> createInviteLink({',
        'class PairingRelayWriteLog',
      ),
      'relay (memory)': _section(
        'lib/sync/key_management/pairing_relay.dart',
        '// --- Invite links (V3.10h): the SQL',
        'final pairingRelayProvider',
      ),
    };
    for (final e in parts.entries) {
      final hits = e.value.where(_logCall.hasMatch).toList();
      expect(hits, isEmpty, reason: '${e.key}: ${hits.join('\n')}');
    }
  });

  test(
    'no other log line in lib/ names a token, an invite link or its url',
    () {
      // An interpolated token, link or url, or any invite word (the FCM
      // "device token" lines interpolate only the error).
      final names = RegExp(
        r'\$\{?\w*(token|link|url)\b|invite',
        caseSensitive: false,
      );
      final hits = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        for (final l in _code(f.path)) {
          if (_logCall.hasMatch(l) && names.hasMatch(l)) {
            hits.add('${f.path}: ${l.trim()}');
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    },
  );

  test('V3.21j: no log line names the QR code or its link form', () {
    // The code Cove is opened with (cove://join#c=<code>), the web page's
    // launch address and the QR payload.
    final names = RegExp(
      r'\$\{?\w*(code|uri|launch|payload|data|scanned|raw)\b|#c=|InviteQr',
      caseSensitive: false,
    );
    final files = [
      'lib/main.dart',
      'lib/features/auth/auth_gate.dart',
      'lib/sync/key_management/invite_link.dart',
      for (final f in Directory('lib/v3/joining').listSync())
        if (f is File && f.path.endsWith('.dart')) f.path,
    ];
    final hits = <String>[
      for (final f in files)
        for (final l in _code(f))
          if (_logCall.hasMatch(l) && names.hasMatch(l)) '$f: ${l.trim()}',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('V3.21j: the web page loads no analytics or tracking script', () {
    final html = File('web/index.html').readAsStringSync().toLowerCase();
    for (final t in [
      'gtag',
      'googletagmanager',
      'analytics',
      'sentry',
      'plausible',
      'segment',
    ]) {
      expect(html.contains(t), isFalse, reason: t);
    }
  });

  test('V3.21j: the pending code stays in memory', () {
    final inbox = File(
      'lib/v3/joining/invite_link_inbox.dart',
    ).readAsStringSync();
    expect(
      inbox,
      contains('class PendingInviteCode extends Notifier<String?>'),
    );
    expect(
      RegExp(
        r'SharedPreferences|FlutterSecureStorage|File\(|writeAs',
      ).hasMatch(inbox),
      isFalse,
    );
  });

  test('an invite error prints only its state', () {
    const e = InviteLinkException(InviteLinkState.used);
    expect(e.toString(), 'InviteLinkException: used');
  });

  test('the token stays in memory: never saved to preferences or disk', () {
    final inbox = File(
      'lib/v3/joining/invite_link_inbox.dart',
    ).readAsStringSync();
    final disk = RegExp(
      r'SharedPreferences|FlutterSecureStorage|File\(|writeAs',
    );
    expect(disk.hasMatch(inbox), isFalse);
    final controller = _section(
      'lib/features/home/home_controller.dart',
      '// --- Invite link (V3.10h)',
      'static bool _bytesEqual',
    ).join('\n');
    expect(disk.hasMatch(controller), isFalse);
  });

  test('no analytics or crash-report SDK was added', () {
    final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
    for (final sdk in [
      'firebase_analytics',
      'firebase_crashlytics',
      'sentry',
      'mixpanel',
      'amplitude',
      'posthog',
      'bugsnag',
    ]) {
      expect(pubspec.contains(sdk), isFalse, reason: sdk);
    }
  });
}
