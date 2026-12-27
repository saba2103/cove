import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../add/v3_inline_mono_text.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../income/v3_income_pickers.dart'
    show V3IncomeActionRow, V3IncomeUnderlineTextField;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'account_data.dart';
import 'account_maths.dart';
import 'account_providers.dart';
import 'account_sheet_helpers.dart';
import '../pickers/v3_day_picker.dart';
import 'v3_account_pickers.dart';
import 'v3_accounts_and_cards_page.dart';
import '../view/partner_words.dart';

extension _FindAccountShellState on BuildContext {
  V3AccountSheetShellState? findAccountShellState() {
    V3AccountSheetShellState? found;
    void visitor(Element element) {
      if (found != null) return;
      if (element is StatefulElement &&
          element.state is V3AccountSheetShellState) {
        found = element.state as V3AccountSheetShellState;
        return;
      }
      element.visitChildren(visitor);
    }

    visitChildElements(visitor);
    return found;
  }
}

Widget _buildAccountModalBackdrop({
  required BuildContext dialogContext,
  required Widget sheet,
  required String scrimKeyName,
}) {
  return Stack(
    fit: StackFit.expand,
    children: [
      GestureDetector(
        key: ValueKey<String>(scrimKeyName),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final shellState = dialogContext.findAccountShellState();
          if (shellState != null) {
            shellState.requestClose();
          } else {
            Navigator.of(dialogContext).pop();
          }
        },
        child: const SizedBox.expand(),
      ),
      Align(alignment: Alignment.bottomCenter, child: sheet),
    ],
  );
}

({
  bool hasPartner,
  String partnerName,
  String viewerUserId,
  String partnerUserId,
})
_resolveAccountHouseholdContext(WidgetRef ref) {
  final header = ref.watch(v3HomeHeaderProvider);
  final hasPartner =
      ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
  final partnerProfile = ref.watch(partnerProfileProvider);
  final authUser = ref.watch(authProvider).value;
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);

  final headerPartner = header.partner?.name.trim() ?? '';
  final profilePartner = partnerProfile.displayName.trim();
  final partnerName = headerPartner.isNotEmpty
      ? headerPartner
      : (profilePartner.isNotEmpty ? profilePartner : kYourPartner);

  final viewerUserId =
      header.currentUserId ?? authUser?.id ?? homeCreatorId ?? 'local_user';
  final rawPartnerId = header.partnerUserId ?? partnerProfile.userId;
  final partnerUserId = (rawPartnerId != null && rawPartnerId.trim().isNotEmpty)
      ? rawPartnerId.trim()
      : 'partner_user';

  return (
    hasPartner: hasPartner,
    partnerName: partnerName,
    viewerUserId: viewerUserId,
    partnerUserId: partnerUserId,
  );
}

/// Internal completion payload returned when [V3AccountSheet] saves a new
/// account or card.
@immutable
class V3AccountAddCompletion {
  final AccountMutationResult mutation;
  final AccountKind kind;
  final String nickname;
  final String last4;

  const V3AccountAddCompletion({
    required this.mutation,
    required this.kind,
    required this.nickname,
    required this.last4,
  });

  String get accountId => mutation.accountId;
}

// =============================================================================
// ENTRY POINTS (`V3.5b` item 4 — do NOT add anything to the `+` picker)
// =============================================================================

/// Opens the Cove v3 **Add account** sheet (`V3.5b` items 2–4).
///
/// - Defaults to [AccountKind.bank] unless [kind] is specified.
/// - Do **not** add Accounts or Cards to the `+` picker (`Spend / Saving /
///   Plan / To-do`); chip rows (`+ Add account`) and the Accounts and cards
///   pages (`V3.5e`) call [openAddAccount] directly.
/// - When saving a card whose nickname matches unlinked card EMIs, presents
///   [V3EmiLinkOfferSheet] (`"Link N EMIs to <Card>?"` -> `"Link them"` /
///   `"Not now"`) immediately after the Add sheet closes (`V3.5b` item 3).
/// - Resolves to the created `accountId` when saved, or `null` when dismissed.
Future<String?> openAddAccount(
  BuildContext context, {
  AccountKind? kind,
  V3AddAccountDraft? initialDraft,
  V3ToastHostState? toastHost,
  bool openPageOnSave = false,
}) async {
  final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
  final container = ProviderScope.containerOf(context, listen: false);

  // V3.16g (entry 53): with no kind given, the + asks "A card / An account"
  // first (prototype `PK.addwhat`).
  final resolvedKind = kind ?? await pickAddAccountKind(context);
  if (resolvedKind == null || !context.mounted) return null;

  final completion = await V3Sheet.show<V3AccountAddCompletion>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Close add account',
    builder: (dialogContext) => _buildAccountModalBackdrop(
      dialogContext: dialogContext,
      scrimKeyName: 'v3_add_account_scrim',
      sheet: V3AccountSheet(
        initialKind: resolvedKind,
        initialDraft: initialDraft,
        toastHost: resolvedHost,
        onAddCompleted: (res) => Navigator.of(dialogContext).pop(res),
      ),
    ),
  );

  if (completion == null) {
    return null;
  }

  void openCreatedAccountPage() {
    if (!context.mounted) return;
    unawaited(
      openAccountPage(
        context,
        completion.accountId,
        fallbackKind: completion.kind,
      ),
    );
  }

  final offer = completion.mutation.emiLinkOffer;
  if (offer != null && offer.count > 0 && context.mounted) {
    final picked = await V3EmiLinkOfferSheet.show(
      context: context,
      offer: offer,
    );
    if (picked != null && picked.isNotEmpty) {
      final batch = await container
          .read(accountsControllerProvider)
          .acceptEmiLinkOffer(
            cardAccountId: completion.accountId,
            subscriptionIds: picked,
          );
      showV3AccountToast(
        context: context.mounted ? context : null,
        toastHost: resolvedHost,
        message: formatEmiLinkOfferToastMessage(
          count: batch.count,
          cardNickname: completion.nickname,
        ),
        onUndo: () => unawaited(batch.undo()),
        onMessageTap: openPageOnSave ? null : openCreatedAccountPage,
      );
      if (openPageOnSave && context.mounted) {
        await openAccountPage(
          context,
          completion.accountId,
          fallbackKind: completion.kind,
        );
      }
      return completion.accountId;
    }
  }

  showV3AccountToast(
    context: context.mounted ? context : null,
    toastHost: resolvedHost,
    message: formatAccountAddedToastMessage(
      nickname: completion.nickname,
      last4: completion.last4,
    ),
    onUndo: () => unawaited(completion.mutation.undo()),
    onMessageTap: openPageOnSave ? null : openCreatedAccountPage,
  );

  if (openPageOnSave && context.mounted) {
    await openAccountPage(
      context,
      completion.accountId,
      fallbackKind: completion.kind,
    );
  }

  return completion.accountId;
}

/// Opens the Cove v3 **Edit account / Edit card** sheet for [id] (`V3.5b`
/// items 2 & 4).
///
/// Resolves to `true` when changes are saved, tracking is stopped or resumed,
/// or the account is deleted; `false` when dismissed or not found.
Future<bool> openEditAccount(
  BuildContext context,
  String id, {
  V3ToastHostState? toastHost,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);

  LocalAccount? target = container.read(v3RawAccountByIdProvider(id));
  if (target == null) {
    final streamAccounts = container.read(activeHomeAccountsProvider).value;
    if (streamAccounts != null) {
      for (final acc in streamAccounts) {
        if (acc.id == id) {
          target = acc;
          break;
        }
      }
    }
  }
  if (target == null) {
    try {
      final db = container.read(appDatabaseProvider);
      target = await db.getAccountById(id);
    } catch (_) {
      // Isolated provider-override fixtures without an open SQLite database
      // resolve through `v3RawAccountByIdProvider`.
    }
  }

  if (target == null || !context.mounted) {
    return false;
  }

  return V3AccountSheet.showEdit(
    context: context,
    account: target,
    toastHost: resolvedHost,
  );
}

// =============================================================================
// ADD & EDIT ACCOUNT / CARD SHEET (`V3.5b` item 2)
// =============================================================================

/// Cove v3 **Add / Edit account & card** bottom sheet (`V3.5b` item 2, built
/// from the `V3.2c` / `V3.4d` / `V3.4h` sheet pattern; no dedicated Figma frame):
///
/// - **Add** (V3.16g, Figma `692:32584` / `692:32663`): "Add a card" or
///   "Add an account" (the kind is picked before it opens; "New card" /
///   "New account" at the top right), the line, NICKNAME (BANK for an
///   account), LAST 4 (strictly 4 digits; longer is refused, never cut), WHOSE,
///   for a card Statement on and Pay by, for an account Top up reminder on
///   (kept, no frame), then **Add card** / **Add account**.
/// - **Edit** (`692:32715` / `692:32767`): "Edit card" / "Edit account", the
///   fields filled in, Save changes, an account's **Stop tracking this
///   account** link (a card has none), and Delete this card / account
///   following the `V3.5a` link-count rules with Rule 6 confirmation and a
///   `3.2 s` Undo toast.
class V3AccountSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>('v3_account_sheet');
  static const ValueKey<String> titleKey = ValueKey<String>(
    'v3_account_sheet_title',
  );
  static const ValueKey<String> subtitleKey = ValueKey<String>(
    'v3_account_sheet_subtitle',
  );
  static const ValueKey<String> editKindCapsKey = ValueKey<String>(
    'v3_account_sheet_edit_kind_caps',
  );
  static const ValueKey<String> nicknameInputKey = ValueKey<String>(
    'v3_account_nickname_input',
  );
  static const ValueKey<String> nicknameErrorKey = ValueKey<String>(
    'v3_account_nickname_error',
  );
  static const ValueKey<String> last4InputKey = ValueKey<String>(
    'v3_account_last4_input',
  );
  static const ValueKey<String> last4ErrorKey = ValueKey<String>(
    'v3_account_last4_error',
  );
  static const ValueKey<String> statementDayRowKey = ValueKey<String>(
    'v3_account_statement_day_row',
  );
  static const ValueKey<String> dueDayRowKey = ValueKey<String>(
    'v3_account_due_day_row',
  );
  static const ValueKey<String> topUpDayRowKey = ValueKey<String>(
    'v3_account_top_up_day_row',
  );
  static const ValueKey<String> scheduleNoteKey = ValueKey<String>(
    'v3_account_schedule_note',
  );
  static const ValueKey<String> saveButtonKey = ValueKey<String>(
    'v3_account_save_button',
  );
  static const ValueKey<String> stopTrackingButtonKey = ValueKey<String>(
    'v3_account_stop_tracking_button',
  );
  static const ValueKey<String> deleteButtonKey = ValueKey<String>(
    'v3_account_delete_button',
  );
  static const ValueKey<String> addKindStepKey = ValueKey<String>(
    'v3_account_add_kind_step',
  );

  static ValueKey<String> whoseChipKey(V3AccountWhose whose) =>
      ValueKey<String>('v3_account_whose_${whose.name}');

  /// V3.21r: a bank account's TYPE chip (Savings, Salary, Current).
  static ValueKey<String> typeChipKey(AccountType type) =>
      ValueKey<String>('v3_account_type_${type.wireValue}');
  static const ValueKey<String> noteInputKey = ValueKey<String>(
    'v3_account_note_input',
  );

  final AccountKind initialKind;
  final V3AddAccountDraft? initialDraft;
  final LocalAccount? existingAccount;
  final V3ToastHostState? toastHost;
  final ValueChanged<V3AccountAddCompletion?>? onAddCompleted;
  final ValueChanged<bool>? onEditCompleted;

  /// V3.14e: Edit card / Edit account inside the card's or account's item
  /// sheet (change 44): no big title and no bottom Save; the sheet's bar
  /// saves, and Save, Stop tracking and Delete land through [form].
  final V3ItemForm? form;

  const V3AccountSheet({
    super.key,
    this.initialKind = AccountKind.bank,
    this.initialDraft,
    this.existingAccount,
    this.toastHost,
    this.onAddCompleted,
    this.onEditCompleted,
    this.form,
  });

  bool get isEdit => existingAccount != null;

  static Future<bool> showEdit({
    required BuildContext context,
    required LocalAccount account,
    V3ToastHostState? toastHost,
  }) async {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Close edit account',
      builder: (dialogContext) => _buildAccountModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_edit_account_scrim',
        sheet: V3AccountSheet(
          existingAccount: account,
          toastHost: resolvedHost,
          onEditCompleted: (changed) =>
              Navigator.of(dialogContext).pop(changed),
        ),
      ),
    );
    return result == true;
  }

  @override
  ConsumerState<V3AccountSheet> createState() => _V3AccountSheetState();
}

class _V3AccountSheetState extends ConsumerState<V3AccountSheet> {
  late AccountKind _kind;
  late V3AccountWhose _whose;
  late int _statementDay;
  int? _dueDay;
  late int _topUpDay;
  AccountType? _accountType;

  bool _nicknameTouched = false;
  bool _last4Touched = false;
  bool _submitAttempted = false;
  bool _busy = false;

  late final TextEditingController _nicknameController;
  late final TextEditingController _last4Controller;
  late final TextEditingController _noteController;
  late final FocusNode _noteFocusNode;
  late final FocusNode _nicknameFocusNode;
  late final FocusNode _last4FocusNode;

  // Baseline snapshots captured at open time for `hasUnsavedInput` (`Rule 6`).
  late String _initialNicknameSnap;
  late String _initialLast4Snap;
  late V3AccountWhose _initialWhoseSnap;
  late int _initialStatementDaySnap;
  int? _initialDueDaySnap;
  late int _initialTopUpDaySnap;
  AccountType? _initialAccountTypeSnap;
  late String _initialNoteSnap;

  @override
  void initState() {
    super.initState();
    _nicknameController = TextEditingController();
    _last4Controller = TextEditingController();
    _noteController = TextEditingController();
    _noteFocusNode = FocusNode();
    _applyInitialState();
    _nicknameFocusNode = FocusNode()
      ..addListener(() {
        if (!mounted) return;
        if (!_nicknameFocusNode.hasFocus &&
            _nicknameController.text.isNotEmpty) {
          _nicknameTouched = true;
        }
        setState(() {});
      });
    _last4FocusNode = FocusNode()
      ..addListener(() {
        if (!mounted) return;
        if (!_last4FocusNode.hasFocus && _last4Controller.text.isNotEmpty) {
          _last4Touched = true;
        }
        setState(() {});
      });
  }

  @override
  void didUpdateWidget(covariant V3AccountSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.existingAccount?.id != widget.existingAccount?.id ||
        oldWidget.initialKind != widget.initialKind ||
        oldWidget.initialDraft != widget.initialDraft) {
      _applyInitialState();
    }
  }

  void _applyInitialState() {
    final existing = widget.existingAccount;
    final draft = widget.initialDraft;

    if (existing != null) {
      _kind = AccountKind.tryFromWire(existing.kind) ?? AccountKind.bank;
      final household = _resolveAccountHouseholdContext(ref);
      final ownerTrimmed = existing.ownerUserId.trim();
      final isPartner =
          household.hasPartner &&
          ownerTrimmed.isNotEmpty &&
          (ownerTrimmed == household.partnerUserId ||
              (ownerTrimmed != household.viewerUserId &&
                  ownerTrimmed != 'local_user'));
      _whose = household.hasPartner && existing.isJoint == true
          ? V3AccountWhose.joint
          : (isPartner ? V3AccountWhose.partner : V3AccountWhose.you);
      _accountType = AccountType.tryFromWire(existing.accountType);
      _noteController.text = existing.accountNote ?? '';
      _statementDay = (existing.statementDay ?? kDefaultNewCardStatementDay)
          .clamp(0, 31);
      _dueDay = existing.dueDay;
      _topUpDay = existing.topUpDay.clamp(1, 31);
      _nicknameController.text = existing.nickname;
      _last4Controller.text = existing.last4;
    } else {
      _kind = widget.initialKind;
      _whose = draft?.whose ?? V3AccountWhose.you;
      _statementDay = (draft?.statementDay ?? kDefaultNewCardStatementDay)
          .clamp(0, 31);
      _dueDay = draft?.dueDay;
      _topUpDay = (draft?.topUpDay ?? kDefaultBankTopUpDay).clamp(1, 31);
      _nicknameController.text = draft?.nickname ?? '';
      _last4Controller.text = draft?.last4 ?? '';
      // The Add account frame picks Savings to start with.
      _accountType = draft?.accountType ?? AccountType.savings;
      _noteController.text = '';
    }

    _nicknameTouched = false;
    _last4Touched = false;
    _submitAttempted = false;

    _initialNicknameSnap = _nicknameController.text.trim();
    _initialLast4Snap = _last4Controller.text.trim();
    _initialWhoseSnap = _whose;
    _initialStatementDaySnap = _statementDay;
    _initialDueDaySnap = _dueDay;
    _initialTopUpDaySnap = _topUpDay;
    _initialAccountTypeSnap = _accountType;
    _initialNoteSnap = _noteController.text.trim();
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _last4Controller.dispose();
    _noteController.dispose();
    _noteFocusNode.dispose();
    _nicknameFocusNode.dispose();
    _last4FocusNode.dispose();
    super.dispose();
  }

  V3AccountWhose _effectiveWhose(bool hasPartner) {
    if (!hasPartner) return V3AccountWhose.you;
    // Cards are never joint (no frame draws it).
    if (_kind == AccountKind.card && _whose == V3AccountWhose.joint) {
      return V3AccountWhose.you;
    }
    return _whose;
  }

  bool _computeHasUnsavedInput(bool hasPartner) {
    if (_nicknameController.text.trim() != _initialNicknameSnap) return true;
    if (_last4Controller.text.trim() != _initialLast4Snap) return true;
    final initWhose = hasPartner ? _initialWhoseSnap : V3AccountWhose.you;
    if (_effectiveWhose(hasPartner) != initWhose) return true;
    if (_statementDay != _initialStatementDaySnap) return true;
    if (_dueDay != _initialDueDaySnap) return true;
    if (_topUpDay != _initialTopUpDaySnap) return true;
    if (_kind == AccountKind.bank) {
      if (_accountType != _initialAccountTypeSnap) return true;
      if (_noteController.text.trim() != _initialNoteSnap) return true;
    }
    return false;
  }

  void _closeAdd([V3AccountAddCompletion? completion]) {
    if (widget.onAddCompleted != null) {
      widget.onAddCompleted!(completion);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(completion?.accountId);
    }
  }

  /// Ends an edit: inside the item sheet a delete closes the sheet (its
  /// toast shows on the page below) and anything else lands on the view.
  /// Returns the toast host to use.
  V3ToastHostState? _finishEdit({bool deleted = false}) {
    final form = widget.form;
    if (form != null) {
      final host = deleted ? form.pageToastHost : form.toastHost;
      if (deleted) {
        form.closeSheet();
      } else {
        form.saved();
      }
      return host;
    }
    final host = widget.toastHost ?? V3ToastHost.maybeOf(context);
    _closeEdit(true);
    return host;
  }

  void _closeEdit(bool changed) {
    if (widget.onEditCompleted != null) {
      widget.onEditCompleted!(changed);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(changed);
    }
  }

  Future<void> _openStatementDayPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showV3DayOfMonthPicker(
      context,
      day: _statementDay == kCardStatementLastDay ? 31 : _statementDay,
      lastDay: _statementDay == kCardStatementLastDay,
      today: today,
    );
    if (!mounted || picked == null || picked.cleared) return;
    setState(
      () => _statementDay = picked.lastDay
          ? kCardStatementLastDay
          : picked.day.clamp(1, 31),
    );
  }

  Future<void> _openDueDayPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final defaultPreviewSchedule = computeCardNextStatement(
      statementDay: _statementDay,
      today: today,
    );
    final initialDay = _dueDay ?? defaultPreviewSchedule.payByDate.day;
    final picked = await showV3DayOfMonthPicker(
      context,
      day: initialDay == kCardStatementLastDay ? 31 : initialDay,
      lastDay: _dueDay == kCardStatementLastDay,
      today: today,
      allowClear: _dueDay != null,
    );
    if (!mounted || picked == null) return;
    setState(() {
      _dueDay = picked.cleared
          ? null
          : picked.lastDay
          ? kCardStatementLastDay
          : picked.day.clamp(1, 31);
    });
  }

  Future<void> _openTopUpDayPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showV3DayOfMonthPicker(
      context,
      day: _topUpDay,
      today: today,
      allowLastDay: false,
    );
    if (!mounted || picked == null || picked.cleared) return;
    setState(() => _topUpDay = picked.day.clamp(1, 31));
  }

  Future<void> _handleSave({
    required AccountFormValidation validation,
    required String ownerUserId,
    required bool isJoint,
    required DateTime now,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!validation.isValid) {
      setState(() => _submitAttempted = true);
      return;
    }
    if (_busy) return;

    setState(() => _busy = true);
    try {
      final controller = ref.read(accountsControllerProvider);
      if (widget.isEdit) {
        final existing = widget.existingAccount!;
        final result = await controller.editAccount(
          id: existing.id,
          nickname: validation.cleanNickname,
          last4: validation.last4Eval.trimmed,
          ownerUserId: ownerUserId,
          statementDay: _kind == AccountKind.card ? _statementDay : null,
          dueDay: _kind == AccountKind.card ? _dueDay : null,
          clearDueDay: _kind == AccountKind.card && _dueDay == null,
          topUpDay: _kind == AccountKind.bank ? _topUpDay : null,
          // V3.21r: Type, Note and Joint are a bank account's only.
          accountType: _kind == AccountKind.bank ? _accountType : null,
          accountNote: _kind == AccountKind.bank ? _noteController.text : null,
          // Untouched (never joint) stays null rather than false.
          isJoint:
              _kind == AccountKind.bank && (isJoint || existing.isJoint == true)
              ? isJoint
              : null,
          nowOverride: now,
        );
        if (!mounted) return;
        final embedded = widget.form != null;
        final host = _finishEdit();
        showV3AccountToast(
          context: mounted ? context : null,
          toastHost: host,
          // V3.14e: Save lands on the view with "Saved changes" (44).
          message: embedded ? 'Saved changes' : kAccountEditedToastMessage,
          onUndo: () => unawaited(result.undo()),
        );
      } else {
        final result = await controller.addAccount(
          kind: _kind,
          nickname: validation.cleanNickname,
          last4: validation.last4Eval.trimmed,
          ownerUserId: ownerUserId,
          statementDay: _kind == AccountKind.card ? _statementDay : null,
          dueDay: _kind == AccountKind.card ? _dueDay : null,
          topUpDay: _kind == AccountKind.bank
              ? _topUpDay
              : kDefaultBankTopUpDay,
          accountType: _kind == AccountKind.bank ? _accountType : null,
          isJoint: _kind == AccountKind.bank && isJoint ? true : null,
          nowOverride: now,
        );
        if (!mounted) return;
        final completion = V3AccountAddCompletion(
          mutation: result,
          kind: _kind,
          nickname: validation.cleanNickname,
          last4: validation.last4Eval.trimmed,
        );
        if (widget.onAddCompleted != null) {
          widget.onAddCompleted!(completion);
        } else {
          final host = widget.toastHost ?? V3ToastHost.maybeOf(context);
          final rootContext = Navigator.of(context).context;
          final container = ProviderScope.containerOf(context, listen: false);
          _closeAdd(completion);
          final offer = result.emiLinkOffer;
          if (offer != null && offer.count > 0 && rootContext.mounted) {
            final picked = await V3EmiLinkOfferSheet.show(
              context: rootContext,
              offer: offer,
            );
            if (picked != null && picked.isNotEmpty) {
              final batch = await container
                  .read(accountsControllerProvider)
                  .acceptEmiLinkOffer(
                    cardAccountId: result.accountId,
                    subscriptionIds: picked,
                  );
              showV3AccountToast(
                context: rootContext.mounted ? rootContext : null,
                toastHost: host,
                message: formatEmiLinkOfferToastMessage(
                  count: batch.count,
                  cardNickname: validation.cleanNickname,
                ),
                onUndo: () => unawaited(batch.undo()),
              );
              return;
            }
          }
          showV3AccountToast(
            context: rootContext.mounted ? rootContext : null,
            toastHost: host,
            message: formatAccountAddedToastMessage(
              nickname: validation.cleanNickname,
              last4: validation.last4Eval.trimmed,
            ),
            onUndo: () => unawaited(result.undo()),
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _handleStopOrResumeTracking({required DateTime now}) async {
    final existing = widget.existingAccount;
    if (_busy || existing == null) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final displayLabel = formatAccountDisplayLabel(
      nickname: existing.nickname,
      last4: existing.last4,
    );
    final controller = ref.read(accountsControllerProvider);

    if (existing.closedAt != null) {
      setState(() => _busy = true);
      try {
        final result = await controller.resumeTrackingAccount(
          id: existing.id,
          nowOverride: now,
        );
        if (!mounted) return;
        final host = _finishEdit();
        showV3AccountToast(
          context: mounted ? context : null,
          toastHost: host,
          message: formatAccountResumedToastMessage(existing),
          onUndo: () => unawaited(result.undo()),
        );
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    final confirmed = await V3StopTrackingAccountConfirmSheet.show(
      context: context,
      displayLabel: displayLabel,
    );
    if (!mounted || !confirmed) return;

    setState(() => _busy = true);
    try {
      final result = await controller.stopTrackingAccount(
        id: existing.id,
        nowOverride: now,
      );
      if (!mounted) return;
      final host = _finishEdit();
      showV3AccountToast(
        context: mounted ? context : null,
        toastHost: host,
        message: formatAccountStoppedToastMessage(existing),
        onUndo: () => unawaited(result.undo()),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleDelete({required DateTime now}) async {
    final existing = widget.existingAccount;
    if (_busy || existing == null) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final displayLabel = formatAccountDisplayLabel(
      nickname: existing.nickname,
      last4: existing.last4,
    );
    final controller = ref.read(accountsControllerProvider);

    // Check links first so the user gets the right sheet (`V3.5a` item 3:
    // delete only when nothing links to it, otherwise offer stop tracking).
    AccountLinkCounts linkCounts;
    try {
      linkCounts = await controller.getAccountLinkCounts(existing.id);
    } catch (_) {
      final entry = ref.read(v3AccountByIdProvider(existing.id));
      linkCounts = entry?.linkCounts ?? AccountLinkCounts.zero;
    }
    if (!mounted) return;

    if (linkCounts.hasLinks) {
      final stopInstead = await V3CannotDeleteAccountSheet.show(
        context: context,
        displayLabel: displayLabel,
        linkCounts: linkCounts,
      );
      if (!mounted || !stopInstead) return;

      setState(() => _busy = true);
      try {
        final deleteOutcome = await controller.deleteAccount(
          id: existing.id,
          nowOverride: now,
        );
        final stopResult = deleteOutcome.shouldOfferStopTracking
            ? await deleteOutcome.stopTrackingInstead(nowOverride: now)
            : await controller.stopTrackingAccount(
                id: existing.id,
                nowOverride: now,
              );
        if (!mounted) return;
        final host = _finishEdit();
        showV3AccountToast(
          context: mounted ? context : null,
          toastHost: host,
          message: formatAccountStoppedToastMessage(existing),
          onUndo: () => unawaited(stopResult.undo()),
        );
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    final confirmedDelete = await V3DeleteAccountConfirmSheet.show(
      context: context,
      displayLabel: displayLabel,
      isCard: _kind == AccountKind.card,
    );
    if (!mounted || !confirmedDelete) return;

    setState(() => _busy = true);
    try {
      final deleteResult = await controller.deleteAccount(
        id: existing.id,
        nowOverride: now,
      );
      if (!mounted) return;

      if (deleteResult.shouldOfferStopTracking) {
        setState(() => _busy = false);
        final stopInstead = await V3CannotDeleteAccountSheet.show(
          context: context,
          displayLabel: displayLabel,
          linkCounts: deleteResult.linkCounts,
        );
        if (!mounted || !stopInstead) return;
        setState(() => _busy = true);
        final stopResult = await deleteResult.stopTrackingInstead(
          nowOverride: now,
        );
        if (!mounted) return;
        final host = _finishEdit();
        showV3AccountToast(
          context: mounted ? context : null,
          toastHost: host,
          message: formatAccountStoppedToastMessage(existing),
          onUndo: () => unawaited(stopResult.undo()),
        );
        return;
      }

      final host = _finishEdit(deleted: true);
      showV3AccountToast(
        context: mounted ? context : null,
        toastHost: host,
        message: formatAccountDeletedToastMessage(existing),
        onUndo: () => unawaited(deleteResult.undo()),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final today = resolveCommitmentToday(now, timeZoneOffset: tzOffset);
    final household = _resolveAccountHouseholdContext(ref);

    final validation = evaluateAccountForm(
      kind: _kind,
      rawNickname: _nicknameController.text,
      rawLast4: _last4Controller.text,
      statementDay: _statementDay,
      dueDay: _dueDay,
      topUpDay: _topUpDay,
    );

    final showNicknameError =
        validation.nicknameError != null &&
        (_submitAttempted ||
            (_nicknameTouched && !_nicknameFocusNode.hasFocus));
    final showLast4Error =
        validation.last4Eval.errorText != null &&
        (validation.last4Eval.showImmediately ||
            _submitAttempted ||
            (_last4Touched && !_last4FocusNode.hasFocus));

    final effectiveWhose = _effectiveWhose(household.hasPartner);
    final isJoint = effectiveWhose == V3AccountWhose.joint;
    // A joint account keeps one owner for reminders (V3.21q): the one it
    // already has, or the person adding it.
    final existingOwner = widget.existingAccount?.ownerUserId.trim() ?? '';
    final ownerUserId = effectiveWhose == V3AccountWhose.partner
        ? household.partnerUserId
        : (isJoint && existingOwner.isNotEmpty
              ? existingOwner
              : household.viewerUserId);

    final hasUnsavedInput = _computeHasUnsavedInput(household.hasPartner);
    final isCard = _kind == AccountKind.card;
    final sheetTitle = widget.isEdit
        ? (isCard ? 'Edit card' : 'Edit account')
        : (isCard ? 'Add a card' : 'Add an account');
    final saveLabel = widget.isEdit
        ? 'Save changes'
        : (isCard ? 'Add card' : 'Add account');
    final deleteLabel = isCard ? 'Delete this card' : 'Delete this account';

    final scheduleNote = formatAccountSheetScheduleNote(
      kind: _kind,
      statementDay: _statementDay,
      dueDay: _dueDay,
      topUpDay: _topUpDay,
      today: today,
    );

    final Widget topTrailing = widget.isEdit
        ? Text(
            isCard ? 'CARD' : 'BANK ACCOUNT',
            key: V3AccountSheet.editKindCapsKey,
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          )
        // V3.16g (692:32584, 692:32663): the kind is picked before the
        // sheet opens; the top right says which.
        : Text(
            isCard ? 'New card' : 'New account',
            key: V3AccountSheet.addKindStepKey,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          );

    final embedded = widget.form;
    final canSave = !_busy && validation.isValid;
    void save() => _handleSave(
      validation: validation,
      ownerUserId: ownerUserId,
      isJoint: isJoint,
      now: now,
    );
    if (embedded != null) {
      embedded.isChanged = () => hasUnsavedInput;
      embedded.setSave(canSave ? save : null);
    }

    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (embedded == null) ...[
          const SizedBox(height: V3Space.xs),
          Semantics(
            header: true,
            child: Text(
              sheetTitle,
              key: V3AccountSheet.titleKey,
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.xs),
        ],
        V3InlineMonoText(
          key: V3AccountSheet.subtitleKey,
          text: 'Nickname and last 4 only. Cove never connects to your bank.',
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.secondary.copyWith(
            fontFamily: V3Text.monoFamily,
            fontWeight: FontWeight.w400,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: V3Colors.graphite,
          ),
        ),
        const SizedBox(height: V3Space.cardPadding),

        // 1. NICKNAME
        V3IncomeUnderlineTextField(
          fieldKey: V3AccountSheet.nicknameInputKey,
          capsLabel: isCard ? 'NICKNAME' : 'BANK',
          semanticLabel: isCard ? 'Nickname' : 'Bank',
          hintText: accountNicknameHintForKind(_kind),
          controller: _nicknameController,
          focusNode: _nicknameFocusNode,
          onChanged: (_) => setState(() {
            if (_nicknameController.text.isNotEmpty) {
              _nicknameTouched = true;
            }
          }),
        ),
        if (showNicknameError) ...[
          const SizedBox(height: V3Space.xs),
          Text(
            validation.nicknameError!,
            key: V3AccountSheet.nicknameErrorKey,
            style: V3Text.small.copyWith(color: V3Colors.burnt),
          ),
        ],
        const SizedBox(height: V3Space.cardPadding),

        // 2. LAST 4 DIGITS
        V3AccountLast4Field(
          fieldKey: V3AccountSheet.last4InputKey,
          capsLabel: 'LAST 4',
          hintText: accountLast4HintForKind(_kind),
          hasError: showLast4Error,
          controller: _last4Controller,
          focusNode: _last4FocusNode,
          onChanged: (_) => setState(() {
            if (_last4Controller.text.isNotEmpty) {
              _last4Touched = true;
            }
          }),
        ),
        if (showLast4Error) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3AccountSheet.last4ErrorKey,
            text: validation.last4Eval.errorText!,
            proseStyle: V3Text.small.copyWith(color: V3Colors.burnt),
            monoStyle: V3Text.small.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.burnt,
            ),
          ),
        ],
        // V3.21r (1133:* "Add an account" / "Edit account"): a bank
        // account's TYPE chips under LAST 4, then in Edit its NOTE.
        if (!isCard) ...[
          const SizedBox(height: V3Space.cardPadding),
          Text(
            'TYPE',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xs),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: V3Space.xs,
            children: [
              for (final type in AccountType.values)
                V3Chip(
                  key: V3AccountSheet.typeChipKey(type),
                  label: accountTypeChipLabel(type),
                  selected: _accountType == type,
                  onSelected: (_) => setState(() => _accountType = type),
                ),
            ],
          ),
          if (widget.isEdit) ...[
            const SizedBox(height: V3Space.cardPadding),
            V3IncomeUnderlineTextField(
              fieldKey: V3AccountSheet.noteInputKey,
              capsLabel: 'NOTE',
              semanticLabel: 'Note',
              hintText: 'For the home',
              controller: _noteController,
              focusNode: _noteFocusNode,
              maxLength: kAccountNoteMax,
              // V3.21y: a 40-character Note wraps instead of clipping.
              multiline: true,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ],
        const SizedBox(height: V3Space.gridGap),

        // 3. Kind-specific schedule rows (`Statement day` + optional `Payment due day`
        //    for cards; `Top up reminder on` for bank accounts)
        if (isCard) ...[
          V3IncomeActionRow(
            rowKey: V3AccountSheet.statementDayRowKey,
            label: 'Statement on',
            valueText: formatCardStatementOnValue(_statementDay),
            showTopBorder: true,
            onTap: () => _openStatementDayPicker(today),
          ),
          V3IncomeActionRow(
            rowKey: V3AccountSheet.dueDayRowKey,
            label: 'Pay by',
            valueText: _dueDay == null
                ? 'Optional'
                : formatCardPayByValue(
                    statementDay: _statementDay,
                    dueDay: _dueDay!,
                  ),
            isPlaceholder: _dueDay == null,
            showTopBorder: true,
            onTap: () => _openDueDayPicker(today),
          ),
        ] else ...[
          V3IncomeActionRow(
            rowKey: V3AccountSheet.topUpDayRowKey,
            label: 'Top up reminder on',
            valueText: formatAccountEveryMonthDayValue(_topUpDay),
            showTopBorder: true,
            onTap: () => _openTopUpDayPicker(today),
          ),
        ],
        const SizedBox(height: V3Space.xs),
        V3InlineMonoText(
          key: V3AccountSheet.scheduleNoteKey,
          text: scheduleNote,
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.small.copyWith(
            fontFamily: V3Text.monoFamily,
            fontWeight: FontWeight.w400,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: V3Colors.graphite,
          ),
        ),
        const SizedBox(height: V3Space.md),

        // 4. WHOSE after the schedule rows (V3.16g, 692:32584 / 692:32663)
        Text(
          'WHOSE',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.xs),
        if (isCard)
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              V3Chip(
                key: V3AccountSheet.whoseChipKey(V3AccountWhose.you),
                label: 'You',
                selected: effectiveWhose == V3AccountWhose.you,
                onSelected: (_) => setState(() => _whose = V3AccountWhose.you),
              ),
              if (household.hasPartner)
                V3Chip(
                  key: V3AccountSheet.whoseChipKey(V3AccountWhose.partner),
                  label: household.partnerName,
                  selected: effectiveWhose == V3AccountWhose.partner,
                  onSelected: (_) =>
                      setState(() => _whose = V3AccountWhose.partner),
                ),
            ],
          )
        else
          _BankWhoseChips(
            selected: effectiveWhose,
            hasPartner: household.hasPartner,
            partnerName: household.partnerName,
            onSelected: (whose) => setState(() => _whose = whose),
          ),
        const SizedBox(height: V3Space.md),

        // 5. Primary CTA + Edit stop-tracking / delete actions (inside
        //    the item sheet the bar's Save replaces the button, 44)
        if (embedded == null)
          V3Button.primary(
            key: V3AccountSheet.saveButtonKey,
            label: saveLabel,
            expand: true,
            onPressed: canSave ? save : null,
          ),
        if (widget.isEdit) ...[
          if (embedded == null) const SizedBox(height: V3Space.sm),
          if (!isCard && widget.existingAccount!.closedAt == null)
            V3ConfirmLink(
              buttonKey: V3AccountSheet.stopTrackingButtonKey,
              label: 'Stop tracking this account',
              onPressed: _busy
                  ? null
                  : () => _handleStopOrResumeTracking(now: now),
            ),
          V3DeleteLink(
            buttonKey: V3AccountSheet.deleteButtonKey,
            label: deleteLabel,
            onPressed: _busy ? null : () => _handleDelete(now: now),
          ),
        ],
      ],
    );

    if (embedded != null) {
      return KeyedSubtree(
        key: V3AccountSheet.sheetKey,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            V3Space.pageMargin,
            0,
            V3Space.pageMargin,
            V3Space.pageMargin,
          ),
          child: column,
        ),
      );
    }

    return V3AccountSheetShell(
      key: V3AccountSheet.sheetKey,
      kind: _kind,
      topTrailing: topTrailing,
      hasUnsavedInput: hasUnsavedInput,
      onCloseConfirmed: () {
        if (widget.isEdit) {
          _closeEdit(false);
        } else {
          _closeAdd(null);
        }
      },
      child: column,
    );
  }
}

/// V3.21r (1133:* "Add an account" / "Edit account"): a bank account's
/// WHOSE chips, each with its photo: You, the partner and **Joint** (both
/// photos), the way Add spend draws Both. With no partner only You shows,
/// as before (Joint needs two of you).
class _BankWhoseChips extends ConsumerWidget {
  final V3AccountWhose selected;
  final bool hasPartner;
  final String partnerName;
  final ValueChanged<V3AccountWhose> onSelected;

  const _BankWhoseChips({
    required this.selected,
    required this.hasPartner,
    required this.partnerName,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final header = ref.watch(v3HomeHeaderProvider);
    final viewer = header.viewer;
    final partner = header.partner ?? V3AvatarPerson(name: partnerName);
    Widget chip(
      V3AccountWhose whose,
      String label,
      List<V3AvatarPerson> people,
    ) {
      final on = selected == whose;
      return V3Chip(
        key: V3AccountSheet.whoseChipKey(whose),
        label: label,
        hasLeadingAvatar: true,
        selected: on,
        onSelected: (_) => onSelected(whose),
        leading: V3AvatarStack(
          people: people,
          size: V3AvatarSize.s24,
          overlap: V3Space.sm,
          ringColor: on ? V3Colors.paper : V3Colors.bg,
        ),
      );
    }

    return Wrap(
      spacing: V3Space.sm,
      runSpacing: V3Space.xs,
      children: [
        chip(V3AccountWhose.you, 'You', [viewer]),
        if (hasPartner) ...[
          chip(V3AccountWhose.partner, partnerName, [partner]),
          chip(V3AccountWhose.joint, 'Joint', [viewer, partner]),
        ],
      ],
    );
  }
}
