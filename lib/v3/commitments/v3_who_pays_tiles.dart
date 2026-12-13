import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../money/money_maths.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../view/v3_view.dart';
import '../widgets/v3_avatar_stack.dart';
import 'commitment_backfill.dart' show CommitmentWhoPays;
import 'commitment_data.dart';
import 'commitment_providers.dart';
import '../view/partner_words.dart';

/// Both, half each (`V3.15c`): the viewer's half rounds down to the paisa and
/// the other person's takes the rest, so the two always add up to the bill.
({int viewerPaise, int otherPaise}) splitHalfEachPaise(int totalPaise) {
  final viewer = totalPaise ~/ 2;
  return (viewerPaise: viewer, otherPaise: totalPaise - viewer);
}

/// [splitHalfEachPaise] in rupees.
({double viewer, double other}) splitHalfEach(double amount) {
  final s = splitHalfEachPaise(moneyAmountInPaise(amount));
  return (
    viewer: paiseToRupees(s.viewerPaise),
    other: paiseToRupees(s.otherPaise),
  );
}

/// The line under the You or Ancy tile (change 15), from the phone's side.
String whoPaysOneLine(CommitmentWhoPays who, String partnerName) =>
    who == CommitmentWhoPays.ancy
    ? 'It’s on ${partnerMidSentence(partnerName)}. You see it too.'
    : 'It’s on you. $partnerName sees it too.';

/// The quiet line on the Edit form of a row saved with a custom split
/// (PROPOSED 1 of Phase 15). [split] is from the viewer's side.
String whoPaysLegacySplitLine(
  CommitmentCustomSplit split, {
  String currencySymbol = '₹',
}) =>
    'Saved with $currencySymbol${formatCoveAmount(split.youAmount)} and '
    '$currencySymbol${formatCoveAmount(split.ancyAmount)}. '
    'Saving makes it half each.';

/// Keys of the Who pays section.
abstract final class V3WhoPaysKeys {
  static const ValueKey<String> section = ValueKey<String>('v3_who_pays');
  static ValueKey<String> tile(CommitmentWhoPays who) =>
      ValueKey<String>('v3_who_pays_tile_${who.name}');
  static const ValueKey<String> line = ValueKey<String>('v3_who_pays_line');
  static const ValueKey<String> strip = ValueKey<String>('v3_who_pays_strip');
  static const ValueKey<String> amounts = ValueKey<String>(
    'v3_who_pays_amounts',
  );
  static const ValueKey<String> legacyLine = ValueKey<String>(
    'v3_who_pays_legacy_line',
  );
  static ValueKey<String> rowPhotos(String id) =>
      ValueKey<String>('v3_row_who_$id');
}

/// WHO PAYS on the Add and Edit forms of a bill, a subscription, a yearly
/// bill and a loan (change 15, Figma 692:19633, 692:20156, 692:25717):
/// three photo tiles, You · Ancy · Both, and the line(s) under them.
/// [value] and [legacySplit] are from the viewer's side. The form shows it
/// only when the home has a partner.
class V3WhoPaysSection extends ConsumerWidget {
  final CommitmentWhoPays value;
  final ValueChanged<CommitmentWhoPays> onChanged;
  final String partnerName;
  final double? amount;
  final String currencySymbol;

  /// A split saved before 50-50 (from the viewer's side): kept until saved.
  final CommitmentCustomSplit? legacySplit;

  const V3WhoPaysSection({
    super.key = V3WhoPaysKeys.section,
    required this.value,
    required this.onChanged,
    required this.partnerName,
    this.amount,
    this.currencySymbol = '₹',
    this.legacySplit,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final header = ref.watch(v3HomeHeaderProvider);
    final viewer = header.viewer;
    final partner =
        header.partner ??
        V3AvatarPerson(name: partnerOrYourPartner(partnerName));
    final note = V3Text.secondary.copyWith(color: V3Colors.graphite);

    final children = <Widget>[
      Text(
        'WHO PAYS',
        style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
      ),
      const SizedBox(height: V3Space.sm),
      V3WhoTiles(
        value: value,
        onChanged: onChanged,
        viewer: viewer,
        partner: partner,
        partnerName: partnerName,
        semanticLabel: 'Who pays',
        tileKey: V3WhoPaysKeys.tile,
      ),
    ];

    if (value != CommitmentWhoPays.both) {
      children.addAll([
        const SizedBox(height: V3Space.sm),
        Text(
          whoPaysOneLine(value, partnerName),
          key: V3WhoPaysKeys.line,
          style: note,
        ),
      ]);
    } else {
      final a = amount;
      final hasAmount = a != null && a.isFinite && a > 0;
      final split = hasAmount ? splitHalfEach(a) : null;
      final mono = V3Text.monoRow.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.ink,
      );
      final label = V3Text.secondary.copyWith(color: V3Colors.graphite);
      String fig(double? v) =>
          v == null ? '50%' : '$currencySymbol${formatCoveAmount(v)}';
      children.addAll([
        const SizedBox(height: V3Space.cardPadding),
        SizedBox(
          key: V3WhoPaysKeys.strip,
          height: V3Size.whoPaysStrip,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _StripPart(color: V3Colors.ink)),
              const SizedBox(width: V3Space.xxs),
              Expanded(child: _StripPart(color: V3Colors.mid)),
            ],
          ),
        ),
        const SizedBox(height: V3Space.sm),
        Semantics(
          key: V3WhoPaysKeys.amounts,
          container: true,
          label:
              'You ${fig(split?.viewer)}, ${partnerMidSentence(partnerName)} ${fig(split?.other)}',
          excludeSemantics: true,
          child: Row(
            children: [
              V3AvatarStack(people: [viewer], size: V3AvatarSize.s18),
              const SizedBox(width: V3Space.navPadding),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: 'You ', style: label),
                      TextSpan(text: fig(split?.viewer), style: mono),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: fig(split?.other), style: mono),
                      TextSpan(text: ' $partnerName', style: label),
                    ],
                  ),
                  textAlign: TextAlign.right,
                ),
              ),
              const SizedBox(width: V3Space.navPadding),
              V3AvatarStack(people: [partner], size: V3AvatarSize.s18),
            ],
          ),
        ),
        const SizedBox(height: V3Space.sm),
        Text(
          'Half each, the same for both of you.',
          key: V3WhoPaysKeys.line,
          style: note,
        ),
        if (legacySplit != null) ...[
          const SizedBox(height: V3Space.xs),
          // NO-FRAME: the quiet line on a bill or loan saved with a custom
          // split (PROPOSED 1 of Phase 15).
          V3InlineMonoText(
            key: V3WhoPaysKeys.legacyLine,
            text: whoPaysLegacySplitLine(
              legacySplit!,
              currencySymbol: currencySymbol,
            ),
            proseStyle: note,
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ],
      ]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}

/// The three photo tiles, You · Ancy · Both (`V3.15c`), on their own so Who
/// pays and Who put it in (`V3.15h`) share them. [value] is from the viewer's
/// side.
class V3WhoTiles extends StatelessWidget {
  final CommitmentWhoPays value;
  final ValueChanged<CommitmentWhoPays> onChanged;
  final V3AvatarPerson viewer;
  final V3AvatarPerson partner;
  final String partnerName;
  final String semanticLabel;
  final ValueKey<String> Function(CommitmentWhoPays who) tileKey;

  const V3WhoTiles({
    super.key,
    required this.value,
    required this.onChanged,
    required this.viewer,
    required this.partner,
    required this.partnerName,
    required this.semanticLabel,
    required this.tileKey,
  });

  @override
  Widget build(BuildContext context) {
    final tiles = [
      (CommitmentWhoPays.you, 'You', [viewer]),
      (CommitmentWhoPays.ancy, partnerName, [partner]),
      (CommitmentWhoPays.both, 'Both', [viewer, partner]),
    ];
    final labelStyle = V3Text.pill.copyWith(color: V3Colors.ink);
    final scaler = MediaQuery.textScalerOf(context);
    return Semantics(
      label: semanticLabel,
      container: true,
      explicitChildNodes: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // When one name does not fit beside its photos (320 wide, or
          // large text), every tile puts its name under its photos, so
          // the three stay alike and the row grows.
          final tileWidth =
              (constraints.maxWidth - V3Space.sm * 2) / tiles.length;
          final stacked = tiles.any(
            (t) =>
                _inlineWidth(t.$2, t.$3.length, labelStyle, scaler) >
                tileWidth,
          );
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < tiles.length; i++) ...[
                  if (i > 0) const SizedBox(width: V3Space.sm),
                  Expanded(
                    child: _WhoPaysTile(
                      key: tileKey(tiles[i].$1),
                      label: tiles[i].$2,
                      people: tiles[i].$3,
                      selected: value == tiles[i].$1,
                      stacked: stacked,
                      onTap: () => onChanged(tiles[i].$1),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The width a tile needs to hold its photos and name on one line.
double _inlineWidth(
  String label,
  int photos,
  TextStyle style,
  TextScaler scaler,
) {
  final painter = TextPainter(
    text: TextSpan(text: label, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final d = V3AvatarSize.s28.diameter;
  final photosWidth = photos == 1 ? d : d * 2 - V3Space.navPadding;
  final width =
      V3Space.sheetTopPadding * 2 + photosWidth + V3Space.sm + painter.width;
  painter.dispose();
  return width;
}

class _StripPart extends StatelessWidget {
  final Color color;
  const _StripPart({required this.color});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: CoveShape.decoration(V3Radius.pill, color: color),
  );
}

class _WhoPaysTile extends StatelessWidget {
  final String label;
  final List<V3AvatarPerson> people;
  final bool selected;
  final bool stacked;
  final VoidCallback onTap;

  const _WhoPaysTile({
    super.key,
    required this.label,
    required this.people,
    required this.selected,
    required this.stacked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fill = selected ? V3Colors.paper : V3Colors.bg;
    final photos = V3AvatarStack(
      people: people,
      size: V3AvatarSize.s28,
      ringColor: fill,
    );
    final name = Text(label, style: V3Text.pill.copyWith(color: V3Colors.ink));
    final shape = CoveShape.border(
      V3Radius.sheet,
      smoothing: V3Radius.smoothing,
      side: selected
          ? const BorderSide(color: V3Colors.ink, width: V3Size.iconStroke)
          : const BorderSide(color: V3Colors.line, width: V3Size.hairline),
    );
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? V3Colors.paper : Colors.transparent,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: V3Size.buttonCompactHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: V3Space.sheetTopPadding,
                vertical: V3Space.xs,
              ),
              child: stacked
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        photos,
                        const SizedBox(height: V3Space.xxs),
                        Text(
                          name.data!,
                          style: name.style,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        photos,
                        const SizedBox(width: V3Space.sm),
                        Expanded(child: name),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Who pays a row, as photos left of its amount (change 15): in the Together
/// view only, and only in a home with a partner.
@immutable
class V3RowWho {
  final List<V3AvatarPerson> people;

  /// "Who pays, Ancy": the row's spoken label carries the name.
  final String spoken;

  const V3RowWho({required this.people, required this.spoken});
}

/// Pure: the photos a row shows, or null in a person's view (the page is
/// already one person's) or without a partner. [who] is from the viewer's
/// side.
V3RowWho? rowWhoFor({
  required V3View view,
  required bool hasPartner,
  required CommitmentWhoPays who,
  required V3AvatarPerson viewer,
  required V3AvatarPerson? partner,
}) {
  // NO-FRAME: the row's spoken label "Who pays, <name>" (V3.15c).
  if (view != V3View.together || !hasPartner || partner == null) return null;
  return switch (who) {
    CommitmentWhoPays.you => V3RowWho(
      people: [viewer],
      spoken: 'Who pays, You',
    ),
    CommitmentWhoPays.ancy => V3RowWho(
      people: [partner],
      spoken: 'Who pays, ${partner.name}',
    ),
    CommitmentWhoPays.both => V3RowWho(
      people: [viewer, partner],
      spoken: 'Who pays, Both',
    ),
  };
}

/// [rowWhoFor] for a row whose [householdWho] is the household reading
/// (`you` = the home creator, `resolveEffectiveWhoPays`).
V3RowWho? watchRowWho(WidgetRef ref, CommitmentWhoPays householdWho) {
  final header = ref.watch(v3HomeHeaderProvider);
  return rowWhoFor(
    view: ref.watch(v3ViewProvider),
    hasPartner:
        ref.watch(activeHomeHasPartnerProvider) || header.partner != null,
    who: whoPaysForViewerRole(
      householdWho,
      ref.watch(v3ViewerCommitmentRoleProvider),
    ),
    viewer: header.viewer,
    partner: header.partner,
  );
}

/// A row's amount with who pays as photos (20) on its left.
class V3RowWhoAmount extends StatelessWidget {
  final V3RowWho? who;
  final Widget amount;
  final Key? photosKey;

  const V3RowWhoAmount({
    super.key,
    required this.who,
    required this.amount,
    this.photosKey,
  });

  @override
  Widget build(BuildContext context) {
    final w = who;
    if (w == null) return amount;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        V3AvatarStack(key: photosKey, people: w.people, size: V3AvatarSize.s20),
        const SizedBox(width: V3Space.sheetTopPadding),
        amount,
      ],
    );
  }
}
