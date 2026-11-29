import 'dart:async';
import 'dart:math' as math;

/// One shared first-in-first-out queue for every whole-page celebration
/// (`V3.4k` item 1: *"Never at the same time as another celebration: queue
/// them, one at a time"*).
///
/// Budget held (`V3.2k`), Loan closed and Loan-free (`V3.4j`) and All bills
/// paid (`V3.4k`) each wrap the code that pushes their page in [enqueue], so a
/// second celebration waits until the first page has been dismissed. The task
/// decides, when its turn comes, whether it still has anything to show (so a
/// celebration that was already seen, or no longer applies, is skipped).
abstract final class V3CelebrationQueue {
  static Future<void>? _tail;
  static int _activeCount = 0;

  /// `true` while a celebration is on screen or waiting for its turn.
  static bool get isPresenting => _activeCount > 0;

  /// Number of celebrations on screen or waiting (for tests).
  static int get pendingCount => _activeCount;

  /// Clears the queue between isolated widget tests.
  static void resetTestState() {
    _tail = null;
    _activeCount = 0;
  }

  /// Runs [task] after every celebration enqueued before it has finished.
  static Future<T> enqueue<T>(Future<T> Function() task) {
    final prev = _tail;
    final completer = Completer<T>();
    _activeCount += 1;

    Future<void> run() async {
      if (prev != null) {
        try {
          await prev;
        } catch (_) {}
      }
      try {
        final result = await task();
        completer.complete(result);
      } catch (e, st) {
        completer.completeError(e, st);
      } finally {
        _activeCount = math.max(0, _activeCount - 1);
      }
    }

    final tracked = run();
    _tail = tracked;
    return completer.future;
  }
}
