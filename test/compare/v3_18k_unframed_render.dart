// V3.18k: 393-wide renders of the Phase 18 NO-FRAME items that no golden
// shows (the Mood pop-up lines, Delete everything's and Leave's line, Ancy's
// photo in the Mood partner view).
// Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run: flutter test --update-goldens test/compare/v3_18k_unframed_render.dart
import 'package:cove/features/profile/delete_data_dialog.dart' show InviteLinkBeforeWipe;
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/more/files/file_sync_service.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_sheets.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_mood_golden_test.dart' show moodFrameEntries, moodGoldenOverrides;

const _out = '../../build/compare/V3.18k/unframed';
const _size = Size(393, 1000);

Future<void> _render(
  WidgetTester tester,
  String name,
  Widget home, [
  List<Override> overrides = const [],
  Future<void> Function()? act,
]) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = _size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: V3ToastHost(
          autoDismiss: false,
          child: ColoredBox(color: V3Colors.bg, child: home),
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  if (act != null) await act();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_out/$name.393.png'));
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

class _Media implements V3MoodMedia {
  @override
  Future<List<int>?> photo({required bool camera}) async => null;
  @override
  Future<bool> startRecording(String path) async => false;
  @override
  Future<void> stopRecording() async {}
  @override
  Future<void> play(String path) async {}
  @override
  Future<void> stopPlaying() async {}
  @override
  Stream<void> get playbackDone => const Stream.empty();
}

Widget _sheet(Widget sheet) =>
    Scaffold(backgroundColor: V3Colors.bg, body: Align(alignment: Alignment.bottomCenter, child: sheet));

void main() {
  testWidgets('photo pop-up, shared day', (t) =>
      _render(t, 'a_mood_photo_shared', _sheet(V3MoodPhotoSheet(shared: ValueNotifier(true)))));
  testWidgets('photo pop-up, Just me day', (t) =>
      _render(t, 'b_mood_photo_just_me', _sheet(V3MoodPhotoSheet(shared: ValueNotifier(false)))));
  testWidgets('voice note, shared day', (t) => _render(
        t,
        'c_mood_voice_shared',
        _sheet(V3MoodVoiceSheet(media: _Media(), path: 'v.m4a', shared: ValueNotifier(true))),
      ));
  testWidgets('voice note, Just me day', (t) => _render(
        t,
        'd_mood_voice_just_me',
        _sheet(V3MoodVoiceSheet(media: _Media(), path: 'v.m4a', shared: ValueNotifier(false))),
      ));
  testWidgets('Delete everything, a file unreachable', (t) => _render(
        t,
        'e_delete_everything_files_left',
        Scaffold(
          body: V3DeleteEverythingSheet(
            onDelete: (_) async => const StoredFilesRemoval(removed: 1, unreachable: 1),
            hasOpenLink: (_) async => false,
            cancelLink: (_) async => InviteLinkBeforeWipe.none,
          ),
        ),
        const [],
        () async {
          await t.enterText(find.byKey(V3DeleteEverythingSheet.fieldKey), 'DELETE');
          await t.pump();
          await t.tap(find.byKey(V3DeleteEverythingSheet.deleteKey));
          for (var i = 0; i < 6; i++) {
            await t.pump(const Duration(milliseconds: 50));
          }
        },
      ));
  testWidgets('after Leave, a file unreachable', (t) =>
      _render(t, 'f_leave_files_left', const Scaffold(body: Center(child: V3FilesLeftPopup()))));
  testWidgets("Ancy's photo in the Mood partner view", (t) {
    final ancy = moodEntryId(V3MoreFixture.ancyId, '2026-10-21');
    return _render(
      t,
      'g_mood_partner_photo',
      const V3MoodPage(hasBottomNav: false),
      [
        ...moodGoldenOverrides(moodFrameEntries(), attachments: [
          LocalMoodAttachment(id: 'a_photo', entryId: ancy, kind: 'photo', localPath: 'mood/$ancy/a_photo.enc'),
          LocalMoodAttachment(id: 'a_voice', entryId: ancy, kind: 'voice', localPath: 'mood/$ancy/a_voice.enc'),
        ]),
        v3MoodMediaProvider.overrideWithValue(_Media()),
        v3MoodFilesRootProvider.overrideWithValue(() async => null),
        v3MoodScratchRootProvider.overrideWithValue(() async => null),
        v3ViewProvider.overrideWith(() => V3ViewController(V3View.partner)),
      ],
    );
  });
}
