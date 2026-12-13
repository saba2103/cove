import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/auth/sign_in_screen.dart';
import '../../sync/key_management/invite_link.dart';
import '../widgets/v3_widgets.dart';
import 'invite_link_inbox.dart';
import 'join_problem.dart';
import 'v3_join_layout.dart';

/// "Share the link": the system share sheet with the link text only (a small
/// channel in MainActivity). False where there is no share sheet (web,
/// desktop, tests); the caller copies instead.
abstract final class CoveShare {
  static const MethodChannel _channel = MethodChannel('cove/share');

  static Future<bool> text(String text) async {
    try {
      await _channel.invokeMethod<bool>('text', text);
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

/// Words for a link that cannot be used (V3.10h). NO-FRAME: built in the
/// Joining pattern; Ancy confirms wording.
class InviteLinkWords {
  final String title;
  final String line;
  const InviteLinkWords(this.title, this.line);

  static InviteLinkWords of(InviteLinkState state) => switch (state) {
    InviteLinkState.used => const InviteLinkWords(
      'This link was already used',
      'A link works once. Ask for a new link, or type the 6-digit code instead.',
    ),
    InviteLinkState.expired => const InviteLinkWords(
      'This link has expired',
      'A link works for 7 days. Ask for a new link, or type the 6-digit code instead.',
    ),
    InviteLinkState.cancelled => const InviteLinkWords(
      'This link was cancelled',
      'Ask for a new link, or type the 6-digit code instead.',
    ),
    InviteLinkState.unknown => const InviteLinkWords(
      'This link does not work',
      'Check you have the whole link. Or ask for a new link, or type the 6-digit code instead.',
    ),
    InviteLinkState.open => const InviteLinkWords('Join Home', ''),
  };

  /// No connection while opening a link (the Joining line, V3.8k).
  static const InviteLinkWords noConnection = InviteLinkWords(
    'Join Home',
    kJoinNoConnection,
  );
}

/// NO-FRAME: the link opened on a phone that already belongs to a home. The
/// link is not looked up or spent, and the home is not touched.
/// Ancy confirms wording.
class V3InviteAlreadyHomeScreen extends StatelessWidget {
  static const ValueKey<String> pageKey = ValueKey<String>(
    'v3_invite_already_home',
  );
  static const ValueKey<String> doneKey = ValueKey<String>(
    'v3_invite_already_home_done',
  );

  const V3InviteAlreadyHomeScreen({super.key});

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: pageKey,
    child: V3JoinLayout(
      picture: V3Art.joined,
      title: 'This phone is already in a home',
      line:
          'Cove did not use the link, and nothing in your home changed. To join a different home, leave this one first.',
      actions: V3Button.primary(
        key: doneKey,
        label: 'Done',
        expand: true,
        onPressed: () => Navigator.of(context).maybePop(),
      ),
    ),
  );
}

/// NO-FRAME: the link opened while signed out. The token waits in memory;
/// after signing in, the invite opens. Ancy confirms wording.
class V3InviteSignedOutScreen extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>(
    'v3_invite_signed_out',
  );
  static const ValueKey<String> signInKey = ValueKey<String>(
    'v3_invite_signed_out_sign_in',
  );
  static const ValueKey<String> notNowKey = ValueKey<String>(
    'v3_invite_signed_out_not_now',
  );

  const V3InviteSignedOutScreen({super.key});

  @override
  ConsumerState<V3InviteSignedOutScreen> createState() =>
      _V3InviteSignedOutScreenState();
}

class _V3InviteSignedOutScreenState
    extends ConsumerState<V3InviteSignedOutScreen> {
  bool _signIn = false;

  @override
  Widget build(BuildContext context) {
    if (_signIn) return const SignInScreen();
    return KeyedSubtree(
      key: V3InviteSignedOutScreen.pageKey,
      child: V3JoinLayout(
        picture: V3Art.join,
        title: 'Sign in to join',
        line: 'You have an invite. Sign in first, and it opens next.',
        actions: V3JoinButtons(
          primary: V3Button.primary(
            key: V3InviteSignedOutScreen.signInKey,
            label: 'Sign in',
            onPressed: () => setState(() => _signIn = true),
          ),
          secondary: V3Button.secondary(
            key: V3InviteSignedOutScreen.notNowKey,
            label: 'Not now',
            onPressed: () {
              ref.read(pendingInviteTokenProvider.notifier).clear();
              ref.read(pendingInviteCodeProvider.notifier).clear();
            },
          ),
        ),
      ),
    );
  }
}

/// NO-FRAME: the web build at `/join#<token>`, for a phone without Cove or a
/// laptop. It never looks the link up or spends it. Ancy confirms wording.
/// V3.21j: also `/join#c=<code>` from the QR, where Open in Cove opens
/// `cove://join#c=<code>`. The code is never sent or logged by the page.
class V3InviteLandingPage extends StatelessWidget {
  static const ValueKey<String> pageKey = ValueKey<String>(
    'v3_invite_landing',
  );
  static const ValueKey<String> openKey = ValueKey<String>(
    'v3_invite_landing_open',
  );
  static const ValueKey<String> webKey = ValueKey<String>(
    'v3_invite_landing_web',
  );

  /// The 7-day link's token, or null for the QR's code.
  final String? token;

  /// V3.21j: the 6-digit code from the QR's link form.
  final String? code;

  /// "Use Cove here": the web sign-in, where the 6-digit code is typed.
  final VoidCallback onUseHere;

  const V3InviteLandingPage({
    super.key,
    this.token,
    this.code,
    required this.onUseHere,
  }) : assert(token != null || code != null);

  /// What Open in Cove opens: the `cove://` form, never the web.
  String get appLink => code != null
      ? InviteQr.appLinkFor(code!)
      : InviteLink.urlFor(token!, origin: '');

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: pageKey,
    child: V3JoinLayout(
      picture: V3Art.join,
      title: 'You have an invite',
      line: 'Open this link on your phone, in Cove.',
      actions: V3JoinButtons(
        stacked: true,
        primary: V3Button.primary(
          key: openKey,
          label: 'Open in Cove',
          onPressed: () => unawaited(
            launchUrl(Uri.parse(appLink)),
          ),
        ),
        secondary: V3Button.secondary(
          key: webKey,
          label: 'Use Cove here',
          onPressed: onUseHere,
        ),
      ),
      note:
          'No Cove on this phone? Get Cove, then open this link again. '
          'On a computer, choose Use Cove here, sign in, and type the 6-digit code instead.',
    ),
  );
}

/// The web build opened at `/join#<token>`: the landing page first; "Use
/// Cove here" goes on to the web sign-in (where the code is typed).
class V3WebInviteGate extends StatefulWidget {
  final String? token;
  final String? code;
  final Widget child;
  const V3WebInviteGate({
    super.key,
    this.token,
    this.code,
    required this.child,
  });

  @override
  State<V3WebInviteGate> createState() => _V3WebInviteGateState();
}

class _V3WebInviteGateState extends State<V3WebInviteGate> {
  bool _here = false;

  @override
  Widget build(BuildContext context) => _here
      ? widget.child
      : V3InviteLandingPage(
          token: widget.token,
          code: widget.code,
          onUseHere: () => setState(() => _here = true),
        );
}
