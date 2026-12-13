import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/add/add_draft.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/expenses/expense_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_maths.dart';
import '../accounts/v3_account_chips.dart';
import '../accounts/v3_account_sheets.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../spends/budget_months.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_avatar_stack.dart';
import '../widgets/v3_button.dart';
import '../widgets/v3_chip.dart';
import '../widgets/v3_icons.dart';
import '../widgets/v3_toast.dart';
import 'v3_add_again_spend_sheet.dart';
import 'v3_add_sheet_frame.dart';
import 'v3_add_spend_step1_sheet.dart';
import 'v3_inline_mono_text.dart';
import 'v3_same_spend_sheet.dart';
import 'v3_spend_note_sheet.dart';
import 'v3_spend_when_picker_sheet.dart';
import '../view/partner_words.dart';

/// Household attribution choice under `WHOSE` on Step 2 of Add a spend
/// (`V3.2e` item 1; Figma `486:15535` & `486:16147`, `spends.js:248, 294–295`).
enum V3SpendWhose {
  both,
  you,
  partner,
}

/// Computes the explanatory line rendered directly below the `WHOSE` chips
/// (`486:15565`, `486:16177`, `spends.js:295`):
/// - [V3SpendWhose.both]: `"Split evenly, ₹<half> each."`
/// - [V3SpendWhose.you]: `"Counts as yours."`
/// - [V3SpendWhose.partner]: `"Counts as <partnerName>’s."`
String computeV3SpendWhoseSubline({
  required V3SpendWhose whose,
  required double amount,
  required String partnerName,
}) {
  switch (whose) {
    case V3SpendWhose.both:
      final halfFormatted = formatCoveAmount(amount / 2.0);
      return 'Split evenly, ₹$halfFormatted each.';
    case V3SpendWhose.you:
      return 'Counts as yours.';
    case V3SpendWhose.partner:
      final cleanPartner =
          partnerName.trim().isNotEmpty ? partnerName.trim() : kYourPartner;
      return 'Counts as ${partnerMidSentence(cleanPartner)}’s.';
  }
}

/// Payment methods really stored by Cove on `LocalExpenses.paymentMethod`
/// (`V3.2e` item 2; Figma `486:15569`).
///
/// Cards with a last four (`··4521` in Figma) do not exist until Phase 5
/// (`Accounts and cards`), so Phase 2 shows the plain `"Card"` chip.
enum V3SpendPaymentMethod {
  upi(label: 'UPI', wireValue: 'upi'),
  card(label: 'Card', wireValue: 'card'),
  cash(label: 'Cash', wireValue: 'cash'),
  bankTransfer(label: 'Bank transfer', wireValue: 'bank_transfer');

  final String label;
  final String wireValue;

  const V3SpendPaymentMethod({
    required this.label,
    required this.wireValue,
  });
}

const Object _kStep2DraftSentinel = Object();

/// Preserved Step 2 form selections so stepping `<` back to Step 1 and pressing
/// `Next` again keeps what the user already picked.
@immutable
class V3SpendStep2Draft {
  final V3SpendWhose? whose;
  final V3SpendPaymentMethod paymentMethod;
  final String? accountRef;
  final DateTime? when;
  final String note;

  const V3SpendStep2Draft({
    this.whose,
    this.paymentMethod = V3SpendPaymentMethod.upi,
    this.accountRef,
    this.when,
    this.note = '',
  });

  V3SpendStep2Draft copyWith({
    V3SpendWhose? whose,
    V3SpendPaymentMethod? paymentMethod,
    Object? accountRef = _kStep2DraftSentinel,
    DateTime? when,
    String? note,
  }) {
    return V3SpendStep2Draft(
      whose: whose ?? this.whose,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      accountRef: identical(accountRef, _kStep2DraftSentinel)
          ? this.accountRef
          : accountRef as String?,
      when: when ?? this.when,
      note: note ?? this.note,
    );
  }
}

/// Step 2 (`"Whose and how"`) and Save of the v3 Add a spend flow (`V3.2e`;
/// Figma `486:15535`, `486:15590`, `486:15713`, `486:16147`, `486:16202`,
/// `486:16228`; `03-prototype/src/spends.js` & `wave4.js`):
///
/// 1. The name as the title with `"₹842 · Groceries"` under it (change 20,
///    692:18587); with no name, `"₹2,491 on Gifts"`.
/// 2. `WHOSE` chips (`Both`, `You`, `<Partner>`) with real household profile
///    names and avatars ([V3AvatarStack]), defaulting to `Both` (`You` in a solo
///    home), and the dynamic sub-line (`"Split evenly, ₹<half> each."`,
///    `"Counts as yours."`, or `"Counts as <Partner>’s."`).
/// 3. `PAID WITH` chips (`UPI` default, plain `Card`, `Cash`, `Bank transfer`)
///    storing the existing `paymentMethod` wire values (`upi`, `card`, `cash`,
///    `bank_transfer`).
/// 4. `When` row opening [V3SpendWhenPickerSheet] (`"Which day?"`: the last
///    seven days; change 28, the day only, the time kept quietly).
/// 5. `Note` row opening [V3SpendNoteSheet]: the real note, or
///    `"Anything to remember"` (change 20).
/// 6. Same-spend guard ([detectSameSpend] + [V3SameSpendSheet]): when `Save spend`
///    finds the same title and amount within six days either side of the
///    spend's day (change 69), shows
///    `"ADDED ALREADY?"` (`"Add it again"` / `"Don’t add"`); `"Don’t add"`
///    closes without saving and shows `"Not added. The first one stays."` on the
///    Spends destination.
/// 7. `Save spend` writes through `ExpenseController.logExpense` (same single
///    `expense_logged` outbox event, activity log entry, and partner notification
///    as v2), closes the sheet, and shows the `3.2s` Undo toast (`Rule 6`).
class V3AddSpendStep2Sheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_add_spend_step2_sheet');
  static const ValueKey<String> headingKey =
      ValueKey<String>('v3_add_spend_step2_heading');
  static const ValueKey<String> whoseSublineKey =
      ValueKey<String>('v3_add_spend_step2_whose_subline');
  static const ValueKey<String> whenRowKey =
      ValueKey<String>('v3_add_spend_when_row');
  static const ValueKey<String> noteRowKey =
      ValueKey<String>('v3_add_spend_note_row');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_add_spend_save_button');

  static ValueKey<String> whoseChipKey(V3SpendWhose whose) =>
      ValueKey<String>('v3_add_spend_whose_${whose.name}');

  static ValueKey<String> paymentChipKey(V3SpendPaymentMethod method) =>
      ValueKey<String>('v3_add_spend_method_${method.wireValue}');

  static ValueKey<String> cardChipKey(String accountId) =>
      V3AccountChips.accountChipKey(accountId);

  static const ValueKey<String> addAccountChipKey =
      V3AccountChips.addAccountChipKey;

  final V3SpendStep1Draft step1Draft;
  final V3SpendStep2Draft? initialStep2Draft;
  final DateTime? anchor;
  final VoidCallback? onBack;
  final ValueChanged<V3SpendStep2Draft>? onStep2Changed;
  final ValueChanged<String?>? onClose;
  final VoidCallback? onNavigateToSpends;
  final V3ToastHostState? toastHost;

  const V3AddSpendStep2Sheet({
    super.key,
    required this.step1Draft,
    this.initialStep2Draft,
    this.anchor,
    this.onBack,
    this.onStep2Changed,
    this.onClose,
    this.onNavigateToSpends,
    this.toastHost,
  });

  @override
  ConsumerState<V3AddSpendStep2Sheet> createState() =>
      _V3AddSpendStep2SheetState();
}

class _V3AddSpendStep2SheetState extends ConsumerState<V3AddSpendStep2Sheet> {
  V3SpendWhose? _whose;
  late V3SpendPaymentMethod _paymentMethod;
  String? _selectedAccountId;
  bool _userSelectedPayment = false;
  DateTime? _selectedWhen;
  late String _note;
  LocalExpense? _pendingDuplicate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialStep2Draft;
    _whose = initial?.whose;
    if (initial != null) {
      _userSelectedPayment = true;
      _paymentMethod = initial.paymentMethod;
      final cleanRef = initial.accountRef?.trim();
      _selectedAccountId =
          (cleanRef == null || cleanRef.isEmpty) ? null : cleanRef;
    } else {
      final preselectedCardId = ref.read(v3PreselectedSpendCardIdProvider);
      if (preselectedCardId != null) {
        _paymentMethod = V3SpendPaymentMethod.card;
        _selectedAccountId = preselectedCardId;
      } else {
        _paymentMethod = V3SpendPaymentMethod.upi;
        _selectedAccountId = null;
      }
    }
    _selectedWhen = initial?.when;
    _note = initial?.note ?? '';
  }

  DateTime _resolveInitialWhen(DateTime now) {
    final anchor = widget.anchor;
    if (anchor != null) {
      final anchorDay = v3DateOnly(anchor);
      final today = v3DateOnly(now);
      if (anchorDay.isBefore(today)) {
        return DateTime(
          anchorDay.year,
          anchorDay.month,
          anchorDay.day,
          now.hour,
          now.minute,
        );
      }
    }
    return now;
  }

  DateTime _effectiveWhen(DateTime now) => clampV3SpendDateToPastOrToday(
        _selectedWhen ?? _resolveInitialWhen(now),
        now: now,
      );

  V3SpendWhose _effectiveWhose(bool hasPartner) {
    if (!hasPartner) return V3SpendWhose.you;
    return _whose ?? V3SpendWhose.both;
  }

  void _emitDraftUpdate({required bool hasPartner, required DateTime now}) {
    widget.onStep2Changed?.call(
      V3SpendStep2Draft(
        whose: _effectiveWhose(hasPartner),
        paymentMethod: _paymentMethod,
        accountRef: _paymentMethod == V3SpendPaymentMethod.card
            ? _selectedAccountId
            : null,
        when: _effectiveWhen(now),
        note: _note,
      ),
    );
  }

  void _closeSheet([String? createdId]) {
    if (widget.onClose != null) {
      widget.onClose!(createdId);
    } else {
      Navigator.of(context).pop(createdId);
    }
  }

  Future<void> _openWhenPicker(DateTime now, bool hasPartner) async {
    final picked = await V3SpendWhenPickerSheet.show(
      context: context,
      initialDateTime: _effectiveWhen(now),
      now: now,
    );
    if (!mounted || picked == null) return;
    final clamped = clampV3SpendDateToPastOrToday(picked, now: now);
    setState(() => _selectedWhen = clamped);
    _emitDraftUpdate(hasPartner: hasPartner, now: now);
  }

  Future<void> _openNoteSheet(
    String categoryLabel,
    DateTime now,
    bool hasPartner,
  ) async {
    final updatedNote = await V3SpendNoteSheet.show(
      context: context,
      initialNote: _note,
      category: categoryLabel,
    );
    if (!mounted || updatedNote == null) return;
    setState(() => _note = updatedNote);
    _emitDraftUpdate(hasPartner: hasPartner, now: now);
  }

  Future<void> _handleSavePressed() async {
    await _attemptSave(forceSave: false);
  }

  Future<void> _attemptSave({required bool forceSave}) async {
    if (_saving) return;

    final now = ref.homeNow();
    final tzOffset = ref.read(homeTimeZoneOffsetProvider);
    final header = ref.read(v3HomeHeaderProvider);
    final hasPartner =
        ref.read(activeHomeHasPartnerProvider) || header.partner != null;
    final authUser = ref.read(authProvider).value;
    final partnerProfile = ref.read(partnerProfileProvider);

    final categoryLabel = resolveSpendCategoryLabel(widget.step1Draft.category);
    final trimmedNote = _note.trim();
    final name = widget.step1Draft.name.trim();
    // Change 20: the name from step 1 is the title and the note stays a
    // note. With no name, the note (or the category) is the title, as before.
    final resolvedTitle = name.isNotEmpty
        ? name
        : (trimmedNote.isNotEmpty ? trimmedNote : categoryLabel);
    final savedNote =
        name.isNotEmpty && trimmedNote.isNotEmpty ? trimmedNote : null;
    final chosenWhen = _effectiveWhen(now);

    if (!forceSave) {
      final allSpends = ref.read(v3AllDayToDaySpendsProvider);
      // Change 69: the same name and amount within six days either side.
      final duplicate = detectSameSpend(
        title: resolvedTitle,
        amount: widget.step1Draft.amount,
        expenses: allSpends,
        now: chosenWhen,
        timeZoneOffset: tzOffset,
      );
      if (duplicate != null) {
        setState(() => _pendingDuplicate = duplicate);
        return;
      }
    }

    final viewerUserId = header.currentUserId ?? authUser?.id ?? 'user_alex';
    final rawPartnerId = header.partnerUserId ?? partnerProfile.userId;
    final partnerUserId =
        (rawPartnerId != null && rawPartnerId.trim().isNotEmpty)
            ? rawPartnerId.trim()
            : 'partner_user';

    final whose = _effectiveWhose(hasPartner);
    final String paidBy;
    final ExpenseVisibility visibility;
    switch (whose) {
      case V3SpendWhose.both:
        paidBy = viewerUserId;
        visibility = hasPartner
            ? ExpenseVisibility.shared
            : ExpenseVisibility.partnerCanSee;
      case V3SpendWhose.you:
        paidBy = viewerUserId;
        visibility = ExpenseVisibility.partnerCanSee;
      case V3SpendWhose.partner:
        paidBy = hasPartner ? partnerUserId : viewerUserId;
        visibility = ExpenseVisibility.partnerCanSee;
    }

    setState(() {
      _saving = true;
      _pendingDuplicate = null;
    });

    try {
      final homeCurrency = ref.read(activeHomeProvider).value?.currency;
      final currencyCode =
          (homeCurrency != null && homeCurrency.trim().isNotEmpty)
              ? homeCurrency.trim()
              : ref.read(currencyPreferenceProvider).code;
      final controller = ref.read(expenseControllerProvider);

      final savedAccountRef = _paymentMethod == V3SpendPaymentMethod.card
          ? _selectedAccountId
          : null;

      final createdId = await controller.logExpense(
        title: resolvedTitle,
        amount: widget.step1Draft.amount,
        currency: currencyCode,
        expenseDate: chosenWhen,
        paidBy: paidBy,
        category: categoryLabel,
        notes: savedNote,
        paymentMethod: _paymentMethod.wireValue,
        accountRef: savedAccountRef,
        isTransfer: false,
        visibility: visibility,
      );

      ref.read(v3LastSavedSpendPaymentProvider.notifier).recordSave(
            paymentMethod: _paymentMethod.wireValue,
            accountRef: savedAccountRef,
            savedAt: now,
          );

      try {
        await ref
            .read(addAgainPreferenceProvider.notifier)
            .setAgain(AddKind.expense, createdId);
      } catch (_) {}

      if (!mounted) return;

      final monthKey = formatBudgetMonthKey(now);
      final existingMonthSpends = ref.read(v3MonthSpendsProvider(monthKey));
      final monthSpends = <LocalExpense>[
        ...existingMonthSpends,
        if (formatBudgetMonthKey(chosenWhen) == monthKey &&
            !existingMonthSpends.any((e) => e.id == createdId))
          LocalExpense(
            id: createdId,
            homeId: ref.read(activeHomeIdProvider) ?? '',
            title: resolvedTitle,
            amount: widget.step1Draft.amount,
            currency: currencyCode,
            paidBy: paidBy,
            splitRatio: visibility == ExpenseVisibility.shared ? 0.5 : 0.0,
            expenseDate: chosenWhen,
            category: categoryLabel,
            paymentMethod: _paymentMethod.wireValue,
            accountRef: savedAccountRef,
            isTransfer: false,
            createdAt: now,
          ),
      ];
      final monthBudget = ref.read(v3BudgetForMonthProvider(monthKey));
      final totalsAfter = computeMonthSpendTotals(
        month: monthKey,
        expenses: monthSpends,
        monthBudget: monthBudget,
        now: now,
        timeZoneOffset: tzOffset,
      );

      final toastMsg = totalsAfter.isOverBudget
          ? 'Saved. ${totalsAfter.monthName} is ₹${formatCoveAmount(totalsAfter.overBy)} over.'
          : 'Saved ₹${formatCoveAmount(widget.step1Draft.amount)} on $categoryLabel';

      showV3AddFlowToast(
        context: context,
        toastHost: widget.toastHost,
        message: toastMsg,
        onUndo: () async {
          await controller.deleteExpense(
            createdId,
            visibility: visibility,
          );
        },
      );

      _closeSheet(createdId);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _handleSameSpendDontAdd() {
    setState(() => _pendingDuplicate = null);
    widget.onNavigateToSpends?.call();
    showV3AddFlowToast(
      context: context,
      toastHost: widget.toastHost,
      message: 'Not added. The first one stays.',
    );
    _closeSheet();
  }

  /// Change 20 (692:18587): the name as the title, `"₹842 · Groceries"`
  /// under it. With no name, the `"₹2,491 on Gifts"` heading (486:15535).
  Widget _buildHeading(BuildContext context, String categoryLabel) {
    final amountFormatted = formatCoveAmount(widget.step1Draft.amount);
    final name = widget.step1Draft.name.trim();
    if (name.isNotEmpty) {
      return Column(
        key: V3AddSpendStep2Sheet.headingKey,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              name,
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.xxs),
          V3InlineMonoText(
            text: '₹$amountFormatted · $categoryLabel',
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
    final figureStyle = V3Text.monoCard
        .copyWith(color: V3Colors.ink)
        .resolveBold(context);
    final proseStyle = V3Text.sheetTitle
        .copyWith(color: V3Colors.ink)
        .resolveBold(context);

    return Semantics(
      header: true,
      child: Text.rich(
        key: V3AddSpendStep2Sheet.headingKey,
        TextSpan(
          children: [
            TextSpan(text: '₹$amountFormatted', style: figureStyle),
            TextSpan(text: ' on $categoryLabel', style: proseStyle),
          ],
        ),
      ),
    );
  }

  Widget _buildWhoseSection({
    required BuildContext context,
    required bool hasPartner,
    required V3AvatarPerson viewer,
    required V3AvatarPerson? partner,
    required String partnerName,
    required V3SpendWhose selectedWhose,
    required DateTime now,
  }) {
    final subline = computeV3SpendWhoseSubline(
      whose: selectedWhose,
      amount: widget.step1Draft.amount,
      partnerName: partnerName,
    );

    void select(V3SpendWhose next) {
      setState(() => _whose = next);
      _emitDraftUpdate(hasPartner: hasPartner, now: now);
    }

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
                key: V3AddSpendStep2Sheet.whoseChipKey(V3SpendWhose.both),
                label: 'Both',
                hasLeadingAvatar: true,
                selected: selectedWhose == V3SpendWhose.both,
                onSelected: (_) => select(V3SpendWhose.both),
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
              key: V3AddSpendStep2Sheet.whoseChipKey(V3SpendWhose.you),
              label: 'You',
              hasLeadingAvatar: true,
              selected: selectedWhose == V3SpendWhose.you,
              onSelected: (_) => select(V3SpendWhose.you),
              leading: V3AvatarStack(
                people: <V3AvatarPerson>[viewer],
                size: V3AvatarSize.s24,
              ),
            ),
            if (hasPartner && partner != null)
              V3Chip(
                key: V3AddSpendStep2Sheet.whoseChipKey(V3SpendWhose.partner),
                label: partnerName,
                hasLeadingAvatar: true,
                selected: selectedWhose == V3SpendWhose.partner,
                onSelected: (_) => select(V3SpendWhose.partner),
                leading: V3AvatarStack(
                  people: <V3AvatarPerson>[partner],
                  size: V3AvatarSize.s24,
                ),
              ),
          ],
        ),
        const SizedBox(height: V3Space.sm),
        V3InlineMonoText(
          key: V3AddSpendStep2Sheet.whoseSublineKey,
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

  Future<void> _handleAddAccountTap({
    required bool hasPartner,
    required DateTime now,
  }) async {
    // V3.16g: the + asks "A card / An account" first.
    final createdId = await openAddAccount(
      context,
      toastHost: widget.toastHost,
    );
    if (createdId == null || createdId.isEmpty || !mounted) return;

    final addedKind = await _resolveAddedAccountKind(createdId);
    if (!mounted) return;
    if (addedKind == null || addedKind == AccountKind.card) {
      setState(() {
        _userSelectedPayment = true;
        _paymentMethod = V3SpendPaymentMethod.card;
        _selectedAccountId = createdId;
      });
      _emitDraftUpdate(hasPartner: hasPartner, now: now);
    }
  }

  Widget _buildPaidWithSection({
    required BuildContext context,
    required bool hasPartner,
    required DateTime now,
    required List<LocalAccount> activeCards,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    Widget buildMethodChip(V3SpendPaymentMethod method) {
      final isSelected = _paymentMethod == method && _selectedAccountId == null;
      return V3Chip(
        key: V3AddSpendStep2Sheet.paymentChipKey(method),
        label: method.label,
        selected: isSelected,
        onSelected: (_) {
          setState(() {
            _userSelectedPayment = true;
            _paymentMethod = method;
            _selectedAccountId = null;
          });
          _emitDraftUpdate(hasPartner: hasPartner, now: now);
        },
      );
    }

    Widget buildCardChip(LocalAccount card) {
      final isSelected = _paymentMethod == V3SpendPaymentMethod.card &&
          _selectedAccountId == card.id;
      return V3AccountChipItem(
        key: V3AddSpendStep2Sheet.cardChipKey(card.id),
        entry: V3AccountChipEntry.account(
          account: card,
          isSelected: isSelected,
        ),
        onTap: () {
          setState(() {
            _userSelectedPayment = true;
            _paymentMethod = V3SpendPaymentMethod.card;
            _selectedAccountId = card.id;
          });
          _emitDraftUpdate(hasPartner: hasPartner, now: now);
        },
      );
    }

    final chips = <Widget>[
      buildMethodChip(V3SpendPaymentMethod.upi),
      if (activeCards.isEmpty)
        buildMethodChip(V3SpendPaymentMethod.card)
      else
        for (final card in activeCards) buildCardChip(card),
      buildMethodChip(V3SpendPaymentMethod.cash),
      buildMethodChip(V3SpendPaymentMethod.bankTransfer),
      V3AddAccountChip(
        key: V3AddSpendStep2Sheet.addAccountChipKey,
        onTap: () => _handleAddAccountTap(hasPartner: hasPartner, now: now),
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
    final activeCards = ref.watch(v3ActiveCardAccountsProvider);

    ref.listen<String?>(v3PreselectedSpendCardIdProvider, (previous, next) {
      if (_userSelectedPayment || widget.initialStep2Draft != null) return;
      if (next != null && _selectedAccountId != next) {
        setState(() {
          _paymentMethod = V3SpendPaymentMethod.card;
          _selectedAccountId = next;
        });
      } else if (next == null && _selectedAccountId != null) {
        setState(() {
          _paymentMethod = V3SpendPaymentMethod.upi;
          _selectedAccountId = null;
        });
      }
    });

    final partnerName = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : (partnerProfile.displayName.trim().isNotEmpty
            ? partnerProfile.displayName.trim()
            : kYourPartner);

    final partnerAvatar = header.partner ??
        (hasPartner
            ? V3AvatarPerson(
                name: partnerName,
                avatarUrl: partnerProfile.avatarUrl,
              )
            : null);

    if (_pendingDuplicate != null) {
      return V3SameSpendSheet(
        existingSpend: _pendingDuplicate!,
        header: V3HomeHeaderData(
          viewer: header.viewer,
          partner: partnerAvatar,
          currentUserId: header.currentUserId,
          partnerUserId: header.partnerUserId ?? partnerProfile.userId,
        ),
        timeZoneOffset: tzOffset,
        now: now,
        onAddAgain: () => unawaited(_attemptSave(forceSave: true)),
        onDontAdd: _handleSameSpendDontAdd,
      );
    }

    final categoryLabel = resolveSpendCategoryLabel(widget.step1Draft.category);
    final selectedWhose = _effectiveWhose(hasPartner);
    final effectiveWhen = _effectiveWhen(now);
    final whenText = formatV3SpendWhenRow(effectiveWhen, now: now);
    final trimmedNote = _note.trim();
    final hasNote = trimmedNote.isNotEmpty;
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
      hasNote ? trimmedNote : 'Anything to remember',
      textAlign: TextAlign.right,
      maxLines: textScale > 1.0 ? null : 1,
      overflow: textScale > 1.0 ? null : TextOverflow.ellipsis,
      style: V3Text.cardTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: hasNote ? V3Colors.graphite : V3Colors.midText,
      ),
    );

    return V3AddSheetFrame(
      key: V3AddSpendStep2Sheet.sheetKey,
      headerTitle: 'New spend',
      stepLabel: '2/2',
      hasUnsavedInput: true,
      onBack: widget.onBack,
      onTryStepBack: widget.onBack == null
          ? null
          : () {
              widget.onBack!();
              return true;
            },
      onCloseConfirmed: () => _closeSheet(),
      bodyHorizontalPadding: 0.0,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
            child: RepaintBoundary(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeading(context, categoryLabel),
                  const SizedBox(height: V3Space.md),
                  _buildWhoseSection(
                    context: context,
                    hasPartner: hasPartner,
                    viewer: header.viewer,
                    partner: partnerAvatar,
                    partnerName: partnerName,
                    selectedWhose: selectedWhose,
                    now: now,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: V3Space.pickerGap),
          RepaintBoundary(
            child: _buildPaidWithSection(
              context: context,
              hasPartner: hasPartner,
              now: now,
              activeCards: activeCards,
            ),
          ),
          const SizedBox(height: V3Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
            child: RepaintBoundary(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildDetailRow(
                    context: context,
                    rowKey: V3AddSpendStep2Sheet.whenRowKey,
                    label: 'When',
                    valueWidget: whenValueWidget,
                    semanticValue: whenText,
                    topRuleColor: V3Colors.ink,
                    onTap: () => _openWhenPicker(now, hasPartner),
                  ),
                  _buildDetailRow(
                    context: context,
                    rowKey: V3AddSpendStep2Sheet.noteRowKey,
                    label: 'Note',
                    valueWidget: noteValueWidget,
                    semanticValue: hasNote ? trimmedNote : 'Anything to remember',
                    topRuleColor: V3Colors.line,
                    onTap: () => _openNoteSheet(categoryLabel, now, hasPartner),
                  ),
                  const SizedBox(height: V3Space.pageMargin),
                  V3Button.primary(
                    key: V3AddSpendStep2Sheet.saveButtonKey,
                    label: 'Save spend',
                    expand: true,
                    onPressed: _saving ? null : _handleSavePressed,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
