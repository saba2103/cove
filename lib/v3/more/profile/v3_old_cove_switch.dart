import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shell/v3_shell_flag.dart';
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

  int _taps = 0;

  /// Pass to `ChangelogScreen(onVersionTap: ...)`.
  void tap(BuildContext context) {
    _taps++;
    if (_taps < tapsNeeded) return;
    _taps = 0;
    unawaited(confirm(context));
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
