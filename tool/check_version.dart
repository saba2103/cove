// pubspec.yaml, kCoveCurrentAppVersion and the About screen must never drift.
// §4 of product/versioning_and_git_strategy.md, enforced instead of remembered.
//
// Scheme (Saba, 6 Dec 2026; "Version labels" in product/PROMPTS-V3-PHASE12.md):
// MAJOR.MINOR.PATCH[-stage.N]+BUILD. alpha = builds only Saba and Ancy run,
// until launch; beta starts at launch (first public build 1.0.0-beta.1); no
// suffix = stable. Display drops a zero patch and a zero minor:
// 3.0.0-alpha.9 -> v3-alpha.9, 3.1.0-alpha.1 -> v3.1-alpha.1, 1.0.0 -> v1.
// About reads "Cove <display> (<build>)".
import 'dart:io';

/// The display label for a semver without its build number.
String displayVersion(String semver) {
  final dash = semver.indexOf('-');
  final core = dash < 0 ? semver : semver.substring(0, dash);
  final suffix = dash < 0 ? '' : semver.substring(dash);
  return 'v${core.replaceFirst(RegExp(r'(\.0){1,2}$'), '')}$suffix';
}

/// Null when the three agree, otherwise the reason they do not.
String? checkVersion({
  required String pubspec,
  required String models,
  required String about,
}) {
  final m = RegExp(r'^version:\s*(\S+)$', multiLine: true).firstMatch(pubspec);
  if (m == null) return 'no version: in pubspec.yaml';
  final parts = m.group(1)!.split('+');
  final semver = parts.first;
  final build = parts.length > 1 ? parts[1] : null;

  final k = RegExp(r"kCoveCurrentAppVersion\s*=\s*'([^']+)'").firstMatch(models);
  if (k == null) return 'no kCoveCurrentAppVersion';
  if (k.group(1) != semver) {
    return 'pubspec says $semver, kCoveCurrentAppVersion says ${k.group(1)}';
  }

  // V3.20f: the build number About Cove shows ("Version v3.1-alpha.11 (25)").
  final b = RegExp(r'kCoveCurrentBuildNumber\s*=\s*(\d+)').firstMatch(models);
  if (b != null && build != null && b.group(1) != build) {
    return 'pubspec says build $build, kCoveCurrentBuildNumber says ${b.group(1)}';
  }

  final display = displayVersion(semver);
  final expectedAbout = build != null ? 'Cove $display ($build)' : 'Cove $display';
  if (!about.contains(expectedAbout)) {
    return 'AboutCoveScreen must display "$expectedAbout"';
  }
  return null;
}

void main() {
  final pubspec = File('pubspec.yaml').readAsStringSync();
  final error = checkVersion(
    pubspec: pubspec,
    models: File('lib/features/changelog/changelog_models.dart').readAsStringSync(),
    about: File('lib/features/home/about_cove_screen.dart').readAsStringSync(),
  );
  if (error != null) {
    stderr.writeln('! $error');
    exit(1);
  }
  final full = RegExp(r'^version:\s*(\S+)$', multiLine: true).firstMatch(pubspec)!.group(1)!;
  stdout.writeln('version: $full (display ${displayVersion(full.split('+').first)})');
}
