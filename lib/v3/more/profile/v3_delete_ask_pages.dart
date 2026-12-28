import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/profile/delete_data_dialog.dart'
    show InviteLinkBeforeWipe;
import '../../../features/profile/partner_profile_controller.dart';
import '../../../sync/delete_ask.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../view/partner_words.dart';
import '../../widgets/v3_widgets.dart';
import '../files/file_sync_service.dart' show StoredFilesRemoval;
import 'delete_ask_flow.dart';
import 'server_cleanup.dart' show ServerRemoval;
import 'v3_profile_sheets.dart'
    show V3DeleteEverythingSheet, V3FilesLeftPopup, V3ProfileConfirmSheet;

// Delete everything with a partner (`V3.20i`). The request, the waiting
// page, the other phone's confirm and the answers have no frame: each is
// the confirm shape of change 49 (a caps question, the name in Bold, one
// line, a burnt Yes and a white No). Words from the prompt (PROPOSED 1);
// the done page's words are PROPOSED here. All flagged for Saba.

/// The words, in one place.
abstract final class V3DeleteAskCopy {
  static const String question = 'Delete everything?';

  /// The frame's pop-up with a partner: its line plus who says yes first.
  static String popupLine(String name) =>
      'For both of you, on both phones. $name has to say yes first. '
      'This can’t be undone.';

  static String waitingTitle(String name) =>
      'Waiting for ${partnerMidSentence(name)}';
  static String waitingLine(String name) =>
      'Nothing is deleted until ${partnerMidSentence(name)} says yes on their phone.';
  static String olderPhoneLine(String name) =>
      '$name’s phone may need the latest Cove.';
  static const String cancelAsk = 'Cancel the ask';
  static const String onlyHere = 'Delete only on this phone';

  // Saba, 13 Dec 2026 (V3.21g): "<name> said no." and "Nothing was deleted."
  static String saidNoTitle(String name) => '$name said no.';
  static const String saidNoLine = 'Nothing was deleted.';

  static String confirmLine(String name) =>
      '$name asked to delete everything for both of you. '
      'This can’t be undone.';
  static const String couldNotReach = 'Couldn’t reach Cove. Try again.';

  static const String onlyHereQuestion = 'Delete only on this phone?';
  static String onlyHereLine(String name) =>
      '$name keeps the home, its history and the Home photos.';

  // PROPOSED (NO-FRAME, no words in the prompt): the done page.
  static const String doneQuestion = 'Deleted';
  static String doneLine(String name) =>
      '$name said yes. Everything is deleted, on both phones.';

  static const String done = 'Done';

  // PROPOSED 4 (NO-FRAME, Phase 21c), Ancy confirms wording: the done page
  // when the server's rows may still be there (V3.21ab).
  static const String serverLeftovers =
      'Some encrypted leftovers may remain on Cove’s server.';
}

String _nameOr(String name) => partnerOrYourPartner(name);

TextStyle get _line =>
    V3Text.secondary.copyWith(color: V3Colors.graphite, height: 22 / 15);

/// The confirm shape without a burnt Yes: a caps question, a name in Bold,
/// lines, then the buttons given.
class _AskCard extends StatelessWidget {
  final String question;
  final String title;
  final List<String> lines;
  final List<Widget> buttons;
  final Key? titleKey;

  const _AskCard({
    super.key,
    required this.question,
    required this.title,
    required this.lines,
    required this.buttons,
    this.titleKey,
  });

  @override
  Widget build(BuildContext context) => V3Popup(
    semanticLabel: question,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            question.toUpperCase(),
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        Text(
          title,
          key: titleKey,
          style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
        ),
        for (var i = 0; i < lines.length; i++) ...[
          SizedBox(height: i == 0 ? V3Space.sheetTopPadding : V3Space.sm),
          Text(lines[i], style: _line),
        ],
        const SizedBox(height: V3Space.pickerSectionTop),
        for (var i = 0; i < buttons.length; i++) ...[
          if (i > 0) const SizedBox(height: V3Space.sm),
          buttons[i],
        ],
      ],
    ),
  );
}

// --- The waiting page (asker) ---------------------------------------------

/// NO-FRAME: the waiting page after Delete everything with a partner.
/// Waiting, then "`<name>` said no." on no. On yes the host wipes.
class V3DeleteAskWaitingPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_delete_ask_waiting');
  static const ValueKey<String> titleKey = ValueKey('v3_delete_ask_title');
  static const ValueKey<String> cancelKey = ValueKey('v3_delete_ask_cancel');
  static const ValueKey<String> onlyHereKey = ValueKey('v3_delete_ask_only');
  static const ValueKey<String> doneKey = ValueKey('v3_delete_ask_done');

  /// How many are open (the host opens one only when none is).
  static int openCount = 0;

  const V3DeleteAskWaitingPage({super.key});

  static Future<void> show(BuildContext context) => V3Popup.show<void>(
    context: context,
    barrierLabel: 'Close',
    builder: (_) => const V3DeleteAskWaitingPage(),
  );

  @override
  ConsumerState<V3DeleteAskWaitingPage> createState() =>
      _V3DeleteAskWaitingPageState();
}

class _V3DeleteAskWaitingPageState
    extends ConsumerState<V3DeleteAskWaitingPage> {
  bool _busy = false;
  bool _closing = false;
  bool _seen = false;

  @override
  void initState() {
    super.initState();
    V3DeleteAskWaitingPage.openCount++;
  }

  @override
  void dispose() {
    V3DeleteAskWaitingPage.openCount--;
    super.dispose();
  }

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  Future<void> _cancel(DeleteAsk mine) async {
    setState(() => _busy = true);
    await DeleteAskFlow.cancel(
      mine,
      ref.read(deleteAskTransportProvider),
      ref.read(deleteAskStoreProvider),
    );
    _close();
  }

  Future<void> _onlyHere() async {
    final nav = Navigator.of(context, rootNavigator: true);
    _close();
    await V3DeleteOnlyHere.run(
      nav.context,
      ref.read(deleteStepsProvider),
      partner: ref.read(partnerProfileProvider).displayName,
    );
  }

  Future<void> _done() async {
    await ref.read(deleteAskStoreProvider).clearMine();
    _close();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(deleteAskStateProvider).value;
    final name = _nameOr(ref.watch(partnerProfileProvider).displayName);
    final mine = state?.mine;
    if (mine != null) _seen = true;
    if (_seen && state != null && mine == null && !_busy) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close());
    }
    if (state?.answer == DeleteAskAnswer.no) {
      // NO-FRAME: "<name> said no." (Saba's words, 13 Dec 2026).
      return _AskCard(
        key: V3DeleteAskWaitingPage.pageKey,
        question: V3DeleteAskCopy.question,
        title: V3DeleteAskCopy.saidNoTitle(name),
        titleKey: V3DeleteAskWaitingPage.titleKey,
        lines: const [V3DeleteAskCopy.saidNoLine],
        buttons: [
          V3Button.secondary(
            key: V3DeleteAskWaitingPage.doneKey,
            label: V3DeleteAskCopy.done,
            expand: true,
            autofocus: true,
            onPressed: () => unawaited(_done()),
          ),
        ],
      );
    }
    final yes = state?.answer == DeleteAskAnswer.yes;
    final busy = _busy || yes;
    final older =
        mine != null &&
        !clock.now().isBefore(mine.at.add(DeleteAsk.olderPhoneAfter));
    return _AskCard(
      key: V3DeleteAskWaitingPage.pageKey,
      question: V3DeleteAskCopy.question,
      title: V3DeleteAskCopy.waitingTitle(name),
      titleKey: V3DeleteAskWaitingPage.titleKey,
      lines: [
        V3DeleteAskCopy.waitingLine(name),
        if (older) V3DeleteAskCopy.olderPhoneLine(name),
      ],
      buttons: [
        V3Button.secondary(
          key: V3DeleteAskWaitingPage.cancelKey,
          label: V3DeleteAskCopy.cancelAsk,
          expand: true,
          autofocus: true,
          onPressed: busy || mine == null
              ? null
              : () => unawaited(_cancel(mine)),
        ),
        V3Button.quiet(
          key: V3DeleteAskWaitingPage.onlyHereKey,
          label: V3DeleteAskCopy.onlyHere,
          expand: true,
          size: V3ButtonSize.regular,
          foregroundColor: V3Colors.graphite,
          onPressed: busy ? null : () => unawaited(_onlyHere()),
        ),
      ],
    );
  }
}

// --- Delete only on this phone ----------------------------------------------

/// NO-FRAME: "Delete only on this phone?" asks once more with the Leave-style
/// line, then does what Delete everything did before Phase 20 (V3.11j's link,
/// V3.18h's stored files). Nothing goes to the other phone.
abstract final class V3DeleteOnlyHere {
  static Future<void> run(
    BuildContext context,
    DeleteSteps steps, {
    required String partner,
  }) async {
    final ok = await V3ProfileConfirmSheet.show(
      context,
      question: V3DeleteAskCopy.onlyHereQuestion,
      name: V3DeleteEverythingSheet.title,
      line: V3DeleteAskCopy.onlyHereLine(_nameOr(partner)),
      confirmLabel: 'Delete',
      keepLabel: 'Keep it all',
    );
    if (!ok || !context.mounted) return;
    final nav = Navigator.of(context, rootNavigator: true);
    await steps.store.clearMine();
    final link = await steps.cancelLink();
    final files = await steps.wipeAndSignOut();
    final linkFailed = link == InviteLinkBeforeWipe.failed;
    if ((!linkFailed && files.allReached) || !nav.mounted) return;
    await V3Popup.show<void>(
      context: nav.context,
      barrierLabel: 'Done',
      builder: (_) => V3DeleteResultPopup(
        linkMayWork: linkFailed,
        filesLeft: !files.allReached,
      ),
    );
  }
}

/// What could not be done after a wipe (V3.11j's link line, V3.18i's files
/// line), with Done.
class V3DeleteResultPopup extends StatelessWidget {
  final bool linkMayWork;
  final bool filesLeft;

  const V3DeleteResultPopup({
    super.key,
    required this.linkMayWork,
    required this.filesLeft,
  });

  @override
  Widget build(BuildContext context) => V3Popup(
    semanticLabel: V3DeleteAskCopy.question,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (linkMayWork)
          Text(V3DeleteEverythingSheet.linkMayWorkLine, style: _line),
        if (linkMayWork && filesLeft) const SizedBox(height: V3Space.sm),
        if (filesLeft)
          Text(
            V3FilesLeftPopup.line,
            key: V3FilesLeftPopup.lineKey,
            style: _line,
          ),
        const SizedBox(height: V3Space.pageMargin),
        V3Button.secondary(
          key: V3DeleteEverythingSheet.doneKey,
          label: V3DeleteAskCopy.done,
          expand: true,
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
}

// --- The other phone's confirm ----------------------------------------------

/// NO-FRAME: the other phone's confirm, over whatever is open and from the
/// notification. Type DELETE as the frame; Keep it all says no.
class V3DeleteAskConfirm extends ConsumerStatefulWidget {
  static const ValueKey<String> popupKey = ValueKey('v3_delete_ask_confirm');
  static const ValueKey<String> fieldKey = ValueKey('v3_delete_ask_word');
  static const ValueKey<String> yesKey = ValueKey('v3_delete_ask_yes');
  static const ValueKey<String> noKey = ValueKey('v3_delete_ask_no');
  static const ValueKey<String> errorKey = ValueKey('v3_delete_ask_error');

  static int openCount = 0;

  final DeleteAsk ask;

  const V3DeleteAskConfirm({super.key, required this.ask});

  static Future<void> show(BuildContext context, DeleteAsk ask) =>
      V3Popup.show<void>(
        context: context,
        barrierLabel: 'Keep it all',
        barrierDismissible: false,
        builder: (_) => V3DeleteAskConfirm(ask: ask),
      );

  @override
  ConsumerState<V3DeleteAskConfirm> createState() => _V3DeleteAskConfirmState();
}

class _V3DeleteAskConfirmState extends ConsumerState<V3DeleteAskConfirm> {
  bool _busy = false;
  bool _failed = false;
  bool _closing = false;
  bool _seen = false;

  @override
  void initState() {
    super.initState();
    V3DeleteAskConfirm.openCount++;
  }

  @override
  void dispose() {
    V3DeleteAskConfirm.openCount--;
    super.dispose();
  }

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  Future<void> _yes() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final nav = Navigator.of(context);
    final sent = await DeleteAskFlow.answerYes(
      widget.ask,
      ref.read(deleteStepsProvider),
      ref.read(deleteAskTransportProvider),
    );
    if (sent) {
      if (nav.mounted && mounted) _close();
      return;
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  Future<void> _no() async {
    setState(() => _busy = true);
    await DeleteAskFlow.answerNo(
      widget.ask,
      ref.read(deleteAskTransportProvider),
      ref.read(deleteAskStoreProvider),
    );
    _close();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(deleteAskStateProvider).value;
    // Cancelled, expired or answered elsewhere: the confirm closes (only
    // once it has seen its ask, so an older read never closes it).
    if (state?.theirs?.id == widget.ask.id) _seen = true;
    if (_seen && state != null && state.theirs?.id != widget.ask.id && !_busy) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close());
    }
    final name = _nameOr(ref.watch(partnerProfileProvider).displayName);
    return V3ConfirmPopup(
      key: V3DeleteAskConfirm.popupKey,
      question: V3DeleteAskCopy.question,
      title: V3DeleteEverythingSheet.title,
      lineWidget: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(V3DeleteAskCopy.confirmLine(name), style: _line),
          if (_failed) ...[
            const SizedBox(height: V3Space.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                V3DeleteAskCopy.couldNotReach,
                key: V3DeleteAskConfirm.errorKey,
                style: _line.copyWith(color: V3Colors.burnt),
              ),
            ),
          ],
        ],
      ),
      requireTyped: V3DeleteEverythingSheet.word,
      typedFieldKey: V3DeleteAskConfirm.fieldKey,
      yesLabel: _busy ? 'Deleting…' : 'Delete everything',
      noLabel: 'Keep it all',
      yesKey: V3DeleteAskConfirm.yesKey,
      noKey: V3DeleteAskConfirm.noKey,
      busy: _busy,
      stackButtons: true,
      onYes: () => unawaited(_yes()),
      onNo: () => unawaited(_no()),
    );
  }
}

// --- The done page (asker, after yes) ------------------------------------------

/// NO-FRAME: the done page (words PROPOSED), after the asker's phone wiped
/// on yes.
class V3DeleteAskDonePage extends StatelessWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_delete_ask_done_page');
  static const ValueKey<String> doneKey = ValueKey('v3_delete_ask_done_go');

  final String partner;
  final bool linkMayWork;
  final bool filesLeft;

  /// V3.21ab: the home's rows may still be on the server (NO-FRAME line).
  final bool serverLeftovers;

  const V3DeleteAskDonePage({
    super.key,
    required this.partner,
    this.linkMayWork = false,
    this.filesLeft = false,
    this.serverLeftovers = false,
  });

  @override
  Widget build(BuildContext context) => _AskCard(
    key: pageKey,
    question: V3DeleteAskCopy.doneQuestion,
    title: V3DeleteEverythingSheet.title,
    lines: [
      V3DeleteAskCopy.doneLine(_nameOr(partner)),
      if (linkMayWork) V3DeleteEverythingSheet.linkMayWorkLine,
      if (filesLeft) V3FilesLeftPopup.line,
      if (serverLeftovers) V3DeleteAskCopy.serverLeftovers,
    ],
    buttons: [
      V3Button.secondary(
        key: doneKey,
        label: V3DeleteAskCopy.done,
        expand: true,
        autofocus: true,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );
}

// --- The host -----------------------------------------------------------------

/// Sits above the app shell. At open it mends a half-done step and reads an
/// answer that came while the app was closed, before Home shows; then it
/// opens the other phone's confirm, the "said no" page, and runs the
/// asker's wipe on yes.
class V3DeleteAskHost extends ConsumerStatefulWidget {
  static const ValueKey<String> holdKey = ValueKey('v3_delete_ask_hold');

  final Widget child;

  /// How long the open waits for the relay before showing Home anyway.
  final Duration pullTimeout;

  const V3DeleteAskHost({
    super.key,
    required this.child,
    this.pullTimeout = const Duration(seconds: 5),
  });

  @override
  ConsumerState<V3DeleteAskHost> createState() => _V3DeleteAskHostState();
}

class _V3DeleteAskHostState extends ConsumerState<V3DeleteAskHost> {
  bool _ready = false;
  bool _wiping = false;
  final Set<String> _shown = {};

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  Future<void> _boot() async {
    final store = ref.read(deleteAskStoreProvider);
    var state = await store.load();
    if (state.mine != null && state.answer == DeleteAskAnswer.waiting) {
      await DeleteAskFlow.resumeAsk(
        state,
        ref.read(deleteAskTransportProvider),
      );
      try {
        await ref.read(deleteAskPullProvider)().timeout(widget.pullTimeout);
      } catch (_) {}
      state = await store.load();
    }
    final theirs = state.theirs;
    if (state.answeringId != null && theirs != null) {
      // Killed while saying yes: carry on (no step runs twice for nothing).
      _wiping = true;
      final sent = await DeleteAskFlow.answerYes(
        theirs,
        ref.read(deleteStepsProvider),
        ref.read(deleteAskTransportProvider),
      );
      _wiping = false;
      if (sent) return;
    } else if (state.answer == DeleteAskAnswer.yes) {
      // Wiped and signed out: Home never shows.
      if (await _finishAsker(state)) return;
    }
    if (mounted) setState(() => _ready = true);
    if (mounted) _react(await store.load());
  }

  /// True when this phone wiped.
  Future<bool> _finishAsker(DeleteAskState state) async {
    final mine = state.mine;
    if (mine == null || _wiping) return false;
    _wiping = true;
    final partner = ref.read(partnerProfileProvider).displayName;
    final nav = Navigator.of(context, rootNavigator: true);
    final result = await DeleteAskFlow.finishAsker(
      mine,
      ref.read(deleteStepsProvider),
      ref.read(deleteAskTransportProvider),
    );
    _wiping = false;
    if (result == null) return false;
    if (!nav.mounted) return true;
    final (
      StoredFilesRemoval files,
      InviteLinkBeforeWipe link,
      ServerRemoval server,
    ) = result;
    nav.popUntil((r) => r.isFirst);
    unawaited(
      V3Popup.show<void>(
        context: nav.context,
        barrierLabel: V3DeleteAskCopy.done,
        builder: (_) => V3DeleteAskDonePage(
          partner: partner,
          linkMayWork: link == InviteLinkBeforeWipe.failed,
          filesLeft: !files.allReached,
          serverLeftovers: server != ServerRemoval.done,
        ),
      ),
    );
    return true;
  }

  void _react(DeleteAskState state) {
    if (!_ready || _wiping || !mounted) return;
    final me = ref.read(deleteAskViewerIdProvider);
    if (state.answer == DeleteAskAnswer.yes && state.mine != null) {
      unawaited(_finishAsker(state));
      return;
    }
    if (state.answer == DeleteAskAnswer.no &&
        V3DeleteAskWaitingPage.openCount == 0) {
      unawaited(V3DeleteAskWaitingPage.show(context));
    }
    final theirs = state.theirs;
    if (theirs == null || state.answeringId != null) return;
    if (me.isNotEmpty && theirs.askerId == me) {
      // This phone's own ask, read back from the relay after a restore.
      unawaited(ref.read(deleteAskStoreProvider).clearTheirs());
      return;
    }
    if (V3DeleteAskConfirm.openCount > 0 || _shown.contains(theirs.id)) return;
    _shown.add(theirs.id);
    unawaited(V3DeleteAskConfirm.show(context, theirs));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<DeleteAskState>>(deleteAskStateProvider, (_, next) {
      final s = next.value;
      if (s != null) _react(s);
    });
    if (!_ready) {
      return const ColoredBox(
        key: V3DeleteAskHost.holdKey,
        color: V3Colors.bg,
        child: SizedBox.expand(),
      );
    }
    return widget.child;
  }
}
