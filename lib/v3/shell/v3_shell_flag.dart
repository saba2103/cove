import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted feature flag for the Cove v3 shell ("Try the new Cove", `V3.1a`).
///
/// - **Release builds**: defaults to `false` (`off`) until enabled on Profile.
///   The phones reach v3 through the stored preference (`cove_v3_shell`,
///   switched on in alpha.1 with "Try the new Cove").
/// - **Web builds** (V3.21m): default to `true`; the v3 shell is the web app.
///   A stored preference still wins.
/// - **Debug builds**: defaults to `true` (`on`) at app startup (`main()` sets
///   [useRuntimeBuildDefault] to `true` and preloads [cachedInitialValue] from
///   [SharedPreferences] before `runApp`).
/// - **Automated test runs**: when [useRuntimeBuildDefault] is `false` and no
///   stored preference or provider override is present, resolves to `false` so
///   all existing v2 tests and goldens remain untouched when the flag is off.
class V3ShellFlagNotifier extends Notifier<bool> {
  static const String prefKey = 'cove_v3_shell';

  /// Optional value preloaded in `main()` before `runApp`.
  static bool? cachedInitialValue;

  /// Enabled in `main()` so real debug app builds default to `true` while
  /// isolated widget/golden tests start with the v2 shell (`false`) unless
  /// opted in via [SharedPreferences], [setEnabled], or `overrideWith`.
  static bool useRuntimeBuildDefault = false;

  /// Build-mode default when no persisted preference exists:
  /// `false` in phone release/profile builds, `true` in debug and web builds.
  static bool resolveDefault({bool isDebug = kDebugMode, bool isWeb = kIsWeb}) =>
      isDebug || isWeb;

  /// Resets static state between unit tests.
  @visibleForTesting
  static void resetTestState() {
    cachedInitialValue = null;
    useRuntimeBuildDefault = false;
  }

  @override
  bool build() {
    _loadPersisted();
    if (cachedInitialValue != null) {
      return cachedInitialValue!;
    }
    return useRuntimeBuildDefault ? resolveDefault() : false;
  }

  Future<void> _loadPersisted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(prefKey);
      if (saved != null) {
        cachedInitialValue = saved;
        if (state != saved) {
          state = saved;
        }
      }
    } catch (_) {}
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    cachedInitialValue = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefKey, enabled);
    } catch (_) {}
  }

  Future<void> toggle() => setEnabled(!state);
}

final v3ShellProvider = NotifierProvider<V3ShellFlagNotifier, bool>(
  V3ShellFlagNotifier.new,
);
