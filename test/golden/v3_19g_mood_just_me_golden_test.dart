import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/mood_form.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_add_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';
import 'v3_mood_golden_test.dart' show moodFrameEntries, moodGoldenOverrides;

const String _today = '2026-10-21';

class _Media implements V3MoodMedia {
  @override
  Future<List<int>?> photo({required bool camera}) async => null;
  @override
  Future<bool> startRecording(String path) async => true;
  @override
  Future<void> stopRecording() async {}
  @override
  Future<void> play(String path) async {}
  @override
  Future<void> stopPlaying() async {}
  @override
  Future<Duration?> lengthOf(String path) async => null;
  @override
  Stream<void> get playbackDone => const Stream.empty();
}

List<LocalMoodEntry> _beforeToday() => [
  for (final e in moodFrameEntries())
    if (!(e.date == _today && e.memberId == V3MoreFixture.youId)) e,
];

/// `V3.19g`: Add today's mood with **Just me** off (Figma 692:43455, the
/// default) and on (prototype `wave8.js`, entry 48), at 393 and 320, scrolled
/// to the row above Save mood.
void main() {
  late Directory scratch;
  setUpAll(() => scratch = Directory.systemTemp.createTempSync('v319g'));
  tearDownAll(() => scratch.deleteSync(recursive: true));
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> real(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await real(tester);
    await tester.pumpAndSettle();
  }

  for (final on in [false, true]) {
    final name = 'v3_19g_mood_add_just_me_${on ? 'on' : 'off'}';
    testWidgets(name, (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        name,
        const V3MoodPage(hasBottomNav: false),
        widths: const [Size(393, 852), Size(320, 700)],
        textScales: const [1.0],
        overrides: [
          ...moodGoldenOverrides(
            _beforeToday(),
            goods: V3MoreFixture.moodInsights().goodThings,
          ),
          v3MoodMediaProvider.overrideWithValue(_Media()),
          v3MoodScratchRootProvider.overrideWithValue(() async => scratch),
          v3MoodFilesRootProvider.overrideWithValue(() async => null),
        ],
        clock: Clock.fixed(V3MoreFixture.now),
        onCapture: (tester, path, size, scale) async {
          await tap(tester, find.byKey(V3MoodPage.addKey));
          await tap(tester, find.byKey(V3MoodControl.faceKey(4)));
          await tap(tester, find.byKey(V3MoodForm.feelingKey('Calm')));
          await tester.tap(find.byKey(V3MoodForm.feelingKey('Grateful')));
          await tester.pumpAndSettle();
          if (on) await tap(tester, find.byKey(V3MoodJustMeRow.rowKey));
          await tester.ensureVisible(find.byKey(V3MoodAddSheet.saveKey));
          await tester.pumpAndSettle();
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(path),
          );
          await tester.pumpWidget(const SizedBox());
          await real(tester);
        },
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
