import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/home/home_controller.dart';
import '../../sync/key_management/invite_link.dart';
import '../../sync/key_management/pairing_payload.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../add/v3_inline_mono_text.dart';
import '../more/mood/mood_data.dart' show MoodJustMeCopy;
import '../savings/v3_saving_detail_widgets.dart' show V3SavingBackButton;
import '../widgets/v3_widgets.dart';
import 'invite_link_inbox.dart';
import 'join_problem.dart';
import 'v3_about_you_screen.dart';
import 'v3_code_widgets.dart';
import 'v3_invite_link_screens.dart';
import 'v3_join_layout.dart';

/// Where the joiner is in the flow.
enum V3JoinPhase { enter, accept, waiting, link }

/// Joining on Ancy's phone (V3.8k). The joiner scans the QR or types the
/// 6-digit code (the v2 behaviour, unchanged), then sees who invited them
/// (486:35448) and says yes or not now. With a code, "Join" sends the join
/// request and waits for the inviter to check the two words; with a QR, it
/// joins at once. When the home opens, the flow returns to the first route
/// as before.
class V3JoinScreen extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_join_screen');
  static const ValueKey<String> codeFieldKey = ValueKey<String>(
    'v3_join_code_field',
  );
  static const ValueKey<String> continueKey = ValueKey<String>(
    'v3_join_continue',
  );
  static const ValueKey<String> toggleKey = ValueKey<String>('v3_join_toggle');
  static const ValueKey<String> joinKey = ValueKey<String>('v3_join_yes');
  static const ValueKey<String> notNowKey = ValueKey<String>('v3_join_not_now');
  static const ValueKey<String> wordsKey = ValueKey<String>('v3_join_words');
  static const ValueKey<String> problemKey = ValueKey<String>(
    'v3_join_problem',
  );
  static const ValueKey<String> linkStateKey = ValueKey<String>(
    'v3_join_link_state',
  );
  static const ValueKey<String> linkRetryKey = ValueKey<String>(
    'v3_join_link_retry',
  );
  static const ValueKey<String> linkCodeKey = ValueKey<String>(
    'v3_join_link_code',
  );
  static const ValueKey<String> typeCodePageKey = ValueKey<String>(
    'v3_join_type_code',
  );
  static const ValueKey<String> ranOutKey = ValueKey<String>('v3_join_ran_out');
  static const ValueKey<String> troubleKey = ValueKey<String>(
    'v3_join_trouble',
  );
  static const ValueKey<String> noConnectionKey = ValueKey<String>(
    'v3_join_no_connection',
  );
  static const ValueKey<String> cameraKey = ValueKey<String>(
    'v3_join_camera_unavailable',
  );
  static const ValueKey<String> typeTheCodeKey = ValueKey<String>(
    'v3_join_type_the_code',
  );

  final bool initialShowManualInput;

  /// V3.10h: opened from an invite link. The link is looked up (not spent)
  /// first; "Join" spends it, and the join goes on as with a typed code.
  final String? inviteToken;

  /// V3.21j: opened from `cove://join#c=<code>` or the https form. Read as
  /// a scan of the QR.
  final String? inviteCode;

  /// What the camera read, for tests: read as a scan, with no camera.
  @visibleForTesting
  final String? debugScanned;

  const V3JoinScreen({
    super.key,
    this.initialShowManualInput = false,
    this.inviteToken,
    this.inviteCode,
    this.debugScanned,
  });

  @override
  ConsumerState<V3JoinScreen> createState() => _V3JoinScreenState();
}

class _V3JoinScreenState extends ConsumerState<V3JoinScreen> {
  /// The digits typed on Type the code (692:47939).
  String _digits = '';
  final FocusNode _keys = FocusNode(debugLabel: 'type the code');
  Timer? _waitTimer;

  // 692:47462: what stops the scan.
  bool _cameraFailed = false;
  bool _offline = false;
  MobileScannerController? _scanner;
  late bool _manual;

  V3JoinPhase _phase = V3JoinPhase.enter;
  bool _busy = false;
  JoinProblemInfo? _problem;

  // What the joiner is saying yes to.
  String? _pendingCode;
  PairingPayload? _pendingQr;
  String _inviterName = '';
  String? _inviterAvatar;
  PendingPairingJoinSession? _session;

  // V3.10h: the invite link being joined, and why it cannot be (null while
  // it is being read; `open` means no connection).
  String? _pendingLink;
  InviteLinkState? _linkState;

  @override
  void initState() {
    super.initState();
    final token = widget.inviteToken;
    final scanned = widget.inviteCode ?? widget.debugScanned;
    _manual = widget.initialShowManualInput ||
        kIsWeb ||
        token != null ||
        scanned != null;
    if (!_manual) _scanner = MobileScannerController();
    if (scanned != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_read(scanned));
      });
    }
    if (token != null) {
      _phase = V3JoinPhase.link;
      unawaited(_openLink(token));
    }
  }

  /// Reads the link (who invited) without spending it.
  Future<void> _openLink(String token) async {
    setState(() {
      _busy = true;
      _linkState = null;
    });
    try {
      final lookup = await ref
          .read(homeControllerProvider)
          .previewInviteLink(token);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _pendingLink = token;
        _pendingCode = null;
        _pendingQr = null;
        _inviterName = lookup.inviterName ?? '';
        _inviterAvatar = null;
        _phase = V3JoinPhase.accept;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _linkState = _linkStateOf(e);
      });
    }
  }

  /// The link's state for a failure; `open` stands for no connection.
  InviteLinkState _linkStateOf(Object e) {
    if (e is InviteLinkException) return e.state;
    return joinProblemOf(e).kind == JoinProblem.badOrExpired
        ? InviteLinkState.unknown
        : InviteLinkState.open;
  }

  void _leaveLink() {
    ref.read(pendingInviteTokenProvider.notifier).clear();
  }

  @override
  void dispose() {
    _keys.dispose();
    _waitTimer?.cancel();
    _scanner?.dispose();
    super.dispose();
  }

  bool _named(String? n) {
    final t = n?.trim() ?? '';
    return t.isNotEmpty && t != 'Partner';
  }

  /// The inviter's name once the link, the QR or the code is read.
  String? get _inviter => _named(_inviterName) ? _inviterName.trim() : null;

  /// "Join Saba on Cove" (692:47511, change 13): the page title and the
  /// button. NO-FRAME: "your partner" while the inviter is unknown.
  String get _joinWho => 'Join ${_inviter ?? 'your partner'} on Cove';

  /// Reads the code or the QR and shows who invited (no request is sent).
  /// V3.21j: a QR is the link form (`<origin>/join#c=<code>`), the six
  /// digits, the 7-day link or the old v2 payload. The link form is read as
  /// its code, every step after it the same.
  Future<void> _read(String raw) async {
    final input = raw.trim();
    if (input.isEmpty || _busy || _phase != V3JoinPhase.enter) return;
    final uri = Uri.tryParse(input);
    final token = uri == null ? null : InviteLink.tokenFrom(uri);
    if (token != null) {
      setState(() => _phase = V3JoinPhase.link);
      return _openLink(token);
    }
    final linkCode = uri == null ? null : InviteQr.codeFrom(uri);
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final digits = linkCode ?? input.replaceAll(RegExp(r'\s+'), '');
      if (digits.length == 6 && int.tryParse(digits) != null) {
        final lookup = await ref
            .read(homeControllerProvider)
            .previewPairingCode(digits);
        _pendingCode = digits;
        _pendingQr = null;
        _inviterName = lookup.inviterName;
        _inviterAvatar = null;
      } else {
        final payload = PairingPayload.fromQrString(input);
        _pendingQr = payload;
        _pendingCode = null;
        _inviterName = payload.inviterName ?? '';
        _inviterAvatar = payload.inviterAvatar;
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _phase = V3JoinPhase.accept;
      });
    } catch (e) {
      if (!mounted) return;
      final problem = joinProblemOf(e);
      setState(() {
        _busy = false;
        _problem = problem;
        _offline = problem.kind == JoinProblem.noConnection;
      });
    }
  }

  /// Join on Type the code: reads the code and asks to join at once, so a
  /// code typed in its last seconds is claimed while it lives (its 30 s).
  /// A wrong or expired code shows the app's join-problem words and counts
  /// a wrong try (in memory only); five in a minute make the page wait.
  Future<void> _joinTyped() async {
    if (_busy || _digits.length != 6 || JoinTryLimit.instance.waiting) return;
    final code = _digits;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final lookup = await ref
          .read(homeControllerProvider)
          .previewPairingCode(code);
      if (!mounted) return;
      _pendingCode = code;
      _pendingQr = null;
      _inviterName = lookup.inviterName;
      _inviterAvatar = null;
      _busy = false;
      await _join();
    } catch (e) {
      if (!mounted) return;
      final problem = joinProblemOf(e);
      final limit = JoinTryLimit.instance;
      if (problem.kind == JoinProblem.badOrExpired) {
        limit.wrong();
      }
      setState(() {
        _busy = false;
        _digits = '';
        _offline = problem.kind == JoinProblem.noConnection;
        _problem = limit.waiting ? null : problem;
      });
      _armWait();
    }
  }

  /// Re-enables Join when the minute is up.
  void _armWait() {
    _waitTimer?.cancel();
    final until = JoinTryLimit.instance.waitUntil;
    if (until == null) return;
    _waitTimer = Timer(until.difference(clock.now()), () {
      if (mounted) setState(() {});
    });
  }

  void _key(String k) {
    if (_busy) return;
    setState(() {
      _problem = null;
      if (k == 'del') {
        if (_digits.isNotEmpty) {
          _digits = _digits.substring(0, _digits.length - 1);
        }
      } else if (_digits.length < 6) {
        _digits += k;
      }
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final ch = e.character;
    if (ch != null && RegExp(r'^[0-9]$').hasMatch(ch)) {
      _key(ch);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _key('del');
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter ||
        e.logicalKey == LogicalKeyboardKey.numpadEnter) {
      unawaited(_joinTyped());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// "Join Saba": the v2 join, unchanged.
  Future<void> _join() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final controller = ref.read(homeControllerProvider);
    try {
      final link = _pendingLink;
      if (link != null) {
        // The link is spent here and gives a 6-digit code; from here on the
        // join is the code join, every step the same.
        try {
          _pendingCode = await controller.redeemInviteLink(link);
          _pendingLink = null;
        } catch (e) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _phase = V3JoinPhase.link;
            _linkState = _linkStateOf(e);
          });
          return;
        }
      }
      if (_pendingQr != null) {
        await controller.joinHomeFromQr(_pendingQr!.toQrString());
      } else {
        // Waiting for the invite: the inviter checks the two words.
        setState(() => _phase = V3JoinPhase.waiting);
        await controller.joinHomeFromCode(
          _pendingCode!,
          onSessionCreated: (session) {
            if (!mounted) return;
            setState(() {
              _session = session;
              _phase = V3JoinPhase.waiting;
            });
          },
        );
      }
      if (!mounted) return;
      // Into the home, then the joiner's About you (692:47862, V3.20d) on
      // top of it. It comes after the join, not before, because a scanned
      // or typed code lives 30 s; the join request carries the name saved
      // so far (the Google name), and Continue saves it as Edit profile does.
      final nav = Navigator.of(context);
      final inviter = _inviter ?? '';
      nav.popUntil((route) => route.isFirst);
      unawaited(
        nav.push<void>(
          CupertinoPageRoute<void>(
            builder: (_) => V3AboutYouScreen(joiningName: inviter),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _session = null;
        _phase = V3JoinPhase.enter;
        _problem = joinProblemOf(e);
        _offline = _problem!.kind == JoinProblem.noConnection;
        _digits = '';
      });
    }
  }

  void _notNow() {
    setState(() {
      _phase = V3JoinPhase.enter;
      _pendingCode = null;
      _pendingQr = null;
      _pendingLink = null;
      _digits = '';
    });
    if (widget.inviteToken != null) _leaveLink();
    Navigator.of(context).maybePop();
  }

  /// From a link that cannot be used: type the code instead.
  void _toCode() => setState(() {
    _phase = V3JoinPhase.enter;
    _pendingLink = null;
    _linkState = null;
    _manual = true;
  });

  void _toggle() => setState(() {
    _manual = !_manual;
    _problem = null;
    _offline = false;
    if (!_manual && _scanner == null) _scanner = MobileScannerController();
  });

  /// Type the code, from the scan page or No connection.
  void _toTyping() => setState(() {
    _manual = true;
    _problem = null;
    _offline = false;
  });

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: V3JoinScreen.pageKey,
      child: switch (_phase) {
        V3JoinPhase.enter => _enter(context),
        V3JoinPhase.accept => _accept(context),
        V3JoinPhase.waiting => _waiting(context),
        V3JoinPhase.link => _link(context),
      },
    );
  }

  // --- enter: scan or type (no frame) ----------------------------------------

  Widget _enter(BuildContext context) {
    if (_offline || (!_manual && _cameraFailed)) return _trouble(context);
    if (_manual) return _typeCode(context);
    return _scan(context);
  }

  // NO-FRAME: the scan page before 486:35448 (the v2 join screen's words
  // and behaviour in the Joining layout).
  Widget _scan(BuildContext context) {
    final problem = _problem;
    return V3JoinLayout(
      onBack: () => Navigator.of(context).maybePop(),
      title: 'I have an invite',
      line:
          'Point your camera at the pairing code on your partner\'s device to import the Home encryption key.',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _scannerBox(context),
          if (problem != null) ...[
            const SizedBox(height: V3Space.md),
            V3JoinProblemLine(problem.message, key: V3JoinScreen.problemKey),
          ],
        ],
      ),
      footer: [
        const SizedBox(height: V3Space.md),
        Align(
          alignment: Alignment.centerLeft,
          child: V3Button.quiet(
            key: V3JoinScreen.toggleKey,
            label: 'Enter 6-digit code manually',
            monoFigures: true,
            onPressed: _toggle,
          ),
        ),
      ],
    );
  }

  /// Type the code, on the partner's phone (692:47939, change 42; prototype
  /// `SCREENS.joinCode`): JOIN YOUR PARTNER, the title, the line, six boxes
  /// 3 + 3, "Ran out?", the number pad, then Join (burnt, faded until six
  /// digits) and Not now. The pad also takes a keyboard's digits, Backspace
  /// and Enter.
  Widget _typeCode(BuildContext context) {
    final problem = _problem;
    final waiting = JoinTryLimit.instance.waiting;
    final pad = MediaQuery.paddingOf(context);
    final hMargin = V3Scaffold.horizontalMarginFor(context);
    final graphite = V3Text.inviteLine.copyWith(color: V3Colors.graphite);
    final small = V3Text.inviteWayLine.copyWith(color: V3Colors.graphite);
    final canJoin = !_busy && !waiting && _digits.length == 6;
    final fromScan =
        !widget.initialShowManualInput && !kIsWeb && widget.inviteToken == null;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: V3SavingBackButton(
            key: V3JoinLayout.backKey,
            onTap: fromScan ? _toggle : () => Navigator.of(context).maybePop(),
          ),
        ),
        const SizedBox(height: V3Space.md),
        Text(
          'JOIN YOUR PARTNER',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.inviteSmallGap),
        Semantics(
          header: true,
          child: Text(
            'Type the code',
            style: V3Text.inviteTitle.copyWith(color: V3Colors.ink),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        V3InlineMonoText(
          text:
              'It’s on your partner’s phone, under the QR. It changes every 10 seconds.',
          proseStyle: graphite,
          monoStyle: V3Text.inviteWayLineMono.copyWith(
            color: V3Colors.graphite,
          ),
        ),
        const SizedBox(height: V3Space.codeBoxesTop),
        V3CodeBoxes(digits: _digits, active: !_busy && !waiting),
        const SizedBox(height: V3Space.gridGap),
        Text(
          'Ran out? Your partner’s phone already shows a new one.',
          key: V3JoinScreen.ranOutKey,
          style: small,
        ),
        if (waiting) ...[
          const SizedBox(height: V3Space.sm),
          // NO-FRAME: five wrong tries in a minute (PROPOSED, V3.20c).
          const V3JoinProblemLine(
            kJoinTooManyTries,
            key: V3JoinScreen.problemKey,
          ),
        ] else if (problem != null) ...[
          const SizedBox(height: V3Space.sm),
          V3JoinProblemLine(problem.message, key: V3JoinScreen.problemKey),
        ],
        const SizedBox(height: V3Space.md),
        V3Keypad(
          showDecimalPoint: false,
          onDigit: (d) => _key('$d'),
          onBackspace: () => _key('del'),
        ),
        const Spacer(),
        const SizedBox(height: V3Space.lg),
        // Faded until six digits (the button's own disabled look).
        V3Button.primary(
          key: V3JoinScreen.continueKey,
          label: 'Join',
          expand: true,
          onPressed: canJoin ? () => unawaited(_joinTyped()) : null,
        ),
        const SizedBox(height: V3Space.sm),
        Center(
          child: V3Button.quiet(
            key: V3JoinScreen.notNowKey,
            label: 'Not now',
            onPressed: _notNow,
          ),
        ),
      ],
    );
    return Focus(
      key: V3JoinScreen.typeCodePageKey,
      focusNode: _keys,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Material(
        color: V3Colors.bg,
        child: V3StatusBarBackdrop(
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
      ),
    );
  }

  /// No connection, camera unavailable (692:47462; change 56): JOIN, the
  /// title, a card for each problem and Type the code. Two of the frame's
  /// lines are changed (PROPOSED 9): the code lasts 30 seconds, not 7 days,
  /// and the inviter is not named yet.
  Widget _trouble(BuildContext context) {
    final camera = _cameraFailed && !_manual;
    return KeyedSubtree(
      key: V3JoinScreen.troubleKey,
      child: V3JoinLayout(
        onBack: () => Navigator.of(context).maybePop(),
        eyebrow: 'Join',
        // NO-FRAME: "your partner" while the inviter is unknown (the frame
        // says Saba; PROPOSED, V3.20c).
        title: _joinWho,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_offline)
              const V3JoinTroubleCard(
                key: V3JoinScreen.noConnectionKey,
                icon: V3IconKey.warning,
                title: 'No connection',
                line:
                    'Join once you’re back online. Your invite link works for 7 days.',
              ),
            if (_offline && camera) const SizedBox(height: V3Space.cardPadding),
            if (camera)
              const V3JoinTroubleCard(
                key: V3JoinScreen.cameraKey,
                icon: V3IconKey.camera,
                title: 'Camera unavailable',
                line:
                    'Type the code instead. It’s under the QR on your partner’s phone.',
              ),
          ],
        ),
        actions: V3Button.primary(
          key: V3JoinScreen.typeTheCodeKey,
          label: 'Type the code',
          expand: true,
          onPressed: _toTyping,
        ),
      ),
    );
  }

  Widget _scannerBox(BuildContext context) => Center(
    child: CoveShape.clip(
      V3Radius.card,
      SizedBox(
        width: V3Size.illustrationLarge,
        height: V3Size.illustrationLarge,
        child: ColoredBox(
          color: V3Colors.ink,
          child: MobileScanner(
            controller: _scanner!,
            onDetect: (capture) {
              for (final b in capture.barcodes) {
                final v = b.rawValue;
                if (v != null && v.isNotEmpty) {
                  unawaited(_read(v));
                  break;
                }
              }
            },
            // 692:47462: a camera that cannot start opens Camera
            // unavailable.
            errorBuilder: (context, error) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && !_cameraFailed) {
                  setState(() => _cameraFailed = true);
                }
              });
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    ),
  );

  // --- accept (486:35448) -----------------------------------------------------

  Widget _accept(BuildContext context) {
    final name = _inviter;
    return V3JoinLayout(
      onBack: _busy ? null : _notNow,
      picture: V3Art.join,
      eyebrow: name == null ? null : '$name invited you',
      eyebrowLeading: name == null
          ? null
          : V3AvatarStack(
              people: [V3AvatarPerson(name: name, avatarUrl: _inviterAvatar)],
            ),
      title: _joinWho,
      // PROPOSED 9 (V3.20d): the frame's Mood words were true before V3.19g;
      // Mood is shared by default now, so the line says so in the app's
      // Phase 19 words; V3.21s: "You pick who sees each document".
      line:
          'You’ll both see money and time. ${MoodJustMeCopy.joinLine} You pick who sees each document.',
      actions: V3JoinButtons(
        // "Join Saba on Cove" does not fit half the width: one above the
        // other (V3.20d; the 1 Dec export shows "Join Saba" beside Not now).
        stacked: true,
        primary: V3Button.primary(
          key: V3JoinScreen.joinKey,
          label: _joinWho,
          onPressed: _busy ? null : () => unawaited(_join()),
        ),
        secondary: V3Button.secondary(
          key: V3JoinScreen.notNowKey,
          label: 'Not now',
          onPressed: _busy ? null : _notNow,
        ),
      ),
      note: 'Cove never reads your bank, SMS or email.',
    );
  }

  // --- an invite link that cannot be used (no frame, V3.10h) ----------------

  // NO-FRAME: reading the link, or why it cannot be used (used, expired,
  // cancelled, unknown, no connection). Ancy confirms wording.
  Widget _link(BuildContext context) {
    final state = _linkState;
    if (state == null) {
      return V3JoinLayout(
        picture: V3Art.join,
        title: 'Join Home',
        body: const Center(
          child: SizedBox(
            height: V3Size.fabIcon,
            width: V3Size.fabIcon,
            child: CircularProgressIndicator(
              strokeWidth: V3Size.hairline * 2,
              color: V3Colors.ink,
            ),
          ),
        ),
      );
    }
    final offline = state == InviteLinkState.open;
    final words = offline
        ? InviteLinkWords.noConnection
        : InviteLinkWords.of(state);
    return KeyedSubtree(
      key: V3JoinScreen.linkStateKey,
      child: V3JoinLayout(
        onBack: _notNow,
        picture: V3Art.join,
        title: words.title,
        line: offline ? null : words.line,
        body: offline
            ? V3JoinProblemLine(words.line, key: V3JoinScreen.problemKey)
            : null,
        actions: V3JoinButtons(
          stacked: !offline,
          primary: offline
              ? V3Button.primary(
                  key: V3JoinScreen.linkRetryKey,
                  label: 'Try again',
                  onPressed: _busy
                      ? null
                      : () => unawaited(_openLink(widget.inviteToken!)),
                )
              : V3Button.primary(
                  key: V3JoinScreen.linkCodeKey,
                  label: 'Enter 6-digit code manually',
                  monoFigures: true,
                  onPressed: _toCode,
                ),
          secondary: V3Button.secondary(
            key: V3JoinScreen.notNowKey,
            label: 'Not now',
            onPressed: _notNow,
          ),
        ),
      ),
    );
  }

  // --- waiting for the invite (no frame) ---------------------------------------

  // NO-FRAME: waiting for the inviter to check the two words (the v2 words).
  Widget _waiting(BuildContext context) {
    final session = _session;
    final who = _inviter ?? 'your partner';
    return V3JoinLayout(
      picture: V3Art.join,
      title: _joinWho,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3WidgetCard(
            variant: V3CardVariant.paper,
            padding: const EdgeInsets.all(V3Space.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (session == null)
                  const SizedBox(
                    height: V3Size.fabIcon,
                    width: V3Size.fabIcon,
                    child: CircularProgressIndicator(
                      strokeWidth: V3Size.hairline * 2,
                      color: V3Colors.ink,
                    ),
                  )
                else
                  // Change 56: the words as the inviter's phone shows them.
                  Text(
                    session.verificationWords.shown,
                    key: V3JoinScreen.wordsKey,
                    textAlign: TextAlign.center,
                    style: V3Text.inviteTitle.copyWith(color: V3Colors.ink),
                  ),
                const SizedBox(height: V3Space.xs),
                Text(
                  'Ask $who to check these words.',
                  textAlign: TextAlign.center,
                  style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
