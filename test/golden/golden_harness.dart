// Shared harness for Cove goldens.
//
// Every screen gets four goldens: dark and light, at phone width and at the
// Fold's cover width. Page content is capped at CoveSize.maxContent and centred,
// so a fifth "wide" golden proves the cap holds on the Fold's inner screen.
//
// Fonts are loaded from disk — never from the network — so goldens are identical
// on your machine, Ancy's and CI.
import 'dart:io';
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:cove/v3/widgets/v3_illustration.dart';
import 'package:cove/v3/widgets/v3_illustration_names.dart';
import 'package:cove/v3/widgets/v3_primary_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:google_fonts/google_fonts.dart';

/// Default fixed clock for all golden tests: 2026-10-15 10:30 (a Thursday
/// morning, matching the fixture's `_kFixedDate`).
final Clock kDefaultGoldenClock = Clock.fixed(DateTime(2026, 10, 15, 10, 30));

/// Widths Cove must survive. Named for what they are, not for a device.
class CoveWidth {
  static const cover = Size(320, 780);   // Fold 7 folded — the narrowest real case
  static const phone = Size(411, 914);   // Pixel 6 — the anchor
  static const w432  = Size(432, 914);   // Phone at smaller display size (432dp)
  static const w480  = Size(480, 914);   // Phone at smaller display size (480dp, e.g. Pixel 6 at 356dpi)
  static const wide  = Size(840, 900);   // Fold 7 open — proves the maxContent cap
  static const wideLandscape = Size(900, 840); // Fold 7 open rotated to landscape (Android 16 sw >= 600dp)
}

String _resolveFlutterRoot() {
  final envRoot = Platform.environment['FLUTTER_ROOT'];
  if (envRoot != null && envRoot.isNotEmpty) {
    return envRoot;
  }
  // Fallback when invoked via `<FLUTTER_ROOT>/bin/cache/dart-sdk/bin/dart test`
  final execDir = File(Platform.resolvedExecutable).parent;
  if (execDir.path.endsWith('/bin/cache/dart-sdk/bin') ||
      execDir.path.endsWith(r'\bin\cache\dart-sdk\bin')) {
    return execDir.parent.parent.parent.parent.path;
  }
  fail(
    'Unable to resolve FLUTTER_ROOT from environment or Platform.resolvedExecutable '
    '(${Platform.resolvedExecutable}). Cannot load MaterialIcons-Regular.otf for goldens.',
  );
}

Future<void> loadCoveFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;

  final flutterRoot = _resolveFlutterRoot();
  final materialIconsPath =
      '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  final materialIconsFile = File(materialIconsPath);
  if (!materialIconsFile.existsSync()) {
    fail(
      'MaterialIcons-Regular.otf not found at "$materialIconsPath" '
      '(resolved from FLUTTER_ROOT="$flutterRoot"). '
      'Refusing to generate or compare goldens with tofu icon boxes.',
    );
  }
  final materialLoader = FontLoader('MaterialIcons')
    ..addFont(
      Future.value(ByteData.sublistView(materialIconsFile.readAsBytesSync())),
    );
  await materialLoader.load();

  const families = <String, List<String>>{
    'PlusJakartaSans': [
      'assets/fonts/PlusJakartaSans-Regular.ttf',
      'assets/fonts/PlusJakartaSans-Medium.ttf',
      'assets/fonts/PlusJakartaSans-SemiBold.ttf',
      'assets/fonts/PlusJakartaSans-Bold.ttf',
    ],
    'LibreBodoni': [
      'assets/fonts/LibreBodoni-Regular.ttf',
      'assets/fonts/LibreBodoni-Italic.ttf',
      'assets/fonts/LibreBodoni-Medium.ttf',
    ],
    'Urbanist': [
      'assets/fonts/Urbanist-Regular.ttf',
      'assets/fonts/Urbanist-Medium.ttf',
      'assets/fonts/Urbanist-SemiBold.ttf',
      'assets/fonts/Urbanist-Bold.ttf',
    ],
    'SpaceMonoCove': [
      'assets/fonts/SpaceMonoCove-Regular.ttf',
      'assets/fonts/SpaceMonoCove-Medium.ttf',
      'assets/fonts/SpaceMonoCove-SemiBold.ttf',
      'assets/fonts/SpaceMonoCove-Bold.ttf',
    ],
  };
  for (final entry in families.entries) {
    final loader = FontLoader(entry.key);
    var hasAny = false;
    for (final path in entry.value) {
      final file = File(path);
      if (!file.existsSync()) continue;
      hasAny = true;
      loader.addFont(
        Future.value(ByteData.sublistView(file.readAsBytesSync())),
      );
    }
    if (hasAny) {
      await loader.load();
    }
  }
}

/// Wraps [child] in the same centred 540dp constraint that `AppShell` applies
/// on non-web builds.
Widget wrapInAppShellConstraint(Widget child) => Builder(
      builder: (context) => ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: child,
          ),
        ),
      ),
    );

/// Pumps [child] and writes one golden per (width x brightness) pair.
///
///   await goldenMatrix(tester, 'expenses', const ExpensesScreen());
///
/// Produces test/golden/goldens/expenses.{cover,phone,wide}.{dark,light}.png
Future<void> goldenMatrix(
  WidgetTester tester,
  String name,
  Widget child, {
  List<Size> widths = const [CoveWidth.phone, CoveWidth.cover, CoveWidth.wide],
  List<Brightness> modes = const [Brightness.dark, Brightness.light],
  List<Override> overrides = const [],
  Widget Function(Widget)? wrap,
  Set<String> allowedOverflows = const {},
  Clock? clock,
  EdgeInsets insets = EdgeInsets.zero,
}) async {
  await loadCoveFonts();
  await withClock(clock ?? kDefaultGoldenClock, () async {
    for (final size in widths) {
      final w = size == CoveWidth.cover
          ? 'cover'
          : size == CoveWidth.wide
              ? 'wide'
              : size == CoveWidth.wideLandscape
                  ? 'wide_landscape'
                  : size == CoveWidth.phone
                      ? 'phone'
                      : '${size.width.toInt()}dp';
      final pairKey = '$name.$w';
      for (final mode in modes) {
        final originalOnError = FlutterError.onError;
        FlutterError.onError = (FlutterErrorDetails details) {
          final isOverflow =
              details.exceptionAsString().contains('A RenderFlex overflowed by');
          if (isOverflow && allowedOverflows.contains(pairKey)) {
            return;
          }
          originalOnError?.call(details);
        };
        try {
          tester.view
            ..physicalSize = size * 2
            ..devicePixelRatio = 2.0;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(ProviderScope(
            overrides: overrides,
            child: MediaQuery(
              // Goldens pin textScaler. A separate 200% test covers WCAG 1.4.4.
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(1.0),
                padding: insets,
                viewPadding: insets,
              ),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: coveThemeFor(mode),
                builder: (context, navChild) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    size: size,
                    textScaler: const TextScaler.linear(1.0),
                    padding: insets,
                    viewPadding: insets,
                  ),
                  child: navChild ?? const SizedBox.shrink(),
                ),
                home: wrap != null ? wrap(child) : child,
              ),
            ),
          ));
          await tester.pumpAndSettle();
          final m = mode == Brightness.dark ? 'dark' : 'light';
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/$name.$w.$m.png'),
          );
        } finally {
          FlutterError.onError = originalOnError;
        }
      }
    }
  });
}

/// Resolves the Cove theme for [b] with both [CoveTokens] and legacy [CoveColors].
ThemeData coveThemeFor(Brightness b) =>
    b == Brightness.dark ? CoveTheme.darkTheme : CoveTheme.lightTheme;

// ---------------------------------------------------------------------------
// Cove v3 ("Ancy's Cove") Golden Harness — light only, 320 / 411 / 840
// ---------------------------------------------------------------------------

/// Canonical v3 golden viewport sizes (`320`, `411`, `840` from [CoveWidth]).
const List<Size> kV3GoldenWidths = <Size>[
  CoveWidth.cover,
  CoveWidth.phone,
  CoveWidth.wide,
];

/// Canonical v3 screen text-scale factors (`1.0x` baseline and `2.0x` WCAG 1.4.4).
/// Atoms use `1.0x` only via [v3AtomGoldenMatrix].
const List<double> kV3ScreenTextScales = <double>[1.0, 2.0];

bool _v3AssetsWarm = false;

/// Loads bundled fonts (`Urbanist`, `SpaceMonoCove`, v2 families, `MaterialIcons`)
/// and pre-caches all v3 SVG icons once per test isolate.
Future<void> loadV3GoldenAssets(WidgetTester tester) async {
  if (_v3AssetsWarm) return;
  await loadCoveFonts();
  await tester.runAsync(() async {
    await V3Icons.precacheAll();
    await V3PrimaryIcons.precacheAll();
    await V3Illustration.precache(V3Art.all);
  });
  _v3AssetsWarm = true;
}

/// Formats the width segment (`320dp`, `411dp`, `840dp`) used in v3 golden filenames.
String v3WidthLabel(Size size) => '${size.width.toInt()}dp';

/// Builds the light-only Material [ThemeData] used by v3 golden surfaces.
ThemeData buildV3GoldenTheme() => CoveTheme.lightTheme.copyWith(
      scaffoldBackgroundColor: V3Colors.bg,
    );

/// Callback invoked after each pumped v3 golden configuration.
/// Defaults to `expectLater(find.byType(MaterialApp), matchesGoldenFile(goldenPath))`.
typedef V3GoldenCaptureCallback = Future<void> Function(
  WidgetTester tester,
  String goldenPath,
  Size size,
  double textScale,
);

/// Pumps a **v3 screen** in **light mode only** across [CoveWidth.cover] (`320`),
/// [CoveWidth.phone] (`411`), and [CoveWidth.wide] (`840`) at **both** `1.0x`
/// and `2.0x` text scales ([kV3ScreenTextScales]) under a fixed clock
/// ([kDefaultGoldenClock] by default), failing immediately on any layout overflow.
///
/// Produces:
/// - `goldens/<name>.{320dp,411dp,840dp}.light.png` (`1.0x`)
/// - `goldens/<name>.{320dp,411dp,840dp}.2x.light.png` (`2.0x`)
Future<void> v3ScreenGoldenMatrix(
  WidgetTester tester,
  String name,
  Widget screen, {
  List<Size> widths = kV3GoldenWidths,
  List<double> textScales = kV3ScreenTextScales,
  List<Override> overrides = const [],
  Widget Function(Widget)? wrap,
  Clock? clock,
  EdgeInsets insets = EdgeInsets.zero,
  String goldenDirectory = 'goldens',
  V3GoldenCaptureCallback? onCapture,
}) async {
  await loadV3GoldenAssets(tester);
  final theme = buildV3GoldenTheme();

  await withClock(clock ?? kDefaultGoldenClock, () async {
    for (final size in widths) {
      final wTag = v3WidthLabel(size);
      for (final scale in textScales) {
        final scaleSuffix = scale == 1.0
            ? ''
            : '.${scale == scale.roundToDouble() ? scale.toInt() : scale}x';
        final goldenPath = '$goldenDirectory/$name.$wTag$scaleSuffix.light.png';
        await _pumpSingleV3Golden(
          tester: tester,
          label: '$name.$wTag$scaleSuffix.light',
          goldenPath: goldenPath,
          size: size,
          textScale: scale,
          insets: insets,
          theme: theme,
          overrides: overrides,
          home: wrap != null ? wrap(screen) : screen,
          onCapture: onCapture,
        );
      }
    }
  });
}

/// Pumps a **v3 atom / pure primitive** in **light mode only** across `320`,
/// `411`, and `840` widths from [CoveWidth] ([kV3GoldenWidths]) at **`1.0x`
/// text scale only** (never `2.0x` — scaled reflow belongs on screens) under a
/// fixed clock ([kDefaultGoldenClock] by default).
///
/// Produces:
/// - `goldens/<name>.{320dp,411dp,840dp}.light.png`
Future<void> v3AtomGoldenMatrix(
  WidgetTester tester,
  String name,
  Widget Function() buildAtom, {
  double? height,
  List<Size> widths = kV3GoldenWidths,
  List<Override> overrides = const [],
  Clock? clock,
  EdgeInsets padding = const EdgeInsets.all(V3Space.pageMargin),
  bool constrainMaxWidth = true,
  AlignmentGeometry alignment = Alignment.topCenter,
  String goldenDirectory = 'goldens',
  V3GoldenCaptureCallback? onCapture,
}) async {
  await loadV3GoldenAssets(tester);
  final theme = buildV3GoldenTheme();

  await withClock(clock ?? kDefaultGoldenClock, () async {
    for (final baseSize in widths) {
      final size = Size(baseSize.width, height ?? baseSize.height);
      final wTag = v3WidthLabel(size);
      final goldenPath = '$goldenDirectory/$name.$wTag.light.png';

      Widget content = buildAtom();
      if (constrainMaxWidth) {
        content = CoveMaxWidth(child: content);
      }

      final home = Material(
        type: MaterialType.transparency,
        child: ColoredBox(
          color: V3Colors.bg,
          child: Padding(
            padding: padding,
            child: Align(
              alignment: alignment,
              child: content,
            ),
          ),
        ),
      );

      await _pumpSingleV3Golden(
        tester: tester,
        label: '$name.$wTag.light',
        goldenPath: goldenPath,
        size: size,
        textScale: 1.0,
        insets: EdgeInsets.zero,
        theme: theme,
        overrides: overrides,
        home: home,
        onCapture: onCapture,
      );
    }
  });
}

Future<void> _pumpSingleV3Golden({
  required WidgetTester tester,
  required String label,
  required String goldenPath,
  required Size size,
  required double textScale,
  required EdgeInsets insets,
  required ThemeData theme,
  required List<Override> overrides,
  required Widget home,
  required V3GoldenCaptureCallback? onCapture,
}) async {
  final originalOnError = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    if (details.exceptionAsString().contains('A RenderFlex overflowed by')) {
      fail('Layout overflow in $label: ${details.exceptionAsString()}');
    }
    originalOnError?.call(details);
  };

  try {
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final scaler = TextScaler.linear(textScale);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: scaler,
            padding: insets,
            viewPadding: insets,
            disableAnimations: true,
          ),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            builder: (context, navChild) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: size,
                textScaler: scaler,
                padding: insets,
                viewPadding: insets,
                disableAnimations: true,
              ),
              child: navChild ?? const SizedBox.shrink(),
            ),
            home: home,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    if (onCapture != null) {
      await onCapture(tester, goldenPath, size, textScale);
    } else {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(goldenPath),
      );
    }
  } finally {
    FlutterError.onError = originalOnError;
  }
}
