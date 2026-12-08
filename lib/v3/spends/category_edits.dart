import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/expenses/expense_controller.dart';
import '../../features/expenses/monthly_budget_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../commitments/commitment_backfill.dart'
    show
        CommitmentKind,
        kCanonicalBillCategories,
        kCanonicalSubscriptionCategories;
import '../commitments/commitment_data.dart';
import '../home/home_headline.dart';
import '../shell/v3_shell_flag.dart';
import 'budget_months.dart';
import 'category_settings.dart';
import 'spend_maths.dart';

// `V3.10g`, PROPOSED (findings 12 and 14): remove and rename a category.
//
// Every record stores its category as text (spends `local_expenses.category`
// with an optional ` • note`, bills `local_subscriptions.category`, budgets
// the keys of `local_budget_months.category_json`). Those records already
// sync through `expense_updated`, `subscription_updated` and
// `budget_month_updated`, which a v21 phone reads, so a remove, a move or a
// rename rewrites each record through its own event: no new event type, no
// migration. The list of categories (custom, colour, hidden, order) stays on
// this phone, as in `V3.9g`.

/// Key for the clash check: case and spaces ignored ("Pet  food" = "petfood").
String v3CategoryNameKey(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'\s+'), '');

/// A name tidied for storing: trimmed, inner spaces collapsed.
String cleanV3CategoryName(String name) =>
    name.trim().replaceAll(RegExp(r'\s+'), ' ');

enum V3CategoryNameProblem { empty, taken }

/// Why [name] can't be used, or `null` when it can. [renaming] is the
/// category being renamed (its own name, in any case, is not a clash).
/// [existing] is every category shown; one of the eight deleted on this
/// phone (`V3.14g`) is free to use again.
V3CategoryNameProblem? checkV3CategoryName(
  String name, {
  required Iterable<String> existing,
  String? renaming,
}) {
  final clean = cleanV3CategoryName(name);
  if (clean.isEmpty) return V3CategoryNameProblem.empty;
  final key = v3CategoryNameKey(clean);
  final self = renaming == null ? null : v3CategoryNameKey(renaming);
  for (final l in existing) {
    final k = v3CategoryNameKey(l);
    if (k == key && k != self) return V3CategoryNameProblem.taken;
  }
  return null;
}

/// How many records use a category.
@immutable
class V3CategoryUsage {
  final int spends;
  final int bills;
  final int budgetMonths;

  const V3CategoryUsage({
    this.spends = 0,
    this.bills = 0,
    this.budgetMonths = 0,
  });

  /// Spends or bills: these need somewhere to go before a remove.
  bool get hasRecords => spends > 0 || bills > 0;
}

/// Puts everything back as it was before one remove or rename.
class V3CategoryUndo {
  final Future<void> Function() _undo;
  V3CategoryUndo(this._undo);
  Future<void> undo() => _undo();
}

final v3CategoryEditorProvider = Provider<V3CategoryEditor>(
  V3CategoryEditor.new,
);

class V3CategoryEditor {
  final Ref ref;
  V3CategoryEditor(this.ref);

  AppDatabase get _db => ref.read(appDatabaseProvider);
  String get _homeId {
    final id = ref.read(activeHomeIdProvider);
    if (id == null || id.isEmpty) throw StateError('No active home selected.');
    return id;
  }

  static bool _spendMatches(String? raw, String key) =>
      v3CategoryKey(raw) == key;

  static bool _billMatches(LocalSubscription s, String label) {
    final cat = s.category;
    if (cat == null || cat.trim().isEmpty) return false;
    if (resolveEffectiveCommitmentKind(s) == CommitmentKind.loan) return false;
    return cleanV3CategoryName(cat).toLowerCase() ==
        cleanV3CategoryName(label).toLowerCase();
  }

  /// The bill and subscription chips are their own list: a spend category
  /// that shares a name with one (Shopping) never moves a bill.
  static bool _billsFollow(String label) {
    final lower = cleanV3CategoryName(label).toLowerCase();
    return ![
      ...kCanonicalBillCategories,
      ...kCanonicalSubscriptionCategories,
    ].any((c) => c.toLowerCase() == lower);
  }

  Future<List<LocalExpense>> _spends(String label) async {
    final key = v3CategoryKey(label);
    final rows = await (_db.select(
      _db.localExpenses,
    )..where((t) => t.homeId.equals(_homeId))).get();
    return [
      for (final e in rows)
        if (_spendMatches(e.category, key)) e,
    ];
  }

  Future<List<LocalSubscription>> _bills(String label) async {
    if (!_billsFollow(label)) return const [];
    final rows = await (_db.select(
      _db.localSubscriptions,
    )..where((t) => t.homeId.equals(_homeId))).get();
    return [
      for (final s in rows)
        if (_billMatches(s, label)) s,
    ];
  }

  Future<List<LocalBudgetMonth>> _budgets(String label) async {
    final key = v3CategoryKey(label);
    final rows = await _db.getBudgetMonths(_homeId);
    return [
      for (final r in rows)
        if (decodeBudgetCategoryMap(
          r.categoryJson,
        ).keys.any((k) => v3CategoryKey(k) == key))
          r,
    ];
  }

  Future<V3CategoryUsage> usage(String label) async => V3CategoryUsage(
    spends: (await _spends(label)).length,
    bills: (await _bills(label)).length,
    budgetMonths: (await _budgets(label)).length,
  );

  /// Removes [label]. Its spends and bills move to [moveTo] (required when
  /// there are any); its budget amounts go and are not added to [moveTo]'s.
  Future<V3CategoryUndo> remove(String label, {String? moveTo}) async {
    final usage = await this.usage(label);
    if (usage.hasRecords && (moveTo == null || moveTo.trim().isEmpty)) {
      throw ArgumentError.value(moveTo, 'moveTo', 'Records need a category.');
    }
    if (moveTo != null && v3CategoryKey(moveTo) == v3CategoryKey(label)) {
      throw ArgumentError.value(moveTo, 'moveTo', 'Same category.');
    }
    return _apply(label, recordsTo: moveTo, rename: null);
  }

  /// Renames [label] to [to] on every spend, bill and budget. Returns `null`
  /// when nothing changes.
  Future<V3CategoryUndo?> rename(String label, String to) async {
    final clean = cleanV3CategoryName(to);
    if (clean.isEmpty) throw ArgumentError.value(to, 'to', 'Empty name.');
    if (clean == label) return null;
    return _apply(label, recordsTo: clean, rename: clean);
  }

  /// Edit category's Save (`V3.14g`): renames [label] to [name] on every
  /// record (when it changed), puts on [swatch] and sets this month's budget
  /// for it to [budget] (`null` clears it; the month's total stays). Also
  /// shows it again if it was hidden. One Undo puts all of it back.
  Future<V3CategoryUndo> edit(
    String label, {
    required String name,
    required V3CategorySwatch swatch,
    required double? budget,
  }) async {
    final clean = cleanV3CategoryName(name);
    if (clean.isEmpty) throw ArgumentError.value(name, 'name', 'Empty name.');
    final settingsBefore = ref.read(v3CategorySettingsProvider);
    final month = formatBudgetMonthKey(ref.homeNow());
    final explicitBefore = (await _db.getBudgetMonths(
      _homeId,
    )).where((r) => r.month == month).firstOrNull;
    final legacyBefore =
        ref.read(activeHomeProvider).value?.monthlyBudget ??
        ref.read(monthlyBudgetProvider);

    final renameUndo = clean == label ? null : await rename(label, clean);

    final settings = ref.read(v3CategorySettingsProvider);
    await ref
        .read(v3CategorySettingsProvider.notifier)
        .replace(
          settings
              .recoloured(clean, swatch)
              .copyWith(
                hidden: {...settings.hidden}..remove(v3CategoryKey(clean)),
              ),
        );

    // From the rows, not a provider: the rename just rewrote them.
    final current = resolveBudgetForMonth(
      month: month,
      rows: await _db.getBudgetMonths(_homeId),
      legacyMonthlyBudget: legacyBefore,
    );
    final key = v3CategoryKey(clean);
    final cats = <String, double>{
      for (final e in current.categories.entries)
        if (v3CategoryKey(e.key) != key) e.key: e.value,
      if (budget != null && budget > 0) clean: budget,
    };
    final oldAmount = lookupCategoryBudget(current, rawLabel: clean);
    final changed = (oldAmount ?? 0) != (budget ?? 0);
    if (changed) {
      _warmUp();
      await ref
          .read(budgetMonthsControllerProvider)
          .setMonthBudget(month: month, total: current.total, categories: cats);
    }

    return V3CategoryUndo(() async {
      await renameUndo?.undo();
      if (changed) {
        _warmUp();
        final ctrl = ref.read(budgetMonthsControllerProvider);
        if (explicitBefore != null) {
          final now = (await _db.getBudgetMonths(
            _homeId,
          )).where((r) => r.month == month).firstOrNull;
          await _setBudget(
            now ?? explicitBefore,
            decodeBudgetCategoryMap(explicitBefore.categoryJson),
            total: explicitBefore.total,
          );
        } else {
          await ctrl.deleteMonthBudget(
            month: month,
            previousLegacyMonthlyBudget: legacyBefore,
            hasPreviousLegacyMonthlyBudget: true,
          );
        }
      }
      await ref
          .read(v3CategorySettingsProvider.notifier)
          .replace(settingsBefore);
    });
  }

  Future<V3CategoryUndo> _apply(
    String label, {
    required String? recordsTo,
    required String? rename,
  }) async {
    final key = v3CategoryKey(label);
    final spends = await _spends(label);
    final bills = await _bills(label);
    final budgets = await _budgets(label);

    // The lists on this phone.
    final settings = ref.read(v3CategorySettingsProvider);
    final v2 = ref.read(customCategoriesProvider);
    final billList = ref.read(customBillCategoriesProvider);
    final subList = ref.read(customSubscriptionCategoriesProvider);
    List<String> edit(List<String> list, bool Function(String) match) => [
      for (final c in list)
        if (!match(c)) c else ?rename,
    ];
    bool spendKey(String c) => v3CategoryKey(c) == key;
    bool billKey(String c) =>
        _billsFollow(label) &&
        cleanV3CategoryName(c).toLowerCase() ==
            cleanV3CategoryName(label).toLowerCase();

    _warmUp();
    await _db.transaction(() async {
      for (final e in spends) {
        await _setSpend(e.id, _retarget(e.category, recordsTo!));
      }
      for (final s in bills) {
        await _setBill(s.id, recordsTo);
      }
      for (final r in budgets) {
        final next = <String, double>{};
        decodeBudgetCategoryMap(r.categoryJson).forEach((k, v) {
          if (v3CategoryKey(k) != key) {
            next[k] = v;
          } else if (rename != null) {
            next[rename] = v;
          }
        });
        await _setBudget(r, next);
      }
    });

    await ref
        .read(v3CategorySettingsProvider.notifier)
        .replace(
          rename == null
              ? settings.without(label)
              : settings.renamed(label, rename),
        );
    await ref
        .read(customCategoriesProvider.notifier)
        .replaceAll(edit(v2, spendKey));
    await ref
        .read(customBillCategoriesProvider.notifier)
        .replaceAll(edit(billList, billKey));
    await ref
        .read(customSubscriptionCategoriesProvider.notifier)
        .replaceAll(edit(subList, billKey));

    return V3CategoryUndo(() async {
      _warmUp();
      await _db.transaction(() async {
        for (final e in spends) {
          await _setSpend(e.id, e.category);
        }
        for (final s in bills) {
          await _setBill(s.id, s.category);
        }
        final now = await _db.getBudgetMonths(_homeId);
        for (final r in budgets) {
          final current = now.where((n) => n.month == r.month).firstOrNull;
          await _setBudget(
            current ?? r,
            decodeBudgetCategoryMap(r.categoryJson),
          );
        }
      });
      await ref.read(v3CategorySettingsProvider.notifier).replace(settings);
      await ref.read(customCategoriesProvider.notifier).replaceAll(v2);
      await ref
          .read(customBillCategoriesProvider.notifier)
          .replaceAll(billList);
      await ref
          .read(customSubscriptionCategoriesProvider.notifier)
          .replaceAll(subList);
    });
  }

  /// Builds the providers the writes read before the transaction opens: a
  /// database stream first started inside it (the budget write reads the
  /// home's monthly budget) would hold the commit open.
  void _warmUp() {
    ref.read(activeHomeProvider);
    ref.read(monthlyBudgetProvider);
    ref.read(v3ShellProvider);
  }

  /// [raw] filed under [to], with its ` • note`.
  static String _retarget(String? raw, String to) {
    final note = extractExpenseNotes(raw);
    return note == null ? to : '$to • $note';
  }

  Future<void> _setSpend(String id, String? raw) => ref
      .read(expenseControllerProvider)
      .setExpenseCategory(id: id, rawCategory: raw);

  Future<void> _setBill(String id, String? category) => ref
      .read(commitmentsControllerProvider)
      .setCommitmentCategory(id: id, category: category);

  /// Writes [categories] on [row]'s month, its total unchanged, stamped a
  /// second after the row so the other phone's last-write-wins keeps it.
  Future<void> _setBudget(
    LocalBudgetMonth row,
    Map<String, double> categories, {
    double? total,
  }) {
    final floor = row.updatedAt.toUtc().add(const Duration(seconds: 1));
    final now = clock.now().toUtc();
    return ref
        .read(budgetMonthsControllerProvider)
        .setMonthBudget(
          month: row.month,
          total: total ?? row.total,
          categories: categories,
          nowOverride: now.isAfter(floor) ? now : floor,
        );
  }
}
