import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../sync/db/app_database.dart';
import '../accounts/account_label_format.dart';
import '../accounts/account_providers.dart';
import '../commitments/commitment_backfill.dart' show kCommitmentLastDayOfMonth;
import '../income/v3_income_pickers.dart' show V3IncomeDangerTextButton;
import '../home/home_headline.dart' show homeClockNowProvider;
import '../theme/v3_tokens.dart';
import '../widgets/v3_widgets.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_providers.dart';
import 'saving_sheet_helpers.dart';
import 'v3_saving_detail_widgets.dart';
import 'v3_saving_sheets.dart';

enum _DetailAction { edit }

/// Opens the detail of the SIP or saving behind [id] (`V3.10e`): every row
/// that lists a SIP, a one-time saving or a brought-in investment calls this.
/// A SIP's own put-in opens its SIP while the SIP still exists.
Future<void> openSavingDetail(
  BuildContext context,
  String id, {
  V3ToastHostState? toastHost,
}) async {
  final host = toastHost ?? V3ToastHost.maybeOf(context);
  var target = await resolveSavingTarget(context, id);
  final entry = target.entry;
  if (entry != null &&
      entry.source == SavingEntrySource.sip.wireValue &&
      entry.subscriptionRef != null) {
    if (!context.mounted) return;
    final viaSip = await resolveSavingTarget(context, entry.subscriptionRef!);
    if (viaSip.sip != null) target = viaSip;
  }
  if ((target.sip == null && target.entry == null) || !context.mounted) return;

  final targetId = target.sip?.subscriptionId ?? target.entry!.id;
  final action = await V3Sheet.show<_DetailAction>(
    context: context,
    barrierLabel: 'Close',
    builder: (sheetContext) => V3SavingDetailSheet(
      id: targetId,
      fallbackSip: target.sip,
      fallbackEntry: target.entry,
      toastHost: host,
      onEdit: () => Navigator.of(sheetContext).pop(_DetailAction.edit),
      onClose: () => Navigator.of(sheetContext).pop(),
    ),
  );
  if (action == _DetailAction.edit && context.mounted) {
    await openEditSaving(context, targetId, toastHost: host);
  }
}

// NO-FRAME: SIP / saving detail sheet (V3.10e). Built from the goal page's
// Details rows (`V3SavingDetailRow`) and the Edit sheet's Delete button.
/// The detail of one SIP or saving: its fields, Edit and Delete (`V3.10e`).
class V3SavingDetailSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_saving_detail_sheet');
  static const ValueKey<String> editButtonKey =
      ValueKey<String>('v3_saving_detail_edit');
  static const ValueKey<String> deleteButtonKey =
      ValueKey<String>('v3_saving_detail_delete');
  static ValueKey<String> rowKey(String label) =>
      ValueKey<String>('v3_saving_detail_row_$label');

  final String id;
  final ResolvedSavingSip? fallbackSip;
  final LocalSavingEntry? fallbackEntry;
  final V3ToastHostState? toastHost;
  final VoidCallback onEdit;
  final VoidCallback onClose;

  const V3SavingDetailSheet({
    super.key,
    required this.id,
    this.fallbackSip,
    this.fallbackEntry,
    this.toastHost,
    required this.onEdit,
    required this.onClose,
  });

  @override
  ConsumerState<V3SavingDetailSheet> createState() =>
      _V3SavingDetailSheetState();
}

class _V3SavingDetailSheetState extends ConsumerState<V3SavingDetailSheet> {
  bool _busy = false;

  Future<void> _delete(ResolvedSavingSip? sip, LocalSavingEntry? entry) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await confirmAndDeleteSaving(
        context,
        sip: sip,
        entry: entry,
        now: ref.read(homeClockNowProvider),
        toastHost: widget.toastHost,
        onDeleted: () {
          if (mounted) widget.onClose();
        },
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _goalName(String? goalRef) {
    if (goalRef == null) return '';
    for (final g in ref.watch(v3FilteredSavingGoalRowsProvider)) {
      if (g.id == goalRef) return g.name.trim();
    }
    return '';
  }

  String? _accountLabel(String? accountRef) {
    if (accountRef == null) return null;
    final account = ref.watch(v3RawAccountByIdProvider(accountRef));
    if (account == null) return null;
    return formatAccountDisplayLabel(
      nickname: account.nickname,
      last4: account.last4,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sip =
        ref.watch(v3SavingSipByIdProvider(widget.id)) ?? widget.fallbackSip;
    LocalSavingEntry? entry = widget.fallbackEntry;
    if (sip == null) {
      for (final e in ref.watch(v3SavingEntriesProvider)) {
        if (e.id == widget.id) entry = e;
      }
    }
    final household = resolveSavingHouseholdContext(ref);
    final rows = <({String label, String value})>[];
    void row(String label, String value) {
      if (value.trim().isEmpty) return;
      rows.add((label: label, value: value));
    }

    String caps;
    String title;
    bool canDelete;
    if (sip != null) {
      caps = sip.isStopped ? 'SIP · STOPPED' : 'SIP';
      title = sip.name;
      row('Every month', formatSavingFullAmount(sip.amount));
      row(
        'Due on',
        formatSavingDueOnEveryMonthValue(
          sip.dueDay,
          lastDay: sip.dueDay == kCommitmentLastDayOfMonth,
        ),
      );
      row('Category', sip.kindDisplayLabel);
      row('Held with', sip.heldWith);
      row('How it goes in', sip.isAutoDebit ? 'Auto-debit' : 'By you');
      row('Paid from', _accountLabel(sip.accountRef) ?? '');
      row(
        'Who puts in',
        formatSavingWhoPutsInValue(
          whoPutsIn: sip.whoPutsIn,
          partnerName: household.partnerName,
          amount: sip.amount,
          hasPartner: household.hasPartner,
          currencySymbol: household.currencySymbol,
        ),
      );
      row('Starts', formatSavingMaturesOnValue(sip.startsOn));
      row('Remind me', formatSavingRemindMeLabel(sip.subscription.remindDaysBefore));
      row('Goal', _goalName(sip.goalRef));
      if (sip.fundName.trim() != title.trim()) row('Fund name', sip.fundName);
      final folio = sip.folio ?? '';
      if (folio.isNotEmpty) row('Folio number', '··$folio');
      canDelete = true;
    } else if (entry != null) {
      final kind = ref.watch(v3SavingKindByKeyProvider(entry.kindKey));
      final goalName = _goalName(entry.goalRef);
      final note = entry.note?.trim() ?? '';
      caps = entry.source == SavingEntrySource.oneTime.wireValue
          ? 'ONE-TIME'
          : formatSavingEntrySourceLabel(entry.source).toUpperCase();
      title = goalName.isNotEmpty
          ? goalName
          : (note.isNotEmpty ? note : kind.name);
      row('Amount', formatSavingFullAmount(entry.amount.abs()));
      row('On', formatSavingDayMonthFullYear(entry.onDate));
      row('Category', kind.name);
      row('Held with', entry.heldWith);
      row('Paid from', _accountLabel(entry.accountRef) ?? '');
      row(
        'Who puts in',
        formatSavingWhoPutsInValue(
          whoPutsIn: SavingPutInBy.fromWire(entry.putInBy),
          partnerName: household.partnerName,
          amount: entry.amount,
          hasPartner: household.hasPartner,
          currencySymbol: household.currencySymbol,
        ),
      );
      row('Goal', goalName);
      if (entry.maturesOn != null) {
        row('Matures on', formatSavingMaturesOnValue(entry.maturesOn));
      }
      row('Note', note);
      final liveSip = entry.subscriptionRef == null
          ? null
          : ref.watch(v3SavingSipByIdProvider(entry.subscriptionRef!));
      canDelete = canDeleteSavingEntry(
            entry,
            ref.watch(v3FilteredSavingGoalRowsProvider),
          ) ||
          // A put-in whose SIP was deleted stands on its own (V3.10e).
          (entry.source == SavingEntrySource.sip.wireValue && liveSip == null);
    } else {
      // Deleted on the other phone while open.
      return V3Sheet(
        key: V3SavingDetailSheet.sheetKey,
        onDismiss: widget.onClose,
        child: const SizedBox.shrink(),
      );
    }

    return V3Sheet(
      key: V3SavingDetailSheet.sheetKey,
      capsLabel: caps,
      title: title,
      onDismiss: widget.onClose,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++)
            V3SavingDetailRow(
              key: V3SavingDetailSheet.rowKey(rows[i].label),
              label: rows[i].label,
              value: rows[i].value,
              showSeparator: i < rows.length - 1,
            ),
          const SizedBox(height: V3Space.lg),
          DecoratedBox(
            decoration: CoveShape.decoration(
              V3Radius.button,
              color: V3Colors.paper,
              smoothing: V3Radius.smoothing,
            ),
            child: V3Button.secondary(
              key: V3SavingDetailSheet.editButtonKey,
              label: 'Edit',
              outlined: true,
              expand: true,
              onPressed: _busy ? null : widget.onEdit,
            ),
          ),
          if (canDelete) ...[
            const SizedBox(height: V3Space.sm),
            V3IncomeDangerTextButton(
              buttonKey: V3SavingDetailSheet.deleteButtonKey,
              label: 'Delete',
              onPressed: _busy ? null : () => unawaited(_delete(sip, entry)),
            ),
          ],
        ],
      ),
    );
  }
}
