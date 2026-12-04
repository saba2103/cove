import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/home/home_controller.dart';
import '../../sync/key_management/pairing_payload.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'join_problem.dart';
import 'v3_join_layout.dart';

/// Where the joiner is in the flow.
enum V3JoinPhase { enter, accept, waiting }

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

  final bool initialShowManualInput;

  const V3JoinScreen({super.key, this.initialShowManualInput = false});

  @override
  ConsumerState<V3JoinScreen> createState() => _V3JoinScreenState();
}

class _V3JoinScreenState extends ConsumerState<V3JoinScreen> {
  final TextEditingController _code = TextEditingController();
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

  @override
  void initState() {
    super.initState();
    _manual = widget.initialShowManualInput || kIsWeb;
    if (!_manual) _scanner = MobileScannerController();
  }

  @override
  void dispose() {
    _code.dispose();
    _scanner?.dispose();
    super.dispose();
  }

  bool _named(String? n) {
    final t = n?.trim() ?? '';
    return t.isNotEmpty && t != 'Partner';
  }

  /// Reads the code or the QR and shows who invited (no request is sent).
  Future<void> _read(String raw) async {
    final input = raw.trim();
    if (input.isEmpty || _busy || _phase != V3JoinPhase.enter) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final digits = input.replaceAll(RegExp(r'\s+'), '');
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
      setState(() {
        _busy = false;
        _problem = joinProblemOf(e);
      });
    }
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
      // Into the home, as v2 did.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _session = null;
        _phase = V3JoinPhase.enter;
        _problem = joinProblemOf(e);
      });
    }
  }

  void _notNow() {
    setState(() {
      _phase = V3JoinPhase.enter;
      _pendingCode = null;
      _pendingQr = null;
      _code.clear();
    });
    Navigator.of(context).maybePop();
  }

  void _toggle() => setState(() {
    _manual = !_manual;
    _problem = null;
    if (!_manual && _scanner == null) _scanner = MobileScannerController();
  });

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: V3JoinScreen.pageKey,
      child: switch (_phase) {
        V3JoinPhase.enter => _enter(context),
        V3JoinPhase.accept => _accept(context),
        V3JoinPhase.waiting => _waiting(context),
      },
    );
  }

  // --- enter: scan or type (no frame) ----------------------------------------

  // NO-FRAME: the scan-or-type page before 486:35448 (the v2 join screen's
  // words and behaviour in the Joining layout).
  Widget _enter(BuildContext context) {
    final problem = _problem;
    return V3JoinLayout(
      onBack: () => Navigator.of(context).maybePop(),
      title: 'I have an invite',
      line: _manual
          ? 'Type the 6-digit code shown on your partner\'s device to securely join and unlock this Home.'
          : 'Point your camera at the pairing code on your partner\'s device to import the Home encryption key.',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_manual) _codeField(context) else _scannerBox(context),
          if (problem != null) ...[
            const SizedBox(height: V3Space.md),
            V3JoinProblemLine(
              problem.message,
              key: V3JoinScreen.problemKey,
            ),
          ],
        ],
      ),
      actions: _manual
          ? V3Button.primary(
              key: V3JoinScreen.continueKey,
              label: 'Join Home',
              expand: true,
              onPressed: _busy ? null : () => unawaited(_read(_code.text)),
            )
          : null,
      footer: [
        const SizedBox(height: V3Space.md),
        Align(
          alignment: Alignment.centerLeft,
          child: V3Button.quiet(
            key: V3JoinScreen.toggleKey,
            label: _manual
                ? (kIsWeb
                      ? 'Scan with webcam instead'
                      : 'Scan QR code with camera')
                : 'Enter 6-digit code manually',
            monoFigures: true,
            onPressed: _toggle,
          ),
        ),
      ],
    );
  }

  Widget _codeField(BuildContext context) => V3WidgetCard(
    variant: V3CardVariant.paper,
    padding: const EdgeInsets.symmetric(
      horizontal: V3Space.md,
      vertical: V3Space.sm,
    ),
    child: Row(
      children: [
        Expanded(
          // Named for the screen reader; the hint is only dots (V3.8l).
          // Ancy confirms wording.
          child: MergeSemantics(
            child: Semantics(
              label: '6-digit code',
              child: TextField(
                key: V3JoinScreen.codeFieldKey,
                controller: _code,
                autofocus: true,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 6,
                onSubmitted: (v) => unawaited(_read(v)),
                onChanged: (v) {
                  if (v.length == 6) unawaited(_read(v));
                },
                style: V3Text.monoCard.copyWith(color: V3Colors.ink),
                cursorColor: V3Colors.ink,
                decoration: InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                  hintText: '• • • • • •',
                  // Wraps at large text rather than cut (V3.8l).
                  hintMaxLines: 2,
                  hintStyle: V3Text.monoCard.copyWith(color: V3Colors.midText),
                  semanticCounterText: '',
                  labelText: null,
                ),
              ),
            ),
          ),
        ),
        V3MinTapArea(
          child: IconButton(
            tooltip: 'Paste from clipboard',
            icon: V3Icons.of(
              V3IconKey.note,
              size: V3Size.fabIcon,
              color: V3Colors.graphite,
              excludeFromSemantics: true,
            ),
            onPressed: () async {
              final data = await Clipboard.getData('text/plain');
              final text = data?.text?.trim();
              if (text == null || text.isEmpty) return;
              _code.text = text;
              unawaited(_read(text));
            },
          ),
        ),
      ],
    ),
  );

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
            // NO-FRAME: camera unavailable (the v2 words).
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(V3Space.md),
                child: Text(
                  'Camera unavailable',
                  textAlign: TextAlign.center,
                  style: V3Text.secondary.copyWith(color: V3Colors.paper),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  // --- accept (486:35448) -----------------------------------------------------

  Widget _accept(BuildContext context) {
    final named = _named(_inviterName);
    final name = named ? _inviterName.trim() : null;
    return V3JoinLayout(
      onBack: _busy ? null : _notNow,
      // PHASE 9: the join illustration (486:35448).
      picture: V3IconKey.calendar,
      eyebrow: name == null ? null : '$name invited you',
      eyebrowLeading: name == null
          ? null
          : V3AvatarStack(
              people: [V3AvatarPerson(name: name, avatarUrl: _inviterAvatar)],
            ),
      // The frame uses the old name for home; the word is "Home" (decision 8).
      title: 'Join Home',
      line:
          'You’ll both see money and time. Your mood and papers stay yours until you share them.',
      actions: V3JoinButtons(
        primary: V3Button.primary(
          key: V3JoinScreen.joinKey,
          label: name == null ? 'Join Home' : 'Join $name',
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

  // --- waiting for the invite (no frame) ---------------------------------------

  // NO-FRAME: waiting for the inviter to check the two words (the v2 words).
  Widget _waiting(BuildContext context) {
    final session = _session;
    final who = _named(_inviterName) ? _inviterName.trim() : 'your partner';
    return V3JoinLayout(
      picture: V3IconKey.calendar,
      title: 'Join Home',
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
                  Text(
                    session.verificationWords.formatted,
                    key: V3JoinScreen.wordsKey,
                    textAlign: TextAlign.center,
                    style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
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
