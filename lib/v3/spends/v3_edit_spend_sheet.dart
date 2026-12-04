import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/expenses/expense_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_maths.dart';
import '../accounts/v3_account_chips.dart';
import '../accounts/v3_account_sheets.dart';
import '../add/v3_add.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'budget_months.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';

/// Active sub-view inside [V3EditSpendSheet]:
/// - [details]: resting `Edit spend` layout (`486:14073`).
/// - [amountAndCategory]: inline `How much?` keypad + category chips editor on
///   the same sheet (opened by tapping `"₹620 on Eating out"` or tapping the
///   `Category` row on [V3SpendDetailPage]).
enum V3EditSpendView {
  details,
  amountAndCategory,
}

/// Result returned from [V3EditSpendNoteSheet] carrying both the spend's
/// `title` (`NAME`) and optional `notes` (`NOTE`).
@immutable
class V3EditedTitleAndNote {
  final String title;
  final String note;

  const V3EditedTitleAndNote({
    required this.title,
    required this.note,
  });
}

/// Edit spend bottom sheet (`V3.2i` item 2; Figma `486:14073` `Cove · Spends ·
/// Edit spend (Toit)` and `03-prototype/src/spends.js` `SHEETS.addSpend` /
/// `SHEETS.addSpend2`):
///
/// 1. Hosted inside [V3AddSheetFrame] (`headerTitle: 'Edit spend'`, `r24` top
///    squircle, `36×4dp` grabber, `<` back chevron, drag-down to dismiss).
/// 2. Resting `details` view matches `486:14073`:
///    - Tappable `"₹620 on Eating out"` heading ([amountCategoryButtonKey]),
///      which toggles inline on the **same** sheet to [V3EditSpendView.amountAndCategory]
///      (`How much?`, [V3KeypadAmountReadout], live budget hint excluding the
///      spend's original amount via [resolveAddSpendHint], [v3CategoriesProvider]
///      chips, [V3Keypad], and `"Done"`).
///    - `WHOSE` chips (`Both`, `You`, `<Partner>`) with `24dp` B&W [V3AvatarStack]
///      portraits and dynamic sub-line (`"Split evenly, ₹310 each."`,
///      `"Counts as yours."`, or `"Counts as <Partner>’s."`).
///    - `PAID WITH` chips (`UPI`, `Card`, `Cash`, `Bank transfer`, plus any
///      legacy custom payment method stored on the record).
///    - `When` row (`1dp` `ink` top rule) opening [V3SpendWhenPickerSheet].
///    - `Note` row (`1dp` `line` top rule) opening [V3EditSpendNoteSheet] so
///      both the spend's `title` (`NAME`) and optional `notes` (`NOTE`) can be
///      edited cleanly.
///    - Primary `54dp` `burnt` `"Save changes"` button.
///    - Shared-change notice (`"<Partner> will see this change"`, [sharedNoticeKey])
///      whenever `hasPartner` is true and the edit affects the partner.
/// 3. Saves strictly through `ExpenseController.updateExpense` (existing v2 edit
///    path: one `expense_updated` encrypted outbox event, one activity log entry,
///    and partner notification; edits never prompt `"Added already?"`), records
///    the optimistic update in [v3OptimisticEditedExpensesProvider] so Spends
///    numbers, the budget card, and `"Add again"` update on the exact same frame
///    with zero flicker, closes the sheet, and shows `'Saved changes'` (`3.2s`).
/// 4. Closing with unsaved edits (`hasChanges == true`) asks `"Discard this?"`
///    via [V3DiscardConfirmSheet]; closing without edits dismisses immediately.
class V3EditSpendSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_edit_spend_sheet');
  static const ValueKey<String> amountCategoryButtonKey =
      ValueKey<String>('v3_edit_spend_amount_category_button');
  static const ValueKey<String> amountDoneButtonKey =
      ValueKey<String>('v3_edit_spend_amount_done_button');
  static const ValueKey<String> liveNoteKey =
      ValueKey<String>('v3_edit_spend_live_note');
  static const ValueKey<String> categoryScrollKey =
      ValueKey<String>('v3_edit_spend_category_scroll');
  static const ValueKey<String> whoseSublineKey =
      ValueKey<String>('v3_edit_spend_whose_subline');
  static const ValueKey<String> whenRowKey =
      ValueKey<String>('v3_edit_spend_when_row');
  static const ValueKey<String> noteRowKey =
      ValueKey<String>('v3_edit_spend_note_row');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_edit_spend_save_button');
  static const ValueKey<String> sharedNoticeKey =
      ValueKey<String>('v3_edit_spend_shared_notice');

  static ValueKey<String> whoseChipKey(V3SpendWhose whose) =>
      ValueKey<String>('v3_edit_spend_whose_${whose.name}');

  static ValueKey<String> paymentChipKey(String wireValue) =>
      ValueKey<String>('v3_edit_spend_method_$wireValue');

  static ValueKey<String> cardChipKey(String accountId) =>
      V3AccountChips.accountChipKey(accountId);

  static const ValueKey<String> addAccountChipKey =
      V3AccountChips.addAccountChipKey;

  static ValueKey<String> categoryChipKey(String label) =>
      ValueKey<String>('v3_edit_spend_category_chip_$label');

  final LocalExpense expense;
  final V3EditSpendView initialView;
  final ValueChanged<String?>? onClose;
  final V3ToastHostState? toastHost;

  const V3EditSpendSheet({
    super.key,
    required this.expense,
    this.initialView = V3EditSpendView.details,
    this.onClose,
    this.toastHost,
  });

  /// Presents [V3EditSpendSheet] over [V3Colors.scrim] and resolves to the
  /// updated `expense.id` when saved (or `null` when dismissed).
  static Future<String?> show({
    required BuildContext context,
    required LocalExpense expense,
    V3EditSpendView initialView = V3EditSpendView.details,
    V3ToastHostState? toastHost,
  }) {
    final resolvedToastHost = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<String>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Dismiss edit spend',
      builder: (dialogContext) => Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            key: const ValueKey<String>('v3_edit_spend_scrim_tap'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              final frameState = dialogContext
                  .findDescendantStateOfType<V3AddSheetFrameState>();
              if (frameState != null) {
                frameState.requestClose();
              } else {
                Navigator.of(dialogContext).pop();
              }
            },
            child: const SizedBox.expand(),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: V3EditSpendSheet(
              expense: expense,
              initialView: initialView,
              toastHost: resolvedToastHost,
              onClose: (updatedId) =>
                  Navigator.of(dialogContext).pop(updatedId),
            ),
          ),
        ],
      ),
    );
  }

  @override
  ConsumerState<V3EditSpendSheet> createState() => _V3EditSpendSheetState();
}

extension _FindDescendantState on BuildContext {
  T? findDescendantStateOfType<T extends State<StatefulWidget>>() {
    T? found;
    void visitor(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is T) {
        found = element.state as T;
        return;
      }
      element.visitChildren(visitor);
    }

    visitChildElements(visitor);
    return found;
  }
}

class _V3EditSpendSheetState extends ConsumerState<V3EditSpendSheet> {
  late V3EditSpendView _view;
  late String _rawAmount;
  late String _category;
  V3SpendWhose? _whose;
  late bool _wasInitiallyPrivateToMe;
  late String? _paymentMethodWire;
  late String? _accountRef;
  DateTime? _selectedWhen;
  late String _titleDraft;
  late String _noteDraft;
  int _shakeTrigger = 0;
  bool _saving = false;

  final ScrollController _chipScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _view = widget.initialView;
    final exp = widget.expense;
    _rawAmount = formatRawKeypadAmountFromDouble(exp.amount);
    _category = resolveSpendCategoryLabel(exp.category);
    _wasInitiallyPrivateToMe = exp.splitRatio < 0.0;
    _paymentMethodWire = _normalizePaymentMethodWire(exp.paymentMethod);
    final rawRef = exp.accountRef?.trim();
    _accountRef = (rawRef == null || rawRef.isEmpty) ? null : rawRef;

    final extractedNote = extractExpenseNotes(exp.category) ?? '';
    final cleanTitle = exp.title.trim();
    final isBareCategoryTitle = normalizeSpendTitleForComparison(cleanTitle) ==
        normalizeSpendTitleForComparison(_category);
    _titleDraft = isBareCategoryTitle ? '' : cleanTitle;
    _noteDraft = extractedNote;
  }

  @override
  void dispose() {
    _chipScrollController.dispose();
    super.dispose();
  }

  static String? _normalizePaymentMethodWire(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    switch (trimmed.toLowerCase()) {
      case 'upi':
        return V3SpendPaymentMethod.upi.wireValue;
      case 'card':
        return V3SpendPaymentMethod.card.wireValue;
      case 'cash':
        return V3SpendPaymentMethod.cash.wireValue;
      case 'bank_transfer':
      case 'bank transfer':
        return V3SpendPaymentMethod.bankTransfer.wireValue;
      default:
        return trimmed;
    }
  }

  DateTime _zonedInitialWhen({
    required DateTime now,
    required Duration? tzOffset,
  }) {
    final dt = widget.expense.expenseDate;
    if (tzOffset != null) {
      return dt.toUtc().add(tzOffset);
    }
    return now.isUtc ? dt.toUtc() : dt.toLocal();
  }

  DateTime _effectiveWhen({
    required DateTime now,
    required Duration? tzOffset,
  }) {
    return _selectedWhen ?? _zonedInitialWhen(now: now, tzOffset: tzOffset);
  }

  V3SpendWhose _initialWhose({
    required bool hasPartner,
    required String? currentUserId,
    required String viewerName,
  }) {
    if (!hasPartner || widget.expense.splitRatio < 0.0) {
      return V3SpendWhose.you;
    }
    if (widget.expense.splitRatio > 0.0) {
      return V3SpendWhose.both;
    }
    final byViewer = isSpendPaidByViewer(
      widget.expense,
      currentUserId: currentUserId,
      viewerName: viewerName,
    );
    return byViewer ? V3SpendWhose.you : V3SpendWhose.partner;
  }

  V3SpendWhose _effectiveWhose({
    required bool hasPartner,
    required String? currentUserId,
    required String viewerName,
  }) {
    if (!hasPartner) return V3SpendWhose.you;
    return _whose ??
        _initialWhose(
          hasPartner: hasPartner,
          currentUserId: currentUserId,
          viewerName: viewerName,
        );
  }

  double get _amount => parseV3KeypadAmount(_rawAmount);

  bool get _hasPositiveAmount => spendAmountInPaise(_amount) > 0;

  ({String title, String? notes}) _resolveEditedTitleAndNotes() {
    final cleanTitle = _titleDraft.trim();
    final cleanNote = _noteDraft.trim();
    final catLabel = resolveSpendCategoryLabel(_category);

    if (cleanTitle.isNotEmpty && cleanNote.isNotEmpty) {
      return (title: cleanTitle, notes: cleanNote);
    }
    if (cleanTitle.isNotEmpty) {
      return (title: cleanTitle, notes: null);
    }
    if (cleanNote.isNotEmpty) {
      return (title: cleanNote, notes: null);
    }
    return (title: catLabel, notes: null);
  }

  bool _computeHasChanges({
    required bool hasPartner,
    required String? currentUserId,
    required String viewerName,
    required DateTime now,
    required Duration? tzOffset,
  }) {
    if (!areSameSpendAmounts(_amount, widget.expense.amount)) return true;

    final origCat = resolveSpendCategoryLabel(widget.expense.category);
    if (resolveSpendCategoryLabel(_category) != origCat) return true;

    final initWhose = _initialWhose(
      hasPartner: hasPartner,
      currentUserId: currentUserId,
      viewerName: viewerName,
    );
    final curWhose = _effectiveWhose(
      hasPartner: hasPartner,
      currentUserId: currentUserId,
      viewerName: viewerName,
    );
    if (curWhose != initWhose) return true;

    final origMethod = _normalizePaymentMethodWire(widget.expense.paymentMethod);
    if (_paymentMethodWire != origMethod) return true;

    final rawOrigRef = widget.expense.accountRef?.trim();
    final origAccountRef =
        (rawOrigRef == null || rawOrigRef.isEmpty) ? null : rawOrigRef;
    if (_accountRef != origAccountRef) return true;

    final origWhen = _zonedInitialWhen(now: now, tzOffset: tzOffset);
    final curWhen = _effectiveWhen(now: now, tzOffset: tzOffset);
    if (curWhen.year != origWhen.year ||
        curWhen.month != origWhen.month ||
        curWhen.day != origWhen.day ||
        curWhen.hour != origWhen.hour ||
        curWhen.minute != origWhen.minute) {
      return true;
    }

    final resolved = _resolveEditedTitleAndNotes();
    if (resolved.title != widget.expense.title.trim()) return true;
    final origNotes = extractExpenseNotes(widget.expense.category);
    if ((resolved.notes ?? '') != (origNotes ?? '')) return true;

    return false;
  }

  void _closeSheet([String? updatedId]) {
    if (widget.onClose != null) {
      widget.onClose!(updatedId);
    } else {
      Navigator.of(context).pop(updatedId);
    }
  }

  void _handleDigit(int digit) {
    final result = applyV3KeypadDigit(_rawAmount, digit);
    if (result.exceededMax) {
      setState(() => _shakeTrigger += 1);
      return;
    }
    if (result.raw != _rawAmount) {
      setState(() => _rawAmount = result.raw);
    }
  }

  void _handleDecimal() {
    final next = applyV3KeypadDecimalPoint(_rawAmount);
    if (next != _rawAmount) {
      setState(() => _rawAmount = next);
    }
  }

  void _handleBackspace() {
    final next = applyV3KeypadBackspace(_rawAmount);
    if (next != _rawAmount) {
      setState(() => _rawAmount = next);
    }
  }

  void _handleClearAll() {
    if (_rawAmount.isNotEmpty) {
      setState(() => _rawAmount = '');
    }
  }

  Future<void> _openWhenPicker({
    required DateTime now,
    required Duration? tzOffset,
  }) async {
    final zonedNow = (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
    final current = _effectiveWhen(now: now, tzOffset: tzOffset);
    final picked = await V3SpendWhenPickerSheet.show(
      context: context,
      initialDateTime: current,
      now: zonedNow,
    );
    if (!mounted || picked == null) return;
    setState(() {
      _selectedWhen = clampV3SpendDateToPastOrToday(picked, now: zonedNow);
    });
  }

  Future<void> _openNoteSheet(String categoryLabel) async {
    final result = await V3EditSpendNoteSheet.show(
      context: context,
      initialTitle: _titleDraft,
      initialNote: _noteDraft,
      category: categoryLabel,
    );
    if (!mounted || result == null) return;
    setState(() {
      _titleDraft = result.title;
      _noteDraft = result.note;
    });
  }

  Future<void> _handleSaveChanges() async {
    if (_saving || !_hasPositiveAmount) return;

    final now = ref.read(homeClockNowProvider);
    final tzOffset = ref.read(homeTimeZoneOffsetProvider);
    final header = ref.read(v3HomeHeaderProvider);
    final hasPartner =
        ref.read(activeHomeHasPartnerProvider) || header.partner != null;
    final authUser = ref.read(authProvider).value;
    final partnerProfile = ref.read(partnerProfileProvider);

    final viewerUserId = header.currentUserId ?? authUser?.id ?? 'user_alex';
    final rawPartnerId = header.partnerUserId ?? partnerProfile.userId;
    final partnerUserId =
        (rawPartnerId != null && rawPartnerId.trim().isNotEmpty)
            ? rawPartnerId.trim()
            : 'partner_user';

    final selectedWhose = _effectiveWhose(
      hasPartner: hasPartner,
      currentUserId: header.currentUserId,
      viewerName: header.viewer.name,
    );
    final oldVisibility =
        ExpenseVisibilityExtension.fromSplitRatio(widget.expense.splitRatio);

    final String paidBy;
    final ExpenseVisibility newVisibility;
    switch (selectedWhose) {
      case V3SpendWhose.both:
        // Keep the original payer when the spend was already shared for both
        // (`spends.js:312`), otherwise attribute to the viewer.
        paidBy = oldVisibility == ExpenseVisibility.shared
            ? widget.expense.paidBy
            : viewerUserId;
        newVisibility = hasPartner
            ? ExpenseVisibility.shared
            : ExpenseVisibility.partnerCanSee;
      case V3SpendWhose.you:
        paidBy = viewerUserId;
        newVisibility = (_wasInitiallyPrivateToMe && _whose == null)
            ? ExpenseVisibility.privateToMe
            : ExpenseVisibility.partnerCanSee;
      case V3SpendWhose.partner:
        paidBy = hasPartner ? partnerUserId : viewerUserId;
        newVisibility = ExpenseVisibility.partnerCanSee;
    }

    final categoryLabel = resolveSpendCategoryLabel(_category);
    final resolvedTitleAndNotes = _resolveEditedTitleAndNotes();
    final chosenWhen = _effectiveWhen(now: now, tzOffset: tzOffset);
    final combinedCategory = resolvedTitleAndNotes.notes != null &&
            resolvedTitleAndNotes.notes!.isNotEmpty
        ? '$categoryLabel • ${resolvedTitleAndNotes.notes}'
        : categoryLabel;
    final splitRatio = switch (newVisibility) {
      ExpenseVisibility.shared => 0.5,
      ExpenseVisibility.partnerCanSee => 0.0,
      ExpenseVisibility.privateToMe => -1.0,
    };
    final keepsSameId = !(oldVisibility == ExpenseVisibility.privateToMe &&
        newVisibility != ExpenseVisibility.privateToMe);

    final rawOrigRef = widget.expense.accountRef?.trim();
    final origAccountRef =
        (rawOrigRef == null || rawOrigRef.isEmpty) ? null : rawOrigRef;
    final shouldClearAccountRef = _accountRef == null && origAccountRef != null;

    setState(() => _saving = true);
    if (keepsSameId) {
      ref.read(v3OptimisticEditedExpensesProvider.notifier).recordEdit(
            previous: widget.expense,
            updated: LocalExpense(
              id: widget.expense.id,
              homeId: widget.expense.homeId,
              title: resolvedTitleAndNotes.title,
              amount: _amount,
              currency: widget.expense.currency,
              paidBy: paidBy,
              splitRatio: splitRatio,
              expenseDate: chosenWhen,
              category: combinedCategory,
              paymentMethod: _paymentMethodWire,
              accountRef: _accountRef,
              isTransfer: widget.expense.isTransfer,
              createdAt: widget.expense.createdAt,
            ),
          );
    }
    try {
      final controller = ref.read(expenseControllerProvider);
      final updatedId = await controller.updateExpense(
        id: widget.expense.id,
        title: resolvedTitleAndNotes.title,
        amount: _amount,
        currency: widget.expense.currency,
        expenseDate: chosenWhen,
        paidBy: paidBy,
        category: categoryLabel,
        notes: resolvedTitleAndNotes.notes,
        paymentMethod: _paymentMethodWire,
        accountRef: _accountRef,
        clearAccountRef: shouldClearAccountRef,
        isTransfer: widget.expense.isTransfer,
        oldVisibility: oldVisibility,
        visibility: newVisibility,
      );

      if (!keepsSameId || updatedId != widget.expense.id) {
        ref.read(v3OptimisticEditedExpensesProvider.notifier).remove(
              widget.expense.id,
            );
        ref.read(v3OptimisticEditedExpensesProvider.notifier).recordEdit(
              previous: widget.expense,
              updated: LocalExpense(
                id: updatedId,
                homeId: widget.expense.homeId,
                title: resolvedTitleAndNotes.title,
                amount: _amount,
                currency: widget.expense.currency,
                paidBy: paidBy,
                splitRatio: splitRatio,
                expenseDate: chosenWhen,
                category: combinedCategory,
                paymentMethod: _paymentMethodWire,
                accountRef: _accountRef,
                isTransfer: widget.expense.isTransfer,
                createdAt: widget.expense.createdAt,
              ),
            );
      }

      if (!mounted) return;

      showV3AddFlowToast(
        context: context,
        toastHost: widget.toastHost,
        message: 'Saved changes',
      );
      _closeSheet(updatedId);
    } catch (_) {
      if (keepsSameId) {
        ref.read(v3OptimisticEditedExpensesProvider.notifier).remove(
              widget.expense.id,
            );
      }
      rethrow;
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Widget _buildAmountCategoryHeading(
    BuildContext context,
    String categoryLabel,
  ) {
    final displayAmt = _hasPositiveAmount ? _amount : widget.expense.amount;
    final amountFormatted = formatCoveAmount(displayAmt);
    final figureStyle = V3Text.monoCard
        .copyWith(color: V3Colors.ink)
        .resolveBold(context);
    final proseStyle = V3Text.sheetTitle
        .copyWith(color: V3Colors.ink)
        .resolveBold(context);

    final shape = CoveShape.border(
      V3Radius.iconPlate,
      smoothing: V3Radius.smoothing,
    );

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final extraBottom = textScale > 1.0 ? 0.0 : V3Space.xs;

    return Semantics(
      header: true,
      button: true,
      label: 'Amount ₹$amountFormatted on $categoryLabel, tap to edit amount or category',
      onTap: () => setState(() => _view = V3EditSpendView.amountAndCategory),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: V3EditSpendSheet.amountCategoryButtonKey,
          customBorder: shape,
          onTap: () =>
              setState(() => _view = V3EditSpendView.amountAndCategory),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
            child: Padding(
              padding: EdgeInsets.only(
                top: V3Space.xs,
                bottom: V3Space.xs + extraBottom,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '₹$amountFormatted', style: figureStyle),
                      TextSpan(text: ' on $categoryLabel', style: proseStyle),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLiveEditNote(
    BuildContext context, {
    required DateTime chosenWhen,
  }) {
    if (!_hasPositiveAmount) return const SizedBox.shrink();

    final monthKey = formatBudgetMonthKey(chosenWhen);
    final monthSpends = ref.watch(v3MonthSpendsProvider(monthKey));
    final monthBudget = ref.watch(v3BudgetForMonthProvider(monthKey));

    final hint = resolveAddSpendHint(
      amount: _amount,
      monthSpends: monthSpends,
      monthBudget: monthBudget,
      month: monthKey,
      selectedCategory: _category,
      editingExpense: widget.expense,
    );
    if (hint == null) return const SizedBox.shrink();

    final color = hint.isWarning ? V3Colors.burnt : V3Colors.ink;
    final proseStyle = (hint.isWarning ? V3Text.secondary : V3Text.cardTitle)
        .copyWith(color: color);
    final monoStyle = (hint.isWarning ? V3Text.secondary : V3Text.cardTitle)
        .copyWith(
          fontFamily: V3Text.monoFamily,
          fontFeatures: const [FontFeature.tabularFigures()],
          fontWeight: FontWeight.w400,
          color: color,
        );

    return Padding(
      padding: const EdgeInsets.only(top: V3Space.xs),
      child: Semantics(
        liveRegion: true,
        child: V3InlineMonoText(
          key: V3EditSpendSheet.liveNoteKey,
          text: hint.text,
          proseStyle: proseStyle,
          monoStyle: monoStyle,
        ),
      ),
    );
  }

  Widget _buildAmountAndCategoryView(
    BuildContext context, {
    required List<V3SpendCategoryOption> categories,
    required DateTime chosenWhen,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'How much?',
                  style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
                ),
              ),
              const SizedBox(height: V3Space.xs),
              V3KeypadAmountReadout(
                rawAmount: _rawAmount,
                shakeTrigger: _shakeTrigger,
              ),
              _buildLiveEditNote(context, chosenWhen: chosenWhen),
            ],
          ),
        ),
        const SizedBox(height: V3Space.md),
        SingleChildScrollView(
          key: V3EditSpendSheet.categoryScrollKey,
          controller: _chipScrollController,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
          child: Row(
            children: [
              for (var i = 0; i < categories.length; i++) ...[
                if (i > 0) const SizedBox(width: V3Space.sm),
                V3Chip(
                  key: V3EditSpendSheet.categoryChipKey(categories[i].label),
                  label: categories[i].label,
                  selected: _category.toLowerCase() ==
                      categories[i].label.toLowerCase(),
                  onSelected: (_) {
                    setState(() => _category = categories[i].label);
                  },
                  leading: Container(
                    width: V3Space.sm,
                    height: V3Space.sm,
                    decoration: CoveShape.decoration(
                      V3Space.xxs,
                      color: categories[i].color,
                      smoothing: V3Radius.smoothing,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: V3Space.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              V3Keypad(
                onDigit: _handleDigit,
                onDecimalPoint: _handleDecimal,
                onBackspace: _handleBackspace,
                onClearAll: _handleClearAll,
              ),
              const SizedBox(height: V3Space.gridGap),
              V3Button.primary(
                key: V3EditSpendSheet.amountDoneButtonKey,
                label: 'Done',
                expand: true,
                onPressed: _hasPositiveAmount
                    ? () => setState(() => _view = V3EditSpendView.details)
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWhoseSection({
    required BuildContext context,
    required bool hasPartner,
    required V3AvatarPerson viewer,
    required V3AvatarPerson? partner,
    required String partnerName,
    required V3SpendWhose selectedWhose,
  }) {
    final displayAmt = _hasPositiveAmount ? _amount : widget.expense.amount;
    final subline = computeV3SpendWhoseSubline(
      whose: selectedWhose,
      amount: displayAmt,
      partnerName: partnerName,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'WHOSE',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.sm),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: V3Space.xs,
          children: [
            if (hasPartner && partner != null)
              V3Chip(
                key: V3EditSpendSheet.whoseChipKey(V3SpendWhose.both),
                label: 'Both',
                hasLeadingAvatar: true,
                selected: selectedWhose == V3SpendWhose.both,
                onSelected: (_) => setState(() => _whose = V3SpendWhose.both),
                leading: V3AvatarStack(
                  people: <V3AvatarPerson>[viewer, partner],
                  size: V3AvatarSize.s24,
                  overlap: V3Space.sm,
                  ringColor: selectedWhose == V3SpendWhose.both
                      ? V3Colors.paper
                      : V3Colors.bg,
                ),
              ),
            V3Chip(
              key: V3EditSpendSheet.whoseChipKey(V3SpendWhose.you),
              label: 'You',
              hasLeadingAvatar: true,
              selected: selectedWhose == V3SpendWhose.you,
              onSelected: (_) => setState(() => _whose = V3SpendWhose.you),
              leading: V3AvatarStack(
                people: <V3AvatarPerson>[viewer],
                size: V3AvatarSize.s24,
              ),
            ),
            if (hasPartner && partner != null)
              V3Chip(
                key: V3EditSpendSheet.whoseChipKey(V3SpendWhose.partner),
                label: partnerName,
                hasLeadingAvatar: true,
                selected: selectedWhose == V3SpendWhose.partner,
                onSelected: (_) =>
                    setState(() => _whose = V3SpendWhose.partner),
                leading: V3AvatarStack(
                  people: <V3AvatarPerson>[partner],
                  size: V3AvatarSize.s24,
                ),
              ),
          ],
        ),
        const SizedBox(height: V3Space.sm),
        V3InlineMonoText(
          key: V3EditSpendSheet.whoseSublineKey,
          text: subline,
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.secondary.copyWith(
            fontFamily: V3Text.monoFamily,
            fontWeight: FontWeight.w400,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: V3Colors.graphite,
          ),
        ),
      ],
    );
  }

  Future<AccountKind?> _resolveAddedAccountKind(String accountId) async {
    try {
      final fromMap = ref.read(v3AccountsByIdMapProvider)[accountId];
      if (fromMap != null) {
        return AccountKind.tryFromWire(fromMap.kind);
      }
      final db = ref.read(appDatabaseProvider);
      final fromDb = await db.getAccountById(accountId);
      if (fromDb != null) {
        return AccountKind.tryFromWire(fromDb.kind);
      }
    } catch (_) {
      // Isolated widget tests without an open SQLite database fall through.
    }
    return null;
  }

  Future<void> _handleAddAccountTap() async {
    final createdId = await openAddAccount(
      context,
      kind: AccountKind.card,
      toastHost: widget.toastHost,
    );
    if (createdId == null || createdId.isEmpty || !mounted) return;

    final addedKind = await _resolveAddedAccountKind(createdId);
    if (!mounted) return;
    if (addedKind == null || addedKind == AccountKind.card) {
      setState(() {
        _paymentMethodWire = V3SpendPaymentMethod.card.wireValue;
        _accountRef = createdId;
      });
    }
  }

  Widget _buildPaidWithSection({
    required BuildContext context,
    required List<LocalAccount> activeCards,
    required Map<String, LocalAccount> accountsById,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final origMethod = _normalizePaymentMethodWire(widget.expense.paymentMethod);
    final rawOrigRef = widget.expense.accountRef?.trim();
    final origAccountRef =
        (rawOrigRef == null || rawOrigRef.isEmpty) ? null : rawOrigRef;

    final candidateAccountChips = <LocalAccount>[...activeCards];
    if (origAccountRef != null &&
        !candidateAccountChips.any((c) => c.id == origAccountRef)) {
      final existingLinked = accountsById[origAccountRef];
      if (existingLinked != null) {
        candidateAccountChips.add(existingLinked);
      }
    }

    final showPlainCard = candidateAccountChips.isEmpty ||
        (origAccountRef == null &&
            origMethod == V3SpendPaymentMethod.card.wireValue);

    final standardWires = <String>{
      for (final m in V3SpendPaymentMethod.values) m.wireValue,
    };
    final customLegacyWire = (_paymentMethodWire != null &&
            !standardWires.contains(_paymentMethodWire))
        ? _paymentMethodWire
        : null;

    Widget buildMethodChip({
      required String label,
      required String wire,
    }) {
      return V3Chip(
        key: V3EditSpendSheet.paymentChipKey(wire),
        label: label,
        selected: _accountRef == null && _paymentMethodWire == wire,
        onSelected: (_) => setState(() {
          _paymentMethodWire = wire;
          _accountRef = null;
        }),
      );
    }

    Widget buildAccountChip(LocalAccount acc) {
      final isSelected = _accountRef == acc.id;
      return V3AccountChipItem(
        key: V3EditSpendSheet.cardChipKey(acc.id),
        entry: V3AccountChipEntry.account(
          account: acc,
          isSelected: isSelected,
        ),
        onTap: () => setState(() {
          _accountRef = acc.id;
          _paymentMethodWire = acc.kind == AccountKind.bank.wireValue
              ? (origMethod ?? V3SpendPaymentMethod.bankTransfer.wireValue)
              : V3SpendPaymentMethod.card.wireValue;
        }),
      );
    }

    final chips = <Widget>[
      buildMethodChip(
        label: V3SpendPaymentMethod.upi.label,
        wire: V3SpendPaymentMethod.upi.wireValue,
      ),
      for (final acc in candidateAccountChips) buildAccountChip(acc),
      if (showPlainCard)
        buildMethodChip(
          label: V3SpendPaymentMethod.card.label,
          wire: V3SpendPaymentMethod.card.wireValue,
        ),
      buildMethodChip(
        label: V3SpendPaymentMethod.cash.label,
        wire: V3SpendPaymentMethod.cash.wireValue,
      ),
      buildMethodChip(
        label: V3SpendPaymentMethod.bankTransfer.label,
        wire: V3SpendPaymentMethod.bankTransfer.wireValue,
      ),
      if (customLegacyWire != null)
        buildMethodChip(
          label: customLegacyWire,
          wire: customLegacyWire,
        ),
      V3AddAccountChip(
        key: V3EditSpendSheet.addAccountChipKey,
        onTap: _handleAddAccountTap,
      ),
    ];

    final wrapChips = textScale > 1.35;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
          child: Text(
            'PAID WITH',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        if (wrapChips)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
            child: Wrap(
              spacing: V3Space.sm,
              runSpacing: V3Space.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: chips,
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
            child: Row(
              children: [
                for (var i = 0; i < chips.length; i++) ...[
                  if (i > 0) const SizedBox(width: V3Space.sm),
                  chips[i],
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildDetailRow({
    required BuildContext context,
    required Key rowKey,
    required String label,
    required Widget valueWidget,
    required String semanticValue,
    required Color topRuleColor,
    required VoidCallback onTap,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final labelWidget = Text(
      label,
      style: V3Text.cardTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.ink,
      ),
    );

    final trailingGroup = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: valueWidget),
        const SizedBox(width: V3Space.sm),
        const V3Icon(
          icon: V3IconKey.chevronRight,
          size: V3Size.addHeaderChevron,
          color: V3Colors.graphite,
          excludeFromSemantics: true,
        ),
      ],
    );

    final shape = CoveShape.border(
      V3Radius.iconPlate,
      smoothing: V3Radius.smoothing,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: V3Size.hairline,
          color: topRuleColor,
        ),
        Semantics(
          container: true,
          button: true,
          label: '$label, $semanticValue',
          onTap: onTap,
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: rowKey,
              customBorder: shape,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.rowMinHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: V3Space.cardPadding,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: CoveReflowRow(
                      allowStack: textScale > 1.0,
                      stackGap: V3Space.xs,
                      trailingGap: V3Space.gridGap,
                      body: labelWidget,
                      trailing: trailingGroup,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(activeHomeProvider);
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final hasPartner =
        ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
    final partnerProfile = ref.watch(partnerProfileProvider);
    final categories = visibleV3Categories(
      ref.watch(v3CategoriesProvider),
      keep: <String?>[_category],
    );
    final activeCards = ref.watch(v3ActiveCardAccountsProvider);
    final accountsById = ref.watch(v3AccountsByIdMapProvider);

    final partnerName = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : (partnerProfile.displayName.trim().isNotEmpty
            ? partnerProfile.displayName.trim()
            : 'Partner');

    final partnerAvatar = header.partner ??
        (hasPartner
            ? V3AvatarPerson(
                name: partnerName,
                avatarUrl: partnerProfile.avatarUrl,
              )
            : null);

    final selectedWhose = _effectiveWhose(
      hasPartner: hasPartner,
      currentUserId: header.currentUserId,
      viewerName: header.viewer.name,
    );
    final effectiveWhen = _effectiveWhen(now: now, tzOffset: tzOffset);
    final zonedNow = (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
    final whenText = formatEditSpendWhenRowLabel(
      effectiveWhen,
      now: zonedNow,
    );
    final categoryLabel = resolveSpendCategoryLabel(_category);

    final hasChanges = _computeHasChanges(
      hasPartner: hasPartner,
      currentUserId: header.currentUserId,
      viewerName: header.viewer.name,
      now: now,
      tzOffset: tzOffset,
    );

    final staysPrivateOnly = _wasInitiallyPrivateToMe &&
        _whose == null &&
        selectedWhose == V3SpendWhose.you;
    final showPartnerNotice = hasPartner && !staysPrivateOnly;

    final displayNoteRowText = _noteDraft.trim().isNotEmpty
        ? _noteDraft.trim()
        : (_titleDraft.trim().isNotEmpty ? _titleDraft.trim() : '');
    final hasNoteDisplay = displayNoteRowText.isNotEmpty;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final whenValueWidget = V3InlineMonoText(
      text: whenText,
      proseStyle: V3Text.cardTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.graphite,
      ),
      monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.graphite),
      textAlign: TextAlign.right,
    );

    final noteValueWidget = Text(
      hasNoteDisplay ? displayNoteRowText : 'Add',
      textAlign: TextAlign.right,
      maxLines: textScale > 1.0 ? null : 1,
      overflow: textScale > 1.0 ? null : TextOverflow.ellipsis,
      style: V3Text.cardTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: hasNoteDisplay ? V3Colors.graphite : V3Colors.midText,
      ),
    );

    final isInAmountSubView = _view == V3EditSpendView.amountAndCategory;

    return V3AddSheetFrame(
      key: V3EditSpendSheet.sheetKey,
      headerTitle: 'Edit spend',
      hasUnsavedInput: hasChanges,
      onBack: isInAmountSubView && _hasPositiveAmount
          ? () => setState(() => _view = V3EditSpendView.details)
          : null,
      onTryStepBack: isInAmountSubView && _hasPositiveAmount
          ? () {
              setState(() => _view = V3EditSpendView.details);
              return true;
            }
          : null,
      onCloseConfirmed: () => _closeSheet(),
      bodyHorizontalPadding: 0.0,
      child: isInAmountSubView
          ? _buildAmountAndCategoryView(
              context,
              categories: categories,
              chosenWhen: effectiveWhen,
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: V3Space.pageMargin,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildAmountCategoryHeading(context, categoryLabel),
                      SizedBox(
                        height: textScale > 1.0 ? V3Space.gridGap : V3Space.sm,
                      ),
                      _buildWhoseSection(
                        context: context,
                        hasPartner: hasPartner,
                        viewer: header.viewer,
                        partner: partnerAvatar,
                        partnerName: partnerName,
                        selectedWhose: selectedWhose,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: V3Space.pickerGap),
                _buildPaidWithSection(
                  context: context,
                  activeCards: activeCards,
                  accountsById: accountsById,
                ),
                const SizedBox(height: V3Space.md),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: V3Space.pageMargin,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildDetailRow(
                        context: context,
                        rowKey: V3EditSpendSheet.whenRowKey,
                        label: 'When',
                        valueWidget: whenValueWidget,
                        semanticValue: whenText,
                        topRuleColor: V3Colors.ink,
                        onTap: () =>
                            _openWhenPicker(now: now, tzOffset: tzOffset),
                      ),
                      _buildDetailRow(
                        context: context,
                        rowKey: V3EditSpendSheet.noteRowKey,
                        label: 'Note',
                        valueWidget: noteValueWidget,
                        semanticValue:
                            hasNoteDisplay ? displayNoteRowText : 'Add',
                        topRuleColor: V3Colors.line,
                        onTap: () => _openNoteSheet(categoryLabel),
                      ),
                      const SizedBox(height: V3Space.pageMargin),
                      V3Button.primary(
                        key: V3EditSpendSheet.saveButtonKey,
                        label: 'Save changes',
                        expand: true,
                        onPressed:
                            (_saving || !_hasPositiveAmount) ? null : _handleSaveChanges,
                      ),
                      if (showPartnerNotice) ...[
                        const SizedBox(height: V3Space.gridGap),
                        Text(
                          '$partnerName will see this change',
                          key: V3EditSpendSheet.sharedNoticeKey,
                          style:
                              V3Text.small.copyWith(color: V3Colors.graphite),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// Sub-sheet opened from the `Note` row on [V3EditSpendSheet] allowing the user
/// to edit both the spend's `NAME` (`LocalExpenses.title`) and optional `NOTE`
/// (` • notes`), with `RECENT` category suggestions (`486:15769`).
class V3EditSpendNoteSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_edit_spend_note_sheet');
  static const ValueKey<String> titleFieldKey =
      ValueKey<String>('v3_edit_spend_title_input');
  static const ValueKey<String> noteFieldKey =
      ValueKey<String>('v3_edit_spend_note_input');
  static const ValueKey<String> doneButtonKey =
      ValueKey<String>('v3_edit_spend_note_done_button');

  static ValueKey<String> recentChipKey(String note) =>
      ValueKey<String>('v3_edit_spend_note_recent_$note');

  final String initialTitle;
  final String initialNote;
  final String category;
  final ValueChanged<V3EditedTitleAndNote> onSubmit;
  final bool autofocus;

  const V3EditSpendNoteSheet({
    super.key,
    required this.initialTitle,
    required this.initialNote,
    required this.category,
    required this.onSubmit,
    this.autofocus = true,
  });

  static Future<V3EditedTitleAndNote?> show({
    required BuildContext context,
    required String initialTitle,
    required String initialNote,
    required String category,
  }) {
    return V3Sheet.show<V3EditedTitleAndNote>(
      context: context,
      barrierLabel: 'Save note',
      builder: (dialogContext) => V3EditSpendNoteSheet(
        initialTitle: initialTitle,
        initialNote: initialNote,
        category: category,
        onSubmit: (value) => Navigator.of(dialogContext).pop(value),
      ),
    );
  }

  @override
  ConsumerState<V3EditSpendNoteSheet> createState() =>
      _V3EditSpendNoteSheetState();
}

class _V3EditSpendNoteSheetState extends ConsumerState<V3EditSpendNoteSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _noteController;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialTitle);
    _noteController = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _commitCurrent() {
    if (_submitted) return;
    _submitted = true;
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onSubmit(
      V3EditedTitleAndNote(
        title: _titleController.text.trim(),
        note: _noteController.text.trim(),
      ),
    );
  }

  Widget _buildUnderlineField({
    required BuildContext context,
    required Key fieldKey,
    required String capsLabel,
    required TextEditingController controller,
    required String hintText,
    required bool autofocus,
    required TextInputAction action,
    VoidCallback? onSubmitted,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final inputTextStyle = V3Text.planTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
          color: V3Colors.ink,
        )
        .resolveBold(context);
    final hintTextStyle = V3Text.planTitle
        .copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0.0,
          color: V3Colors.midText,
        )
        .resolveBold(context);

    final capsReserveTop =
        V3Text.widgetCaps.fontSize! * V3Text.widgetCaps.height! * textScale +
            V3Space.navPadding;
    final semanticLabel = capsLabel == 'NAME' ? 'Name' : 'Note';

    return Container(
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: V3Colors.ink,
            width: V3Size.iconStroke,
          ),
        ),
      ),
      child: Stack(
        alignment: Alignment.topLeft,
        children: [
          IgnorePointer(
            child: ExcludeSemantics(
              child: Text(
                capsLabel,
                style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              ),
            ),
          ),
          Semantics(
            label: semanticLabel,
            child: TextField(
              key: fieldKey,
              controller: controller,
              autofocus: autofocus,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: action,
              maxLines: textScale > 1.0 ? null : 1,
              cursorColor: V3Colors.burnt,
              cursorWidth: V3Size.iconStroke,
              style: inputTextStyle,
              decoration: InputDecoration(
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                contentPadding: EdgeInsets.only(
                  top: capsReserveTop,
                  bottom: V3Space.sheetTopPadding,
                ),
                hintText: hintText,
                hintStyle: hintTextStyle,
              ),
              onSubmitted: (_) => onSubmitted?.call(),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
    final recentNotes = recentCategorySpendNotes(
      category: widget.category,
      expenses: allSpends,
    );
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final wrapRecent = textScale > 1.35;

    return V3Sheet(
      key: V3EditSpendNoteSheet.sheetKey,
      onDismiss: _commitCurrent,
      childHorizontalPadding: 0.0,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Note',
                    style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
                  ),
                ),
                const SizedBox(height: V3Space.md),
                _buildUnderlineField(
                  context: context,
                  fieldKey: V3EditSpendNoteSheet.titleFieldKey,
                  capsLabel: 'NAME',
                  controller: _titleController,
                  hintText: widget.category,
                  autofocus: false,
                  action: TextInputAction.next,
                ),
                const SizedBox(height: V3Space.md),
                _buildUnderlineField(
                  context: context,
                  fieldKey: V3EditSpendNoteSheet.noteFieldKey,
                  capsLabel: 'NOTE',
                  controller: _noteController,
                  hintText: 'Where, or what for',
                  autofocus: widget.autofocus,
                  action: TextInputAction.done,
                  onSubmitted: _commitCurrent,
                ),
              ],
            ),
          ),
          if (recentNotes.isNotEmpty) ...[
            const SizedBox(height: V3Space.md),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
              child: Text(
                'RECENT',
                style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              ),
            ),
            const SizedBox(height: V3Space.sm),
            if (wrapRecent)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
                child: Wrap(
                  spacing: V3Space.sm,
                  runSpacing: V3Space.xs,
                  children: [
                    for (final note in recentNotes)
                      V3Chip(
                        key: V3EditSpendNoteSheet.recentChipKey(note),
                        label: note,
                        selected: false,
                        onSelected: (_) {
                          _titleController.text = note;
                          _commitCurrent();
                        },
                      ),
                  ],
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
                child: Row(
                  children: [
                    for (var i = 0; i < recentNotes.length; i++) ...[
                      if (i > 0) const SizedBox(width: V3Space.sm),
                      V3Chip(
                        key: V3EditSpendNoteSheet.recentChipKey(recentNotes[i]),
                        label: recentNotes[i],
                        selected: false,
                        onSelected: (_) {
                          _titleController.text = recentNotes[i];
                          _commitCurrent();
                        },
                      ),
                    ],
                  ],
                ),
              ),
          ],
          const SizedBox(height: V3Space.pageMargin),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
            child: V3Button.primary(
              key: V3EditSpendNoteSheet.doneButtonKey,
              label: 'Done',
              expand: true,
              onPressed: _commitCurrent,
            ),
          ),
        ],
      ),
    );
  }
}
