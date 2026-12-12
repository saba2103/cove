import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

/// One stored code of the rotation: when it went on screen and when the
/// server stops taking it.
@immutable
class RotatingCode {
  final String code;
  final DateTime shownAt;
  final DateTime expiresAt;

  const RotatingCode({
    required this.code,
    required this.shownAt,
    required this.expiresAt,
  });

  bool aliveAt(DateTime now) => now.isBefore(expiresAt);
}

/// The 10-second code on Invite your partner (change 42; PROPOSED 3).
///
/// - A new code every [period] while [start]ed and not [pause]d, made and
///   stored by [mint] (which only returns once the row is stored).
/// - Each code lives [lifetime] (30 s) so one typed at the change still works;
///   older codes are left to expire, and never more than [maxOpen] are open
///   (the oldest is ended through [expire] past that).
/// - When [mint] fails, the last code stays while it is alive; then [offline]
///   turns on and [mint] is tried again every [retryEvery] until it works.
/// - [stop] ends every open code (closing the page, leaving the app, signing
///   out). [forget] drops a code from that list (a code just approved).
///
/// Nothing here logs, and codes live only in memory.
class PairingCodeRotator extends ChangeNotifier {
  static const Duration defaultPeriod = Duration(seconds: 10);
  static const Duration defaultLifetime = Duration(seconds: 30);
  static const Duration defaultRetry = Duration(seconds: 3);
  static const int defaultMaxOpen = 4;

  final Future<RotatingCode> Function() mint;
  final Future<void> Function(List<String> codes) expire;
  final Duration period;
  final Duration retryEvery;
  final int maxOpen;

  PairingCodeRotator({
    required this.mint,
    required this.expire,
    this.period = defaultPeriod,
    this.retryEvery = defaultRetry,
    this.maxOpen = defaultMaxOpen,
  });

  static final Set<PairingCodeRotator> _live = <PairingCodeRotator>{};

  /// Signing out ends every open code of every Invite page (called before
  /// the session ends, so the server still takes the update).
  static Future<void> stopAll() async {
    for (final r in _live.toList()) {
      await r.stop();
    }
  }

  final List<RotatingCode> _open = <RotatingCode>[];
  RotatingCode? _current;
  bool _running = false;
  bool _paused = false;
  bool _offline = false;
  bool _minting = false;
  bool _disposed = false;
  Timer? _timer;
  int _generation = 0;

  /// The code on screen, only while the server still takes it.
  RotatingCode? get current {
    final c = _current;
    if (c == null || !c.aliveAt(clock.now().toUtc())) return null;
    return c;
  }

  /// No stored code to show, and the last try to store one failed.
  bool get offline => _offline && current == null;

  /// The first code is being made.
  bool get loading => current == null && !_offline;

  /// Codes this page made that are open and alive (the ones to watch for a
  /// join request).
  List<String> get openCodes {
    final now = clock.now().toUtc();
    return [
      for (final c in _open)
        if (c.aliveAt(now)) c.code,
    ];
  }

  /// Every code this page made and has not ended yet, alive or not.
  List<String> get trackedCodes => [for (final c in _open) c.code];

  bool get running => _running;
  bool get paused => _paused;

  /// Seconds until the next code (10 down to 1), from when [c] went on
  /// screen.
  int secondsLeftFor(RotatingCode c) {
    final ms = clock.now().toUtc().difference(c.shownAt).inMilliseconds;
    final left = period.inSeconds - (ms ~/ 1000);
    return left.clamp(0, period.inSeconds);
  }

  /// Share of the 10 seconds left, 1.0 to 0.0 (whole seconds, as the
  /// prototype draws it).
  double fractionLeftFor(RotatingCode c) =>
      secondsLeftFor(c) / period.inSeconds;

  void start() {
    if (_disposed || _running) return;
    _running = true;
    _paused = false;
    _live.add(this);
    unawaited(_rotate());
  }

  /// Holds the rotation (a join request is being checked). The open codes
  /// are left as they are.
  void pause() {
    if (!_running || _paused) return;
    _paused = true;
    _timer?.cancel();
  }

  /// A new code at once, then every [period] again.
  void resume() {
    if (!_running || !_paused) return;
    _paused = false;
    unawaited(_rotate());
  }

  /// Drops [code] from the codes [stop] ends (it was approved).
  void forget(String code) => _open.removeWhere((c) => c.code == code);

  /// Ends one code now (Not them).
  Future<void> kill(String code) async {
    final had = _open.any((c) => c.code == code);
    _open.removeWhere((c) => c.code == code);
    if (_current?.code == code) _current = null;
    if (had) _notify();
    await expire([code]);
  }

  /// Stops rotating and ends every code this page made.
  Future<void> stop() async {
    _live.remove(this);
    _running = false;
    _paused = false;
    _generation++;
    _timer?.cancel();
    _timer = null;
    final codes = trackedCodes;
    _open.clear();
    _current = null;
    _offline = false;
    if (codes.isNotEmpty) await expire(codes);
  }

  Future<void> _rotate() async {
    _timer?.cancel();
    if (!_running || _paused || _disposed || _minting) return;
    final gen = _generation;
    _minting = true;
    RotatingCode? made;
    Object? failure;
    try {
      made = await mint();
    } catch (e) {
      failure = e;
    } finally {
      _minting = false;
    }
    if (_disposed || gen != _generation || !_running) {
      // The page closed while the code was being made: end it.
      if (made != null) unawaited(expire([made.code]));
      return;
    }
    final now = clock.now().toUtc();
    if (made != null && failure == null) {
      final shown = RotatingCode(
        code: made.code,
        shownAt: now,
        expiresAt: made.expiresAt,
      );
      _open.removeWhere((c) => !c.aliveAt(now));
      _open.add(shown);
      final over = <String>[];
      while (_open.length > maxOpen) {
        over.add(_open.removeAt(0).code);
      }
      if (over.isNotEmpty) unawaited(expire(over));
      _current = shown;
      _offline = false;
      _notify();
      if (_paused) return;
      _timer = Timer(period, () => unawaited(_rotate()));
      return;
    }
    // Could not store a new code: keep the last one while it lives.
    final cur = current;
    if (cur == null) {
      _current = null;
      _offline = true;
      _notify();
      if (_paused) return;
      _timer = Timer(retryEvery, () => unawaited(_rotate()));
      return;
    }
    _notify();
    if (_paused) return;
    final untilDeath = cur.expiresAt.difference(now);
    final wait = untilDeath < retryEvery ? untilDeath : retryEvery;
    _timer = Timer(wait, () => unawaited(_rotate()));
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _live.remove(this);
    _timer?.cancel();
    super.dispose();
  }
}
