// V3.20a: About you and the first-open order (692:47831, change 05, 13, 41).
// Welcome → Start → About you → the home "Cove" is made → Invite your
// partner → Done lands home. Empty name; photo and no photo; back; closing
// the app on About you; Restore and Sign out untouched; the home's name; no
// number or code field anywhere in the walk; 320 x 568 at 200%.
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/drive_backup_controller.dart';
import 'package:cove/features/home/home_controller.dart';
import 'package:cove/features/profile/edit_profile_dialog.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/key_management/pairing_payload.dart';
import 'package:cove/v3/joining/join_problem.dart';
import 'package:cove/v3/joining/v3_about_you_screen.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart' show V3ProfilePhoto;
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import '../golden/golden_harness.dart';
import 'joining_harness.dart';

const ValueKey<String> _firstKey = ValueKey<String>('first_route');
const String _photoUrl = 'https://example.invalid/avatar.jpg';

class _Auth extends AuthNotifier {
  int signOuts = 0;
  @override
  AsyncValue<CoveUser?> build() => const AsyncValue.data(
    CoveUser(id: 'saba', email: 's@example.com', displayName: 'Saba Google'),
  );
  @override
  Future<void> signOut() async => signOuts++;
}

class _Profile extends UserProfileNotifier {
  final List<String> log;
  _Profile(this.log);
  @override
  UserProfileState build() => const UserProfileState(
    displayName: 'Saba Google',
    avatarUrl: 'https://example.invalid/google.jpg',
    email: 's@example.com',
  );
  @override
  Future<void> saveProfile({
    required String displayName,
    String? avatarUrl,
    required bool useInitials,
  }) async {
    log.add('save:$displayName|${avatarUrl ?? '-'}|$useInitials');
    state = UserProfileState(
      displayName: displayName,
      avatarUrl: avatarUrl,
      email: state.email,
      hasCustomName: true,
      hasCustomAvatar: true,
    );
  }
}

class _Homes extends FakeHomeController {
  final List<String> log;
  bool fail = false;
  _Homes(super.ref, super.script, this.log);

  @override
  Future<PairingPayload> createHome({
    required String name,
    String? description,
    String? currency,
  }) async {
    if (fail) throw StateError('offline');
    log.add('createHome:$name|${description ?? '-'}');
    return PairingPayload(
      homeId: 'home_new',
      homeName: name,
      symmetricKey: kJoinPayload.symmetricKey,
      inviterId: 'saba',
      inviterName: 'Saba',
      createdAt: DateTime.utc(2026, 12, 11),
    );
  }
}

class _Backup extends DriveBackupController {
  @override
  DriveBackupState build() => const DriveBackupState(isSupported: true);
}

class _Rig {
  final log = <String>[];
  _Auth auth = _Auth();
  late _Homes homes;
  int picks = 0;
  bool failHome = false;
}

Future<_Rig> _pump(
  WidgetTester tester, {
  _Rig? rig,
  Widget page = const V3WelcomeScreen(),
  Size size = const Size(393, 852),
  double textScale = 1,
}) async {
  rig ??= _Rig();
  final r = rig;
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        // The partner override only (no partner yet); the home and backup
        // fakes are this file's own.
        joiningOverrides(JoinScript(), partner: null)[1],
        authProvider.overrideWith(() => r.auth = _Auth()),
        userProfileProvider.overrideWith(() => _Profile(r.log)),
        homeControllerProvider.overrideWith(
          (ref) => r.homes = (_Homes(ref, JoinScript(), r.log)
            ..fail = r.failHome),
        ),
        driveBackupProvider.overrideWith(_Backup.new),
        profilePhotoUploaderProvider.overrideWithValue((_, source) async {
          r.picks++;
          r.log.add('pick:${source.name}');
          return _photoUrl;
        }),
      ],
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            key: _firstKey,
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(builder: (_) => page),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  return r;
}

Future<void> _start(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(V3WelcomeScreen.startKey));
  await tester.tap(find.byKey(V3WelcomeScreen.startKey));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _tapKey(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pump();
  await tester.tap(find.byKey(key));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

V3Button _continue(WidgetTester tester) =>
    tester.widget<V3Button>(find.byKey(V3AboutYouScreen.continueKey));

/// Every on-screen text field is the name field (no number, no code, no
/// partner name, no home name).
void _onlyTheNameField(WidgetTester tester) {
  final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
  for (final f in fields) {
    expect(f.key, V3AboutYouScreen.nameKey);
  }
  for (final word in ['number', 'Phone', 'Step', 'Who\'s it with', 'Your home',
      'The Nest']) {
    expect(find.textContaining(word), findsNothing, reason: word);
  }
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('the order on a fresh account: Welcome, About you, the home '
      '"Cove", Invite your partner, Done lands home', (tester) async {
    final rig = await _pump(tester);
    expect(find.byType(TextField), findsNothing);
    await _start(tester);

    expect(find.byKey(V3AboutYouScreen.pageKey), findsOneWidget);
    expect(find.text('About you'), findsOneWidget);
    expect(find.text('Your partner sees your name and photo.'), findsOneWidget);
    expect(find.text('Add a photo'), findsOneWidget);
    expect(find.text('YOUR NAME'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.textContaining('STEP'), findsNothing);
    _onlyTheNameField(tester);

    // Prefilled from Google, editable; the initial follows what is typed.
    expect(find.text('Saba Google'), findsOneWidget);
    expect(find.text('Or Cove shows your initial, S.'), findsOneWidget);
    await tester.enterText(find.byKey(V3AboutYouScreen.nameKey), 'Ancy');
    await tester.pump();
    expect(find.text('Or Cove shows your initial, A.'), findsOneWidget);
    await tester.enterText(find.byKey(V3AboutYouScreen.nameKey), 'Saba');
    await tester.pump();

    await _tapKey(tester, V3AboutYouScreen.continueKey);
    await tester.pump(const Duration(milliseconds: 600));
    // The name is saved first, then the home is made with the name "Cove".
    expect(rig.log, ['save:Saba|-|true', 'createHome:Cove|-']);
    expect(find.byType(V3InviteScreen), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await _tapKey(tester, V3InviteScreen.doneKey);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(_firstKey), findsOneWidget);
    expect(find.byType(V3InviteScreen), findsNothing);
  });

  testWidgets('an empty name keeps Continue off and saves nothing',
      (tester) async {
    final rig = await _pump(tester, page: const V3AboutYouScreen());
    await tester.enterText(find.byKey(V3AboutYouScreen.nameKey), '   ');
    await tester.pump();
    expect(_continue(tester).onPressed, isNull);
    expect(find.byKey(V3AboutYouScreen.initialLineKey), findsNothing);
    await tester.tap(find.byKey(V3AboutYouScreen.continueKey));
    await tester.pump();
    expect(rig.log, isEmpty);
    await tester.enterText(find.byKey(V3AboutYouScreen.nameKey), 'S');
    await tester.pump();
    expect(_continue(tester).onPressed, isNotNull);
  });

  testWidgets('a photo: the same uploader as Edit profile, saved with the '
      'name; the button reads Change photo', (tester) async {
    final rig = await _pump(tester, page: const V3AboutYouScreen());
    expect(find.bySemanticsLabel('Add a photo'), findsOneWidget);
    await _tapKey(tester, V3AboutYouScreen.photoKey);
    expect(rig.picks, 1);
    expect(find.text('Change photo'), findsOneWidget);
    expect(find.bySemanticsLabel('Change photo'), findsOneWidget);
    expect(find.byKey(V3AboutYouScreen.initialLineKey), findsNothing);
    await _tapKey(tester, V3AboutYouScreen.continueKey);
    expect(rig.log.last, 'createHome:Cove|-');
    expect(rig.log, contains('save:Saba Google|$_photoUrl|false'));
  });

  testWidgets('no photo: the Google photo is not taken; initials are used',
      (tester) async {
    final rig = await _pump(tester, page: const V3AboutYouScreen());
    await _tapKey(tester, V3AboutYouScreen.continueKey);
    expect(rig.log.first, 'save:Saba Google|-|true');
  });

  testWidgets('back returns to the Welcome wheel and saves nothing',
      (tester) async {
    final rig = await _pump(tester);
    await _start(tester);
    await _tapKey(tester, V3AboutYouScreen.backKey);
    expect(find.byKey(V3WelcomeScreen.pageKey), findsOneWidget);
    expect(find.byKey(V3AboutYouScreen.pageKey), findsNothing);
    expect(rig.log, isEmpty);
  });

  testWidgets('closed on About you: it opens on the Welcome wheel again, '
      'signed in, with nothing half made', (tester) async {
    final rig = _Rig();
    await _pump(tester, rig: rig);
    await _start(tester);
    await tester.enterText(find.byKey(V3AboutYouScreen.nameKey), 'Saba');
    await tester.pump();
    // The app is closed: a new tree from scratch, as the gate would draw it.
    await _pump(tester, rig: rig);
    expect(find.byKey(V3WelcomeScreen.pageKey), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(V3WelcomeScreen.pageKey)),
    );
    expect(container.read(authProvider).value?.id, 'saba');
    expect(rig.log, isEmpty);
  });

  testWidgets('the home cannot be made: the Joining line, and nothing moves on',
      (tester) async {
    final rig = _Rig()..failHome = true;
    await _pump(tester, rig: rig, page: const V3AboutYouScreen());
    await _tapKey(tester, V3AboutYouScreen.continueKey);
    expect(find.text(kJoinNoConnection), findsOneWidget);
    expect(find.byType(V3InviteScreen), findsNothing);
  });

  testWidgets('Restore and Sign out stay on the Welcome wheel',
      (tester) async {
    final rig = await _pump(tester);
    expect(find.byKey(V3WelcomeScreen.restoreKey), findsOneWidget);
    await _tapKey(tester, V3WelcomeScreen.signOutKey);
    expect(rig.auth.signOuts, 1);
  });

  testWidgets('320 x 568 at 200%: About you scrolls, focus on the name, '
      'Continue reachable, the photo is one button', (tester) async {
    await _pump(
      tester,
      page: const V3AboutYouScreen(),
      size: const Size(320, 568),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    final field = tester.widget<TextField>(
      find.byKey(V3AboutYouScreen.nameKey),
    );
    expect(field.focusNode!.hasFocus, isTrue);
    expect(find.bySemanticsLabel('Add a photo'), findsOneWidget);
    await tester.ensureVisible(find.byKey(V3AboutYouScreen.continueKey));
    await tester.pump();
    final r = tester.getRect(find.byKey(V3AboutYouScreen.continueKey));
    expect(r.bottom, lessThanOrEqualTo(568));
  });

  group('no photo shows the initial in every avatar', () {
    testWidgets('the avatar stack (Home header, Who pays, Together) and '
        'the Profile photo', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildV3GoldenTheme(),
          home: const Scaffold(
            body: Column(
              children: [
                V3AvatarStack(
                  people: [
                    V3AvatarPerson(name: 'Saba'),
                    V3AvatarPerson(name: 'ancy'),
                  ],
                ),
                V3ProfilePhoto(person: V3AvatarPerson(name: 'Saba')),
              ],
            ),
          ),
        ),
      );
      expect(find.text('S'), findsNWidgets(2));
      expect(find.text('A'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    test('a photo resolves to an image, none to the initial', () {
      expect(const V3AvatarPerson(name: 'Saba').resolvedImage, isNull);
      expect(
        const V3AvatarPerson(name: 'Saba', avatarUrl: _photoUrl).resolvedImage,
        isNotNull,
      );
      expect(const V3AvatarPerson(name: ' saba').initial, 'S');
    });
  });

  group("the joiner's About you (692:47862, V3.20d)", () {
    testWidgets('the same page with the frame\'s words: JOINING SABA, the '
        'line, the Google name, Continue; nobody names anybody', (
      tester,
    ) async {
      await _pump(tester, page: const V3AboutYouScreen(joiningName: 'Saba'));
      expect(find.text('JOINING SABA'), findsOneWidget);
      expect(find.text('About you'), findsOneWidget);
      expect(find.text('Your partner sees your name and photo.'), findsOneWidget);
      expect(find.text('Saba Google'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(find.textContaining('called you'), findsNothing);
      expect(find.textContaining('Change it if you like'), findsNothing);
      _onlyTheNameField(tester);
      // The eyebrow sits above the title.
      expect(
        tester.getBottomLeft(find.byKey(V3AboutYouScreen.eyebrowKey)).dy,
        lessThan(tester.getTopLeft(find.text('About you')).dy),
      );
    });

    testWidgets('sign-up has no eyebrow', (tester) async {
      await _pump(tester, page: const V3AboutYouScreen());
      expect(find.byKey(V3AboutYouScreen.eyebrowKey), findsNothing);
    });

    testWidgets('an unknown inviter: JOINING YOUR PARTNER', (tester) async {
      await _pump(tester, page: const V3AboutYouScreen(joiningName: ' '));
      expect(find.text('JOINING YOUR PARTNER'), findsOneWidget);
    });

    testWidgets('Continue saves the name and photo, makes no home, opens Home',
        (tester) async {
      final rig = await _pump(
        tester,
        page: const V3AboutYouScreen(joiningName: 'Saba'),
      );
      await tester.enterText(find.byKey(V3AboutYouScreen.nameKey), 'Ancy');
      await tester.pump();
      expect(find.text('Or Cove shows your initial, A.'), findsOneWidget);
      await _tapKey(tester, V3AboutYouScreen.continueKey);
      expect(rig.log, ['save:Ancy|-|true']);
      expect(find.byKey(_firstKey), findsOneWidget);
      expect(find.byType(V3InviteScreen), findsNothing);
    });

    testWidgets('from a link: Join Saba on Cove, the words, then About you, '
        'then Home', (tester) async {
      final rig = _Rig();
      await _pump(
        tester,
        rig: rig,
        page: const V3JoinScreen(inviteToken: kLinkToken),
      );
      await tester.pumpAndSettle();
      expect(find.text('Join Saba on Cove'), findsNWidgets(2));
      await _tapKey(tester, V3JoinScreen.joinKey);
      rig.homes.script.approval.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(V3AboutYouScreen.pageKey), findsOneWidget);
      expect(find.text('JOINING SABA'), findsOneWidget);
      expect(find.byKey(V3JoinScreen.pageKey), findsNothing);
      await _tapKey(tester, V3AboutYouScreen.continueKey);
      await tester.pumpAndSettle();
      expect(rig.log, ['save:Saba Google|-|true']);
      expect(find.byKey(_firstKey), findsOneWidget);
    });
  });

  test('a new home is named Cove', () {
    expect(kV3NewHomeName, 'Cove');
    expect(ImageSource.gallery.name, 'gallery');
  });
}
