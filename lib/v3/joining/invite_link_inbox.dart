import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/key_management/invite_link.dart';

/// The invite token Cove was opened with (V3.10h), waiting until the app
/// knows who is signed in and whether this phone has a home. Held in memory
/// only: never saved, logged or sent anywhere but the link lookup.
class PendingInviteToken extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String token) => state = token;
  void clear() => state = null;
}

final pendingInviteTokenProvider =
    NotifierProvider<PendingInviteToken, String?>(PendingInviteToken.new);

/// V3.21j: the 6-digit code Cove was opened with (`cove://join#c=<code>`,
/// or the https form). Memory only, like the token; it lives 30 seconds.
class PendingInviteCode extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String code) => state = code;
  void clear() => state = null;
}

final pendingInviteCodeProvider =
    NotifierProvider<PendingInviteCode, String?>(PendingInviteCode.new);

/// Phones: listens for `cove://join#<token>` (and the https form once the web
/// origin is set). app_links sends the link Cove was started with first.
StreamSubscription<Uri> listenForInviteLinks(ProviderContainer container) =>
    AppLinks().uriLinkStream.listen((uri) {
      final token = InviteLink.tokenFrom(uri);
      if (token != null) {
        container.read(pendingInviteTokenProvider.notifier).set(token);
      }
      final code = InviteQr.codeFrom(uri);
      if (code != null) {
        container.read(pendingInviteCodeProvider.notifier).set(code);
      }
    }, onError: (Object _) {});

/// The web build, read once at start before the router touches the address:
/// is this the `/join#<token>` landing page, or (V3.21j) `/join#c=<code>`
/// from the QR? Exactly one of [token] and [code] is set.
class WebInviteLaunch {
  final String? token;
  final String? code;
  const WebInviteLaunch({this.token, this.code});

  static WebInviteLaunch? _captured;
  static WebInviteLaunch? get current => _captured;

  static void capture(Uri launch) {
    final segments = launch.pathSegments;
    if (segments.isEmpty || segments.first != InviteLink.path) return;
    final code = InviteQr.codeFrom(launch);
    if (code != null) {
      _captured = WebInviteLaunch(code: code);
      return;
    }
    final token = launch.fragment.trim();
    if (!InviteLink.tokenShape.hasMatch(token)) return;
    _captured = WebInviteLaunch(token: token);
  }
}
