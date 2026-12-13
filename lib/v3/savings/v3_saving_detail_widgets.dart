import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'saving_maths.dart';
import 'v3_savings_page_sections.dart' show V3SavingTickCircle;

/// Shared pieces of the goal page and the kind page (`V3.6e`; Figma
/// `486:24469`, `486:24632`, `486:24808`, `486:24978`).

String formatSavingFullAmount(double rupees) =>
    '₹${formatCoveAmount(rupees, compact: false)}';

/// `<` back button with a 48dp hit area (`486:24471`).
class V3SavingBackButton extends StatelessWidget {
  final VoidCallback onTap;
  const V3SavingBackButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(V3Radius.pill, smoothing: V3Radius.smoothing);
    // Stays put while the page scrolls (V3.21d).
    return V3Pinned(child: Transform.translate(
      offset: const Offset(-V3Space.sm, 0),
      child: Semantics(
        button: true,
        label: 'Back',
        onTap: onTap,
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
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: V3Space.sm),
                  child: V3Icons.of(
                    V3IconKey.chevronLeft,
                    size: V3Size.fabIcon,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
  }
}

/// Quiet right-aligned link ("All history →", "Put it in already? Tick it →").
class V3SavingArrowLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Key? linkKey;
  const V3SavingArrowLink({
    super.key,
    this.linkKey,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: V3Button.quiet(
        key: linkKey,
        label: label,
        foregroundColor: V3Colors.midText,
        onPressed: onTap,
        trailing: const V3Icon(
          icon: V3IconKey.arrowRight,
          size: V3Size.linkArrow,
          color: V3Colors.midText,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

/// Small Urbanist line where only the digits are mono (Rule 4).
class V3SavingMetaLine extends StatelessWidget {
  final String text;
  final Color color;
  final TextStyle? style;
  final TextAlign? textAlign;
  const V3SavingMetaLine(
    this.text, {
    super.key,
    this.color = V3Colors.graphite,
    this.style,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final prose = (style ?? V3Text.small).copyWith(color: color);
    return V3InlineMonoText(
      text: text,
      textAlign: textAlign,
      proseStyle: prose,
      monoStyle: prose.copyWith(
        fontFamily: V3Text.monoFamily,
        fontWeight: FontWeight.w400,
      ),
    );
  }
}

/// Caps label over a mono amount over a meta line, with a hairline on top
/// ("LEFT TO PUT IN ₹12,500 4 more months", `486:24481`).
class V3SavingStatTile extends StatelessWidget {
  final String label;
  final double amount;
  final String? meta;
  final bool metaIsMono;
  const V3SavingStatTile({
    super.key,
    required this.label,
    required this.amount,
    this.meta,
    this.metaIsMono = false,
  });

  @override
  Widget build(BuildContext context) {
    final full = formatSavingFullAmount(amount);
    return Semantics(
      container: true,
      label: [label, full, ?meta].join(', '),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.only(top: V3Space.gridGap),
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: V3Colors.line, width: V3Size.hairline),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite)),
            const SizedBox(height: V3Space.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: CoveAmount(
                amount: amount,
                compact: false,
                style: V3Text.monoAmount,
                color: V3Colors.ink,
              ),
            ),
            if (meta != null) ...[
              const SizedBox(height: V3Space.xxs),
              metaIsMono
                  ? Text(
                      meta!,
                      style: V3Text.monoSmall.copyWith(
                        fontWeight: FontWeight.w400,
                        color: V3Colors.graphite,
                      ),
                    )
                  : V3SavingMetaLine(meta!),
            ],
          ],
        ),
      ),
    );
  }
}

/// Two stat tiles side by side, stacked at large text or narrow widths.
class V3SavingStatPair extends StatelessWidget {
  final Widget left;
  final Widget? right;
  const V3SavingStatPair({super.key, required this.left, this.right});

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    return LayoutBuilder(
      builder: (context, c) {
        if (right == null) return left;
        if (scale > 1.3 || c.maxWidth < 280) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [left, const SizedBox(height: V3Space.gridGap), right!],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: V3Space.gridGap),
            Expanded(child: right!),
          ],
        );
      },
    );
  }
}

/// One "Details" row: label left, value and chevron right (`486:24555`).
/// Read only rows (closed goals) drop the chevron and the tap.
class V3SavingDetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isAdd;
  final bool showSeparator;
  final VoidCallback? onTap;
  const V3SavingDetailRow({
    super.key,
    required this.label,
    required this.value,
    this.isAdd = false,
    this.showSeparator = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = MediaQuery.textScalerOf(context).scale(1.0) > 1.0;
    final valueStyle = V3Text.cardTitle.copyWith(
      fontWeight: FontWeight.w500,
      color: isAdd ? V3Colors.midText : V3Colors.graphite,
    );
    final valueWidget = V3InlineMonoText(
      text: value,
      textAlign: scaled ? TextAlign.left : TextAlign.right,
      proseStyle: valueStyle,
      monoStyle: V3Text.monoAmount.copyWith(color: valueStyle.color),
    );
    final trailing = onTap == null
        ? valueWidget
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: valueWidget),
              const SizedBox(width: V3Space.sheetTopPadding),
              V3Icons.of(
                V3IconKey.chevronRight,
                size: V3Size.addHeaderChevron,
                color: V3Colors.midMark,
                excludeFromSemantics: true,
              ),
            ],
          );
    final labelWidget = Text(
      label,
      style: V3Text.cardTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.ink,
      ),
    );
    final layout = scaled
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [labelWidget, const SizedBox(height: V3Space.xs), trailing],
          )
        : Row(
            children: [
              Expanded(child: labelWidget),
              const SizedBox(width: V3Space.gridGap),
              Flexible(flex: 2, child: Align(alignment: Alignment.centerRight, child: trailing)),
            ],
          );
    final content = Container(
      constraints: const BoxConstraints(minHeight: V3Size.rowMinHeight - V3Space.xs),
      padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
      alignment: Alignment.centerLeft,
      decoration: showSeparator
          ? const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
              ),
            )
          : null,
      child: layout,
    );
    return Semantics(
      container: true,
      button: onTap != null,
      label: '$label, $value',
      onTap: onTap,
      excludeSemantics: true,
      child: onTap == null
          ? content
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: content,
            ),
    );
  }
}

/// A list row with a title, a meta line, a mono amount and an optional green
/// status under it ("10 Apr · One-time · You · ₹7,500 · Put in", `486:24540`).
class V3SavingListRow extends StatelessWidget {
  final String title;
  final bool titleIsMono;
  final String subtitle;
  final double amount;
  final String? status;

  /// The status line's colour: green by default, burnt for a fall.
  final Color statusColor;
  final bool showSeparator;

  /// Opens the row's SIP or saving detail (`V3.10e`).
  final VoidCallback? onTap;
  const V3SavingListRow({
    super.key,
    required this.title,
    this.titleIsMono = false,
    required this.subtitle,
    required this.amount,
    this.status,
    this.statusColor = V3Colors.goodTextOnBg,
    this.showSeparator = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final full = formatSavingFullAmount(amount);
    final stacked = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        V3InlineMonoText(
          text: title,
          proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
          monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.xxs),
        V3SavingMetaLine(subtitle, style: V3Text.secondary),
      ],
    );
    final figure = Column(
      crossAxisAlignment:
          stacked ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        Text(full, style: V3Text.monoAmount.copyWith(color: V3Colors.ink)),
        if (status != null) ...[
          const SizedBox(height: V3Space.xxs),
          V3InlineMonoText(
            text: status!,
            textAlign: stacked ? TextAlign.left : TextAlign.right,
            proseStyle: V3Text.small.copyWith(color: statusColor),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: statusColor,
            ),
          ),
        ],
      ],
    );
    final content = Container(
        constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
        padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
        decoration: showSeparator
            ? const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
                ),
              )
            : null,
        // At large text the amount goes under the words, so nothing breaks
        // mid-word (V3.6j).
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [words, const SizedBox(height: V3Space.xs), figure],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: words),
                  const SizedBox(width: V3Space.gridGap),
                  figure,
                ],
              ),
    );
    return Semantics(
      container: true,
      button: onTap != null,
      label: [title, subtitle, full, ?status].join('. '),
      onTap: onTap,
      excludeSemantics: true,
      child: onTap == null
          ? content
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: content,
            ),
    );
  }
}

/// White card on top with a title, a line and two buttons ("Bought the gift?",
/// `486:24812`).
class V3SavingActionCard extends StatelessWidget {
  static const double _overhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final String title;
  final String line;
  final String primaryLabel;
  final String secondaryLabel;
  final VoidCallback onPrimary;
  final VoidCallback onSecondary;
  final Key? primaryKey;
  final Key? secondaryKey;

  /// Draws the button labels' digits in Space Mono Cove ("Raise it to ₹8.92L").
  final bool monoFigures;

  const V3SavingActionCard({
    super.key,
    required this.title,
    required this.line,
    required this.primaryLabel,
    required this.secondaryLabel,
    required this.onPrimary,
    required this.onSecondary,
    this.primaryKey,
    this.secondaryKey,
    this.monoFigures = false,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          V3Space.md,
          V3Space.md,
          V3Space.md,
          V3Space.md - _overhang,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              label: '$title. $line',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: V3Text.rowTitle.copyWith(color: V3Colors.ink)),
                  const SizedBox(height: V3Space.xs),
                  V3SavingMetaLine(line, style: V3Text.secondary),
                ],
              ),
            ),
            const SizedBox(height: V3Space.cardPadding - _overhang),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: V3Space.xxs,
              children: [
                V3Button.primary(
                  key: primaryKey,
                  label: primaryLabel,
                  size: V3ButtonSize.small,
                  monoFigures: monoFigures,
                  onPressed: onPrimary,
                ),
                V3Button.secondary(
                  key: secondaryKey,
                  label: secondaryLabel,
                  size: V3ButtonSize.small,
                  outlined: true,
                  monoFigures: monoFigures,
                  onPressed: onSecondary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The "Month by month" circles (`486:24520`): put in green with a tick,
/// missed dashed burnt, now an ink ring, ahead a grey ring. Long goals
/// (60 months) scroll sideways, lazily, opening on the "now" month.
class V3GoalMonthCircles extends StatefulWidget {
  final List<V3GoalMonthCircle> circles;
  const V3GoalMonthCircles({super.key, required this.circles});

  static ValueKey<String> circleKey(String monthKey) =>
      ValueKey<String>('v3_goal_month_circle_$monthKey');

  @override
  State<V3GoalMonthCircles> createState() => _V3GoalMonthCirclesState();
}

class _V3GoalMonthCirclesState extends State<V3GoalMonthCircles> {
  static const double _circle = V3Size.avatarMedium;
  static const double _minCircle = V3Size.avatarSmall;
  static const double _gap = V3Space.xxs;

  ScrollController? _controller;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  int get _focusIndex {
    final i = widget.circles.indexWhere(
      (c) => c.state == GoalMonthCircleState.now,
    );
    return i >= 0 ? i : widget.circles.length - 1;
  }

  Widget _cell(V3GoalMonthCircle c, double width, double circleSize) {
    final Widget dot = switch (c.state) {
      GoalMonthCircleState.putIn => DecoratedBox(
          decoration: const BoxDecoration(
            color: V3Colors.good,
            shape: BoxShape.circle,
          ),
          child: SizedBox.square(
            dimension: circleSize,
            child: Center(
              child: V3Icons.of(
                V3IconKey.tick,
                size: circleSize * 0.75,
                color: V3Colors.paper,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
      GoalMonthCircleState.missed =>
        V3SavingTickCircle(missed: true, size: circleSize),
      GoalMonthCircleState.now => V3SavingTickCircle(size: circleSize),
      GoalMonthCircleState.ahead => DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: V3Colors.ghost, width: V3Size.iconStroke),
          ),
          child: SizedBox.square(dimension: circleSize),
        ),
    };
    final labelColor = switch (c.state) {
      GoalMonthCircleState.missed => V3Colors.burnt,
      GoalMonthCircleState.now => V3Colors.ink,
      _ => V3Colors.graphite,
    };
    return Semantics(
      key: V3GoalMonthCircles.circleKey(c.monthKey),
      container: true,
      label: c.semanticLabel,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            dot,
            const SizedBox(height: V3Space.sm),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                c.shortUpperLabel,
                maxLines: 1,
                style: V3Text.monoCaps.copyWith(
                  fontWeight: c.state == GoalMonthCircleState.now
                      ? FontWeight.w700
                      : FontWeight.w400,
                  color: labelColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final circles = widget.circles;
    if (circles.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, c) {
        final width = c.maxWidth;
        final n = circles.length;
        final pitch = width / n;
        if (pitch >= _minCircle + _gap) {
          final size = math.min(_circle, pitch - _gap);
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final circle in circles) _cell(circle, size, size),
            ],
          );
        }
        const itemExtent = _circle + V3Space.xs;
        final maxOffset = math.max(0.0, n * itemExtent - width);
        final wanted = (_focusIndex + 1) * itemExtent - width / 2;
        _controller ??= ScrollController(
          initialScrollOffset: wanted.clamp(0.0, maxOffset),
        );
        final scale = MediaQuery.textScalerOf(context).scale(1.0);
        return SizedBox(
          height: _circle + V3Space.sm + V3Text.monoCaps.fontSize! * 1.6 * scale,
          child: ListView.builder(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            itemExtent: itemExtent,
            itemCount: n,
            itemBuilder: (context, i) => Align(
              alignment: Alignment.topCenter,
              child: _cell(circles[i], itemExtent, _circle),
            ),
          ),
        );
      },
    );
  }
}
