import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/mood_form.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_sheets.dart';
import 'package:cove/v3/more/mood/v3_mood_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/v3_photo_viewer_test.dart' show v3TestPng;
import 'golden_harness.dart';
import 'v3_mood_golden_test.dart' show moodFrameEntries, moodGoldenOverrides;

const String _today = '2026-10-21';

class _Media implements V3MoodMedia {
  @override
  Future<List<int>?> photo({required bool camera}) async => v3TestPng(120, 120);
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

/// Before today: your entry for today is not there yet (692:43034).
List<LocalMoodEntry> _beforeToday() => [
  for (final e in moodFrameEntries())
    if (!(e.date == _today && e.memberId == V3MoreFixture.youId)) e,
];

/// The Mood flow of `V3.19f`, each frame at 393 and 320 (1x), the sheet at
/// 200 percent on 320 x 568.
void main() {
  late Directory scratch;
  setUpAll(() => scratch = Directory.systemTemp.createTempSync('v319f'));
  tearDownAll(() => scratch.deleteSync(recursive: true));
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  List<Override> overrides(List<LocalMoodEntry> entries) => [
    ...moodGoldenOverrides(
      entries,
      goods: V3MoreFixture.moodInsights().goodThings,
    ),
    v3MoodMediaProvider.overrideWithValue(_Media()),
    v3MoodScratchRootProvider.overrideWithValue(() async => scratch),
    v3MoodFilesRootProvider.overrideWithValue(() async => null),
  ];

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

  Future<void> openAdd(WidgetTester tester, {bool pick = true}) async {
    await tap(tester, find.byKey(V3MoodPage.addKey));
    if (!pick) return;
    await tap(tester, find.byKey(V3MoodControl.faceKey(4)));
    // Calm is first, so showing it keeps the chip row at its start.
    await tap(tester, find.byKey(V3MoodForm.feelingKey('Calm')));
    await tester.tap(find.byKey(V3MoodForm.feelingKey('Grateful')));
    await tester.pumpAndSettle();
  }

  Future<void> record(WidgetTester tester, int seconds) async {
    await tap(tester, find.byKey(V3MoodForm.voiceKey));
    for (var i = 0; i < seconds; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  V3GoldenCaptureCallback after(
    Future<void> Function(WidgetTester tester) steps,
  ) => (tester, path, size, scale) async {
    await steps(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
    // Close any sheet so the next size starts clean.
    await tester.pumpWidget(const SizedBox());
    await real(tester);
  };

  const tall = [Size(393, 1405), Size(320, 1600)];
  const phone = [Size(393, 852), Size(320, 700)];
  final cases =
      <
        String,
        (
          List<Size>,
          List<double>,
          List<LocalMoodEntry>,
          V3GoldenCaptureCallback?,
        )
      >{
        // 692:43034
        'v3_19f_mood_before_today': (tall, const [1.0], _beforeToday(), null),
        // 692:43242
        'v3_19f_mood_saved': (tall, const [1.0], moodFrameEntries(), null),
        // 692:43455
        'v3_19f_mood_add': (
          phone,
          const [1.0],
          _beforeToday(),
          after((t) => openAdd(t)),
        ),
        // 692:43555
        'v3_19f_mood_recording': (
          phone,
          const [1.0],
          _beforeToday(),
          after((t) async {
            await openAdd(t);
            await record(t, 12);
          }),
        ),
        // 692:43684
        'v3_19f_mood_voice_saved': (
          phone,
          const [1.0],
          _beforeToday(),
          after((t) async {
            await openAdd(t);
            await t.enterText(
              find.byKey(V3MoodForm.lineKey),
              'Long walk with Lyla after work.',
            );
            await record(t, 24);
            await tap(t, find.byKey(V3MoodForm.stopKey));
            await t.enterText(
              find.byKey(V3MoodForm.goodKey(1)),
              'Walk with Lyla',
            );
            await t.enterText(find.byKey(V3MoodForm.goodKey(2)), 'Amma called');
            await t.pumpAndSettle();
            FocusManager.instance.primaryFocus?.unfocus();
            await t.pumpAndSettle();
          }),
        ),
        // 692:43826
        'v3_19f_mood_today_view': (
          phone,
          const [1.0],
          moodFrameEntries(),
          after((t) => tap(t, find.byKey(V3MoodPage.myRowKey))),
        ),
        // 692:46306
        'v3_19f_mood_photo_popup': (
          phone,
          const [1.0],
          _beforeToday(),
          after((t) async {
            await openAdd(t, pick: false);
            await tap(t, find.byKey(V3MoodForm.photoKey));
          }),
        ),
        // 692:46319
        'v3_19f_mood_photo_line': (
          phone,
          const [1.0],
          _beforeToday(),
          after((t) async {
            await openAdd(t, pick: false);
            await tap(t, find.byKey(V3MoodForm.photoKey));
            await tap(t, find.byKey(V3MoodPhotoSheet.galleryKey));
            await t.ensureVisible(find.byKey(V3MoodForm.photoRowKey));
            await t.pumpAndSettle();
          }),
        ),
        // 692:46342
        'v3_19f_mood_not_enough': (
          phone,
          const [1.0],
          [
            for (final e in moodFrameEntries())
              if (e.date == '2026-10-20' && e.memberId == V3MoreFixture.youId)
                e,
          ],
          null,
        ),
        // The sheet at 200 percent on 320 x 568, recording, with a photo.
        'v3_19f_mood_add_large': (
          const [Size(320, 568)],
          const [2.0],
          _beforeToday(),
          after((t) async {
            await openAdd(t);
            await tap(t, find.byKey(V3MoodForm.photoKey));
            await tap(t, find.byKey(V3MoodPhotoSheet.galleryKey));
            await record(t, 5);
            await t.ensureVisible(find.byKey(V3MoodForm.recordingKey));
            await t.pumpAndSettle();
          }),
        ),
      };

  for (final e in cases.entries) {
    testWidgets(e.key, (tester) async {
      final (sizes, scales, entries, capture) = e.value;
      await v3ScreenGoldenMatrix(
        tester,
        e.key,
        const V3MoodPage(hasBottomNav: false),
        widths: sizes,
        textScales: scales,
        overrides: overrides(entries),
        clock: Clock.fixed(V3MoreFixture.now),
        onCapture: capture,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
