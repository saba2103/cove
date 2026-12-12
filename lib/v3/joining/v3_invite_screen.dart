import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../features/home/home_controller.dart';
import '../../sync/key_management/invite_link.dart';
import '../../sync/key_management/pairing_payload.dart';
import '../../sync/key_management/pairing_relay.dart';
import '../../sync/key_management/pairing_crypto.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/v3_home_actions.dart' show showV3OrLegacyUndoToast;
import '../savings/v3_saving_detail_widgets.dart' show V3SavingBackButton;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'join_problem.dart';
import 'v3_invite_link_screens.dart';
import 'v3_join_layout.dart';
import 'v3_joined_screen.dart';

/// Invite your partner (692:47890; V3.20b), on the inviter's phone. The one
/// page every way in opens: sign-up after About you, Home's day one,
/// Profile's invite row and Pair a new phone (later More settings › Pair a
/// device). It never names the partner (change 13).
///
/// Before V3.20b: Invite Ancy (486:35379). The pairing behaviour is
/// v2's `PairingQrView`, unchanged: the QR carries the home key straight to
/// the other camera; the 6-digit code (valid 10 minutes) needs the two words
/// checked here before the key is sealed to the joiner. On "Let them in",
/// "Ancy is in" (486:35512) follows.
///
/// V3.10h (d27): the frame's link is built. "Share the link" and "Copy link"
/// make a one-time link (7 days, once; a new link ends the old one). A
/// request that comes through the link shows the same two words here as a
/// code request. The QR and the 6-digit code (10 minutes) are unchanged.
class V3InviteScreen extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_invite_screen');
  static const ValueKey<String> qrKey = ValueKey<String>('v3_invite_qr');
  static const ValueKey<String> codeKey = ValueKey<String>('v3_invite_code');
  static const ValueKey<String> labelKey = ValueKey<String>('v3_invite_label');
  static const ValueKey<String> titleKey = ValueKey<String>('v3_invite_title');
  static const ValueKey<String> lineKey = ValueKey<String>('v3_invite_line');
  static const ValueKey<String> wayTogetherKey = ValueKey<String>(
    'v3_invite_way_together',
  );
  static const ValueKey<String> wayApartKey = ValueKey<String>(
    'v3_invite_way_apart',
  );
  static const ValueKey<String> linkRowKey = ValueKey<String>(
    'v3_invite_link_row',
  );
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
  static const ValueKey<String> shareLinkKey = ValueKey<String>(
    'v3_invite_share_link',
  );
  static const ValueKey<String> copyLinkKey = ValueKey<String>(
    'v3_invite_copy_link',
  );
  static const ValueKey<String> cancelLinkKey = ValueKey<String>(
    'v3_invite_cancel_link',
  );
  static const ValueKey<String> linkTextKey = ValueKey<String>(
    'v3_invite_link_text',
  );
  static const ValueKey<String> linkStatusKey = ValueKey<String>(
    'v3_invite_link_status',
  );

  final PairingPayload payload;

  /// Where "Later" goes: Home's day one from sign-up; defaults to back.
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
  bool _deciding = false;
  PairingRequestRecord? _request;
  Uint8List? _shownKey;
  String? _status;
  StreamSubscription<List<PairingRequestRecord>>? _sub;

  // V3.10h: the link.
  CoveInviteLink? _link;
  InviteLinkRecord? _linkRow;
  bool _linkBusy = false;
  bool _linkCancelled = false;
  String? _linkProblem;
  String? _linkCode;
  List<PairingRequestRecord> _codePending = const [];
  List<PairingRequestRecord> _linkPending = const [];
  StreamSubscription<InviteLinkRecord?>? _linkRowSub;
  StreamSubscription<List<PairingRequestRecord>>? _linkReqSub;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCode());
    final c = ref.read(homeControllerProvider);
    _link = c.sessionInviteLinkFor(widget.payload.homeId);
    _linkRowSub = c
        .watchOwnInviteLink(widget.payload.homeId)
        .listen(_onLinkRow, onError: (_) {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    _linkRowSub?.cancel();
    _linkReqSub?.cancel();
    super.dispose();
  }

  void _onLinkRow(InviteLinkRecord? row) {
    if (!mounted) return;
    setState(() => _linkRow = row);
    // Once the link is redeemed, a request comes on the code it made.
    final code = row?.redeemedCode;
    if (code != null && code != _linkCode) {
      _linkCode = code;
      _linkReqSub?.cancel();
      _linkReqSub = ref
          .read(homeControllerProvider)
          .watchPendingRequestsForCode(code)
          .listen((pending) {
            if (!mounted) return;
            _linkPending = pending;
            _showPending();
          }, onError: (_) {});
    }
  }

  /// The first pending request from the code or the link, with its words.
  void _showPending() {
    setState(() {
      final all = [..._codePending, ..._linkPending];
      final next = all.isNotEmpty ? all.first : null;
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
  }

  InviteLinkState? get _linkState => _linkRow?.stateAt(clock.now().toUtc());

  /// The session link if it still works; otherwise a new one (which ends any
  /// older open link for this home).
  Future<CoveInviteLink?> _ensureLink() async {
    final current = _link;
    final rowState = _linkState;
    if (current != null &&
        (rowState == null || rowState == InviteLinkState.open)) {
      return current;
    }
    setState(() {
      _linkBusy = true;
      _linkProblem = null;
    });
    try {
      final made = await ref
          .read(homeControllerProvider)
          .createInviteLink(homeId: widget.payload.homeId);
      if (!mounted) return null;
      setState(() {
        _link = made;
        _linkBusy = false;
        _linkCancelled = false;
      });
      return made;
    } catch (_) {
      if (mounted) {
        setState(() {
          _linkBusy = false;
          _linkProblem = kJoinNoConnection;
        });
      }
      return null;
    }
  }

  Future<void> _shareLink() async {
    final link = await _ensureLink();
    if (link == null || !mounted) return;
    final shared = await CoveShare.text(link.url);
    if (!shared) await _copyLink(link);
  }

  Future<void> _copyLink([CoveInviteLink? made]) async {
    final link = made ?? await _ensureLink();
    if (link == null || !mounted) return;
    await Clipboard.setData(ClipboardData(text: link.url));
    if (!mounted) return;
    showV3OrLegacyUndoToast(context, message: 'Link copied');
  }

  Future<void> _cancelLink() async {
    setState(() {
      _linkBusy = true;
      _linkProblem = null;
    });
    try {
      await ref
          .read(homeControllerProvider)
          .cancelInviteLink(homeId: widget.payload.homeId);
      if (!mounted) return;
      setState(() {
        _link = null;
        _linkBusy = false;
        _linkCancelled = true;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _linkBusy = false;
          _linkProblem = kJoinNoConnection;
        });
      }
    }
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
          _codePending = pending;
          _showPending();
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

  void _later() => (widget.onDone ?? () => Navigator.of(context).maybePop())();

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

  /// Invite your partner (692:47890, changes 11, 13, 50, 60): the 4-column
  /// grid, two ways in, one action. Never names the partner (13), so the
  /// same page pairs another of your own phones (60).
  Widget _invite(BuildContext context) {
    final code = _code;
    final link = _link;
    final linkState = _linkState;
    final linkLive =
        link != null &&
        (linkState == null || linkState == InviteLinkState.open);
    final pad = MediaQuery.paddingOf(context);
    final hMargin = V3Scaffold.horizontalMarginFor(context);
    final graphiteLine = V3Text.inviteWayLine.copyWith(
      color: V3Colors.graphite,
    );
    final graphiteMono = V3Text.inviteWayLineMono.copyWith(
      color: V3Colors.graphite,
    );

    final together = _Way(
      key: V3InviteScreen.wayTogetherKey,
      number: '01',
      title: 'Together? Scan the QR or type the code',
      line: 'Your partner scans the QR, or types the 6 digits on their phone.',
      children: [
        const SizedBox(height: V3Space.inviteQrTop),
        // A fixed box: the page asks for its height, and QrImageView's
        // LayoutBuilder cannot answer.
        Semantics(
          label: 'QR code to join',
          image: true,
          child: SizedBox.square(
            dimension: V3Size.inviteQr,
            child: QrImageView(
              key: V3InviteScreen.qrKey,
              data: widget.payload.toQrString(),
              version: QrVersions.auto,
              size: V3Size.inviteQr,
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
        ),
        const SizedBox(height: V3Space.lg),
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
          // V3.20c makes it change every 10 seconds; here it sits in place.
          Text(
            '${code.substring(0, 3)} ${code.substring(3)}',
            key: V3InviteScreen.codeKey,
            semanticsLabel: code.split('').join(' '),
            style: V3Text.inviteCode.copyWith(color: V3Colors.ink),
          ),
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            text: 'A new code every 10 seconds.',
            proseStyle: graphiteLine,
            monoStyle: graphiteMono,
          ),
        ] else ...[
          // NO-FRAME: the code could not be made (no connection).
          V3JoinProblemLine(kJoinNoConnection, key: V3InviteScreen.problemKey),
          const SizedBox(height: V3Space.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: V3Button.quiet(
              key: V3InviteScreen.retryKey,
              label: 'Try again',
              onPressed: () => unawaited(_loadCode()),
            ),
          ),
        ],
      ],
    );

    final apart = _Way(
      key: V3InviteScreen.wayApartKey,
      number: '02',
      title: 'Apart? Send the link',
      line:
          'Your partner taps it and joins from anywhere. Works once, for 7 days.',
      children: [
        const SizedBox(height: V3Space.xs),
        DecoratedBox(
          key: V3InviteScreen.linkRowKey,
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: V3Colors.mid,
                width: V3Size.inviteLinkRule,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.only(
              top: V3Space.inviteSmallGap,
              bottom: V3Space.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    // NO-FRAME: before a link is made, the address with
                    // no token, in mid.
                    linkLive ? link.shortText : InviteLink.shortHead(),
                    key: V3InviteScreen.linkTextKey,
                    semanticsLabel: linkLive ? 'Invite link ready' : null,
                    style: V3Text.inviteLink.copyWith(
                      color: linkLive ? V3Colors.ink : V3Colors.graphite,
                    ),
                  ),
                ),
                const SizedBox(width: V3Space.sm),
                // The icon alone at 18; the tap area grows to 44 without
                // moving the row (6 above, 8 below).
                V3MinTapArea(
                  child: Semantics(
                    button: true,
                    label: 'Copy the link',
                    excludeSemantics: true,
                    onTap: _linkBusy ? null : () => unawaited(_copyLink()),
                    child: GestureDetector(
                      key: V3InviteScreen.copyLinkKey,
                      behavior: HitTestBehavior.opaque,
                      onTap: _linkBusy ? null : () => unawaited(_copyLink()),
                      child: const V3Icon(
                        icon: V3IconKey.copy,
                        size: V3Size.inviteCopyIcon,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ..._linkFooter(linkLive, linkState),
        if (_status != null) ...[
          const SizedBox(height: V3Space.sm),
          V3JoinProblemLine(_status!, key: V3InviteScreen.problemKey),
        ],
      ],
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: V3SavingBackButton(
            key: V3JoinLayout.backKey,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        const SizedBox(height: V3Space.md),
        Text(
          'YOUR PARTNER',
          key: V3InviteScreen.labelKey,
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.inviteSmallGap),
        Semantics(
          header: true,
          child: Text(
            'Invite your partner',
            key: V3InviteScreen.titleKey,
            style: V3Text.inviteTitle.copyWith(color: V3Colors.ink),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        Text(
          'Cove works best with both of you. Two ways in.',
          key: V3InviteScreen.lineKey,
          style: V3Text.inviteLine.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.inviteWays),
        together,
        const SizedBox(height: V3Space.xl),
        apart,
        const Spacer(),
        const SizedBox(height: V3Space.xl),
        V3Button.primary(
          key: V3InviteScreen.shareLinkKey,
          label: 'Share the link',
          expand: true,
          onPressed: _linkBusy ? null : () => unawaited(_shareLink()),
        ),
        const SizedBox(height: V3Space.md),
        Center(
          child: V3Button.quiet(
            key: V3InviteScreen.doneKey,
            label: 'Later',
            onPressed: _later,
          ),
        ),
      ],
    );

    // A Scaffold so "Link copied" shows even outside the v3 shell's toasts.
    return Scaffold(
      backgroundColor: V3Colors.bg,
      body: V3StatusBarBackdrop(
        color: V3Colors.bg,
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  hMargin,
                  V3Scaffold.backHeaderTopPaddingFor(context),
                  hMargin,
                  pad.bottom + V3Space.md,
                ),
                child: content,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // NO-FRAME: what the link is doing now, and Cancel the link.
  // Ancy confirms wording.
  List<Widget> _linkFooter(bool linkLive, InviteLinkState? state) {
    String? status;
    var canCancel = false;
    if (_linkProblem != null) {
      // Shown below as a problem line.
    } else if (_linkCancelled) {
      status = 'Link cancelled. It no longer works.';
    } else if (state == InviteLinkState.used) {
      status =
          'The link was opened. When your partner asks to join, the two words show here.';
    } else if (state == InviteLinkState.open) {
      canCancel = true;
      if (!linkLive) {
        status = 'A link you made earlier still works. A new link ends it.';
      }
    }
    return [
      if (status != null) ...[
        const SizedBox(height: V3Space.sm),
        Text(
          status,
          key: V3InviteScreen.linkStatusKey,
          style: V3Text.inviteWayLine.copyWith(color: V3Colors.graphite),
        ),
      ],
      if (_linkProblem != null) ...[
        const SizedBox(height: V3Space.sm),
        V3JoinProblemLine(_linkProblem!, key: V3InviteScreen.problemKey),
      ],
      if (canCancel)
        Align(
          alignment: Alignment.centerLeft,
          child: V3Button.quiet(
            key: V3InviteScreen.cancelLinkKey,
            label: 'Cancel the link',
            onPressed: _linkBusy ? null : () => unawaited(_cancelLink()),
          ),
        ),
    ];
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

/// One way in (692:47890): a 1dp ink rule 14 above its content, the number
/// hanging in column 1 (79 wide) and everything else from column 2.
class _Way extends StatelessWidget {
  final String number;
  final String title;
  final String line;
  final List<Widget> children;

  const _Way({
    super.key,
    required this.number,
    required this.title,
    required this.line,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: V3Colors.ink, width: V3Size.hairline),
        ),
      ),
      child: Padding(
        // The rule takes its 1, then 14 to the content (CSS border + padding).
        padding: const EdgeInsets.only(
          top: V3Size.hairline + V3Space.inviteRule,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: V3Size.inviteNumberColumn,
              child: Padding(
                padding: const EdgeInsets.only(top: V3Space.xxs),
                child: Text(
                  number,
                  style: V3Text.inviteWayNumber.copyWith(color: V3Colors.ink),
                ),
              ),
            ),
            const SizedBox(width: V3Space.gridGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: V3Text.inviteWayTitle.copyWith(
                        color: V3Colors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: V3Space.xs),
                  V3InlineMonoText(
                    text: line,
                    proseStyle: V3Text.inviteWayLine.copyWith(
                      color: V3Colors.graphite,
                    ),
                    monoStyle: V3Text.inviteWayLineMono.copyWith(
                      color: V3Colors.graphite,
                    ),
                  ),
                  ...children,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
