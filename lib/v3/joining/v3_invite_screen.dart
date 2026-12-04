import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../features/home/home_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../sync/key_management/pairing_payload.dart';
import '../../sync/key_management/pairing_relay.dart';
import '../../sync/key_management/pairing_crypto.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'join_problem.dart';
import 'v3_join_layout.dart';
import 'v3_joined_screen.dart';

/// Invite Ancy (486:35379), on the inviter's phone. The pairing behaviour is
/// v2's `PairingQrView`, unchanged: the QR carries the home key straight to
/// the other camera; the 6-digit code (valid 10 minutes) needs the two words
/// checked here before the key is sealed to the joiner. On "Let them in",
/// "Ancy is in" (486:35512) follows.
///
/// The frame shows a link (`cove.app/join/8K2Q`, "Share the link", "Copy
/// link", "The link works for 7 days, and only once."). Cove has no join
/// link; the code stands in the link's place with the v2 words. Flagged.
class V3InviteScreen extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_invite_screen');
  static const ValueKey<String> qrKey = ValueKey<String>('v3_invite_qr');
  static const ValueKey<String> codeKey = ValueKey<String>('v3_invite_code');
  static const ValueKey<String> copyKey = ValueKey<String>('v3_invite_copy');
  static const ValueKey<String> doneKey = ValueKey<String>('v3_invite_done');
  static const ValueKey<String> retryKey = ValueKey<String>('v3_invite_retry');
  static const ValueKey<String> letInKey = ValueKey<String>('v3_invite_let_in');
  static const ValueKey<String> notThemKey = ValueKey<String>(
    'v3_invite_not_them',
  );
  static const ValueKey<String> wordsKey = ValueKey<String>('v3_invite_words');
  static const ValueKey<String> problemKey = ValueKey<String>(
    'v3_invite_problem',
  );

  final PairingPayload payload;

  /// Where "Done" goes (v2's `onDone`); defaults to back.
  final VoidCallback? onDone;

  /// "Open Money" on "Ancy is in".
  final VoidCallback? onOpenMoney;

  const V3InviteScreen({
    super.key,
    required this.payload,
    this.onDone,
    this.onOpenMoney,
  });

  static Future<void> push(
    BuildContext context, {
    required PairingPayload payload,
    VoidCallback? onDone,
    VoidCallback? onOpenMoney,
  }) => Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      builder: (_) => V3InviteScreen(
        payload: payload,
        onDone: onDone,
        onOpenMoney: onOpenMoney,
      ),
    ),
  );

  @override
  ConsumerState<V3InviteScreen> createState() => _V3InviteScreenState();
}

class _V3InviteScreenState extends ConsumerState<V3InviteScreen> {
  String? _code;
  bool _loading = true;
  bool _copied = false;
  bool _deciding = false;
  PairingRequestRecord? _request;
  Uint8List? _shownKey;
  String? _status;
  StreamSubscription<List<PairingRequestRecord>>? _sub;
  Timer? _copiedTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCode());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadCode() async {
    setState(() => _loading = true);
    try {
      final c = ref.read(homeControllerProvider);
      final cached = c.cachedPairingCodeFor(widget.payload.homeId);
      final code = (cached != null && cached.isNotEmpty)
          ? cached
          : await c.createPairingCode(homeId: widget.payload.homeId);
      if (!mounted) return;
      setState(() {
        _code = code;
        _loading = false;
      });
      _listen(code);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _listen(String code) {
    _sub?.cancel();
    _sub = ref
        .read(homeControllerProvider)
        .watchPendingRequestsForCode(code)
        .listen((pending) {
          if (!mounted) return;
          setState(() {
            final next = pending.isNotEmpty ? pending.first : null;
            if (next == null) {
              _request = null;
              _shownKey = null;
            } else if (_request == null || _request!.id != next.id) {
              _request = next;
              // Pin the key at the moment the two words show (v2).
              _shownKey = Uint8List.fromList(next.joinerPublicKeyBytes);
              _status = null;
            } else {
              _request = next;
            }
          });
        }, onError: (_) {});
  }

  Future<void> _approve(PairingRequestRecord r, Uint8List key) async {
    if (_deciding) return;
    setState(() => _deciding = true);
    try {
      await ref
          .read(homeControllerProvider)
          .approvePairingRequest(
            request: r,
            shownPublicKey: key,
            payloadOverride: widget.payload,
          );
      if (!mounted) return;
      setState(() {
        _deciding = false;
        _request = null;
        _shownKey = null;
      });
      await Navigator.of(context).pushReplacement<void, void>(
        CupertinoPageRoute<void>(
          builder: (_) => V3JoinedScreen(
            name: r.joinerName,
            onOpenMoney: widget.onOpenMoney,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceAll('Bad state: ', '').trim();
      setState(() {
        _deciding = false;
        _request = null;
        _shownKey = null;
        _status = msg.isNotEmpty
            ? msg
            : 'This request changed. Ask them to try again.';
      });
    }
  }

  Future<void> _decline(PairingRequestRecord r) async {
    if (_deciding) return;
    setState(() => _deciding = true);
    try {
      await ref.read(homeControllerProvider).declinePairingRequest(r.id);
      if (mounted) {
        setState(() {
          _deciding = false;
          _request = null;
          _shownKey = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _deciding = false);
    }
  }

  void _copy() {
    final code = _code;
    if (code == null) return;
    Clipboard.setData(ClipboardData(text: code));
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _done() =>
      (widget.onDone ?? () => Navigator.of(context).maybePop())();

  String? get _partnerName {
    final n = ref.watch(partnerProfileProvider).displayName.trim();
    return n.isNotEmpty && n != 'Partner' ? n : null;
  }

  @override
  Widget build(BuildContext context) {
    final request = _request;
    final key = _shownKey;
    return KeyedSubtree(
      key: V3InviteScreen.pageKey,
      child: request != null && key != null
          ? _approval(context, request, key)
          : _invite(context),
    );
  }

  Widget _invite(BuildContext context) {
    final name = _partnerName;
    final code = _code;
    final failed = !_loading && code == null;
    return V3JoinLayout(
      onBack: () => Navigator.of(context).maybePop(),
      // The frame uses the old name for home; the word is "Home" (decision 8).
      eyebrow: 'Home',
      title: name == null ? 'Bring your partner in' : 'Bring $name in',
      // The frame's line speaks of a link; these are the v2 words for what
      // Cove does (a QR or a 6-digit code).
      line: name == null
          ? 'Have your partner scan the QR code or enter the 6-digit pairing code on their device.'
          : 'Have $name scan the QR code or enter the 6-digit pairing code on their device.',
      body: V3WidgetCard(
        variant: V3CardVariant.paper,
        padding: const EdgeInsets.all(V3Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: 'QR code to join',
              image: true,
              child: QrImageView(
                key: V3InviteScreen.qrKey,
                data: widget.payload.toQrString(),
                version: QrVersions.auto,
                size: V3Size.illustrationLarge,
                padding: EdgeInsets.zero,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: V3Colors.ink,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: V3Colors.ink,
                ),
              ),
            ),
            const SizedBox(height: V3Space.md),
            if (_loading)
              const SizedBox(
                height: V3Size.fabIcon,
                width: V3Size.fabIcon,
                child: CircularProgressIndicator(
                  strokeWidth: V3Size.hairline * 2,
                  color: V3Colors.ink,
                ),
              )
            else if (code != null) ...[
              Text(
                '${code.substring(0, 3)} ${code.substring(3)}',
                key: V3InviteScreen.codeKey,
                semanticsLabel: code.split('').join(' '),
                style: V3Text.monoCard.copyWith(color: V3Colors.ink),
              ),
              const SizedBox(height: V3Space.xs),
              V3InlineMonoText(
                text: 'Valid for 10 minutes',
                textAlign: TextAlign.center,
                proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.monoSmall.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
            ] else
              // NO-FRAME: the code could not be made (no connection).
              V3JoinProblemLine(kJoinNoConnection, key: V3InviteScreen.problemKey),
          ],
        ),
      ),
      actions: failed
          ? V3JoinButtons(
              // NO-FRAME: try again after no connection.
              primary: V3Button.primary(
                key: V3InviteScreen.retryKey,
                label: 'Try again',
                onPressed: () => unawaited(_loadCode()),
              ),
              secondary: V3Button.secondary(
                key: V3InviteScreen.doneKey,
                label: 'Done',
                onPressed: _done,
              ),
            )
          : V3JoinButtons(
              // "Copy 6-digit code" wraps at half width.
              stacked: true,
              primary: V3Button.primary(
                key: V3InviteScreen.copyKey,
                label: _copied ? 'Copied to clipboard' : 'Copy 6-digit code',
                monoFigures: true,
                onPressed: code == null ? null : _copy,
              ),
              secondary: V3Button.secondary(
                key: V3InviteScreen.doneKey,
                label: 'Done',
                onPressed: _done,
              ),
            ),
      footer: [
        if (_status != null) ...[
          const SizedBox(height: V3Space.md),
          V3JoinProblemLine(_status!, key: V3InviteScreen.problemKey),
        ],
      ],
    );
  }

  // NO-FRAME: checking the two words before letting the joiner in (v2's
  // PairingApprovalSheet words, in the Joining layout).
  Widget _approval(
    BuildContext context,
    PairingRequestRecord request,
    Uint8List shownKey,
  ) {
    final joiner = request.joinerName.trim().isNotEmpty
        ? request.joinerName.trim()
        : 'Someone';
    final words = PairingCrypto.deriveVerificationWords(
      joinerPublicKey: shownKey,
      code: request.code,
    );
    return V3JoinLayout(
      onBack: () => Navigator.of(context).maybePop(),
      eyebrow: 'Home',
      title: '$joiner wants to join ${widget.payload.homeName}.',
      line: 'Do these words match on their phone?',
      body: V3WidgetCard(
        variant: V3CardVariant.paper,
        padding: const EdgeInsets.all(V3Space.lg),
        child: Text(
          words.formatted,
          key: V3InviteScreen.wordsKey,
          textAlign: TextAlign.center,
          style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
        ),
      ),
      actions: V3JoinButtons(
        primary: V3Button.primary(
          key: V3InviteScreen.letInKey,
          label: 'Let them in',
          onPressed: _deciding
              ? null
              : () => unawaited(_approve(request, shownKey)),
        ),
        secondary: V3Button.secondary(
          key: V3InviteScreen.notThemKey,
          label: 'Not them',
          onPressed: _deciding ? null : () => unawaited(_decline(request)),
        ),
      ),
    );
  }
}
