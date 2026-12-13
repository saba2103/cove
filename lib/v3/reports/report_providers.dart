import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/expenses/monthly_budget_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../income/income_data.dart';
import '../money/money_providers.dart';
import '../spends/budget_months.dart';
import '../spends/spend_providers.dart';
import 'report_data.dart';
import 'report_maths.dart';
import '../view/partner_words.dart';

/// Computes the complete [MonthReport] (`reportFor(month)`) for any `'YYYY-MM'`
/// [month] in the active home (`V3.3f` item 2).
final v3ReportForMonthProvider =
    Provider.family<MonthReport, String>((ref, month) {
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final budgetRows = ref.watch(v3EffectiveBudgetMonthsProvider);
  final home = ref.watch(activeHomeProvider).value;
  final fallbackBudget = ref.watch(monthlyBudgetProvider);

  final incomes = ref.watch(v3FilteredIncomesProvider);
  final incomeAmounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final incomeReceipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];

  final billsSource = ref.watch(v3MoneyBillsSourceProvider);
  final loansSource = ref.watch(v3MoneyLoansSourceProvider);
  final savingsSource = ref.watch(v3MoneySavingsSourceProvider);
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);

  final moneyDateMarks = ref.watch(v3EffectiveMoneyDateMarksProvider);
  final goals = ref.watch(v3SavingsGoalsProvider);

  final header = ref.watch(v3HomeHeaderProvider);
  final hasPartner = ref.watch(activeHomeHasPartnerProvider);
  final partnerLabel = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : kYourPartner;

  return reportFor(
    month: month,
    now: now,
    expenses: allSpends,
    budgetRows: budgetRows,
    legacyMonthlyBudget: home?.monthlyBudget ?? fallbackBudget,
    incomes: incomes,
    incomeAmounts: incomeAmounts,
    incomeReceipts: incomeReceipts,
    billsSource: billsSource,
    loansSource: loansSource,
    savingsSource: savingsSource,
    subscriptions: subscriptions,
    moneyDateMarks: moneyDateMarks,
    goals: goals,
    currentUserId: header.currentUserId,
    partnerUserId: header.partnerUserId,
    viewerLabel: 'You',
    partnerLabel: partnerLabel,
    viewerProfileName: header.viewer.name,
    partnerProfileName: header.partner?.name,
    hasPartner: hasPartner,
    homeCreatedAt: home?.createdAt,
    timeZoneOffset: tzOffset,
  );
});

/// Evaluates which `'YYYY-MM'` month's report should auto-open once for the
/// current signed-in person (`V3.3f` item 3), or `null` once marked seen or
/// dismissed as `"Later"`.
final v3ReportToOpenOnceProvider = Provider<String?>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final userId = ref.watch(authProvider.select((a) => a.value?.id)) ??
      ref.watch(v3HomeHeaderProvider.select((h) => h.currentUserId)) ??
      'local_user';

  final moneyDateMarks = ref.watch(v3EffectiveMoneyDateMarksProvider);
  final dismissedLater = ref.watch(v3ReportDismissedLaterMonthsProvider);
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final budgetRows = ref.watch(v3EffectiveBudgetMonthsProvider);
  final incomes = ref.watch(v3FilteredIncomesProvider);
  final incomeAmounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final incomeReceipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final home = ref.watch(activeHomeProvider).value;

  return reportToOpenOnce(
    now: now,
    userId: userId,
    moneyDateMarks: moneyDateMarks,
    dismissedLaterMonths: dismissedLater,
    expenses: allSpends,
    budgetRows: budgetRows,
    incomes: incomes,
    incomeAmounts: incomeAmounts,
    incomeReceipts: incomeReceipts,
    subscriptions: subscriptions,
    homeCreatedAt: home?.createdAt,
    timeZoneOffset: tzOffset,
  );
});

/// Resolved [MonthReport] to auto-open once for the current person, or `null`.
final v3PendingAutoOpenReportProvider = Provider<MonthReport?>((ref) {
  final targetMonth = ref.watch(v3ReportToOpenOnceProvider);
  if (targetMonth == null) return null;
  return ref.watch(v3ReportForMonthProvider(targetMonth));
});

/// Completed `'YYYY-MM'` months (newest first) whose reports are reachable from
/// the month picker (`V3.3f` item 3 & `V3.3g` item 2).
final v3ReachableReportMonthsProvider = Provider<List<String>>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final budgetRows = ref.watch(v3EffectiveBudgetMonthsProvider);
  final incomes = ref.watch(v3FilteredIncomesProvider);
  final incomeAmounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final incomeReceipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];
  final moneyDateMarks = ref.watch(v3EffectiveMoneyDateMarksProvider);

  return reachableReportMonths(
    now: now,
    expenses: allSpends,
    budgetRows: budgetRows,
    incomes: incomes,
    incomeAmounts: incomeAmounts,
    incomeReceipts: incomeReceipts,
    moneyDateMarks: moneyDateMarks,
    timeZoneOffset: tzOffset,
  );
});

/// Device-local per-`homeId` set of report `'YYYY-MM'` months whose
/// `"FOR <NEXT MONTH>"` budget suggestion card was dismissed via
/// `"Keep it as is"` (`V3.3g`).
///
/// Dismissing the report sheet itself without marking seen (`"Later"`) does
/// **not** touch this provider, so reopening the report keeps the card.
class V3DismissedReportSuggestionNotifier extends Notifier<Set<String>> {
  static const String _kPrefPrefix = 'v3_report_suggestion_dismissed_';
  static final Map<String, Set<String>> _memoryCache = <String, Set<String>>{};

  /// Clears in-memory state between isolated tests.
  static void resetTestState() {
    _memoryCache.clear();
  }

  String _currentHomeKey() => ref.read(activeHomeIdProvider) ?? 'default';

  @override
  Set<String> build() {
    final homeKey = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = _memoryCache[homeKey];
    ensureHydrated();
    return cached != null ? Set<String>.unmodifiable(cached) : const <String>{};
  }

  Future<Set<String>> ensureHydrated() async {
    final homeKey = _currentHomeKey();
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList('$_kPrefPrefix$homeKey');
      final merged = <String>{
        ...?_memoryCache[homeKey],
        if (stored != null) ...stored.where(isValidBudgetMonthKey),
      };
      _memoryCache[homeKey] = merged;
      if (ref.mounted &&
          (merged.length != state.length || !state.containsAll(merged))) {
        state = Set<String>.unmodifiable(merged);
      }
      return merged;
    } catch (_) {
      return state;
    }
  }

  Future<void> dismiss(String reportMonth) async {
    if (!isValidBudgetMonthKey(reportMonth)) return;
    final homeKey = _currentHomeKey();
    final updated = <String>{
      ...?_memoryCache[homeKey],
      ...state,
      reportMonth,
    };
    _memoryCache[homeKey] = updated;
    if (ref.mounted) {
      state = Set<String>.unmodifiable(updated);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = updated.toList()..sort();
      await prefs.setStringList('$_kPrefPrefix$homeKey', sorted);
    } catch (_) {
      // Ignore storage errors in pure widget tests.
    }
  }
}

final v3DismissedReportSuggestionMonthsProvider =
    NotifierProvider<V3DismissedReportSuggestionNotifier, Set<String>>(
  V3DismissedReportSuggestionNotifier.new,
);

/// Report months whose left-over `"Put it in"` card was acted on (`"Put it in"`
/// or `"Not now"`) on this device, per home (`V3.6i` item 3): the card shows
/// once per report. Undo of `"Put it in"` calls [restore].
class V3ReportLeftOverHandledNotifier extends Notifier<Set<String>> {
  static const String _kPrefPrefix = 'v3_report_left_over_handled_';
  static final Map<String, Set<String>> _memoryCache = <String, Set<String>>{};

  /// Clears in-memory state between isolated tests.
  static void resetTestState() {
    _memoryCache.clear();
  }

  String _currentHomeKey() => ref.read(activeHomeIdProvider) ?? 'default';

  @override
  Set<String> build() {
    final homeKey = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = _memoryCache[homeKey];
    ensureHydrated();
    return cached != null ? Set<String>.unmodifiable(cached) : const <String>{};
  }

  Future<Set<String>> ensureHydrated() async {
    final homeKey = _currentHomeKey();
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList('$_kPrefPrefix$homeKey');
      final merged = <String>{
        ...?_memoryCache[homeKey],
        if (stored != null) ...stored.where(isValidBudgetMonthKey),
      };
      _memoryCache[homeKey] = merged;
      if (ref.mounted &&
          (merged.length != state.length || !state.containsAll(merged))) {
        state = Set<String>.unmodifiable(merged);
      }
      return merged;
    } catch (_) {
      return state;
    }
  }

  Future<void> handle(String reportMonth) =>
      _write(reportMonth, handled: true);

  Future<void> restore(String reportMonth) =>
      _write(reportMonth, handled: false);

  Future<void> _write(String reportMonth, {required bool handled}) async {
    if (!isValidBudgetMonthKey(reportMonth)) return;
    final homeKey = _currentHomeKey();
    final updated = <String>{...?_memoryCache[homeKey], ...state};
    if (handled) {
      updated.add(reportMonth);
    } else {
      updated.remove(reportMonth);
    }
    _memoryCache[homeKey] = updated;
    if (ref.mounted) {
      state = Set<String>.unmodifiable(updated);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = updated.toList()..sort();
      await prefs.setStringList('$_kPrefPrefix$homeKey', sorted);
    } catch (_) {
      // Ignore storage errors in pure widget tests.
    }
  }
}

final v3ReportLeftOverHandledMonthsProvider =
    NotifierProvider<V3ReportLeftOverHandledNotifier, Set<String>>(
  V3ReportLeftOverHandledNotifier.new,
);
