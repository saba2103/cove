import 'package:flutter/material.dart';

import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/user_profile_controller.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// Supported diameters for [V3AvatarStack]: `24dp` ([V3Size.avatarSmall]) and
/// `32dp` ([V3Size.avatarMedium]).
enum V3AvatarSize {
  s24(V3Size.avatarSmall),
  s32(V3Size.avatarMedium);

  final double diameter;
  const V3AvatarSize(this.diameter);
}

/// Identity descriptor for one person in a [V3AvatarStack].
///
/// Profile photos in Cove live on [UserProfileState.avatarUrl]
/// (`lib/features/profile/user_profile_controller.dart`) and
/// [PartnerProfileState.avatarUrl] (`lib/features/profile/partner_profile_controller.dart`).
/// When neither [imageProvider] nor a non-empty [avatarUrl] is present (or if
/// loading fails offline), [V3AvatarStack] renders the person's uppercase initial.
@immutable
class V3AvatarPerson {
  final String name;
  final String? avatarUrl;
  final ImageProvider? imageProvider;

  const V3AvatarPerson({
    required this.name,
    this.avatarUrl,
    this.imageProvider,
  });

  factory V3AvatarPerson.fromUserProfile(UserProfileState profile) {
    return V3AvatarPerson(
      name: profile.displayName,
      avatarUrl: profile.avatarUrl,
    );
  }

  factory V3AvatarPerson.fromPartnerProfile(PartnerProfileState profile) {
    return V3AvatarPerson(
      name: profile.displayName,
      avatarUrl: profile.avatarUrl,
    );
  }

  String get initial {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  ImageProvider? get resolvedImage {
    if (imageProvider != null) return imageProvider;
    final url = avatarUrl?.trim();
    if (url == null || url.isEmpty) return null;
    return NetworkImage(url);
  }
}

/// Renders one or two overlapping circular photo avatars (`24dp` or `32dp`)
/// with crisp initials fallback.
///
/// When [onTap] is provided, expands its hit target to at least `48×48dp`
/// ([V3Size.minTapTarget]) and exposes `Semantics(button: true)`.
class V3AvatarStack extends StatelessWidget {
  final List<V3AvatarPerson> people;
  final V3AvatarSize size;
  final Color ringColor;
  final VoidCallback? onTap;
  final String? semanticLabel;

  const V3AvatarStack({
    super.key,
    required this.people,
    this.size = V3AvatarSize.s32,
    this.ringColor = V3Colors.bg,
    this.onTap,
    this.semanticLabel,
  });

  String get _defaultSemanticsLabel {
    if (people.length == 1) return people.first.name;
    return '${people[0].name} and ${people[1].name}';
  }

  @override
  Widget build(BuildContext context) {
    assert(
      people.isNotEmpty && people.length <= 2,
      'V3AvatarStack displays one or two people.',
    );
    final d = size.diameter;
    final overlap = V3Space.navPadding;
    final totalWidth = people.length == 1 ? d : d * 2 - overlap;

    final stack = SizedBox(
      width: totalWidth,
      height: d,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 0,
            child: _SingleAvatarCircle(
              person: people[0],
              diameter: d,
              fallbackFill: V3Colors.ink,
              ringColor: null,
            ),
          ),
          if (people.length == 2)
            Positioned(
              left: d - overlap,
              top: 0,
              child: _SingleAvatarCircle(
                person: people[1],
                diameter: d,
                fallbackFill: V3Colors.graphite,
                ringColor: ringColor,
              ),
            ),
        ],
      ),
    );

    if (onTap == null) {
      return Semantics(
        label: semanticLabel ?? _defaultSemanticsLabel,
        excludeSemantics: true,
        child: stack,
      );
    }

    return Semantics(
      button: true,
      enabled: true,
      onTap: onTap,
      label: semanticLabel ?? _defaultSemanticsLabel,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: V3Size.minTapTarget,
            minHeight: V3Size.minTapTarget,
          ),
          child: Center(
            widthFactor: 1.0,
            heightFactor: 1.0,
            child: stack,
          ),
        ),
      ),
    );
  }
}

class _SingleAvatarCircle extends StatelessWidget {
  final V3AvatarPerson person;
  final double diameter;
  final Color fallbackFill;
  final Color? ringColor;

  const _SingleAvatarCircle({
    required this.person,
    required this.diameter,
    required this.fallbackFill,
    required this.ringColor,
  });

  @override
  Widget build(BuildContext context) {
    final textStyle = diameter >= V3Size.avatarMedium
        ? V3Text.small.copyWith(color: V3Colors.paper)
        : V3Text.widgetCaps.copyWith(color: V3Colors.paper, letterSpacing: 0);

    final fallback = ColoredBox(
      color: fallbackFill,
      child: Center(
        child: Text(person.initial, style: textStyle),
      ),
    );

    final img = person.resolvedImage;
    final content = img == null
        ? fallback
        : Image(
            image: img,
            width: diameter,
            height: diameter,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => fallback,
          );

    return Container(
      width: diameter,
      height: diameter,
      decoration: ShapeDecoration(
        shape: CircleBorder(
          side: ringColor == null
              ? BorderSide.none
              : BorderSide(
                  color: ringColor!,
                  width: V3Size.avatarRing,
                ),
        ),
      ),
      child: ClipOval(child: content),
    );
  }
}
