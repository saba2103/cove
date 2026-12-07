import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart';
import '../income/income_sheet_helpers.dart' show V3IndianAmountInputFormatter;
import '../income/v3_income_pickers.dart' show V3IncomeActionRow;
import '../loans/v3_loan_pickers.dart' show V3LoanDueOnPickerSheet;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'saving_data.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_providers.dart';
import 'saving_put_in.dart';
import 'saving_reminder_sync.dart';
import 'saving_reminders.dart';
import 'saving_sheet_helpers.dart' show formatSavingDueOnEveryMonthValue;
import 'v3_saving_pickers.dart' show showV3SavingToast;

/// Opens "What’s it worth today?" (`V3.6f` item 3; Figma `486:25491`), from
/// the Savings page's "Values from 1 Oct", the kind page's "Update" and the
/// monthly reminder.
Future<bool> openUpdateValuesSheet(
  BuildContext context, {
  V3ToastHostState? toastHost,
}) async {
  final host = toastHost ?? V3ToastHost.maybeOf(context);
  final saved = await V3Sheet.show<bool>(
    context: context,
    barrierLabel: 'Close Update values',
    builder: (dialogContext) => V3UpdateValuesSheet(
      toastHost: host,
      onCompleted: (v) => Navigator.of(dialogContext).pop(v),
    ),
  );
  return saved ?? false;
}

/// The Update values sheet (`486:25491`): one row per kind that has money and
/// is not rate-based. Saves one value snapshot per typed row; blank rows are
/// left alone.
class V3UpdateValuesSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_update_values_sheet');
  static const ValueKey<String> rateLineKey =
      ValueKey<String>('v3_update_values_rate_line');
  static const ValueKey<String> remindRowKey =
      ValueKey<String>('v3_update_values_remind_me');
  static const ValueKey<String> saveKey =
      ValueKey<String>('v3_update_values_save');

  static ValueKey<String> rowKey(String kindKey) =>
      ValueKey<String>('v3_update_values_row_$kindKey');
  static ValueKey<String> fieldKey(String kindKey) =>
      ValueKey<String>('v3_update_values_field_$kindKey');
  static ValueKey<String> growthKey(String kindKey) =>
      ValueKey<String>('v3_update_values_growth_$kindKey');

  final V3ToastHostState? toastHost;
  final ValueChanged<bool>? onCompleted;

  /// Prefilled typed values by kind key (dev gallery and goldens).
  final Map<String, String> initialTyped;

  const V3UpdateValuesSheet({
    super.key,
    this.toastHost,
    this.onCompleted,
    this.initialTyped = const <String, String>{},
  });

  @override
  ConsumerState<V3UpdateValuesSheet> createState() =>
      _V3UpdateValuesSheetState();
}

class _V3UpdateValuesSheetState extends ConsumerState<V3UpdateValuesSheet> {
  final Map<String, TextEditingController> _controllers =
      <String, TextEditingController>{};
  final Map<String, FocusNode> _focus = <String, FocusNode>{};
  bool _busy = false;
  final GlobalKey<V3DiscardGuardState> _guard =
      GlobalKey<V3DiscardGuardState>();

  TextEditingController _controllerFor(String key) => _controllers.putIfAbsent(
        key,
        () => TextEditingController(text: widget.initialTyped[key] ?? ''),
      );

  FocusNode _focusFor(String key) =>
      _focus.putIfAbsent(key, () => FocusNode()..addListener(_refresh));

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  int? _typedPaise(String key) {
    final raw = _controllers[key]?.text.replaceAll(RegExp(r'[^0-9.]'), '');
    if (raw == null || raw.isEmpty) return null;
    final v = double.tryParse(raw);
    if (v == null || !v.isFinite || v <= 0) return null;
    return savingAmountInPaise(v);
  }

  bool get _hasTyped => _controllers.keys.any((k) => _typedPaise(k) != null);

  void _finish(bool saved) {
    if (widget.onCompleted != null) {
      widget.onCompleted!(saved);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(saved);
    }
  }

  Future<void> _requestDismiss() async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final guard = _guard.currentState;
    if (guard != null && !await guard.confirmLeave()) return;
    if (!mounted) return;
    _finish(false);
  }

  Future<void> _pickRemindDay() async {
    final prefs = ref.read(savingReminderPreferencesProvider);
    final picked = await V3LoanDueOnPickerSheet.show(
      context: context,
      initialDay: prefs.valuesDay.clamp(1, 31),
      initialLastDay: prefs.valuesDay >= 31,
      today: ref.homeNow(),
    );
    if (picked == null || !mounted) return;
    await ref
        .read(savingReminderPreferencesProvider.notifier)
        .setValuesDay(picked.lastDay ? 31 : picked.dueDay);
    if (mounted) await syncActiveHomeSavingReminders(ref);
  }

  Future<void> _save(List<V3UpdateValuesRow> rows, String? previousAsOn) async {
    if (_busy) return;
    final typed = <TypedKindValueInput>[];
    var delta = 0;
    for (final r in rows) {
      final p = _typedPaise(r.kindKey);
      if (p == null) continue;
      typed.add(
        TypedKindValueInput(kindKey: r.kindKey, worth: paiseToSavingRupees(p)),
      );
      delta += p - r.worthNowPaise;
    }
    if (typed.isEmpty) return;
    setState(() => _busy = true);
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final now = ref.homeNow();
      final result = await ref.read(savingsRepositoryProvider).recordTypedValues(
            asOn: formatSavingDateKey(DateTime(now.year, now.month, now.day)),
            items: typed,
            nowOverride: now,
          );
      if (!mounted) return;
      showV3SavingToast(
        context: context,
        toastHost: widget.toastHost,
        message: formatUpdateValuesToastMessage(
          deltaPaise: delta,
          previousAsOnDateKey: previousAsOn,
        ),
        onUndo: () => unawaited(result.undo()),
      );
      _finish(true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final portfolio = ref.watch(v3PortfolioSummaryProvider);
    final prefs = ref.watch(savingReminderPreferencesProvider);
    final computed = computeUpdateValuesRows(portfolio);
    final rows = computed.rows;

    final sheet = V3Sheet(
      key: V3UpdateValuesSheet.sheetKey,
      onDismiss: _requestDismiss,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'What’s it worth today?',
              style: V3Text.sheetTitle
                  .copyWith(color: V3Colors.ink)
                  .resolveBold(context),
            ),
          ),
          Text(
            'Type what your apps show. Skip any you don’t know.',
            style: V3Text.secondary
                .copyWith(color: V3Colors.graphite)
                .resolveBold(context),
          ),
          const SizedBox(height: V3Space.md),
          for (var i = 0; i < rows.length; i++)
            _ValueRow(
              key: V3UpdateValuesSheet.rowKey(rows[i].kindKey),
              row: rows[i],
              controller: _controllerFor(rows[i].kindKey),
              focusNode: _focusFor(rows[i].kindKey),
              typedPaise: _typedPaise(rows[i].kindKey),
              showTopBorder: i > 0,
              onChanged: _refresh,
            ),
          if (computed.hasRateKinds) ...[
            const SizedBox(height: V3Space.sheetTopPadding),
            Text(
              'PPF and the fixed deposit grow on their own. '
              'Cove works them out from the rate.',
              key: V3UpdateValuesSheet.rateLineKey,
              style: V3Text.small
                  .copyWith(color: V3Colors.graphite)
                  .resolveBold(context),
            ),
          ],
          const SizedBox(height: V3Space.xs),
          V3IncomeActionRow(
            rowKey: V3UpdateValuesSheet.remindRowKey,
            label: 'Remind me',
            valueText: formatSavingDueOnEveryMonthValue(
              prefs.valuesDay.clamp(1, 31),
              lastDay: prefs.valuesDay >= 31,
            ),
            showTopBorder: true,
            onTap: _pickRemindDay,
          ),
          const SizedBox(height: V3Space.cardPadding),
          V3Button.primary(
            key: V3UpdateValuesSheet.saveKey,
            label: 'Save values',
            expand: true,
            onPressed: (!_busy && _hasTyped)
                ? () => _save(rows, portfolio.latestTypedDateKey)
                : null,
          ),
        ],
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestDismiss();
      },
      child: V3DiscardGuard(
        key: _guard,
        isChanged: () => _hasTyped,
        interceptBack: false,
        child: sheet,
      ),
    );
  }
}

class _ValueRow extends StatelessWidget {
  static const double _fieldWidth = 120.0;

  final V3UpdateValuesRow row;
  final TextEditingController controller;
  final FocusNode focusNode;
  final int? typedPaise;
  final bool showTopBorder;
  final VoidCallback onChanged;

  const _ValueRow({
    super.key,
    required this.row,
    required this.controller,
    required this.focusNode,
    required this.typedPaise,
    required this.showTopBorder,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final typed = typedPaise != null;
    final active = typed || focusNode.hasFocus;
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final preview = typed
        ? computeTypedValuePreview(
            putInPaise: row.putInPaise,
            typedWorthPaise: typedPaise!,
          )
        : null;
    final growthColor = preview == null
        ? V3Colors.goodTextOnBg
        : (preview.isNegative ? V3Colors.burnt : V3Colors.goodTextOnBg);
    final subtitle = row.subtitle(typed: typed);
    final figureHeight = (TextPainter(
      text: TextSpan(
        text: '0',
        style: V3Text.monoAmount.resolveBold(context),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout())
        .height;
    final fieldPad = math.max(
      0.0,
      (V3Size.minTapTarget - figureHeight - V3Space.navPadding) / 2,
    );

    // Name and subtitle are one node, read before the field (V3.6j).
    final left = MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            row.name,
            style: V3Text.rowTitle.copyWith(color: V3Colors.ink).resolveBold(context),
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: V3Space.xxs),
            V3InlineMonoText(
              text: subtitle,
              proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ],
        ],
      ),
    );

    final field = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: focusNode.requestFocus,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: active ? V3Colors.ink : V3Colors.line,
                    width: active ? V3Size.iconStroke : V3Size.hairline,
                  ),
                ),
              ),
              child: SizedBox(
                // Grows with the text so the typed figure is never cut (V3.6j).
                width: scale > 1.35 ? null : _fieldWidth * scale,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Semantics(
                        label: 'What ${row.name} is worth today, in rupees',
                        // The field itself is the tap target, so it holds the
                        // 48 dp minimum (V3.6j a11y).
                        child: TextField(
                          key: V3UpdateValuesSheet.fieldKey(row.kindKey),
                          controller: controller,
                          focusNode: focusNode,
                          textAlign: TextAlign.right,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textInputAction: TextInputAction.next,
                          inputFormatters: const <TextInputFormatter>[
                            V3IndianAmountInputFormatter(),
                          ],
                          onChanged: (_) => onChanged(),
                          style: V3Text.monoAmount
                              .copyWith(color: V3Colors.ink)
                              .resolveBold(context),
                          cursorColor: V3Colors.burnt,
                          decoration: InputDecoration(
                            isDense: true,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            // Even padding above and below makes the field
                            // itself the 48 dp target without moving the
                            // figure (V3.6j a11y).
                            contentPadding: EdgeInsets.only(
                              top: fieldPad,
                              bottom: V3Space.navPadding + fieldPad,
                            ),
                            // The hint carries its own ₹, so the prefix only
                            // shows once something is typed.
                            prefixText: controller.text.isEmpty ? null : '₹',
                            prefixStyle: V3Text.monoAmount
                                .copyWith(color: V3Colors.ink)
                                .resolveBold(context),
                            hintText: '₹${formatCoveAmount(row.worthNow)}',
                            hintStyle: V3Text.monoAmount
                                .copyWith(color: V3Colors.midText)
                                .resolveBold(context),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: V3Space.sm),
                    Padding(
                      padding: const EdgeInsets.only(bottom: V3Space.navPadding),
                      child: V3Icons.of(
                        V3IconKey.edit,
                        size: V3Size.chevron,
                        color: active ? V3Colors.ink : V3Colors.midMark,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (preview != null) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3UpdateValuesSheet.growthKey(row.kindKey),
            text: preview.chipLabel,
            proseStyle: V3Text.small.copyWith(color: growthColor),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: growthColor,
            ),
          ),
        ],
      ],
    );

    final stack = scale > 1.35 || MediaQuery.sizeOf(context).width < 340.0;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: showTopBorder
            ? const Border(
                top: BorderSide(color: V3Colors.line, width: V3Size.hairline),
              )
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: V3Space.sheetTopPadding),
        child: stack
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  left,
                  const SizedBox(height: V3Space.sm),
                  Align(alignment: Alignment.centerRight, child: field),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: left),
                  const SizedBox(width: V3Space.gridGap),
                  field,
                ],
              ),
      ),
    );
  }
}
