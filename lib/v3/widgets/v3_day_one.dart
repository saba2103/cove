import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_button.dart';
import 'v3_icons.dart';
import 'v3_illustration.dart';

/// One step of a Day one page. The first step not done is the burnt button;
/// the others are numbered lines under THEN (change 35, V3.12h).
class V3DayOneStep {
  final Key? key;

  /// Unused since V3.12h: the rows are numbered rings, not icons. Kept
  /// optional so older call sites still compile.
  final V3IconKey? icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// A done step shows a green check in its ring and "Done"; the button
  /// moves on to the next step.
  final bool done;

  const V3DayOneStep({
    this.key,
    this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.done = false,
  });
}

/// The Day one body shared by every tab page (Figma "2 · Day one, every tab"
/// 692:47975): the picture place, a headline, one line, then
/// [V3DayOneSteps].
class V3DayOneBody extends StatelessWidget {
  /// The tab's illustration, one of the `V3Art` names.
  final String picture;
  final String headline;
  final String line;
  final List<V3DayOneStep> steps;
  final String? note;
  final Key? noteKey;

  /// Gap above the picture (To-do, Mood and Documents sit 16 lower).
  final double topGap;

  /// The "All set" button, shown when every step is done and the page is
  /// still on day one.
  final String? allSetLabel;
  final VoidCallback? onAllSet;

  const V3DayOneBody({
    super.key,
    required this.picture,
    required this.headline,
    required this.line,
    required this.steps,
    this.note,
    this.noteKey,
    this.topGap = 0,
    this.allSetLabel,
    this.onAllSet,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (topGap > 0) SizedBox(height: topGap),
      V3DayOnePicture(picture),
      Semantics(
        header: true,
        child: Text(
          headline,
          style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
        ),
      ),
      const SizedBox(height: V3Space.navPadding),
      V3InlineMonoText(
        text: line,
        proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
        monoStyle: _monoLine(V3Colors.graphite),
      ),
      const SizedBox(height: V3Space.pickerSectionTop),
      V3DayOneSteps(
        steps: steps,
        note: note,
        noteKey: noteKey,
        allSetLabel: allSetLabel,
        onAllSet: onAllSet,
      ),
    ],
  );
}

TextStyle _monoLine(Color color) =>
    V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: color);

/// START HERE with "Step 1 of 3", the first step as the burnt button and its
/// one line, then THEN and the other steps as lines (Figma 692:48018,
/// prototype `wave7.js` §3 `d1Page`). Used on its own by Home and Spends,
/// which draw their own top.
class V3DayOneSteps extends StatelessWidget {
  static const ValueKey<String> startHereKey = ValueKey<String>(
    'v3_day_one_start_here',
  );
  static const ValueKey<String> stepCountKey = ValueKey<String>(
    'v3_day_one_step_count',
  );
  static const ValueKey<String> firstButtonKey = ValueKey<String>(
    'v3_day_one_first_button',
  );
  static const ValueKey<String> firstLineKey = ValueKey<String>(
    'v3_day_one_first_line',
  );
  static const ValueKey<String> thenKey = ValueKey<String>('v3_day_one_then');
  static const ValueKey<String> allSetKey = ValueKey<String>(
    'v3_day_one_all_set',
  );
  static const ValueKey<String> allSetButtonKey = ValueKey<String>(
    'v3_day_one_all_set_button',
  );

  /// The row (or button) of the step at [index], whatever key the page gave.
  static ValueKey<String> rowKey(int index) =>
      ValueKey<String>('v3_day_one_row_$index');

  final List<V3DayOneStep> steps;
  final String? note;
  final Key? noteKey;
  final String? allSetLabel;
  final VoidCallback? onAllSet;

  const V3DayOneSteps({
    super.key,
    required this.steps,
    this.note,
    this.noteKey,
    this.allSetLabel,
    this.onAllSet,
  });

  @override
  Widget build(BuildContext context) {
    final total = steps.length;
    final firstIndex = steps.indexWhere((s) => !s.done);
    final first = firstIndex < 0 ? null : steps[firstIndex];
    final rest = [
      for (var i = 0; i < total; i++)
        if (i != firstIndex) i,
    ];
    final capsStyle = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (first != null) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'START HERE',
                    key: startHereKey,
                    style: capsStyle,
                  ),
                ),
              ),
              if (total > 1)
                // Read as part of the button's name.
                ExcludeSemantics(
                  child: V3InlineMonoText(
                    key: stepCountKey,
                    text: 'STEP ${firstIndex + 1} OF $total',
                    proseStyle: capsStyle,
                    monoStyle: V3Text.monoCaps.copyWith(
                      color: V3Colors.graphite,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: V3Space.gridGap),
          KeyedSubtree(
            key: rowKey(firstIndex),
            child: KeyedSubtree(
              key: first.key,
              child: V3Button(
                key: firstButtonKey,
                label: first.title,
                expand: true,
                semanticLabel: _name(firstIndex, total, first),
                onPressed: first.onTap,
              ),
            ),
          ),
          const SizedBox(height: V3Space.sm),
          ExcludeSemantics(
            child: V3InlineMonoText(
              key: firstLineKey,
              text: first.subtitle,
              proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
              monoStyle: _monoLine(V3Colors.graphite),
            ),
          ),
        ] else ...[
          // NO-FRAME: Day one "All set" (prototype `d1Page`, no frame).
          Semantics(
            header: true,
            child: Text(
              'ALL SET',
              key: allSetKey,
              style: V3Text.widgetCaps.copyWith(color: V3Colors.goodTextOnBg),
            ),
          ),
          if (onAllSet != null && allSetLabel != null) ...[
            const SizedBox(height: V3Space.gridGap),
            V3Button(
              key: allSetButtonKey,
              label: allSetLabel!,
              expand: true,
              onPressed: onAllSet,
            ),
          ],
        ],
        if (rest.isNotEmpty) ...[
          const SizedBox(height: _kThenGap),
          Semantics(
            header: true,
            child: Text(
              first != null ? 'THEN' : 'DONE',
              key: thenKey,
              style: capsStyle,
            ),
          ),
          const SizedBox(height: V3Space.sm),
          const ColoredBox(
            color: V3Colors.ink,
            child: SizedBox(height: V3Size.hairline),
          ),
          for (final i in rest) ...[
            KeyedSubtree(
              key: rowKey(i),
              child: _V3DayOneRow(
                key: steps[i].key,
                number: i + 1,
                step: steps[i],
                semanticLabel: _name(i, total, steps[i]),
              ),
            ),
            const ColoredBox(
              color: V3Colors.line,
              child: SizedBox(height: V3Size.hairline),
            ),
          ],
        ],
        if (note != null) ...[
          const SizedBox(height: V3Space.pageMargin),
          V3InlineMonoText(
            key: noteKey,
            text: note!,
            proseStyle: V3Text.small.copyWith(color: V3Colors.midText),
            monoStyle: _monoLine(V3Colors.midText),
          ),
        ],
      ],
    );
  }

  /// "Step 2 of 3, Set a monthly budget, Cove turns it into a daily amount."
  static String _name(int index, int total, V3DayOneStep s) =>
      'Step ${index + 1} of $total, ${s.title}, '
      '${s.done ? 'Done' : s.subtitle}';
}

/// From the first step's line to THEN (Figma 692:48058).
const double _kThenGap = 26.0;

/// The numbered ring (Figma 692:48063).
const double _kRing = 32.0;

/// One line under THEN: a numbered ring (a green check when done), the
/// title, one line (or "Done") and a chevron (Figma 692:48062).
class _V3DayOneRow extends StatelessWidget {
  final int number;
  final V3DayOneStep step;
  final String semanticLabel;

  const _V3DayOneRow({
    super.key,
    required this.number,
    required this.step,
    required this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final numberStyle = V3Text.monoRow.copyWith(
      fontWeight: FontWeight.w400,
      color: V3Colors.graphite,
    );
    final scaled = MediaQuery.textScalerOf(
      context,
    ).scale(numberStyle.fontSize!);
    final ring = math.max(_kRing, scaled + V3Space.md);
    // NO-FRAME: a done step, a green ring with a white check and "Done"
    // (prototype `.d1-n.done`; no frame shows one).
    final done = step.done;
    return Semantics(
      container: true,
      button: true,
      label: semanticLabel,
      onTap: step.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: step.onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.md),
            child: Row(
              children: [
                Container(
                  width: ring,
                  height: ring,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? V3Colors.good : null,
                    border: done
                        ? null
                        : Border.all(
                            color: V3Colors.line,
                            width: V3Size.hairline,
                          ),
                  ),
                  child: done
                      ? V3Icons.of(
                          V3IconKey.check,
                          size: V3Size.weekDot,
                          color: V3Colors.paper,
                          excludeFromSemantics: true,
                        )
                      : Text('$number', style: numberStyle),
                ),
                const SizedBox(width: V3Space.cardPadding),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        step.title,
                        style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                      ),
                      const SizedBox(height: V3Space.xxs),
                      if (done)
                        Text(
                          'Done',
                          style: V3Text.secondary.copyWith(
                            fontWeight: FontWeight.w600,
                            color: V3Colors.goodTextOnBg,
                          ),
                        )
                      else
                        V3InlineMonoText(
                          text: step.subtitle,
                          proseStyle: V3Text.secondary.copyWith(
                            color: V3Colors.graphite,
                          ),
                          monoStyle: _monoLine(V3Colors.graphite),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: V3Space.cardPadding),
                V3Icons.of(
                  V3IconKey.chevronRight,
                  size: V3Size.addHeaderChevron,
                  color: V3Colors.ink,
                  excludeFromSemantics: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The picture place of a Day one page: the tab's illustration at 140,
/// left-aligned, then the 20 gap to the headline. On a short screen (under
/// 700 high) it shrinks to a fifth of the height so the headline stays in
/// view; the page scrolls for the rest. Decorative: the screen reader skips it.
class V3DayOnePicture extends StatelessWidget {
  /// One of the `V3Art` names.
  final String name;

  const V3DayOnePicture(this.name, {super.key});

  @override
  Widget build(BuildContext context) {
    final fit = MediaQuery.sizeOf(context).height / 5;
    final size = fit < V3Size.illustrationMedium
        ? fit
        : V3Size.illustrationMedium;
    return Padding(
      padding: const EdgeInsets.only(bottom: V3Space.pageMargin),
      child: Align(
        alignment: Alignment.centerLeft,
        child: V3Illustration(name, size: size),
      ),
    );
  }
}

/// An empty page built like a Day one page (change 68; prototype `wave10.js`
/// `emptyPage`, `style.css` `.dv-empty2`): the area's illustration at 140,
/// a headline (Bold 26), one line (graphite), HOW IT SHOWS over a ghost of
/// the row that will appear, then the one action.
class V3EmptyPage extends StatelessWidget {
  static const ValueKey<String> howItShowsKey = ValueKey<String>(
    'v3_empty_how_it_shows',
  );
  static const ValueKey<String> ghostKey = ValueKey<String>('v3_empty_ghost');

  /// One of the `V3Art` names.
  final String picture;
  final String headline;
  final String line;
  final V3GhostRow? ghost;
  final Widget? action;

  const V3EmptyPage({
    super.key,
    required this.picture,
    required this.headline,
    required this.line,
    this.ghost,
    this.action,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      V3DayOnePicture(picture),
      Semantics(
        header: true,
        child: Text(
          headline,
          style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
        ),
      ),
      const SizedBox(height: V3Space.navPadding),
      V3InlineMonoText(
        text: line,
        proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
        monoStyle: _monoLine(V3Colors.graphite),
      ),
      if (ghost != null) ...[
        const SizedBox(height: V3Space.pickerSectionTop),
        // Decoration: the screen reader skips the label and the ghost.
        ExcludeSemantics(
          child: Text(
            'HOW IT SHOWS',
            key: howItShowsKey,
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        ExcludeSemantics(
          child: Opacity(
            key: ghostKey,
            opacity: 0.55,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _V3DashedHairline(),
                ghost!,
                const _V3DashedHairline(),
              ],
            ),
          ),
        ),
      ],
      if (action != null) ...[const SizedBox(height: V3Space.lg), action!],
    ],
  );
}

/// The ghost of a row on an empty page (prototype `ghostRow`): a title, its
/// line and an optional word on the right, never tappable.
class V3GhostRow extends StatelessWidget {
  final String title;
  final String line;
  final String? trailing;

  const V3GhostRow({
    super.key,
    required this.title,
    required this.line,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: V3Space.md),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              V3InlineMonoText(
                text: title,
                proseStyle: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                monoStyle: V3Text.cardTitle.copyWith(
                  color: V3Colors.ink,
                  fontFamily: V3Text.monoFamily,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 2),
              V3InlineMonoText(
                text: line,
                proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                monoStyle: _monoLine(
                  V3Colors.graphite,
                ).copyWith(fontSize: V3Text.small.fontSize),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: V3Space.gridGap),
          Text(
            trailing!,
            style: V3Text.cardTitle.copyWith(color: V3Colors.graphite),
          ),
        ],
      ],
    ),
  );
}

/// A 1px dashed hairline in ghost grey (`.dv-ghost` borders).
class _V3DashedHairline extends StatelessWidget {
  const _V3DashedHairline();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: V3Size.hairline,
    child: CustomPaint(painter: _V3DashPainter()),
  );
}

class _V3DashPainter extends CustomPainter {
  const _V3DashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = V3Colors.ghost
      ..strokeWidth = size.height;
    const dash = 4.0, gap = 3.0;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + dash, size.width), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_V3DashPainter oldDelegate) => false;
}
