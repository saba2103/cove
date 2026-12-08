// V3.15f: To-do and Mood over the More fixture, from Saba's phone (he made
// the home) or from Ancy's, in a chosen view. Shared by the tests and the
// goldens.
import 'dart:io';

import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

const String moreSaba = V3MoreFixture.youId;
const String moreAncy = V3MoreFixture.ancyId;

class _FixedHomeId extends ActiveHomeNotifier {
  @override
  String? build() => V3MoreFixture.homeId;
}

class _Auth extends AuthNotifier {
  _Auth(this.id);
  final String id;

  @override
  AsyncValue<CoveUser?> build() =>
      AsyncData<CoveUser?>(CoveUser(id: id, email: '$id@example.com'));
}

/// The header as each phone reads it.
V3HomeHeaderData moreHeader({required bool onAncyPhone}) => onAncyPhone
    ? const V3HomeHeaderData(
        viewer: V3AvatarPerson(name: 'Ancy'),
        partner: V3AvatarPerson(name: 'Saba'),
        currentUserId: moreAncy,
        partnerUserId: moreSaba,
      )
    : const V3HomeHeaderData(
        viewer: V3AvatarPerson(name: 'Saba'),
        partner: V3AvatarPerson(name: 'Ancy'),
        currentUserId: moreSaba,
        partnerUserId: moreAncy,
      );

/// The view that shows [person] ("Saba", "Ancy" or null for Together) on
/// the phone in hand.
V3View moreViewOf(String? person, {required bool onAncyPhone}) {
  if (person == null) return V3View.together;
  final mine = (person == 'Ancy') == onAncyPhone;
  return mine ? V3View.viewer : V3View.partner;
}

/// An in-memory home with today's To-do lists and the Mood week.
Future<AppDatabase> moreDb() async {
  final db = AppDatabase(NativeDatabase.memory());
  await V3MoreFixture.today().insertInto(db);
  return db;
}

List<Override> moreOverrides(
  AppDatabase db, {
  required bool onAncyPhone,
  V3View view = V3View.together,
}) {
  final files = Directory.systemTemp.createTempSync('cove_15f');
  return [
    appDatabaseProvider.overrideWithValue(db),
    activeHomeIdProvider.overrideWith(_FixedHomeId.new),
    authProvider.overrideWith(() => _Auth(onAncyPhone ? moreAncy : moreSaba)),
    v3HomeHeaderProvider.overrideWithValue(
      moreHeader(onAncyPhone: onAncyPhone),
    ),
    homeClockNowProvider.overrideWithValue(V3MoreFixture.now),
    v3MoreShowUnshippedProvider.overrideWithValue(true),
    v3MoodWriterProvider.overrideWithValue(
      MoreWriter(
        db: db,
        dispatch:
            ({required eventType, required payload, String? homeId}) async {},
      ),
    ),
    v3MoodFilesRootProvider.overrideWithValue(() async => files),
    v3MoodScratchRootProvider.overrideWithValue(() async => files),
    homeKeyStoreProvider.overrideWithValue(HomeKeyStore()),
    v3ViewProvider.overrideWith(() => V3ViewController(view)),
  ];
}

/// Pumps [page] inside a navigator and returns its container.
Future<ProviderContainer> pumpMorePage(
  WidgetTester tester, {
  required List<Override> overrides,
  required Widget page,
  Size size = const Size(393, 852),
  double textScale = 1,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(autoDismiss: false, child: page),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byWidget(page)));
}
