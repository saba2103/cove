import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

Widget _buildNavHost({
  required V3NavPlace selected,
  required ValueChanged<V3NavPlace> onSelect,
  required VoidCallback onAdd,
  double width = 393,
  double height = 840,
  bool disableAnimations = false,
  double textScale = 1.0,
}) {
  return MediaQuery(
    data: MediaQueryData(
      size: Size(width, height),
      disableAnimations: disableAnimations,
      textScaler: TextScaler.linear(textScale),
    ),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      home: V3Scaffold(
        header: V3PageHeader(title: selected.label),
        bottomBar: V3Nav(
          selected: selected,
          onSelect: onSelect,
          onAdd: onAdd,
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 1; i <= 16; i++) ...[
              V3WidgetCard(
                child: Text(
                  'Item $i on ${selected.label}',
                  style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                ),
              ),
              if (i < 16) const SizedBox(height: V3Space.gridGap),
            ],
          ],
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
  });

  group('V3Icons SVG coverage', () {
    test('maps every SVG in assets/v3/icons and every entry exists on disk', () {
      final dir = Directory('assets/v3/icons');
      expect(dir.existsSync(), isTrue);
      final svgFiles = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.svg'))
          .map((f) => f.uri.pathSegments.last)
          .toSet();

      final mappedFiles = V3IconKey.values
          .map((k) => k.fileName)
          .whereType<String>()
          .toSet();
      expect(mappedFiles, equals(svgFiles));

      for (final key in V3IconKey.values) {
        if (key.isCodeDrawn) {
          expect(key.spec.painterBuilder, isNotNull);
        } else {
          final f = File(key.assetPath!);
          expect(f.existsSync(), isTrue, reason: 'Missing ${key.assetPath}');
          expect(f.lengthSync(), greaterThan(0));
        }
      }
    });
  });

  group('V3Nav selection, layout, semantics, and target size', () {
    testWidgets(
      '1. Tapping places calls onSelect, only active place shows label, and detached + calls onAdd',
      (tester) async {
        var current = V3NavPlace.home;
        var addCount = 0;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              return _buildNavHost(
                selected: current,
                onSelect: (next) => setState(() => current = next),
                onAdd: () => setState(() => addCount++),
                width: 393,
                disableAnimations: true,
              );
            },
          ),
        );

        // Detached Add button sits 12dp to the right of the white pill bar.
        final barRect = tester.getRect(find.byKey(V3Nav.barKey));
        final addRect = tester.getRect(find.byKey(V3Nav.addKey));
        expect(barRect.height, equals(V3Size.navBarHeight));
        expect(addRect.width, equals(V3Size.addButton));
        expect(addRect.height, equals(V3Size.addButton));
        expect(addRect.left - barRect.right, closeTo(V3Space.gridGap, 0.1));

        for (final target in V3NavPlace.values) {
          await tester.tap(find.byKey(V3Nav.placeKey(target)));
          await tester.pump();
          expect(current, equals(target));

          for (final p in V3NavPlace.values) {
            expect(
              find.byKey(V3Nav.labelKey(p)),
              p == target ? findsOneWidget : findsNothing,
            );
          }
        }

        await tester.tap(find.byKey(V3Nav.addKey));
        await tester.pump();
        expect(addCount, equals(1));
      },
    );

    testWidgets(
      '2. Accessibility: Semantics labels, selected state, Add label, and >= 48dp targets across 320 / 411 / 840',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          for (final width in const <double>[320, 411, 840]) {
            tester.view
              ..physicalSize = Size(width, 840)
              ..devicePixelRatio = 1.0;
            addTearDown(tester.view.reset);

            for (final active in V3NavPlace.values) {
              await tester.pumpWidget(
                _buildNavHost(
                  selected: active,
                  onSelect: (_) {},
                  onAdd: () {},
                  width: width,
                  disableAnimations: true,
                ),
              );

              for (final place in V3NavPlace.values) {
                final finder = find.byKey(V3Nav.placeKey(place));
                final size = tester.getSize(finder);
                expect(
                  size.width,
                  greaterThanOrEqualTo(V3Size.minTapTarget - 1e-6),
                  reason: '${place.name} width on ${width}dp (active=${active.name})',
                );
                expect(
                  size.height,
                  greaterThanOrEqualTo(V3Size.minTapTarget - 1e-6),
                  reason: '${place.name} height on ${width}dp',
                );

                expect(
                  tester.getSemantics(finder),
                  matchesSemantics(
                    label: place.label,
                    isButton: true,
                    hasEnabledState: true,
                    isEnabled: true,
                    hasSelectedState: true,
                    isSelected: place == active,
                    hasTapAction: true,
                  ),
                );
              }

              final addFinder = find.byKey(V3Nav.addKey);
              final addSize = tester.getSize(addFinder);
              expect(addSize.width, equals(V3Size.addButton));
              expect(addSize.height, equals(V3Size.addButton));
              expect(
                tester.getSemantics(addFinder),
                matchesSemantics(
                  label: 'Add',
                  isButton: true,
                  hasEnabledState: true,
                  isEnabled: true,
                  hasTapAction: true,
                ),
              );
            }
          }
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      '3. Indicator animates over 200ms ease and snaps with zero animation under Reduce Motion',
      (tester) async {
        expect(V3Motion.navIndicator, const Duration(milliseconds: 200));

        await tester.pumpWidget(
          _buildNavHost(
            selected: V3NavPlace.home,
            onSelect: (_) {},
            onAdd: () {},
            width: 393,
            disableAnimations: false,
          ),
        );
        final homeLeft = tester.getTopLeft(find.byKey(V3Nav.indicatorKey)).dx;

        await tester.pumpWidget(
          _buildNavHost(
            selected: V3NavPlace.more,
            onSelect: (_) {},
            onAdd: () {},
            width: 393,
            disableAnimations: false,
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        final midLeft = tester.getTopLeft(find.byKey(V3Nav.indicatorKey)).dx;
        expect(midLeft, greaterThan(homeLeft + 10));

        await tester.pump(const Duration(milliseconds: 120));
        final moreLeft = tester.getTopLeft(find.byKey(V3Nav.indicatorKey)).dx;
        expect(moreLeft, greaterThan(midLeft + 5));

        // Reduce Motion: snaps immediately on pumpWidget without advancing time.
        await tester.pumpWidget(
          _buildNavHost(
            selected: V3NavPlace.home,
            onSelect: (_) {},
            onAdd: () {},
            width: 393,
            disableAnimations: true,
          ),
        );
        expect(
          tester.getTopLeft(find.byKey(V3Nav.indicatorKey)).dx,
          closeTo(homeLeft, 0.1),
        );
      },
    );

    testWidgets(
      '4. V3Scaffold bottom clearance keeps last scrolled item above V3Nav at 320 / 411 / 840',
      (tester) async {
        for (final width in const <double>[320, 411, 840]) {
          tester.view
            ..physicalSize = Size(width, 720)
            ..devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            _buildNavHost(
              selected: V3NavPlace.home,
              onSelect: (_) {},
              onAdd: () {},
              width: width,
              height: 720,
              disableAnimations: true,
            ),
          );

          final scrollable = tester.state<ScrollableState>(
            find.byType(Scrollable),
          );
          scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
          await tester.pumpAndSettle();

          final navTop = tester.getTopLeft(find.byKey(V3Nav.barKey)).dy;
          final lastItemBottom =
              tester.getBottomLeft(find.text('Item 16 on Home')).dy;
          expect(
            lastItemBottom,
            lessThanOrEqualTo(navTop),
            reason: 'Last item must sit above V3Nav at ${width}dp',
          );
        }
      },
    );

    testWidgets(
      '5. Android back behaviour matches shell contract (pushed pop -> non-Home to Home -> double-press exit)',
      (tester) async {
        var popSystemCalled = false;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (MethodCall call) async {
            if (call.method == 'SystemNavigator.pop') {
              popSystemCalled = true;
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        var current = V3NavPlace.home;
        var currentTime = DateTime(2026, 10, 21, 18, 30);

        await withClock(Clock(() => currentTime), () async {
          await tester.pumpWidget(
            StatefulBuilder(
              builder: (context, setState) {
                return MaterialApp(
                  home: V3NavBackScope(
                    selected: current,
                    onSelect: (next) => setState(() => current = next),
                    child: V3Scaffold(
                      header: V3PageHeader(
                        title: current.label,
                        trailing: Builder(
                          builder: (ctx) => V3Button.secondary(
                            size: V3ButtonSize.small,
                            label: 'Open detail',
                            onPressed: () {
                              Navigator.of(ctx).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const Scaffold(
                                    body: Center(child: Text('Pushed page')),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      bottomBar: V3Nav(
                        selected: current,
                        onSelect: (next) => setState(() => current = next),
                        onAdd: () {},
                      ),
                      body: const SizedBox.shrink(),
                    ),
                  ),
                );
              },
            ),
          );
          await tester.pumpAndSettle();

          // Switch to Money, push a detail page -> first back pops detail, second returns to Home.
          await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)));
          await tester.pumpAndSettle();
          expect(current, V3NavPlace.money);

          await tester.tap(find.text('Open detail'));
          await tester.pumpAndSettle();
          expect(find.text('Pushed page'), findsOneWidget);

          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.text('Pushed page'), findsNothing);
          expect(current, V3NavPlace.money);

          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(current, V3NavPlace.home);
          expect(popSystemCalled, isFalse);

          // Time -> back -> Home; More -> back -> Home.
          for (final place in [V3NavPlace.time, V3NavPlace.more]) {
            await tester.tap(find.byKey(V3Nav.placeKey(place)));
            await tester.pumpAndSettle();
            expect(current, place);

            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(current, V3NavPlace.home);
            expect(popSystemCalled, isFalse);
          }

          // On Home: first back shows 'Press back again to exit'; after >2s, resets; second back within 2s exits.
          await tester.binding.handlePopRoute();
          await tester.pump();
          expect(find.text('Press back again to exit'), findsOneWidget);
          expect(popSystemCalled, isFalse);

          currentTime = currentTime.add(const Duration(seconds: 3));
          await tester.binding.handlePopRoute();
          await tester.pump();
          expect(popSystemCalled, isFalse);

          currentTime = currentTime.add(const Duration(milliseconds: 600));
          await tester.binding.handlePopRoute();
          await tester.pump();
          expect(popSystemCalled, isTrue);
        });
      },
    );
  });
}
