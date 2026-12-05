// pubspec.yaml, kCoveCurrentAppVersion and the About screen must never drift.
// §4 of product/versioning_and_git_strategy.md, enforced instead of remembered.
import 'dart:io';

void main() {
  final pubspec = File('pubspec.yaml').readAsStringSync();
  final m = RegExp(r'^version:\s*(\S+)$', multiLine: true).firstMatch(pubspec);
  if (m == null) { stderr.writeln('! no version: in pubspec.yaml'); exit(1); }
  final full = m.group(1)!;                  // e.g. 3.0.0-alpha.1+3
  final parts = full.split('+');
  final semver = parts.first;                // e.g. 3.0.0-alpha.1
  final build = parts.length > 1 ? parts[1] : null;
  // 3.0.0-beta.3 -> v3-beta.3; with no suffix, 3.0.0 -> v3 and 3.1.0 -> v3.1.
  final display = semver.contains('-')
      ? 'v${semver.replaceFirst(".0.0-", "-").replaceFirst(".0-", "-")}'
      : 'v${semver.replaceFirst(RegExp(r'(\.0){1,2}$'), '')}';

  final models = File('lib/features/changelog/changelog_models.dart').readAsStringSync();
  final k = RegExp(r"kCoveCurrentAppVersion\s*=\s*'([^']+)'").firstMatch(models);
  if (k == null) { stderr.writeln('! no kCoveCurrentAppVersion'); exit(1); }

  if (k.group(1) != semver) {
    stderr.writeln('! pubspec says $semver, kCoveCurrentAppVersion says ${k.group(1)}');
    exit(1);
  }

  final about = File('lib/features/home/about_cove_screen.dart').readAsStringSync();
  final expectedAbout = build != null ? 'Cove $display ($build)' : 'Cove $display';
  if (!about.contains(expectedAbout)) {
    stderr.writeln('! AboutCoveScreen must display "$expectedAbout"');
    exit(1);
  }

  stdout.writeln('version: $full (display $display)');
}
