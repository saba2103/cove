import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;

import '../add/v3_inline_mono_text.dart';
import '../savings/v3_saving_detail_widgets.dart' show V3SavingBackButton;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';

/// The page shape the four Joining frames share (486:35319, 486:35379,
/// 486:35448, 486:35512): an optional back, the picture place, a caps
/// eyebrow, the big title, one line, then whatever the page needs (a card,
/// the two buttons) and a grey note.
///
/// Reading order follows the page: back, eyebrow, title, line, body,
/// buttons, note.
class V3JoinLayout extends StatelessWidget {
  static const ValueKey<String> backKey = ValueKey<String>('v3_join_back');

  /// PHASE 9: the frame's illustration replaces this line icon. Null for a
  /// page without a picture (Invite, 486:35379).
  final V3IconKey? picture;
  final String? eyebrow;
  final Color eyebrowColor;
  final Widget? eyebrowLeading;
  final String title;
  final String? line;
  final Widget? body;
  final Widget? actions;
  final String? note;
  final VoidCallback? onBack;
  final List<Widget> footer;

  const V3JoinLayout({
    super.key,
    this.picture,
    this.eyebrow,
    this.eyebrowColor = V3Colors.graphite,
    this.eyebrowLeading,
    required this.title,
    this.line,
    this.body,
    this.actions,
    this.note,
    this.onBack,
    this.footer = const [],
  });

  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    return Material(
      color: V3Colors.bg,
      child: V3Scaffold(
        hasBottomNav: false,
        topPadding: V3Scaffold.topPaddingFor(context),
        headerGap: V3Space.md,
        header: onBack == null
            ? null
            : _sorted(
                0,
                Align(
                  alignment: Alignment.centerLeft,
                  child: V3SavingBackButton(key: backKey, onTap: onBack!),
                ),
              ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (picture != null) ...[
              // The frames start the words about 350 down.
              SizedBox(height: onBack == null ? V3Space.xl + V3Space.pageMargin : 0),
              SizedBox(
                height: V3Size.illustrationLarge,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: V3Icons.of(
                    picture!,
                    size: V3Size.illustrationSmall,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
              const SizedBox(height: V3Space.xl),
            ],
            if (eyebrow != null) ...[
              _sorted(
                1,
                Row(
                  children: [
                    if (eyebrowLeading != null) ...[
                      eyebrowLeading!,
                      const SizedBox(width: V3Space.sm),
                    ],
                    Expanded(
                      child: Text(
                        eyebrow!.toUpperCase(),
                        style: V3Text.widgetCaps.copyWith(color: eyebrowColor),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: V3Space.sm),
            ],
            _sorted(
              2,
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                ),
              ),
            ),
            if (line != null) ...[
              const SizedBox(height: V3Space.gridGap),
              _sorted(
                3,
                V3InlineMonoText(
                  text: line!,
                  proseStyle: V3Text.secondary.copyWith(
                    color: V3Colors.graphite,
                  ),
                  monoStyle: V3Text.monoRow.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  ),
                ),
              ),
            ],
            if (body != null) ...[
              const SizedBox(height: V3Space.lg),
              _sorted(4, body!),
            ],
            if (actions != null) ...[
              const SizedBox(height: V3Space.pickerSectionTop),
              _sorted(5, actions!),
            ],
            if (note != null) ...[
              const SizedBox(height: V3Space.md),
              _sorted(
                6,
                V3InlineMonoText(
                  text: note!,
                  proseStyle: V3Text.small.copyWith(color: V3Colors.midText),
                  monoStyle: V3Text.monoSmall.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.midText,
                  ),
                ),
              ),
            ],
            for (final f in footer) _sorted(7, f),
          ],
        ),
      ),
    );
  }
}

/// The burnt and white buttons side by side (one burnt per screen, rule 2).
/// They stack when the words are large or the screen is narrow.
class V3JoinButtons extends StatelessWidget {
  final V3Button primary;
  final V3Button secondary;

  /// One above the other at any size (for a label too long for half width).
  final bool stacked;

  const V3JoinButtons({
    super.key,
    required this.primary,
    required this.secondary,
    this.stacked = false,
  });

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    return LayoutBuilder(
      builder: (context, c) {
        final stack = stacked || scale > 1.35 || c.maxWidth < V3Size.illustrationLarge * 1.5;
        if (stack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              primary,
              const SizedBox(height: V3Space.sheetTopPadding),
              secondary,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: primary),
            const SizedBox(width: V3Space.sheetTopPadding),
            Expanded(child: secondary),
          ],
        );
      },
    );
  }
}

/// A plain burnt line for a problem (rule 2: burnt for warnings).
class V3JoinProblemLine extends StatelessWidget {
  final String text;
  const V3JoinProblemLine(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        V3Icons.of(
          V3IconKey.alert,
          size: V3Size.fabIcon,
          color: V3Colors.burnt,
          excludeFromSemantics: true,
        ),
        const SizedBox(width: V3Space.sm),
        Expanded(
          child: V3InlineMonoText(
            text: text,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.burnt),
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.burnt,
            ),
          ),
        ),
      ],
    ),
  );
}
