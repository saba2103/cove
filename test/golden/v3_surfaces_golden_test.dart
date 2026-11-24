import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/core/shape/cove_shape.dart';
import 'package:cove/core/utils/cove_currency_formatter.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

void _noop() {}
void _noopBool(bool _) {}

const _kMonthNames = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class _GoldenAvatarImage extends ImageProvider<_GoldenAvatarImage> {
  final ui.Image image;
  final String id;

  const _GoldenAvatarImage(this.image, this.id);

  @override
  Future<_GoldenAvatarImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<_GoldenAvatarImage>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _GoldenAvatarImage key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _GoldenAvatarImage && other.id == id;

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

Future<void> _pumpV3LightMatrix(
  WidgetTester tester,
  String name,
  Widget Function() buildSurface, {
  double height = 840,
}) async {
  await loadCoveFonts();
  const widths = <(String, double)>[
    ('320dp', 320),
    ('411dp', 411),
    ('840dp', 840),
  ];

  await withClock(kDefaultGoldenClock, () async {
    for (final (tag, w) in widths) {
      final size = Size(w, height);
      final originalOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exceptionAsString().contains('A RenderFlex overflowed by')) {
          fail('Layout overflow in $name.$tag.light: ${details.exceptionAsString()}');
        }
        originalOnError?.call(details);
      };

      try {
        tester.view
          ..physicalSize = size * 2
          ..devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: size,
              padding: const EdgeInsets.only(top: 44, bottom: 16),
              textScaler: const TextScaler.linear(1.0),
            ),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: buildSurface(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/$name.$tag.light.png'),
        );
      } finally {
        FlutterError.onError = originalOnError;
      }
    }
  });
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets(
    '1. V3Scaffold & V3PageHeader variants at 320, 411, 840 (light only)',
    (tester) async {
      final sabaImg = await _createPortraitFixture(
        tester,
        background: V3Colors.graphite,
        foreground: V3Colors.paper,
      );
      final ancyImg = await _createPortraitFixture(
        tester,
        background: V3Colors.ink,
        foreground: V3Colors.paper,
      );
      addTearDown(sabaImg.dispose);
      addTearDown(ancyImg.dispose);

      await _pumpV3LightMatrix(
        tester,
        'v3_scaffold_and_headers',
        height: 780,
        () {
          final now = clock.now();
          final monthName = _kMonthNames[now.month - 1];

          return V3Scaffold(
            header: V3PageHeader(
              title: 'Spends',
              trailing: V3HeaderMonthPill(
                label: monthName,
                onTap: _noop,
              ),
            ),
            bottomBar: Padding(
              padding: const EdgeInsets.only(
                left: V3Space.pageMargin,
                right: V3Space.pageMargin,
                bottom: V3Space.pageMargin,
              ),
              child: CoveMaxWidth(
                child: Container(
                  height: V3Size.navBarHeight,
                  decoration: CoveShape.decoration(
                    V3Radius.navBar,
                    color: V3Colors.paper,
                    shadows: V3Shadow.bar,
                    smoothing: V3Radius.smoothing,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'Nav clearance slot (64dp bar + 20dp margin)',
                    style: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
                ),
              ),
            ),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                V3WidgetCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'HEADER TRAILING VARIANTS',
                        style: V3Text.widgetCaps.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
                      const SizedBox(height: V3Space.md),
                      V3PageHeader(
                        title: 'Home',
                        subtitle: 'Day ${now.day} of $monthName',
                        trailing: V3AvatarStack(
                          size: V3AvatarSize.s28,
                          ringColor: V3Colors.paper,
                          onTap: _noop,
                          people: [
                            V3AvatarPerson(
                              name: 'Saba',
                              imageProvider: _GoldenAvatarImage(sabaImg, 'saba'),
                            ),
                            V3AvatarPerson(
                              name: 'Ancy',
                              imageProvider: _GoldenAvatarImage(ancyImg, 'ancy'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: V3Space.md),
                      V3PageHeader(
                        title: 'Lists',
                        trailing: V3HeaderIconButton.add(onTap: _noop),
                      ),
                      const SizedBox(height: V3Space.md),
                      V3PageHeader(
                        title: 'More',
                        trailing: V3HeaderIconButton.settings(
                          filled: false,
                          onTap: _noop,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );

  testWidgets(
    '2. V3WidgetCard variants (paper, mist, burnt, goodTint) at 320, 411, 840 (light only)',
    (tester) async {
      await _pumpV3LightMatrix(
        tester,
        'v3_widget_cards',
        height: 820,
        () {
          final now = clock.now();
          final monthName = _kMonthNames[now.month - 1];

          return V3Scaffold(
            hasBottomNav: false,
            header: const V3PageHeader(title: 'Cards'),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                V3WidgetCard(
                  variant: V3CardVariant.paper,
                  semanticLabel: 'Spends widget',
                  onTap: _noop,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SPENT',
                        style: V3Text.widgetCaps.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
                      const SizedBox(height: V3Space.sm),
                      const CoveAmount(
                        amount: 38420,
                        compact: true,
                        style: V3Text.monoWidget,
                        color: V3Colors.burnt,
                      ),
                      const SizedBox(height: V3Space.xs),
                      Text(
                        'of ${formatCoveCurrency(50000, '₹', compact: true)} $monthName budget',
                        style: V3Text.small.copyWith(color: V3Colors.graphite),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: V3Space.gridGap),
                V3WidgetCard(
                  variant: V3CardVariant.mist,
                  onTap: _noop,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bills',
                        style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                      ),
                      const SizedBox(height: V3Space.xs),
                      Text(
                        '${formatCoveCurrency(3600, '₹', compact: true)} left of ${formatCoveCurrency(146000, '₹', compact: true)}',
                        style: V3Text.small.copyWith(color: V3Colors.graphite),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: V3Space.gridGap),
                V3WidgetCard(
                  variant: V3CardVariant.burnt,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'LOAN-FREE IN',
                        style: V3Text.widgetCaps.copyWith(
                          color: V3Colors.paper,
                        ),
                      ),
                      const SizedBox(height: V3Space.sm),
                      const CoveAmount(
                        amount: 2330000,
                        compact: true,
                        style: V3Text.monoCard,
                        color: V3Colors.paper,
                      ),
                      const SizedBox(height: V3Space.xs),
                      Text(
                        'Left as of day ${now.day}',
                        style: V3Text.small.copyWith(color: V3Colors.paper),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: V3Space.gridGap),
                V3WidgetCard(
                  variant: V3CardVariant.goodTint,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bills',
                        style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                      ),
                      const SizedBox(height: V3Space.xs),
                      Text(
                        '${formatCoveCurrency(146000, '₹', compact: true)} paid for $monthName',
                        style: V3Text.small.copyWith(
                          color: V3Colors.goodText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );

  testWidgets(
    '3. V3Button & V3Chip variants at 320, 411, 840 (light only)',
    (tester) async {
      await _pumpV3LightMatrix(
        tester,
        'v3_buttons_and_chips',
        height: 860,
        () => V3Scaffold(
          hasBottomNav: false,
          header: const V3PageHeader(title: 'Actions'),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const V3Section(label: 'Buttons', readout: '54dp · r27'),
              const SizedBox(height: V3Space.sm),
              const V3Button.primary(
                label: 'Save changes',
                expand: true,
                onPressed: _noop,
              ),
              const SizedBox(height: V3Space.gridGap),
              const V3Button.secondary(
                label: 'Keep it',
                expand: true,
                onPressed: _noop,
              ),
              const SizedBox(height: V3Space.gridGap),
              Wrap(
                spacing: V3Space.gridGap,
                runSpacing: V3Space.sm,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: const [
                  V3Button.quiet(
                    label: 'See all',
                    trailing: Icon(Icons.arrow_forward_rounded),
                    foregroundColor: V3Colors.midText,
                    onPressed: _noop,
                  ),
                  V3Button.primary(
                    label: 'Disabled',
                    onPressed: null,
                  ),
                ],
              ),
              const SizedBox(height: V3Space.lg),
              const V3Section(label: 'Paid with', readout: '36dp · r18'),
              const SizedBox(height: V3Space.xs),
              Wrap(
                spacing: V3Space.sm,
                runSpacing: V3Space.xs,
                children: const [
                  V3Chip(
                    label: 'UPI',
                    selected: false,
                    onSelected: _noopBool,
                  ),
                  V3Chip(
                    label: 'HDFC Regalia',
                    selected: true,
                    onSelected: _noopBool,
                  ),
                  V3Chip(
                    label: 'Cash',
                    selected: false,
                    onSelected: _noopBool,
                  ),
                ],
              ),
              const SizedBox(height: V3Space.md),
              const V3Section(label: 'View tabs', readout: 'ink fill'),
              const SizedBox(height: V3Space.xs),
              Wrap(
                spacing: V3Space.sm,
                runSpacing: V3Space.xs,
                children: const [
                  V3Chip.solid(
                    label: 'Categories',
                    selected: true,
                    onSelected: _noopBool,
                  ),
                  V3Chip.solid(
                    label: 'Daily',
                    selected: false,
                    onSelected: _noopBool,
                  ),
                  V3Chip.solid(
                    label: 'All',
                    count: 14,
                    selected: false,
                    onSelected: _noopBool,
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );

  testWidgets(
    '4. V3Section, V3Row, and V3AvatarStack at 320, 411, 840 (light only)',
    (tester) async {
      final sabaImg = await _createPortraitFixture(
        tester,
        background: V3Colors.graphite,
        foreground: V3Colors.paper,
      );
      final ancyImg = await _createPortraitFixture(
        tester,
        background: V3Colors.ink,
        foreground: V3Colors.paper,
      );
      addTearDown(sabaImg.dispose);
      addTearDown(ancyImg.dispose);

      await _pumpV3LightMatrix(
        tester,
        'v3_sections_rows_avatars',
        height: 880,
        () {
          final now = clock.now();
          final monthShort = _kMonthNames[now.month - 1].substring(0, 3);

          return V3Scaffold(
            hasBottomNav: false,
            header: const V3PageHeader(title: 'Rows'),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                V3Section(
                  label: 'Biggest spends',
                  readout: formatCoveCurrency(12840, '₹'),
                ),
                V3Row(
                  title: 'Your profile',
                  subLine: 'Name, photo, phone',
                  leadingIcon: const Icon(Icons.person_outline_rounded),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    size: V3Size.chevron,
                    color: V3Colors.midMark,
                  ),
                  onTap: _noop,
                ),
                V3Row(
                  title: 'Fresh groceries',
                  subLine: '$monthShort ${now.day} · both of you · UPI',
                  leading: V3AvatarStack(
                    size: V3AvatarSize.s28,
                    people: [
                      V3AvatarPerson(
                        name: 'Saba',
                        imageProvider: _GoldenAvatarImage(sabaImg, 'saba'),
                      ),
                    ],
                  ),
                  trailing: const CoveAmount(
                    amount: 1840,
                    style: V3Text.monoAmount,
                    color: V3Colors.ink,
                  ),
                  onTap: _noop,
                ),
                const V3Row(
                  title: 'Car insurance',
                  subLine: 'Due Oct 22',
                  trailing: CoveAmount(
                    amount: 10080,
                    style: V3Text.monoAmount,
                    color: V3Colors.billsText,
                  ),
                  showSeparator: false,
                ),
                const SizedBox(height: V3Space.lg),
                const V3Section(label: 'Avatar stack', readout: '24 / 28 / 32'),
                const SizedBox(height: V3Space.sm),
                V3WidgetCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '28DP COMPONENT & 32DP HEADER (B&W PHOTO + INITIALS)',
                        style: V3Text.tinyCaps.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
                      const SizedBox(height: V3Space.gridGap),
                      Wrap(
                        spacing: V3Space.lg,
                        runSpacing: V3Space.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          V3AvatarStack(
                            size: V3AvatarSize.s28,
                            ringColor: V3Colors.paper,
                            people: [
                              V3AvatarPerson(
                                name: 'Saba',
                                imageProvider: _GoldenAvatarImage(
                                  sabaImg,
                                  'saba',
                                ),
                              ),
                              V3AvatarPerson(
                                name: 'Ancy',
                                imageProvider: _GoldenAvatarImage(
                                  ancyImg,
                                  'ancy',
                                ),
                              ),
                            ],
                          ),
                          V3AvatarStack(
                            size: V3AvatarSize.s32,
                            ringColor: V3Colors.paper,
                            people: [
                              V3AvatarPerson(
                                name: 'Saba',
                                imageProvider: _GoldenAvatarImage(
                                  sabaImg,
                                  'saba',
                                ),
                              ),
                              const V3AvatarPerson(name: 'Ancy'),
                            ],
                          ),
                          const V3AvatarStack(
                            size: V3AvatarSize.s28,
                            ringColor: V3Colors.paper,
                            people: [
                              V3AvatarPerson(name: 'Saba'),
                              V3AvatarPerson(name: 'Ancy'),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: V3Space.md),
                      Text(
                        '24DP CHIP & INLINE COMPACT',
                        style: V3Text.tinyCaps.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
                      const SizedBox(height: V3Space.gridGap),
                      Wrap(
                        spacing: V3Space.lg,
                        runSpacing: V3Space.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          V3AvatarStack(
                            size: V3AvatarSize.s24,
                            overlap: V3Space.sm,
                            ringColor: V3Colors.paper,
                            people: [
                              V3AvatarPerson(
                                name: 'Saba',
                                imageProvider: _GoldenAvatarImage(
                                  sabaImg,
                                  'saba',
                                ),
                              ),
                              V3AvatarPerson(
                                name: 'Ancy',
                                imageProvider: _GoldenAvatarImage(
                                  ancyImg,
                                  'ancy',
                                ),
                              ),
                            ],
                          ),
                          const V3AvatarStack(
                            size: V3AvatarSize.s24,
                            ringColor: V3Colors.paper,
                            people: [
                              V3AvatarPerson(name: 'Saba'),
                              V3AvatarPerson(name: 'Ancy'),
                            ],
                          ),
                          const V3AvatarStack(
                            size: V3AvatarSize.s24,
                            ringColor: V3Colors.paper,
                            people: [V3AvatarPerson(name: 'Saba')],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );

  testWidgets(
    '5. V3Sheet over scrim at 320, 411, 840 (light only)',
    (tester) async {
      await _pumpV3LightMatrix(
        tester,
        'v3_sheet',
        height: 820,
        () {
          final now = clock.now();
          final monthName = _kMonthNames[now.month - 1];

          return V3SheetBackdrop(
            onScrimTap: _noop,
            background: V3Scaffold(
              header: V3PageHeader(
                title: 'Spends',
                trailing: V3HeaderMonthPill(
                  label: monthName,
                  onTap: _noop,
                ),
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: const [
                  V3WidgetCard(
                    child: CoveAmount(
                      amount: 38420,
                      style: V3Text.monoHero,
                      color: V3Colors.ink,
                    ),
                  ),
                ],
              ),
            ),
            sheet: V3Sheet(
              capsLabel: 'Delete this spend?',
              title: 'Fresh groceries',
              onDismiss: _noop,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const V3Row(
                    title: 'Amount',
                    trailing: CoveAmount(
                      amount: 1840,
                      style: V3Text.monoAmount,
                      color: V3Colors.ink,
                    ),
                  ),
                  V3Row(
                    title: 'Paid by',
                    subLine: '${monthName.substring(0, 3)} ${now.day} · Split evenly',
                    trailing: const V3AvatarStack(
                      size: V3AvatarSize.s24,
                      people: [
                        V3AvatarPerson(name: 'Saba'),
                        V3AvatarPerson(name: 'Ancy'),
                      ],
                    ),
                    showSeparator: false,
                  ),
                  const SizedBox(height: V3Space.md),
                  Row(
                    children: const [
                      Expanded(
                        child: V3Button.primary(
                          label: 'Delete',
                          size: V3ButtonSize.compact,
                          expand: true,
                          onPressed: _noop,
                        ),
                      ),
                      SizedBox(width: V3Space.sheetTopPadding),
                      Expanded(
                        child: V3Button.secondary(
                          label: 'Keep it',
                          size: V3ButtonSize.compact,
                          expand: true,
                          onPressed: _noop,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  testWidgets(
    '6. V3Toast / undo bar restyled at 320, 411, 840 (light only)',
    (tester) async {
      await _pumpV3LightMatrix(
        tester,
        'v3_toast',
        height: 780,
        () {
          final now = clock.now();
          final monthShort = _kMonthNames[now.month - 1].substring(0, 3);

          return V3ToastHost(
            autoDismiss: false,
            initialToast: const CoveToastEntry(
              message: 'Expense deleted',
              onUndo: _noop,
            ),
            child: V3Scaffold(
              header: const V3PageHeader(title: 'Spends'),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const V3Section(label: 'October', readout: '2'),
                  V3Row(
                    title: 'Airport cab',
                    subLine: '$monthShort ${now.day - 1} · Saba',
                    leadingIcon: const Icon(Icons.local_taxi_outlined),
                    trailing: const CoveAmount(
                      amount: 920,
                      style: V3Text.monoAmount,
                      color: V3Colors.ink,
                    ),
                    onTap: _noop,
                  ),
                  const V3Row(
                    title: 'Car insurance',
                    subLine: 'Paid on time',
                    leadingIcon: Icon(Icons.shield_outlined),
                    trailing: CoveAmount(
                      amount: 10080,
                      style: V3Text.monoAmount,
                      color: V3Colors.ink,
                    ),
                    showSeparator: false,
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
