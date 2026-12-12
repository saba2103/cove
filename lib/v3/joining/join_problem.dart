import 'dart:async' show TimeoutException;

import 'package:clock/clock.dart';

/// What went wrong while joining, sorted into the states the Joining flow
/// shows (V3.8k item 4). The pairing code throws plain messages; this reads
/// them without changing what they say.
enum JoinProblem { badOrExpired, noConnection, declined, other }

class JoinProblemInfo {
  final JoinProblem kind;
  final String message;
  const JoinProblemInfo(this.kind, this.message);
}

// NO-FRAME: the no-connection line on the Joining screens (05-copy's
// "Can't reach Drive" pattern, worded for Cove).
const String kJoinNoConnection =
    "Can't reach Cove. Check your connection and try again.";

/// The message the v2 screens showed, with the exception type stripped.
String _clean(Object e) => e
    .toString()
    .replaceAll('Exception: ', '')
    .replaceAll('FormatException: ', '')
    .replaceAll('Bad state: ', '')
    .trim();

JoinProblemInfo joinProblemOf(Object e) {
  final raw = e.toString();
  final lower = raw.toLowerCase();
  if (e is TimeoutException) {
    return const JoinProblemInfo(
      JoinProblem.badOrExpired,
      'Join request was cancelled or expired.',
    );
  }
  if (lower.contains('socketexception') ||
      lower.contains('clientexception') ||
      lower.contains('failed host lookup') ||
      lower.contains('network') ||
      lower.contains('not connected')) {
    return const JoinProblemInfo(JoinProblem.noConnection, kJoinNoConnection);
  }
  final message = _clean(e);
  if (lower.contains('declined')) {
    return JoinProblemInfo(JoinProblem.declined, message);
  }
  if (lower.contains('expired') ||
      lower.contains('invalid') ||
      lower.contains('already been used') ||
      lower.contains('no longer') ||
      lower.contains('not found') ||
      lower.contains('6 digits') ||
      lower.contains('too many')) {
    return JoinProblemInfo(JoinProblem.badOrExpired, message);
  }
  return JoinProblemInfo(
    JoinProblem.other,
    message.isNotEmpty ? message : 'Invalid pairing code. Please try again.',
  );
}

// PROPOSED (V3.20c, PROPOSED 3): Type the code after five wrong tries in a
// minute. Nearest app words: "Too many failed code lookups. Please try again
// later." Ancy confirms wording.
const String kJoinTooManyTries = 'Too many tries. Try again in a minute.';

/// Five wrong codes in a minute make Type the code wait a minute
/// (PROPOSED 3). Kept in memory only: nothing is written to disk, the
/// server or a log, and it is gone when the app closes.
class JoinTryLimit {
  static const int maxWrong = 5;
  static const Duration window = Duration(minutes: 1);
  static const Duration wait = Duration(minutes: 1);

  JoinTryLimit._();
  static final JoinTryLimit instance = JoinTryLimit._();

  final List<DateTime> _wrong = <DateTime>[];
  DateTime? _until;

  /// Counts one wrong or expired code.
  void wrong() {
    final now = clock.now();
    _wrong
      ..removeWhere((t) => now.difference(t) >= window)
      ..add(now);
    if (_wrong.length >= maxWrong) {
      _until = now.add(wait);
      _wrong.clear();
    }
  }

  /// When Join works again, while the page waits.
  DateTime? get waitUntil {
    final u = _until;
    if (u == null) return null;
    if (!clock.now().isBefore(u)) {
      _until = null;
      return null;
    }
    return u;
  }

  bool get waiting => waitUntil != null;

  void resetForTest() {
    _wrong.clear();
    _until = null;
  }
}
