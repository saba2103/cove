import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shell/v3_shell_flag.dart';
import '../../widgets/v3_widgets.dart' show CoveToastEntry, V3ToastHost;
import 'v3_profile_sheets.dart' show V3ProfileConfirmSheet;

/// The way back to v2 (`V3.9f`, PROPOSED d25).
///
/// Tapping the version tag on About seven times asks "Use the old Cove on
/// this phone" and, on yes, turns the v3 flag off. Both versions read the
/// same v21 database (the schema is additive), so nothing moves or is lost;
/// the v2 Profile's "Try the new Cove" switches forward again. Hidden: no
/// row, no hint, no semantics action. One counter per About page opened.
// NO-FRAME: hidden switch and its confirm sheet (About, version tag × 7).
class V3OldCoveSwitch {
  static const int tapsNeeded = 7;
  static const String title = 'Use the old Cove on this phone';
  static const List<String> lines = [
    'The old screens come back.',
    'Nothing is deleted.',
    'You can switch again from the old Profile.',
  ];
  static const String confirmLabel = 'Use the old Cove';

  /// `V3.10g` (finding 11), NO-FRAME: from this tap on, a quiet toast says
  /// how many taps are left (Ancy confirms the words).
  static const int countFrom = 3;

  /// The count starts again after this long without a tap.
  static const Duration resetAfter = Duration(seconds: 3);

  static String left(int n) => n == 1
      ? '1 more tap to use the old Cove'
      : '$n more taps to use the old Cove';

  int _taps = 0;
  Timer? _reset;
  CoveToastEntry? _shown;

  /// Pass to `ChangelogScreen(onVersionTap: ...)`.
  void tap(BuildContext context) {
    _taps++;
    _reset?.cancel();
    final toast = V3ToastHost.maybeOf(context);
    void hide() {
      if (toast != null && toast.mounted && toast.activeToast == _shown) {
        toast.dismiss();
      }
    }

    if (_taps >= tapsNeeded) {
      _taps = 0;
      hide();
      unawaited(confirm(context));
      return;
    }
    _reset = Timer(resetAfter, () {
      _taps = 0;
      hide();
    });
    if (_taps < countFrom) return;
    // Not announced: the switch stays hidden from a screen reader.
    _shown = CoveToastEntry(
      message: left(tapsNeeded - _taps),
      duration: resetAfter,
      announce: false,
    );
    toast?.show(_shown!);
  }

  /// Asks once; on yes, back to the first screen and the flag goes off.
  static Future<bool> confirm(BuildContext context) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final ok = await V3ProfileConfirmSheet.show(
      context,
      title: title,
      lines: lines,
      confirmLabel: confirmLabel,
    );
    if (!ok || !context.mounted) return false;
    final root = Navigator.of(context, rootNavigator: true);
    Navigator.of(context).popUntil((r) => r.isFirst);
    root.popUntil((r) => r.isFirst);
    await container.read(v3ShellProvider.notifier).setEnabled(false);
    return true;
  }
}
