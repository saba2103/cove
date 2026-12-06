// V3.12n: frame times of the launch, for a profile build on a phone.

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Logs the build and raster time of every launch frame as one line, in
/// profile builds only (`flutter run --profile`, then `adb logcat -s flutter`).
/// No user data: the frame number and two times. In debug and release
/// builds [start] does nothing and the code is compiled out.
abstract final class V3LaunchFrameLog {
  static const bool enabled = kProfileMode;

  static TimingsCallback? _callback;
  static int _frame = 0;

  /// Whether it is listening now.
  static bool get listening => _callback != null;

  /// One line for one frame.
  static String line(int frame, FrameTiming t) =>
      'cove launch frame $frame '
      'build ${_ms(t.buildDuration)} ms '
      'raster ${_ms(t.rasterDuration)} ms';

  static String _ms(Duration d) => (d.inMicroseconds / 1000).toStringAsFixed(2);

  static void start() {
    if (!enabled || _callback != null) return;
    _frame = 0;
    _callback = (timings) {
      for (final t in timings) {
        debugPrint(line(++_frame, t));
      }
    };
    SchedulerBinding.instance.addTimingsCallback(_callback!);
  }

  static void stop() {
    final cb = _callback;
    if (cb == null) return;
    SchedulerBinding.instance.removeTimingsCallback(cb);
    _callback = null;
  }
}
