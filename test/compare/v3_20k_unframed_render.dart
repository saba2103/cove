// V3.20k: 393-wide renders of the Phase 20 NO-FRAME items that no golden
// shows (About you, Invite your partner, Type the code, the joiner's pages,
// Edit profile's photo picker, More settings, Export, Backup, Notifications,
// Privacy and Delete everything). Each state is reached as the widget tests
// reach it, over their fakes. Never the live project.
// Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run: flutter test --update-goldens test/compare/v3_20k_unframed_render.dart
import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/drive_backup_controller.dart';
import 'package:cove/features/home/home_controller.dart';
import 'package:cove/features/profile/delete_data_dialog.dart' show InviteLinkBeforeWipe;
import 'package:cove/features/profile/edit_profile_dialog.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/delete_ask.dart';
import 'package:cove/sync/key_management/invite_link.dart';
import 'package:cove/sync/key_management/pairing_payload.dart';
import 'package:cove/sync/share_gate.dart' show ShareKind, ShareSwitches;
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/home/home_headline.dart' show homeClockNowProvider;
import 'package:cove/v3/joining/join_problem.dart';
import 'package:cove/v3/joining/v3_about_you_screen.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:cove/v3/more/export/v3_export_sheet.dart';
import 'package:cove/v3/more/files/file_sync_service.dart' show StoredFilesRemoval;
import 'package:cove/v3/more/profile/delete_ask_flow.dart';
import 'package:cove/v3/more/profile/v3_delete_ask_pages.dart';
import 'package:cove/v3/more/profile/v3_more_settings_page.dart';
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/privacy/share_providers.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_profile_golden_test.dart' show ProfileTestUser, kProfileNow, profileOverrides, profileTestBirthday, profileTestWriteBirthday;
import '../v3/joining_harness.dart';

const _out = '../../build/compare/V3.20k/unframed';
const _phone = Size(393, 852);
const _photoUrl = 'https://example.invalid/avatar.jpg';

// ---------------------------------------------------------------------------
// Pumping and capture.

Future<void> _settle(WidgetTester t, {int rounds = 6}) async {
  for (var i = 0; i < rounds; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f, warnIfMissed: false);
  await _settle(t);
}

Future<void> _pump(
  WidgetTester t,
  List<Override> overrides,
  Widget page, {
  Size size = _phone,
  bool reduceMotion = true,
}) async {
  await loadV3GoldenAssets(t);
  t.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: V3ToastHost(autoDismiss: false, child: page),
      ),
    ),
  );
  await _settle(t);
}

/// Decodes the pictures on screen, drops the caret, then writes `<name>.png`.
/// [settle] false for a page with a spinner that never stops.
Future<void> _shot(WidgetTester t, String name, {bool settle = true}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  for (var round = 0; round < 3; round++) {
    await t.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    if (settle) {
      await t.pumpAndSettle();
    } else {
      await t.pump(const Duration(milliseconds: 100));
    }
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_out/$name.png'));
}

/// [now] fixes the clock; null keeps the test's fake clock (the code
/// rotation counts down on it).
void _render(String name, Future<void> Function(WidgetTester t) body, {DateTime? now}) {
  testWidgets(name, (t) async {
    Future<void> run() async {
      debugNetworkImageHttpClientProvider = _FakeHttp.new;
      try {
        await body(t);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
      } finally {
        debugNetworkImageHttpClientProvider = null;
      }
    }

    if (now == null) return run();
    await withClock(Clock.fixed(now), run);
  });
}

/// A grey page that opens [open] once it is on screen.
class _Opener extends StatefulWidget {
  final void Function(BuildContext context) open;
  const _Opener(this.open);
  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.open(context));
  }

  @override
  Widget build(BuildContext context) => const Scaffold(backgroundColor: V3Colors.bg, body: SizedBox.expand());
}

// ---------------------------------------------------------------------------
// A photo for the network avatar: every URL answers one PNG.

final List<int> _face = () {
  final i = img.Image(width: 160, height: 160);
  img.fill(i, color: img.ColorRgb8(196, 188, 176));
  img.fillCircle(i, x: 80, y: 62, radius: 34, color: img.ColorRgb8(92, 84, 76));
  img.fillCircle(i, x: 80, y: 170, radius: 64, color: img.ColorRgb8(70, 64, 58));
  return img.encodePng(i);
}();

class _FakeHttp implements HttpClient {
  @override
  bool autoUncompress = false;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _FakeRequest();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRequest implements HttpClientRequest {
  @override
  Future<HttpClientResponse> close() async => _FakeResponse();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  @override
  int get statusCode => HttpStatus.ok;
  @override
  int get contentLength => _face.length;
  @override
  HttpClientResponseCompressionState get compressionState => HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      Stream<List<int>>.value(_face).listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A camera that starts and shows nothing (a test has no camera texture):
/// the scan page as it looks before a QR is in view.
void _fakeCamera(WidgetTester t) {
  final m = t.binding.defaultBinaryMessenger;
  const method = MethodChannel('dev.steenbakker.mobile_scanner/scanner/method');
  m.setMockMethodCallHandler(method, (call) async => switch (call.method) {
        'state' => 1,
        'request' => true,
        'start' => <String, Object?>{
            'textureId': 1,
            'numberOfCameras': 1,
            'handlesCropAndRotation': true,
            'naturalDeviceOrientation': 'PORTRAIT_UP',
            'sensorOrientation': 90,
            'size': <String, Object?>{'width': 1280.0, 'height': 720.0},
          },
        _ => null,
      });
  addTearDown(() => m.setMockMethodCallHandler(method, null));
  for (final name in ['event', 'deviceOrientation']) {
    final channel = EventChannel('dev.steenbakker.mobile_scanner/scanner/$name');
    m.setMockStreamHandler(channel, MockStreamHandler.inline(onListen: (_, _) {}));
    addTearDown(() => m.setMockStreamHandler(channel, null));
  }
}

// ---------------------------------------------------------------------------
// About you (as `test/v3/v3_about_you_test.dart`).

class _Auth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() =>
      const AsyncValue.data(CoveUser(id: 'saba', email: 's@example.com', displayName: 'Saba'));
}

class _JoinerAuth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() =>
      const AsyncValue.data(CoveUser(id: 'ancy', email: 'a@example.com', displayName: 'Ancy'));
}

class _Profile extends UserProfileNotifier {
  final String name;
  _Profile([this.name = 'Saba']);
  @override
  UserProfileState build() => UserProfileState(displayName: name, email: 's@example.com');
  @override
  Future<void> saveProfile({required String displayName, String? avatarUrl, required bool useInitials}) async {}
}

class _NoHome extends FakeHomeController {
  _NoHome(super.ref, super.script);
  @override
  Future<PairingPayload> createHome({required String name, String? description, String? currency}) async =>
      throw StateError('offline');
}

class _Backup extends DriveBackupController {
  @override
  DriveBackupState build() => const DriveBackupState(isSupported: true);
}

List<Override> _aboutYou({bool homeFails = false, bool uploadFails = false}) => [
      joiningOverrides(JoinScript(), partner: null)[1],
      authProvider.overrideWith(_Auth.new),
      userProfileProvider.overrideWith(() => _Profile()),
      homeControllerProvider.overrideWith(
        (ref) => homeFails ? _NoHome(ref, JoinScript()) : FakeHomeController(ref, JoinScript()),
      ),
      driveBackupProvider.overrideWith(_Backup.new),
      profilePhotoUploaderProvider.overrideWithValue((_, _) async {
        if (uploadFails) throw StateError('upload failed');
        return _photoUrl;
      }),
    ];

/// The link reads with no inviter's name.
class _NoNameHome extends FakeHomeController {
  _NoNameHome(super.ref, super.script);
  @override
  Future<InviteLinkLookupResult> previewInviteLink(String token) async =>
      const InviteLinkLookupResult(state: InviteLinkState.open, homeName: 'Our home');
}

// ---------------------------------------------------------------------------
// Export, Privacy and Delete fakes.

final DateTime _exportNow = DateTime(2026, 12, 4, 10);

abstract final class _Db {
  static final AppDatabase instance = AppDatabase(NativeDatabase.memory());
}

class _ExportBuilder extends CoveExportBuilder {
  _ExportBuilder() : super(db: _Db.instance, homeId: 'home_1', viewerId: 'user_saba', now: _exportNow);
  @override
  Future<int> rowCount(ExportRange range, {Set<ExportKind>? kinds}) async => 12;
}

class _Locked extends PaperLockController {
  @override
  PaperLockState build() => PaperLockState.locked;
}

List<Override> _export() => [
      v3ExportBuilderProvider.overrideWithValue(_ExportBuilder()),
      paperLockIsWebProvider.overrideWithValue(false),
      paperLockProvider.overrideWith(_Locked.new),
      homeClockNowProvider.overrideWithValue(_exportNow),
    ];

class _Partner extends PartnerProfileNotifier {
  final String? name;
  _Partner(this.name);
  @override
  PartnerProfileState build() =>
      name == null ? const PartnerProfileState() : PartnerProfileState(displayName: name!, hasCustomName: true);
}

final _askAt = DateTime.utc(2026, 12, 12, 10);
final _ask = DeleteAsk(id: 'ask1', askerId: 'user_saba', at: _askAt);

final DeleteSteps _noSteps = DeleteSteps(
  store: DeleteAskStore(prefix: 'v320k'),
  removeStoredFiles: () async => StoredFilesRemoval.none,
  cancelLink: () async => InviteLinkBeforeWipe.none,
  wipeThisPhone: () async {},
  deleteKeys: () async {},
  signOut: () async {},
);

// ---------------------------------------------------------------------------

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    JoinTryLimit.instance.resetForTest();
  });

  // --- About you ------------------------------------------------------------
  _render('About you with a photo', (t) async {
    await _pump(t, _aboutYou(), const V3AboutYouScreen());
    await _tap(t, find.byKey(V3AboutYouScreen.photoKey));
    expect(find.text('Change photo'), findsOneWidget);
    await _shot(t, '01_about_you_change_photo');
  }, now: kProfileNow);

  _render('About you, the home cannot be made', (t) async {
    await _pump(t, _aboutYou(homeFails: true), const V3AboutYouScreen());
    await _tap(t, find.byKey(V3AboutYouScreen.continueKey));
    expect(find.text(kJoinNoConnection), findsOneWidget);
    await _shot(t, '02_about_you_home_not_made');
  }, now: kProfileNow);

  _render('About you, the photo did not upload', (t) async {
    await _pump(t, _aboutYou(uploadFails: true), const V3AboutYouScreen());
    await _tap(t, find.byKey(V3AboutYouScreen.photoKey));
    expect(find.text('The photo did not upload. Try again.'), findsOneWidget);
    await _shot(t, '03_about_you_photo_not_uploaded');
  }, now: kProfileNow);

  // --- Invite your partner (fake clock: the code counts down) ---------------
  _render('Invite, no connection from the start', (t) async {
    final script = JoinScript()..codeError = const SocketException('Failed host lookup');
    await _pump(t, joiningOverrides(script), V3InviteScreen(payload: kJoinPayload));
    expect(find.byKey(V3InviteScreen.offlineKey), findsOneWidget);
    await _shot(t, '07_invite_no_connection_way_01');
  });

  _render('Invite, Reduce Motion', (t) async {
    await _pump(t, joiningOverrides(JoinScript()), V3InviteScreen(payload: kJoinPayload));
    await t.pump(const Duration(seconds: 3));
    expect(find.text('New code in 7'), findsOneWidget);
    await _shot(t, '09_invite_reduce_motion_new_code_in');
  });

  _render('Invite, the stored code died offline', (t) async {
    final script = JoinScript();
    await _pump(t, joiningOverrides(script), V3InviteScreen(payload: kJoinPayload));
    script.codeError = const SocketException('Failed host lookup');
    await t.pump(const Duration(seconds: 15));
    await t.pump(const Duration(seconds: 15));
    await t.pump();
    expect(find.byKey(V3InviteScreen.offlineKey), findsOneWidget);
    await t.ensureVisible(find.byKey(V3InviteScreen.offlineKey));
    await t.pump();
    await _shot(t, '10_invite_no_connection_card');
  });

  // --- Type the code and the joiner ------------------------------------------
  _render('Type the code, five wrong tries', (t) async {
    final script = JoinScript()
      ..previewError = StateError("Invalid or expired 6-digit code. Please check your partner's screen.");
    await _pump(t, joiningOverrides(script), const V3JoinScreen(initialShowManualInput: true));
    for (var i = 0; i < 5; i++) {
      await typeJoinCode(t, '111111');
    }
    await t.pump();
    expect(find.text(kJoinTooManyTries), findsOneWidget);
    await _shot(t, '11_type_the_code_too_many_tries');
  }, now: kProfileNow);

  _render('Joiner waiting after Join', (t) async {
    await _pump(t, joiningOverrides(JoinScript()), const V3JoinScreen(initialShowManualInput: true));
    await typeJoinCode(t);
    await t.pump();
    expect(find.text('Ask Saba to check these words.'), findsOneWidget);
    await _shot(t, '13_joiner_waiting_check_words', settle: false);
  }, now: kProfileNow);

  _render("Joiner's About you, no inviter name", (t) async {
    await _pump(
      t,
      [
        ...joiningOverrides(JoinScript()),
        authProvider.overrideWith(_JoinerAuth.new),
        userProfileProvider.overrideWith(() => _Profile('Ancy')),
      ],
      const V3AboutYouScreen(joiningName: ''),
    );
    expect(find.text('JOINING YOUR PARTNER'), findsOneWidget);
    await _shot(t, '14_joiner_about_you_no_name');
  }, now: kProfileNow);

  _render('Join page, no inviter name', (t) async {
    await _pump(
      t,
      [
        homeControllerProvider.overrideWith((ref) => _NoNameHome(ref, JoinScript())),
        ...joiningOverrides(JoinScript()).skip(1),
      ],
      const V3JoinScreen(inviteToken: kLinkToken),
    );
    expect(find.text('Join your partner on Cove'), findsWidgets);
    await _shot(t, '14_join_accept_no_name');
  }, now: kProfileNow);

  _render('The scan page', (t) async {
    _fakeCamera(t);
    await _pump(t, joiningOverrides(JoinScript()), const V3JoinScreen());
    await _shot(t, '44_join_scan_page');
  }, now: kProfileNow);

  // --- Edit profile and More settings -----------------------------------------
  _render("Edit profile's Change photo picker", (t) async {
    await _pump(
      t,
      profileOverrides(user: () => ProfileTestUser(photo: _photoUrl)),
      _Opener(
        (c) => V3Sheet.show<bool>(
          context: c,
          barrierLabel: 'Close',
          builder: (_) => const V3EditProfileSheet(
            readBirthday: profileTestBirthday,
            writeBirthday: profileTestWriteBirthday,
          ),
        ),
      ),
    );
    await _tap(t, find.byKey(V3EditProfileSheet.changePhotoKey));
    expect(find.text(V3EditProfileSheet.removeLabel), findsOneWidget);
    await _shot(t, '20_edit_profile_change_photo_picker');
  }, now: kProfileNow);

  _render('Currency picker', (t) async {
    await _pump(t, profileOverrides(), const V3MoreSettingsPage());
    await _tap(t, find.byKey(V3MoreSettingsPage.rowKey(V3MoreSettingsRow.currency)));
    expect(find.text('CURRENCY'), findsOneWidget);
    await _shot(t, '23_more_settings_currency_picker');
  }, now: kProfileNow);

  _render('Export dates picker', (t) async {
    await _pump(t, _export(), _Opener(V3ExportSheet.show));
    await _tap(t, find.byKey(V3ExportSheet.datesKey));
    expect(find.text(ExportCopy.thisYear), findsWidgets);
    await _shot(t, '24_export_dates_picker');
  }, now: _exportNow);

  _render('Backup before the first backup', (t) async {
    await _pump(
      t,
      profileOverrides(backup: const DriveBackupState(isLoaded: true)),
      const V3BackupPage(),
    );
    expect(find.text('No backups yet'), findsOneWidget);
    await _shot(t, '26_backup_no_backups_yet');
  }, now: kProfileNow);

  _render('Notifications, no partner', (t) async {
    await _pump(t, profileOverrides(partner: null), const V3NotificationsPage());
    expect(find.text('Asks from your partner always come through.'), findsOneWidget);
    await _shot(t, '28_notifications_no_partner');
  }, now: kProfileNow);

  _render('Export cancelled', (t) async {
    await _pump(
      t,
      _export(),
      _Opener(
        (c) => V3Popup.show<void>(
          context: c,
          builder: (_) => const V3ExportSheet(initialStage: ExportStage.cancelled),
        ),
      ),
    );
    expect(find.text(ExportCopy.cancelled), findsOneWidget);
    await _shot(t, '29_export_cancelled');
  }, now: _exportNow);

  _render('Privacy, a switch just tapped', (t) async {
    await _pump(
      t,
      [
        ...profileOverrides(),
        shareSwitchesProvider.overrideWith(() => ShareSwitchesNotifier(const ShareSwitches())),
        shareSettingWriterProvider.overrideWithValue((_, _) async {}),
      ],
      const V3PrivacyPage(),
    );
    await _tap(t, find.byKey(V3PrivacyPage.switchKey(ShareKind.spends)));
    expect(find.text('Your spends off'), findsOneWidget);
    await _shot(t, '32_privacy_spends_off_toast');
  }, now: kProfileNow);

  _render('Privacy, no partner', (t) async {
    await _pump(
      t,
      [
        ...profileOverrides(partner: null),
        shareSwitchesProvider.overrideWith(() => ShareSwitchesNotifier(const ShareSwitches())),
      ],
      const V3PrivacyPage(),
    );
    expect(find.text('What your partner sees'), findsOneWidget);
    await _shot(t, '34_privacy_no_partner');
  }, now: kProfileNow);

  // --- Delete -----------------------------------------------------------------
  _render('Delete only on this phone?', (t) async {
    await _pump(
      t,
      [
        partnerProfileProvider.overrideWith(() => _Partner('Ancy')),
        deleteAskPartnerIdProvider.overrideWithValue('user_ancy'),
        deleteAskStateProvider.overrideWith((ref) => Stream.value(DeleteAskState(mine: _ask))),
        deleteStepsProvider.overrideWithValue(_noSteps),
      ],
      _Opener(V3DeleteAskWaitingPage.show),
    );
    await _tap(t, find.byKey(V3DeleteAskWaitingPage.onlyHereKey));
    expect(find.text('DELETE ONLY ON THIS PHONE?'), findsOneWidget);
    await _shot(t, '41_delete_only_on_this_phone');
  }, now: _askAt.add(const Duration(minutes: 30)));

  _render('Delete everything, alone', (t) async {
    await _pump(
      t,
      [
        // No partner: the app's default partner state ("Partner").
        partnerProfileProvider.overrideWith(() => _Partner(null)),
        deleteAskPartnerIdProvider.overrideWithValue(''),
        deleteAskStateProvider.overrideWith((ref) => Stream.value(DeleteAskState.none)),
      ],
      _Opener(
        (c) => V3Popup.show<void>(
          context: c,
          builder: (_) => V3DeleteEverythingSheet(
            onDelete: (_) async {},
            hasOpenLink: (_) async => false,
            onAsk: (_) async {},
          ),
        ),
      ),
    );
    expect(find.textContaining('This wipes what Cove keeps on this phone'), findsOneWidget);
    await _shot(t, '45_delete_everything_alone');
  }, now: kProfileNow);
}
