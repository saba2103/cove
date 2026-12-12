import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/changelog/changelog_models.dart';
import '../../../features/changelog/changelog_screen.dart';
import '../../brand/cove_logo.dart';
import '../../shell/v3_nav.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import 'v3_old_cove_switch.dart';
import 'v3_profile_page.dart' show v3DisplayVersion;
import 'v3_profile_pages.dart';

/// "Version v3.1-alpha.11 (25)": the real version and build.
String v3AboutVersionLine() =>
    'Version ${v3DisplayVersion()} ($kCoveCurrentBuildNumber)';

/// The rows on About Cove.
enum V3AboutRow { whatsNew, terms, privacy }

/// About Cove (Profile › More settings; Figma `692:47332`): the lockup in
/// burnt, the version, What's new, Terms, Privacy policy, then Use the old
/// Cove with its confirm (`692:47368`, [V3OldCoveSwitch.confirm]).
class V3AboutPage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_about_page');
  static const ValueKey<String> logoKey = ValueKey('v3_about_logo');
  static const ValueKey<String> oldCoveKey = ValueKey('v3_about_old_cove');
  static ValueKey<String> rowKey(V3AboutRow r) =>
      ValueKey('v3_about_row_${r.name}');

  static const String tagline = 'A shared diary for the two of you.';
  static const String oldCove = 'Use the old Cove';
  static const String oldCoveFoot =
      'The old Cove stays here for the first weeks after the update.';

  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3AboutPage({super.key, this.onSelectNavPlace});

  void _open(BuildContext context, V3AboutRow r) {
    final Widget page = switch (r) {
      // The hidden way back (seven taps on the version tag, `V3.9f`) stays
      // here; its own toast host so the tap counter always shows.
      V3AboutRow.whatsNew => V3ToastHost(
        child: ChangelogScreen(onVersionTap: V3OldCoveSwitch().tap),
      ),
      V3AboutRow.terms ||
      V3AboutRow.privacy => V3TermsPage(onSelectNavPlace: onSelectNavPlace),
    };
    unawaited(
      Navigator.of(
        context,
      ).push<void>(CupertinoPageRoute<void>(builder: (_) => page)),
    );
  }

  Widget _row(
    BuildContext context,
    V3AboutRow r,
    String title, {
    String? line,
    bool last = false,
  }) => V3Row(
    key: rowKey(r),
    title: title,
    subLineWidget: line == null ? null : v3SettingsLine(line),
    trailing: V3Icons.of(
      V3IconKey.chevronRight,
      size: V3Size.chevron,
      color: V3Colors.graphite,
      excludeFromSemantics: true,
    ),
    showSeparator: !last,
    semanticLabel: line == null ? title : '$title. $line',
    excludeSemanticsWhenLabeled: true,
    onTap: () => _open(context, r),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = v3AboutVersionLine();
    return V3SettingsPageShell(
      pageKey: pageKey,
      title: 'About Cove',
      line: version,
      lineChild: v3SettingsLine(version),
      onSelectNavPlace: onSelectNavPlace,
      children: [
        Center(
          child: CoveLogo.lockup(
            key: logoKey,
            height: 36,
            color: V3Colors.burnt,
            semanticLabel: 'Cove',
          ),
        ),
        const SizedBox(height: V3Space.sm),
        Text(
          tagline,
          textAlign: TextAlign.center,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.md),
        Container(height: V3Size.hairline, color: V3Colors.ink),
        const SizedBox(height: V3Space.sm),
        _row(
          context,
          V3AboutRow.whatsNew,
          "What's new",
          line: 'In ${v3DisplayVersion()}',
        ),
        _row(context, V3AboutRow.terms, 'Terms'),
        _row(context, V3AboutRow.privacy, 'Privacy policy', last: true),
        const SizedBox(height: V3Space.md),
        Center(
          child: V3Button.quiet(
            key: oldCoveKey,
            label: oldCove,
            foregroundColor: V3Colors.ink,
            onPressed: () => unawaited(V3OldCoveSwitch.confirm(context)),
          ),
        ),
        Text(
          oldCoveFoot,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.lg),
      ],
    );
  }
}

/// NO-FRAME: "Terms and privacy policy". Cove has no terms or privacy policy
/// text of its own yet, so both rows on About open this page, built from the
/// words already on the Privacy page ([V3PrivacyCopy]). Saba to supply the
/// real text.
class V3TermsPage extends StatelessWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_terms_page');
  static const String title = 'Terms and privacy policy';

  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3TermsPage({super.key, this.onSelectNavPlace});

  @override
  Widget build(BuildContext context) {
    List<Widget> block(String label, List<String> lines) => [
      V3Section(label: label),
      for (var i = 0; i < lines.length; i++)
        V3Row(title: lines[i], showSeparator: i < lines.length - 1),
      const SizedBox(height: V3Space.lg),
    ];
    return V3SettingsPageShell(
      pageKey: pageKey,
      title: title,
      onSelectNavPlace: onSelectNavPlace,
      children: [
        ...block(
          V3PrivacyCopy.sharedLabel.replaceAll('{p}', 'your partner'),
          V3PrivacyCopy.sharedLines,
        ),
        ...block(V3PrivacyCopy.privateLabel, V3PrivacyCopy.privateLines),
        ...block(V3PrivacyCopy.neverLabel, V3PrivacyCopy.neverLines),
      ],
    );
  }
}
