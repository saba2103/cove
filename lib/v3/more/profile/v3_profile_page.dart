import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../features/activity/activity_screen.dart';
import '../../../features/changelog/changelog_models.dart';
import '../../../features/changelog/changelog_screen.dart';
import '../../../features/home/about_cove_screen.dart';
import '../../home/v3_home_actions.dart' show openV3PairingInvite;
import '../../../features/home/home_switcher_sheet.dart';
import '../../../features/notifications/notification_controller.dart';
import '../../../features/notifications/quiet_hours.dart';
import '../../../features/profile/currency_selector_sheet.dart';
import '../../../features/profile/preferences_controller.dart';
import '../../../features/roadmap/roadmap_screen.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../documents/v3_documents_common.dart';
import '../../home/v3_home_data.dart';
import '../../shell/v3_nav.dart';
import '../../spends/v3_budget_setup_sheet.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../export/v3_export_sheet.dart';
import 'v3_categories_page.dart';
import 'v3_old_cove_switch.dart';
import 'v3_profile_pages.dart';
import 'v3_profile_sheets.dart';

/// Every row on Profile and settings. The frame's rows first, then the v2
/// settings the frame does not have (NO-FRAME, flagged in `V3.8i`).
enum V3ProfileRow {
  // You
  profile,
  reminders,
  // Home
  home,
  privacy,
  pairPhone,
  switchHome,
  activity,
  // Money and time
  categories,
  month,
  // Your data
  export,
  backup,
  deleteEverything,
  // More settings
  notifications,
  currency,
  about,
  roadmap,
  howPrivate,
  signOut,
  leaveHome,
}

/// Rows built without a frame (`V3.8i` item 3 and item 6).
const Set<V3ProfileRow> kV3ProfileUnframedRows = {
  V3ProfileRow.pairPhone,
  V3ProfileRow.switchHome,
  V3ProfileRow.activity,
  V3ProfileRow.backup,
  V3ProfileRow.notifications,
  V3ProfileRow.currency,
  V3ProfileRow.about,
  V3ProfileRow.roadmap,
  V3ProfileRow.howPrivate,
};

/// The foot line (486:11950).
const String kV3ProfileFootLine =
    'You add everything yourself. Cove never reads your bank, SMS or email.';

/// "At home with Ancy since Jun 2026" (the frame's older word is replaced by
/// "home", decision 8). "At home since Jun 2026" with no partner
/// (NO-FRAME wording).
String v3ProfileSinceLine({String? partnerName, DateTime? since}) {
  final who = (partnerName == null || partnerName.trim().isEmpty)
      ? 'At home'
      : 'At home with ${partnerName.trim()}';
  if (since == null) return who;
  return '$who since ${DateFormat('MMM yyyy').format(since)}';
}

/// "v3" from `3.0.0` ("v3-beta.3" from `3.0.0-beta.3`), as
/// `tool/check_version.dart` derives it.
String v3DisplayVersion([String semver = kCoveCurrentAppVersion]) =>
    semver.contains('-')
        ? 'v${semver.replaceFirst('.0.0-', '-').replaceFirst('.0-', '-')}'
        : 'v${semver.replaceFirst(RegExp(r'(\.0){1,2}$'), '')}';

/// Cove v3 **Profile and settings** (`V3.8i`, Figma `486:11950`).
///
/// The head (photo, name, since when), then the frame's sections: You, Home,
/// Money and time, Your data, then "More settings" for the v2 settings the
/// frame has no row for, and the foot line. Light only: no theme choice.
class V3ProfilePage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/more/profile';
  static const ValueKey<String> pageKey = ValueKey('v3_profile_page');
  static const ValueKey<String> photoKey = ValueKey('v3_profile_photo');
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

  Future<void> _push(Widget page, {String? name}) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          settings: RouteSettings(name: name),
          builder: (_) => page,
        ),
      );

  void _open(V3ProfileRow row) {
    final nav = widget.onSelectNavPlace;
    final Future<void> f = switch (row) {
      V3ProfileRow.profile => V3EditProfileSheet.show(context),
      V3ProfileRow.reminders => _push(
        V3RemindersPage(onSelectNavPlace: nav),
      ),
      // V3.20b: the invite row opens the one Invite your partner page.
      V3ProfileRow.home => openV3PairingInvite(context, ref),
      V3ProfileRow.privacy => _push(V3PrivacyPage(onSelectNavPlace: nav)),
      V3ProfileRow.pairPhone => openV3PairNewPhoneSheet(context, ref),
      V3ProfileRow.switchHome => HomeSwitcherSheet.show(context),
      V3ProfileRow.activity => _push(const ActivityScreen()),
      V3ProfileRow.categories => V3CategoriesPage.push(
        context,
        onSelectNavPlace: nav,
      ),
      V3ProfileRow.month => V3BudgetSetupSheet.show(context: context),
      V3ProfileRow.export => V3ExportSheet.show(context),
      V3ProfileRow.backup => _push(V3BackupPage(onSelectNavPlace: nav)),
      V3ProfileRow.deleteEverything => V3DeleteEverythingSheet.show(context),
      V3ProfileRow.notifications => _push(
        V3NotificationsPage(onSelectNavPlace: nav),
      ),
      V3ProfileRow.currency => CurrencySelectorSheet.show(context),
      // `V3.10g`: its own toast host, so the tap counter always shows.
      V3ProfileRow.about => _push(
        V3ToastHost(
          aboveNavBar: widget.hasBottomNav,
          child: ChangelogScreen(onVersionTap: V3OldCoveSwitch().tap),
        ),
      ),
      V3ProfileRow.roadmap => _push(const RoadmapScreen()),
      V3ProfileRow.howPrivate => _push(const AboutCoveScreen()),
      V3ProfileRow.signOut => V3SignOutSheet.show(context, ref),
      V3ProfileRow.leaveHome => V3LeaveHomeSheet.show(context, ref),
    };
    unawaited(f);
  }

  Widget _row(
    V3ProfileRow row, {
    required String title,
    String? line,
    required V3IconKey icon,
    bool last = false,
  }) {
    return V3Row(
      key: V3ProfilePage.rowKey(row),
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
      onTap: () => _open(row),
    );
  }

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

  Widget _buildPage(BuildContext context) {
    final header = ref.watch(v3HomeHeaderProvider);
    final home = ref.watch(activeHomeProvider).value;
    final homes = ref.watch(userHomesProvider).value ?? const [];
    final quiet = ref.watch(quietHoursProvider);
    final prefs = ref.watch(notificationPreferencesProvider);
    final currency = ref.watch(currencyPreferenceProvider);
    final partner = header.partner?.name;
    final partnerWord = (partner == null || partner.trim().isEmpty)
        ? null
        : partner.trim();

    final notifOn = [
      !prefs.muteLists,
      !prefs.muteExpenses,
      !prefs.muteSubscriptions,
      !prefs.muteHabits,
      !prefs.muteCalendar,
    ].where((on) => on).length;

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
              V3ProfilePhoto(key: V3ProfilePage.photoKey, person: header.viewer),
              const SizedBox(width: V3Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        header.viewer.name,
                        style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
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
        _section(2, 'You', [
          _row(
            V3ProfileRow.profile,
            title: 'Your profile',
            line: 'Name, photo, phone',
            icon: V3IconKey.user,
          ),
          _row(
            V3ProfileRow.reminders,
            title: 'Reminders',
            line: quietHoursLine(quiet),
            icon: V3IconKey.bell,
            last: true,
          ),
        ]),
        _section(3, 'Home', [
          _row(
            V3ProfileRow.home,
            title: 'Home',
            // d27 (V3.10h): the link is built, so the frame's words are true.
            line: partnerWord == null
                ? 'Invite by link or QR'
                : 'You and $partnerWord · invite by link or QR',
            icon: V3IconKey.home,
          ),
          _row(
            V3ProfileRow.privacy,
            title: 'Privacy',
            line: 'What ${partnerWord ?? 'your partner'} sees, paper by paper',
            icon: V3IconKey.shield,
          ),
          _row(
            V3ProfileRow.pairPhone,
            title: 'Pair a new phone',
            line: 'Both phones hold a key',
            icon: V3IconKey.lock,
          ),
          if (homes.length > 1)
            _row(
              V3ProfileRow.switchHome,
              title: 'Switch home',
              line: '${homes.length} homes connected',
              icon: V3IconKey.refresh,
            ),
          _row(
            V3ProfileRow.activity,
            title: 'Activity',
            icon: V3IconKey.clock,
            last: true,
          ),
        ]),
        _section(4, 'Money and time', [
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
                  line: 'Spends, bills and papers, as a file',
                  icon: V3IconKey.download,
                ),
              _row(
                V3ProfileRow.backup,
                title: 'Backup and restore',
                line: kIsWeb
                    ? 'Available in the Cove Android app'
                    : 'End-to-end encrypted',
                icon: V3IconKey.savings,
              ),
              // Change 49 (Profile 692:13181): Sign out and Leave this Cove
              // sit in Your data, above Delete everything.
              _row(
                V3ProfileRow.signOut,
                title: 'Sign out',
                line: partnerWord == null
                    ? 'Signs out of your account on this phone'
                    : 'Your Cove stays on $partnerWord’s phone',
                icon: V3IconKey.user,
                last: home == null,
              ),
              if (home != null)
                _row(
                  V3ProfileRow.leaveHome,
                  title: 'Leave this Cove',
                  line: partnerWord == null
                      ? 'Removes the key and access to ${home.name} on this phone'
                      : 'Stop sharing with $partnerWord',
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
              const SizedBox(height: V3Space.lg),
            ],
          ),
        ),
        _section(6, 'More settings', [
          _row(
            V3ProfileRow.notifications,
            title: 'Notifications',
            line: '$notifOn of 5 on',
            icon: V3IconKey.bell,
          ),
          _row(
            V3ProfileRow.currency,
            title: 'Currency',
            line: '${currency.symbol} ${currency.code}',
            icon: V3IconKey.money,
          ),
          _row(
            V3ProfileRow.about,
            title: 'About Cove',
            line: "${v3DisplayVersion()} · What's fresh",
            icon: V3IconKey.note,
          ),
          _row(
            V3ProfileRow.roadmap,
            title: 'Roadmap and wishlist',
            icon: V3IconKey.flag,
          ),
          _row(
            V3ProfileRow.howPrivate,
            title: 'How Cove keeps this private',
            line: 'One page, plain words',
            icon: V3IconKey.shield,
            last: true,
          ),
        ]),
        Semantics(
          sortKey: const OrdinalSortKey(7),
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
  final V3AvatarPerson person;
  final double dimension;

  const V3ProfilePhoto({
    super.key,
    required this.person,
    this.dimension = size,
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
    return Semantics(
      image: true,
      label: 'Your photo',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: dimension,
        child: CoveShape.clip(
          V3Radius.card,
          content,
          smoothing: V3Radius.smoothing,
        ),
      ),
    );
  }
}
