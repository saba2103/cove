import 'dart:async';

import 'package:clock/clock.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
import '../../home/v3_home_actions.dart' show openV3PairingInvite;
import '../files/file_sync_service.dart' show StoredFilesRemoval;
import 'delete_ask_flow.dart';
import 'v3_delete_ask_pages.dart'
    show V3DeleteAskConfirm, V3DeleteAskCopy, V3DeleteAskWaitingPage;
import '../../../sync/providers/active_home_provider.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../home/v3_home_data.dart';
import '../../income/v3_income_pickers.dart'
    show V3IncomeDatePickerSheet, V3IncomeUnderlineTextField;
import '../../savings/v3_saving_detail_widgets.dart' show V3SavingBackButton;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../view/partner_words.dart';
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

// --- Edit profile ---------------------------------------------------------------

/// The birthday Edit profile keeps (change 37): day and month only, on this
/// phone. NO-FRAME store: Cove had no birthday before V3.20e. Nothing sends
/// the partner's reminder yet (reported for Saba, V3.20e).
class V3ProfileBirthday {
  const V3ProfileBirthday._();

  static String _key(String userId) => 'cove_user_birthday_$userId';

  /// A leap year, so 29 Feb is kept.
  static const int year = V3IncomeDatePickerSheet.dayAndMonthYear;

  static Future<DateTime?> read(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId));
    if (raw == null) return null;
    final parts = raw.split('-');
    if (parts.length != 2) return null;
    final m = int.tryParse(parts[0]);
    final d = int.tryParse(parts[1]);
    if (m == null || d == null) return null;
    return DateTime(year, m, d);
  }

  static Future<void> write(String userId, DateTime? day) async {
    final prefs = await SharedPreferences.getInstance();
    if (day == null) {
      await prefs.remove(_key(userId));
      return;
    }
    final mm = day.month.toString().padLeft(2, '0');
    final dd = day.day.toString().padLeft(2, '0');
    await prefs.setString(_key(userId), '$mm-$dd');
  }

  /// "14 Mar".
  static String label(DateTime day) => DateFormat('d MMM').format(day);
}

enum _PhotoPick { take, pick, remove }

/// "Edit profile" (change 37, Figma 692:13442; prototype `wave7.js` §5
/// `SHEETS.editProfile`): opened from the photo or the name on Profile. The
/// photo with Change photo, Name, Birthday, Save changes. The frame's Phone
/// field is left out: Cove keeps no phone number (sign-in is Google,
/// PROPOSED 9).
class V3EditProfileSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_edit_profile_sheet');
  static const ValueKey<String> nameKey = ValueKey('v3_edit_profile_name');
  static const ValueKey<String> changePhotoKey = ValueKey(
    'v3_edit_profile_change_photo',
  );
  static const ValueKey<String> birthdayKey = ValueKey(
    'v3_edit_profile_birthday',
  );
  static const ValueKey<String> reminderLineKey = ValueKey(
    'v3_edit_profile_reminder_line',
  );
  static const ValueKey<String> saveKey = ValueKey('v3_edit_profile_save');
  static const ValueKey<String> backKey = ValueKey('v3_edit_profile_back');

  /// The photo picker's rows (existing words from the v3 Edit profile).
  static const String takeLabel = 'Take a photo';
  static const String pickLabel = 'Pick a photo';
  static const String removeLabel = 'Remove photo';

  /// "Ancy sees your name and photo."; with no partner, About you's line.
  static String seesLine(String partner) => partner.isEmpty
      ? 'Your partner sees your name and photo.'
      : '$partner sees your name and photo.';

  /// "Cove reminds Ancy a week before your birthday."; none with no partner.
  static String? reminderLine(String partner) => partner.isEmpty
      ? null
      : 'Cove reminds $partner a week before your birthday.';

  /// Reads today's birthday; tests replace it.
  final Future<DateTime?> Function(String userId) readBirthday;

  /// Saves the birthday; tests replace it.
  final Future<void> Function(String userId, DateTime? day) writeBirthday;

  const V3EditProfileSheet({
    super.key,
    this.readBirthday = V3ProfileBirthday.read,
    this.writeBirthday = V3ProfileBirthday.write,
  });

  static Future<void> show(BuildContext context) async {
    final saved = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Close',
      builder: (_) => const V3EditProfileSheet(),
    );
    if (saved == true && context.mounted) _toast(context, 'Saved changes');
  }

  @override
  ConsumerState<V3EditProfileSheet> createState() => _V3EditProfileSheetState();
}

class _V3EditProfileSheetState extends ConsumerState<V3EditProfileSheet> {
  late final UserProfileState _initial = ref.read(userProfileProvider);
  late final String _userId =
      ref.read(v3HomeHeaderProvider).currentUserId ?? '';
  late final TextEditingController _name = TextEditingController(
    text: _initial.displayName,
  );
  final FocusNode _focus = FocusNode();
  late String? _photo = _initial.avatarUrl;
  DateTime? _birthdayAtOpen;
  DateTime? _birthday;
  bool _busy = false;
  String? _error;

  final GlobalKey<V3DiscardGuardState> _guard =
      GlobalKey<V3DiscardGuardState>();

  @override
  void initState() {
    super.initState();
    unawaited(_loadBirthday());
  }

  Future<void> _loadBirthday() async {
    final day = await widget.readBirthday(_userId);
    if (!mounted || day == null) return;
    setState(() => _birthdayAtOpen = _birthday = day);
  }

  bool get _changed =>
      _name.text.trim() != _initial.displayName.trim() ||
      _photo != _initial.avatarUrl ||
      _birthday != _birthdayAtOpen;

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _close() async =>
      _guard.currentState?.requestClose<bool>(false);

  bool get _hasPhoto => _photo != null && _photo!.isNotEmpty;

  Future<void> _changePhoto() async {
    final picked = await V3Picker.show<_PhotoPick>(
      context,
      builder: (ctx) => V3Picker(
        label: 'Change photo',
        rule: false,
        chooser: V3PickerRows<_PhotoPick>(
          options: [
            if (!kIsWeb)
              const V3PickerOption(
                _PhotoPick.take,
                V3EditProfileSheet.takeLabel,
              ),
            const V3PickerOption(
              _PhotoPick.pick,
              V3EditProfileSheet.pickLabel,
            ),
            if (_hasPhoto)
              const V3PickerOption(
                _PhotoPick.remove,
                V3EditProfileSheet.removeLabel,
              ),
          ],
          isPicked: (_) => false,
          onPick: (v) => Navigator.of(ctx).pop(V3Picked(v)),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    switch (picked.value) {
      case _PhotoPick.take:
        await _upload(ImageSource.camera);
      case _PhotoPick.pick:
        await _upload(ImageSource.gallery);
      case _PhotoPick.remove:
        setState(() => _photo = null);
    }
  }

  Future<void> _upload(ImageSource source) async {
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

  Future<void> _pickBirthday() async {
    final now = clock.now();
    final b = _birthday;
    final picked = await V3IncomeDatePickerSheet.show(
      context: context,
      title: 'Birthday',
      // Day and month only (V3.21a); the leap year keeps 29 Feb.
      initialDate: b == null
          ? DateTime(V3ProfileBirthday.year, now.month, now.day)
          : DateTime(V3ProfileBirthday.year, b.month, b.day),
      today: now,
      dayAndMonth: true,
    );
    if (picked == null || !mounted) return;
    setState(
      () => _birthday = DateTime(
        V3ProfileBirthday.year,
        picked.month,
        picked.day,
      ),
    );
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      // The prototype's `pfSave` words.
      setState(() => _error = 'Add your name');
      return;
    }
    setState(() => _busy = true);
    if (_birthday != _birthdayAtOpen) {
      await widget.writeBirthday(_userId, _birthday);
    }
    await ref
        .read(userProfileProvider.notifier)
        .saveProfile(
          displayName: name,
          avatarUrl: _photo,
          useInitials: !_hasPhoto,
        );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final partner =
        ref.watch(v3HomeHeaderProvider).partner?.name.trim() ?? '';
    final person = V3AvatarPerson(
      name: _name.text.trim().isEmpty ? _initial.displayName : _name.text,
      avatarUrl: _photo,
    );
    return V3DiscardGuard(
      key: _guard,
      isChanged: () => _changed,
      onClose: () => Navigator.of(context).pop(false),
      child: _buildSheet(person, partner),
    );
  }

  Widget _buildSheet(V3AvatarPerson person, String partner) {
    final reminder = V3EditProfileSheet.reminderLine(partner);
    final birthday = _birthday;
    return V3Sheet(
      key: V3EditProfileSheet.sheetKey,
      semanticLabel: 'Edit profile',
      onDismiss: _close,
      topBar: Align(
        alignment: Alignment.centerLeft,
        child: V3SavingBackButton(
          key: V3EditProfileSheet.backKey,
          onTap: () => unawaited(_close()),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Edit profile',
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.xs),
          Text(
            V3EditProfileSheet.seesLine(partner),
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.lg),
          Center(
            child: V3ProfilePhoto(
              person: person,
              dimension: V3ProfilePhoto.bigSize,
              showPencil: true,
            ),
          ),
          const SizedBox(height: V3Space.sm),
          Center(
            child: V3Button.secondary(
              key: V3EditProfileSheet.changePhotoKey,
              label: 'Change photo',
              onPressed: _busy ? null : () => unawaited(_changePhoto()),
            ),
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
          const SizedBox(height: V3Space.md),
          _BirthdayField(
            key: V3EditProfileSheet.birthdayKey,
            value: birthday == null ? null : V3ProfileBirthday.label(birthday),
            onTap: _busy ? null : () => unawaited(_pickBirthday()),
          ),
          if (reminder != null) ...[
            const SizedBox(height: V3Space.xs),
            Text(
              reminder,
              key: V3EditProfileSheet.reminderLineKey,
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: V3Space.sm),
            Text(_error!, style: V3Text.secondary.copyWith(color: V3Colors.burnt)),
          ],
          const SizedBox(height: V3Space.lg),
          V3Button.primary(
            key: V3EditProfileSheet.saveKey,
            label: 'Save changes',
            expand: true,
            onPressed: _busy || !_changed ? null : () => unawaited(_save()),
          ),
        ],
      ),
    );
  }
}

/// BIRTHDAY, the day and month, a pencil, an ink rule (692:13442); one
/// button. Empty: "Add your birthday" (PROPOSED, NO-FRAME wording).
class _BirthdayField extends StatelessWidget {
  final String? value;
  final VoidCallback? onTap;

  const _BirthdayField({super.key, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shown = value ?? 'Add your birthday';
    // The Name field's look (V3IncomeUnderlineTextField): Bold 20 at 500.
    final valueStyle = V3Text.planTitle.copyWith(
      fontWeight: FontWeight.w500,
      letterSpacing: 0.0,
      color: value == null ? V3Colors.midText : V3Colors.ink,
    );
    return Semantics(
      button: true,
      label: 'Birthday. $shown',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: V3Colors.ink, width: V3Size.hairline),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.only(bottom: V3Space.sheetTopPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'BIRTHDAY',
                    style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
                  ),
                  const SizedBox(height: V3Space.xs),
                  Row(
                    children: [
                      Expanded(
                        child: V3InlineMonoText(
                          text: shown,
                          proseStyle: valueStyle,
                          monoStyle: valueStyle.copyWith(
                            fontFamily: V3Text.monoFamily,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                      const SizedBox(width: V3Space.sheetTopPadding),
                      V3Icons.of(
                        V3IconKey.edit,
                        size: V3Size.addHeaderChevron,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --- Pair a new phone ---------------------------------------------------------------

/// Pair a new phone (Profile and settings › Home). V3.20b (change 60): one
/// screen links a phone, so this opens Invite your partner. Before V3.20b it
/// was the v2 pairing QR in a pop-up (V3.14a).
Future<void> openV3PairNewPhoneSheet(BuildContext context, WidgetRef ref) =>
    openV3PairingInvite(context, ref);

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
    final partner = partnerNameOf(ref.read(partnerProfileProvider).displayName);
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
    final partner = partnerNameOf(ref.read(partnerProfileProvider).displayName);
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
/// button stays at 40% until you do. No Undo.
///
/// `V3.20i` (decision 6, PROPOSED 1): with a partner, the frame's line plus
/// "Ancy has to say yes first.", and Delete everything sends the ask and
/// opens the waiting page; nothing is wiped until the other phone says yes.
/// Alone (no partner, or the partner left) it wipes this phone as before,
/// with V3.11j's words (Delete only on this phone has the same steps).
// PROPOSED (Phase 14 PROPOSED 3, tracker f04): alone, the frame's line ("For
// both of you, on both phones.") is not what the wipe does; it keeps V3.11j's
// words about this phone.
class V3DeleteEverythingSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey('v3_delete_everything');
  static const ValueKey<String> fieldKey = ValueKey(
    'v3_delete_everything_word',
  );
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

  /// With a partner: sends the ask (`V3.20i`); tests replace it.
  final Future<void> Function(WidgetRef ref) onAsk;

  const V3DeleteEverythingSheet({
    super.key,
    this.onDelete = purgeAllLocalData,
    this.hasOpenLink = _hasOpenLink,
    this.cancelLink = _cancelLink,
    this.onAsk = _ask,
  });

  static Future<void> _ask(WidgetRef ref) => DeleteAskFlow.ask(
    askerId: ref.read(deleteAskViewerIdProvider),
    transport: ref.read(deleteAskTransportProvider),
    store: ref.read(deleteAskStoreProvider),
  );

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

  /// Opens the pop-up; with an ask already out, the waiting page, and with
  /// the other phone's ask here, its confirm (`V3.20i`).
  static Future<void> show(BuildContext context) async {
    final state = await ProviderScope.containerOf(
      context,
      listen: false,
    ).read(deleteAskStoreProvider).load();
    if (!context.mounted) return;
    final theirs = state.theirs;
    if (state.mine != null) return V3DeleteAskWaitingPage.show(context);
    if (theirs != null) return V3DeleteAskConfirm.show(context, theirs);
    return V3Popup.show<void>(
      context: context,
      barrierLabel: 'Keep it all',
      builder: (_) => const V3DeleteEverythingSheet(),
    );
  }

  @override
  ConsumerState<V3DeleteEverythingSheet> createState() =>
      _V3DeleteEverythingSheetState();
}

class _V3DeleteEverythingSheetState
    extends ConsumerState<V3DeleteEverythingSheet> {
  bool _deleting = false;
  bool _openLink = false;
  bool _withPartner = false;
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
  // V3.20i: ask, and wait. Nothing is wiped here.
  Future<void> _askAndWait(NavigatorState nav) async {
    await widget.onAsk(ref);
    if (!mounted || !nav.mounted) return;
    nav.pop();
    unawaited(V3DeleteAskWaitingPage.show(nav.context));
  }

  Future<void> _delete() async {
    setState(() => _deleting = true);
    final nav = Navigator.of(context);
    if (_withPartner) return _askAndWait(nav);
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
    final partner = partnerNameOf(
      ref.watch(partnerProfileProvider).displayName,
    );
    _withPartner = ref.watch(deleteAskPartnerIdProvider).isNotEmpty;
    final lines = _withPartner
        ? [
            V3DeleteAskCopy.popupLine(
              partner.isEmpty ? 'Your partner' : partner,
            ),
            if (_openLink) V3DeleteEverythingSheet.openLinkLine,
          ]
        : [
            // V3.10d, plural since V3.11d: the Home photos named on both lines
            // (NO-FRAME wording, Ancy to confirm). Alone, nothing goes to
            // the other phone (V3.20i).
            'This wipes what Cove keeps on this phone: your records, the Home '
                'photos, documents and their files, mood entries with their photos and '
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
