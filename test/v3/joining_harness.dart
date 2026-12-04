// Fixtures for the Joining flow (V3.8k): a HomeController whose pairing
// calls answer from memory, so each state can be reached without a server.
import 'dart:async';
import 'dart:convert';

import 'package:cove/features/backup/drive_backup_controller.dart';
import 'package:cove/features/home/home_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/key_management/pairing_payload.dart';
import 'package:cove/sync/key_management/pairing_relay.dart';
import 'package:flutter/foundation.dart';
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
}

class FakeHomeController extends HomeController {
  final JoinScript script;
  FakeHomeController(super.ref, this.script);

  @override
  String? cachedPairingCodeFor(String homeId) => null;

  @override
  Future<String> createPairingCode({required String homeId}) async {
    script.calls.add('createPairingCode');
    if (script.codeError != null) throw script.codeError!;
    return kJoinCode;
  }

  @override
  Stream<List<PairingRequestRecord>> watchPendingRequestsForCode(
    String code,
  ) => script.requests.stream;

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
