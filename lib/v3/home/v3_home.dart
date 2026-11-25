import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/profile/user_profile_controller.dart';
import '../../sync/providers/active_home_provider.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';

/// Cove v3 Home page (`486:11462` `Cove · Home`).
///
/// In `V3.1a`, renders the `V3Scaffold` canvas and live household header
/// (`V3AvatarStack` + uppercase member names from profile providers + settings
/// gear opening [ProfileScreen]) with an empty body slot; the headline, widget
/// grid, Edit Home, and state cards arrive in `V3.1b`–`V3.1f`.
class V3Home extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_home_page');
  static const ValueKey<String> settingsButtonKey =
      ValueKey<String>('v3_home_settings_button');

  /// Half of the vertical difference between the `48dp` accessible tap target
  /// and the `28dp` avatar row (`10dp`), keeping the visual row top at `64dp`
  /// and the headline gap at `16dp` (`486:11462`).
  static const double _kHeaderTapOverhang =
      (V3Size.minTapTarget - V3Size.avatar) / 2;

  final VoidCallback? onOpenSettings;
  final ScrollController? scrollController;

  const V3Home({
    super.key,
    this.onOpenSettings,
    this.scrollController,
  });

  static String _resolveUserName(
    UserProfileState profile,
    CoveUser? authUser,
  ) {
    final custom = profile.displayName.trim();
    if (custom.isNotEmpty) return custom;
    final fromAuth = authUser?.displayName?.trim();
    if (fromAuth != null && fromAuth.isNotEmpty) return fromAuth;
    return 'You';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userProfile = ref.watch(userProfileProvider);
    final authUser = ref.watch(authProvider).value;
    final hasPartner = ref.watch(activeHomeHasPartnerProvider);
    final partnerProfile = ref.watch(partnerProfileProvider);

    final myName = _resolveUserName(userProfile, authUser);
    final rawPartnerName = partnerProfile.displayName.trim();
    final showPartner = hasPartner && rawPartnerName.isNotEmpty;

    final people = <V3AvatarPerson>[
      V3AvatarPerson(
        name: myName,
        avatarUrl: userProfile.avatarUrl,
      ),
      if (showPartner)
        V3AvatarPerson(
          name: rawPartnerName,
          avatarUrl: partnerProfile.avatarUrl,
        ),
    ];

    final namesLabel =
        showPartner ? '$myName & $rawPartnerName' : myName;

    void handleOpenSettings() {
      if (onOpenSettings != null) {
        onOpenSettings!();
        return;
      }
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const ProfileScreen(),
        ),
      );
    }

    return V3Scaffold(
      key: pageKey,
      controller: scrollController,
      topPadding: V3Scaffold.topPaddingFor(context) - _kHeaderTapOverhang,
      headerGap: V3Space.md - _kHeaderTapOverhang,
      header: SizedBox(
        height: V3Size.minTapTarget,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3AvatarStack(
                    size: V3AvatarSize.s28,
                    people: people,
                  ),
                  const SizedBox(width: V3Space.sheetTopPadding),
                  Flexible(
                    child: Text(
                      namesLabel.toUpperCase(),
                      style: V3Text.widgetCaps.copyWith(
                        color: V3Colors.graphite,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: V3Space.sm),
            _V3HomeSettingsButton(
              key: settingsButtonKey,
              onTap: handleOpenSettings,
            ),
          ],
        ),
      ),
      body: const SizedBox.shrink(),
    );
  }
}

class _V3HomeSettingsButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3HomeSettingsButton({
    super.key,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Settings',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: SizedBox(
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: Align(
              alignment: Alignment.centerRight,
              child: V3Icons.of(
                V3IconKey.settings,
                size: V3Size.navIcon,
                color: V3Colors.graphite,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
