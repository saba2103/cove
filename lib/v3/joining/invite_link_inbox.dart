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

/// Phones: listens for `cove://join#<token>` (and the https form once the web
/// origin is set). app_links sends the link Cove was started with first.
StreamSubscription<Uri> listenForInviteLinks(ProviderContainer container) =>
    AppLinks().uriLinkStream.listen((uri) {
      final token = InviteLink.tokenFrom(uri);
      if (token != null) {
        container.read(pendingInviteTokenProvider.notifier).set(token);
      }
    }, onError: (Object _) {});

/// The web build, read once at start before the router touches the address:
/// is this the `/join#<token>` landing page?
class WebInviteLaunch {
  final String token;
  const WebInviteLaunch(this.token);

  static WebInviteLaunch? _captured;
  static WebInviteLaunch? get current => _captured;

  static void capture(Uri launch) {
    final segments = launch.pathSegments;
    if (segments.isEmpty || segments.first != InviteLink.path) return;
    final token = launch.fragment.trim();
    if (!InviteLink.tokenShape.hasMatch(token)) return;
    _captured = WebInviteLaunch(token);
  }
}
