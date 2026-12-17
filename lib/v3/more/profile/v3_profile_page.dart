import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../features/changelog/changelog_models.dart';
import '../../../features/notifications/quiet_hours.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../documents/v3_documents_common.dart';
import '../../home/v3_home_actions.dart' show openV3PairingInvite;
import '../../home/v3_home_data.dart';
import '../../shell/v3_nav.dart';
import '../../spends/v3_budget_setup_sheet.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../export/v3_export_sheet.dart';
import 'v3_categories_page.dart';
import 'v3_more_settings_page.dart';
import 'v3_profile_pages.dart';
import 'v3_profile_sheets.dart';

/// Every row on Profile and settings (change 51 and 56; Figma 692:13188).
///
/// V3.20e took these off the page: "Your profile" (the photo opens Edit
/// profile), "Pair a new phone" (More settings › Pair a device, V3.20f) and
/// "Switch home" (one Cove per couple, change 56).
// V3.20f: these rows moved into More settings (`V3MoreSettingsPage`) because
// the 5 Dec frame does not show them on Profile: Notifications, Currency,
// Activity, Backup and restore, About Cove (all in the frame's More
// settings), and the NO-FRAME rows Roadmap and wishlist and How Cove keeps
// this private (the latter's page takes the V3PrivacyCopy lists in V3.20g).
// Categories stays here: the frame keeps Money and time.
enum V3ProfileRow {
  // Cove
  home,
  privacy,
  reminders,
  // Money and time
  categories,
  month,
  // Settings
  moreSettings,
  // Your data
  export,
  signOut,
  leaveHome,
  deleteEverything,
}

/// The foot line (486:11950).
const String kV3ProfileFootLine =
    'You add everything yourself. Cove never reads your bank, SMS or email.';

/// "On Cove with Ancy since Jun 2026" (change 41); "On Cove since Jun 2026"
/// with no partner.
String v3ProfileSinceLine({String? partnerName, DateTime? since}) {
  final who = (partnerName == null || partnerName.trim().isEmpty)
      ? 'On Cove'
      : 'On Cove with ${partnerName.trim()}';
  if (since == null) return who;
  return '$who since ${DateFormat('MMM yyyy').format(since)}';
}

/// "v3" from `3.0.0` ("v3-beta.3" from `3.0.0-beta.3`), as
/// `tool/check_version.dart` derives it.
String v3DisplayVersion([String semver = kCoveCurrentAppVersion]) =>
    semver.contains('-')
        ? 'v${semver.replaceFirst('.0.0-', '-').replaceFirst('.0-', '-')}'
        : 'v${semver.replaceFirst(RegExp(r'(\.0){1,2}$'), '')}';

/// One settings row: an icon, the title, an optional line (digits mono), a
/// chevron; one button with its line. Shared with More settings.
Widget v3ProfileRow({
  Key? key,
  required String title,
  String? line,
  required V3IconKey icon,
  bool last = false,
  required VoidCallback onTap,
}) => V3Row(
  key: key,
  title: title,
  subLine: line,
  subLineWidget: line == null
      ? null
      : V3InlineMonoText(
          text: line,
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoRow.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
  leadingIcon: V3Icons.of(
    icon,
    size: V3Space.pageMargin,
    color: V3Colors.ink,
    excludeFromSemantics: true,
  ),
  trailing: V3Icons.of(
    V3IconKey.chevronRight,
    size: V3Size.chevron,
    color: V3Colors.graphite,
    excludeFromSemantics: true,
  ),
  showSeparator: !last,
  semanticLabel: line == null ? title : '$title. $line',
  excludeSemanticsWhenLabeled: true,
  onTap: onTap,
);

/// Cove v3 **Profile and settings** (`V3.8i`; V3.20e to Figma 692:13188).
///
/// The head (the photo with its pencil and the name open Edit profile, then
/// since when), then Cove, Money and time, Settings, Your data with Delete
/// everything, and the foot line. Light only: no theme choice.
class V3ProfilePage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/more/profile';
  static const ValueKey<String> pageKey = ValueKey('v3_profile_page');
  static const ValueKey<String> photoKey = ValueKey('v3_profile_photo');
  static const ValueKey<String> editKey = ValueKey('v3_profile_edit');
  static const ValueKey<String> nameKey = ValueKey('v3_profile_name');
  static const ValueKey<String> sinceKey = ValueKey('v3_profile_since');
  static const ValueKey<String> footKey = ValueKey('v3_profile_foot');
  static ValueKey<String> rowKey(V3ProfileRow row) =>
      ValueKey('v3_profile_row_${row.name}');

  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3ProfilePage({
    super.key,
    this.hasBottomNav = true,
    this.onSelectNavPlace,
  });

  static Future<void> push(
    BuildContext context, {
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) => Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      settings: const RouteSettings(name: routeName),
      builder: (_) => V3ProfilePage(onSelectNavPlace: onSelectNavPlace),
    ),
  );

  @override
  ConsumerState<V3ProfilePage> createState() => _V3ProfilePageState();
}

class _V3ProfilePageState extends ConsumerState<V3ProfilePage> {
  final GlobalKey<V3ToastHostState> _localToastHost = GlobalKey();
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = Builder(builder: _buildPage);
    if (V3ToastHost.maybeOf(context) != null) return page;
    return V3ToastHost(
      key: _localToastHost,
      aboveNavBar: widget.hasBottomNav,
      child: page,
    );
  }

  Future<void> _push(Widget page) => Navigator.of(
    context,
  ).push<void>(CupertinoPageRoute<void>(builder: (_) => page));

  void _open(V3ProfileRow row) {
    final nav = widget.onSelectNavPlace;
    final Future<void> f = switch (row) {
      // V3.20b: the invite row opens the one Invite your partner page.
      V3ProfileRow.home => openV3PairingInvite(context, ref),
      V3ProfileRow.privacy => _push(V3PrivacyPage(onSelectNavPlace: nav)),
      V3ProfileRow.reminders => _push(V3RemindersPage(onSelectNavPlace: nav)),
      V3ProfileRow.categories => V3CategoriesPage.push(
        context,
        onSelectNavPlace: nav,
      ),
      V3ProfileRow.month => V3BudgetSetupSheet.show(context: context),
      V3ProfileRow.moreSettings => V3MoreSettingsPage.push(
        context,
        onSelectNavPlace: nav,
      ),
      V3ProfileRow.export => V3ExportSheet.show(context),
      V3ProfileRow.signOut => V3SignOutSheet.show(context, ref),
      V3ProfileRow.leaveHome => V3LeaveHomeSheet.show(context, ref),
      V3ProfileRow.deleteEverything => V3DeleteEverythingSheet.show(context),
    };
    unawaited(f);
  }

  Widget _row(
    V3ProfileRow row, {
    required String title,
    String? line,
    required V3IconKey icon,
    bool last = false,
  }) => v3ProfileRow(
    key: V3ProfilePage.rowKey(row),
    title: title,
    line: line,
    icon: icon,
    last: last,
    onTap: () => _open(row),
  );

  Widget _section(double order, String label, List<Widget> rows) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3Section(label: label),
        ...rows,
        const SizedBox(height: V3Space.lg),
      ],
    ),
  );

  void _editProfile() => unawaited(V3EditProfileSheet.show(context));

  Widget _buildPage(BuildContext context) {
    final header = ref.watch(v3HomeHeaderProvider);
    final home = ref.watch(activeHomeProvider).value;
    final quiet = ref.watch(quietHoursProvider);
    final partner = header.partner?.name;
    final partnerWord = (partner == null || partner.trim().isEmpty)
        ? null
        : partner.trim();
    final hasPartner =
        partnerWord != null || ref.watch(activeHomeHasPartnerProvider);

    final bottomBar = v3DocumentsBottomBar(
      context,
      ref,
      hasBottomNav: widget.hasBottomNav,
      scroll: _scroll,
      onSelectNavPlace: widget.onSelectNavPlace,
    );

    final since = v3ProfileSinceLine(
      partnerName: partnerWord,
      since: home?.createdAt.toLocal(),
    );

    // Change 37: the photo (with its pencil) and the name are one button,
    // "Edit profile". The since line is read on its own.
    final head = Semantics(
      sortKey: const OrdinalSortKey(1),
      container: true,
      explicitChildNodes: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const V3DocumentsTopBar(),
          const SizedBox(height: V3Space.gridGap),
          Row(
            children: [
              Semantics(
                button: true,
                label: 'Edit profile',
                excludeSemantics: true,
                onTap: _editProfile,
                child: GestureDetector(
                  key: V3ProfilePage.editKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: _editProfile,
                  child: V3ProfilePhoto(
                    key: V3ProfilePage.photoKey,
                    person: header.viewer,
                    showPencil: true,
                  ),
                ),
              ),
              const SizedBox(width: V3Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The name opens Edit profile too; for a screen reader
                    // it stays the page's header (the photo is the button).
                    Semantics(
                      header: true,
                      child: GestureDetector(
                        key: V3ProfilePage.nameKey,
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: _editProfile,
                        child: Text(
                          header.viewer.name,
                          style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                        ),
                      ),
                    ),
                    const SizedBox(height: V3Space.xxs),
                    V3InlineMonoText(
                      key: V3ProfilePage.sinceKey,
                      text: since,
                      proseStyle: V3Text.secondary.copyWith(
                        color: V3Colors.graphite,
                      ),
                      monoStyle: V3Text.monoRow.copyWith(
                        fontWeight: FontWeight.w400,
                        color: V3Colors.graphite,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _section(2, 'Cove', [
          _row(
            V3ProfileRow.home,
            // Before a partner joins: "Invite your partner" (V3.20e).
            // V3.21g: joined with no name yet, "your partner" (PROPOSED).
            title: !hasPartner
                ? 'Invite your partner'
                : 'You and ${partnerWord ?? 'your partner'}',
            line: 'Invite by link or QR',
            icon: V3IconKey.home,
          ),
          _row(
            V3ProfileRow.privacy,
            title: 'Privacy',
            line: 'What ${partnerWord ?? 'your partner'} sees, document by document',
            icon: V3IconKey.shield,
          ),
          _row(
            V3ProfileRow.reminders,
            title: 'Reminders',
            line: quietHoursLine(quiet),
            icon: V3IconKey.bell,
            last: true,
          ),
        ]),
        _section(3, 'Money and time', [
          _row(
            V3ProfileRow.categories,
            title: 'Categories',
            line: 'For spends and bills',
            icon: V3IconKey.tag,
          ),
          _row(
            V3ProfileRow.month,
            title: 'Month',
            line: 'Starts on the 1st',
            icon: V3IconKey.calendar,
            last: true,
          ),
        ]),
        _section(4, 'Settings', [
          _row(
            V3ProfileRow.moreSettings,
            title: 'More settings',
            line: 'Notifications, devices, backup, about',
            icon: V3IconKey.settings,
            last: true,
          ),
        ]),
        Semantics(
          sortKey: const OrdinalSortKey(5),
          container: true,
          explicitChildNodes: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const V3Section(label: 'Your data'),
              _row(
                V3ProfileRow.export,
                title: 'Export',
                line: 'Spends, bills and documents, as a file',
                icon: V3IconKey.download,
              ),
              _row(
                V3ProfileRow.signOut,
                title: 'Sign out',
                line: !hasPartner
                    ? 'Signs out of your account on this phone'
                    : 'Your Cove stays on ${partnerWord ?? 'your partner'}’s phone',
                icon: V3IconKey.user,
                last: home == null,
              ),
              if (home != null)
                _row(
                  V3ProfileRow.leaveHome,
                  title: 'Leave this Cove',
                  // PROPOSED (V3.20e): no home name with no partner (41).
                  line: !hasPartner
                      ? 'Removes the key and access to this Cove on this phone'
                      : 'Stop sharing with ${partnerWord ?? 'your partner'}',
                  icon: V3IconKey.home,
                  last: true,
                ),
              const SizedBox(height: V3Space.md),
              Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  button: true,
                  label: 'Delete everything',
                  excludeSemantics: true,
                  onTap: () => _open(V3ProfileRow.deleteEverything),
                  child: GestureDetector(
                    key: V3ProfilePage.rowKey(V3ProfileRow.deleteEverything),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _open(V3ProfileRow.deleteEverything),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: V3Size.minTapTarget,
                        minHeight: V3Size.minTapTarget + V3Space.xs,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: 1,
                        // Phase 13's rule: a bin on every Delete link.
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            V3Icons.of(
                              V3IconKey.trash,
                              size: V3Size.deleteLinkIcon,
                              color: V3Colors.burnt,
                              excludeFromSemantics: true,
                            ),
                            const SizedBox(width: V3Size.deleteLinkGap),
                            Flexible(
                              child: Text(
                                'Delete everything',
                                style: V3Text.secondary.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: V3Colors.burnt,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: V3Space.sm),
            ],
          ),
        ),
        Semantics(
          sortKey: const OrdinalSortKey(6),
          container: true,
          child: Text(
            kV3ProfileFootLine,
            key: V3ProfilePage.footKey,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ),
      ],
    );

    return V3Scaffold(
      key: V3ProfilePage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context) - V3Space.gridGap,
      headerGap: V3Space.lg,
      bottomBar: bottomBar,
      header: head,
      body: body,
    );
  }
}

/// The 72 photo in a `r14` square (486:11950); the initial on mist when
/// there is no photo.
class V3ProfilePhoto extends StatelessWidget {
  static const double size = 72.0;

  /// Edit profile's photo (prototype `pf-big`, 96).
  static const double bigSize = 96.0;

  /// The white pencil badge (change 37, prototype `.pf-pen`): a 24 circle,
  /// a 14 pencil.
  static const double pencilBadge = 24.0;
  static const double pencilIcon = 14.0;
  static const ValueKey<String> pencilKey = ValueKey('v3_profile_pencil');

  final V3AvatarPerson person;
  final double dimension;
  final bool showPencil;

  const V3ProfilePhoto({
    super.key,
    required this.person,
    this.dimension = size,
    this.showPencil = false,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: V3Colors.mist,
      child: Center(
        child: Text(
          person.initial,
          style: V3Text.headline.copyWith(color: V3Colors.ink),
        ),
      ),
    );
    final img = person.resolvedImage;
    final content = img == null
        ? fallback
        : ColorFiltered(
            colorFilter: kV3GrayscalePhotoFilter,
            child: Image(
              image: img,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              errorBuilder: (_, _, _) => fallback,
            ),
          );
    final photo = SizedBox.square(
      dimension: dimension,
      child: CoveShape.clip(
        V3Radius.card,
        content,
        smoothing: V3Radius.smoothing,
      ),
    );
    return Semantics(
      image: true,
      label: 'Your photo',
      excludeSemantics: true,
      child: !showPencil
          ? photo
          : SizedBox.square(
              dimension: dimension,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  photo,
                  Positioned(
                    right: V3Space.xxs,
                    bottom: V3Space.xxs,
                    child: Container(
                      key: pencilKey,
                      width: pencilBadge,
                      height: pencilBadge,
                      decoration: const BoxDecoration(
                        color: V3Colors.paper,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: V3Icons.of(
                        V3IconKey.edit,
                        size: pencilIcon,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
