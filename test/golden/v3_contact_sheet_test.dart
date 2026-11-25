import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/core/shape/cove_shape.dart';
import 'package:cove/core/utils/cove_currency_formatter.dart';
import 'package:cove/v3/charts/v3_charts.dart';
import 'package:cove/v3/shell/v3_nav.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

void _noop() {}
void _noopBool(bool _) {}
void _noopPlace(V3NavPlace _) {}

class _ContactSheetAvatarImage extends ImageProvider<_ContactSheetAvatarImage> {
  final ui.Image image;
  final String id;

  const _ContactSheetAvatarImage(this.image, this.id);

  @override
  Future<_ContactSheetAvatarImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<_ContactSheetAvatarImage>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _ContactSheetAvatarImage key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _ContactSheetAvatarImage && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

Future<ui.Image> _createPortraitFixture(
  WidgetTester tester, {
  required Color background,
  required Color foreground,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const s = 64.0;
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, s, s),
    Paint()..color = background,
  );
  canvas.drawCircle(
    const Offset(s / 2, 23),
    11,
    Paint()..color = foreground,
  );
  canvas.drawOval(
    const Rect.fromLTWH(12, 39, 40, 30),
    Paint()..color = foreground,
  );
  final picture = recorder.endRecording();
  final image = await tester.runAsync(() => picture.toImage(64, 64));
  picture.dispose();
  return image!;
}

final List<V3TimeSlotKind> _kContactDaySlots =
    List<V3TimeSlotKind>.generate(68, (i) {
      final hour = 6.0 + i * 0.25;
      if ((hour >= 11.0 && hour < 12.0) ||
          (hour >= 13.0 && hour < 14.0) ||
          (hour >= 16.0 && hour < 17.0) ||
          (hour >= 19.0 && hour < 19.5)) {
        return V3TimeSlotKind.plan;
      }
      if ((hour >= 6.0 && hour < 8.5) ||
          (hour >= 18.0 && hour < 19.0) ||
          (hour >= 20.0 && hour < 21.5) ||
          (hour >= 22.0 && hour <= 23.0)) {
        return V3TimeSlotKind.routine;
      }
      if ((hour >= 19.5 && hour < 20.0) || (hour >= 21.5 && hour < 22.0)) {
        return V3TimeSlotKind.freeTogether;
      }
      return V3TimeSlotKind.quiet;
    });

/// Wraps a `393dp`-wide phone-column artboard on the contact sheet.
class _ArtboardColumn extends StatelessWidget {
  final String badge;
  final String title;
  final List<Widget> children;

  const _ArtboardColumn({
    required this.badge,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: V3Size.frameDesignWidth,
      child: DecoratedBox(
        decoration: CoveShape.decoration(
          V3Radius.sheet,
          color: V3Colors.bg,
          smoothing: V3Radius.smoothing,
        ),
        child: Padding(
          padding: const EdgeInsets.all(V3Space.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    title,
                    style: V3Text.cardTitle.copyWith(
                      fontWeight: FontWeight.w700,
                      color: V3Colors.ink,
                    ),
                  ),
                  Text(
                    badge,
                    style: V3Text.monoCaps.copyWith(color: V3Colors.burnt),
                  ),
                ],
              ),
              const SizedBox(height: V3Space.gridGap),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

Widget _buildV3ContactSheet({
  required ImageProvider sabaPortrait,
  required ImageProvider ancyPortrait,
}) {
  final couple = <V3AvatarPerson>[
    V3AvatarPerson(name: 'Saba', imageProvider: sabaPortrait),
    V3AvatarPerson(name: 'Ancy', imageProvider: ancyPortrait),
  ];
  const initialsCouple = <V3AvatarPerson>[
    V3AvatarPerson(name: 'Saba'),
    V3AvatarPerson(name: 'Ancy'),
  ];
  final shares = largestRemainderShares(const <num>[207363, 19000, 323637]);

  return ColoredBox(
    color: V3Colors.line,
    child: Padding(
      padding: const EdgeInsets.all(V3Space.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top banner
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Cove v3 · Phase 0 Contact Sheet',
                style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
              ),
              const SizedBox(width: V3Space.md),
              Text(
                'V3.0b Typography & Amounts · V3.0c Surfaces · V3.0d Charts · V3.0e Nav (393dp columns, light only)',
                style: V3Text.secondary.copyWith(color: V3Colors.graphite),
              ),
            ],
          ),
          const SizedBox(height: V3Space.pageMargin),

          // Three 393dp design-width columns side by side
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ===============================================================
              // COLUMN 1: V3.0b Type & Amounts + V3.0e Floating Nav States
              // ===============================================================
              _ArtboardColumn(
                badge: 'V3.0B + V3.0E',
                title: 'Type, amounts & nav',
                children: [
                  const V3Section(
                    label: 'Hero and short amounts',
                    readout: 'CoveAmount',
                  ),
                  const SizedBox(height: V3Space.sm),
                  V3WidgetCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Free at 7:30.',
                          style: V3Text.headline.copyWith(color: V3Colors.ink),
                        ),
                        Text(
                          'Movie night?',
                          style: V3Text.headline.copyWith(
                            color: V3Colors.ghostLarge,
                          ),
                        ),
                        const SizedBox(height: V3Space.sm),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            CoveAmount(
                              amount: 550000,
                              style: V3Text.monoHero,
                              color: V3Colors.ink,
                            ),
                            CoveAmount(
                              amount: 14,
                              symbol: '',
                              style: V3Text.monoBig,
                              color: V3Colors.ink,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: V3Space.sm),
                  V3WidgetCard(
                    variant: V3CardVariant.mist,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Wrap(
                          spacing: V3Space.gridGap,
                          runSpacing: V3Space.xs,
                          children: [
                            CoveAmount(
                              amount: 842,
                              compact: true,
                              style: V3Text.monoCard,
                              color: V3Colors.ink,
                            ),
                            CoveAmount(
                              amount: 38420,
                              compact: true,
                              style: V3Text.monoCard,
                              color: V3Colors.ink,
                            ),
                            CoveAmount(
                              amount: 145907,
                              compact: true,
                              style: V3Text.monoCard,
                              color: V3Colors.billsText,
                            ),
                            CoveAmount(
                              amount: 2330000,
                              compact: true,
                              style: V3Text.monoCard,
                              color: V3Colors.goodText,
                            ),
                            CoveAmount(
                              amount: -2340,
                              compact: true,
                              style: V3Text.monoCard,
                              color: V3Colors.burnt,
                            ),
                          ],
                        ),
                        const SizedBox(height: V3Space.xs),
                        Text(
                          'Largest-remainder shares: ${shares[0]}% · ${shares[1]}% · ${shares[2]}%',
                          style: V3Text.monoSmall.copyWith(
                            color: V3Colors.graphite,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: V3Space.gridGap),
                  const V3Section(
                    label: 'V3Text scale',
                    readout: '19 styles',
                  ),
                  const SizedBox(height: V3Space.sm),
                  V3WidgetCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final entry in V3Text.allStyles.entries)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: V3Space.xxs,
                            ),
                            child:
                                (entry.key == 'monoHero' ||
                                    entry.key == 'monoBig')
                                ? Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.baseline,
                                    textBaseline: TextBaseline.alphabetic,
                                    children: [
                                      Text(
                                        entry.key,
                                        style: V3Text.monoSmall.copyWith(
                                          color: V3Colors.graphite,
                                        ),
                                      ),
                                      Text(
                                        '₹842',
                                        style: entry.value.copyWith(
                                          color: V3Colors.ink,
                                        ),
                                      ),
                                    ],
                                  )
                                : Text(
                                    '${entry.key} · ₹842',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: entry.value.copyWith(
                                      color: V3Colors.ink,
                                    ),
                                  ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: V3Space.gridGap),
                  const V3Section(
                    label: 'Floating nav states',
                    readout: 'V3Nav · 4 places',
                  ),
                  const SizedBox(height: V3Space.sm),
                  for (final place in V3NavPlace.values) ...[
                    V3Nav(
                      selected: place,
                      onSelect: _noopPlace,
                      onAdd: _noop,
                      includeMargins: false,
                    ),
                    if (place != V3NavPlace.more)
                      const SizedBox(height: V3Space.sm),
                  ],
                ],
              ),
              const SizedBox(width: V3Space.pageMargin),

              // ===============================================================
              // COLUMN 2: V3.0c Core Surfaces & Interactive Primitives
              // ===============================================================
              _ArtboardColumn(
                badge: 'V3.0C',
                title: 'Core surfaces & controls',
                children: [
                  // V3Scaffold header + V3PageHeader + V3HeaderMonthPill + V3HeaderIconButton + V3AvatarStack
                  V3PageHeader(
                    title: 'Home',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        V3AvatarStack(people: couple),
                        const SizedBox(width: V3Space.xs),
                        V3HeaderIconButton.settings(onTap: _noop),
                      ],
                    ),
                  ),
                  const SizedBox(height: V3Space.sm),
                  V3PageHeader(
                    title: 'Spends',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const V3HeaderMonthPill(
                          label: 'October',
                          onTap: _noop,
                        ),
                        const SizedBox(width: V3Space.xxs),
                        V3HeaderIconButton.add(onTap: _noop),
                      ],
                    ),
                  ),
                  const SizedBox(height: V3Space.gridGap),

                  // V3WidgetCard 4 variants
                  const V3Section(
                    label: 'Widget cards',
                    readout: '4 variants',
                  ),
                  const SizedBox(height: V3Space.sm),
                  Row(
                    children: [
                      Expanded(
                        child: V3WidgetCard(
                          variant: V3CardVariant.paper,
                          onTap: _noop,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'PAPER',
                                style: V3Text.widgetCaps.copyWith(
                                  color: V3Colors.graphite,
                                ),
                              ),
                              const SizedBox(height: V3Space.xxs),
                              const CoveAmount(
                                amount: 11580,
                                compact: true,
                                style: V3Text.monoCard,
                                color: V3Colors.ink,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: V3Space.gridGap),
                      Expanded(
                        child: V3WidgetCard(
                          variant: V3CardVariant.mist,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'MIST',
                                style: V3Text.widgetCaps.copyWith(
                                  color: V3Colors.graphite,
                                ),
                              ),
                              const SizedBox(height: V3Space.xxs),
                              const CoveAmount(
                                amount: 27500,
                                compact: true,
                                style: V3Text.monoCard,
                                color: V3Colors.ink,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.sm),
                  Row(
                    children: [
                      Expanded(
                        child: V3WidgetCard(
                          variant: V3CardVariant.burnt,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'BURNT',
                                style: V3Text.widgetCaps.copyWith(
                                  color: V3Colors.paper,
                                ),
                              ),
                              const SizedBox(height: V3Space.xxs),
                              Text(
                                '4 yrs 2 mo',
                                style: V3Text.planTitle.copyWith(
                                  color: V3Colors.paper,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: V3Space.gridGap),
                      Expanded(
                        child: V3WidgetCard(
                          variant: V3CardVariant.goodTint,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  V3Icons.of(
                                    V3IconKey.tick,
                                    size: V3Size.chevron,
                                    color: V3Colors.good,
                                    excludeFromSemantics: true,
                                  ),
                                  const SizedBox(width: V3Space.xs),
                                  Text(
                                    'GOOD-TINT',
                                    style: V3Text.widgetCaps.copyWith(
                                      color: V3Colors.goodText,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: V3Space.xxs),
                              Text(
                                'All paid!',
                                style: V3Text.planTitle.copyWith(
                                  color: V3Colors.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.gridGap),

                  // V3Button & V3Chip & V3AvatarStack sizes
                  const V3Section(
                    label: 'Buttons, chips & avatars',
                    readout: 'V3Button · V3Chip',
                  ),
                  const SizedBox(height: V3Space.sm),
                  const V3Button.primary(
                    label: 'Save changes',
                    expand: true,
                    onPressed: _noop,
                  ),
                  const SizedBox(height: V3Space.xs),
                  Row(
                    children: [
                      const Expanded(
                        child: V3Button.secondary(
                          size: V3ButtonSize.compact,
                          label: 'Cancel',
                          expand: true,
                          onPressed: _noop,
                        ),
                      ),
                      const SizedBox(width: V3Space.sm),
                      const Expanded(
                        child: V3Button.primary(
                          size: V3ButtonSize.compact,
                          label: 'Disabled',
                          expand: true,
                          onPressed: null,
                        ),
                      ),
                      const SizedBox(width: V3Space.xs),
                      V3Button.quiet(
                        label: 'See all',
                        trailing: V3Icons.of(
                          V3IconKey.arrowRight,
                          size: V3Size.linkArrow,
                          color: V3Colors.midText,
                          excludeFromSemantics: true,
                        ),
                        onPressed: _noop,
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.xs),
                  Wrap(
                    spacing: V3Space.xs,
                    runSpacing: V3Space.xs,
                    children: [
                      const V3Chip(
                        label: 'Groceries',
                        selected: true,
                        onSelected: _noopBool,
                      ),
                      const V3Chip(
                        label: 'Eating out',
                        selected: false,
                        onSelected: _noopBool,
                      ),
                      const V3Chip.solid(
                        label: 'Spends',
                        selected: true,
                        onSelected: _noopBool,
                      ),
                      const V3Chip.solid(
                        label: 'Daily',
                        selected: false,
                        onSelected: _noopBool,
                      ),
                      V3Chip(
                        label: 'Both of you',
                        selected: true,
                        hasLeadingAvatar: true,
                        leading: V3AvatarStack(
                          size: V3AvatarSize.s24,
                          people: couple,
                        ),
                        onSelected: _noopBool,
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.xs),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      V3AvatarStack(size: V3AvatarSize.s20, people: couple),
                      V3AvatarStack(size: V3AvatarSize.s24, people: couple),
                      V3AvatarStack(size: V3AvatarSize.s28, people: couple),
                      V3AvatarStack(size: V3AvatarSize.s32, people: couple),
                      const V3AvatarStack(
                        size: V3AvatarSize.s28,
                        people: initialsCouple,
                      ),
                      const V3AvatarStack(
                        size: V3AvatarSize.s32,
                        people: [V3AvatarPerson(name: 'Saba')],
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.gridGap),

                  // V3Row variants
                  const V3Section(
                    label: 'List and door rows',
                    readout: 'V3Row',
                  ),
                  V3Row(
                    showTopSeparator: true,
                    leading: V3AvatarStack(people: couple),
                    title: 'Namdhari’s Fresh',
                    subLine: 'Groceries · both of you · UPI',
                    trailing: const CoveAmount(
                      amount: 842,
                      style: V3Text.monoAmount,
                      color: V3Colors.ink,
                    ),
                    onTap: _noop,
                  ),
                  V3Row(
                    leadingIcon: V3Icons.of(
                      V3IconKey.calendar,
                      size: V3Space.pageMargin,
                      excludeFromSemantics: true,
                    ),
                    title: 'Calendar',
                    subLine: '4 plans today · Call with Amma, 7 PM',
                    trailing: V3Icons.of(
                      V3IconKey.chevronRight,
                      size: V3Size.chevron,
                      color: V3Colors.midMark,
                      excludeFromSemantics: true,
                    ),
                    onTap: _noop,
                  ),
                  const SizedBox(height: V3Space.gridGap),

                  // V3Sheet + V3Toast
                  const V3Section(
                    label: 'Sheet and toast',
                    readout: 'V3Sheet · V3Toast',
                  ),
                  const SizedBox(height: V3Space.sm),
                  DecoratedBox(
                    decoration: CoveShape.decoration(
                      V3Radius.sheet,
                      color: V3Colors.scrim,
                      smoothing: V3Radius.smoothing,
                    ),
                    child: const Padding(
                      padding: EdgeInsets.only(top: V3Space.md),
                      child: V3Sheet(
                        capsLabel: 'ADD',
                        title: 'What are you adding?',
                        onDismiss: _noop,
                        child: Wrap(
                          spacing: V3Space.sm,
                          children: [
                            V3Chip(label: 'Spend', selected: true),
                            V3Chip(label: 'Saving', selected: false),
                            V3Chip(label: 'Plan', selected: false),
                            V3Chip(label: 'To-do', selected: false),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: V3Space.sm),
                  const Center(
                    child: V3Toast(
                      message: 'Saved ₹842 at Namdhari’s',
                      onUndo: _noop,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: V3Space.pageMargin),

              // ===============================================================
              // COLUMN 3: V3.0d Pure Charts Kit (All 9 Widgets)
              // ===============================================================
              _ArtboardColumn(
                badge: 'V3.0D',
                title: 'Charts kit (9 widgets)',
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: V3WidgetCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '1 · V3TICKBAR',
                                style: V3Text.widgetCaps.copyWith(
                                  color: V3Colors.graphite,
                                ),
                              ),
                              const SizedBox(height: V3Space.sm),
                              const V3TickBar(
                                count: 28,
                                filledShare: 38420 / 50000,
                                color: V3Colors.ink,
                                height: V3Size.spentTrackHeight,
                                trackColor: V3Colors.mist,
                                trackPadding: EdgeInsets.symmetric(
                                  horizontal: V3Space.sm,
                                ),
                                expand: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: V3Space.gridGap),
                      Expanded(
                        child: V3WidgetCard(
                          variant: V3CardVariant.burnt,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '7 · V3CANDLES',
                                style: V3Text.widgetCaps.copyWith(
                                  color: V3Colors.paper,
                                ),
                              ),
                              const SizedBox(height: V3Space.gridGap),
                              const V3Candles.onBurnt(
                                counts: [
                                  48,
                                  44,
                                  40,
                                  34,
                                  28,
                                  22,
                                  16,
                                  11,
                                  8,
                                  5,
                                  3,
                                  1,
                                ],
                                paidCount: 3,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.sm),
                  const V3Section(
                    label: '2 · V3SplitBars',
                    readout: 'Income split',
                  ),
                  const SizedBox(height: V3Space.xs),
                  const V3SplitBars(
                    items: [
                      V3SplitBarItem(
                        label: 'Left',
                        amount: 207363,
                        barColor: V3Colors.burnt,
                      ),
                      V3SplitBarItem(
                        label: 'Saved',
                        amount: 19000,
                        barColor: V3Colors.good,
                        amountColor: V3Colors.goodTextOnBg,
                      ),
                      V3SplitBarItem(
                        label: 'Others',
                        amount: 38420,
                        barColor: V3Colors.ink,
                      ),
                      V3SplitBarItem(
                        label: 'Loans',
                        amount: 139310,
                        barColor: V3Colors.midMark,
                        amountColor: V3Colors.graphite,
                      ),
                      V3SplitBarItem(
                        label: 'Bills',
                        amount: 145907,
                        barColor: V3Colors.billsFillMark,
                        amountColor: V3Colors.billsText,
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.sm),
                  const V3WidgetCard(
                    variant: V3CardVariant.mist,
                    child: V3ArcGauge(
                      progress: 27500 / 40000,
                      nextShare: 31500 / 40000,
                      centerSemanticValue: '₹27.5K',
                      center: CoveAmount(
                        amount: 27500,
                        compact: true,
                        style: V3Text.monoWidget,
                        color: V3Colors.ink,
                      ),
                      leftLabel: '3 · V3ArcGauge',
                      leftValue: '₹40K',
                      rightLabel: 'By when',
                      rightValue: 'Jan 2027',
                    ),
                  ),
                  const SizedBox(height: V3Space.sm),
                  V3WidgetCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '4 · V3TIMESTRIP',
                          style: V3Text.widgetCaps.copyWith(
                            color: V3Colors.graphite,
                          ),
                        ),
                        const SizedBox(height: V3Space.xs),
                        const V3TimeStrip(pinHour: 19.0),
                      ],
                    ),
                  ),
                  const SizedBox(height: V3Space.sm),
                  V3WidgetCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '5 · V3DAYRING & 6 · V3WEEKDOTS',
                          style: V3Text.widgetCaps.copyWith(
                            color: V3Colors.graphite,
                          ),
                        ),
                        const SizedBox(height: V3Space.sm),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            V3DayRing(
                              remainingShare: 0.31,
                              isDone: false,
                              timeLeftText: '5h 30m left',
                            ),
                            V3DayRing(
                              remainingShare: 0.11,
                              isDone: false,
                              isUrgent: true,
                              timeLeftText: '1h 30m left',
                            ),
                            V3DayRing(
                              remainingShare: 0.0,
                              isDone: true,
                              timeLeftText: 'Done',
                            ),
                          ],
                        ),
                        const SizedBox(height: V3Space.sm),
                        const V3WeekDots(
                          states: [
                            V3WeekDotState.ticked,
                            V3WeekDotState.ticked,
                            V3WeekDotState.today,
                            V3WeekDotState.empty,
                            V3WeekDotState.empty,
                            V3WeekDotState.empty,
                            V3WeekDotState.empty,
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: V3Space.sm),
                  V3WidgetCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '8 · V3FREESTRIP',
                          style: V3Text.widgetCaps.copyWith(
                            color: V3Colors.graphite,
                          ),
                        ),
                        const SizedBox(height: V3Space.xs),
                        V3FreeStrip(
                          slots: _kContactDaySlots,
                          nowIndex: 50,
                          showLegend: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: V3Space.sm),
                  V3WidgetCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '9 · V3GROWTHBARS',
                          style: V3Text.widgetCaps.copyWith(
                            color: V3Colors.graphite,
                          ),
                        ),
                        const SizedBox(height: V3Space.xs),
                        const V3GrowthBars(
                          pastPutIn: [392000, 449000, 506000, 563000, 601000],
                          pastWorth: [399000, 462500, 528800, 597300, 648500],
                          futureWorth: [
                            716000,
                            858000,
                            1008000,
                            1168000,
                            1337000,
                            1517000,
                            1708000,
                            1911000,
                            2030000,
                          ],
                          projectionSuffix: "by Dec '30",
                          startLabel: "Nov '25",
                          endLabel: 'At this pace',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

void main() {
  group('v3 golden harness contract', () {
    test('kV3GoldenWidths uses 320 / 411 / 840 from CoveWidth and screens use 1.0 + 2.0 text scales', () {
      expect(
        kV3GoldenWidths,
        equals(const <Size>[CoveWidth.cover, CoveWidth.phone, CoveWidth.wide]),
      );
      expect(
        kV3GoldenWidths.map((s) => s.width).toList(),
        equals(<double>[320, 411, 840]),
      );
      expect(kV3ScreenTextScales, equals(const <double>[1.0, 2.0]));
    });

    testWidgets('v3ScreenGoldenMatrix runs light-only at 320/411/840 × 1.0/2.0 with fixed clock', (tester) async {
      final recorded = <(String, double, double, Brightness, DateTime)>[];

      await v3ScreenGoldenMatrix(
        tester,
        'sample_screen',
        Builder(
          builder: (context) {
            recorded.add((
              'ctx',
              MediaQuery.sizeOf(context).width,
              MediaQuery.textScalerOf(context).scale(1.0),
              Theme.of(context).brightness,
              clock.now(),
            ));
            return V3Scaffold(
              header: const V3PageHeader(title: 'Home'),
              body: V3WidgetCard(
                child: Text(
                  'Sample screen body',
                  style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                ),
              ),
            );
          },
        ),
        onCapture: (tester, goldenPath, size, scale) async {
          recorded.add((
            goldenPath,
            size.width,
            scale,
            Brightness.light,
            clock.now(),
          ));
        },
      );

      final capturedPaths = recorded
          .where((r) => r.$1 != 'ctx')
          .map((r) => r.$1)
          .toList();
      expect(
        capturedPaths,
        equals(<String>[
          'goldens/sample_screen.320dp.light.png',
          'goldens/sample_screen.320dp.2x.light.png',
          'goldens/sample_screen.411dp.light.png',
          'goldens/sample_screen.411dp.2x.light.png',
          'goldens/sample_screen.840dp.light.png',
          'goldens/sample_screen.840dp.2x.light.png',
        ]),
      );

      final ctxEntries = recorded.where((r) => r.$1 == 'ctx').toList();
      expect(ctxEntries, hasLength(6));
      for (final entry in ctxEntries) {
        expect(entry.$4, equals(Brightness.light));
        expect(entry.$5, equals(kDefaultGoldenClock.now()));
      }
      expect(
        ctxEntries.map((e) => (e.$2, e.$3)).toList(),
        equals(<(double, double)>[
          (320, 1.0),
          (320, 2.0),
          (411, 1.0),
          (411, 2.0),
          (840, 1.0),
          (840, 2.0),
        ]),
      );
    });

    testWidgets('v3AtomGoldenMatrix runs light-only at 320/411/840 × 1.0 only (no 2.0 variant)', (tester) async {
      final captured = <(String, double, double)>[];

      await v3AtomGoldenMatrix(
        tester,
        'sample_atom',
        () => const V3Button.primary(label: 'Save changes', onPressed: _noop),
        height: 120,
        onCapture: (tester, goldenPath, size, scale) async {
          captured.add((goldenPath, size.width, scale));
        },
      );

      expect(
        captured,
        equals(<(String, double, double)>[
          ('goldens/sample_atom.320dp.light.png', 320, 1.0),
          ('goldens/sample_atom.411dp.light.png', 411, 1.0),
          ('goldens/sample_atom.840dp.light.png', 840, 1.0),
        ]),
      );
    });
  });

  testWidgets('v3 contact sheet renders every V3.0b-e primitive into build/v3_contact_sheet.png', (tester) async {
    await loadV3GoldenAssets(tester);

    final sabaImg = await _createPortraitFixture(
      tester,
      background: const Color(0xFFD4D4D0),
      foreground: const Color(0xFF2B2B29),
    );
    final ancyImg = await _createPortraitFixture(
      tester,
      background: const Color(0xFFC2C2BE),
      foreground: const Color(0xFF474744),
    );
    addTearDown(() {
      sabaImg.dispose();
      ancyImg.dispose();
    });

    final boundaryKey = GlobalKey();
    const sheetSize = Size(1300, 1780);
    tester.view
      ..physicalSize = sheetSize * 2
      ..devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await withClock(kDefaultGoldenClock, () async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: sheetSize,
            textScaler: TextScaler.linear(1.0),
            disableAnimations: true,
          ),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            home: Scaffold(
              backgroundColor: V3Colors.line,
              body: SingleChildScrollView(
                scrollDirection: Axis.vertical,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: RepaintBoundary(
                    key: boundaryKey,
                    child: _buildV3ContactSheet(
                      sabaPortrait: _ContactSheetAvatarImage(sabaImg, 'saba'),
                      ancyPortrait: _ContactSheetAvatarImage(ancyImg, 'ancy'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    });

    expect(tester.takeException(), isNull);

    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(boundaryKey),
    );
    final pngBytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return byteData!.buffer.asUint8List();
    });

    expect(pngBytes, isNotNull);
    final outFile = File('build/v3_contact_sheet.png');
    outFile.parent.createSync(recursive: true);
    outFile.writeAsBytesSync(pngBytes!);

    expect(outFile.existsSync(), isTrue);
    expect(outFile.lengthSync(), greaterThan(50000));
  });
}
