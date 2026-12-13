import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_back_button.dart';
import 'v3_pinned_header.dart';

/// Page header with [V3Text.pageTitle] on the left and an optional [trailing]
/// slot (month pill, avatar, `+` round button, settings icon, or a row of them).
///
/// With [onBack] it is the one title row every page reached from a tab uses
/// (`V3.13c`, change log 14, 45 and 72; prototype `core.js` `titleRow` and
/// `wave10.js` `oneArrow`): the back button (40 visual, chevron-left 24, ink,
/// no fill) then, 6 after it, the title, top-aligned with the arrow (2 lower,
/// so the 32 title centres on the 40 button), and [trailing] on the right of
/// the same row. The sub-line sits under the title, 46 in from the margin. A
/// sub-line longer than [kV3LongSubLine] characters runs under the whole row
/// (still 46 in) so it does not squeeze the controls; [subtitleAtMargin] puts
/// it at the page margin (Bills). A text [action] sits on the sub-line's row,
/// on the right. A long title wraps onto two balanced lines. There is never a
/// back bar on its own row.
class V3PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  /// A sub-line drawn by the page (mono amounts); used instead of [subtitle].
  final Widget? subtitleChild;

  /// The words of [subtitleChild], for the long sub-line rule.
  final String? subtitlePlain;
  final Widget? trailing;

  /// Shows the shared `<` back button beside the title when set.
  final VoidCallback? onBack;

  /// Key for the back button (tests find it by the page's own key).
  final Key? backButtonKey;

  /// The back button's spoken label ("Back").
  final String backLabel;

  /// Shrinks a one-word title to one line at large text instead of breaking
  /// it mid-word ("Wednesday" at 200% on 320).
  final bool fitTitle;

  /// Bills: the sub-line stays at the page margin, where Ancy placed it.
  final bool subtitleAtMargin;

  /// A text action ("Mark all read") on the sub-line's row, on the right.
  final Widget? action;

  /// Keys and style for the title and the [subtitle] text (tests find them).
  final Key? titleKey;
  final Key? subtitleKey;
  final TextStyle? subtitleStyle;

  const V3PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleChild,
    this.subtitlePlain,
    this.trailing,
    this.fitTitle = false,
    this.onBack,
    this.backButtonKey,
    this.backLabel = 'Back',
    this.subtitleAtMargin = false,
    this.action,
    this.titleKey,
    this.subtitleKey,
    this.subtitleStyle,
  });

  /// Gap between the back button's 40 visual and the title (`.ttl` gap 6).
  static const double titleGap = 6.0;

  /// Where the title and its sub-line start: 40 + 6.
  static const double titleInset = V3Size.iconPlate + titleGap;

  /// The title sits 2 below the arrow's top (`.ttl-t` padding-top 2).
  static const double titlePad = 2.0;

  @override
  Widget build(BuildContext context) {
    if (onBack != null) return _buildTitleRow(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3Pinned(child: Semantics(
          header: true,
          child: fitTitle
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    key: titleKey,
                    style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                    maxLines: 1,
                  ),
                )
              : Text(
                  title,
                  key: titleKey,
                  style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                ),
        )),
        if (subtitleChild != null || subtitle != null) ...[
          const SizedBox(height: V3Space.xs),
          _sub(),
        ],
      ],
    );

    if (trailing == null) {
      return titleBlock;
    }

    if (textScale > 1.4) {
      // At large text the controls wrap under the title and its sub-line, so
      // the whole block stays put (V3.21d).
      return V3Pinned(
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: V3Space.gridGap,
          runSpacing: V3Space.sm,
          children: [titleBlock, trailing!],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: titleBlock),
        const SizedBox(width: V3Space.gridGap),
        V3Pinned(child: trailing!),
      ],
    );
  }

  Widget _sub() =>
      subtitleChild ??
      Text(
        subtitle!,
        key: subtitleKey,
        style: (subtitleStyle ?? V3Text.small).copyWith(color: V3Colors.graphite),
      );

  Widget _buildTitleRow(BuildContext context) {
    final hasSub = subtitleChild != null || subtitle != null;
    // Where the sub-line goes: beside the arrow under the title, under the
    // whole row (long, or with a text action), or at the page margin (Bills).
    final subBelowRow = hasSub &&
        !subtitleAtMargin &&
        (action != null ||
            (trailing != null &&
                (subtitle ?? subtitlePlain ?? '').length > kV3LongSubLine));
    final subInTitle = hasSub && !subBelowRow && !subtitleAtMargin;

    final titleColumn = Padding(
      padding: const EdgeInsets.only(top: titlePad + _arrowTop),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3Pinned(
            child: Semantics(
              sortKey: const OrdinalSortKey(1),
              header: true,
              child: _V3HeaderTitle(key: titleKey, title: title, fit: fitTitle),
            ),
          ),
          if (subInTitle) ...[
            const SizedBox(height: V3Space.xs),
            // Scrolls away, unless the controls dropped under it.
            V3Pinned(onlyWhenRowDrops: true, child: _ordered(2, _sub())),
          ],
        ],
      ),
    );

    // The back target is 48 x 48; the title starts at 46 (40 + 6), so the
    // target runs 2 under the title's first letter, as in the prototype.
    final row = Stack(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: trailing == null
              ? Padding(
                  padding: const EdgeInsets.only(left: titleInset),
                  child: titleColumn,
                )
              : _V3TitleRowLayout(
                  minTitleWidth: _longestWord(context),
                  children: [
                    titleColumn,
                    V3Pinned(child: _ordered(3, trailing!)),
                  ],
                ),
        ),
        Positioned(
          left: 0,
          top: 0,
          child: _ordered(
            0,
            V3BackButton(
              key: backButtonKey,
              onTap: onBack!,
              label: backLabel,
            ),
          ),
        ),
      ],
    );

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        row,
        if (subBelowRow)
          Padding(
            padding: const EdgeInsets.only(left: titleInset, top: V3Space.xs),
            child: action == null
                ? _ordered(2, _sub())
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: _ordered(2, _sub())),
                      const SizedBox(width: V3Space.gridGap),
                      _ordered(4, action!),
                    ],
                  ),
          )
        else if (action != null)
          Padding(
            padding: const EdgeInsets.only(left: titleInset),
            child: _ordered(
              4,
              Align(alignment: Alignment.centerRight, child: action),
            ),
          ),
        if (hasSub && subtitleAtMargin) ...[
          const SizedBox(height: V3Space.xs),
          _ordered(2, _sub()),
        ],
      ],
    );
    // Reading order: Back, the title, the sub-line, the controls, the action.
    return Semantics(container: true, explicitChildNodes: true, child: column);
  }

  /// The title's longest word at the reader's text size: the narrowest the
  /// title can be beside the controls without shrinking.
  double _longestWord(BuildContext context) {
    final style = MediaQuery.boldTextOf(context)
        ? V3Text.pageTitle.merge(const TextStyle(fontWeight: FontWeight.bold))
        : V3Text.pageTitle;
    var widest = 0.0;
    for (final word in title.split(RegExp(r'\s+'))) {
      if (word.isEmpty) continue;
      final p = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      if (p.width > widest) widest = p.width;
      p.dispose();
    }
    return widest;
  }

  static Widget _ordered(double order, Widget child) =>
      Semantics(sortKey: OrdinalSortKey(order), child: child);

  /// The 40 arrow is centred in the 48 tap target, so its top is 4 down.
  static const double _arrowTop = (V3Size.minTapTarget - V3Size.iconPlate) / 2;
}

/// A sub-line longer than this runs under the whole title row (`oneArrow`).
const int kV3LongSubLine = 26;

/// The page title: wraps between words onto balanced lines ("Accounts / and
/// cards", CSS `text-wrap: balance`), and never inside a word: when its
/// longest word would not fit at the reader's text size the size comes down
/// just enough (V3.8l). With [fit] a one-word title stays on one line.
class _V3HeaderTitle extends StatelessWidget {
  final String title;
  final bool fit;
  const _V3HeaderTitle({super.key, required this.title, required this.fit});

  @override
  Widget build(BuildContext context) {
    final style = V3Text.pageTitle.copyWith(color: V3Colors.ink);
    if (fit) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(title, style: style, maxLines: 1),
      );
    }
    return LayoutBuilder(builder: (context, c) {
      var scaler = MediaQuery.textScalerOf(context);
      if (!c.hasBoundedWidth) return Text(title, style: style);
      final dir = Directionality.of(context);
      final measured = MediaQuery.boldTextOf(context)
          ? style.merge(const TextStyle(fontWeight: FontWeight.bold))
          : style;
      TextPainter paint(String text, double width) => TextPainter(
            text: TextSpan(text: text, style: measured),
            textDirection: dir,
            textScaler: scaler,
          )..layout(maxWidth: width);
      var widest = 0.0;
      for (final word in title.split(RegExp(r'\s+'))) {
        if (word.isEmpty) continue;
        final p = paint(word, double.infinity);
        if (p.width > widest) widest = p.width;
        p.dispose();
      }
      if (widest > c.maxWidth) {
        scaler = TextScaler.linear(
            scaler.scale(1) * (c.maxWidth / widest) * 0.98);
      }
      final full = paint(title, c.maxWidth);
      final lines = full.computeLineMetrics().length;
      full.dispose();
      var width = c.maxWidth;
      if (lines > 1) {
        // Narrowest width that keeps the same number of lines.
        // Never narrower than the longest word, so no word breaks.
        final longest = widest * scaler.scale(1) / MediaQuery.textScalerOf(context).scale(1);
        var lo = math.max(c.maxWidth / lines, math.min(longest, c.maxWidth));
        var hi = c.maxWidth;
        for (var i = 0; i < 12; i++) {
          final mid = (lo + hi) / 2;
          final p = paint(title, mid);
          final n = p.computeLineMetrics().length;
          p.dispose();
          if (n > lines) {
            lo = mid;
          } else {
            hi = mid;
          }
        }
        width = hi.ceilToDouble().clamp(0.0, c.maxWidth);
      }
      return Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: Text(title, style: style, textScaler: scaler),
        ),
      );
    });
  }
}

/// Trailing month picker pill (`"October ⌄"`, Figma `486:13472`) for [V3PageHeader].
///
/// Draws a `38dp` white squircle pill ([V3Radius.monthPill]) centred inside a
/// `48×48dp` minimum accessible hit target.
///
/// With [expanded] set the pill opens a drop-down menu (`V3.13d`, change 45):
/// the chevron turns up while it is open and the screen reader hears the
/// expanded state. [anchorKey] marks the visual 38 pill so the menu can sit
/// 8 under it, right edges aligned.
class V3HeaderMonthPill extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final String? semanticLabel;

  /// Null when the pill opens no menu; otherwise whether its menu is open.
  final bool? expanded;

  /// Key on the visual pill (not the 48 tap box) for the menu's anchor.
  final Key? anchorKey;

  const V3HeaderMonthPill({
    super.key,
    required this.label,
    this.onTap,
    this.semanticLabel,
    this.expanded,
    this.anchorKey,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.monthPill,
      smoothing: V3Radius.smoothing,
    );
    const chevron = Icon(
      Icons.keyboard_arrow_down_rounded,
      size: V3Size.linkArrow,
      color: V3Colors.graphite,
    );

    return Semantics(
      button: true,
      enabled: onTap != null,
      expanded: expanded,
      onTap: onTap,
      label: semanticLabel ?? '$label, choose month',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: V3Size.minTapTarget,
          minHeight: V3Size.minTapTarget,
        ),
        child: Center(
          widthFactor: 1.0,
          heightFactor: 1.0,
          child: Material(
            key: anchorKey,
            color: V3Colors.paper,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: shape,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.monthPillHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.only(
                    left: V3Space.md,
                    right: V3Space.gridGap,
                    top: V3Space.navPadding,
                    bottom: V3Space.navPadding,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: V3Text.pill.copyWith(color: V3Colors.ink),
                      ),
                      const SizedBox(width: V3Space.navPadding),
                      if (expanded == null)
                        chevron
                      else
                        AnimatedRotation(
                          turns: expanded! ? 0.5 : 0.0,
                          duration: V3Motion.resolve(context, V3Motion.quick),
                          curve: V3Motion.easing,
                          child: chevron,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Trailing round icon button (`+` round button `486:8139`, settings `486:11470`,
/// or search `486:13476`) for [V3PageHeader].
///
/// Draws a `36×36dp` (`add`) or `40×40dp` (`iconbtn`) circle centred inside a
/// `48×48dp` ([V3Size.minTapTarget]) hit area.
class V3HeaderIconButton extends StatelessWidget {
  final Widget icon;
  final String semanticLabel;
  final VoidCallback? onTap;
  final bool filled;
  final double circleDiameter;
  final Color? foregroundColor;

  const V3HeaderIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    this.onTap,
    this.filled = true,
    this.circleDiameter = V3Size.iconPlate,
    this.foregroundColor,
  });

  /// Matches Figma `486:8139` (`Button / Add (small)` in `486:7974` Components):
  /// `36×36dp` white circle with an ink `14×14dp` (`2dp` stroke) `+` inside a
  /// `48×48dp` hit target. Ink, not burnt: the nav's Add circle is the one
  /// burnt + on a screen (change 70, "One orange + per screen").
  factory V3HeaderIconButton.add({
    Key? key,
    required VoidCallback? onTap,
    String semanticLabel = 'Add',
  }) {
    return V3HeaderIconButton(
      key: key,
      semanticLabel: semanticLabel,
      onTap: onTap,
      filled: true,
      circleDiameter: V3Size.menuIconPlate,
      foregroundColor: V3Colors.ink,
      icon: const _V3SmallPlusGlyph(),
    );
  }

  /// Convenience factory for a settings gear header action (`486:11470`).
  factory V3HeaderIconButton.settings({
    Key? key,
    required VoidCallback? onTap,
    String semanticLabel = 'Settings',
    bool filled = false,
  }) {
    return V3HeaderIconButton(
      key: key,
      semanticLabel: semanticLabel,
      onTap: onTap,
      filled: filled,
      icon: const Icon(
        Icons.settings_outlined,
        size: V3Size.navIcon,
        color: V3Colors.graphite,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      button: true,
      enabled: onTap != null,
      onTap: onTap,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: SizedBox(
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: Center(
              child: Container(
                width: circleDiameter,
                height: circleDiameter,
                decoration: CoveShape.decoration(
                  circleDiameter / 2,
                  color: filled ? V3Colors.paper : Colors.transparent,
                  smoothing: V3Radius.smoothing,
                ),
                child: IconTheme.merge(
                  data: IconThemeData(
                    color: foregroundColor ?? V3Colors.ink,
                    size: V3Size.navIcon,
                  ),
                  child: Center(child: icon),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _V3SmallPlusGlyph extends StatelessWidget {
  const _V3SmallPlusGlyph();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: V3Size.linkArrow,
      height: V3Size.linkArrow,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: V3Size.linkArrow,
            height: V3Size.avatarRing,
            decoration: CoveShape.decoration(
              V3Size.hairline,
              color: V3Colors.ink,
              smoothing: V3Radius.smoothing,
            ),
          ),
          Container(
            width: V3Size.avatarRing,
            height: V3Size.linkArrow,
            decoration: CoveShape.decoration(
              V3Size.hairline,
              color: V3Colors.ink,
              smoothing: V3Radius.smoothing,
            ),
          ),
        ],
      ),
    );
  }
}

/// The title row's title and controls: the controls sit on the right of the
/// title, 46 in, while the title's longest word still fits beside them; when
/// it does not (Spends at 320, any page at large text) they drop under the
/// title row, at the page margin, and the title keeps its full size.
class _V3TitleRowLayout extends MultiChildRenderObjectWidget {
  final double minTitleWidth;
  const _V3TitleRowLayout({required this.minTitleWidth, required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderV3TitleRow(minTitleWidth);

  @override
  void updateRenderObject(BuildContext context, _RenderV3TitleRow renderObject) {
    renderObject.minTitleWidth = minTitleWidth;
  }
}

class _V3TitleRowParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderV3TitleRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _V3TitleRowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _V3TitleRowParentData>
    implements V3PinCondition {
  _RenderV3TitleRow(this._minTitleWidth);

  bool _dropped = false;

  /// The controls sit under the title, so the sub-line between them pins too.
  @override
  bool get pinsDroppedParts => _dropped;

  double _minTitleWidth;
  set minTitleWidth(double v) {
    if (v == _minTitleWidth) return;
    _minTitleWidth = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _V3TitleRowParentData) {
      child.parentData = _V3TitleRowParentData();
    }
  }

  @override
  void performLayout() {
    final title = firstChild!;
    final controls = childAfter(title)!;
    final maxW = constraints.maxWidth;
    const inset = V3PageHeader.titleInset;
    controls.layout(BoxConstraints(maxWidth: maxW), parentUsesSize: true);
    final room = maxW - inset - V3Space.gridGap - controls.size.width;
    final titleData = title.parentData! as _V3TitleRowParentData;
    final controlsData = controls.parentData! as _V3TitleRowParentData;
    _dropped = room < _minTitleWidth;
    if (!_dropped) {
      title.layout(BoxConstraints(maxWidth: room), parentUsesSize: true);
      titleData.offset = const Offset(inset, 0);
      controlsData.offset = Offset(maxW - controls.size.width, 0);
      size = constraints.constrain(Size(
        maxW,
        math.max(title.size.height, controls.size.height),
      ));
    } else {
      title.layout(BoxConstraints(maxWidth: maxW - inset), parentUsesSize: true);
      titleData.offset = const Offset(inset, 0);
      // Flush under the 48 row: the controls' 48 targets already leave a gap
      // between the title and the pill.
      final top = math.max(title.size.height, V3Size.minTapTarget);
      controlsData.offset = Offset(0, top);
      size = constraints.constrain(Size(maxW, top + controls.size.height));
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
