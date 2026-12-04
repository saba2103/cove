import 'dart:convert';
import 'dart:io';

import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/home/about_cove_screen.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/preferences_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/gallery/v3_gallery_screen.dart';
import 'package:cove/v3/shell/v3_nav.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

class _StubAppDatabase extends Fake implements AppDatabase {
  @override
  Future<void> close() async {}
}

class _FakeAuthNotifier extends Notifier<AsyncValue<CoveUser?>>
    implements AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData(
    CoveUser(
      id: 'user_saba',
      email: 'saba@cove.test',
      displayName: 'Saba',
    ),
  );

  @override
  Future<void> signInWithGoogle() async {}

  @override
  void signInWithDemoUser([
    String name = 'Saba',
    String email = 'saba@cove.local',
  ]) {}

  @override
  Future<void> signOut() async {}
}

class _FakeActiveHomeNotifier extends Notifier<String?>
    implements ActiveHomeNotifier {
  @override
  String? build() => 'home_1';

  @override
  void setActiveHome(String homeId) => state = homeId;
}

class _FakeActivePartnerNotifier extends ActiveHomePartnerNotifier {
  @override
  bool build() => true;
}

class _FakePartnerProfileNotifier extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() => const PartnerProfileState(
    displayName: 'Ancy',
    userId: 'user_ancy',
  );
}

class _FakeUserProfileNotifier extends UserProfileNotifier {
  @override
  UserProfileState build() => const UserProfileState(
    displayName: 'Saba',
    email: 'saba@cove.test',
    hasCustomName: true,
  );
}

class _FakeCurrencyNotifier extends CurrencyNotifier {
  @override
  CurrencyOption build() =>
      const CurrencyOption(code: 'INR', symbol: '₹', name: 'Indian Rupee');
}

List<Override> _aboutScreenOverrides() {
  final seedHome = LocalHome(
    id: 'home_1',
    name: 'Our Cove',
    description: 'Saba & Ancy',
    icon: 'cottage',
    currency: 'INR',
    monthlyBudget: 50000.0,
    createdAt: DateTime(2026, 1, 10, 9, 0),
    createdBy: 'user_saba',
  );

  return <Override>[
    appDatabaseProvider.overrideWithValue(_StubAppDatabase()),
    authProvider.overrideWith(_FakeAuthNotifier.new),
    activeHomeIdProvider.overrideWith(_FakeActiveHomeNotifier.new),
    activeHomeProvider.overrideWith((ref) => Stream.value(seedHome)),
    userHomesProvider.overrideWith((ref) => Stream.value(<LocalHome>[seedHome])),
    activeHomeHasPartnerProvider.overrideWith(_FakeActivePartnerNotifier.new),
    partnerProfileProvider.overrideWith(_FakePartnerProfileNotifier.new),
    userProfileProvider.overrideWith(_FakeUserProfileNotifier.new),
    currencyPreferenceProvider.overrideWith(_FakeCurrencyNotifier.new),
  ];
}

// Minimal 1x1 transparent PNG so Image.asset resolves cleanly in memory.
final Uint8List _kTinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FakeIllustrationBundle extends CachingAssetBundle {
  final Map<String, Uint8List> files;

  _FakeIllustrationBundle(this.files);

  @override
  Future<ByteData> load(String key) async {
    final bytes = files[key];
    if (bytes != null) {
      return ByteData.sublistView(bytes);
    }
    return rootBundle.load(key);
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadCoveFonts();
  });

  group('V3Icons folder ↔ registry bijection', () {
    test('every SVG file in assets/v3/icons has an entry and every entry has a file or painter', () {
      final dir = Directory('assets/v3/icons');
      expect(dir.existsSync(), isTrue);

      final diskFiles = dir
          .listSync()
          .whereType<File>()
          .map((f) => f.uri.pathSegments.last)
          .where((name) => name.endsWith('.svg'))
          .toSet();
      expect(diskFiles, isNotEmpty);

      final registeredFiles = V3Icons.entries.values
          .map((spec) => spec.fileName)
          .whereType<String>()
          .toSet();

      // 1. Every file in assets/v3/icons/ has an entry in V3Icons.entries.
      expect(
        registeredFiles,
        equals(diskFiles),
        reason:
            'Every .svg in assets/v3/icons/ must appear in V3Icons.entries with no extras or omissions.',
      );

      // 2. Every V3IconKey has an entry with EITHER an existing SVG file OR a code painter.
      expect(V3Icons.entries.keys.toSet(), equals(V3IconKey.values.toSet()));
      for (final entry in V3Icons.entries.entries) {
        final key = entry.key;
        final spec = entry.value;
        expect(
          spec.isSvg ^ spec.isCodeDrawn,
          isTrue,
          reason: '$key must have either fileName or painterBuilder, not both/neither.',
        );
        if (spec.isSvg) {
          final file = File(spec.assetPath!);
          expect(
            file.existsSync(),
            isTrue,
            reason: '${spec.assetPath} for $key does not exist on disk.',
          );
          expect(file.readAsStringSync().trim(), isNotEmpty);
        } else {
          expect(spec.painterBuilder, isNotNull);
          expect(
            <V3IconKey>{V3IconKey.up, V3IconKey.down, V3IconKey.tick},
            contains(key),
          );
        }
      }
    });
  });

  group('V3Icons semantics & srcIn colour filter rules', () {
    test('requires semanticLabel unless excludeFromSemantics is true', () {
      expect(
        () => V3Icon(icon: V3IconKey.home),
        throwsAssertionError,
      );
    });

    testWidgets('recolours every SVG except free and flag unless color is explicit, with graphite default on chevronUp/rest/refresh', (tester) async {
      // Confirm check.svg has been centred inside its 24x24 viewBox at 1.5 stroke.
      final checkSvgSource = File('assets/v3/icons/check.svg').readAsStringSync();
      expect(checkSvgSource, contains('viewBox="0 0 24 24"'));
      expect(checkSvgSource, contains('d="M5.5 12.5L9.5 16.5L18.5 7.5"'));
      expect(checkSvgSource, contains('stroke-width="1.5"'));

      // Standalone without V3IconTheme: standard monochrome SVGs (home, check)
      // default to V3Colors.ink; chevronUp/rest/refresh default to V3Colors.graphite
      // as drawn in Figma 486:8639; free and flag preserve baked colours.
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              V3Icons.of(V3IconKey.home, semanticLabel: 'Home'),
              V3Icons.of(V3IconKey.check, semanticLabel: 'Selected'),
              V3Icons.of(V3IconKey.chevronUp, semanticLabel: 'Collapse'),
              V3Icons.of(V3IconKey.rest, semanticLabel: 'Rest'),
              V3Icons.of(V3IconKey.refresh, semanticLabel: 'Refresh'),
              V3Icons.of(V3IconKey.free, semanticLabel: 'Free'),
              V3Icons.of(V3IconKey.flag, semanticLabel: 'Flagged'),
            ],
          ),
        ),
      );

      final defaultSvgs = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).toList();
      expect(defaultSvgs, hasLength(7));
      expect(
        defaultSvgs[0].colorFilter,
        equals(const ColorFilter.mode(V3Colors.ink, BlendMode.srcIn)),
      );
      expect(
        defaultSvgs[1].colorFilter,
        equals(const ColorFilter.mode(V3Colors.ink, BlendMode.srcIn)),
      );
      expect(
        defaultSvgs[2].colorFilter,
        equals(const ColorFilter.mode(V3Colors.graphite, BlendMode.srcIn)),
      );
      expect(
        defaultSvgs[3].colorFilter,
        equals(const ColorFilter.mode(V3Colors.graphite, BlendMode.srcIn)),
      );
      expect(
        defaultSvgs[4].colorFilter,
        equals(const ColorFilter.mode(V3Colors.graphite, BlendMode.srcIn)),
      );
      expect(defaultSvgs[5].colorFilter, isNull, reason: 'free keeps baked #56933A');
      expect(defaultSvgs[6].colorFilter, isNull, reason: 'flag keeps baked #B3430F');

      // Inside V3IconTheme: monochrome icons (including chevronUp/rest/refresh)
      // pick up ambient colour, while free and flag still preserve baked colours
      // until `color:` is passed explicitly.
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: V3IconTheme(
            color: V3Colors.ink,
            child: Column(
              children: [
                V3Icons.of(V3IconKey.money, semanticLabel: 'Money'),
                V3Icons.of(V3IconKey.chevronUp, semanticLabel: 'Collapse'),
                V3Icons.of(V3IconKey.free, semanticLabel: 'Free'),
                V3Icons.of(V3IconKey.flag, semanticLabel: 'Flag'),
                V3Icons.of(
                  V3IconKey.free,
                  color: V3Colors.paper,
                  semanticLabel: 'Free white',
                ),
                V3Icons.of(
                  V3IconKey.flag,
                  color: V3Colors.paper,
                  semanticLabel: 'Flag white',
                ),
              ],
            ),
          ),
        ),
      );

      final themedSvgs = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).toList();
      expect(themedSvgs, hasLength(6));
      expect(
        themedSvgs[0].colorFilter,
        equals(const ColorFilter.mode(V3Colors.ink, BlendMode.srcIn)),
      );
      expect(
        themedSvgs[1].colorFilter,
        equals(const ColorFilter.mode(V3Colors.ink, BlendMode.srcIn)),
      );
      expect(themedSvgs[2].colorFilter, isNull);
      expect(themedSvgs[3].colorFilter, isNull);
      expect(
        themedSvgs[4].colorFilter,
        equals(const ColorFilter.mode(V3Colors.paper, BlendMode.srcIn)),
      );
      expect(
        themedSvgs[5].colorFilter,
        equals(const ColorFilter.mode(V3Colors.paper, BlendMode.srcIn)),
      );
    });

    testWidgets('renders code-drawn up, down, and tick icons with semantics', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: [
                V3Icons.of(V3IconKey.up, semanticLabel: 'Up trend'),
                V3Icons.of(V3IconKey.down, semanticLabel: 'Down trend'),
                V3Icons.of(
                  V3IconKey.tick,
                  color: V3Colors.good,
                  semanticLabel: 'Done',
                ),
              ],
            ),
          ),
        );

        expect(find.byType(CustomPaint), findsNWidgets(3));
        expect(
          tester.getSemantics(find.bySemanticsLabel('Up trend')),
          matchesSemantics(isImage: true, label: 'Up trend'),
        );
        expect(
          tester.getSemantics(find.bySemanticsLabel('Down trend')),
          matchesSemantics(isImage: true, label: 'Down trend'),
        );
        expect(
          tester.getSemantics(find.bySemanticsLabel('Done')),
          matchesSemantics(isImage: true, label: 'Done'),
        );
      } finally {
        handle.dispose();
      }
    });
  });

  group('V3Illustration slots & release-build placeholder guard', () {
    testWidgets('renders dashed placeholder with name when asset is missing in non-release', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CoveTheme.lightTheme,
          home: const Scaffold(
            body: Center(
              child: V3Illustration(
                'day-one-money',
                knownAssetsOverride: <String>{},
                isReleaseBuildOverride: false,
                excludeFromSemantics: false,
              ),
            ),
          ),
        ),
      );

      expect(find.byType(V3IllustrationPlaceholder), findsOneWidget);
      expect(find.text('day-one-money'), findsOneWidget);
    });

    testWidgets('renders asset instead of placeholder when artwork exists (including release)', (tester) async {
      const pngPath = 'assets/v3/illustrations/welcome.png';
      final bundle = _FakeIllustrationBundle(<String, Uint8List>{
        pngPath: _kTinyPng,
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: CoveTheme.lightTheme,
          home: Scaffold(
            body: Center(
              child: V3Illustration(
                'welcome',
                bundle: bundle,
                knownAssetsOverride: const <String>{pngPath},
                isReleaseBuildOverride: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(V3IllustrationPlaceholder), findsNothing);
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('FAILS if a placeholder would be shown in a release build', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CoveTheme.lightTheme,
          home: const Scaffold(
            body: Center(
              child: V3Illustration(
                'missing-art-slot',
                knownAssetsOverride: <String>{},
                isReleaseBuildOverride: true,
              ),
            ),
          ),
        ),
      );

      final Object? caught = tester.takeException();
      expect(caught, isA<FlutterError>());
      expect(
        caught.toString(),
        contains('V3Illustration("missing-art-slot") resolved to a placeholder in a release build'),
      );
      expect(find.byType(V3IllustrationPlaceholder), findsNothing);
    });

    test('release build has no missing V3Illustration slots on release-reachable screens', () {
      final illustrationsDir = Directory('assets/v3/illustrations');
      final availableOnDisk = illustrationsDir.existsSync()
          ? illustrationsDir
                .listSync(recursive: true)
                .whereType<File>()
                .map((f) => f.path.replaceAll('\\', '/'))
                .toSet()
          : <String>{};

      final callPattern = RegExp(r'''V3Illustration\(\s*['"]([^'"]+)['"]''');
      final releaseFiles = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => !f.path.replaceAll('\\', '/').contains('lib/v3/gallery/'));

      final referencedNames = <String>{};
      for (final file in releaseFiles) {
        final src = file.readAsStringSync();
        for (final match in callPattern.allMatches(src)) {
          referencedNames.add(match.group(1)!);
        }
      }

      if (kReleaseMode) {
        for (final name in referencedNames) {
          expect(
            V3Illustration.resolveAssetPath(name, availableOnDisk),
            isNotNull,
            reason:
                'V3Illustration("$name") is used on a release-reachable screen without an asset on disk.',
          );
        }
      }
    });
  });

  group('Debug-only gallery & AboutCoveScreen version tap', () {
    testWidgets('tapping version string on AboutCoveScreen opens V3GalleryScreen in debug', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: _aboutScreenOverrides(),
          child: MaterialApp(
            theme: CoveTheme.lightTheme,
            home: const AboutCoveScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final versionFinder = find.text('Cove v3-alpha.8 (10) · Designed for Two');
      await tester.scrollUntilVisible(versionFinder, 300);
      await tester.pumpAndSettle();
      expect(versionFinder, findsOneWidget);

      await tester.tap(versionFinder);
      await tester.pumpAndSettle();

      expect(find.byType(V3GalleryScreen), findsOneWidget);
      expect(find.text('Gallery'), findsOneWidget);
      expect(find.text('Typography and amounts'), findsOneWidget);

      // Exercise interactive controls inside the gallery (inactive nav places are icon-only).
      await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)));
      await tester.pumpAndSettle();
      expect(find.text('Money'), findsOneWidget);
      expect(find.text('Active tab: Money'), findsOneWidget);

      // Scroll down to verify charts, icons, illustrations, and V3.6c savings sheets render cleanly.
      await tester.scrollUntilVisible(
        find.text('Icons and illustrations'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(V3IllustrationPlaceholder), findsNWidgets(2));

      await tester.scrollUntilVisible(
        find.byKey(V3GalleryScreen.savingsSectionKey),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Savings sheets and kinds'), findsOneWidget);
      expect(find.byKey(V3GalleryScreen.openSavingEmptyButtonKey), findsOneWidget);
      expect(find.byKey(V3GalleryScreen.openSavingFilledButtonKey), findsOneWidget);
      expect(find.byKey(V3GalleryScreen.openSavingWithGoalButtonKey), findsOneWidget);
      expect(find.byKey(V3GalleryScreen.openSavingNoAccountsButtonKey), findsOneWidget);
      expect(find.byKey(V3GalleryScreen.openSavingManyKindsButtonKey), findsOneWidget);
      expect(find.byKey(V3GalleryScreen.openSavingLongNamesButtonKey), findsOneWidget);
      expect(find.byKey(V3GalleryScreen.openSaving200TextButtonKey), findsOneWidget);
      expect(find.byKey(V3GalleryScreen.openNewGoalButtonKey), findsOneWidget);
      expect(find.byKey(V3GalleryScreen.openNewKindButtonKey), findsOneWidget);
    });

    testWidgets('gallery route is unreachable when isDebugOverride is false (release guard)', (tester) async {
      late BuildContext capturedContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: CoveTheme.lightTheme,
          home: Builder(
            builder: (context) {
              capturedContext = context;
              return const Scaffold(body: Text('Release home'));
            },
          ),
        ),
      );

      final pushed = V3DebugGallery.pushIfDebug(
        capturedContext,
        isDebugOverride: false,
      );
      await tester.pumpAndSettle();

      expect(pushed, isFalse);
      expect(find.byType(V3GalleryScreen), findsNothing);
      expect(find.text('Release home'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: CoveTheme.lightTheme,
          home: const V3GalleryScreen(isDebugOverride: false),
        ),
      );
      expect(find.byType(V3Scaffold), findsNothing);
    });
  });
}
