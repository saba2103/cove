import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../accounts/account_label_format.dart';
import '../accounts/account_maths.dart' show AccountChipPlace;
import '../accounts/v3_account_chips.dart';
import '../add/v3_inline_mono_text.dart';
import '../charts/v3_tick_bar.dart';
import '../commitments/commitment_backfill.dart' show parseCommitmentDateKey;
import '../home/home_headline.dart';
import '../../sync/providers/active_home_provider.dart';
import '../accounts/account_providers.dart' show v3FilteredAccountsProvider;
import '../income/v3_income_pickers.dart'
    show V3IncomeActionRow, V3IncomeAmountField, V3IncomeUnderlineTextField;
import '../loans/v3_loan_pickers.dart' show V3LoanDueOnPickerSheet;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'saving_bring_in.dart';
import 'saving_data.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_providers.dart';
import 'saving_sheet_helpers.dart';
import 'v3_saving_pickers.dart';
import 'v3_savings_page.dart';

/// Opens "Bring in what you have" (`V3.6g`). On Done it closes any sheet
/// underneath, opens Savings (unless it is already showing) and shows the
/// toast whose Undo removes the whole run. Resolves to `true` when written.
Future<bool> openBringInFlow(
  BuildContext context, {
  V3ToastHostState? toastHost,
}) async {
  final nav = Navigator.of(context);
  final host = toastHost ?? V3ToastHost.maybeOf(context);
  final result = await V3Sheet.show<V3BringInCommitResult>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Close Bring in',
    builder: (dialogContext) => _BringInBackdrop(
      child: V3BringInSheet(
        onCompleted: (r) => Navigator.of(dialogContext).pop(r),
      ),
    ),
  );
  if (result == null) return false;
  final toast = CoveToastEntry(
    message: kBringInToastMessage,
    undoLabel: 'Undo',
    onUndo: () => unawaited(result.undo()),
  );
  final pushed = nav.mounted && showSavingsAfterBringIn(nav, toast: toast);
  if (!pushed && host != null && host.mounted) host.show(toast);
  return true;
}

/// Closes the sheets above the current page, then opens Savings when it is
/// not the page underneath (showing [toast] there). Returns `true` when it
/// pushed Savings.
bool showSavingsAfterBringIn(NavigatorState nav, {CoveToastEntry? toast}) {
  String? topName;
  nav.popUntil((route) {
    if (route is PopupRoute) return false;
    topName = route.settings.name;
    return true;
  });
  if (topName == V3SavingsPage.routeName) return false;
  unawaited(V3SavingsPage.push(nav.context, toastOnOpen: toast));
  return true;
}

class _BringInBackdrop extends StatelessWidget {
  final Widget child;
  const _BringInBackdrop({required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          key: const ValueKey<String>('v3_bring_in_scrim'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            V3SavingSheetShellState? found;
            void visit(Element el) {
              if (found != null) return;
              if (el is StatefulElement && el.state is V3SavingSheetShellState) {
                found = el.state as V3SavingSheetShellState;
                return;
              }
              el.visitChildren(visit);
            }

            context.visitChildElements(visit);
            found?.requestClose();
          },
          child: const SizedBox.expand(),
        ),
        Align(alignment: Alignment.bottomCenter, child: child),
      ],
    );
  }
}

/// The three-step Bring in sheet (`486:25903`, `486:25949`, `486:26022`).
/// Nothing is written until "Done · go to Savings".
class V3BringInSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>('v3_bring_in_sheet');
  static const ValueKey<String> stepLabelKey =
      ValueKey<String>('v3_bring_in_step_label');
  static const ValueKey<String> titleKey = ValueKey<String>('v3_bring_in_title');
  static const ValueKey<String> newKindChipKey =
      ValueKey<String>('v3_bring_in_new_kind');
  static const ValueKey<String> nextKey = ValueKey<String>('v3_bring_in_next');
  static const ValueKey<String> oneByOneKey =
      ValueKey<String>('v3_bring_in_one_by_one');
  static const ValueKey<String> heldWithKey =
      ValueKey<String>('v3_bring_in_held_with');
  static const ValueKey<String> putInKey = ValueKey<String>('v3_bring_in_put_in');
  static const ValueKey<String> worthKey = ValueKey<String>('v3_bring_in_worth');
  static const ValueKey<String> rateKey = ValueKey<String>('v3_bring_in_rate');
  static const ValueKey<String> maturesOnKey =
      ValueKey<String>('v3_bring_in_matures_on');
  static const ValueKey<String> rateLineKey =
      ValueKey<String>('v3_bring_in_rate_line');
  static const ValueKey<String> liveChipKey =
      ValueKey<String>('v3_bring_in_live_chip');
  static const ValueKey<String> negativeLineKey =
      ValueKey<String>('v3_bring_in_negative_line');
  static const ValueKey<String> sipYesKey = ValueKey<String>('v3_bring_in_sip_yes');
  static const ValueKey<String> sipNoKey = ValueKey<String>('v3_bring_in_sip_no');
  static const ValueKey<String> everyMonthKey =
      ValueKey<String>('v3_bring_in_every_month');
  static const ValueKey<String> dueOnKey = ValueKey<String>('v3_bring_in_due_on');
  static const ValueKey<String> paysFromKey =
      ValueKey<String>('v3_bring_in_pays_from');
  static const ValueKey<String> goalKey = ValueKey<String>('v3_bring_in_goal');
  static const ValueKey<String> heroKey = ValueKey<String>('v3_bring_in_hero');
  static const ValueKey<String> resultKey = ValueKey<String>('v3_bring_in_result');
  static const ValueKey<String> calmLineKey =
      ValueKey<String>('v3_bring_in_calm_line');
  static const ValueKey<String> doneKey = ValueKey<String>('v3_bring_in_done');

  static ValueKey<String> kindChipKey(String kindKey) =>
      ValueKey<String>('v3_bring_in_kind_$kindKey');
  static ValueKey<String> summaryRowKey(String kindKey) =>
      ValueKey<String>('v3_bring_in_row_$kindKey');

  /// Called with what Done wrote (or `null` when closed without writing).
  final ValueChanged<V3BringInCommitResult?>? onCompleted;

  /// Dev gallery and goldens: start on a given step with drafts filled in.
  final int initialStep;
  final List<V3BringInPick> initialPicks;
  final Map<String, List<V3BringInEntryDraft>> initialDrafts;
  final int initialKindIndex;

  /// Dev gallery: replaces the write on Done.
  final Future<void> Function(V3BringInSummary summary)? onCommitOverride;

  const V3BringInSheet({
    super.key,
    this.onCompleted,
    this.initialStep = 1,
    this.initialPicks = const <V3BringInPick>[],
    this.initialDrafts = const <String, List<V3BringInEntryDraft>>{},
    this.initialKindIndex = 0,
    this.onCommitOverride,
  });

  @override
  ConsumerState<V3BringInSheet> createState() => _V3BringInSheetState();
}

class _V3BringInSheetState extends ConsumerState<V3BringInSheet> {
  late int _step = widget.initialStep;
  late final List<V3BringInPick> _picks = [...widget.initialPicks];
  late final Map<String, List<V3BringInEntryDraft>> _drafts = {
    for (final e in widget.initialDrafts.entries) e.key: [...e.value],
  };
  late int _kindIndex = widget.initialKindIndex;
  int _entryIndex = 0;
  final List<V3BringInPick> _customPicks = <V3BringInPick>[];
  bool _busy = false;

  final _heldWith = TextEditingController();
  final _putIn = TextEditingController();
  final _worth = TextEditingController();
  final _rate = TextEditingController();
  final _heldWithFocus = FocusNode();
  final _putInFocus = FocusNode();
  final _worthFocus = FocusNode();
  final _rateFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    for (final p in widget.initialPicks) {
      if (p.isCustom) _customPicks.add(p);
    }
    for (final f in [_heldWithFocus, _putInFocus, _worthFocus, _rateFocus]) {
      f.addListener(_refresh);
    }
    if (_step == 2) _loadEntry();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in [_heldWith, _putIn, _worth, _rate]) {
      c.dispose();
    }
    for (final f in [_heldWithFocus, _putInFocus, _worthFocus, _rateFocus]) {
      f.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // State helpers
  // ---------------------------------------------------------------------------

  V3BringInPick get _pick => _picks[_kindIndex];

  List<V3BringInEntryDraft> _entriesFor(V3BringInPick pick) =>
      _drafts.putIfAbsent(
        pick.kindKey,
        () => <V3BringInEntryDraft>[V3BringInEntryDraft.blankFor(pick)],
      );

  V3BringInEntryDraft get _entry => _entriesFor(_pick)[_entryIndex];

  set _entry(V3BringInEntryDraft next) =>
      _entriesFor(_pick)[_entryIndex] = next;

  void _loadEntry() {
    final e = _entry;
    _heldWith.text = e.heldWith;
    _putIn.text = e.rawPutIn;
    _worth.text = e.rawWorth;
    _rate.text = e.rawRate;
  }

  void _storeEntry() {
    if (_step != 2 || _picks.isEmpty) return;
    _entry = _entry.copyWith(
      heldWith: _heldWith.text,
      rawPutIn: _putIn.text,
      rawWorth: _worth.text,
      rawRate: _rate.text,
    );
  }

  bool get _hasUnsavedInput {
    if (_picks.isNotEmpty) return true;
    return _drafts.values.any(
      (list) => list.any((d) => d.hasInputComparedTo(const V3BringInEntryDraft())),
    );
  }

  void _close([V3BringInCommitResult? result]) {
    if (widget.onCompleted != null) {
      widget.onCompleted!(result);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(result);
    }
  }

  // ---------------------------------------------------------------------------
  // Step 1
  // ---------------------------------------------------------------------------

  List<V3BringInPick> _chipKinds(V3PortfolioSummary portfolio) {
    final worthByKey = <String, int>{
      for (final h in portfolio.holdings)
        if (h.hasMoney) h.kindKey: h.worthNowPaise,
    };
    final kinds = ref.watch(v3SavingKindsProvider);
    return <V3BringInPick>[
      for (final k in kinds)
        if (!k.isArchived)
          V3BringInPick.fromKind(k, existingWorthPaise: worthByKey[k.key] ?? 0),
      ..._customPicks,
    ];
  }

  Future<void> _toggle(V3BringInPick pick) async {
    final at = _picks.indexWhere((p) => p.kindKey == pick.kindKey);
    if (at >= 0) {
      setState(() => _picks.removeAt(at));
      return;
    }
    if (pick.hasMoney) {
      final ok = await V3BringInAddToWhatsThereSheet.show(context, pick);
      if (!ok || !mounted) return;
    }
    setState(() => _picks.add(pick));
  }

  Future<void> _addCustomKind() async {
    V3BringInPick? created;
    await V3NewSavingKindSheet.show(
      context: context,
      onCreateOverride: (name, ratePct) async {
        created = V3BringInPick.custom(name: name, ratePct: ratePct);
        return created!.kindKey;
      },
    );
    if (!mounted || created == null) return;
    setState(() {
      _customPicks.add(created!);
      _picks.add(created!);
    });
  }

  void _startStepTwo(List<V3BringInPick> chipOrder) {
    final order = <String, int>{
      for (var i = 0; i < chipOrder.length; i++) chipOrder[i].kindKey: i,
    };
    _picks.sort((a, b) => (order[a.kindKey] ?? 1 << 20)
        .compareTo(order[b.kindKey] ?? 1 << 20));
    final keep = {for (final p in _picks) p.kindKey};
    _drafts.removeWhere((k, _) => !keep.contains(k));
    setState(() {
      _step = 2;
      _kindIndex = 0;
      _entryIndex = 0;
      _loadEntry();
    });
  }

  // ---------------------------------------------------------------------------
  // Step 2 navigation
  // ---------------------------------------------------------------------------

  void _next() {
    FocusManager.instance.primaryFocus?.unfocus();
    _storeEntry();
    setState(() {
      if (_kindIndex < _picks.length - 1) {
        _kindIndex++;
        _entryIndex = 0;
        _loadEntry();
      } else {
        _step = 3;
      }
    });
  }

  void _addOneMore() {
    FocusManager.instance.primaryFocus?.unfocus();
    _storeEntry();
    setState(() {
      final list = _entriesFor(_pick)..add(V3BringInEntryDraft.blankFor(_pick));
      _entryIndex = list.length - 1;
      _loadEntry();
    });
  }

  void _back() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_step == 3) {
      setState(() {
        _step = 2;
        _kindIndex = _picks.length - 1;
        _entryIndex = _entriesFor(_pick).length - 1;
        _loadEntry();
      });
      return;
    }
    _storeEntry();
    setState(() {
      if (_entryIndex > 0) {
        _entryIndex--;
        _loadEntry();
      } else if (_kindIndex > 0) {
        _kindIndex--;
        _entryIndex = _entriesFor(_pick).length - 1;
        _loadEntry();
      } else {
        _step = 1;
      }
    });
  }

  void _update(V3BringInEntryDraft Function(V3BringInEntryDraft) f) {
    _storeEntry();
    setState(() => _entry = f(_entry));
  }

  Future<void> _pickSipAmount() async {
    final raw = await V3SavingAmountInputSheet.show(
      context: context,
      title: 'Every month',
      capsLabel: 'EVERY MONTH',
      initialRawAmount: _entry.rawSipAmount,
    );
    if (raw == null || !mounted) return;
    _update((e) => e.copyWith(rawSipAmount: raw));
  }

  Future<void> _pickDueOn(DateTime today) async {
    final picked = await V3LoanDueOnPickerSheet.show(
      context: context,
      initialDay: _entry.dueDay,
      initialLastDay: _entry.lastDay,
      today: today,
    );
    if (picked == null || !mounted) return;
    _update((e) => e.copyWith(dueDay: picked.dueDay, lastDay: picked.lastDay));
  }

  Future<void> _pickPaysFrom() async {
    final picked = await V3BringInPaysFromSheet.show(
      context,
      howItGoesIn: _entry.howItGoesIn,
      accountRef: _entry.accountRef,
    );
    if (picked == null || !mounted) return;
    _update(
      (e) => e.copyWith(
        howItGoesIn: picked.howItGoesIn,
        accountRef: picked.accountRef,
        clearAccountRef: picked.accountRef == null,
      ),
    );
  }

  Future<void> _pickGoal(List<LocalSavingGoal> goals) async {
    final picked = await V3BringInGoalSheet.show(
      context,
      goals: goals,
      selectedGoalId: _entry.goalId,
    );
    if (picked == null || !mounted) return;
    _update(
      (e) => e.copyWith(
        goalId: picked.isEmpty ? null : picked,
        clearGoalId: picked.isEmpty,
      ),
    );
  }

  Future<void> _pickMaturesOn(DateTime today) async {
    final current = _entry.maturesOn;
    final res = await V3SavingDatePickerSheet.show(
      context: context,
      title: 'Matures on',
      initialDate: current != null
          ? parseCommitmentDateKey(current)
          : DateTime(today.year + 1, today.month, today.day),
      today: today,
      earliestAllowedDate: today,
      allowClear: current != null,
    );
    if (res == null || !mounted) return;
    if (res.cleared) {
      _update((e) => e.copyWith(clearMaturesOn: true));
    } else if (res.date != null) {
      _update((e) => e.copyWith(maturesOn: formatSavingDateKey(res.date!)));
    }
  }

  // ---------------------------------------------------------------------------
  // Step 3
  // ---------------------------------------------------------------------------

  Future<void> _done(V3BringInSummary summary) async {
    if (_busy || summary.kinds.isEmpty) return;
    setState(() => _busy = true);
    try {
      if (widget.onCommitOverride != null) {
        await widget.onCommitOverride!(summary);
        if (mounted) _close();
        return;
      }
      final now = ref.read(homeClockNowProvider);
      final result = await commitBringIn(
        repo: ref.read(savingsRepositoryProvider),
        picks: _picks,
        drafts: _drafts,
        now: now,
        hasPartner: ref.read(activeHomeHasPartnerProvider),
      );
      if (mounted) _close(result);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final portfolio = ref.watch(v3PortfolioSummaryProvider);
    final now = ref.watch(homeClockNowProvider);
    final today = DateTime(now.year, now.month, now.day);

    final Widget body;
    switch (_step) {
      case 1:
        body = _buildStepOne(_chipKinds(portfolio));
      case 2:
        body = _buildStepTwo(today);
      default:
        body = _buildStepThree(
          computeBringInSummary(picks: _picks, drafts: _drafts),
        );
    }

    return V3SavingSheetShell(
      key: V3BringInSheet.sheetKey,
      iconKey: V3IconKey.folder,
      showIconPlate: _step == 1,
      confirmDiscardOnBack: false,
      onBack: _step == 1 ? null : _back,
      hasUnsavedInput: _hasUnsavedInput,
      onCloseConfirmed: _close,
      topTrailing: Semantics(
        label: 'Step $_step of 3',
        excludeSemantics: true,
        child: V3InlineMonoText(
          key: V3BringInSheet.stepLabelKey,
          text: '$_step of 3',
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ),
      child: body,
    );
  }

  Widget _title(String text) => Semantics(
        header: true,
        child: Text(
          text,
          key: V3BringInSheet.titleKey,
          style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
        ),
      );

  Widget _sub(String text) => V3InlineMonoText(
        text: text,
        proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
        monoStyle: V3Text.monoSmall.copyWith(
          fontWeight: FontWeight.w400,
          color: V3Colors.graphite,
        ),
      );

  Widget _caps(String text) => Text(
        text,
        style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
      );

  double get _runSpacing =>
      MediaQuery.textScalerOf(context).scale(1.0) > 1.2 ? V3Space.navPadding : 0;

  Widget _buildStepOne(List<V3BringInPick> chipKinds) {
    final selected = {for (final p in _picks) p.kindKey};
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: V3Space.xs),
        _title('What do you already have?'),
        const SizedBox(height: V3Space.xs),
        _sub('Pick all that apply. You’ll add each one next, in a minute.'),
        const SizedBox(height: V3Space.lg),
        _caps('YOU HAVE'),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: _runSpacing,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final k in chipKinds)
              V3Chip(
                key: V3BringInSheet.kindChipKey(k.kindKey),
                label: k.name,
                selected: selected.contains(k.kindKey),
                onSelected: (_) => _toggle(k),
              ),
            V3DashedSavingChip(
              key: V3BringInSheet.newKindChipKey,
              label: '+ New',
              semanticLabel: 'Add new saving kind',
              onTap: _addCustomKind,
            ),
          ],
        ),
        const SizedBox(height: V3Space.md),
        Text(
          'Cove never connects to your apps. You type what they show, once. '
          'Then Cove keeps count.',
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.lg),
        V3Button.primary(
          key: V3BringInSheet.nextKey,
          label: formatBringInNextLabel(_picks.length),
          expand: true,
          onPressed: _picks.isEmpty ? null : () => _startStepTwo(chipKinds),
        ),
      ],
    );
  }

  Widget _buildStepTwo(DateTime today) {
    final largeText = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    final pick = _pick;
    final draft = _entry.copyWith(
      heldWith: _heldWith.text,
      rawPutIn: _putIn.text,
      rawWorth: _worth.text,
      rawRate: _rate.text,
    );
    final preview = draft.previewFor(pick);
    final complete = draft.isCompleteFor(pick);
    final nextName =
        _kindIndex < _picks.length - 1 ? _picks[_kindIndex + 1].name : null;
    final goals = ref
        .watch(v3FilteredSavingGoalRowsProvider)
        .where((g) => g.closedAt == null)
        .toList(growable: false);
    final accounts = ref.watch(v3FilteredAccountsProvider);
    LocalAccount? account;
    for (final a in accounts) {
      if (a.id == draft.accountRef) account = a;
    }
    String? goalName;
    for (final g in goals) {
      if (g.id == draft.goalId) goalName = g.name;
    }

    return Column(
      key: ValueKey<String>('v3_bring_in_entry_${pick.kindKey}_$_entryIndex'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: V3Space.xs),
        _title(pick.name),
        const SizedBox(height: V3Space.xs),
        _sub(formatBringInKindLine(_kindIndex, _picks.length)),
        const SizedBox(height: V3Space.lg),
        V3IncomeUnderlineTextField(
          fieldKey: V3BringInSheet.heldWithKey,
          capsLabel: 'HELD WITH',
          semanticLabel: 'Held with',
          hintText: savingHeldWithHintForKind(pick.kindKey),
          controller: _heldWith,
          focusNode: _heldWithFocus,
          onChanged: (_) => _refresh(),
        ),
        const SizedBox(height: V3Space.pageMargin),
        V3IncomeAmountField(
          fieldKey: V3BringInSheet.putInKey,
          // Lakh figures fit a 320 phone at large text (V3.6j).
          largeFigure: !largeText,
          capsLabel: 'PUT IN SO FAR',
          semanticLabel: 'Put in so far',
          controller: _putIn,
          focusNode: _putInFocus,
          onChanged: (_) => _refresh(),
        ),
        const SizedBox(height: V3Space.pageMargin),
        if (pick.isRateBased) ...[
          _RateField(controller: _rate, focusNode: _rateFocus, onChanged: _refresh),
          V3IncomeActionRow(
            rowKey: V3BringInSheet.maturesOnKey,
            label: 'Matures on',
            valueText: formatSavingMaturesOnValue(draft.maturesOn),
            isPlaceholder: draft.maturesOn == null,
            onTap: () => _pickMaturesOn(today),
          ),
          Text(
            kBringInRateLine,
            key: V3BringInSheet.rateLineKey,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ] else ...[
          V3IncomeAmountField(
            fieldKey: V3BringInSheet.worthKey,
            // Lakh figures fit a 320 phone at large text (V3.6j).
            largeFigure: !largeText,
            capsLabel: 'WORTH TODAY',
            semanticLabel: 'Worth today',
            controller: _worth,
            focusNode: _worthFocus,
            onChanged: (_) => _refresh(),
          ),
          if (preview != null) ...[
            const SizedBox(height: V3Space.sheetTopPadding),
            _LiveChipRow(preview: preview),
            if (preview.isNegative) ...[
              const SizedBox(height: V3Space.xs),
              Text(
                kBringInNegativeLine,
                key: V3BringInSheet.negativeLineKey,
                style: V3Text.small.copyWith(color: V3Colors.graphite),
              ),
            ],
          ],
        ],
        const SizedBox(height: V3Space.lg),
        _caps('STILL PUTTING IN?'),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: _runSpacing,
          children: [
            V3Chip(
              key: V3BringInSheet.sipYesKey,
              label: 'Yes, an SIP',
              selected: draft.stillPuttingIn == true,
              onSelected: (_) => _update((e) => e.copyWith(stillPuttingIn: true)),
            ),
            V3Chip(
              key: V3BringInSheet.sipNoKey,
              label: 'No, stopped',
              selected: draft.stillPuttingIn == false,
              onSelected: (_) =>
                  _update((e) => e.copyWith(stillPuttingIn: false)),
            ),
          ],
        ),
        if (draft.wantsSip) ...[
          const SizedBox(height: V3Space.sm),
          V3IncomeActionRow(
            rowKey: V3BringInSheet.everyMonthKey,
            label: 'Every month',
            valueText: draft.sipPaise == null
                ? 'Add'
                : '₹${formatCoveAmount(paiseToSavingRupees(draft.sipPaise!))}',
            isPlaceholder: draft.sipPaise == null,
            monoOnlyValue: draft.sipPaise != null,
            showTopBorder: true,
            onTap: _pickSipAmount,
          ),
          V3IncomeActionRow(
            rowKey: V3BringInSheet.dueOnKey,
            label: 'Due on',
            valueText: formatBringInDueOnValue(draft),
            showTopBorder: true,
            onTap: () => _pickDueOn(today),
          ),
          V3IncomeActionRow(
            rowKey: V3BringInSheet.paysFromKey,
            label: 'Pays from',
            valueText: account == null
                ? 'Add'
                : formatAccountDisplayLabel(
                    nickname: account.nickname,
                    last4: account.last4,
                  ),
            isPlaceholder: account == null,
            showTopBorder: true,
            onTap: _pickPaysFrom,
          ),
          V3IncomeActionRow(
            rowKey: V3BringInSheet.goalKey,
            label: 'Goal',
            valueText: goalName ?? 'No goal',
            showTopBorder: true,
            onTap: () => _pickGoal(goals),
          ),
        ],
        const SizedBox(height: V3Space.lg),
        V3Button.primary(
          key: V3BringInSheet.nextKey,
          label: formatBringInStepTwoNextLabel(nextName),
          expand: true,
          onPressed: complete ? _next : null,
        ),
        V3SavingQuietLink(
          linkKey: V3BringInSheet.oneByOneKey,
          label: 'Add funds one by one',
          alignment: Alignment.center,
          onTap: complete ? _addOneMore : null,
        ),
      ],
    );
  }

  Widget _buildStepThree(V3BringInSummary summary) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final resultColor = summary.isDown
        ? V3Colors.burnt
        : (summary.isUp ? V3Colors.goodTextOnBg : V3Colors.graphite);
    final put = paiseToSavingRupees(summary.putInPaise);
    final worth = paiseToSavingRupees(summary.worthPaise);
    final putText = '₹${formatCoveAmount(put)}';
    final worthText = '₹${formatCoveAmount(worth)}';

    final putBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _caps('YOU PUT IN'),
        const SizedBox(height: V3Space.xxs),
        CoveAmount(
          amount: put,
          style: V3Text.monoCard.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
    final nowBlock = Column(
      crossAxisAlignment:
          scale > 1.35 ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        _caps('NOW'),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment:
              scale > 1.35 ? Alignment.centerLeft : Alignment.centerRight,
          child: CoveAmount(
            amount: worth,
            style: V3Text.monoHero.copyWith(color: V3Colors.ink),
          ),
        ),
      ],
    );

    final double share;
    final Color filled;
    final Color rest;
    if (summary.isDown) {
      share = summary.putInPaise > 0 ? summary.worthPaise / summary.putInPaise : 0;
      filled = V3Colors.savingsRamp7;
      rest = V3Colors.burnt;
    } else {
      share = summary.worthPaise > 0 ? summary.putInPaise / summary.worthPaise : 1;
      filled = V3Colors.savingsRamp7;
      rest = V3Colors.good;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: V3Space.xs),
        _title('Here’s where you stand'),
        const SizedBox(height: V3Space.xs),
        _sub(summary.putAwayLine),
        const SizedBox(height: V3Space.lg),
        Semantics(
          key: V3BringInSheet.heroKey,
          container: true,
          label: 'You put in $putText. Now $worthText. ${summary.resultLine}.',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (scale > 1.35) ...[
                putBlock,
                const SizedBox(height: V3Space.sm),
                nowBlock,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    putBlock,
                    const SizedBox(width: V3Space.sm),
                    Expanded(child: nowBlock),
                  ],
                ),
              const SizedBox(height: V3Space.xs),
              V3TickBar(
                count: 60,
                filledShare: share,
                color: filled,
                unfilledColor: rest,
                height: V3Space.lg,
                expand: true,
              ),
              const SizedBox(height: V3Space.xs),
              Align(
                alignment: Alignment.centerRight,
                child: V3InlineMonoText(
                  key: V3BringInSheet.resultKey,
                  text: summary.resultLine,
                  proseStyle: V3Text.small.copyWith(color: resultColor),
                  monoStyle: V3Text.monoSmall.copyWith(
                    fontWeight: FontWeight.w400,
                    color: resultColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        V3InlineMonoText(
          key: V3BringInSheet.calmLineKey,
          text: summary.calmLine,
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
        const SizedBox(height: V3Space.md),
        const Divider(height: V3Size.hairline, thickness: V3Size.hairline, color: V3Colors.ink),
        for (var i = 0; i < summary.kinds.length; i++)
          _SummaryRow(
            kind: summary.kinds[i],
            showSeparator: i < summary.kinds.length - 1,
          ),
        const SizedBox(height: V3Space.lg),
        V3Button.primary(
          key: V3BringInSheet.doneKey,
          label: 'Done · go to Savings',
          expand: true,
          onPressed:
              (_busy || summary.kinds.isEmpty) ? null : () => _done(summary),
        ),
      ],
    );
  }
}

/// `"−₹16,000 · −13%"` chip plus `"Cove works this out"` (`486:25949`).
class _LiveChipRow extends StatelessWidget {
  final V3TypedWorthPreview preview;
  const _LiveChipRow({required this.preview});

  @override
  Widget build(BuildContext context) {
    final up = preview.grownPaise > 0;
    final down = preview.isNegative;
    final fg = down ? V3Colors.burnt : (up ? V3Colors.goodText : V3Colors.graphite);
    final bg = down ? V3Colors.burntTint : (up ? V3Colors.goodTint : V3Colors.mist);
    return Wrap(
      spacing: V3Space.sm,
      runSpacing: V3Space.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DecoratedBox(
          key: V3BringInSheet.liveChipKey,
          decoration: ShapeDecoration(
            color: bg,
            shape: const StadiumBorder(),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: V3Space.sm,
              vertical: V3Space.xs,
            ),
            child: Text(
              preview.chipLabel,
              style: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: fg,
              ),
            ),
          ),
        ),
        Text(
          'Cove works this out',
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
  }
}

/// Rate field for PPF, fixed deposit and custom rate kinds.
class _RateField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onChanged;

  const _RateField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final digit = V3Text.monoWidget.copyWith(color: V3Colors.ink);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: focusNode.requestFocus,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: V3Colors.ink, width: V3Size.hairline),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'RATE',
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            ),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    label: 'Rate a year, in percent',
                    child: TextField(
                      key: V3BringInSheet.rateKey,
                      controller: controller,
                      focusNode: focusNode,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      style: digit,
                      cursorColor: V3Colors.burnt,
                      decoration: InputDecoration(
                        isCollapsed: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: V3Space.sheetTopPadding,
                        ),
                        hintText: '7.1',
                        hintStyle: digit.copyWith(color: V3Colors.midText),
                      ),
                      onChanged: (_) => onChanged(),
                    ),
                  ),
                ),
                Text(
                  '% a year',
                  style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final V3BringInKindSummary kind;
  final bool showSeparator;
  const _SummaryRow({required this.kind, required this.showSeparator});

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final g = kind.grownPaise;
    final growthColor = g < 0
        ? V3Colors.burnt
        : (g > 0 ? V3Colors.goodTextOnBg : V3Colors.graphite);
    final worth = '₹${formatCoveAmount(paiseToSavingRupees(kind.worthPaise))}';
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(kind.pick.name, style: V3Text.rowTitle.copyWith(color: V3Colors.ink)),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: kind.subLine,
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );
    final right = Column(
      crossAxisAlignment:
          scale > 1.35 ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(worth, style: V3Text.monoAmount.copyWith(color: V3Colors.ink)),
        const SizedBox(height: V3Space.xxs),
        Text(
          kind.growthLine,
          style: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: growthColor,
          ),
        ),
      ],
    );
    return Semantics(
      key: V3BringInSheet.summaryRowKey(kind.pick.kindKey),
      container: true,
      label: '${kind.pick.name}. Worth $worth. ${kind.subLine}. ${kind.growthLine}.',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
        padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
        decoration: showSeparator
            ? const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
                ),
              )
            : null,
        child: scale > 1.35
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [left, const SizedBox(height: V3Space.xs), right],
              )
            : Row(
                children: [
                  Expanded(child: left),
                  const SizedBox(width: V3Space.sm),
                  right,
                ],
              ),
      ),
    );
  }
}

/// `"Add to what's there?"` (`V3.6g` item 4): a kind that already has money
/// gets another entry, never a replacement. Wording is new (flagged).
class V3BringInAddToWhatsThereSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_bring_in_add_to_whats_there');
  static const ValueKey<String> addKey =
      ValueKey<String>('v3_bring_in_add_to_it');
  static const ValueKey<String> notNowKey =
      ValueKey<String>('v3_bring_in_not_now');

  final V3BringInPick pick;
  final VoidCallback onAdd;
  final VoidCallback onCancel;

  const V3BringInAddToWhatsThereSheet({
    super.key,
    required this.pick,
    required this.onAdd,
    required this.onCancel,
  });

  static Future<bool> show(BuildContext context, V3BringInPick pick) async {
    final ok = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Not now',
      builder: (dialogContext) => V3BringInAddToWhatsThereSheet(
        pick: pick,
        onAdd: () => Navigator.of(dialogContext).pop(true),
        onCancel: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final worth =
        '₹${formatCoveAmount(paiseToSavingRupees(pick.existingWorthPaise))}';
    return V3Sheet(
      key: sheetKey,
      title: 'Add to what’s there?',
      onDismiss: onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3InlineMonoText(
            text: '${pick.name} is worth $worth now. '
                'What you bring in is added to it.',
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.lg),
          V3Button.primary(
            key: addKey,
            label: 'Add to it',
            expand: true,
            onPressed: onAdd,
          ),
          const SizedBox(height: V3Space.sm),
          V3Button.secondary(
            key: notNowKey,
            label: 'Not now',
            expand: true,
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}

/// "Pays from" for a brought-in SIP: how it goes in and the account (the
/// `V3.6c` chips; no frame, flagged).
class V3BringInPaysFromSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_bring_in_pays_from_sheet');
  static const ValueKey<String> autoKey = ValueKey<String>('v3_bring_in_auto');
  static const ValueKey<String> byYouKey = ValueKey<String>('v3_bring_in_by_you');
  static const ValueKey<String> doneKey =
      ValueKey<String>('v3_bring_in_pays_from_done');

  final SavingHowItGoesIn howItGoesIn;
  final String? accountRef;
  final ValueChanged<({SavingHowItGoesIn howItGoesIn, String? accountRef})>
      onDone;
  final VoidCallback onCancel;

  const V3BringInPaysFromSheet({
    super.key,
    required this.howItGoesIn,
    required this.accountRef,
    required this.onDone,
    required this.onCancel,
  });

  static Future<({SavingHowItGoesIn howItGoesIn, String? accountRef})?> show(
    BuildContext context, {
    required SavingHowItGoesIn howItGoesIn,
    required String? accountRef,
  }) {
    return V3Sheet.show<({SavingHowItGoesIn howItGoesIn, String? accountRef})>(
      context: context,
      barrierLabel: 'Close Pays from',
      builder: (dialogContext) => V3BringInPaysFromSheet(
        howItGoesIn: howItGoesIn,
        accountRef: accountRef,
        onDone: (v) => Navigator.of(dialogContext).pop(v),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  State<V3BringInPaysFromSheet> createState() => _V3BringInPaysFromSheetState();
}

class _V3BringInPaysFromSheetState extends State<V3BringInPaysFromSheet> {
  late SavingHowItGoesIn _how = widget.howItGoesIn;
  late String? _account = widget.accountRef;

  @override
  Widget build(BuildContext context) {
    return V3Sheet(
      key: V3BringInPaysFromSheet.sheetKey,
      title: 'Pays from',
      onDismiss: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'HOW IT GOES IN',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xs),
          Wrap(
            spacing: V3Space.sm,
            children: [
              V3Chip(
                key: V3BringInPaysFromSheet.autoKey,
                label: 'Auto-debit',
                selected: _how == SavingHowItGoesIn.auto,
                onSelected: (_) => setState(() => _how = SavingHowItGoesIn.auto),
              ),
              V3Chip(
                key: V3BringInPaysFromSheet.byYouKey,
                label: 'By you',
                selected: _how == SavingHowItGoesIn.byYou,
                onSelected: (_) =>
                    setState(() => _how = SavingHowItGoesIn.byYou),
              ),
            ],
          ),
          const SizedBox(height: V3Space.gridGap),
          V3AccountChips(
            place: AccountChipPlace.saving,
            selectedAccountId: _account,
            onSelected: (id) => setState(() => _account = id),
          ),
          const SizedBox(height: V3Space.sm),
          Text(
            formatSavingHowItGoesInLine(_how),
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.lg),
          V3Button.primary(
            key: V3BringInPaysFromSheet.doneKey,
            label: 'Done',
            expand: true,
            onPressed: () =>
                widget.onDone((howItGoesIn: _how, accountRef: _account)),
          ),
        ],
      ),
    );
  }
}

/// "Goal" for a brought-in SIP: No goal or one of the open goals. Resolves
/// to `''` for No goal.
class V3BringInGoalSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_bring_in_goal_sheet');
  static const ValueKey<String> noGoalKey =
      ValueKey<String>('v3_bring_in_no_goal');
  static ValueKey<String> goalChipKey(String id) =>
      ValueKey<String>('v3_bring_in_goal_$id');

  final List<LocalSavingGoal> goals;
  final String? selectedGoalId;
  final ValueChanged<String> onPicked;
  final VoidCallback onCancel;

  const V3BringInGoalSheet({
    super.key,
    required this.goals,
    required this.selectedGoalId,
    required this.onPicked,
    required this.onCancel,
  });

  static Future<String?> show(
    BuildContext context, {
    required List<LocalSavingGoal> goals,
    required String? selectedGoalId,
  }) {
    return V3Sheet.show<String>(
      context: context,
      barrierLabel: 'Close Goal',
      builder: (dialogContext) => V3BringInGoalSheet(
        goals: goals,
        selectedGoalId: selectedGoalId,
        onPicked: (id) => Navigator.of(dialogContext).pop(id),
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return V3Sheet(
      key: sheetKey,
      title: 'Goal',
      onDismiss: onCancel,
      child: Wrap(
        spacing: V3Space.sm,
        children: [
          V3Chip(
            key: noGoalKey,
            label: 'No goal',
            selected: selectedGoalId == null,
            onSelected: (_) => onPicked(''),
          ),
          for (final g in goals)
            V3Chip(
              key: goalChipKey(g.id),
              label: g.name,
              selected: selectedGoalId == g.id,
              onSelected: (_) => onPicked(g.id),
            ),
        ],
      ),
    );
  }
}
