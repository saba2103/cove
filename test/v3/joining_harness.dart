// Fixtures for the Joining flow (V3.8k): a HomeController whose pairing
// calls answer from memory, so each state can be reached without a server.
import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';

import 'package:cove/features/backup/drive_backup_controller.dart';
import 'package:cove/features/home/home_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/key_management/invite_link.dart';
import 'package:cove/sync/key_management/pairing_payload.dart';
import 'package:cove/sync/key_management/pairing_relay.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/widgets/v3_keypad.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

const String kJoinCode = '482913';

final PairingPayload kJoinPayload = PairingPayload(
  homeId: 'home_saba',
  homeName: 'Our home',
  symmetricKey: Uint8List(32),
  inviterId: 'saba',
  inviterName: 'Saba',
  createdAt: DateTime.utc(2026, 6, 1, 9),
);

PairingRequestRecord joinRequest({String name = 'Ancy'}) => PairingRequestRecord(
  id: 'req_1',
  code: kJoinCode,
  joinerId: 'ancy',
  joinerName: name,
  joinerPublicKey: base64Encode(Uint8List(32)),
  status: 'pending',
  createdAt: DateTime.utc(2026, 6, 1, 9, 5),
);

/// What the fake does when asked.
class JoinScript {
  /// Thrown by [FakeHomeController.previewPairingCode]; null answers Saba.
  Object? previewError;

  /// Thrown by the code join after "Join Saba"; null waits on [approval].
  Object? joinError;

  /// Completes the code join (approval on the other phone).
  final Completer<void> approval = Completer<void>();

  /// Thrown by createPairingCode; null answers [kJoinCode].
  Object? codeError;

  final StreamController<List<PairingRequestRecord>> requests =
      StreamController<List<PairingRequestRecord>>.broadcast();

  final List<String> calls = <String>[];

  /// V3.20c: codes the rotation makes next (then [kJoinCode]).
  final List<String> nextCodes = <String>[];

  /// V3.20c: codes the Invite page ended.
  final List<String> expired = <String>[];

  // --- V3.10h invite link ---------------------------------------------------

  /// Thrown by previewInviteLink (an [InviteLinkException] for a state, or a
  /// network error); null answers open, from Saba.
  Object? linkPreviewError;

  /// Thrown by redeemInviteLink; null answers [kLinkCode].
  Object? linkRedeemError;

  /// Thrown by createInviteLink / cancelInviteLink.
  Object? linkCreateError;

  /// Saba already made a link in this session (goldens).
  bool linkMade = false;

  /// Saba's link row as the relay shows it.
  final StreamController<InviteLinkRecord?> linkRows =
      StreamController<InviteLinkRecord?>.broadcast();

  /// Requests on the code a redeemed link made.
  final StreamController<List<PairingRequestRecord>> linkRequests =
      StreamController<List<PairingRequestRecord>>.broadcast();
}

/// A fixed token (43 base64url characters) for the fakes.
const String kLinkToken = 'AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_AbCdE';

/// The code a redeemed link makes in the fakes.
const String kLinkCode = '615204';

InviteLinkRecord linkRow({
  String status = 'open',
  String? redeemedCode,
  DateTime? expiresAt,
}) => InviteLinkRecord(
  id: 'link_1',
  tokenHash: InviteLink.hashToken(kLinkToken),
  homeId: 'home_saba',
  inviterId: 'saba',
  expiresAt: expiresAt ?? DateTime.utc(2100, 1, 1),
  status: status,
  createdAt: DateTime.utc(2026, 6, 1, 9),
  redeemedCode: redeemedCode,
);

class FakeHomeController extends HomeController {
  final JoinScript script;
  FakeHomeController(super.ref, this.script);

  @override
  String? cachedPairingCodeFor(String homeId) => null;

  /// V3.20b: every invite caller asks for the payload first.
  @override
  Future<PairingPayload?> getPairingPayload(String homeId) async =>
      kJoinPayload;

  @override
  Future<String> createPairingCode({required String homeId}) async {
    script.calls.add('createPairingCode');
    if (script.codeError != null) throw script.codeError!;
    return kJoinCode;
  }

  /// V3.20c: the Invite page's rotating code (30 s, stored).
  @override
  Future<PairingCodeRecord> mintRotatingPairingCode({
    required String homeId,
    Duration lifetime = const Duration(seconds: 30),
  }) async {
    script.calls.add('createPairingCode');
    if (script.codeError != null) throw script.codeError!;
    final code = script.nextCodes.isNotEmpty
        ? script.nextCodes.removeAt(0)
        : kJoinCode;
    return PairingCodeRecord(
      code: code,
      homeId: homeId,
      inviterId: 'saba',
      expiresAt: clockNow().add(lifetime),
      status: 'open',
      createdAt: clockNow(),
    );
  }

  @override
  Future<void> expirePairingCodes(Iterable<String> codes) async {
    script.expired.addAll(codes);
  }

  @override
  Future<void> approvePairingRequest({
    required PairingRequestRecord request,
    Uint8List? shownPublicKey,
    PairingPayload? payloadOverride,
  }) async {
    script.calls.add('approve:${request.id}');
  }

  @override
  Future<void> declinePairingRequest(String requestId) async {
    script.calls.add('decline:$requestId');
  }

  @override
  Future<PairingCodeLookupResult> previewPairingCode(String rawCode) async {
    script.calls.add('preview:$rawCode');
    if (script.previewError != null) throw script.previewError!;
    return const PairingCodeLookupResult(
      homeName: 'Our home',
      inviterName: 'Saba',
      status: 'open',
    );
  }

  @override
  Future<void> joinHomeFromCode(
    String rawCode, {
    ValueChanged<PendingPairingJoinSession>? onSessionCreated,
    Duration timeout = const Duration(minutes: 10),
  }) async {
    script.calls.add('joinCode:$rawCode');
    if (script.joinError != null) throw script.joinError!;
    await script.approval.future;
  }

  @override
  Future<void> joinHomeFromQr(String qrString) async {
    script.calls.add('joinQr');
  }

  CoveInviteLink? _link;

  @override
  CoveInviteLink? sessionInviteLinkFor(String homeId) =>
      _link ??
      (script.linkMade
          ? CoveInviteLink(token: kLinkToken, expiresAt: DateTime.utc(2100))
          : null);

  @override
  Future<CoveInviteLink> createInviteLink({required String homeId}) async {
    script.calls.add('createLink');
    if (script.linkCreateError != null) throw script.linkCreateError!;
    return _link = CoveInviteLink(
      token: kLinkToken,
      expiresAt: DateTime.utc(2100, 1, 1),
    );
  }

  @override
  Future<void> cancelInviteLink({required String homeId}) async {
    script.calls.add('cancelLink');
    if (script.linkCreateError != null) throw script.linkCreateError!;
    _link = null;
  }

  @override
  Stream<InviteLinkRecord?> watchOwnInviteLink(String homeId) =>
      script.linkRows.stream;

  @override
  Stream<List<PairingRequestRecord>> watchPendingRequestsForCode(
    String code,
  ) => code == kLinkCode ? script.linkRequests.stream : script.requests.stream;

  @override
  Future<InviteLinkLookupResult> previewInviteLink(String token) async {
    script.calls.add('previewLink');
    if (script.linkPreviewError != null) throw script.linkPreviewError!;
    return const InviteLinkLookupResult(
      state: InviteLinkState.open,
      homeName: 'Our home',
      inviterName: 'Saba',
    );
  }

  @override
  Future<String> redeemInviteLink(String token) async {
    script.calls.add('redeemLink');
    if (script.linkRedeemError != null) throw script.linkRedeemError!;
    return kLinkCode;
  }
}

class _Partner extends PartnerProfileNotifier {
  final String? name;
  _Partner(this.name);
  @override
  PartnerProfileState build() => name == null
      ? const PartnerProfileState()
      : PartnerProfileState(displayName: name!, hasCustomName: true);
}

class _NoBackup extends DriveBackupController {
  @override
  DriveBackupState build() => const DriveBackupState(isSupported: false);
}

List<Override> joiningOverrides(JoinScript script, {String? partner = 'Ancy'}) =>
    [
      homeControllerProvider.overrideWith(
        (ref) => FakeHomeController(ref, script),
      ),
      partnerProfileProvider.overrideWith(() => _Partner(partner)),
      driveBackupProvider.overrideWith(_NoBackup.new),
    ];

DateTime clockNow() => clock.now().toUtc();

/// V3.20c: Type the code (692:47939) with the pad, then Join, which asks to
/// join at once (the waiting page follows).
Future<void> typeJoinCode(WidgetTester t, [String code = kJoinCode]) async {
  for (final d in code.split('')) {
    await t.tap(find.byKey(V3Keypad.digitKey(int.parse(d))));
    await t.pump();
  }
  await t.tap(find.byKey(V3JoinScreen.continueKey));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}
