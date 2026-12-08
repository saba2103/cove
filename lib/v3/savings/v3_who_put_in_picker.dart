import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../commitments/commitment_backfill.dart' show CommitmentWhoPays;
import '../commitments/v3_who_pays_tiles.dart' show V3WhoTiles;
import '../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_avatar_stack.dart';
import 'saving_models.dart';
import 'saving_sheet_helpers.dart' show formatSavingAmountForField;
import 'saving_who_put_in.dart';

/// Keys of WHO PUT IT IN.
abstract final class V3WhoPutInKeys {
  static const ValueKey<String> section = ValueKey<String>('v3_who_put_in');
  static ValueKey<String> tile(SavingPutInBy who) =>
      ValueKey<String>('v3_who_put_in_tile_${who.wireValue}');
  static const ValueKey<String> halfEach =
      ValueKey<String>('v3_who_put_in_half_each');
  static const ValueKey<String> setAmounts =
      ValueKey<String>('v3_who_put_in_set_amounts');
  static const ValueKey<String> strip = ValueKey<String>('v3_who_put_in_strip');
  static const ValueKey<String> yoursField =
      ValueKey<String>('v3_who_put_in_yours');
  static const ValueKey<String> yoursTapArea =
      ValueKey<String>('v3_who_put_in_yours_tap');
  static const ValueKey<String> amounts =
      ValueKey<String>('v3_who_put_in_amounts');
  static const ValueKey<String> line = ValueKey<String>('v3_who_put_in_line');
  static const ValueKey<String> tooMuch =
      ValueKey<String>('v3_who_put_in_too_much');
}

SavingPutInBy _fromTile(CommitmentWhoPays w) => switch (w) {
      CommitmentWhoPays.you => SavingPutInBy.you,
      CommitmentWhoPays.ancy => SavingPutInBy.ancy,
      CommitmentWhoPays.both => SavingPutInBy.both,
    };

CommitmentWhoPays _toTile(SavingPutInBy w) => switch (w) {
      SavingPutInBy.you => CommitmentWhoPays.you,
      SavingPutInBy.ancy => CommitmentWhoPays.ancy,
      SavingPutInBy.both => CommitmentWhoPays.both,
    };

/// WHO PUT IT IN on Bring in › one kind and Edit `<kind>` (`V3.15h`, change
/// log 24; Figma 692:32197, 692:31214; prototype `wave6.js` bringIn): the
/// tiles of `V3.15c`, You · Ancy · Both. Both has **Half each · Set
/// amounts**: Set amounts types yours (an underlined field), the other's is
/// the rest. [draft] is from the viewer's side; [totalPaise] is what was put
/// in (null before it is typed). With [allowSetAmounts] off (Edit), Both
/// shows the strip of [shownSplit] without the switch.
class V3WhoPutInPicker extends ConsumerStatefulWidget {
  final V3WhoPutInDraft draft;
  final ValueChanged<V3WhoPutInDraft> onChanged;
  final int? totalPaise;
  final String partnerName;
  final bool allowSetAmounts;

  /// Edit: the holding's split as it stands (viewer, partner), shown under
  /// Both instead of half each.
  final ({int viewerPaise, int partnerPaise})? shownSplit;

  const V3WhoPutInPicker({
    super.key = V3WhoPutInKeys.section,
    required this.draft,
    required this.onChanged,
    required this.totalPaise,
    required this.partnerName,
    this.allowSetAmounts = true,
    this.shownSplit,
  });

  @override
  ConsumerState<V3WhoPutInPicker> createState() => _V3WhoPutInPickerState();
}

class _V3WhoPutInPickerState extends ConsumerState<V3WhoPutInPicker> {
  late final TextEditingController _yours =
      TextEditingController(text: widget.draft.rawYours);
  final FocusNode _yoursFocus = FocusNode();

  @override
  void didUpdateWidget(covariant V3WhoPutInPicker old) {
    super.didUpdateWidget(old);
    if (widget.draft.rawYours != _yours.text && !_yoursFocus.hasFocus) {
      _yours.text = widget.draft.rawYours;
    }
  }

  @override
  void dispose() {
    _yours.dispose();
    _yoursFocus.dispose();
    super.dispose();
  }

  void _pickSplit(V3PutInSplit split) {
    var next = widget.draft.copyWith(split: split);
    final total = widget.totalPaise;
    if (split == V3PutInSplit.setAmounts &&
        next.rawYours.trim().isEmpty &&
        total != null &&
        total > 0) {
      // Starts at half; type over it.
      next = next.copyWith(
        rawYours: formatSavingAmountForField(paiseToSavingRupees(total ~/ 2)),
      );
      _yours.text = next.rawYours;
    }
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final header = ref.watch(v3HomeHeaderProvider);
    final viewer = header.viewer;
    final partner = header.partner ?? V3AvatarPerson(name: widget.partnerName);
    final d = widget.draft;
    final note = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final children = <Widget>[
      Semantics(
        header: true,
        child: Text(
          'WHO PUT IT IN',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
      ),
      const SizedBox(height: V3Space.sm),
      V3WhoTiles(
        value: _toTile(d.who),
        onChanged: (w) => widget.onChanged(d.copyWith(who: _fromTile(w))),
        viewer: viewer,
        partner: partner,
        partnerName: widget.partnerName,
        semanticLabel: 'Who put it in',
        tileKey: (w) => V3WhoPutInKeys.tile(_fromTile(w)),
      ),
    ];

    if (d.who != SavingPutInBy.both) {
      children.addAll([
        const SizedBox(height: V3Space.sm),
        Text(
          whoPutInOneLine(d.who, widget.partnerName),
          key: V3WhoPutInKeys.line,
          style: note,
        ),
      ]);
    } else {
      final total = widget.totalPaise ?? 0;
      final setAmounts = widget.allowSetAmounts && d.isSetAmounts;
      final split = widget.shownSplit ??
          (total > 0
              ? d.splitOf(total)
              : (viewerPaise: 0, partnerPaise: 0));
      final hasSplit = split.viewerPaise + split.partnerPaise > 0;
      final mono = V3Text.monoRow.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.ink,
      );
      final label = V3Text.secondary.copyWith(color: V3Colors.graphite);
      String fig(int paise) =>
          '₹${formatCoveAmount(paiseToSavingRupees(paise))}';
      final tooMuch = total > 0 && widget.allowSetAmounts && d.isTooMuchFor(total);

      if (widget.allowSetAmounts) {
        children.addAll([
          const SizedBox(height: V3Space.sm),
          _SplitSwitch(
            value: d.split,
            onChanged: _pickSplit,
          ),
        ]);
      }
      children.addAll([
        const SizedBox(height: V3Space.sm),
        ExcludeSemantics(
          child: SizedBox(
            key: V3WhoPutInKeys.strip,
            height: V3Size.whoPaysStrip,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: hasSplit ? split.viewerPaise : 1,
                  child: const _StripPart(color: V3Colors.ink),
                ),
                const SizedBox(width: V3Space.xxs),
                Expanded(
                  flex: hasSplit ? split.partnerPaise : 1,
                  child: const _StripPart(color: V3Colors.mid),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        Builder(
          builder: (context) {
            final yours = <Widget>[
              V3AvatarStack(people: [viewer], size: V3AvatarSize.s18),
              const SizedBox(width: V3Space.navPadding),
              Text('You ', style: label),
              if (setAmounts)
                Flexible(child: _yoursField(mono))
              else
                Flexible(
                  child: Text(
                    hasSplit ? fig(split.viewerPaise) : '50%',
                    style: mono,
                    semanticsLabel:
                        'You ${hasSplit ? fig(split.viewerPaise) : '50%'}',
                  ),
                ),
            ];
            final theirs = <Widget>[
              Text(
                hasSplit ? fig(split.partnerPaise) : '50%',
                style: mono,
                semanticsLabel: '${widget.partnerName} '
                    '${hasSplit ? fig(split.partnerPaise) : '50%'}',
              ),
              ExcludeSemantics(
                child: Text(' ${widget.partnerName}', style: label),
              ),
              const SizedBox(width: V3Space.navPadding),
              V3AvatarStack(people: [partner], size: V3AvatarSize.s18),
            ];
            // Large text: each person on a line of their own.
            if (MediaQuery.textScalerOf(context).scale(1.0) > 1.3) {
              return Column(
                key: V3WhoPutInKeys.amounts,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: yours),
                  const SizedBox(height: V3Space.xs),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: theirs),
                ],
              );
            }
            return Row(
              key: V3WhoPutInKeys.amounts,
              children: [
                Expanded(child: Row(children: yours)),
                const SizedBox(width: V3Space.sm),
                ...theirs,
              ],
            );
          },
        ),
        const SizedBox(height: V3Space.sm),
        if (tooMuch) ...[
          Text(
            whoPutInTooMuchLine(total),
            key: V3WhoPutInKeys.tooMuch,
            style: V3Text.secondary.copyWith(color: V3Colors.burnt),
          ),
          const SizedBox(height: V3Space.xxs),
        ],
        // Edit with a real split shows the amounts only: no line says it.
        if (widget.shownSplit == null)
          Text(
            widget.allowSetAmounts
                ? whoPutInBothLine(d.split, widget.partnerName)
                : 'Half each of what you put in.',
            key: V3WhoPutInKeys.line,
            style: note,
          ),
      ]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  Widget _yoursField(TextStyle mono) {
    // The whole 44 high area focuses the field, not only its 22 high
    // line (V3.15j: tap targets 44 x 44).
    return GestureDetector(
      key: V3WhoPutInKeys.yoursTapArea,
      behavior: HitTestBehavior.opaque,
      onTap: _yoursFocus.requestFocus,
      child: IntrinsicWidth(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Center(
            child: Semantics(
              label: 'What you put in',
              textField: true,
              child: TextField(
                key: V3WhoPutInKeys.yoursField,
                controller: _yours,
                focusNode: _yoursFocus,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                style: mono,
                cursorColor: V3Colors.burnt,
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  prefixText: '₹',
                  prefixStyle: mono,
                  contentPadding: const EdgeInsets.only(bottom: V3Space.xxs),
                  border: const UnderlineInputBorder(
                    borderSide:
                        BorderSide(color: V3Colors.ink, width: V3Size.hairline),
                  ),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide:
                        BorderSide(color: V3Colors.ink, width: V3Size.hairline),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide:
                        BorderSide(color: V3Colors.ink, width: V3Size.hairline),
                  ),
                ),
                onChanged: (v) =>
                    widget.onChanged(widget.draft.copyWith(rawYours: v)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StripPart extends StatelessWidget {
  final Color color;
  const _StripPart({required this.color});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: CoveShape.decoration(V3Radius.pill, color: color),
      );
}

/// **Half each · Set amounts** (Figma 692:32197): a white pill track, the
/// picked half in ink.
class _SplitSwitch extends StatelessWidget {
  final V3PutInSplit value;
  final ValueChanged<V3PutInSplit> onChanged;

  const _SplitSwitch({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget seg(V3PutInSplit v, String label, Key key) {
      final on = value == v;
      return Expanded(
        child: Semantics(
          button: true,
          inMutuallyExclusiveGroup: true,
          checked: on,
          label: label,
          excludeSemantics: true,
          onTap: () => onChanged(v),
          child: GestureDetector(
            key: key,
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(v),
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(minHeight: V3Size.minTapTarget),
              child: Center(
                child: DecoratedBox(
                  decoration: CoveShape.decoration(
                    V3Radius.pill,
                    color: on ? V3Colors.ink : V3Colors.paper,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: V3Size.chipHeight,
                      minWidth: double.infinity,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: V3Space.sm,
                        vertical: V3Space.xs,
                      ),
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: V3Text.secondary.copyWith(
                          fontWeight: FontWeight.w500,
                          color: on ? V3Colors.paper : V3Colors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // The white track is drawn 36 tall; each half keeps a 48 tap target.
    return Stack(
      children: [
        Positioned.fill(
          child: Center(
            child: SizedBox(
              height: V3Size.chipHeight,
              width: double.infinity,
              child: DecoratedBox(
                decoration: CoveShape.decoration(
                  V3Radius.pill,
                  color: V3Colors.paper,
                ),
              ),
            ),
          ),
        ),
        Row(
          children: [
            seg(V3PutInSplit.halfEach, 'Half each', V3WhoPutInKeys.halfEach),
            seg(
              V3PutInSplit.setAmounts,
              'Set amounts',
              V3WhoPutInKeys.setAmounts,
            ),
          ],
        ),
      ],
    );
  }
}
