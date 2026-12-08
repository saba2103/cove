import 'package:flutter/material.dart';

import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/user_profile_controller.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// Supported diameters for [V3AvatarStack] measured from Figma:
/// - [s20]: `20dp` ([V3Size.avatarTiny], e.g. `486:11065` Next plan, `486:8452` Spends who paid).
/// - [s24]: `24dp` ([V3Size.avatarSmall], e.g. `486:14091` Edit spend `Whose` chip).
/// - [s28]: `28dp` ([V3Size.avatar], primary `Avatar` component `486:7976`, `Row` `486:7982`, and `Home` header `486:11466`).
/// - [s32]: `32dp` ([V3Size.avatarMedium]).
enum V3AvatarSize {
  /// `18dp`, the photo on a Home Mood widget face (692:12910, `V3.12i`).
  s18(18),
  s20(V3Size.avatarTiny),

  /// `22dp`, a person's photo on a Habits Together row (change 36).
  s22(V3Size.avatarHabitCheck),
  s24(V3Size.avatarSmall),
  s28(V3Size.avatar),
  s32(V3Size.avatarMedium),

  /// `44dp`, the face tiles of the Who pickers (change 61, `V3.14i`).
  s44(V3Size.avatarPicker);

  final double diameter;
  const V3AvatarSize(this.diameter);
}

const ColorFilter kV3GrayscalePhotoFilter = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 1, 0,
]);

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

/// Renders one or two overlapping circular black-and-white photo avatars
/// (`20dp`, `24dp`, `28dp`, or `32dp`) with crisp initials fallback.
///
/// Defaults to `28dp` ([V3AvatarSize.s28]) with `6dp` overlap and a `2dp`
/// [V3Colors.bg] separator ring on the second circle (`486:7976`, `486:11466`).
/// Both photos are the full diameter; the ring is drawn outside the second
/// photo and may paint 2dp past the layout box (V3.12q, Figma `692:12686`).
/// When [onTap] is provided, expands its hit target to at least `48×48dp`
/// ([V3Size.minTapTarget]) and exposes `Semantics(button: true)`.
class V3AvatarStack extends StatelessWidget {
  final List<V3AvatarPerson> people;
  final V3AvatarSize size;
  final double? overlap;
  final Color? ringColor;
  final bool grayscale;
  final VoidCallback? onTap;
  final String? semanticLabel;

  const V3AvatarStack({
    super.key,
    required this.people,
    this.size = V3AvatarSize.s28,
    this.overlap,
    this.ringColor = V3Colors.bg,
    this.grayscale = true,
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
    final effectiveOverlap = overlap ?? V3Space.navPadding;
    final totalWidth = people.length == 1 ? d : d * 2 - effectiveOverlap;
    final ring = ringColor == null ? 0.0 : V3Size.avatarRing;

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
              grayscale: grayscale,
            ),
          ),
          if (people.length == 2)
            // V3.12q: the ring is a band outside the photo, so both photos
            // are the full diameter. It paints over the first photo's edge
            // and past the box (Clip.none); the box itself does not grow.
            Positioned(
              left: d - effectiveOverlap - ring,
              top: -ring,
              child: _SingleAvatarCircle(
                person: people[1],
                diameter: d,
                fallbackFill: V3Colors.graphite,
                ringColor: ringColor,
                grayscale: grayscale,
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
  final bool grayscale;

  const _SingleAvatarCircle({
    required this.person,
    required this.diameter,
    required this.fallbackFill,
    required this.ringColor,
    required this.grayscale,
  });

  @override
  Widget build(BuildContext context) {
    final textStyle = diameter >= V3Size.avatar
        ? V3Text.small.copyWith(color: V3Colors.paper)
        : V3Text.widgetCaps.copyWith(color: V3Colors.paper, letterSpacing: 0);

    final fallback = ColoredBox(
      color: fallbackFill,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(person.initial, style: textStyle),
        ),
      ),
    );

    final img = person.resolvedImage;
    Widget content;
    if (img == null) {
      content = fallback;
    } else {
      final rawImage = Image(
        image: img,
        width: diameter,
        height: diameter,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
      content = grayscale
          ? ColorFiltered(
              colorFilter: kV3GrayscalePhotoFilter,
              child: rawImage,
            )
          : rawImage;
    }

    final photo = SizedBox.square(
      dimension: diameter,
      child: ClipOval(child: content),
    );
    if (ringColor == null) return photo;
    // The ring is a disc one ring-width wider on every side, under the photo.
    return Container(
      width: diameter + V3Size.avatarRing * 2,
      height: diameter + V3Size.avatarRing * 2,
      alignment: Alignment.center,
      decoration: ShapeDecoration(color: ringColor, shape: const CircleBorder()),
      child: photo,
    );
  }
}
