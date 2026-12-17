import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'account_label_format.dart';

// V3.19e (change 09, 65): an account is the first page of its passbook, and a
// card is its face with a real chip. Prototype: `wave2.js` `SCREENS.accounts`
// (`.pb*` in style.css) and `wave10.js` `CARD_CHIP`.

/// The passbook's type. The account's stored Type (`account_type`, schema
/// v25, `V3.21q`) when it has one; otherwise worked out as since V3.16g
/// (PROPOSED, as Pays from reads it): an account a salary goes into is a
/// salary account and the rest savings accounts.
///
/// V3.21r (change 09): a joint account reads "Joint savings account" (caps
/// on the passbook: "JOINT SAVINGS ACCOUNT").
String passbookAccountType({
  required bool salaryGoesIn,
  String? storedType,
  bool joint = false,
}) {
  final type =
      AccountType.tryFromWire(storedType)?.passbookLabel ??
      (salaryGoesIn ? 'Salary account' : 'Savings account');
  // NO-FRAME: "Joint salary account" / "Joint current account" (PROPOSED
  // 4, V3.21r): change 09 shows only "JOINT SAVINGS ACCOUNT".
  return joint ? 'Joint ${type.toLowerCase()}' : type;
}

/// One account as the first page of its passbook: details only, no
/// transactions. `paper`, a 1dp `line` outline, radius 6, a stitched binding
/// 13 in, content 28 in.
class V3Passbook extends StatelessWidget {
  final String bank;
  final String last4;
  final List<V3AvatarPerson> holders;
  final VoidCallback? onTap;

  /// The account type, said once on the top row ("Savings account").
  final String type;

  const V3Passbook({
    super.key,
    required this.bank,
    required this.last4,
    required this.holders,
    required this.type,
    this.onTap,
  });

  String get holderName => holders.length == 1
      ? holders.single.name
      : '${holders[0].name} and ${holders[1].name}';

  /// "Savings account, HDFC Bank, ending 7781, Saba".
  String get semanticLabel => '$type, $bank, ending $last4, $holderName';

  @override
  Widget build(BuildContext context) {
    final caps = V3Text.tinyCaps.copyWith(color: V3Colors.graphite);
    Widget kv(String k, Widget v) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(k.toUpperCase(), style: caps),
        const SizedBox(height: V3Space.xxs),
        v,
      ],
    );

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(
        V3Size.passbookInset,
        V3Space.gridGap,
        V3Space.cardPadding,
        V3Space.cardPadding,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(type.toUpperCase(), style: caps)),
              const SizedBox(width: V3Space.sm),
              Text('PASSBOOK', style: caps),
            ],
          ),
          const SizedBox(height: V3Space.navPadding),
          Row(
            children: [
              Expanded(
                child: Text(
                  bank,
                  style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                ),
              ),
              const SizedBox(width: V3Space.sm),
              V3AvatarStack(
                people: holders,
                size: V3AvatarSize.s24,
                ringColor: V3Colors.paper,
              ),
            ],
          ),
          const SizedBox(height: V3Space.sheetTopPadding),
          const ColoredBox(
            color: V3Colors.line,
            child: SizedBox(height: V3Size.hairline),
          ),
          const SizedBox(height: V3Space.sheetTopPadding),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: kv(
                  'Name',
                  Text(
                    holderName,
                    style: V3Text.small.copyWith(color: V3Colors.ink),
                  ),
                ),
              ),
              const SizedBox(width: V3Space.sheetTopPadding),
              Expanded(
                child: kv(
                  'A/c no.',
                  Text(
                    '•••• $last4',
                    style: V3Text.monoSmall.copyWith(color: V3Colors.ink),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        shape: CoveShape.border(V3Radius.passbook),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            decoration: CoveShape.decoration(
              V3Radius.passbook,
              color: V3Colors.paper,
              side: const BorderSide(color: V3Colors.line),
            ),
            child: CustomPaint(
              painter: const _BindingPainter(),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

/// The stitched binding: a dashed `mid` line 13 in, 10 from top and bottom.
class _BindingPainter extends CustomPainter {
  const _BindingPainter();

  static const double _dash = 3;
  static const double _gap = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = V3Colors.mid
      ..strokeWidth = V3Size.hairline;
    const x = V3Size.passbookBinding + V3Size.hairline / 2;
    var y = V3Space.sheetTopPadding;
    final end = size.height - V3Space.sheetTopPadding;
    while (y < end) {
      final y2 = (y + _dash).clamp(y, end);
      canvas.drawLine(Offset(x, y), Offset(x, y2), paint);
      y += _dash + _gap;
    }
  }

  @override
  bool shouldRepaint(_BindingPainter oldDelegate) => false;
}

/// The card chip (change 65): 32 x 24, radius 4.5, soft gold, six contacts
/// round a centre plate. Drawn, not an image.
class V3CardChip extends StatelessWidget {
  const V3CardChip({super.key});

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
    child: CustomPaint(
      size: Size(V3Size.cardChipWidth, V3Size.cardChipHeight),
      painter: V3CardChipPainter(),
    ),
  );
}

/// Paints [V3CardChip] from `wave10.js` `CARD_CHIP` (viewBox 32 x 24).
class V3CardChipPainter extends CustomPainter {
  const V3CardChipPainter();

  static const double _stroke = 0.8;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / V3Size.cardChipWidth;
    final sy = size.height / V3Size.cardChipHeight;
    canvas.save();
    canvas.scale(sx, sy);

    const outer = Rect.fromLTWH(0.5, 0.5, 31, 23);
    final body = CoveShape.border(
      V3Radius.cardChip,
      smoothing: 0,
    ).getOuterPath(outer);
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          colors: [V3Colors.chipGoldLight, V3Colors.chipGoldDark],
        ).createShader(outer),
    );
    final line = Paint()
      ..color = V3Colors.chipPlate
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke;
    canvas.drawPath(body, line);

    // Six contacts: two verticals above and below the plate, four arms.
    const segments = <(Offset, Offset)>[
      (Offset(11, 0.8), Offset(11, 8)),
      (Offset(11, 16), Offset(11, 23.2)),
      (Offset(21, 0.8), Offset(21, 8)),
      (Offset(21, 16), Offset(21, 23.2)),
      (Offset(0.8, 8), Offset(11, 8)),
      (Offset(21, 8), Offset(31.2, 8)),
      (Offset(0.8, 16), Offset(11, 16)),
      (Offset(21, 16), Offset(31.2, 16)),
    ];
    for (final (a, b) in segments) {
      canvas.drawLine(a, b, line);
    }
    final plate = CoveShape.border(
      V3Radius.swatch - 1,
      smoothing: 0,
    ).getOuterPath(const Rect.fromLTWH(11, 8, 10, 8));
    canvas.drawPath(plate, line);
    canvas.restore();
  }

  @override
  bool shouldRepaint(V3CardChipPainter oldDelegate) => false;
}

/// A card as its face (change 65): 272 x 170, Saba's `cardFaceYours`, Ancy's
/// `cardFaceTheirs`; name and photo, the chip and "•••• •••• 4821", This cycle,
/// and "Statement · Pay by" on one line.
class V3CardFace extends StatelessWidget {
  final String name;
  final String last4;
  final V3AvatarPerson owner;
  final bool isHomeCreators;

  /// This cycle so far, or `null` for "Nothing yet".
  final double? cycleTotal;
  final String statementDate;
  final String payByDate;
  final VoidCallback? onTap;

  static const double _sheen = 180;
  static const double _sheenRight = 40;
  static const double _sheenTop = 60;

  const V3CardFace({
    super.key,
    required this.name,
    required this.last4,
    required this.owner,
    required this.isHomeCreators,
    required this.cycleTotal,
    required this.statementDate,
    required this.payByDate,
    this.onTap,
  });

  // NO-FRAME (PROPOSED, V3.19e): the card face's screen-reader sentence.
  String get semanticLabel {
    final cycle = cycleTotal == null
        ? 'Nothing yet'
        : formatCoveAmount(cycleTotal!, compact: false);
    return '$name, ${owner.name}, ending $last4. This cycle $cycle. '
        'Statement $statementDate, pay by $payByDate';
  }

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    final caps = V3Text.tinyCaps.copyWith(color: V3Colors.ghost);
    final cycle = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('THIS CYCLE', style: caps),
        if (cycleTotal == null)
          Text(
            'Nothing yet',
            style: V3Text.secondary.copyWith(color: V3Colors.paper),
          )
        else
          CoveAmount(
            amount: cycleTotal!,
            compact: false,
            style: V3Text.monoDate,
            color: V3Colors.paper,
          ),
      ],
    );
    final dates = Column(
      crossAxisAlignment: big
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        // One line on the face; it wraps only when the text is very large.
        Text('STATEMENT · PAY BY', style: caps, softWrap: big),
        Text(
          '$statementDate · $payByDate',
          style: V3Text.monoSmall.copyWith(color: V3Colors.paper),
        ),
      ],
    );

    final face = Container(
      width: V3Size.cardFaceWidth,
      constraints: const BoxConstraints(minHeight: V3Size.cardFaceHeight),
      clipBehavior: Clip.antiAlias,
      decoration: CoveShape.decoration(
        V3Radius.cardFace,
        color: isHomeCreators
            ? V3Colors.cardFaceYours
            : V3Colors.cardFaceTheirs,
      ),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          // The soft round sheen top right (prototype: 180 round, white 6%).
          Positioned(
            right: -_sheenRight,
            top: -_sheenTop,
            child: Container(
              width: _sheen,
              height: _sheen,
              decoration: CoveShape.decoration(
                V3Radius.pill,
                color: V3Colors.paper.withValues(alpha: 0.06),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              V3Space.md,
              V3Space.md,
              V3Space.md,
              V3Space.cardPadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            style: V3Text.cardTitle.copyWith(
                              color: V3Colors.paper,
                            ),
                          ),
                        ),
                        const SizedBox(width: V3Space.sm),
                        V3AvatarStack(
                          people: [owner],
                          size: V3AvatarSize.s24,
                          ringColor: null,
                        ),
                      ],
                    ),
                    const SizedBox(height: V3Space.cardPadding),
                    Row(
                      children: [
                        const V3CardChip(),
                        const SizedBox(width: V3Space.gridGap),
                        Flexible(
                          child: Text(
                            '•••• •••• $last4',
                            style: V3Text.monoSmall.copyWith(
                              color: V3Colors.paper,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: V3Space.md),
                if (big)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      cycle,
                      const SizedBox(height: V3Space.sm),
                      dates,
                    ],
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: cycle),
                      const SizedBox(width: V3Space.sm),
                      dates,
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: face,
      ),
    );
  }
}
