import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../accounts/account_label_format.dart';
import '../accounts/account_providers.dart';
import '../commitments/commitment_backfill.dart' show kCommitmentLastDayOfMonth;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'saving_maths.dart';
import '../commitments/commitment_providers.dart'
    show v3ViewerCommitmentRoleProvider;
import 'saving_models.dart';
import 'saving_providers.dart';
import 'saving_sheet_helpers.dart';
import 'v3_saving_detail_widgets.dart' show formatSavingFullAmount;
import 'v3_saving_sheets.dart';

/// Opens the SIP or saving behind [id] as its item sheet (`V3.10e`, V3.14e):
/// every row that lists a SIP, a one-time saving or a brought-in investment
/// calls this. A SIP's own put-in opens its SIP while the SIP still exists.
/// Inside a goal or a holding it swaps in place with ‹ back (change 44).
///
/// [toastHost] is not needed any more (the sheet takes the page's own) and is
/// kept so older callers compile.
Future<void> openSavingDetail(
  BuildContext context,
  String id, {
  V3ToastHostState? toastHost,
}) async {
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
  await V3ItemSheet.open(
    context,
    V3SavingItem.page(sip: target.sip, entry: target.entry),
  );
}

/// A SIP or a one-time saving as a short item sheet (V3.14e; Figma
/// `692:32904` Edit SIP, `692:32984` Edit one-time saving). The pencil opens
/// the form it was added with, filled in, with Delete at its end.
abstract final class V3SavingItem {
  static String _name(ResolvedSavingSip? sip, LocalSavingEntry? entry) {
    final n = sip?.name.trim() ??
        ((entry?.note?.trim().isNotEmpty ?? false)
            ? entry!.note!.trim()
            : 'Saving');
    return n.isEmpty ? 'Saving' : n;
  }

  static V3ItemPage page({ResolvedSavingSip? sip, LocalSavingEntry? entry}) {
    assert(sip != null || entry != null);
    return pageById(
      sip?.subscriptionId ?? entry!.id,
      sip: sip,
      entry: entry,
      name: _name(sip, entry),
    );
  }

  /// The SIP or saving behind [id]; [sip] / [entry] show it until the lists
  /// load (and choose the bar's title).
  static V3ItemPage pageById(
    String id, {
    ResolvedSavingSip? sip,
    LocalSavingEntry? entry,
    String name = 'Saving',
  }) {
    final isOneTime = entry?.source == SavingEntrySource.oneTime.wireValue;
    // A goal's "used" row is not edited on its own (V3.6h).
    final canEdit = entry?.source != SavingEntrySource.used.wireValue;
    return V3ItemPage(
      id: 'saving:$id',
      name: name,
      editTitle: entry == null
          ? 'Edit SIP'
          : (isOneTime ? 'Edit one-time saving' : 'Edit saving'),
      editKey: V3SavingDetailSheet.editButtonKey,
      view: (_) => V3SavingDetailSheet(
        id: id,
        fallbackSip: sip,
        fallbackEntry: entry,
      ),
      edit: !canEdit
          ? null
          : (_, form) => _V3SavingEditForm(
                id: id,
                fallbackSip: sip,
                fallbackEntry: entry,
                form: form,
              ),
    );
  }
}

ResolvedSavingSip? _watchSip(WidgetRef ref, String id, ResolvedSavingSip? f) =>
    ref.watch(v3SavingSipByIdProvider(id)) ?? f;

LocalSavingEntry? _watchEntry(WidgetRef ref, String id, LocalSavingEntry? f) {
  for (final e in ref.watch(v3SavingEntriesProvider)) {
    if (e.id == id) return e;
  }
  return f;
}

/// Edit SIP or Edit one-time saving inside the item sheet.
class _V3SavingEditForm extends ConsumerWidget {
  final String id;
  final ResolvedSavingSip? fallbackSip;
  final LocalSavingEntry? fallbackEntry;
  final V3ItemForm form;

  const _V3SavingEditForm({
    required this.id,
    required this.fallbackSip,
    required this.fallbackEntry,
    required this.form,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sip = _watchSip(ref, id, fallbackSip);
    final entry = sip == null ? _watchEntry(ref, id, fallbackEntry) : null;
    if (sip == null && entry == null) return const SizedBox.shrink();
    return V3SavingSheet(
      initialTab: sip != null ? V3SavingTab.sip : V3SavingTab.oneTime,
      existingSip: sip,
      existingEntry: entry,
      toastHost: form.pageToastHost,
      form: form,
    );
  }
}

/// The read-only view of one SIP or saving (`V3.10e`, change 27): caps, the
/// name, then its fields; no Edit button and no Delete (they are in the
/// pencil's form, change 34).
class V3SavingDetailSheet extends ConsumerWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_saving_detail_sheet');

  /// The pencil (was the Edit button).
  static const ValueKey<String> editButtonKey =
      ValueKey<String>('v3_saving_detail_edit');
  static ValueKey<String> rowKey(String label) =>
      ValueKey<String>('v3_saving_detail_row_$label');

  final String id;
  final ResolvedSavingSip? fallbackSip;
  final LocalSavingEntry? fallbackEntry;

  const V3SavingDetailSheet({
    super.key,
    required this.id,
    this.fallbackSip,
    this.fallbackEntry,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String goalName(String? goalRef) {
      if (goalRef == null) return '';
      for (final g in ref.watch(v3FilteredSavingGoalRowsProvider)) {
        if (g.id == goalRef) return g.name.trim();
      }
      return '';
    }

    String accountLabel(String? accountRef) {
      if (accountRef == null) return '';
      final account = ref.watch(v3RawAccountByIdProvider(accountRef));
      if (account == null) return '';
      return formatAccountDisplayLabel(
        nickname: account.nickname,
        last4: account.last4,
      );
    }

    final sip = _watchSip(ref, id, fallbackSip);
    final entry = sip == null ? _watchEntry(ref, id, fallbackEntry) : null;
    final household = resolveSavingHouseholdContext(ref);
    final viewerRole = ref.watch(v3ViewerCommitmentRoleProvider);
    final rows = <({String label, String value})>[];
    void row(String label, String value) =>
        rows.add((label: label, value: value));

    String caps;
    String title;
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
      row('Paid from', accountLabel(sip.accountRef));
      row(
        'Who puts in',
        formatSavingWhoPutsInValue(
          whoPutsIn: savingPutInByForViewerRole(sip.whoPutsIn, viewerRole),
          partnerName: household.partnerName,
          amount: sip.amount,
          hasPartner: household.hasPartner,
          currencySymbol: household.currencySymbol,
        ),
      );
      row('Starts', formatSavingMaturesOnValue(sip.startsOn));
      row(
        'Remind me',
        formatSavingRemindMeLabel(sip.subscription.remindDaysBefore),
      );
      row('Goal', goalName(sip.goalRef));
      if (sip.fundName.trim() != title.trim()) row('Fund name', sip.fundName);
      final folio = sip.folio ?? '';
      if (folio.isNotEmpty) row('Folio number', '··$folio');
    } else if (entry != null) {
      final kind = ref.watch(v3SavingKindByKeyProvider(entry.kindKey));
      final goal = goalName(entry.goalRef);
      final note = entry.note?.trim() ?? '';
      caps = entry.source == SavingEntrySource.oneTime.wireValue
          ? 'ONE-TIME'
          : formatSavingEntrySourceLabel(entry.source).toUpperCase();
      title = goal.isNotEmpty ? goal : (note.isNotEmpty ? note : kind.name);
      row('Amount', formatSavingFullAmount(entry.amount.abs()));
      row('On', formatSavingDayMonthFullYear(entry.onDate));
      row('Category', kind.name);
      row('Held with', entry.heldWith);
      row('Paid from', accountLabel(entry.accountRef));
      row(
        'Who puts in',
        formatSavingWhoPutsInValue(
          whoPutsIn: savingPutInByForViewerRole(
            SavingPutInBy.fromWire(entry.putInBy),
            viewerRole,
          ),
          partnerName: household.partnerName,
          amount: entry.amount,
          hasPartner: household.hasPartner,
          currencySymbol: household.currencySymbol,
        ),
      );
      row('Goal', goal);
      if (entry.maturesOn != null) {
        row('Matures on', formatSavingMaturesOnValue(entry.maturesOn));
      }
      row('Note', note);
    } else {
      // NO-FRAME: deleted on the other phone while open.
      return Text(
        'This saving is gone.',
        key: sheetKey,
        style: V3Text.secondary.copyWith(color: V3Colors.graphite),
      );
    }

    return Column(
      key: sheetKey,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(caps, style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite)),
        const SizedBox(height: V3Space.xs),
        Semantics(
          header: true,
          child: Text(
            title,
            style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
          ),
        ),
        const SizedBox(height: V3Space.md),
        for (var i = 0; i < rows.length; i++)
          V3ViewRow(
            key: rowKey(rows[i].label),
            label: rows[i].label,
            value: rows[i].value,
            mono: true,
            last: i == rows.length - 1,
          ),
        const SizedBox(height: V3Space.pageMargin),
      ],
    );
  }
}

