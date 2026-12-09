import '../accounts/pays_from_accounts.dart';
import '../pickers/v3_choice_pickers.dart';
import '../widgets/v3_pays_from_menu.dart';
import 'saving_pickers_bridge.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_maths.dart';
import '../accounts/v3_account_chips.dart';
import '../add/v3_inline_mono_text.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../income/income_data.dart' show activeHomeIncomesProvider;
import '../income/v3_income_pickers.dart'
    show
        V3IncomeActionRow,
        V3IncomeAmountField,
        V3IncomeNoteSheet,
        V3IncomeUnderlineTextField;
import '../reports/report_data.dart' show activeHomePayAllocationsProvider;
import '../pickers/picker_maths.dart' show pickerNextMonthly;
import '../pickers/v3_day_picker.dart';
import '../pickers/v3_row_pickers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'saving_celebrations.dart';
import 'saving_data.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_providers.dart';
import 'saving_sheet_helpers.dart';
import 'v3_saving_celebration_page.dart' show V3SavingCelebrations;
import 'v3_saving_pickers.dart';

extension _FindSavingShellState on BuildContext {
  V3SavingSheetShellState? findSavingShellState() {
    V3SavingSheetShellState? found;
    void visitor(Element element) {
      if (found != null) return;
      if (element is StatefulElement &&
          element.state is V3SavingSheetShellState) {
        found = element.state as V3SavingSheetShellState;
        return;
      }
      element.visitChildren(visitor);
    }

    visitChildElements(visitor);
    return found;
  }
}

Widget _buildSavingModalBackdrop({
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
          final shellState = dialogContext.findSavingShellState();
          if (shellState != null) {
            shellState.requestClose();
          } else {
            Navigator.of(dialogContext).pop();
          }
        },
        child: const SizedBox.expand(),
      ),
      Align(
        alignment: Alignment.bottomCenter,
        child: sheet,
      ),
    ],
  );
}

({
  bool hasPartner,
  String partnerName,
  String currencySymbol,
}) _resolveSavingHouseholdContext(WidgetRef ref) {
  final header = ref.watch(v3HomeHeaderProvider);
  final hasPartner =
      ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
  final partnerProfile = ref.watch(partnerProfileProvider);
  final headerPartner = header.partner?.name.trim() ?? '';
  final profilePartner = partnerProfile.displayName.trim();
  final partnerName = headerPartner.isNotEmpty
      ? headerPartner
      : (profilePartner.isNotEmpty ? profilePartner : 'Ancy');

  final prefCurrency = ref.watch(currencyPreferenceProvider);
  return (
    hasPartner: hasPartner,
    partnerName: partnerName,
    currencySymbol: prefCurrency.symbol,
  );
}

/// Public read of the household names a saving sheet shows (`V3.10e` detail).
({bool hasPartner, String partnerName, String currencySymbol})
    resolveSavingHouseholdContext(WidgetRef ref) =>
        _resolveSavingHouseholdContext(ref);

// =============================================================================
// ENTRY POINTS (`V3.6c` item 5 — called by `+` picker, Savings, Goal, Kind)
// =============================================================================

/// Opens the Cove v3 **New SIP / One-time saving** sheet (`V3.6c` items 1 & 5;
/// Figma `486:25574` & `486:25715`).
///
/// Resolves to the created `subscriptionId` (for `SIP`) or `entryId` (for
/// `One-time`) when saved, or `null` when dismissed.
Future<String?> openAddSaving(
  BuildContext context, {
  V3SavingTab tab = V3SavingTab.sip,
  String? goalId,
  V3AddSavingDraft? initialDraft,
  bool isPrivate = false,
  bool? showBringInLink,
  VoidCallback? onBack,
  V3ToastHostState? toastHost,
}) async {
  final effectiveDraft = (goalId != null && goalId.trim().isNotEmpty)
      ? V3AddSavingDraft(
          kindKey: initialDraft?.kindKey,
          heldWith: initialDraft?.heldWith ?? '',
          rawAmount: initialDraft?.rawAmount ?? '',
          dueDay: initialDraft?.dueDay ?? kDefaultSipDueDay,
          lastDay: initialDraft?.lastDay ?? false,
          howItGoesIn: initialDraft?.howItGoesIn ?? SavingHowItGoesIn.auto,
          accountRef: initialDraft?.accountRef,
          paidViaUpi: initialDraft?.paidViaUpi ?? false,
          whoPutsIn: initialDraft?.whoPutsIn,
          startsOn: initialDraft?.startsOn,
          remindDaysBefore:
              initialDraft?.remindDaysBefore ?? kDefaultSipRemindDaysBefore,
          onDate: initialDraft?.onDate,
          goalId: goalId.trim(),
          fundName: initialDraft?.fundName ?? '',
          rawWorthNow: initialDraft?.rawWorthNow ?? '',
          folio: initialDraft?.folio ?? '',
          maturesOn: initialDraft?.maturesOn,
          note: initialDraft?.note ?? '',
        )
      : initialDraft;

  final id = await V3SavingSheet.showAdd(
    context: context,
    initialTab: tab,
    initialDraft: effectiveDraft,
    isPrivate: isPrivate,
    showBringInLink: showBringInLink,
    onBack: onBack,
    toastHost: toastHost,
  );
  if (context.mounted) {
    V3SavingCelebrations.presentPending(context, toastHost: toastHost);
  }
  return id;
}

/// Opens the Cove v3 **Edit SIP**, **Edit one-time saving**, or **Edit goal**
/// sheet for [id] (`V3.6c` items 4 & 5).
///
/// Resolves to `true` when saved, stopped, or deleted, or `false` when
/// dismissed (or when [id] is not found).
Future<bool> openEditSaving(
  BuildContext context,
  String id, {
  V3ToastHostState? toastHost,
}) async {
  final cleanId = id.trim();
  if (cleanId.isEmpty) return false;

  final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
  final target = await resolveSavingTarget(context, cleanId);
  final sip = target.sip;
  final entry = target.entry;
  if (sip != null) {
    if (!context.mounted) return false;
    return V3SavingSheet.showEditSip(
      context: context,
      sip: sip,
      toastHost: resolvedHost,
    );
  }

  if (entry != null) {
    if (!context.mounted) return false;
    final saved = await V3SavingSheet.showEditOneTime(
      context: context,
      entry: entry,
      toastHost: resolvedHost,
    );
    if (context.mounted) {
      V3SavingCelebrations.presentPending(context, toastHost: resolvedHost);
    }
    return saved;
  }

  // 3. Check savings goals (`v3FilteredSavingGoalRowsProvider` + DB).
  if (!context.mounted) return false;
  return openEditGoal(context, cleanId, toastHost: resolvedHost);
}

/// Finds the SIP or the saving entry behind [id] (providers first, then the
/// database), so every place that lists one opens the same thing (`V3.10e`).
Future<({ResolvedSavingSip? sip, LocalSavingEntry? entry})> resolveSavingTarget(
  BuildContext context,
  String id,
) async {
  final cleanId = id.trim();
  if (cleanId.isEmpty) return (sip: null, entry: null);
  final container = ProviderScope.containerOf(context, listen: false);

  ResolvedSavingSip? sip = container.read(v3SavingSipByIdProvider(cleanId));
  if (sip == null) {
    try {
      final db = container.read(appDatabaseProvider);
      final sub = await db.getSubscriptionById(cleanId);
      if (sub != null) {
        final plan = await db.getSavingPlanBySubscriptionId(cleanId);
        final kindRows = await db.getSavingKinds(sub.homeId);
        final creatorId = container.read(v3SafeActiveHomeCreatorIdProvider);
        sip = resolveSavingSip(
          subscription: sub,
          plan: plan,
          kindRows: kindRows,
          homeCreatorId: creatorId,
        );
      }
    } catch (_) {
      // Provider-only test harnesses without SQLite fall through cleanly.
    }
  }
  if (sip != null) return (sip: sip, entry: null);

  LocalSavingEntry? entry;
  for (final e in container.read(v3SavingEntriesProvider)) {
    if (e.id == cleanId) {
      entry = e;
      break;
    }
  }
  if (entry == null) {
    try {
      final db = container.read(appDatabaseProvider);
      entry = await db.getSavingEntryById(cleanId);
    } catch (_) {}
  }
  return (sip: null, entry: entry);
}

/// Whether a saving entry can be deleted (`V3.6c` item 4): SIP put-ins and
/// "used" rows belong to their SIP or goal, and a goal that was used or closed
/// keeps what was put into it.
bool canDeleteSavingEntry(LocalSavingEntry entry, List<LocalSavingGoal> goals) {
  if (entry.source == SavingEntrySource.sip.wireValue ||
      entry.source == SavingEntrySource.used.wireValue) {
    return false;
  }
  if (entry.goalRef != null) {
    for (final g in goals) {
      if (g.id == entry.goalRef && (g.usedOn != null || g.closedAt != null)) {
        return false;
      }
    }
  }
  return true;
}

/// The line under "Delete this SIP?" (`V3.10e`, no frame, flagged): what
/// happens to the money a SIP already put in. `null` when it put in nothing.
String? formatDeleteSipConfirmBody({
  required int putInCount,
  String? goalName,
}) {
  if (putInCount <= 0) return null;
  final goal = goalName?.trim() ?? '';
  return goal.isEmpty
      ? 'What it put in stays in Savings.'
      : 'What it put in stays in Savings and in $goal.';
}

/// Rule 6 delete for a SIP or a saving (`V3.10e`): confirm, delete, then a
/// 3.2 s toast with Undo. A SIP's put-ins are never deleted with it.
/// [onDeleted] runs before the toast (to close the sheet that asked).
Future<bool> confirmAndDeleteSaving(
  BuildContext context, {
  ResolvedSavingSip? sip,
  LocalSavingEntry? entry,
  required DateTime now,
  V3ToastHostState? toastHost,
  VoidCallback? onDeleted,
}) async {
  if (sip == null && entry == null) return false;
  final container = ProviderScope.containerOf(context, listen: false);
  final host = toastHost ?? V3ToastHost.maybeOf(context);

  String? body;
  if (sip != null) {
    final putIns = container
        .read(v3SavingEntriesProvider)
        .where((e) => e.subscriptionRef == sip.subscriptionId)
        .length;
    String? goalName;
    if (sip.goalRef != null) {
      for (final g in container.read(v3FilteredSavingGoalRowsProvider)) {
        if (g.id == sip.goalRef) goalName = g.name;
      }
    }
    body = formatDeleteSipConfirmBody(putInCount: putIns, goalName: goalName);
  }

  final confirmed = await V3DeleteSavingConfirmSheet.show(
    context: context,
    title: sip != null ? 'Delete this SIP?' : 'Delete this saving?',
    body: body,
  );
  if (!confirmed || !context.mounted) return false;

  final repo = container.read(savingsRepositoryProvider);
  if (sip != null) {
    final res = await repo.deleteSip(
      subscriptionId: sip.subscriptionId,
      nowOverride: now,
      keepPutIns: true,
    );
    if (!res.didDelete) return false;
    onDeleted?.call();
    showV3SavingToast(
      context: context.mounted ? context : null,
      toastHost: host,
      message: kSipDeletedToastMessage,
      onUndo: () => unawaited(res.undo()),
    );
    return true;
  }

  final res = await repo.deleteSavingEntry(id: entry!.id, nowOverride: now);
  onDeleted?.call();
  showV3SavingToast(
    context: context.mounted ? context : null,
    toastHost: host,
    message: kSavingDeletedToastMessage,
    onUndo: () => unawaited(res.undo()),
  );
  return true;
}

/// Opens the Cove v3 **New goal** sheet (`V3.6c` items 2 & 5; Figma `486:25831`).
///
/// Resolves to the created `goalId` when saved, or `null` when dismissed.
Future<String?> openAddGoal(
  BuildContext context, {
  V3AddGoalDraft? initialDraft,
  bool showSipFollowUp = true,
  V3ToastHostState? toastHost,
}) {
  return V3GoalSheet.showAdd(
    context: context,
    initialDraft: initialDraft,
    showSipFollowUp: showSipFollowUp,
    toastHost: toastHost,
  );
}

/// Opens the Cove v3 **Edit goal** sheet (`V3.6c` item 4).
Future<bool> openEditGoal(
  BuildContext context,
  String id, {
  V3ToastHostState? toastHost,
}) async {
  final cleanId = id.trim();
  if (cleanId.isEmpty) return false;

  final container = ProviderScope.containerOf(context, listen: false);
  final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);

  LocalSavingGoal? goal;
  for (final g in container.read(v3FilteredSavingGoalRowsProvider)) {
    if (g.id == cleanId) {
      goal = g;
      break;
    }
  }
  if (goal == null) {
    try {
      final db = container.read(appDatabaseProvider);
      goal = await db.getSavingGoalById(cleanId);
    } catch (_) {}
  }
  if (goal == null || !context.mounted) return false;

  return V3GoalSheet.showEdit(
    context: context,
    goal: goal,
    toastHost: resolvedHost,
  );
}

/// Opens the Cove v3 **`+ New` kind** sheet (`V3.6c` item 3).
Future<String?> openNewSavingKind(
  BuildContext context, {
  V3ToastHostState? toastHost,
}) {
  return V3NewSavingKindSheet.show(
    context: context,
    toastHost: toastHost,
  );
}

/// V3.14e: a savings form inside an item sheet (no shell): the page margin on
/// the sides and below, as the loan's Edit form (V3.14d).
Widget v3EmbeddedFormPadding(Widget child) => Padding(
      padding: const EdgeInsets.fromLTRB(
        V3Space.pageMargin,
        0,
        V3Space.pageMargin,
        V3Space.pageMargin,
      ),
      child: child,
    );

// =============================================================================
// 1. NEW SIP / ONE-TIME SAVING / EDIT SAVING SHEET (`V3.6c` items 1, 3, 4)
// =============================================================================

/// Cove v3 **New SIP / One-time saving / Edit SIP / Edit saving** bottom sheet
/// (`V3.6c` items 1, 3, 4; Figma `486:25574` `Add · SIP` & `486:25715`
/// `Add · One-time`).
class V3SavingSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>('v3_saving_sheet');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_saving_sheet_title');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_saving_sheet_subtitle');
  static const ValueKey<String> editKindCapsKey =
      ValueKey<String>('v3_saving_sheet_edit_kind_caps');
  static const ValueKey<String> bringInLinkKey =
      ValueKey<String>('v3_saving_bring_in_link');
  static const ValueKey<String> addKindChipKey =
      ValueKey<String>('v3_saving_add_kind_chip');
  static const ValueKey<String> categoryErrorKey =
      ValueKey<String>('v3_saving_category_error');
  static const ValueKey<String> heldWithInputKey =
      ValueKey<String>('v3_saving_held_with_input');
  static const ValueKey<String> amountInputKey =
      ValueKey<String>('v3_saving_amount_input');
  static const ValueKey<String> amountErrorKey =
      ValueKey<String>('v3_saving_amount_error');
  static const ValueKey<String> dueOnRowKey =
      ValueKey<String>('v3_saving_due_on_row');
  static const ValueKey<String> onDateRowKey =
      ValueKey<String>('v3_saving_on_date_row');
  static const ValueKey<String> dateErrorKey =
      ValueKey<String>('v3_saving_date_error');
  static const ValueKey<String> autoDebitChipKey =
      ValueKey<String>('v3_saving_how_auto_debit');
  static const ValueKey<String> byYouChipKey =
      ValueKey<String>('v3_saving_how_by_you');
  static const ValueKey<String> upiChipKey =
      ValueKey<String>('v3_saving_paid_from_upi');
  static const ValueKey<String> accountChipsKey =
      ValueKey<String>('v3_saving_account_chips');
  static const ValueKey<String> whoPutsInRowKey =
      ValueKey<String>('v3_saving_who_puts_in_row');
  static const ValueKey<String> startsRowKey =
      ValueKey<String>('v3_saving_starts_row');
  static const ValueKey<String> remindMeRowKey =
      ValueKey<String>('v3_saving_remind_me_row');
  static const ValueKey<String> howItGoesInLineKey =
      ValueKey<String>('v3_saving_how_it_goes_in_line');
  /// Pays from under Due on (V3.14i, change 67).
  static const ValueKey<String> paysFromRowKey =
      ValueKey<String>('v3_saving_pays_from_row');

  /// The Goal row that opens the Goal picker (V3.14i).
  static const ValueKey<String> goalRowKey =
      ValueKey<String>('v3_saving_goal_row');
  static const ValueKey<String> goalHeaderKey =
      ValueKey<String>('v3_saving_goal_header');
  static const ValueKey<String> noGoalChipKey =
      ValueKey<String>('v3_saving_no_goal_chip');
  static const ValueKey<String> newGoalChipKey =
      ValueKey<String>('v3_saving_new_goal_chip');
  static const ValueKey<String> oneTimeGoalHelperKey =
      ValueKey<String>('v3_saving_one_time_goal_helper');
  static const ValueKey<String> fundNameRowKey =
      ValueKey<String>('v3_saving_fund_name_row');
  static const ValueKey<String> worthNowRowKey =
      ValueKey<String>('v3_saving_worth_now_row');
  static const ValueKey<String> worthNowErrorKey =
      ValueKey<String>('v3_saving_worth_now_error');
  static const ValueKey<String> folioRowKey =
      ValueKey<String>('v3_saving_folio_row');
  static const ValueKey<String> folioErrorKey =
      ValueKey<String>('v3_saving_folio_error');
  static const ValueKey<String> maturesOnRowKey =
      ValueKey<String>('v3_saving_matures_on_row');
  static const ValueKey<String> maturesOnErrorKey =
      ValueKey<String>('v3_saving_matures_on_error');
  static const ValueKey<String> noteRowKey =
      ValueKey<String>('v3_saving_note_row');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_saving_save_button');
  static const ValueKey<String> stopSipButtonKey =
      ValueKey<String>('v3_saving_stop_sip_button');
  static const ValueKey<String> deleteButtonKey =
      ValueKey<String>('v3_saving_delete_button');

  static ValueKey<String> kindChipKey(String kindKey) =>
      ValueKey<String>('v3_saving_kind_chip_$kindKey');

  static ValueKey<String> goalChipKey(String goalId) =>
      ValueKey<String>('v3_saving_goal_chip_$goalId');

  final V3SavingTab initialTab;
  final ResolvedSavingSip? existingSip;
  final LocalSavingEntry? existingEntry;
  final V3AddSavingDraft? initialDraft;
  final bool isPrivate;

  /// Optional overrides for standalone gallery previews and deterministic
  /// golden / unit tests.
  final List<ResolvedSavingKind>? kindsOverride;
  final List<LocalSavingGoal>? goalsOverride;
  final List<LocalAccount>? accountsOverride;
  final bool? canDeleteOverride;
  final bool? showBringInLink;
  final Future<void> Function(BuildContext context)? onOpenBringIn;
  final Future<String?> Function(
    BuildContext context,
    AccountKind defaultKind,
  )? onAddAccountOverride;
  final VoidCallback? onBack;
  final V3ToastHostState? toastHost;
  final ValueChanged<String?>? onAddCompleted;
  final ValueChanged<bool>? onEditCompleted;

  /// V3.14e: Edit SIP / Edit one-time saving inside the item sheet (44).
  final V3ItemForm? form;

  const V3SavingSheet({
    super.key,
    this.form,
    this.initialTab = V3SavingTab.sip,
    this.existingSip,
    this.existingEntry,
    this.initialDraft,
    this.isPrivate = false,
    this.kindsOverride,
    this.goalsOverride,
    this.accountsOverride,
    this.canDeleteOverride,
    this.showBringInLink,
    this.onOpenBringIn,
    this.onAddAccountOverride,
    this.onBack,
    this.toastHost,
    this.onAddCompleted,
    this.onEditCompleted,
  }) : assert(
          existingSip == null || existingEntry == null,
          'V3SavingSheet cannot edit both a SIP and an entry simultaneously.',
        );

  bool get isEdit => existingSip != null || existingEntry != null;

  static Future<String?> showAdd({
    required BuildContext context,
    V3SavingTab initialTab = V3SavingTab.sip,
    V3AddSavingDraft? initialDraft,
    bool isPrivate = false,
    bool? showBringInLink,
    VoidCallback? onBack,
    V3ToastHostState? toastHost,
  }) {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<String>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Close saving sheet',
      builder: (dialogContext) => _buildSavingModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_saving_sheet_scrim',
        sheet: V3SavingSheet(
          initialTab: initialTab,
          initialDraft: initialDraft,
          isPrivate: isPrivate,
          showBringInLink: showBringInLink,
          onBack: onBack,
          toastHost: resolvedHost,
          onAddCompleted: (createdId) =>
              Navigator.of(dialogContext).pop(createdId),
        ),
      ),
    );
  }

  static Future<bool> showEditSip({
    required BuildContext context,
    required ResolvedSavingSip sip,
    V3ToastHostState? toastHost,
  }) async {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Close edit SIP',
      builder: (dialogContext) => _buildSavingModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_edit_sip_sheet_scrim',
        sheet: V3SavingSheet(
          initialTab: V3SavingTab.sip,
          existingSip: sip,
          isPrivate: sip.isPrivate,
          toastHost: resolvedHost,
          onEditCompleted: (changed) =>
              Navigator.of(dialogContext).pop(changed),
        ),
      ),
    );
    return result == true;
  }

  static Future<bool> showEditOneTime({
    required BuildContext context,
    required LocalSavingEntry entry,
    V3ToastHostState? toastHost,
  }) async {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Close edit saving',
      builder: (dialogContext) => _buildSavingModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_edit_saving_sheet_scrim',
        sheet: V3SavingSheet(
          initialTab: V3SavingTab.oneTime,
          existingEntry: entry,
          toastHost: resolvedHost,
          onEditCompleted: (changed) =>
              Navigator.of(dialogContext).pop(changed),
        ),
      ),
    );
    return result == true;
  }

  @override
  ConsumerState<V3SavingSheet> createState() => _V3SavingSheetState();
}

class _V3SavingSheetState extends ConsumerState<V3SavingSheet> {
  late V3SavingTab _tab;
  late String? _kindKey;
  late final TextEditingController _heldWithController;
  late final TextEditingController _amountController;
  late final FocusNode _heldWithFocusNode;
  late final FocusNode _amountFocusNode;

  late int _dueDay;
  late bool _lastDay;
  late SavingHowItGoesIn _howItGoesIn;
  late String? _accountRef;
  late bool _paidViaUpi;
  late SavingPutInBy? _explicitWhoPutsIn;
  late String? _startsOnOverride;
  late int? _remindDaysBefore;
  late String? _onDateOverride;
  late String? _selectedGoalId;
  late String _fundName;
  late String _rawWorthNow;
  late String _folio;
  late String? _maturesOn;
  late String _note;

  // Baseline snapshot for Rule 6 `"Discard this?"` detection:
  late final String? _initialKindKey;
  late final String _initialHeldWith;
  late final String _initialRawAmount;
  late final int _initialDueDay;
  late final bool _initialLastDay;
  late final SavingHowItGoesIn _initialHowItGoesIn;
  late final String? _initialAccountRef;
  late final bool _initialPaidViaUpi;
  late final SavingPutInBy? _initialExplicitWho;
  late final String? _initialStartsOnOverride;
  late final int? _initialRemindDaysBefore;
  late final String? _initialOnDateOverride;
  late final String? _initialGoalId;
  late final String _initialFundName;
  late final String _initialRawWorthNow;
  late final String _initialFolio;
  late final String? _initialMaturesOn;
  late final String _initialNote;

  final List<ResolvedSavingKind> _ephemeralKinds = <ResolvedSavingKind>[];
  final List<LocalSavingGoal> _ephemeralGoals = <LocalSavingGoal>[];

  bool _submitAttempted = false;
  bool _busy = false;

  /// Chip rows that do not depend on the typed amount or held-with text,
  /// cached by what they show, so a keystroke does not rebuild them
  /// (V3.6j item 6: a keystroke rebuilt about 850 widgets before).
  final Map<String, (String, Widget)> _chipRowCache =
      <String, (String, Widget)>{};

  Widget _cachedChipRow(String slot, String deps, Widget Function() build) {
    // A new widget config (new overrides or callbacks) always rebuilds.
    final key = '${identityHashCode(widget)}|$deps';
    final hit = _chipRowCache[slot];
    if (hit != null && hit.$1 == key) return hit.$2;
    final built = build();
    _chipRowCache[slot] = (key, built);
    return built;
  }

  /// Returns the cached row when nothing it shows has changed. [extra] holds
  /// anything its onTap captures (today, the parsed amount).
  Widget _stableRow(V3IncomeActionRow row, [Object? extra]) {
    return _cachedChipRow(
      'row_${row.rowKey}',
      '${row.label}|${row.valueText}|${row.isPlaceholder}|'
          '${row.monoOnlyValue}|${row.showTopBorder}|${row.expanded}|$extra',
      () => row,
    );
  }

  @override
  void initState() {
    super.initState();
    final sip = widget.existingSip;
    final entry = widget.existingEntry;
    final draft = widget.initialDraft;

    if (sip != null) {
      _tab = V3SavingTab.sip;
      _kindKey = sip.kindKey;
      final prefillAmt = formatSavingAmountForField(sip.amount);
      _heldWithController = TextEditingController(text: sip.heldWith);
      _amountController = TextEditingController(text: prefillAmt);
      _dueDay = sip.dueDay;
      _lastDay = sip.dueDay == kCommitmentLastDayOfMonth;
      _howItGoesIn = sip.howItGoesIn;
      _accountRef = sip.accountRef;
      _paidViaUpi = false;
      _explicitWhoPutsIn = savingPutInByForViewerRole(
        sip.whoPutsIn,
        ref.read(v3ViewerCommitmentRoleProvider),
      );
      _startsOnOverride = sip.startsOn;
      _remindDaysBefore = sip.subscription.remindDaysBefore;
      _onDateOverride = null;
      _selectedGoalId = sip.goalRef;
      _fundName = sip.fundName;
      _rawWorthNow = '';
      _folio = sip.folio ?? '';
      _maturesOn = null;
      _note = '';
    } else if (entry != null) {
      _tab = V3SavingTab.oneTime;
      _kindKey =
          entry.kindKey == kUnsetSavingKindKey ? null : entry.kindKey;
      final prefillAmt = formatSavingAmountForField(entry.amount.abs());
      _heldWithController = TextEditingController(text: entry.heldWith);
      _amountController = TextEditingController(text: prefillAmt);
      _dueDay = kDefaultSipDueDay;
      _lastDay = false;
      _howItGoesIn = SavingHowItGoesIn.auto;
      _accountRef = entry.accountRef;
      _paidViaUpi = false;
      _explicitWhoPutsIn = savingPutInByForViewerRole(
        SavingPutInBy.fromWire(entry.putInBy),
        ref.read(v3ViewerCommitmentRoleProvider),
      );
      _startsOnOverride = null;
      _remindDaysBefore = kDefaultSipRemindDaysBefore;
      _onDateOverride = entry.onDate;
      _selectedGoalId = entry.goalRef;
      _fundName = '';
      _rawWorthNow = '';
      _folio = '';
      _maturesOn = entry.maturesOn;
      _note = entry.note ?? '';
    } else {
      _tab = widget.initialTab;
      _kindKey = draft?.kindKey ?? 'mutual_funds';
      final prefillAmt = formatSavingPrefillAmount(draft?.rawAmount ?? '');
      _heldWithController = TextEditingController(text: draft?.heldWith ?? '');
      _amountController = TextEditingController(text: prefillAmt);
      _dueDay = draft?.dueDay ?? kDefaultSipDueDay;
      _lastDay = draft?.lastDay ?? false;
      _howItGoesIn = draft?.howItGoesIn ?? SavingHowItGoesIn.auto;
      _accountRef = draft?.accountRef;
      _paidViaUpi = (draft?.paidViaUpi ?? false) && _accountRef == null;
      _explicitWhoPutsIn = draft?.whoPutsIn;
      _startsOnOverride = draft?.startsOn;
      _remindDaysBefore =
          draft != null ? draft.remindDaysBefore : kDefaultSipRemindDaysBefore;
      _onDateOverride = draft?.onDate;
      _selectedGoalId = draft?.goalId;
      _fundName = draft?.fundName ?? '';
      _rawWorthNow = formatSavingPrefillAmount(draft?.rawWorthNow ?? '');
      _folio = draft?.folio ?? '';
      _maturesOn = draft?.maturesOn;
      _note = draft?.note ?? '';
    }

    _initialKindKey = _kindKey;
    _initialHeldWith = _heldWithController.text;
    _initialRawAmount = _amountController.text;
    _initialDueDay = _dueDay;
    _initialLastDay = _lastDay;
    _initialHowItGoesIn = _howItGoesIn;
    _initialAccountRef = _accountRef;
    _initialPaidViaUpi = _paidViaUpi;
    _initialExplicitWho = _explicitWhoPutsIn;
    _initialStartsOnOverride = _startsOnOverride;
    _initialRemindDaysBefore = _remindDaysBefore;
    _initialOnDateOverride = _onDateOverride;
    _initialGoalId = _selectedGoalId;
    _initialFundName = _fundName;
    _initialRawWorthNow = _rawWorthNow;
    _initialFolio = _folio;
    _initialMaturesOn = _maturesOn;
    _initialNote = _note;

    _heldWithFocusNode = FocusNode()..addListener(_onFocusChange);
    _amountFocusNode = FocusNode()..addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _heldWithController.dispose();
    _amountController.dispose();
    _heldWithFocusNode.dispose();
    _amountFocusNode.dispose();
    super.dispose();
  }

  SavingPutInBy _effectiveWhoPutsIn(bool hasPartner) {
    if (!hasPartner) return SavingPutInBy.you;
    return _explicitWhoPutsIn ?? SavingPutInBy.both;
  }

  String _effectiveStartsOn(DateTime today) {
    if (_startsOnOverride != null && _startsOnOverride!.trim().isNotEmpty) {
      return _startsOnOverride!.trim();
    }
    return computeDefaultSipStartsOnDateKey(
      dueDay: _dueDay,
      lastDay: _lastDay,
      today: today,
    );
  }

  String _effectiveOnDate(DateTime today) {
    if (_onDateOverride != null && _onDateOverride!.trim().isNotEmpty) {
      return _onDateOverride!.trim();
    }
    return formatSavingDateKey(DateTime(today.year, today.month, today.day));
  }

  bool get _hasUnsavedInput {
    if (_kindKey != _initialKindKey) return true;
    if (_heldWithController.text.trim() != _initialHeldWith.trim()) return true;
    if (_amountController.text.trim() != _initialRawAmount.trim()) return true;
    if (_dueDay != _initialDueDay || _lastDay != _initialLastDay) return true;
    if (_howItGoesIn != _initialHowItGoesIn) return true;
    if (_accountRef != _initialAccountRef) return true;
    if (_paidViaUpi != _initialPaidViaUpi) return true;
    if (_explicitWhoPutsIn != _initialExplicitWho) return true;
    if (_startsOnOverride != _initialStartsOnOverride) return true;
    if (_remindDaysBefore != _initialRemindDaysBefore) return true;
    if (_onDateOverride != _initialOnDateOverride) return true;
    if (_selectedGoalId != _initialGoalId) return true;
    if (_fundName.trim() != _initialFundName.trim()) return true;
    if (_rawWorthNow.trim() != _initialRawWorthNow.trim()) return true;
    if (_folio.trim() != _initialFolio.trim()) return true;
    if (_maturesOn != _initialMaturesOn) return true;
    if (_note.trim() != _initialNote.trim()) return true;
    return false;
  }

  void _closeAdd([String? createdId]) {
    if (widget.onAddCompleted != null) {
      widget.onAddCompleted!(createdId);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(createdId);
    }
  }

  void _closeEdit(bool changed) {
    final form = widget.form;
    if (form != null) {
      form.saved();
      return;
    }
    if (widget.onEditCompleted != null) {
      widget.onEditCompleted!(changed);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(changed);
    }
  }

  List<ResolvedSavingKind> _resolveVisibleKinds(WidgetRef ref) {
    final List<ResolvedSavingKind> base =
        widget.kindsOverride ?? ref.watch(v3SavingKindsProvider);
    final merged = <ResolvedSavingKind>[...base];
    final seen = <String>{for (final k in base) k.key};
    for (final ep in _ephemeralKinds) {
      if (seen.add(ep.key)) {
        merged.add(ep);
      }
    }
    if (_kindKey != null &&
        _kindKey!.trim().isNotEmpty &&
        _kindKey != kUnsetSavingKindKey &&
        !seen.contains(_kindKey!)) {
      final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
      merged.add(resolveSavingKindForKey(_kindKey, kindRows));
    }
    return merged;
  }

  List<LocalSavingGoal> _resolveVisibleGoals(WidgetRef ref) {
    final List<LocalSavingGoal> raw =
        widget.goalsOverride ?? ref.watch(v3FilteredSavingGoalRowsProvider);
    final merged = <LocalSavingGoal>[];
    final seen = <String>{};
    for (final g in raw) {
      if (g.closedAt != null && g.id != _selectedGoalId) continue;
      if (seen.add(g.id)) {
        merged.add(g);
      }
    }
    for (final ep in _ephemeralGoals) {
      if (seen.add(ep.id)) {
        merged.add(ep);
      }
    }
    return merged;
  }

  bool _computeCanDelete(WidgetRef ref) {
    if (widget.canDeleteOverride != null) return widget.canDeleteOverride!;
    // A SIP can always be deleted: what it put in stays in Savings (V3.10e).
    if (widget.existingSip != null) return true;
    if (widget.existingEntry != null) {
      final entry = widget.existingEntry!;
      final subRef = entry.subscriptionRef;
      // A put-in whose SIP was deleted stands on its own (V3.10e).
      final orphanPutIn = entry.source == SavingEntrySource.sip.wireValue &&
          subRef != null &&
          ref.watch(v3SavingSipByIdProvider(subRef)) == null;
      return orphanPutIn ||
          canDeleteSavingEntry(
            entry,
            ref.watch(v3FilteredSavingGoalRowsProvider),
          );
    }
    return false;
  }


  Future<void> _handleAddKindTap() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final hasLiveHome =
        widget.kindsOverride == null && ref.read(activeHomeIdProvider) != null;

    final createdKey = await V3NewSavingKindSheet.show(
      context: context,
      toastHost: widget.toastHost,
      onCreateOverride: hasLiveHome
          ? null
          : (name, ratePct) async {
              final id = 'custom_kind_${_ephemeralKinds.length + 1}';
              _ephemeralKinds.add(
                ResolvedSavingKind(
                  key: id,
                  name: name,
                  isBuiltIn: false,
                  isRateBased: ratePct != null && ratePct > 0,
                  ratePct: ratePct,
                  rampIndex: 1,
                ),
              );
              return id;
            },
    );
    if (!mounted || createdKey == null || createdKey.isEmpty) return;
    setState(() => _kindKey = createdKey);
  }

  Future<void> _handleAddGoalTap(DateTime now) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final hasLiveHome =
        widget.goalsOverride == null && ref.read(activeHomeIdProvider) != null;

    final createdGoalId = await V3GoalSheet.showAdd(
      context: context,
      showSipFollowUp: false,
      toastHost: widget.toastHost,
      onCreateOverride: hasLiveHome
          ? null
          : (draftGoal) async {
              _ephemeralGoals.add(draftGoal);
              return draftGoal.id;
            },
    );
    if (!mounted || createdGoalId == null || createdGoalId.isEmpty) return;
    setState(() => _selectedGoalId = createdGoalId);
  }

  Future<void> _openDueOnPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showV3DayOfMonthPicker(
      context,
      day: _dueDay,
      lastDay: _lastDay,
      today: today,
    );
    if (!mounted || picked == null || picked.cleared) return;
    setState(() {
      _dueDay = picked.day;
      _lastDay = picked.lastDay;
      if (_startsOnOverride == null && !widget.isEdit) {
        // Recomputes automatically from `_dueDay` via `_effectiveStartsOn`.
      }
    });
  }

  Future<void> _openWhoPutsInPicker({
    required bool hasPartner,
    required String partnerName,
    required String currencySymbol,
    required double? parsedAmount,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await pickSavingWhoPutsIn(
      context,
      ref,
      current: _effectiveWhoPutsIn(hasPartner),
      hasPartner: hasPartner,
      partnerName: partnerName,
      amount: parsedAmount,
      monthly: _tab == V3SavingTab.sip,
    );
    if (!mounted || picked == null) return;
    setState(() => _explicitWhoPutsIn = picked);
  }

  String? _goalName(List<LocalSavingGoal> goals) {
    for (final g in goals) {
      if (g.id == _selectedGoalId) return g.name;
    }
    return null;
  }

  /// Goal (V3.14i): the goals with how far along each is, No goal, and
  /// + New goal.
  Future<void> _openGoalPicker(
    List<LocalSavingGoal> goals,
    DateTime now,
  ) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await pickSavingGoal(
      context,
      ref,
      goals: goals,
      current: _selectedGoalId,
      canCreate: true,
    );
    if (!mounted || picked == null) return;
    if (picked.newGoal) {
      await _handleAddGoalTap(now);
      return;
    }
    setState(() => _selectedGoalId = picked.id);
  }

  Future<void> _openStartsPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final currentKey = _effectiveStartsOn(today);
    final initDate = isValidSavingDateKey(currentKey)
        ? parseCommitmentDateKey(currentKey)
        : today;
    final nextMonthKey = addCommitmentMonths(formatSavingMonthKey(today), 1);
    final nextMonthDue = resolveCommitmentDueDate(
      month: nextMonthKey,
      dueDay: _lastDay ? kCommitmentLastDayOfMonth : _dueDay,
      lastDay: _lastDay,
    );

    final res = await V3SavingDatePickerSheet.show(
      context: context,
      title: 'Starts',
      initialDate: initDate,
      today: today,
      shortcuts: <V3SavingDateShortcut>[
        V3SavingDateShortcut(label: 'Today', date: today),
        V3SavingDateShortcut(label: 'Next month', date: nextMonthDue),
      ],
    );
    if (!mounted || res == null || res.date == null) return;
    setState(() => _startsOnOverride = formatSavingDateKey(res.date!));
  }

  Future<void> _openRemindMePicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await showV3RemindDaysPicker(
      context,
      days: _remindDaysBefore,
      options: const [0, 1, 2, 3, 7, null],
      nextDue: pickerNextMonthly(today, _dueDay, lastDay: _lastDay).first,
    );
    if (!mounted || res == null) return;
    setState(() => _remindDaysBefore = res.days);
  }

  Future<void> _openOnDatePicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final currentKey = _effectiveOnDate(today);
    final initDate = isValidSavingDateKey(currentKey)
        ? parseCommitmentDateKey(currentKey)
        : today;
    final yesterdayUtc = DateTime.utc(today.year, today.month, today.day - 1);
    final yesterday = DateTime(
      yesterdayUtc.year,
      yesterdayUtc.month,
      yesterdayUtc.day,
    );

    final res = await V3SavingDatePickerSheet.show(
      context: context,
      title: 'Saved on',
      initialDate: initDate,
      today: today,
      latestAllowedDate: widget.isEdit ? null : today,
      shortcuts: <V3SavingDateShortcut>[
        V3SavingDateShortcut(label: 'Today', date: today),
        V3SavingDateShortcut(label: 'Yesterday', date: yesterday),
      ],
    );
    if (!mounted || res == null || res.date == null) return;
    setState(() => _onDateOverride = formatSavingDateKey(res.date!));
  }

  Future<void> _openMaturesOnPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final onKey = _effectiveOnDate(today);
    final minDate =
        isValidSavingDateKey(onKey) ? parseCommitmentDateKey(onKey) : today;
    final defaultMatures = DateTime(today.year + 1, today.month, today.day);
    final initDate =
        (_maturesOn != null && isValidSavingDateKey(_maturesOn))
            ? parseCommitmentDateKey(_maturesOn!)
            : (defaultMatures.isBefore(minDate) ? minDate : defaultMatures);

    final res = await V3SavingDatePickerSheet.show(
      context: context,
      title: 'Matures on',
      initialDate: initDate,
      today: today,
      earliestAllowedDate: minDate,
      allowClear: _maturesOn != null,
    );
    if (!mounted || res == null) return;
    if (res.cleared) {
      setState(() => _maturesOn = null);
    } else if (res.date != null) {
      setState(() => _maturesOn = formatSavingDateKey(res.date!));
    }
  }

  Future<void> _openFundNameSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    // Which fund (V3.14i): the funds already in Cove; + New types one.
    final funds = savingFundNames(ref, current: _fundName);
    if (funds.isNotEmpty) {
      final pick = await showV3FundPicker(
        context,
        funds: funds,
        current: _fundName.trim().isEmpty ? null : _fundName.trim(),
      );
      if (!mounted || pick == null) return;
      if (!pick.typeNew) {
        setState(() => _fundName = pick.name!);
        return;
      }
    }
    final res = await V3SavingTextInputSheet.show(
      context: context,
      title: 'Fund name',
      capsLabel: 'FUND NAME',
      hintText: 'Parag Parikh Flexi Cap',
      initialValue: _fundName,
    );
    if (!mounted || res == null) return;
    setState(() => _fundName = res);
  }

  Future<void> _openWorthNowSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await V3SavingAmountInputSheet.show(
      context: context,
      title: 'Worth now',
      capsLabel: 'WORTH NOW',
      initialRawAmount: _rawWorthNow,
    );
    if (!mounted || res == null) return;
    setState(() => _rawWorthNow = res);
  }

  Future<void> _openFolioSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await V3SavingFolioSheet.show(
      context: context,
      initialFolio: _folio,
    );
    if (!mounted || res == null) return;
    setState(() => _folio = res);
  }

  Future<void> _openNoteSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await V3IncomeNoteSheet.show(
      context: context,
      initialNote: _note,
    );
    if (!mounted || res == null) return;
    setState(() => _note = res);
  }

  /// Put in on [goalId] before and after this one-time write, in paise, for
  /// the goal-reached trigger (`V3.6h` item 4); `null` without a goal.
  (int, int)? _beforeAfterForGoal({
    required String? goalId,
    required DateTime today,
    required double newAmount,
    required String newOnDate,
    LocalSavingEntry? oldEntry,
  }) {
    if (goalId == null) return null;
    final goal = ref.read(v3GoalMathsByIdProvider(goalId));
    if (goal == null) return null;
    final todayKey = formatSavingDateKey(today);
    final before = goal.putInPaise;
    var after = before;
    if (oldEntry != null &&
        oldEntry.goalRef == goalId &&
        oldEntry.onDate.compareTo(todayKey) <= 0) {
      after -= savingAmountInPaise(oldEntry.amount);
    }
    if (newOnDate.compareTo(todayKey) <= 0) {
      after += savingAmountInPaise(newAmount);
    }
    return (before, after);
  }

  Future<void> _handleSave({
    required V3SavingFormValidation validation,
    required DateTime now,
    required DateTime today,
    required bool hasPartner,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!validation.isValid) {
      setState(() => _submitAttempted = true);
      return;
    }
    if (_busy) return;

    setState(() => _busy = true);
    try {
      final repo = ref.read(savingsRepositoryProvider);
      final host = widget.toastHost ?? V3ToastHost.maybeOf(context);
      final cleanKindKey = validation.cleanKindKey!;
      final cleanAmount = validation.parsedAmount!;
      final cleanHeldWith = _heldWithController.text.trim();
      // Stored as the household's word (`V3.15a`).
      final who = savingPutInByForViewerRole(
        _effectiveWhoPutsIn(hasPartner),
        ref.read(v3ViewerCommitmentRoleProvider),
      );
      final effectiveAccountRef = _paidViaUpi ? null : _accountRef;

      if (widget.existingSip != null) {
        final sip = widget.existingSip!;
        final editRes = await repo.editSip(
          subscriptionId: sip.subscriptionId,
          kindKey: cleanKindKey,
          heldWith: cleanHeldWith,
          amount: cleanAmount,
          dueDay: _lastDay ? kCommitmentLastDayOfMonth : _dueDay,
          howItGoesIn: _howItGoesIn,
          accountRef: effectiveAccountRef,
          clearAccountRef: effectiveAccountRef == null,
          whoPutsIn: who,
          startsOn: _effectiveStartsOn(today),
          remindDaysBefore: _remindDaysBefore,
          clearRemindDaysBefore: _remindDaysBefore == null,
          goalRef: _selectedGoalId,
          clearGoalRef: _selectedGoalId == null,
          fundName: _fundName.trim(),
          folio: validation.folioEval.sanitizedLast4,
          clearFolio: validation.folioEval.sanitizedLast4 == null,
          nowOverride: now,
        );

        SavingTypedValuesResult? worthRes;
        if (validation.parsedWorthNow != null && !sip.isPrivate) {
          worthRes = await repo.recordTypedValues(
            asOn: formatSavingDateKey(today),
            items: <TypedKindValueInput>[
              TypedKindValueInput(
                kindKey: cleanKindKey,
                worth: validation.parsedWorthNow!,
              ),
            ],
            nowOverride: now,
          );
        }

        if (!mounted) return;
        final form = widget.form;
        _closeEdit(true);
        showV3SavingToast(
          context: mounted ? context : null,
          toastHost: form?.toastHost ?? host,
          message: form != null
              ? kSavedChangesToastMessage
              : formatSavingSavedToastMessage(
                  tab: V3SavingTab.sip,
                  isEdit: true,
                ),
          onUndo: () => unawaited(() async {
            if (worthRes != null) {
              await worthRes.undo();
            }
            await editRes.undo();
          }()),
        );
        return;
      }

      if (widget.existingEntry != null) {
        final entry = widget.existingEntry!;
        final cleanOnDate = _effectiveOnDate(today);
        final crossing = _beforeAfterForGoal(
          goalId: _selectedGoalId,
          today: today,
          newAmount: cleanAmount,
          newOnDate: cleanOnDate,
          oldEntry: entry,
        );
        final editRes = await repo.editOneTimeSaving(
          id: entry.id,
          kindKey: cleanKindKey,
          heldWith: cleanHeldWith,
          amount: cleanAmount,
          onDate: cleanOnDate,
          accountRef: effectiveAccountRef,
          clearAccountRef: effectiveAccountRef == null,
          goalRef: _selectedGoalId,
          clearGoalRef: _selectedGoalId == null,
          putInBy: who,
          maturesOn: _maturesOn,
          clearMaturesOn: _maturesOn == null,
          note: _note.trim(),
          clearNote: _note.trim().isEmpty,
          nowOverride: now,
        );

        SavingTypedValuesResult? worthRes;
        if (validation.parsedWorthNow != null) {
          worthRes = await repo.recordTypedValues(
            asOn: cleanOnDate,
            items: <TypedKindValueInput>[
              TypedKindValueInput(
                kindKey: cleanKindKey,
                worth: validation.parsedWorthNow!,
              ),
            ],
            nowOverride: now,
          );
        }

        final reached = crossing == null
            ? null
            : await recordSavingGoalCrossing(
                ref: ref,
                goalId: _selectedGoalId!,
                beforePaise: crossing.$1,
                afterPaise: crossing.$2,
              );

        if (!mounted) return;
        final form = widget.form;
        _closeEdit(true);
        showV3SavingToast(
          context: mounted ? context : null,
          toastHost: form?.toastHost ?? host,
          message: form != null
              ? kSavedChangesToastMessage
              : formatSavingSavedToastMessage(
                  tab: V3SavingTab.oneTime,
                  isEdit: true,
                ),
          onUndo: () => unawaited(() async {
            await reached?.undo();
            if (worthRes != null) {
              await worthRes.undo();
            }
            await editRes.undo();
          }()),
        );
        return;
      }

      if (_tab == V3SavingTab.sip) {
        final res = await repo.addSip(
          kindKey: cleanKindKey,
          heldWith: cleanHeldWith,
          amount: cleanAmount,
          dueDay: _lastDay ? kCommitmentLastDayOfMonth : _dueDay,
          howItGoesIn: _howItGoesIn,
          accountRef: effectiveAccountRef,
          whoPutsIn: who,
          startsOn: _effectiveStartsOn(today),
          remindDaysBefore: _remindDaysBefore,
          goalRef: _selectedGoalId,
          fundName: _fundName.trim(),
          folio: validation.folioEval.sanitizedLast4,
          worthNow: validation.parsedWorthNow,
          isPrivate: widget.isPrivate,
          nowOverride: now,
        );
        if (!mounted) return;
        _closeAdd(res.id);
        showV3SavingToast(
          context: mounted ? context : null,
          toastHost: host,
          message: formatSavingSavedToastMessage(
            tab: V3SavingTab.sip,
            isEdit: false,
          ),
          onUndo: () => unawaited(res.undo()),
        );
      } else {
        final onDate = _effectiveOnDate(today);
        final crossing = _beforeAfterForGoal(
          goalId: _selectedGoalId,
          today: today,
          newAmount: cleanAmount,
          newOnDate: onDate,
        );
        final res = await repo.addOneTimeSaving(
          kindKey: cleanKindKey,
          heldWith: cleanHeldWith,
          amount: cleanAmount,
          onDate: onDate,
          accountRef: effectiveAccountRef,
          goalRef: _selectedGoalId,
          putInBy: who,
          maturesOn: _maturesOn,
          note: _note.trim().isEmpty ? null : _note.trim(),
          worthNow: validation.parsedWorthNow,
          nowOverride: now,
        );
        final reached = crossing == null
            ? null
            : await recordSavingGoalCrossing(
                ref: ref,
                goalId: _selectedGoalId!,
                beforePaise: crossing.$1,
                afterPaise: crossing.$2,
              );
        if (!mounted) return;
        _closeAdd(res.id);
        showV3SavingToast(
          context: mounted ? context : null,
          toastHost: host,
          message: formatSavingSavedToastMessage(
            tab: V3SavingTab.oneTime,
            isEdit: false,
          ),
          onUndo: () => unawaited(() async {
            await reached?.undo();
            await res.undo();
          }()),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleStopSip(DateTime now) async {
    final sip = widget.existingSip;
    if (sip == null || _busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    try {
      await confirmAndStopSip(
        context,
        ref,
        sip: sip,
        now: now,
        toastHost: widget.toastHost ?? V3ToastHost.maybeOf(context),
        onStopped: () {
          if (mounted) _closeEdit(true);
        },
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleDelete(DateTime now) async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    try {
      await confirmAndDeleteSaving(
        context,
        sip: widget.existingSip,
        entry: widget.existingEntry,
        now: now,
        toastHost: widget.form?.pageToastHost ??
            widget.toastHost ??
            V3ToastHost.maybeOf(context),
        onDeleted: () {
          if (!mounted) return;
          final form = widget.form;
          if (form != null) {
            form.closeSheet();
          } else {
            _closeEdit(true);
          }
        },
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildEditTopCaps() {
    final label = widget.existingSip != null
        ? (widget.existingSip!.isStopped ? 'SIP · STOPPED' : 'SIP')
        : 'ONE-TIME';
    return Text(
      label,
      key: V3SavingSheet.editKindCapsKey,
      style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(homeClockNowProvider);
    final today = DateTime(now.year, now.month, now.day);
    final household = _resolveSavingHouseholdContext(ref);
    final visibleKinds = _resolveVisibleKinds(ref);
    final visibleGoals = _resolveVisibleGoals(ref);
    final canDelete = _computeCanDelete(ref);
    final bringInLauncher = ref.watch(v3BringInFlowLauncherProvider);

    final effStartsOn = _effectiveStartsOn(today);
    final effOnDate = _effectiveOnDate(today);
    final effWho = _effectiveWhoPutsIn(household.hasPartner);

    final validation = evaluateSavingForm(
      tab: _tab,
      selectedKindKey: _kindKey,
      rawAmount: _amountController.text,
      dueDay: _lastDay ? kCommitmentLastDayOfMonth : _dueDay,
      startsOn: effStartsOn,
      onDate: effOnDate,
      maturesOn: _maturesOn,
      rawWorthNow: _rawWorthNow,
      rawFolio: _folio,
      today: today,
      isEdit: widget.isEdit,
    );

    final isSip = _tab == V3SavingTab.sip;
    final sheetTitle = widget.isEdit
        ? (isSip ? 'Edit SIP' : 'Edit saving')
        : (isSip ? 'New SIP' : 'One-time saving');
    final sheetSubtitle = isSip
        ? 'Add it once. Cove counts every instalment.'
        : 'Log money you put away. Cove adds it to the total.';
    final saveLabel = widget.isEdit
        ? 'Save changes'
        : (isSip ? 'Save SIP' : 'Save saving');

    final showBringIn = !widget.isEdit &&
        isSip &&
        (widget.showBringInLink ??
            (bringInLauncher != null || widget.onOpenBringIn != null));

    final showCategoryError =
        validation.categoryError != null && _submitAttempted;
    final showAmountError = validation.amountError != null && _submitAttempted;
    final showDateError = validation.dateError != null && _submitAttempted;
    final showMaturesError =
        validation.maturesOnError != null && _submitAttempted;
    final showWorthError = validation.worthNowError != null && _submitAttempted;
    final showFolioError = !validation.folioEval.isValid &&
        validation.folioEval.errorText != null &&
        (validation.folioEval.showImmediately || _submitAttempted);

    final worthParsed = parsePositiveSavingFieldAmount(_rawWorthNow);
    final worthDisplay = worthParsed != null
        ? '${household.currencySymbol}${formatCoveAmount(worthParsed)}'
        : (_rawWorthNow.trim().isEmpty ? 'Add' : _rawWorthNow.trim());

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final chipRunSpacing = textScale > 1.2 ? V3Space.navPadding : 0.0;

    final embedded = widget.form;
    void save() => _handleSave(
          validation: validation,
          now: now,
          today: today,
          hasPartner: household.hasPartner,
        );
    if (embedded != null) {
      embedded.isChanged = () => _hasUnsavedInput;
      embedded.setSave(_busy ? null : save);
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
                key: V3SavingSheet.titleKey,
                style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
              ),
            ),
            const SizedBox(height: V3Space.sheetTopPadding),
          ],
          Text(
            // Figma 692:32904 / 692:32984: the line under the bar.
            embedded == null
                ? sheetSubtitle
                : (isSip
                    ? 'Changes count from the next instalment.'
                    : 'Changes this one saving only.'),
            key: V3SavingSheet.subtitleKey,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          if (showBringIn) ...[
            const SizedBox(height: V3Space.xxs),
            V3SavingQuietLink(
              linkKey: V3SavingSheet.bringInLinkKey,
              label: 'Already investing? Bring it all in',
              onTap: () {
                FocusManager.instance.primaryFocus?.unfocus();
                if (widget.onOpenBringIn != null) {
                  unawaited(widget.onOpenBringIn!(context));
                } else if (bringInLauncher != null) {
                  unawaited(bringInLauncher(context));
                }
              },
            ),
          ],
          SizedBox(height: showBringIn ? V3Space.md : V3Space.lg),
          Text(
            'CATEGORY',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xs),
          _cachedChipRow(
            'kinds',
            '$_kindKey|$chipRunSpacing|'
              '${visibleKinds.map((k) => '${k.key}\u0001${k.name}').join('\u0002')}',
            () => Wrap(
              spacing: V3Space.sm,
              runSpacing: chipRunSpacing,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final kind in visibleKinds)
                  V3Chip(
                    key: V3SavingSheet.kindChipKey(kind.key),
                    label: kind.name,
                    selected: _kindKey == kind.key,
                    onSelected: (_) => setState(() => _kindKey = kind.key),
                  ),
                V3DashedSavingChip(
                  key: V3SavingSheet.addKindChipKey,
                  label: '+ New',
                  semanticLabel: 'Add new saving kind',
                  onTap: _handleAddKindTap,
                ),
              ],
            ),
          ),
          if (showCategoryError) ...[
            const SizedBox(height: V3Space.xs),
            Text(
              validation.categoryError!,
              key: V3SavingSheet.categoryErrorKey,
              style: V3Text.small.copyWith(color: V3Colors.burnt),
            ),
          ],
          const SizedBox(height: V3Space.md),
          V3IncomeUnderlineTextField(
            fieldKey: V3SavingSheet.heldWithInputKey,
            capsLabel: 'HELD WITH',
            semanticLabel: 'Held with',
            hintText: savingHeldWithHintForKind(_kindKey),
            controller: _heldWithController,
            focusNode: _heldWithFocusNode,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: V3Space.pageMargin),
          V3IncomeAmountField(
            fieldKey: V3SavingSheet.amountInputKey,
            capsLabel: isSip ? 'EVERY MONTH' : 'AMOUNT',
            semanticLabel: isSip ? 'Every month amount' : 'Saving amount',
            controller: _amountController,
            focusNode: _amountFocusNode,
            largeFigure: true,
            onChanged: (_) => setState(() {}),
          ),
          if (showAmountError) ...[
            const SizedBox(height: V3Space.xs),
            Text(
              validation.amountError!,
              key: V3SavingSheet.amountErrorKey,
              style: V3Text.small.copyWith(color: V3Colors.burnt),
            ),
          ],
          const SizedBox(height: V3Space.sm),
          if (isSip) ...[
            _stableRow(V3IncomeActionRow(
              rowKey: V3SavingSheet.dueOnRowKey,
              label: 'Due on',
              valueText: formatSavingDueOnEveryMonthValue(
                _dueDay,
                lastDay: _lastDay,
              ),
              showTopBorder: false,
              onTap: () => _openDueOnPicker(today),
            ), today),
            V3PaysFromRow(
              rowKey: V3SavingSheet.paysFromRowKey,
              accounts: widget.accountsOverride == null
                  ? watchPaysFromAccounts(ref, keepId: _accountRef)
                  : paysFromAccounts(
                      accounts: widget.accountsOverride!,
                      incomes: const [],
                      header: ref.watch(v3HomeHeaderProvider),
                      homeCreatorId: null,
                      keepId: _accountRef,
                    ),
              selectedId: _accountRef,
              onPicked: (id) => setState(() {
                _accountRef = id;
                _paidViaUpi = false;
              }),
              onAddAccount: (c) => widget.onAddAccountOverride != null
                  ? widget.onAddAccountOverride!(c, AccountKind.bank)
                  : paysFromAddAccount(c),
            ),
            const SizedBox(height: V3Space.gridGap),
            Text(
              'HOW IT GOES IN',
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.xs),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: chipRunSpacing,
              children: [
                V3Chip(
                  key: V3SavingSheet.autoDebitChipKey,
                  label: 'Auto-debit',
                  selected: _howItGoesIn == SavingHowItGoesIn.auto,
                  onSelected: (_) =>
                      setState(() => _howItGoesIn = SavingHowItGoesIn.auto),
                ),
                V3Chip(
                  key: V3SavingSheet.byYouChipKey,
                  label: 'By you',
                  selected: _howItGoesIn == SavingHowItGoesIn.byYou,
                  onSelected: (_) =>
                      setState(() => _howItGoesIn = SavingHowItGoesIn.byYou),
                ),
              ],
            ),
            const SizedBox(height: V3Space.gridGap),
            _stableRow(V3IncomeActionRow(
              rowKey: V3SavingSheet.whoPutsInRowKey,
              label: 'Who puts in',
              valueText: formatSavingWhoPutsInValue(
                whoPutsIn: effWho,
                partnerName: household.partnerName,
                amount: validation.parsedAmount,
                hasPartner: household.hasPartner,
                currencySymbol: household.currencySymbol,
              ),
              showTopBorder: true,
              onTap: () => _openWhoPutsInPicker(
                hasPartner: household.hasPartner,
                partnerName: household.partnerName,
                currencySymbol: household.currencySymbol,
                parsedAmount: validation.parsedAmount,
              ),
            ), validation.parsedAmount),
            _stableRow(V3IncomeActionRow(
              rowKey: V3SavingSheet.startsRowKey,
              label: 'Starts',
              valueText: isValidSavingDateKey(effStartsOn)
                  ? formatSavingShortWeekdayDate(
                      parseCommitmentDateKey(effStartsOn),
                      referenceYear: today.year,
                    )
                  : effStartsOn,
              showTopBorder: true,
              onTap: () => _openStartsPicker(today),
            ), today),
            if (showDateError) ...[
              const SizedBox(height: V3Space.xxs),
              Text(
                validation.dateError!,
                key: V3SavingSheet.dateErrorKey,
                style: V3Text.small.copyWith(color: V3Colors.burnt),
              ),
            ],
            _stableRow(V3IncomeActionRow(
              rowKey: V3SavingSheet.remindMeRowKey,
              label: 'Remind me',
              valueText: formatSavingRemindMeLabel(_remindDaysBefore),
              showTopBorder: true,
              onTap: () => _openRemindMePicker(today),
            )),
            const SizedBox(height: V3Space.xxs),
            Text(
              formatSavingHowItGoesInLine(_howItGoesIn),
              key: V3SavingSheet.howItGoesInLineKey,
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
          ] else ...[
            _stableRow(V3IncomeActionRow(
              rowKey: V3SavingSheet.onDateRowKey,
              label: 'On',
              valueText: formatSavingOnDateValue(
                dateKey: effOnDate,
                today: today,
              ),
              showTopBorder: false,
              onTap: () => _openOnDatePicker(today),
            ), today),
            if (showDateError) ...[
              const SizedBox(height: V3Space.xxs),
              Text(
                validation.dateError!,
                key: V3SavingSheet.dateErrorKey,
                style: V3Text.small.copyWith(color: V3Colors.burnt),
              ),
            ],
            const SizedBox(height: V3Space.gridGap),
            _cachedChipRow(
              'one_time_accounts',
              '$_accountRef|$_paidViaUpi',
              () => V3AccountChips(
                key: V3SavingSheet.accountChipsKey,
                place: AccountChipPlace.saving,
                selectedAccountId: _paidViaUpi ? null : _accountRef,
                accountsOverride: widget.accountsOverride,
                onAddAccountOverride: widget.onAddAccountOverride,
                toastHost: widget.toastHost,
                leadingChips: <Widget>[
                  V3Chip(
                    key: V3SavingSheet.upiChipKey,
                    label: 'UPI',
                    selected: _paidViaUpi,
                    onSelected: (_) => setState(() {
                      _paidViaUpi = !_paidViaUpi;
                      if (_paidViaUpi) {
                        _accountRef = null;
                      }
                    }),
                  ),
                ],
                onSelected: (nextId) => setState(() {
                  _accountRef = nextId;
                  if (nextId != null) {
                    _paidViaUpi = false;
                  }
                }),
              ),
            ),
            const SizedBox(height: V3Space.gridGap),
            _stableRow(V3IncomeActionRow(
              rowKey: V3SavingSheet.whoPutsInRowKey,
              label: 'Who puts in',
              valueText: formatSavingWhoPutsInValue(
                whoPutsIn: effWho,
                partnerName: household.partnerName,
                amount: validation.parsedAmount,
                hasPartner: household.hasPartner,
                currencySymbol: household.currencySymbol,
              ),
              showTopBorder: true,
              onTap: () => _openWhoPutsInPicker(
                hasPartner: household.hasPartner,
                partnerName: household.partnerName,
                currencySymbol: household.currencySymbol,
                parsedAmount: validation.parsedAmount,
              ),
            ), validation.parsedAmount),
          ],
          if (widget.isEdit) ...[
            // V3.16e: Edit SIP / Edit one-time show the goals as chips
            // (692:32904, 692:32984); Add keeps the Goal picker (change 67).
            const SizedBox(height: V3Space.lg),
            Text(
              'GOAL · OPTIONAL',
              key: V3SavingSheet.goalHeaderKey,
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.xs),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: chipRunSpacing,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                V3Chip(
                  key: V3SavingSheet.noGoalChipKey,
                  label: 'No goal',
                  selected: _selectedGoalId == null,
                  onSelected: (_) => setState(() => _selectedGoalId = null),
                ),
                for (final goal in visibleGoals)
                  V3Chip(
                    key: V3SavingSheet.goalChipKey(goal.id),
                    label: goal.name,
                    selected: _selectedGoalId == goal.id,
                    onSelected: (_) =>
                        setState(() => _selectedGoalId = goal.id),
                  ),
                V3DashedSavingChip(
                  key: V3SavingSheet.newGoalChipKey,
                  label: '+ New goal',
                  semanticLabel: 'Add new goal',
                  onTap: () => _handleAddGoalTap(now),
                ),
              ],
            ),
          ] else
          _stableRow(V3IncomeActionRow(
            rowKey: V3SavingSheet.goalRowKey,
            label: 'Goal',
            valueText: _goalName(visibleGoals) ?? 'No goal',
            showTopBorder: true,
            onTap: () => _openGoalPicker(visibleGoals, now),
          ), '$now|${visibleGoals.length}'),
          if (!isSip && !widget.isEdit) ...[
            const SizedBox(height: V3Space.sm),
            Text(
              kOneTimeGoalOptionalHelperLine,
              key: V3SavingSheet.oneTimeGoalHelperKey,
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
          ],
          const SizedBox(height: V3Space.lg),
          Text(
            'OPTIONAL',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          if (isSip) ...[
            _stableRow(V3IncomeActionRow(
              rowKey: V3SavingSheet.fundNameRowKey,
              label: 'Fund name',
              valueText:
                  _fundName.trim().isEmpty ? 'Add' : _fundName.trim(),
              isPlaceholder: _fundName.trim().isEmpty,
              showTopBorder: false,
              onTap: _openFundNameSheet,
            )),
            _stableRow(V3IncomeActionRow(
              rowKey: V3SavingSheet.worthNowRowKey,
              label: 'Worth now',
              valueText: worthDisplay,
              isPlaceholder: _rawWorthNow.trim().isEmpty,
              showTopBorder: true,
              onTap: _openWorthNowSheet,
            )),
            if (showWorthError) ...[
              const SizedBox(height: V3Space.xxs),
              Text(
                validation.worthNowError!,
                key: V3SavingSheet.worthNowErrorKey,
                style: V3Text.small.copyWith(color: V3Colors.burnt),
              ),
            ],
            _stableRow(V3IncomeActionRow(
              rowKey: V3SavingSheet.folioRowKey,
              label: 'Folio number',
              valueText:
                  _folio.trim().isEmpty ? 'Add' : '··${_folio.trim()}',
              isPlaceholder: _folio.trim().isEmpty,
              showTopBorder: true,
              onTap: _openFolioSheet,
            )),
            if (showFolioError) ...[
              const SizedBox(height: V3Space.xxs),
              V3InlineMonoText(
                key: V3SavingSheet.folioErrorKey,
                text: validation.folioEval.errorText!,
                proseStyle: V3Text.small.copyWith(color: V3Colors.burnt),
                monoStyle: V3Text.small.copyWith(
                  fontFamily: V3Text.monoFamily,
                  fontWeight: FontWeight.w400,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: V3Colors.burnt,
                ),
              ),
            ],
          ] else ...[
            _stableRow(V3IncomeActionRow(
              rowKey: V3SavingSheet.maturesOnRowKey,
              label: 'Matures on',
              valueText: formatSavingMaturesOnValue(_maturesOn),
              isPlaceholder: _maturesOn == null,
              showTopBorder: false,
              onTap: () => _openMaturesOnPicker(today),
            ), today),
            if (showMaturesError) ...[
              const SizedBox(height: V3Space.xxs),
              Text(
                validation.maturesOnError!,
                key: V3SavingSheet.maturesOnErrorKey,
                style: V3Text.small.copyWith(color: V3Colors.burnt),
              ),
            ],
            _stableRow(V3IncomeActionRow(
              rowKey: V3SavingSheet.noteRowKey,
              label: 'Note',
              valueText: _note.trim().isEmpty ? 'Add' : _note.trim(),
              isPlaceholder: _note.trim().isEmpty,
              showTopBorder: true,
              onTap: _openNoteSheet,
            )),
            _stableRow(V3IncomeActionRow(
              rowKey: V3SavingSheet.worthNowRowKey,
              label: 'Worth now',
              valueText: worthDisplay,
              isPlaceholder: _rawWorthNow.trim().isEmpty,
              showTopBorder: true,
              onTap: _openWorthNowSheet,
            )),
            if (showWorthError) ...[
              const SizedBox(height: V3Space.xxs),
              Text(
                validation.worthNowError!,
                key: V3SavingSheet.worthNowErrorKey,
                style: V3Text.small.copyWith(color: V3Colors.burnt),
              ),
            ],
          ],
          const SizedBox(height: V3Space.lg),
          if (embedded == null)
            V3Button.primary(
              key: V3SavingSheet.saveButtonKey,
              label: saveLabel,
              expand: true,
              onPressed: _busy ? null : save,
            ),
          if (widget.existingSip != null && widget.existingSip!.isActive) ...[
            const SizedBox(height: V3Space.md),
            DecoratedBox(
              decoration: CoveShape.decoration(
                V3Radius.button,
                color: V3Colors.paper,
                smoothing: V3Radius.smoothing,
              ),
              child: V3Button.secondary(
                key: V3SavingSheet.stopSipButtonKey,
                label: 'Stop this SIP',
                outlined: true,
                expand: true,
                onPressed: _busy ? null : () => _handleStopSip(now),
              ),
            ),
          ],
          if (widget.isEdit && canDelete) ...[
            const SizedBox(height: V3Space.sm),
            V3DeleteLink(
              buttonKey: V3SavingSheet.deleteButtonKey,
              label: widget.existingSip != null
                  ? 'Delete this SIP'
                  : 'Delete this saving',
              onPressed: _busy ? null : () => _handleDelete(now),
            ),
          ],
        ],
      );

    if (embedded != null) {
      return KeyedSubtree(
        key: V3SavingSheet.sheetKey,
        child: v3EmbeddedFormPadding(column),
      );
    }

    return V3SavingSheetShell(
      key: V3SavingSheet.sheetKey,
      // ARTWORK MISSING: 486:25574, the SIP header's envelope is not
      // on the illustration sheet, so SIP keeps the repeat line icon.
      iconKey: isSip ? V3IconKey.repeat : V3IconKey.savings,
      art: isSip
          ? null
          : const V3Illustration(V3Art.savings, size: V3Size.addHeaderArt),
      onBack: widget.onBack,
      topTrailing: widget.isEdit
          ? _buildEditTopCaps()
          : V3SavingTabSwitch(
              selected: _tab,
              onChanged: (nextTab) {
                if (_tab == nextTab) return;
                FocusManager.instance.primaryFocus?.unfocus();
                setState(() => _tab = nextTab);
              },
            ),
      hasUnsavedInput: _hasUnsavedInput,
      onCloseConfirmed: () =>
          widget.isEdit ? _closeEdit(false) : _closeAdd(null),
      child: column,
    );
  }
}

// =============================================================================
// 2. NEW GOAL / EDIT GOAL SHEET (`V3.6c` items 2 & 4; Figma `486:25831`)
// =============================================================================

/// Cove v3 **New goal / Edit goal** bottom sheet (`V3.6c` items 2 & 4; Figma
/// `486:25831` `Add · New goal`):
///
/// - Title & subtitle: `"New goal"` / `"Edit goal"`,
///   `"Name it and set the amount. Cove works out the rest."`
/// - `NAME`, `HOW MUCH` (`17dp` mono amount), `"By when"` (`"Dec 2027"` /
///   `"No date"`), `"No date? Leave it, and Cove just counts what goes in."`,
///   `"Who puts in"` (`"Both of you"` / `"You"` / partner), live white `r14`
///   `"PUT IN EVERY MONTH"` & `"EACH"` card (`computeNewGoalHelper`),
///   `OPTIONAL` (`"Already saved for it"` writing a `'bring_in'` entry against
///   the goal, `"Note"`), `"Save goal"`, and `"Save and set up a SIP for it →"`.
class V3GoalSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>('v3_goal_sheet');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_goal_sheet_title');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_goal_sheet_subtitle');
  static const ValueKey<String> editCapsKey =
      ValueKey<String>('v3_goal_sheet_edit_caps');
  static const ValueKey<String> nameInputKey =
      ValueKey<String>('v3_goal_name_input');
  static const ValueKey<String> nameErrorKey =
      ValueKey<String>('v3_goal_name_error');
  static const ValueKey<String> amountInputKey =
      ValueKey<String>('v3_goal_amount_input');
  static const ValueKey<String> amountErrorKey =
      ValueKey<String>('v3_goal_amount_error');
  static const ValueKey<String> byWhenRowKey =
      ValueKey<String>('v3_goal_by_when_row');
  static const ValueKey<String> byWhenErrorKey =
      ValueKey<String>('v3_goal_by_when_error');
  static const ValueKey<String> noDateLineKey =
      ValueKey<String>('v3_goal_no_date_line');
  static const ValueKey<String> whoPutsInRowKey =
      ValueKey<String>('v3_goal_who_puts_in_row');
  static const ValueKey<String> liveCardKey =
      ValueKey<String>('v3_goal_live_card');
  static const ValueKey<String> liveEveryMonthValueKey =
      ValueKey<String>('v3_goal_live_every_month_value');
  static const ValueKey<String> liveEachValueKey =
      ValueKey<String>('v3_goal_live_each_value');
  static const ValueKey<String> liveSublineKey =
      ValueKey<String>('v3_goal_live_subline');
  static const ValueKey<String> alreadySavedRowKey =
      ValueKey<String>('v3_goal_already_saved_row');
  static const ValueKey<String> alreadySavedErrorKey =
      ValueKey<String>('v3_goal_already_saved_error');
  static const ValueKey<String> noteRowKey =
      ValueKey<String>('v3_goal_note_row');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_goal_save_button');
  static const ValueKey<String> saveAndSetupSipLinkKey =
      ValueKey<String>('v3_goal_save_and_setup_sip_link');
  /// Change 49: **Stop the ₹… a month** and **Close this goal**, ink links
  /// above Delete this goal.
  static const ValueKey<String> stopPutInLinkKey =
      ValueKey<String>('v3_goal_stop_put_in_link');
  static const ValueKey<String> closeGoalLinkKey =
      ValueKey<String>('v3_goal_close_link');
  static const ValueKey<String> deleteButtonKey =
      ValueKey<String>('v3_goal_delete_button');

  final LocalSavingGoal? existingGoal;
  final V3AddGoalDraft? initialDraft;
  final bool showSipFollowUp;
  final bool? canDeleteOverride;
  final Future<String?> Function(LocalSavingGoal draftGoal)? onCreateOverride;
  final Future<void> Function(BuildContext context, String createdGoalId)?
      onOpenSipForGoalOverride;
  final V3ToastHostState? toastHost;
  final ValueChanged<String?>? onAddCompleted;
  final ValueChanged<bool>? onEditCompleted;

  /// V3.14e: Edit goal inside the goal's item sheet (change 44): no big
  /// title and no bottom Save; the sheet's bar saves.
  final V3ItemForm? form;

  const V3GoalSheet({
    super.key,
    this.form,
    this.existingGoal,
    this.initialDraft,
    this.showSipFollowUp = true,
    this.canDeleteOverride,
    this.onCreateOverride,
    this.onOpenSipForGoalOverride,
    this.toastHost,
    this.onAddCompleted,
    this.onEditCompleted,
  });

  bool get isEdit => existingGoal != null;

  static Future<String?> showAdd({
    required BuildContext context,
    V3AddGoalDraft? initialDraft,
    bool showSipFollowUp = true,
    Future<String?> Function(LocalSavingGoal draftGoal)? onCreateOverride,
    V3ToastHostState? toastHost,
  }) {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<String>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Close new goal',
      builder: (dialogContext) => _buildSavingModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_goal_sheet_scrim',
        sheet: V3GoalSheet(
          initialDraft: initialDraft,
          showSipFollowUp: showSipFollowUp,
          onCreateOverride: onCreateOverride,
          toastHost: resolvedHost,
          onAddCompleted: (goalId) => Navigator.of(dialogContext).pop(goalId),
        ),
      ),
    );
  }

  static Future<bool> showEdit({
    required BuildContext context,
    required LocalSavingGoal goal,
    V3ToastHostState? toastHost,
  }) async {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Close edit goal',
      builder: (dialogContext) => _buildSavingModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_edit_goal_sheet_scrim',
        sheet: V3GoalSheet(
          existingGoal: goal,
          showSipFollowUp: false,
          toastHost: resolvedHost,
          onEditCompleted: (changed) =>
              Navigator.of(dialogContext).pop(changed),
        ),
      ),
    );
    return result == true;
  }

  @override
  ConsumerState<V3GoalSheet> createState() => _V3GoalSheetState();
}

class _V3GoalSheetState extends ConsumerState<V3GoalSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final FocusNode _nameFocusNode;
  late final FocusNode _amountFocusNode;

  bool _targetMonthInitialized = false;
  String? _targetMonth;
  late SavingPutInBy? _explicitWhoPutsIn;
  late String _rawAlreadySaved;
  late String _note;

  late final String _initialName;
  late final String _initialRawAmount;
  String? _initialTargetMonth;
  late final SavingPutInBy? _initialExplicitWho;
  late final String _initialRawAlreadySaved;
  late final String _initialNote;

  bool _submitAttempted = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingGoal;
    final draft = widget.initialDraft;

    if (existing != null) {
      _nameController = TextEditingController(text: existing.name);
      _amountController = TextEditingController(
        text: formatSavingAmountForField(existing.targetAmount),
      );
      _targetMonth = existing.targetMonth;
      _initialTargetMonth = existing.targetMonth;
      _targetMonthInitialized = true;
      _explicitWhoPutsIn = savingPutInByForViewerRole(
        SavingPutInBy.fromWire(existing.putInBy),
        ref.read(v3ViewerCommitmentRoleProvider),
      );
      _rawAlreadySaved = '';
      _note = existing.note ?? '';
    } else {
      _nameController = TextEditingController(text: draft?.name ?? '');
      _amountController = TextEditingController(
        text: formatSavingPrefillAmount(draft?.rawAmount ?? ''),
      );
      if (draft != null && draft.clearTargetMonth) {
        _targetMonth = null;
        _initialTargetMonth = null;
        _targetMonthInitialized = true;
      } else if (draft != null && draft.targetMonth != null) {
        _targetMonth = draft.targetMonth;
        _initialTargetMonth = draft.targetMonth;
        _targetMonthInitialized = true;
      }
      _explicitWhoPutsIn = draft?.whoPutsIn;
      _rawAlreadySaved =
          formatSavingPrefillAmount(draft?.rawAlreadySaved ?? '');
      _note = draft?.note ?? '';
    }

    _initialName = _nameController.text;
    _initialRawAmount = _amountController.text;
    _initialExplicitWho = _explicitWhoPutsIn;
    _initialRawAlreadySaved = _rawAlreadySaved;
    _initialNote = _note;

    _nameFocusNode = FocusNode()..addListener(_onFocusChange);
    _amountFocusNode = FocusNode()..addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _nameFocusNode.dispose();
    _amountFocusNode.dispose();
    super.dispose();
  }

  void _ensureDefaultTargetMonth(DateTime today) {
    if (_targetMonthInitialized) return;
    final defaultKey = '${(today.year + 1).toString().padLeft(4, '0')}-12';
    _targetMonth = defaultKey;
    _initialTargetMonth = defaultKey;
    _targetMonthInitialized = true;
  }

  SavingPutInBy _effectiveWhoPutsIn(bool hasPartner) {
    if (!hasPartner) return SavingPutInBy.you;
    return _explicitWhoPutsIn ?? SavingPutInBy.both;
  }

  bool get _hasUnsavedInput {
    if (_nameController.text.trim() != _initialName.trim()) return true;
    if (_amountController.text.trim() != _initialRawAmount.trim()) return true;
    if (_targetMonth != _initialTargetMonth) return true;
    if (_explicitWhoPutsIn != _initialExplicitWho) return true;
    if (_rawAlreadySaved.trim() != _initialRawAlreadySaved.trim()) return true;
    if (_note.trim() != _initialNote.trim()) return true;
    return false;
  }

  void _closeAdd([String? goalId]) {
    if (widget.onAddCompleted != null) {
      widget.onAddCompleted!(goalId);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(goalId);
    }
  }

  void _closeEdit(bool changed) {
    final form = widget.form;
    if (form != null) {
      // V3.14e: Save, Stop and Close land on the view (44).
      form.saved();
      return;
    }
    if (widget.onEditCompleted != null) {
      widget.onEditCompleted!(changed);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(changed);
    }
  }

  bool _computeCanDeleteGoal(WidgetRef ref) {
    if (widget.canDeleteOverride != null) return widget.canDeleteOverride!;
    final existing = widget.existingGoal;
    if (existing == null) return false;
    final goalId = existing.id;

    for (final e in ref.watch(v3SavingEntriesProvider)) {
      if (e.goalRef == goalId) return false;
    }
    for (final p in ref.watch(v3FilteredSavingPlansProvider)) {
      if (p.goalRef == goalId) return false;
    }
    final incomes = ref.watch(activeHomeIncomesProvider).value ??
        const <LocalIncome>[];
    for (final inc in incomes) {
      if (inc.goalRef == goalId) return false;
    }
    final allocations = ref.watch(activeHomePayAllocationsProvider).value ??
        const <LocalPayAllocation>[];
    for (final alloc in allocations) {
      if (alloc.goalRef == goalId) return false;
    }
    return true;
  }

  Future<void> _openByWhenPicker({
    required DateTime today,
    required double targetAmount,
    required double alreadySavedAmount,
    required SavingPutInBy who,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await showV3ByWhenPicker(
      context,
      monthKey: _targetMonth,
      left: (targetAmount - alreadySavedAmount).clamp(0, double.infinity),
      today: today,
    );
    if (!mounted || res == null) return;
    setState(() => _targetMonth = res.monthKey);
  }

  Future<void> _openWhoPutsInPicker({
    required bool hasPartner,
    required String partnerName,
    required String currencySymbol,
    required double? monthlyAmount,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await pickSavingWhoPutsIn(
      context,
      ref,
      current: _effectiveWhoPutsIn(hasPartner),
      hasPartner: hasPartner,
      partnerName: partnerName,
      amount: monthlyAmount,
      monthly: true,
    );
    if (!mounted || picked == null) return;
    setState(() => _explicitWhoPutsIn = picked);
  }

  Future<void> _openAlreadySavedSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await V3SavingAmountInputSheet.show(
      context: context,
      title: 'Already saved for it',
      capsLabel: 'ALREADY SAVED',
      initialRawAmount: _rawAlreadySaved,
    );
    if (!mounted || res == null) return;
    setState(() => _rawAlreadySaved = res);
  }

  Future<void> _openNoteSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await V3IncomeNoteSheet.show(
      context: context,
      initialNote: _note,
    );
    if (!mounted || res == null) return;
    setState(() => _note = res);
  }

  Future<void> _handleSave({
    required V3GoalFormValidation validation,
    required DateTime now,
    required DateTime today,
    required bool hasPartner,
    required bool openSipAfterSave,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!validation.isValid) {
      setState(() => _submitAttempted = true);
      return;
    }
    if (_busy) return;

    setState(() => _busy = true);
    try {
      // Stored as the household's word (`V3.15a`).
      final who = savingPutInByForViewerRole(
        _effectiveWhoPutsIn(hasPartner),
        ref.read(v3ViewerCommitmentRoleProvider),
      );
      final host = widget.toastHost ?? V3ToastHost.maybeOf(context);
      final rootNavContext = Navigator.of(context, rootNavigator: true).context;

      if (widget.onCreateOverride != null && !widget.isEdit) {
        final nowUtc = now.toUtc();
        final draftGoal = LocalSavingGoal(
          id: 'ephemeral_goal_${nowUtc.microsecondsSinceEpoch}',
          homeId: 'preview_home',
          name: validation.cleanName,
          targetAmount: validation.parsedTargetAmount!,
          targetMonth: validation.cleanTargetMonth,
          putInBy: who.wireValue,
          isEmergencyFund: (widget.initialDraft?.isEmergencyFund == true) ||
              validation.cleanName.toLowerCase() == 'emergency fund',
          startedOn: formatSavingDateKey(today),
          note: _note.trim().isEmpty ? null : _note.trim(),
          reachedOn: null,
          usedOn: null,
          closedAt: null,
          createdAt: nowUtc,
          createdBy: 'local_user',
          updatedAt: nowUtc,
        );
        final customId = await widget.onCreateOverride!(draftGoal);
        if (!mounted) return;
        _closeAdd(customId);
        return;
      }

      final repo = ref.read(savingsRepositoryProvider);
      if (widget.existingGoal != null) {
        final existing = widget.existingGoal!;
        final res = await repo.editGoal(
          id: existing.id,
          name: validation.cleanName,
          targetAmount: validation.parsedTargetAmount!,
          targetMonth: validation.cleanTargetMonth,
          clearTargetMonth: validation.cleanTargetMonth == null,
          putInBy: who,
          note: _note.trim(),
          clearNote: _note.trim().isEmpty,
          nowOverride: now,
        );
        if (!mounted) return;
        final form = widget.form;
        _closeEdit(true);
        showV3SavingToast(
          context: mounted ? context : null,
          toastHost: form?.toastHost ?? host,
          message: form != null
              ? kSavedChangesToastMessage
              : kGoalEditedToastMessage,
          onUndo: () => unawaited(res.undo()),
        );
        return;
      }

      final isEf = (widget.initialDraft?.isEmergencyFund == true) ||
          validation.cleanName.toLowerCase() == 'emergency fund';
      final res = await repo.addGoal(
        name: validation.cleanName,
        targetAmount: validation.parsedTargetAmount!,
        targetMonth: validation.cleanTargetMonth,
        putInBy: who,
        isEmergencyFund: isEf,
        startedOn: formatSavingDateKey(today),
        note: _note.trim().isEmpty ? null : _note.trim(),
        alreadySavedAmount: validation.parsedAlreadySaved,
        nowOverride: now,
      );
      if (!mounted) return;
      _closeAdd(res.id);
      showV3SavingToast(
        context: mounted ? context : null,
        toastHost: host,
        message: kGoalSavedToastMessage,
        onUndo: () => unawaited(res.undo()),
      );

      if (openSipAfterSave) {
        if (widget.onOpenSipForGoalOverride != null && rootNavContext.mounted) {
          unawaited(widget.onOpenSipForGoalOverride!(rootNavContext, res.id));
        } else if (rootNavContext.mounted) {
          unawaited(
            openAddSaving(
              rootNavContext,
              tab: V3SavingTab.sip,
              goalId: res.id,
              toastHost: host,
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Change 49: the running put-in's **Stop the ₹15,000 a month** (only while
  /// one runs) and **Close this goal** (while the goal is open and not
  /// reached, as on the goal page). Both call the existing actions.
  List<Widget> _buildGoalLinks(BuildContext context, DateTime now) {
    final existing = widget.existingGoal;
    if (existing == null) return const [];
    final goal = ref.watch(v3GoalMathsByIdProvider(existing.id));
    if (goal == null || goal.isClosed) return const [];
    final running = goal.hasActiveSip
        ? goal.linkedSips.where((s) => s.isActive).firstOrNull
        : null;
    final symbol = ref.watch(currencyPreferenceProvider).symbol;
    final host = widget.toastHost ?? V3ToastHost.maybeOf(context);
    final linkStyle = V3Text.rowTitle
        .copyWith(color: V3Colors.ink)
        .resolveBold(context);
    return [
      const SizedBox(height: V3Space.sm),
      if (running != null) ...[
        Builder(
          builder: (context) {
            final label =
                'Stop the ${formatCoveAmount(running.amount, symbol: symbol)} a month';
            return V3ConfirmLink(
              buttonKey: V3GoalSheet.stopPutInLinkKey,
              label: label,
              onPressed: _busy
                  ? null
                  : () => unawaited(
                      confirmAndStopSip(
                        context,
                        ref,
                        sip: running,
                        now: now,
                        toastHost: host,
                        onStopped: () {
                          if (mounted) _closeEdit(true);
                        },
                      ),
                    ),
              child: V3InlineMonoText(
                text: label,
                textAlign: TextAlign.center,
                proseStyle: linkStyle,
                monoStyle: linkStyle.copyWith(
                  fontFamily: V3Text.monoFamily,
                  fontWeight: FontWeight.w400,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            );
          },
        ),
      ],
      if (!goal.isReached)
        V3ConfirmLink(
          buttonKey: V3GoalSheet.closeGoalLinkKey,
          label: 'Close this goal',
          onPressed: _busy
              ? null
              : () => unawaited(
                  confirmAndCloseGoal(
                    context,
                    ref,
                    goalId: existing.id,
                    toastHost: host,
                    onClosed: () {
                      if (mounted) _closeEdit(true);
                    },
                  ),
                ),
        ),
    ];
  }

  Future<void> _handleDeleteGoal(DateTime now) async {
    final existing = widget.existingGoal;
    if (existing == null || _busy) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final confirmed = await V3DeleteConfirm.ask(
      context,
      kind: V3DeleteKind.goal,
      name: existing.name,
      popupKey: V3DeleteSavingConfirmSheet.sheetKey,
      yesKey: V3DeleteSavingConfirmSheet.confirmButtonKey,
      noKey: V3DeleteSavingConfirmSheet.keepButtonKey,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      final repo = ref.read(savingsRepositoryProvider);
      final host = widget.toastHost ?? V3ToastHost.maybeOf(context);
      final res = await repo.deleteGoal(
        id: existing.id,
        nowOverride: now,
      );
      if (!mounted) return;
      if (res.didDelete) {
        final form = widget.form;
        if (form != null) {
          form.closeSheet();
        } else {
          _closeEdit(true);
        }
        showV3SavingToast(
          context: mounted ? context : null,
          toastHost: form?.pageToastHost ?? host,
          message: kGoalDeletedToastMessage,
          onUndo: () => unawaited(res.undo()),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildLiveFigurePair(
    BuildContext context, {
    required Key valueKey,
    required String currencySymbol,
    required double amount,
  }) {
    final rupeeStyle = V3Text.monoRow
        .copyWith(
          fontWeight: FontWeight.w500,
          color: V3Colors.ink,
        )
        .resolveBold(context);
    final digitStyle = V3Text.planTitle
        .copyWith(
          fontFamily: V3Text.monoFamily,
          fontWeight: FontWeight.w400,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: V3Colors.ink,
        )
        .resolveBold(context);

    return Row(
      key: valueKey,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(currencySymbol, style: rupeeStyle),
        const SizedBox(width: V3Space.xxs),
        Flexible(
          child: Text(
            formatCoveAmount(amount, compact: false),
            style: digitStyle,
          ),
        ),
      ],
    );
  }

  Widget _buildLiveMonthlyCard(
    BuildContext context, {
    required V3NewGoalHelper helper,
    required bool showEach,
    required String currencySymbol,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final stackColumns = textScale > 1.35 || viewportWidth < 340.0;

    final everyMonthCol = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PUT IN EVERY MONTH',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.xs),
        _buildLiveFigurePair(
          context,
          valueKey: V3GoalSheet.liveEveryMonthValueKey,
          currencySymbol: currencySymbol,
          amount: helper.everyMonth ?? 0.0,
        ),
      ],
    );

    final Widget? eachCol = (showEach && helper.each != null)
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: stackColumns
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.end,
            children: [
              Text(
                'EACH',
                style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              ),
              const SizedBox(height: V3Space.xs),
              _buildLiveFigurePair(
                context,
                valueKey: V3GoalSheet.liveEachValueKey,
                currencySymbol: currencySymbol,
                amount: helper.each!,
              ),
            ],
          )
        : null;

    return DecoratedBox(
      key: V3GoalSheet.liveCardKey,
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.all(V3Space.cardPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (eachCol == null)
              everyMonthCol
            else
              CoveReflowRow(
                allowStack: stackColumns,
                trailingGap: V3Space.md,
                stackGap: V3Space.sm,
                body: everyMonthCol,
                trailing: eachCol,
              ),
            const SizedBox(height: V3Space.sm),
            V3InlineMonoText(
              key: V3GoalSheet.liveSublineKey,
              text: helper.subline,
              proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.small.copyWith(
                fontFamily: V3Text.monoFamily,
                fontWeight: FontWeight.w400,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: V3Colors.graphite,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(homeClockNowProvider);
    final today = DateTime(now.year, now.month, now.day);
    _ensureDefaultTargetMonth(today);

    final household = _resolveSavingHouseholdContext(ref);
    final effWho = _effectiveWhoPutsIn(household.hasPartner);
    final canDelete = _computeCanDeleteGoal(ref);

    final validation = evaluateGoalForm(
      rawName: _nameController.text,
      rawTargetAmount: _amountController.text,
      targetMonth: _targetMonth,
      rawAlreadySaved: _rawAlreadySaved,
      today: today,
      isEdit: widget.isEdit,
      existingTargetMonth: widget.existingGoal?.targetMonth,
    );

    final existingGoalReadModel = widget.existingGoal != null
        ? ref.watch(v3SavingGoalByIdProvider(widget.existingGoal!.id))
        : null;
    final alreadySavedForHelper = widget.isEdit
        ? (existingGoalReadModel != null
            ? paiseToSavingRupees(existingGoalReadModel.netPutInPaise)
            : 0.0)
        : (validation.parsedAlreadySaved ?? 0.0);

    final helper = computeNewGoalHelper(
      targetAmount: validation.parsedTargetAmount ?? 0.0,
      targetMonth: _targetMonth,
      putInBy: effWho,
      now: today,
      alreadySavedAmount: alreadySavedForHelper,
    );

    final showNameError = validation.nameError != null && _submitAttempted;
    final showAmountError = validation.amountError != null && _submitAttempted;
    final showByWhenError =
        validation.targetMonthError != null && _submitAttempted;
    final showAlreadySavedError =
        validation.alreadySavedError != null && _submitAttempted;

    final alreadySavedParsed =
        parsePositiveSavingFieldAmount(_rawAlreadySaved);
    final alreadySavedDisplay = alreadySavedParsed != null
        ? '${household.currencySymbol}${formatCoveAmount(alreadySavedParsed)}'
        : (_rawAlreadySaved.trim().isEmpty ? 'Add' : _rawAlreadySaved.trim());

    final embedded = widget.form;
    void save() => _handleSave(
          validation: validation,
          now: now,
          today: today,
          hasPartner: household.hasPartner,
          openSipAfterSave: false,
        );
    if (embedded != null) {
      embedded.isChanged = () => _hasUnsavedInput;
      embedded.setSave(_busy ? null : save);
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
                widget.isEdit ? 'Edit goal' : 'New goal',
                key: V3GoalSheet.titleKey,
                style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
              ),
            ),
            const SizedBox(height: V3Space.sheetTopPadding),
          ],
          Text(
            // Figma 692:30424: the line under Cancel · Edit goal · Save.
            embedded != null
                ? 'What you’ve saved so far stays.'
                : 'Name it and set the amount. Cove works out the rest.',
            key: V3GoalSheet.subtitleKey,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.lg),
          V3IncomeUnderlineTextField(
            fieldKey: V3GoalSheet.nameInputKey,
            capsLabel: 'NAME',
            semanticLabel: 'Goal name',
            hintText: 'Europe trip',
            controller: _nameController,
            focusNode: _nameFocusNode,
            onChanged: (_) => setState(() {}),
          ),
          if (showNameError) ...[
            const SizedBox(height: V3Space.xs),
            Text(
              validation.nameError!,
              key: V3GoalSheet.nameErrorKey,
              style: V3Text.small.copyWith(color: V3Colors.burnt),
            ),
          ],
          const SizedBox(height: V3Space.pageMargin),
          V3IncomeAmountField(
            fieldKey: V3GoalSheet.amountInputKey,
            capsLabel: 'HOW MUCH',
            semanticLabel: 'How much',
            controller: _amountController,
            focusNode: _amountFocusNode,
            largeFigure: false,
            onChanged: (_) => setState(() {}),
          ),
          if (showAmountError) ...[
            const SizedBox(height: V3Space.xs),
            Text(
              validation.amountError!,
              key: V3GoalSheet.amountErrorKey,
              style: V3Text.small.copyWith(color: V3Colors.burnt),
            ),
          ],
          const SizedBox(height: V3Space.sm),
          V3IncomeActionRow(
            rowKey: V3GoalSheet.byWhenRowKey,
            label: 'By when',
            valueText: formatSavingGoalByWhenValue(_targetMonth),
            showTopBorder: false,
            onTap: () => _openByWhenPicker(
              today: today,
              targetAmount: validation.parsedTargetAmount ?? 0.0,
              alreadySavedAmount: alreadySavedForHelper,
              who: effWho,
            ),
          ),
          if (showByWhenError) ...[
            const SizedBox(height: V3Space.xxs),
            Text(
              validation.targetMonthError!,
              key: V3GoalSheet.byWhenErrorKey,
              style: V3Text.small.copyWith(color: V3Colors.burnt),
            ),
          ],
          Text(
            V3NewGoalHelper.noDateHelperLine,
            key: V3GoalSheet.noDateLineKey,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.sm),
          V3IncomeActionRow(
            rowKey: V3GoalSheet.whoPutsInRowKey,
            label: 'Who puts in',
            valueText: formatGoalWhoPutsInValue(
              whoPutsIn: effWho,
              partnerName: household.partnerName,
              hasPartner: household.hasPartner,
            ),
            showTopBorder: true,
            onTap: () => _openWhoPutsInPicker(
              hasPartner: household.hasPartner,
              partnerName: household.partnerName,
              currencySymbol: household.currencySymbol,
              monthlyAmount: helper.everyMonth,
            ),
          ),
          if (helper.hasTargetDate) ...[
            const SizedBox(height: V3Space.gridGap),
            _buildLiveMonthlyCard(
              context,
              helper: helper,
              showEach:
                  effWho == SavingPutInBy.both && household.hasPartner,
              currencySymbol: household.currencySymbol,
            ),
          ],
          const SizedBox(height: V3Space.lg),
          Text(
            'OPTIONAL',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          if (!widget.isEdit) ...[
            V3IncomeActionRow(
              rowKey: V3GoalSheet.alreadySavedRowKey,
              label: 'Already saved for it',
              valueText: alreadySavedDisplay,
              isPlaceholder: _rawAlreadySaved.trim().isEmpty,
              showTopBorder: false,
              onTap: _openAlreadySavedSheet,
            ),
            if (showAlreadySavedError) ...[
              const SizedBox(height: V3Space.xxs),
              Text(
                validation.alreadySavedError!,
                key: V3GoalSheet.alreadySavedErrorKey,
                style: V3Text.small.copyWith(color: V3Colors.burnt),
              ),
            ],
          ],
          V3IncomeActionRow(
            rowKey: V3GoalSheet.noteRowKey,
            label: 'Note',
            valueText: _note.trim().isEmpty ? 'Add' : _note.trim(),
            isPlaceholder: _note.trim().isEmpty,
            showTopBorder: !widget.isEdit,
            onTap: _openNoteSheet,
          ),
          const SizedBox(height: V3Space.lg),
          if (embedded == null)
            V3Button.primary(
              key: V3GoalSheet.saveButtonKey,
              label: widget.isEdit ? 'Save changes' : 'Save goal',
              expand: true,
              onPressed: _busy ? null : save,
            ),
          if (!widget.isEdit && widget.showSipFollowUp) ...[
            const SizedBox(height: V3Space.xs),
            V3SavingQuietLink(
              linkKey: V3GoalSheet.saveAndSetupSipLinkKey,
              label: 'Save and set up a SIP for it',
              alignment: Alignment.center,
              onTap: _busy
                  ? null
                  : () => _handleSave(
                        validation: validation,
                        now: now,
                        today: today,
                        hasPartner: household.hasPartner,
                        openSipAfterSave: true,
                      ),
            ),
          ],
          if (widget.isEdit) ..._buildGoalLinks(context, now),
          if (widget.isEdit && canDelete) ...[
            const SizedBox(height: V3Space.sm),
            V3DeleteLink(
              buttonKey: V3GoalSheet.deleteButtonKey,
              label: 'Delete this goal',
              onPressed: _busy ? null : () => _handleDeleteGoal(now),
            ),
          ],
        ],
      );

    if (embedded != null) {
      return KeyedSubtree(
        key: V3GoalSheet.sheetKey,
        child: v3EmbeddedFormPadding(column),
      );
    }

    return V3SavingSheetShell(
      key: V3GoalSheet.sheetKey,
      iconKey: V3IconKey.flag,
      art: const V3Illustration(V3Art.home, size: V3Size.addHeaderArt),
      topTrailing: widget.isEdit
          ? Text(
              'GOAL',
              key: V3GoalSheet.editCapsKey,
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            )
          : null,
      hasUnsavedInput: _hasUnsavedInput,
      onCloseConfirmed: () =>
          widget.isEdit ? _closeEdit(false) : _closeAdd(null),
      child: column,
    );
  }
}

// =============================================================================
// Stop the monthly put-in and Close this goal (change 49, change 57)
// =============================================================================

/// "Stop the monthly put-in?" (Figma 692:30491): the goal's name, the rows
/// **Stops · ₹15,000 a month** and **Stays in it · ₹1,80,000**, then
/// `stopSip` with Undo. Used by Edit SIP and by Edit goal's **Stop the ₹… a
/// month** link. Returns `true` when it stopped.
Future<bool> confirmAndStopSip(
  BuildContext context,
  WidgetRef ref, {
  required ResolvedSavingSip sip,
  required DateTime now,
  V3ToastHostState? toastHost,
  VoidCallback? onStopped,
}) async {
  final goal = sip.goalRef == null
      ? null
      : ref.read(v3GoalMathsByIdProvider(sip.goalRef!));
  final symbol = ref.read(currencyPreferenceProvider).symbol;
  final host = toastHost ?? V3ToastHost.maybeOf(context);
  final confirmed = await V3StopSipConfirmSheet.show(
    context,
    name: goal?.name ?? sip.name,
    hasGoal: goal != null,
    rows: [
      V3ConfirmRow(
        'Stops',
        '${formatCoveAmount(sip.amount, symbol: symbol)} a month',
      ),
      if (goal != null)
        V3ConfirmRow('Stays in it', formatCoveAmount(goal.putIn, symbol: symbol)),
    ],
  );
  if (!confirmed || !context.mounted) return false;
  final res = await ref
      .read(savingsRepositoryProvider)
      .stopSip(subscriptionId: sip.subscriptionId, nowOverride: now);
  onStopped?.call();
  showV3SavingToast(
    context: context.mounted ? context : null,
    toastHost: host,
    message: kSipStoppedToastMessage,
    onUndo: () => unawaited(res.undo()),
  );
  return true;
}

/// "Close this goal?" (Figma 692:30517): the real amount that stays in
/// Savings, then `closeGoal` with Undo ("Goal closed"). Used by the goal page
/// and by Edit goal's **Close this goal** link. Returns `true` when closed.
Future<bool> confirmAndCloseGoal(
  BuildContext context,
  WidgetRef ref, {
  required String goalId,
  V3ToastHostState? toastHost,
  VoidCallback? onClosed,
}) async {
  final goal = ref.read(v3GoalMathsByIdProvider(goalId));
  final symbol = ref.read(currencyPreferenceProvider).symbol;
  final host = toastHost ?? V3ToastHost.maybeOf(context);
  final ok = await V3CloseGoalConfirmSheet.show(
    context,
    goalName: goal?.name,
    amount: goal == null ? null : formatCoveAmount(goal.putIn, symbol: symbol),
  );
  if (!ok || !context.mounted) return false;
  final result = await ref
      .read(savingsRepositoryProvider)
      .closeGoal(id: goalId, nowOverride: ref.homeNow());
  onClosed?.call();
  showV3SavingToast(
    context: context.mounted ? context : null,
    toastHost: host,
    message: 'Goal closed',
    onUndo: () => unawaited(result.undo()),
  );
  return true;
}
