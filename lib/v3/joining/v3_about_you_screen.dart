import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/home/home_controller.dart';
import '../../features/profile/edit_profile_dialog.dart'
    show profilePhotoUploaderProvider;
import '../../features/profile/user_profile_controller.dart';
import '../../sync/key_management/pairing_payload.dart';
import '../savings/v3_saving_detail_widgets.dart' show V3SavingBackButton;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../income/v3_income_pickers.dart' show V3IncomeUnderlineTextField;
import '../widgets/v3_widgets.dart';
import 'join_problem.dart' show kJoinNoConnection;
import 'v3_invite_screen.dart';
import 'v3_join_layout.dart' show V3JoinProblemLine;

/// The name every new home gets (change 41): the home is "Cove", never a
/// name anyone types.
const String kV3NewHomeName = 'Cove';

/// About you (692:47831, change 05; V3.20a): after the Welcome wheel's
/// start, each person sets their own name and photo, then the home is made
/// and Invite your partner opens. No step count, no partner name, no home
/// name, no number. Nothing is saved until Continue, so closing the app here
/// comes back to the Welcome wheel with the Google account kept.
///
/// The joiner's About you (692:47862, change 13; V3.20d) is this same page
/// with [joiningName] set: the eyebrow "Joining Saba", and Continue
/// saves the name and photo, then opens Home (the home was joined already).
class V3AboutYouScreen extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_about_you');
  static const ValueKey<String> backKey = ValueKey('v3_about_you_back');
  static const ValueKey<String> photoKey = ValueKey('v3_about_you_photo');
  static const ValueKey<String> nameKey = ValueKey('v3_about_you_name');
  static const ValueKey<String> initialLineKey = ValueKey(
    'v3_about_you_initial',
  );
  static const ValueKey<String> continueKey = ValueKey(
    'v3_about_you_continue',
  );
  static const ValueKey<String> problemKey = ValueKey('v3_about_you_problem');
  static const ValueKey<String> eyebrowKey = ValueKey('v3_about_you_eyebrow');

  /// Set on the joiner's phone: the inviter's name, or empty while it is
  /// unknown. Null on the inviter's sign-up.
  final String? joiningName;

  const V3AboutYouScreen({super.key, this.joiningName});

  bool get isJoining => joiningName != null;

  @override
  ConsumerState<V3AboutYouScreen> createState() => _V3AboutYouScreenState();
}

class _V3AboutYouScreenState extends ConsumerState<V3AboutYouScreen> {
  late final TextEditingController _name;
  final FocusNode _focus = FocusNode();
  String? _photo;
  bool _busy = false;
  String? _error;
  PairingPayload? _created;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(userProfileProvider);
    final google = ref.read(authProvider).value?.displayName ?? '';
    // Prefilled from Google; a name this person saved before wins.
    _name = TextEditingController(
      text: profile.hasCustomName ? profile.displayName : google,
    );
    // The circle starts empty unless they set a photo themselves before.
    _photo = profile.hasCustomAvatar ? profile.avatarUrl : null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _hasPhoto => _photo != null && _photo!.isNotEmpty;

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final url = await ref.read(profilePhotoUploaderProvider)(
        ref,
        ImageSource.gallery,
      );
      if (url != null && mounted) setState(() => _photo = url);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The photo did not upload. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _continue() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // The name and photo first, exactly as Edit profile saves them, so the
      // home's member row carries them and no home exists without a name.
      await ref
          .read(userProfileProvider.notifier)
          .saveProfile(
            displayName: name,
            avatarUrl: _photo,
            useInitials: !_hasPhoto,
          );
      if (widget.isJoining) {
        // The joiner is in the home already: Home opens.
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        return;
      }
      final payload = await ref
          .read(homeControllerProvider)
          .createHome(name: kV3NewHomeName);
      if (mounted) setState(() => _created = payload);
    } catch (_) {
      // NO-FRAME: the home could not be made; the Joining line.
      if (mounted) setState(() => _error = kJoinNoConnection);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final created = _created;
    if (created != null) {
      return V3InviteScreen(
        payload: created,
        onDone: () => Navigator.of(context).popUntil((r) => r.isFirst),
      );
    }
    final typed = _name.text.trim();
    final initial = V3AvatarPerson(name: typed).initial;
    final pad = MediaQuery.paddingOf(context);
    final hMargin = V3Scaffold.horizontalMarginFor(context);

    final photoRow = Row(
      children: [
        _PhotoCircle(
          key: V3AboutYouScreen.photoKey,
          person: V3AvatarPerson(name: typed, avatarUrl: _photo),
          label: _hasPhoto ? 'Change photo' : 'Add a photo',
          onTap: _busy ? null : () => unawaited(_pick()),
        ),
        const SizedBox(width: V3Space.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _busy ? null : () => unawaited(_pick()),
                  // NO-FRAME: "Change photo" once a photo is picked.
                  child: Text(
                    _hasPhoto ? 'Change photo' : 'Add a photo',
                    style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  ),
                ),
              ),
              if (!_hasPhoto && typed.isNotEmpty) ...[
                const SizedBox(height: V3Space.xs),
                Text(
                  'Or Cove shows your initial, $initial.',
                  key: V3AboutYouScreen.initialLineKey,
                  style: V3Text.small.copyWith(color: V3Colors.graphite),
                ),
              ],
            ],
          ),
        ),
      ],
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: V3SavingBackButton(
            key: V3AboutYouScreen.backKey,
            onTap: () {
              if (!_busy) Navigator.of(context).maybePop();
            },
          ),
        ),
        // The title sits where the frame has it; the "STEP 3 OF 3" line
        // above it is gone (steps are not counted now). The joiner's page
        // has "JOINING SABA" in that place (692:47862).
        if (widget.isJoining) ...[
          const SizedBox(height: V3Space.sm),
          Text(
            // NO-FRAME: "your partner" while the inviter is unknown.
            'Joining ${widget.joiningName!.trim().isEmpty ? 'your partner' : widget.joiningName!.trim()}'
                .toUpperCase(),
            key: V3AboutYouScreen.eyebrowKey,
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.inviteSmallGap),
        ] else
          const SizedBox(height: V3Space.xl),
        Semantics(
          header: true,
          child: Text(
            'About you',
            style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
          ),
        ),
        const SizedBox(height: V3Space.gridGap),
        Text(
          'Your partner sees your name and photo.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.xl),
        photoRow,
        const SizedBox(height: V3Space.xl),
        V3IncomeUnderlineTextField(
          fieldKey: V3AboutYouScreen.nameKey,
          capsLabel: 'YOUR NAME',
          semanticLabel: 'Your name',
          hintText: 'Your name',
          controller: _name,
          focusNode: _focus,
          onChanged: (_) => setState(() => _error = null),
          showEditIcon: false,
          ruleColor: V3Colors.line,
        ),
        if (_error != null) ...[
          const SizedBox(height: V3Space.md),
          V3JoinProblemLine(_error!, key: V3AboutYouScreen.problemKey),
        ],
        const Spacer(),
        const SizedBox(height: V3Space.lg),
        V3Button.primary(
          key: V3AboutYouScreen.continueKey,
          label: 'Continue',
          expand: true,
          onPressed: _busy || typed.isEmpty
              ? null
              : () => unawaited(_continue()),
        ),
      ],
    );

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        key: V3AboutYouScreen.pageKey,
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
                    pad.bottom + V3Space.xl,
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
}

/// The 88 photo circle: a hairline ring with the camera in the middle, or
/// the picked photo in grey. One button for the reader.
class _PhotoCircle extends StatelessWidget {
  final V3AvatarPerson person;
  final String label;
  final VoidCallback? onTap;

  const _PhotoCircle({
    super.key,
    required this.person,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final img = person.resolvedImage;
    const camera = Center(
      child: V3Icon(
        icon: V3IconKey.camera,
        // The camera's drawing fills about 22 of 28, as in the frame.
        size: V3Size.avatar,
        color: V3Colors.ink,
        excludeFromSemantics: true,
      ),
    );
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: V3Size.aboutYouPhoto,
          height: V3Size.aboutYouPhoto,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: V3Colors.line, width: V3Size.hairline),
          ),
          child: img == null
              ? camera
              : ColorFiltered(
                  colorFilter: kV3GrayscalePhotoFilter,
                  child: Image(
                    image: img,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => camera,
                  ),
                ),
        ),
      ),
    );
  }
}
