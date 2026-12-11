import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../features/auth/auth_controller.dart';
import '../../../features/home/home_controller.dart';
import '../../../features/profile/delete_data_dialog.dart'
    show
        InviteLinkBeforeWipe,
        cancelOpenInviteLinkBeforeWipe,
        purgeAllLocalData;
import '../../../features/profile/edit_profile_dialog.dart'
    show profilePhotoUploaderProvider;
import '../../../features/profile/partner_profile_controller.dart';
import '../../../features/profile/user_profile_controller.dart';
import '../../../sync/key_management/pairing_qr_view.dart';
import '../files/file_sync_service.dart' show StoredFilesRemoval;
import '../../../sync/providers/active_home_provider.dart';
import '../../income/v3_income_pickers.dart' show V3IncomeUnderlineTextField;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import 'v3_profile_page.dart' show V3ProfilePhoto;

// The Profile and settings sheets (`V3.8i` item 7). None has a frame: each
// is the V3.2c sheet pattern (V3Sheet, caps labels, one burnt button) and
// rule 6, built plainly.

void _toast(BuildContext context, String message) =>
    V3ToastHost.maybeOf(context)?.show(CoveToastEntry(message: message));

/// The Profile confirm (change 49; Figma 692:13488 Sign out, 692:13506 Leave
/// this Cove): the question in caps, a name, one line, a burnt action and a
/// white one. A [V3ConfirmPopup] in a [V3Popup].
class V3ProfileConfirmSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_profile_confirm');
  static const ValueKey<String> confirmKey = ValueKey('v3_profile_confirm_go');
  static const ValueKey<String> keepKey = ValueKey('v3_profile_confirm_keep');

  final String question;
  final String? name;
  final String? line;
  final String confirmLabel;
  final String keepLabel;

  const V3ProfileConfirmSheet({
    super.key,
    required this.question,
    this.name,
    this.line,
    required this.confirmLabel,
    this.keepLabel = 'Stay',
  });

  static Future<bool> show(
    BuildContext context, {
    required String question,
    String? name,
    String? line,
    required String confirmLabel,
    String keepLabel = 'Stay',
  }) async {
    final res = await V3Popup.show<bool>(
      context: context,
      barrierLabel: keepLabel,
      builder: (_) => V3ProfileConfirmSheet(
        question: question,
        name: name,
        line: line,
        confirmLabel: confirmLabel,
        keepLabel: keepLabel,
      ),
    );
    return res == true;
  }

  @override
  Widget build(BuildContext context) => V3ConfirmPopup(
    key: sheetKey,
    question: question,
    title: (name == null || name!.trim().isEmpty) ? null : name!.trim(),
    line: line,
    yesLabel: confirmLabel,
    noLabel: keepLabel,
    yesKey: confirmKey,
    noKey: keepKey,
  );
}

// --- Your profile ---------------------------------------------------------------

/// NO-FRAME: Edit profile sheet (Profile and settings › Your profile): photo,
/// name, and the account it signs in with.
class V3EditProfileSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_edit_profile_sheet');
  static const ValueKey<String> nameKey = ValueKey('v3_edit_profile_name');
  static const ValueKey<String> takeKey = ValueKey('v3_edit_profile_take');
  static const ValueKey<String> pickKey = ValueKey('v3_edit_profile_pick');
  static const ValueKey<String> removeKey = ValueKey('v3_edit_profile_remove');
  static const ValueKey<String> saveKey = ValueKey('v3_edit_profile_save');

  const V3EditProfileSheet({super.key});

  static Future<void> show(BuildContext context) async {
    final saved = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Close',
      builder: (_) => const V3EditProfileSheet(),
    );
    if (saved == true && context.mounted) _toast(context, 'Saved');
  }

  @override
  ConsumerState<V3EditProfileSheet> createState() => _V3EditProfileSheetState();
}

class _V3EditProfileSheetState extends ConsumerState<V3EditProfileSheet> {
  late final UserProfileState _initial = ref.read(userProfileProvider);
  late final TextEditingController _name = TextEditingController(
    text: _initial.displayName,
  );
  final FocusNode _focus = FocusNode();
  late String? _photo = _initial.avatarUrl;
  bool _busy = false;
  String? _error;

  bool get _changed =>
      _name.text.trim() != _initial.displayName.trim() ||
      _photo != _initial.avatarUrl;

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  final GlobalKey<V3DiscardGuardState> _guard =
      GlobalKey<V3DiscardGuardState>();

  Future<void> _close() async =>
      _guard.currentState?.requestClose<bool>(false);

  Future<void> _pick(ImageSource source) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final url = await ref.read(profilePhotoUploaderProvider)(ref, source);
      if (url != null && mounted) setState(() => _photo = url);
    } catch (_) {
      if (mounted) setState(() => _error = 'The photo did not upload. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Add your name first');
      return;
    }
    setState(() => _busy = true);
    await ref
        .read(userProfileProvider.notifier)
        .saveProfile(
          displayName: name,
          avatarUrl: _photo,
          useInitials: _photo == null || _photo!.isEmpty,
        );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final email = _initial.email;
    final person = V3AvatarPerson(
      name: _name.text.trim().isEmpty ? _initial.displayName : _name.text,
      avatarUrl: _photo,
    );
    return V3DiscardGuard(
      key: _guard,
      isChanged: () => _changed,
      onClose: () => Navigator.of(context).pop(false),
      child: _buildSheet(person, email),
    );
  }

  Widget _buildSheet(V3AvatarPerson person, String email) {
    return V3Sheet(
      key: V3EditProfileSheet.sheetKey,
      title: 'Your profile',
      onDismiss: _close,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              V3ProfilePhoto(person: person),
              const SizedBox(width: V3Space.md),
              Expanded(
                child: Wrap(
                  spacing: V3Space.xs,
                  runSpacing: V3Space.xs,
                  children: [
                    if (!kIsWeb)
                      V3Button.quiet(
                        key: V3EditProfileSheet.takeKey,
                        label: 'Take a photo',
                        onPressed: _busy
                            ? null
                            : () => unawaited(_pick(ImageSource.camera)),
                      ),
                    V3Button.quiet(
                      key: V3EditProfileSheet.pickKey,
                      label: 'Pick a photo',
                      onPressed: _busy
                          ? null
                          : () => unawaited(_pick(ImageSource.gallery)),
                    ),
                    if (_photo != null && _photo!.isNotEmpty)
                      V3Button.quiet(
                        key: V3EditProfileSheet.removeKey,
                        label: 'Remove photo',
                        onPressed: _busy
                            ? null
                            : () => setState(() => _photo = null),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: V3Space.lg),
          V3IncomeUnderlineTextField(
            fieldKey: V3EditProfileSheet.nameKey,
            capsLabel: 'NAME',
            semanticLabel: 'Your name',
            hintText: 'Your name',
            controller: _name,
            focusNode: _focus,
            onChanged: (_) => setState(() => _error = null),
          ),
          if (email.isNotEmpty) ...[
            const SizedBox(height: V3Space.md),
            Text(
              'Signed in as $email',
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: V3Space.sm),
            Text(_error!, style: V3Text.secondary.copyWith(color: V3Colors.burnt)),
          ],
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3EditProfileSheet.saveKey,
            label: 'Save',
            expand: true,
            onPressed: _busy || !_changed ? null : () => unawaited(_save()),
          ),
        ],
      ),
    );
  }
}

// --- Pair a new phone ---------------------------------------------------------------

/// Pair a new phone (Profile and settings › Home): the existing pairing QR
/// in a v3 pop-up (V3.14a).
// NO-FRAME: Pair a device pop-up (PROPOSED 6)
Future<void> openV3PairNewPhoneSheet(BuildContext context, WidgetRef ref) async {
  final homeId = ref.read(activeHomeIdProvider);
  if (homeId == null || homeId.isEmpty) return;
  final homeController = ref.read(homeControllerProvider);
  final payload = await homeController.getPairingPayload(homeId);
  if (payload == null || !context.mounted) return;
  await V3Popup.show<void>(
    context: context,
    barrierLabel: 'Close',
    builder: (_) => V3Popup(
      key: const ValueKey('v3_pair_phone_sheet'),
      semanticLabel: 'Pair a new phone',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Pair a new phone',
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.md),
          PairingQrView(payload: payload),
        ],
      ),
    ),
  );
  homeController.pairingCodeRevision.value++;
}

// --- Sign out, Leave home -------------------------------------------------------------

/// "Sign out?" (Figma 692:13488): your name, and where the Cove stays.
// PROPOSED (Phase 14 PROPOSED 3, tracker f02): the frame says "Sign back in
// with your number."; sign-in stays Google, so it says "Sign back in with
// Google."
class V3SignOutSheet {
  /// The line under the name; [partner] empty when there is no partner.
  static String lineFor(String partner) => partner.isEmpty
      ? 'Sign back in with Google.'
      : 'Your Cove stays on $partner’s phone. Sign back in with Google.';

  static Future<void> show(BuildContext context, WidgetRef ref) async {
    final partner = ref.read(partnerProfileProvider).displayName.trim();
    final ok = await V3ProfileConfirmSheet.show(
      context,
      question: 'Sign out?',
      name: ref.read(userProfileProvider).displayName,
      line: lineFor(partner),
      confirmLabel: 'Sign out',
    );
    if (ok) await ref.read(authProvider.notifier).signOut();
  }
}

/// "Leave this Cove?" (Figma 692:13506), today's Leave home logic.
// The frame's line ("Each of you keeps a copy of everything up to today.")
// is not what leaving does here: it removes this phone's key and access. The
// first sentence is the frame's; the rest is today's words (flagged).
class V3LeaveHomeSheet {
  static String lineFor(String partner) => [
    'You stop sharing.',
    'This removes the key and access to this home from this phone.',
    if (partner.isNotEmpty) '$partner keeps the home.',
  ].join(' ');

  static Future<void> show(BuildContext context, WidgetRef ref) async {
    final home = ref.read(activeHomeProvider).value;
    if (home == null) return;
    final partner = ref.read(partnerProfileProvider).displayName.trim();
    final ok = await V3ProfileConfirmSheet.show(
      context,
      question: 'Leave this Cove?',
      name: partner.isEmpty ? home.name : 'You and $partner',
      line: lineFor(partner),
      confirmLabel: 'Leave',
    );
    if (!ok || !context.mounted) return;
    final nav = Navigator.of(context, rootNavigator: true);
    final files = await ref.read(homeControllerProvider).leaveHome(home.id);
    // V3.18i: a stored copy this phone could not reach is said once.
    if (files == null || files.allReached || !nav.mounted) return;
    await V3Popup.show<void>(
      context: nav.context,
      barrierLabel: 'Done',
      builder: (_) => const V3FilesLeftPopup(),
    );
  }
}

/// The one line after Leave or Delete everything when a stored copy could
/// not be reached (`V3.18i`).
// NO-FRAME: "Some files could not be removed…" (PROPOSED wording), built
// from the Delete everything result pop-up (V3.11j).
class V3FilesLeftPopup extends StatelessWidget {
  static const ValueKey<String> popupKey = ValueKey('v3_files_left');
  static const ValueKey<String> doneKey = ValueKey('v3_files_left_done');
  static const ValueKey<String> lineKey = ValueKey('v3_files_left_line');

  /// PROPOSED, NO-FRAME (V3.18i).
  static const String line =
      'Some files could not be removed from the server while you were offline.';

  const V3FilesLeftPopup({super.key});

  @override
  Widget build(BuildContext context) => V3Popup(
    key: popupKey,
    semanticLabel: line,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(line, style: V3Text.secondary.copyWith(color: V3Colors.graphite)),
        const SizedBox(height: V3Space.pageMargin),
        V3Button.secondary(
          key: doneKey,
          label: 'Done',
          expand: true,
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
}

// --- Delete everything --------------------------------------------------------------

/// "Delete everything?" (Figma 692:13524, a pop-up): type DELETE, the burnt
/// button stays at 40% until you do. Keeps the v2 wipe. No Undo.
// PROPOSED (Phase 14 PROPOSED 3, tracker f04): the frame's line ("For both
// of you, on both phones.") is not what the wipe does; it keeps V3.11j's
// words about this phone and the other phone keeping the home.
class V3DeleteEverythingSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_delete_everything');
  static const ValueKey<String> fieldKey = ValueKey('v3_delete_everything_word');
  static const ValueKey<String> deleteKey = ValueKey('v3_delete_everything_go');
  static const ValueKey<String> keepKey = ValueKey('v3_delete_everything_keep');
  static const ValueKey<String> doneKey = ValueKey('v3_delete_everything_done');

  /// V3.11j, NO-FRAME (PROPOSED wording, Ancy to confirm): shown only while
  /// this phone has an open invite link.
  static const String openLinkLine =
      'Your invite link still works. Cove cancels it first.';

  /// V3.11j, PROPOSED wording: the result when the link could not be
  /// cancelled. The wipe has already happened.
  static const String linkMayWorkLine =
      'Cove could not cancel your invite link, so it may still work until '
      'it expires.';

  /// The word to type.
  static const String word = 'DELETE';

  /// Runs the wipe; tests replace it. A [StoredFilesRemoval] result says
  /// what became of the stored files (`V3.18h`); anything else is ignored.
  final Future<dynamic> Function(WidgetRef ref) onDelete;

  /// Whether this phone has an open invite link (V3.11j); tests replace it.
  final Future<bool> Function(WidgetRef ref) hasOpenLink;

  /// Cancels that link before the wipe (V3.11j); tests replace it.
  final Future<InviteLinkBeforeWipe> Function(WidgetRef ref) cancelLink;

  const V3DeleteEverythingSheet({
    super.key,
    this.onDelete = purgeAllLocalData,
    this.hasOpenLink = _hasOpenLink,
    this.cancelLink = _cancelLink,
  });

  static Future<bool> _hasOpenLink(WidgetRef ref) async {
    try {
      final homeId = ref.read(activeHomeIdProvider) ?? '';
      if (homeId.isEmpty) return false;
      return await ref.read(homeControllerProvider).hasOpenInviteLink(homeId);
    } catch (_) {
      return false;
    }
  }

  static Future<InviteLinkBeforeWipe> _cancelLink(WidgetRef ref) async {
    try {
      return await cancelOpenInviteLinkBeforeWipe(
        ref.read(homeControllerProvider),
        ref.read(activeHomeIdProvider) ?? '',
      );
    } catch (_) {
      return InviteLinkBeforeWipe.none;
    }
  }

  /// The frame's name line.
  static const String title = 'Every spend, bill, plan and paper';

  static Future<void> show(BuildContext context) => V3Popup.show<void>(
    context: context,
    barrierLabel: 'Keep it all',
    builder: (_) => const V3DeleteEverythingSheet(),
  );

  @override
  ConsumerState<V3DeleteEverythingSheet> createState() =>
      _V3DeleteEverythingSheetState();
}

class _V3DeleteEverythingSheetState
    extends ConsumerState<V3DeleteEverythingSheet> {
  bool _deleting = false;
  bool _openLink = false;
  bool _linkMayWork = false;
  bool _filesLeft = false;

  @override
  void initState() {
    super.initState();
    unawaited(_checkLink());
  }

  Future<void> _checkLink() async {
    final open = await widget.hasOpenLink(ref);
    if (mounted && open) setState(() => _openLink = true);
  }

  // V3.11j: the open invite link is cancelled first, then the wipe runs. A
  // failed cancel never blocks the wipe, and the pop-up then says so.
  Future<void> _delete() async {
    setState(() => _deleting = true);
    final nav = Navigator.of(context);
    final link = await widget.cancelLink(ref);
    final files = await widget.onDelete(ref);
    if (!mounted) return;
    final linkFailed = link == InviteLinkBeforeWipe.failed;
    // V3.18i: a stored copy that could not be reached is said once.
    final filesLeft = files is StoredFilesRemoval && !files.allReached;
    if (linkFailed || filesLeft) {
      setState(() {
        _linkMayWork = linkFailed;
        _filesLeft = filesLeft;
      });
      return;
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_linkMayWork || _filesLeft) {
      return V3Popup(
        key: V3DeleteEverythingSheet.sheetKey,
        semanticLabel: 'Delete everything?',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_linkMayWork)
              Text(
                V3DeleteEverythingSheet.linkMayWorkLine,
                style: V3Text.secondary.copyWith(color: V3Colors.graphite),
              ),
            if (_linkMayWork && _filesLeft) const SizedBox(height: V3Space.sm),
            if (_filesLeft)
              Text(
                V3FilesLeftPopup.line,
                key: V3FilesLeftPopup.lineKey,
                style: V3Text.secondary.copyWith(color: V3Colors.graphite),
              ),
            const SizedBox(height: V3Space.pageMargin),
            V3Button.secondary(
              key: V3DeleteEverythingSheet.doneKey,
              label: 'Done',
              expand: true,
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      );
    }
    final partner = ref.watch(partnerProfileProvider).displayName.trim();
    final lines = [
      // V3.10d, plural since V3.11d: the Home photos named on both lines
      // (NO-FRAME wording, Ancy to confirm). Delete everything never asks the
      // other phone to delete.
      'This wipes what Cove keeps on this phone: your records, the Home '
          'photos, papers and their files, mood entries with their photos and '
          'voice notes, and keys. Then it signs you out.',
      if (partner.isNotEmpty)
        "$partner's phone keeps the home, its history and the Home photos."
      else
        "Your partner's phone, if connected, keeps the home, its history and "
            'the Home photos.',
      if (_openLink) V3DeleteEverythingSheet.openLinkLine,
      'This cannot be undone.',
    ];
    return V3ConfirmPopup(
      key: V3DeleteEverythingSheet.sheetKey,
      question: 'Delete everything?',
      title: V3DeleteEverythingSheet.title,
      lineWidget: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < lines.length; i++) ...[
            if (i > 0) const SizedBox(height: V3Space.sm),
            Text(
              lines[i],
              style: V3Text.secondary.copyWith(
                color: V3Colors.graphite,
                height: 22 / 15,
              ),
            ),
          ],
        ],
      ),
      requireTyped: V3DeleteEverythingSheet.word,
      typedFieldKey: V3DeleteEverythingSheet.fieldKey,
      yesLabel: _deleting ? 'Deleting…' : 'Delete everything',
      noLabel: 'Keep it all',
      yesKey: V3DeleteEverythingSheet.deleteKey,
      noKey: V3DeleteEverythingSheet.keepKey,
      busy: _deleting,
      stackButtons: true,
      onYes: () => unawaited(_delete()),
      onNo: () => Navigator.of(context).pop(),
    );
  }
}
