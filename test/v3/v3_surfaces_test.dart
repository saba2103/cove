import 'dart:ui' as ui;

import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

class _TestAvatarImage extends ImageProvider<_TestAvatarImage> {
  final ui.Image image;
  final String tag;

  const _TestAvatarImage(this.image, this.tag);

  @override
  Future<_TestAvatarImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<_TestAvatarImage>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _TestAvatarImage key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _TestAvatarImage && other.tag == tag;

  @override
  int get hashCode => tag.hashCode;
}

Future<ui.Image> _makeTestPhoto(WidgetTester tester) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 32, 32),
    Paint()..color = V3Colors.burnt,
  );
  canvas.drawCircle(
    const Offset(16, 12),
    6,
    Paint()..color = V3Colors.paper,
  );
  final picture = recorder.endRecording();
  final img = await tester.runAsync(() => picture.toImage(32, 32));
  picture.dispose();
  return img!;
}

Future<void> _withSemantics(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final handle = tester.ensureSemantics();
  try {
    await body();
  } finally {
    handle.dispose();
  }
}

Widget _wrapV3(
  Widget child, {
  Size size = const Size(393, 852),
  EdgeInsets padding = EdgeInsets.zero,
  EdgeInsets viewInsets = EdgeInsets.zero,
  TextScaler textScaler = const TextScaler.linear(1.0),
  bool accessibleNavigation = false,
}) {
  return MediaQuery(
    data: MediaQueryData(
      size: size,
      padding: padding,
      viewInsets: viewInsets,
      textScaler: textScaler,
      accessibleNavigation: accessibleNavigation,
    ),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: V3Colors.bg,
        body: Center(child: child),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
  });

  group('V3Scaffold', () {
    testWidgets(
      'uses bg canvas, 20dp side margins, safe-area-aware 64dp header top, nav clearance, and CoveMaxWidth on wide viewports',
      (tester) async {
        tester.view
          ..physicalSize = const Size(393, 852) * 2
          ..devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(393, 852),
              padding: EdgeInsets.only(top: 44, bottom: 24),
            ),
            child: const MaterialApp(
              home: V3Scaffold(
                header: SizedBox(
                  key: ValueKey('header_slot'),
                  height: 36,
                ),
                body: SizedBox(
                  key: ValueKey('body_slot'),
                  height: 120,
                ),
              ),
            ),
          ),
        );

        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(scaffold.backgroundColor, equals(V3Colors.bg));

        final headerRect = tester.getRect(
          find.byKey(const ValueKey('header_slot')),
        );
        expect(headerRect.top, equals(64.0));
        expect(headerRect.left, equals(20.0));
        expect(headerRect.right, equals(393.0 - 20.0));

        // V3.21d: the body is a sliver under the pinned header now.
        final bodyPadding = tester.widget<SliverPadding>(
          find.byType(SliverPadding).last,
        );
        final scrollPadding = bodyPadding.padding as EdgeInsets;
        expect(scrollPadding.bottom, equals(V3Space.navClearance + 24.0));

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(393, 852),
              padding: EdgeInsets.only(top: 59),
            ),
            child: const MaterialApp(
              home: V3Scaffold(
                header: SizedBox(
                  key: ValueKey('header_cutout'),
                  height: 36,
                ),
                body: SizedBox(height: 100),
              ),
            ),
          ),
        );
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('header_cutout'))).dy,
          equals(75.0),
        );

        tester.view.physicalSize = const Size(840, 900) * 2;
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(size: Size(840, 900)),
            child: const MaterialApp(
              home: V3Scaffold(
                header: SizedBox(
                  key: ValueKey('header_wide'),
                  height: 36,
                ),
                body: SizedBox(height: 100),
              ),
            ),
          ),
        );
        final wideRect = tester.getRect(
          find.byKey(const ValueKey('header_wide')),
        );
        expect(wideRect.width, equals(420.0));
        expect(wideRect.left, equals((840.0 - 420.0) / 2));
      },
    );
  });

  group('V3PageHeader & trailing actions', () {
    testWidgets(
      'header semantics, tap callbacks, and >= 48x48dp targets on month pill, 36dp burnt + button, and settings icon',
      (tester) => _withSemantics(tester, () async {
        var monthTaps = 0;
        var addTaps = 0;
        var settingsTaps = 0;

        await tester.pumpWidget(
          _wrapV3(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                V3PageHeader(
                  title: 'Spends',
                  trailing: V3HeaderMonthPill(
                    key: const ValueKey('month_pill'),
                    label: 'October',
                    onTap: () => monthTaps++,
                  ),
                ),
                V3PageHeader(
                  title: 'Lists',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      V3HeaderIconButton.add(
                        key: const ValueKey('add_btn'),
                        onTap: () => addTaps++,
                      ),
                      V3HeaderIconButton.settings(
                        key: const ValueKey('settings_btn'),
                        onTap: () => settingsTaps++,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

        expect(
          tester.getSemantics(find.text('Spends')),
          matchesSemantics(isHeader: true, label: 'Spends'),
        );

        final pillFinder = find.byKey(const ValueKey('month_pill'));
        final pillSize = tester.getSize(pillFinder);
        expect(pillSize.width, greaterThanOrEqualTo(48.0));
        expect(pillSize.height, greaterThanOrEqualTo(48.0));
        expect(
          tester.getSemantics(pillFinder),
          matchesSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            label: 'October, choose month',
          ),
        );
        await tester.tap(pillFinder);
        expect(monthTaps, equals(1));

        final addFinder = find.byKey(const ValueKey('add_btn'));
        expect(tester.getSize(addFinder), equals(const Size(48, 48)));
        expect(
          tester.getSemantics(addFinder),
          matchesSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            label: 'Add',
          ),
        );
        await tester.tap(addFinder);
        expect(addTaps, equals(1));

        final settingsFinder = find.byKey(const ValueKey('settings_btn'));
        expect(tester.getSize(settingsFinder), equals(const Size(48, 48)));
        expect(
          tester.getSemantics(settingsFinder),
          matchesSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            label: 'Settings',
          ),
        );
        await tester.tap(settingsFinder);
        expect(settingsTaps, equals(1));
      }),
    );
  });

  group('V3WidgetCard', () {
    testWidgets(
      'variants apply correct fills/foregrounds; tappable card exposes button semantics, ripple, and >= 48x48dp target',
      (tester) => _withSemantics(tester, () async {
        var cardTaps = 0;

        await tester.pumpWidget(
          _wrapV3(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const V3WidgetCard(
                  key: ValueKey('static_burnt'),
                  variant: V3CardVariant.burnt,
                  child: Text('Over pace'),
                ),
                const V3WidgetCard(
                  key: ValueKey('static_good_tint'),
                  variant: V3CardVariant.goodTint,
                  child: Text('All paid'),
                ),
                V3WidgetCard(
                  key: const ValueKey('tappable_card'),
                  variant: V3CardVariant.paper,
                  padding: EdgeInsets.zero,
                  semanticLabel: 'Spends widget',
                  onTap: () => cardTaps++,
                  child: const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        );

        const burntCard = V3WidgetCard(
          variant: V3CardVariant.burnt,
          child: SizedBox.shrink(),
        );
        const mistCard = V3WidgetCard(
          variant: V3CardVariant.mist,
          child: SizedBox.shrink(),
        );
        const goodTintCard = V3WidgetCard(
          variant: V3CardVariant.goodTint,
          child: SizedBox.shrink(),
        );
        expect(burntCard.backgroundColor, equals(V3Colors.burnt));
        expect(burntCard.foregroundColor, equals(V3Colors.paper));
        expect(mistCard.backgroundColor, equals(V3Colors.mist));
        expect(goodTintCard.backgroundColor, equals(V3Colors.goodTint));

        final staticData = tester
            .getSemantics(find.byKey(const ValueKey('static_burnt')))
            .getSemanticsData();
        expect(staticData.hasAction(SemanticsAction.tap), isFalse);

        final tappableFinder = find.byKey(const ValueKey('tappable_card'));
        final size = tester.getSize(tappableFinder);
        expect(size.width, greaterThanOrEqualTo(48.0));
        expect(size.height, greaterThanOrEqualTo(48.0));
        expect(
          find.descendant(of: tappableFinder, matching: find.byType(InkWell)),
          findsOneWidget,
        );
        expect(
          tester.getSemantics(tappableFinder),
          matchesSemantics(
            isButton: true,
            isFocusable: true,
            hasFocusAction: true,
            hasTapAction: true,
            label: 'Spends widget',
          ),
        );

        await tester.tap(tappableFinder);
        await tester.pumpAndSettle();
        expect(cardTaps, equals(1));
      }),
    );
  });

  group('V3Sheet & V3SheetBackdrop', () {
    testWidgets(
      'supports 28dp visual grabber spacing with 48dp handle, scrim tap, downward drag to dismiss, keyboard inset lift, and modal V3Sheet.show',
      (tester) => _withSemantics(tester, () async {
        var dismissed = 0;
        var scrimTapped = 0;

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(size: Size(393, 852)),
            child: MaterialApp(
              home: Scaffold(
                body: V3SheetBackdrop(
                  onScrimTap: () => scrimTapped++,
                  background: const ColoredBox(color: V3Colors.bg),
                  sheet: V3Sheet(
                    title: 'What are you adding?',
                    onDismiss: () => dismissed++,
                    child: const SizedBox(
                      key: ValueKey('sheet_body_box'),
                      height: 80,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final sheetTop = tester.getTopLeft(find.byType(V3Sheet)).dy;
        final titleTop = tester.getTopLeft(find.text('What are you adding?')).dy;
        // 10dp top + 4dp grabber + 14dp bottom = 28dp exact visual spacing (`486:11901`).
        expect(titleTop - sheetTop, closeTo(28.0, 0.5));

        final grabber = find.byKey(const ValueKey('v3_sheet_grabber'));
        expect(tester.getSize(grabber).height, greaterThanOrEqualTo(48.0));
        expect(tester.getSize(grabber).width, greaterThanOrEqualTo(48.0));
        expect(
          tester.getSemantics(grabber),
          matchesSemantics(
            isButton: true,
            hasTapAction: true,
            label: 'Close sheet',
          ),
        );
        await tester.tap(grabber);
        await tester.pump();
        expect(dismissed, equals(1));

        final scrim = find.byKey(const ValueKey('v3_sheet_scrim'));
        expect(
          tester.getSemantics(scrim),
          matchesSemantics(
            isButton: true,
            hasTapAction: true,
            label: 'Dismiss sheet',
          ),
        );
        await tester.tapAt(const Offset(40, 40));
        await tester.pump();
        expect(scrimTapped, equals(1));

        await tester.drag(find.byType(V3Sheet), const Offset(0, 20));
        await tester.pumpAndSettle();
        expect(dismissed, equals(1));

        await tester.drag(find.byType(V3Sheet), const Offset(0, 100));
        await tester.pumpAndSettle();
        expect(dismissed, equals(2));

        final closedBottom = tester
            .getBottomLeft(find.byKey(const ValueKey('sheet_body_box')))
            .dy;
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(393, 852),
              viewInsets: EdgeInsets.only(bottom: 280),
            ),
            child: MaterialApp(
              home: Scaffold(
                resizeToAvoidBottomInset: false,
                body: V3SheetBackdrop(
                  background: const ColoredBox(color: V3Colors.bg),
                  sheet: V3Sheet(
                    title: 'What are you adding?',
                    onDismiss: () => dismissed++,
                    child: const SizedBox(
                      key: ValueKey('sheet_body_box'),
                      height: 80,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final keyboardBottom = tester
            .getBottomLeft(find.byKey(const ValueKey('sheet_body_box')))
            .dy;
        expect(closedBottom - keyboardBottom, closeTo(280.0, 0.1));

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: V3Button.primary(
                    label: 'Open sheet',
                    onPressed: () {
                      V3Sheet.show<void>(
                        context: ctx,
                        builder: (sheetCtx) => V3Sheet(
                          title: 'Modal sheet',
                          onDismiss: () => Navigator.of(sheetCtx).pop(),
                          child: const Text('Sheet content'),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open sheet'));
        await tester.pumpAndSettle();
        expect(find.text('Modal sheet'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
        await tester.pumpAndSettle();
        expect(find.text('Modal sheet'), findsNothing);
      }),
    );
  });

  group('V3Section', () {
    testWidgets(
      'renders 1dp ink rule + 44dp sentence-case Bold header (`486:7987`), optional uppercase mode, and >= 48x48dp readout tap',
      (tester) => _withSemantics(tester, () async {
        var readoutTaps = 0;

        await tester.pumpWidget(
          _wrapV3(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                V3Section(
                  key: const ValueKey('sec_default'),
                  label: 'Add again',
                  readout: '2',
                ),
                V3Section(
                  label: 'Recent spends',
                  uppercase: true,
                  readout: 'See all',
                  onReadoutTap: () => readoutTaps++,
                ),
              ],
            ),
          ),
        );

        expect(find.text('Add again'), findsOneWidget);
        expect(
          tester.getSize(find.byKey(const ValueKey('sec_default'))).height,
          equals(V3Size.hairline + V3Size.sectionHeight),
        );
        expect(
          tester.getSemantics(find.text('Add again')),
          matchesSemantics(isHeader: true, label: 'Add again'),
        );
        expect(find.text('RECENT SPENDS'), findsOneWidget);

        final readoutBtn = find.ancestor(
          of: find.text('See all'),
          matching: find.byType(InkWell),
        );
        final size = tester.getSize(readoutBtn);
        expect(size.width, greaterThanOrEqualTo(48.0));
        expect(size.height, greaterThanOrEqualTo(48.0));

        await tester.tap(readoutBtn);
        expect(readoutTaps, equals(1));
      }),
    );
  });

  group('V3Button & V3Chip', () {
    testWidgets(
      'primary (54dp), secondary (white / outlined), small (36dp visual inside 48dp target), quiet, and disabled V3Button expose semantics and tap targets',
      (tester) => _withSemantics(tester, () async {
        var primaryTaps = 0;
        var secondaryTaps = 0;
        var smallTaps = 0;
        var quietTaps = 0;

        await tester.pumpWidget(
          _wrapV3(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                V3Button.primary(
                  key: const ValueKey('btn_primary'),
                  label: 'Save changes',
                  onPressed: () => primaryTaps++,
                ),
                V3Button.secondary(
                  key: const ValueKey('btn_secondary'),
                  label: 'Keep it',
                  onPressed: () => secondaryTaps++,
                ),
                V3Button.secondary(
                  key: const ValueKey('btn_small'),
                  label: 'Remind me tonight',
                  size: V3ButtonSize.small,
                  outlined: true,
                  onPressed: () => smallTaps++,
                ),
                V3Button.quiet(
                  key: const ValueKey('btn_quiet'),
                  label: 'See all',
                  trailing: const Icon(Icons.arrow_forward_rounded),
                  onPressed: () => quietTaps++,
                ),
                const V3Button.primary(
                  key: ValueKey('btn_disabled'),
                  label: 'Locked',
                  onPressed: null,
                ),
              ],
            ),
          ),
        );

        final primaryFinder = find.byKey(const ValueKey('btn_primary'));
        final primarySize = tester.getSize(primaryFinder);
        expect(primarySize.height, equals(54.0));
        expect(primarySize.width, greaterThanOrEqualTo(48.0));
        expect(
          tester.getSemantics(primaryFinder),
          matchesSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            label: 'Save changes',
          ),
        );
        await tester.tap(primaryFinder);
        expect(primaryTaps, equals(1));

        final secondaryFinder = find.byKey(const ValueKey('btn_secondary'));
        expect(tester.getSize(secondaryFinder).height, equals(54.0));
        await tester.tap(secondaryFinder);
        expect(secondaryTaps, equals(1));

        final smallFinder = find.byKey(const ValueKey('btn_small'));
        expect(tester.getSize(smallFinder).height, greaterThanOrEqualTo(48.0));
        expect(tester.getSize(smallFinder).width, greaterThanOrEqualTo(48.0));
        await tester.tap(smallFinder);
        expect(smallTaps, equals(1));

        final quietFinder = find.byKey(const ValueKey('btn_quiet'));
        expect(tester.getSize(quietFinder).height, greaterThanOrEqualTo(48.0));
        await tester.tap(quietFinder);
        expect(quietTaps, equals(1));

        final disabledFinder = find.byKey(const ValueKey('btn_disabled'));
        expect(
          tester.getSemantics(disabledFinder),
          matchesSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: false,
            hasTapAction: false,
            label: 'Locked',
          ),
        );
      }),
    );

    testWidgets(
      'V3Chip supports choice (white + 1.5dp ink outline) and solid (ink fill) variants, selected semantics, and >= 48x48dp',
      (tester) => _withSemantics(tester, () async {
        bool? lastValue;

        await tester.pumpWidget(
          _wrapV3(
            Wrap(
              children: [
                V3Chip(
                  key: const ValueKey('chip_choice_sel'),
                  label: 'HDFC Regalia',
                  selected: true,
                  onSelected: (v) => lastValue = v,
                ),
                V3Chip(
                  key: const ValueKey('chip_choice_unsel'),
                  label: 'UPI',
                  selected: false,
                  onSelected: (v) => lastValue = v,
                ),
                V3Chip.solid(
                  key: const ValueKey('chip_solid_sel'),
                  label: 'All',
                  count: 12,
                  selected: true,
                  onSelected: (v) => lastValue = v,
                ),
              ],
            ),
          ),
        );

        final choiceSel = find.byKey(const ValueKey('chip_choice_sel'));
        final choiceUnsel = find.byKey(const ValueKey('chip_choice_unsel'));
        final solidSel = find.byKey(const ValueKey('chip_solid_sel'));

        for (final f in [choiceSel, choiceUnsel, solidSel]) {
          expect(tester.getSize(f).width, greaterThanOrEqualTo(48.0));
          expect(tester.getSize(f).height, greaterThanOrEqualTo(48.0));
        }

        expect(
          tester.getSemantics(solidSel),
          matchesSemantics(
            isButton: true,
            hasSelectedState: true,
            isSelected: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            label: 'All, 12',
          ),
        );
        expect(
          tester.getSemantics(choiceUnsel),
          matchesSemantics(
            isButton: true,
            hasSelectedState: true,
            isSelected: false,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            label: 'UPI',
          ),
        );

        await tester.tap(choiceSel);
        expect(lastValue, isFalse);
        await tester.tap(choiceUnsel);
        expect(lastValue, isTrue);
      }),
    );
  });

  group('V3Row', () {
    testWidgets(
      'renders 40dp white rounded-square icon plate, top/bottom hairline separators, >= 48dp tap target, and reflows at 2.0x text scale',
      (tester) => _withSemantics(tester, () async {
        var rowTaps = 0;

        await tester.pumpWidget(
          _wrapV3(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                V3Row(
                  key: const ValueKey('tappable_row'),
                  title: 'Fresh groceries',
                  subLine: 'Today · Shared',
                  leadingIcon: const Icon(Icons.shopping_bag_outlined),
                  trailing: const CoveAmount(
                    amount: 1840,
                    style: V3Text.monoAmount,
                    color: V3Colors.ink,
                  ),
                  showTopSeparator: true,
                  onTap: () => rowTaps++,
                ),
                const V3Row(
                  key: ValueKey('plain_row'),
                  title: 'Car insurance',
                  showSeparator: false,
                ),
              ],
            ),
          ),
        );

        final plateSize = tester.getSize(
          find.byKey(const ValueKey('v3_row_icon_plate')),
        );
        expect(plateSize, equals(const Size(40, 40)));
        expect(find.byKey(const ValueKey('v3_row_top_separator')), findsOneWidget);
        expect(find.byKey(const ValueKey('v3_row_separator')), findsOneWidget);

        final rowFinder = find.byKey(const ValueKey('tappable_row'));
        final rowSize = tester.getSize(rowFinder);
        expect(rowSize.height, greaterThanOrEqualTo(64.0));
        expect(rowSize.width, greaterThanOrEqualTo(48.0));
        final rowSem = tester.getSemantics(rowFinder).getSemanticsData();
        expect(rowSem.hasAction(SemanticsAction.tap), isTrue);

        await tester.tap(rowFinder);
        expect(rowTaps, equals(1));

        await tester.pumpWidget(
          _wrapV3(
            V3Row(
              title: 'Fresh groceries and weekend market run',
              subLine: 'October 15 · Shared',
              leadingIcon: const Icon(Icons.shopping_bag_outlined),
              trailing: const CoveAmount(
                amount: 12840,
                style: V3Text.monoAmount,
                color: V3Colors.ink,
              ),
              onTap: () => rowTaps++,
            ),
            size: const Size(320, 780),
            textScaler: const TextScaler.linear(2.0),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }),
    );
  });

  group('V3AvatarStack', () {
    testWidgets(
      'supports 20/24/28/32dp sizes (28dp default), grayscale photo filter, UserProfileState/PartnerProfileState photos with initials fallback, and >= 48x48dp tap target',
      (tester) => _withSemantics(tester, () async {
        final photo = await _makeTestPhoto(tester);
        addTearDown(photo.dispose);

        const userWithUrl = UserProfileState(
          displayName: 'Saba',
          email: 'saba@cove.app',
          avatarUrl: 'https://cove.invalid/saba.png',
        );
        const partnerNoPhoto = PartnerProfileState(
          displayName: 'Ancy',
          avatarUrl: null,
        );

        final p1 = V3AvatarPerson.fromUserProfile(userWithUrl);
        final p2 = V3AvatarPerson.fromPartnerProfile(partnerNoPhoto);
        expect(p1.resolvedImage, isA<NetworkImage>());
        expect(p2.resolvedImage, isNull);

        var avatarTaps = 0;

        await tester.pumpWidget(
          _wrapV3(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Default s28 pair (28 * 2 - 6 = 50x28).
                V3AvatarStack(
                  key: const ValueKey('avatar_28_default_pair'),
                  people: [
                    V3AvatarPerson(
                      name: 'Saba',
                      imageProvider: _TestAvatarImage(photo, 'saba'),
                    ),
                    p2,
                  ],
                ),
                V3AvatarStack(
                  key: const ValueKey('avatar_24_single'),
                  size: V3AvatarSize.s24,
                  people: [
                    V3AvatarPerson(
                      name: 'Saba',
                      imageProvider: _TestAvatarImage(photo, 'saba'),
                    ),
                  ],
                ),
                V3AvatarStack(
                  key: const ValueKey('avatar_32_pair'),
                  size: V3AvatarSize.s32,
                  people: [p1, p2],
                ),
                V3AvatarStack(
                  key: const ValueKey('avatar_tappable'),
                  size: V3AvatarSize.s24,
                  people: [
                    V3AvatarPerson(
                      name: 'Saba',
                      imageProvider: _TestAvatarImage(photo, 'saba'),
                    ),
                    p2,
                  ],
                  onTap: () => avatarTaps++,
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.getSize(find.byKey(const ValueKey('avatar_28_default_pair'))),
          equals(const Size(50, 28)),
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('avatar_24_single'))),
          equals(const Size(24, 24)),
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('avatar_32_pair'))),
          equals(const Size(58, 32)),
        );
        expect(find.byType(ColorFiltered), findsWidgets);
        expect(find.text('S'), findsOneWidget);
        expect(find.text('A'), findsNWidgets(3));

        final tappable = find.byKey(const ValueKey('avatar_tappable'));
        final tapSize = tester.getSize(tappable);
        expect(tapSize.width, greaterThanOrEqualTo(48.0));
        expect(tapSize.height, greaterThanOrEqualTo(48.0));
        expect(
          tester.getSemantics(tappable),
          matchesSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            label: 'Saba and Ancy',
          ),
        );

        await tester.tap(tappable);
        expect(avatarTaps, equals(1));
      }),
    );
  });

  group('V3Toast & V3ToastHost', () {
    testWidgets(
      'renders 42dp visual pill (`486:16377`), >= 48x48dp Undo button, 3.2s default, replacement, focus pause, and 20s accessibleNavigation timeout',
      (tester) => _withSemantics(tester, () async {
        final hostKey = GlobalKey<V3ToastHostState>();
        var undoCount = 0;

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(size: Size(393, 852)),
            child: MaterialApp(
              home: Scaffold(
                body: V3ToastHost(
                  key: hostKey,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        );

        hostKey.currentState!.show(
          CoveToastEntry(
            message: 'First item deleted',
            onUndo: () => undoCount++,
          ),
        );
        await tester.pump();
        expect(find.text('First item deleted'), findsOneWidget);

        hostKey.currentState!.show(
          CoveToastEntry(
            message: 'Expense deleted',
            onUndo: () => undoCount++,
          ),
        );
        await tester.pump();
        expect(find.text('First item deleted'), findsNothing);
        expect(find.text('Expense deleted'), findsOneWidget);

        // Visual pill height is exact 42dp while Undo hit target is >= 48x48dp.
        expect(
          tester.getSize(find.byKey(const ValueKey('v3_toast_pill'))).height,
          equals(42.0),
        );

        final undoFinder = find.byKey(const ValueKey('v3_toast_undo'));
        final undoSize = tester.getSize(undoFinder);
        expect(undoSize.width, greaterThanOrEqualTo(48.0));
        expect(undoSize.height, greaterThanOrEqualTo(48.0));
        expect(
          tester.getSemantics(undoFinder),
          matchesSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            label: 'Undo',
          ),
        );

        await tester.tap(undoFinder);
        await tester.pump();
        expect(undoCount, equals(1));
        expect(find.text('Expense deleted'), findsNothing);

        hostKey.currentState!.show(
          const CoveToastEntry(message: 'Not added. The first one stays.'),
        );
        await tester.pump();
        expect(
          tester.getSize(find.byKey(const ValueKey('v3_toast_pill'))).height,
          equals(42.0),
        );
        expect(
          tester.getSemantics(find.byType(V3Toast)),
          matchesSemantics(
            isLiveRegion: true,
            label: 'Not added. The first one stays.',
          ),
        );
        await tester.pump(const Duration(milliseconds: 3100));
        expect(find.text('Not added. The first one stays.'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Not added. The first one stays.'), findsNothing);

        hostKey.currentState!.show(
          CoveToastEntry(
            message: 'List item deleted',
            onUndo: () => undoCount++,
          ),
        );
        await tester.pump();
        final focusWidget = tester.widget<Focus>(
          find.descendant(
            of: find.byType(V3Toast),
            matching: find.byType(Focus),
          ),
        );
        focusWidget.onFocusChange!(true);
        await tester.pump(const Duration(seconds: 10));
        expect(find.text('List item deleted'), findsOneWidget);
        focusWidget.onFocusChange!(false);
        await tester.pump(const Duration(milliseconds: 3300));
        expect(find.text('List item deleted'), findsNothing);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(393, 852),
              accessibleNavigation: true,
            ),
            child: MaterialApp(
              home: Scaffold(
                body: V3ToastHost(
                  key: hostKey,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        );
        hostKey.currentState!.show(
          CoveToastEntry(
            message: 'Bill removed',
            onUndo: () => undoCount++,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 19));
        expect(find.text('Bill removed'), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('Bill removed'), findsNothing);
      }),
    );
  });

  group('Flutter accessibility guidelines across interactive v3 surfaces', () {
    testWidgets(
      'meets androidTapTargetGuideline, labeledTapTargetGuideline, and textContrastGuideline',
      (tester) => _withSemantics(tester, () async {
        tester.view
          ..physicalSize = CoveWidth.phone * 2
          ..devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(size: CoveWidth.phone),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: V3ToastHost(
                autoDismiss: false,
                initialToast: CoveToastEntry(
                  message: 'Expense deleted',
                  onUndo: () {},
                ),
                child: V3Scaffold(
                  header: V3PageHeader(
                    title: 'Spends',
                    trailing: V3HeaderMonthPill(
                      label: 'October',
                      onTap: () {},
                    ),
                  ),
                  body: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      V3WidgetCard(
                        semanticLabel: 'Spends summary, 38.4 thousand rupees',
                        onTap: () {},
                        child: Text(
                          'October budget',
                          style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                        ),
                      ),
                      const SizedBox(height: V3Space.md),
                      V3Section(
                        label: 'Biggest spends',
                        readout: 'See all',
                        onReadoutTap: () {},
                      ),
                      V3Row(
                        title: 'Fresh groceries',
                        subLine: 'Today · Shared',
                        leadingIcon: const Icon(Icons.shopping_bag_outlined),
                        trailing: const CoveAmount(
                          amount: 1840,
                          style: V3Text.monoAmount,
                          color: V3Colors.ink,
                        ),
                        onTap: () {},
                      ),
                      const SizedBox(height: V3Space.md),
                      Wrap(
                        spacing: V3Space.sm,
                        children: [
                          V3Chip(
                            label: 'HDFC Regalia',
                            selected: true,
                            onSelected: (_) {},
                          ),
                          V3Chip(
                            label: 'UPI',
                            selected: false,
                            onSelected: (_) {},
                          ),
                          V3Chip.solid(
                            label: 'Categories',
                            selected: true,
                            onSelected: (_) {},
                          ),
                        ],
                      ),
                      const SizedBox(height: V3Space.md),
                      V3Button.primary(
                        label: 'Save changes',
                        expand: true,
                        onPressed: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }),
    );
  });
}
