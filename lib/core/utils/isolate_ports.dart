import 'package:flutter/foundation.dart';

/// V3.21m: `IsolateNameServer` (the phone's push and widget handoff between
/// isolates) and `Isolate.current` throw `UnimplementedError` in the browser,
/// which stopped the web build before its first frame. Every main-isolate
/// port registration and isolate check asks this first.
abstract final class CoveIsolatePorts {
  /// `false` on web. Tests set it to check the web path on the VM.
  @visibleForTesting
  static bool? debugSupportedOverride;

  static bool get supported => debugSupportedOverride ?? !kIsWeb;
}
