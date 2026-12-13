import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_maths.dart';
import '../accounts/account_providers.dart';
import '../accounts/v3_account_chips.dart';
import '../accounts/v3_accounts_and_cards_page.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../money/money_maths.dart';
import '../money/money_providers.dart';
import '../money/money_sources.dart';
import '../reports/report_data.dart';
import '../savings/saving_data.dart' show SavingMutationResult;
import '../savings/saving_quick_put_in.dart';
import '../savings/saving_sheet_helpers.dart';
import '../savings/v3_saving_celebration_page.dart';
import '../savings/v3_saving_pickers.dart' show V3DashedSavingChip;
import '../savings/v3_saving_sheets.dart';
import '../spends/spend_maths.dart';
import '../pickers/v3_day_picker.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'income_data.dart';
import 'income_sheet_helpers.dart';
import 'v3_income_pickers.dart';
import '../view/partner_words.dart';

/// Household owner choice (`WHOSE`) on Income sheets (`V3.3c` item 1:
/// `You / <Partner>`, default `You`).
enum V3IncomeWhose {
  you,
  partner,
}

/// Optional pre-populated draft for [V3AddIncomeSheet] (used by deterministic
/// golden fixtures and validation tests; `openAddIncome` leaves fields empty so
/// an untouched sheet closes without prompting `"Discard this?"`).
@immutable
class V3AddIncomeDraft {
  final String name;
  final String? category;
  final String source;
  final String rawAmount;
  final int? dayOfMonth;
  final IncomeMarkedHow markedHow;
  final String? accountRef;
  final V3IncomeWhose whose;
  final DateTime? startsOn;
  final DateTime? receivedOn;
  final IncomeVisibility visibility;
  final String note;

  /// `"PAID FOR"` (`V3.10c`, monthly only).
  final IncomePaidFor paidFor;

  const V3AddIncomeDraft({
    this.name = '',
    this.category,
    this.source = '',
    this.rawAmount = '',
    this.dayOfMonth,
    this.markedHow = IncomeMarkedHow.auto,
    this.accountRef,
    this.whose = V3IncomeWhose.you,
    this.startsOn,
    this.receivedOn,
    this.visibility = IncomeVisibility.amount,
    this.note = '',
    this.paidFor = IncomePaidFor.sameMonth,
  });
}

extension _FindShellState on BuildContext {
  V3IncomeSheetShellState? findIncomeShellState() {
    V3IncomeSheetShellState? found;
    void visitor(Element element) {
      if (found != null) return;
      if (element is StatefulElement &&
          element.state is V3IncomeSheetShellState) {
        found = element.state as V3IncomeSheetShellState;
        return;
      }
      element.visitChildren(visitor);
    }

    visitChildElements(visitor);
    return found;
  }
}

Widget _buildIncomeModalBackdrop({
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
          final shellState = dialogContext.findIncomeShellState();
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
  String viewerUserId,
  String partnerUserId,
  String viewerProfileName,
  String otherPersonName,
}) _resolveHouseholdIdentity(WidgetRef ref) {
  final header = ref.watch(v3HomeHeaderProvider);
  final authUser = ref.watch(authProvider).value;
  final partnerProfile = ref.watch(partnerProfileProvider);

  final viewerUserId = header.currentUserId ?? authUser?.id ?? 'local_user';
  final rawPartnerId = header.partnerUserId ?? partnerProfile.userId;
  final partnerUserId =
      (rawPartnerId != null && rawPartnerId.trim().isNotEmpty)
          ? rawPartnerId.trim()
          : 'partner_user';

  final headerPartnerName = header.partner?.name.trim() ?? '';
  final profilePartnerName = partnerProfile.displayName.trim();
  final otherPersonName = headerPartnerName.isNotEmpty
      ? headerPartnerName
      : (profilePartnerName.isNotEmpty ? profilePartnerName : kYourPartner);

  return (
    viewerUserId: viewerUserId,
    partnerUserId: partnerUserId,
    viewerProfileName: header.viewer.name,
    otherPersonName: otherPersonName,
  );
}

// =============================================================================
// ENTRY POINTS (`V3.3c` item 6 — called by `V3.3d`, `V3.3e`, `V3.3h`)
// =============================================================================

/// Opens the Cove v3 **New income / One-time income** sheet (`V3.3c` item 6).
///
/// Do **not** add Income to the `+` picker (`Spend / Saving / Plan / To-do`);
/// `V3.3d`, `V3.3e`, and `V3.3h` invoke [openAddIncome] directly.
///
/// Resolves to the created `incomeId` when saved, or `null` when dismissed.
Future<String?> openAddIncome(
  BuildContext context, {
  IncomeKind kind = IncomeKind.monthly,
  bool expected = false,
  V3ToastHostState? toastHost,
}) {
  return V3AddIncomeSheet.show(
    context: context,
    initialKind: kind,
    initialExpected: expected,
    toastHost: toastHost,
  );
}

/// How the pop-up's two rows answer (`V3.16f`).
enum V3HowPaid { salary, varies }

/// "How do you get paid?" (`V3.16f`; Figma 692:15205, entry 77; prototype
/// `spends.js` `SHEETS.howPaid`, a pop-up per `wave11.js`): Fixed salary
/// opens New income (Every month); It varies opens One-time income with
/// Expected picked, so Cove learns when the next money should land.
class V3HowDoYouGetPaidPopup extends StatelessWidget {
  static const ValueKey<String> popupKey =
      ValueKey<String>('v3_how_paid_popup');
  static ValueKey<String> rowKey(V3HowPaid v) =>
      ValueKey<String>('v3_how_paid_${v.name}');

  const V3HowDoYouGetPaidPopup({super.key});

  @override
  Widget build(BuildContext context) {
    Widget row(V3HowPaid v, String title, String line, {bool last = false}) =>
        V3Row(
          key: rowKey(v),
          title: title,
          subLine: line,
          showSeparator: !last,
          trailing: V3Icons.of(
            V3IconKey.chevronRight,
            size: V3Size.chevron,
            color: V3Colors.graphite,
            excludeFromSemantics: true,
          ),
          semanticLabel: '$title. $line',
          excludeSemanticsWhenLabeled: true,
          onTap: () => Navigator.of(context).pop(v),
        );
    return V3Popup(
      key: popupKey,
      capsLabel: 'Income',
      title: 'How do you get paid?',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Transform.translate(
            offset: const Offset(0, -V3Space.sm),
            child: Text(
              'Cove plans the month around it.',
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ),
          row(
            V3HowPaid.salary,
            'Fixed salary',
            'Same amount, same day, every month',
          ),
          row(
            V3HowPaid.varies,
            'It varies',
            'Freelance, business or gigs',
            last: true,
          ),
        ],
      ),
    );
  }
}

/// Asks "How do you get paid?", then opens the matching Add income sheet.
/// Resolves to the saved income id, or `null`.
Future<String?> openHowDoYouGetPaid(
  BuildContext context, {
  V3ToastHostState? toastHost,
}) async {
  final picked = await V3Popup.show<V3HowPaid>(
    context: context,
    // PROPOSED (V3.16j): screen-reader words, no frame.
    barrierLabel: 'Close How do you get paid',
    builder: (_) => const V3HowDoYouGetPaidPopup(),
  );
  if (picked == null || !context.mounted) return null;
  return openAddIncome(
    context,
    kind: picked == V3HowPaid.salary ? IncomeKind.monthly : IncomeKind.oneTime,
    expected: picked == V3HowPaid.varies,
    toastHost: toastHost,
  );
}

/// "Expected on" quick picks inside this month (`V3.16f`, prototype
/// `spends.js` `expOpts`): In a week, In 2 weeks, Month end, each capped at
/// the month's last day, later than today and not repeated; on the last day
/// only Today.
List<({String label, DateTime date})> buildExpectedOnOptions(DateTime today) {
  final d = today.day;
  final m = DateTime.utc(today.year, today.month + 1, 0).day;
  if (d >= m) {
    return [(label: 'Today', date: DateTime.utc(today.year, today.month, m))];
  }
  final raw = <(String, int)>[
    ('In a week', (d + 7).clamp(1, m)),
    ('In 2 weeks', (d + 14).clamp(1, m)),
    ('Month end', m),
  ];
  final seen = <int>{};
  return [
    for (final (label, day) in raw)
      if (day > d && seen.add(day))
        (label: label, date: DateTime.utc(today.year, today.month, day)),
  ];
}

/// Opens the Cove v3 **Edit salary** (`kind == 'monthly'`) or **Edit one-time
/// income** (`kind == 'one_time'`) sheet for [id] (`V3.3c` item 6).
///
/// Resolves to `true` when saved, stopped, or deleted, or `false` when
/// dismissed (or when [id] is not found in the active home).
Future<bool> openEditIncome(
  BuildContext context,
  String id, {
  V3ToastHostState? toastHost,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);

  LocalIncome? income;
  final cachedIncomes = container.read(activeHomeIncomesProvider).value;
  if (cachedIncomes != null) {
    for (final item in cachedIncomes) {
      if (item.id == id) {
        income = item;
        break;
      }
    }
  }

  List<LocalIncomeAmount>? amounts;
  final cachedAmounts = container.read(activeHomeIncomeAmountsProvider).value;
  if (cachedAmounts != null) {
    final matching =
        cachedAmounts.where((a) => a.incomeId == id).toList(growable: false);
    if (matching.isNotEmpty) {
      amounts = matching;
    }
  }

  if (income == null || amounts == null) {
    try {
      final db = container.read(appDatabaseProvider);
      income ??= await db.getIncome(id);
      amounts ??= await db.getIncomeAmounts(id);
    } catch (_) {
      // Pure provider-override fixtures without an open SQLite database rely on
      // `activeHomeIncomesProvider` / `activeHomeIncomeAmountsProvider`.
    }
  }

  if (income == null || !context.mounted) {
    return false;
  }

  final effectiveAmounts = amounts ?? const <LocalIncomeAmount>[];
  if (income.kind == IncomeKind.oneTime.wireValue) {
    return V3EditOneTimeIncomeSheet.show(
      context: context,
      income: income,
      existingAmounts: effectiveAmounts,
      toastHost: resolvedHost,
    );
  }

  return V3EditSalarySheet.show(
    context: context,
    income: income,
    existingAmounts: effectiveAmounts,
    toastHost: resolvedHost,
  );
}

// =============================================================================
// 1. NEW INCOME / ONE-TIME INCOME SHEET (`V3.3c` items 1, 2, 5)
// =============================================================================

/// New income bottom sheet (`V3.3c` items 1, 2, 5; Figma `486:12310`
/// `Add income · Every month` & `486:12412` `Add income · One-time`):
///
/// - Top-right `"Every month / One-time"` segmented switch.
/// - Title & subtitle:
///   - Every month: `"New income"` / `"Add it once. Cove does the rest."`
///   - One-time: `"One-time income"` / `"Freelance, a bonus, rent: add it any day."`
/// - Fields: `NAME` (optional, defaults to chosen category), `CATEGORY` chips
///   (`Salary`, `Freelance`, `Rent received`, `Bonus`, `Interest`, `Gift`, plus
///   `+ New` inline custom category), `FROM`, `EVERY MONTH` / `AMOUNT`,
///   `Comes in on` (`1..31` day-of-month picker) or `Came in on` (date picker),
///   `HOW IT’S MARKED` (`Auto, on the day` / `I’ll tick it`, monthly only),
///   `Whose` (`You` / `<Partner>`, default `You`), `Starts` (monthly only),
///   `<Partner> sees` (`The amount` / `Only the total`, monthly only) + helper
///   line, `OPTIONAL` / `Note: Add`, and `"Save income"`.
/// - Includes `"GOES INTO"` ([V3AccountChips] with bank accounts and
///   `"+ Add account"`, written to `accountRef`, `V3.5d` item 5).
/// - One-time only, when at least one savings goal exists (`V3.6i`): the
///   `"PUT SOME ASIDE? · OPTIONAL"` goal chips (each goal, `"No goal"`,
///   `"+ New goal"`). Saving with a goal writes the income's `goalRef`, a pay
///   allocation for that goal, and a one-time saving of the whole amount into
///   the goal; the one Undo reverses all three.
class V3AddIncomeSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_add_income_sheet');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_add_income_title');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_add_income_subtitle');
  static const ValueKey<String> nameInputKey =
      ValueKey<String>('v3_add_income_name_input');
  static const ValueKey<String> fromInputKey =
      ValueKey<String>('v3_add_income_from_input');
  static const ValueKey<String> amountInputKey =
      ValueKey<String>('v3_add_income_amount_input');
  static const ValueKey<String> comesInOnRowKey =
      ValueKey<String>('v3_add_income_comes_in_on_row');
  static const ValueKey<String> markedAutoChipKey =
      ValueKey<String>('v3_add_income_marked_auto');
  static const ValueKey<String> markedManualChipKey =
      ValueKey<String>('v3_add_income_marked_manual');
  static const ValueKey<String> accountChipsKey =
      ValueKey<String>('v3_add_income_account_chips');
  static const ValueKey<String> whoseRowKey =
      ValueKey<String>('v3_add_income_whose_row');
  static const ValueKey<String> startsRowKey =
      ValueKey<String>('v3_add_income_starts_row');
  static const ValueKey<String> visibilityRowKey =
      ValueKey<String>('v3_add_income_visibility_row');
  static const ValueKey<String> helperLineKey =
      ValueKey<String>('v3_add_income_helper_line');
  static const ValueKey<String> noteRowKey =
      ValueKey<String>('v3_add_income_note_row');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_add_income_save_button');
  static const ValueKey<String> putAsideHeaderKey =
      ValueKey<String>('v3_add_income_put_aside_header');
  static const ValueKey<String> putAsideHelperKey =
      ValueKey<String>('v3_add_income_put_aside_helper');
  static const ValueKey<String> noGoalChipKey =
      ValueKey<String>('v3_add_income_no_goal');
  static const ValueKey<String> newGoalChipKey =
      ValueKey<String>('v3_add_income_new_goal');

  static ValueKey<String> goalChipKey(String goalId) =>
      ValueKey<String>('v3_add_income_goal_$goalId');

  static ValueKey<String> whoseChipKey(V3IncomeWhose whose) =>
      ValueKey<String>('v3_add_income_whose_${whose.name}');

  static ValueKey<String> visibilityChipKey(IncomeVisibility v) =>
      ValueKey<String>('v3_add_income_visibility_${v.name}');

  /// STATUS chips and the Expected on picks (`V3.16f`, 692:15084).
  static const ValueKey<String> cameInChipKey =
      ValueKey<String>('v3_add_income_status_came_in');
  static const ValueKey<String> expectedChipKey =
      ValueKey<String>('v3_add_income_status_expected');
  static const ValueKey<String> expectedOnGroupKey =
      ValueKey<String>('v3_add_income_expected_on');
  static ValueKey<String> expectedOnChipKey(int day) =>
      ValueKey<String>('v3_add_income_expected_on_$day');

  final IncomeKind initialKind;

  /// One-time only: opens with Expected picked (It varies).
  final bool initialExpected;
  final V3AddIncomeDraft? initialDraft;
  final BuildContext? hostContext;
  final V3ToastHostState? toastHost;
  final ValueChanged<String?>? onClose;

  const V3AddIncomeSheet({
    super.key,
    this.initialKind = IncomeKind.monthly,
    this.initialExpected = false,
    this.initialDraft,
    this.hostContext,
    this.toastHost,
    this.onClose,
  });

  static Future<String?> show({
    required BuildContext context,
    IncomeKind initialKind = IncomeKind.monthly,
    bool initialExpected = false,
    V3AddIncomeDraft? initialDraft,
    V3ToastHostState? toastHost,
  }) async {
    final resolvedToastHost = toastHost ?? V3ToastHost.maybeOf(context);
    final savedId = await V3Sheet.show<String>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Dismiss new income',
      builder: (dialogContext) => _buildIncomeModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_add_income_scrim_tap',
        sheet: V3AddIncomeSheet(
          initialKind: initialKind,
          initialExpected: initialExpected,
          initialDraft: initialDraft,
          hostContext: context,
          toastHost: resolvedToastHost,
          onClose: (savedId) => Navigator.of(dialogContext).pop(savedId),
        ),
      ),
    );
    // A one-time income put aside for a goal can reach it (`V3.6h`).
    if (context.mounted) {
      V3SavingCelebrations.presentPending(
        context,
        toastHost: resolvedToastHost,
      );
    }
    return savedId;
  }

  @override
  ConsumerState<V3AddIncomeSheet> createState() => _V3AddIncomeSheetState();
}

class _V3AddIncomeSheetState extends ConsumerState<V3AddIncomeSheet> {
  late IncomeKind _kind;
  late final TextEditingController _nameController;
  late final FocusNode _nameFocusNode;
  late final TextEditingController _fromController;
  late final FocusNode _fromFocusNode;
  late final TextEditingController _amountController;
  late final FocusNode _amountFocusNode;

  late String _category;
  bool _userPickedCategory = false;
  final List<String> _localCustomCategories = <String>[];
  String _customCategoryTyping = '';

  late int _dayOfMonth;
  late IncomeMarkedHow _markedHow;
  IncomePaidFor _paidFor = IncomePaidFor.sameMonth;
  String? _accountRef;
  String? _initialAccountRef;
  late V3IncomeWhose _whose;
  DateTime? _customStartsOn;
  DateTime? _customReceivedOn;
  late IncomeVisibility _visibility;
  late String _noteDraft;

  bool _whoseExpanded = false;
  bool _visibilityExpanded = false;
  bool _saving = false;

  /// The goal chosen under `"PUT SOME ASIDE?"` (one-time only, `V3.6i`).
  String? _putAsideGoalId;

  /// STATUS (`V3.16f`): Expected saves a later date, so it is not counted
  /// until that day or until "Got it".
  late bool _expected;
  DateTime? _expectedOn;

  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind;
    _expected = widget.initialExpected;
    final draft = widget.initialDraft;

    _category = draft?.category ??
        (_kind == IncomeKind.oneTime
            ? V3IncomeCategory.freelance.label
            : V3IncomeCategory.salary.label);
    _userPickedCategory = draft?.category != null;

    _nameController = TextEditingController(text: draft?.name ?? '');
    _fromController = TextEditingController(text: draft?.source ?? '');
    _amountController = TextEditingController(text: draft?.rawAmount ?? '');

    _nameFocusNode = FocusNode()..addListener(_onFocusChange);
    _fromFocusNode = FocusNode()..addListener(_onFocusChange);
    _amountFocusNode = FocusNode()..addListener(_onFocusChange);

    _dayOfMonth = draft?.dayOfMonth ?? 1;
    _markedHow = draft?.markedHow ?? IncomeMarkedHow.auto;
    _paidFor = draft?.paidFor ?? IncomePaidFor.sameMonth;
    final draftAcc = draft?.accountRef?.trim();
    _accountRef = (draftAcc != null && draftAcc.isNotEmpty) ? draftAcc : null;
    _initialAccountRef = _accountRef;
    _whose = draft?.whose ?? V3IncomeWhose.you;
    _customStartsOn = draft?.startsOn;
    _customReceivedOn = draft?.receivedOn;
    _visibility = draft?.visibility ?? IncomeVisibility.amount;
    _noteDraft = draft?.note ?? '';
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocusNode.dispose();
    _fromController.dispose();
    _fromFocusNode.dispose();
    _amountController.dispose();
    _amountFocusNode.dispose();
    super.dispose();
  }

  bool get _isMonthly => _kind == IncomeKind.monthly;

  double get _amount => parseV3IncomeInputAmount(_amountController.text);

  bool get _hasPositiveAmount => moneyAmountInPaise(_amount) > 0;

  bool get _canSave =>
      !_saving &&
      _hasPositiveAmount &&
      (!_isMonthly || isValidIncomeDayOfMonth(_dayOfMonth));

  bool get _hasUnsavedInput {
    final draft = widget.initialDraft;
    if (_nameController.text.trim() != (draft?.name.trim() ?? '')) return true;
    if (_fromController.text.trim() != (draft?.source.trim() ?? '')) {
      return true;
    }
    if (_amountController.text.trim() != (draft?.rawAmount.trim() ?? '')) {
      return true;
    }
    if (_noteDraft.trim() != (draft?.note.trim() ?? '')) return true;
    if (_accountRef != _initialAccountRef) return true;
    if (_paidFor != (draft?.paidFor ?? IncomePaidFor.sameMonth)) return true;
    if (_putAsideGoalId != null) return true;
    if (_customCategoryTyping.trim().isNotEmpty) return true;
    if (_localCustomCategories.isNotEmpty) return true;
    return false;
  }

  DateTime _effectiveStartsOn(DateTime today) {
    if (_customStartsOn != null) return incomeCalendarDateUtc(_customStartsOn!);
    return computeNextPaydayOnOrAfterToday(
      today: today,
      dayOfMonth: _dayOfMonth,
    );
  }

  DateTime _effectiveReceivedOn(DateTime today) {
    if (_customReceivedOn != null) {
      return incomeCalendarDateUtc(_customReceivedOn!);
    }
    return incomeCalendarDateUtc(today);
  }

  /// The picked Expected on date, or the first option.
  DateTime _effectiveExpectedOn(DateTime today) {
    final options = buildExpectedOnOptions(today);
    final picked = _expectedOn;
    if (picked != null && options.any((o) => o.date == picked)) return picked;
    return options.first.date;
  }

  void _closeSheet([String? savedId]) {
    if (widget.onClose != null) {
      widget.onClose!(savedId);
    } else {
      Navigator.of(context).pop(savedId);
    }
  }

  void _handleSwitchKind(IncomeKind nextKind) {
    if (nextKind == _kind) return;
    setState(() {
      _kind = nextKind;
      if (!_userPickedCategory) {
        _category = nextKind == IncomeKind.oneTime
            ? V3IncomeCategory.freelance.label
            : V3IncomeCategory.salary.label;
      }
      _whoseExpanded = false;
      _visibilityExpanded = false;
    });
  }

  void _handleSelectCategory(String cat) {
    setState(() {
      _category = cat;
      _userPickedCategory = true;
    });
  }

  void _handleAddCustomCategory(String rawCat) {
    final normalized = normalizeIncomeCategory(rawCat, fallbackKind: _kind);
    setState(() {
      if (!_localCustomCategories.any(
        (c) => c.toLowerCase() == normalized.toLowerCase(),
      )) {
        _localCustomCategories.add(normalized);
      }
      _category = normalized;
      _userPickedCategory = true;
    });
    unawaited(
      ref.read(customIncomeCategoriesProvider.notifier).addCategory(normalized),
    );
  }

  Future<void> _openDayOfMonthPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showV3DayOfMonthPicker(
      context,
      day: _dayOfMonth,
      today: today,
      allowLastDay: false,
    );
    if (!mounted || picked == null || picked.cleared) return;
    setState(() {
      _dayOfMonth = picked.day;
    });
  }

  Future<void> _openStartsPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final defaultNext = computeNextPaydayOnOrAfterToday(
      today: today,
      dayOfMonth: _dayOfMonth,
    );
    final thisMonthDay = resolveMonthlyPaydayDay(
      year: today.year,
      month: today.month,
      dayOfMonth: _dayOfMonth.clamp(1, 31),
    );
    final thisMonthPayday = DateTime.utc(today.year, today.month, thisMonthDay);

    final shortcuts = <V3IncomeDateShortcut>[
      V3IncomeDateShortcut(
        label:
            'Next payday · ${formatIncomeDayMon(defaultNext, referenceYear: today.year)}',
        date: defaultNext,
      ),
      if (thisMonthPayday != defaultNext)
        V3IncomeDateShortcut(
          label:
              'This month · ${formatIncomeDayMon(thisMonthPayday, referenceYear: today.year)}',
          date: thisMonthPayday,
        ),
    ];

    final picked = await V3IncomeDatePickerSheet.show(
      context: context,
      title: 'Starts on',
      initialDate: _effectiveStartsOn(today),
      today: today,
      shortcuts: shortcuts,
    );
    if (!mounted || picked == null) return;
    setState(() => _customStartsOn = picked);
  }

  Future<void> _openReceivedOnPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final cleanToday = incomeCalendarDateUtc(today);
    final yesterday = DateTime.utc(
      cleanToday.year,
      cleanToday.month,
      cleanToday.day - 1,
    );
    final picked = await V3IncomeDatePickerSheet.show(
      context: context,
      title: 'Pick a date',
      initialDate: _effectiveReceivedOn(today),
      today: today,
      shortcuts: <V3IncomeDateShortcut>[
        V3IncomeDateShortcut(label: 'Today', date: cleanToday),
        V3IncomeDateShortcut(label: 'Yesterday', date: yesterday),
      ],
    );
    if (!mounted || picked == null) return;
    setState(() => _customReceivedOn = picked);
  }

  Future<void> _openNoteSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await V3IncomeNoteSheet.show(
      context: context,
      initialNote: _noteDraft,
    );
    if (!mounted || result == null) return;
    setState(() => _noteDraft = result);
  }

  Future<void> _handleAddGoalTap() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final goalId = await openAddGoal(
      context,
      showSipFollowUp: false,
      toastHost: widget.toastHost,
    );
    if (!mounted || goalId == null || goalId.isEmpty) return;
    setState(() => _putAsideGoalId = goalId);
  }

  /// The chosen goal, when it is still open (one-time income only).
  MoneyGoalSummary? _resolvePutAsideGoal() {
    if (_isMonthly || _putAsideGoalId == null) return null;
    for (final g in ref.read(v3SavingsGoalsProvider)) {
      if (g.id == _putAsideGoalId) return g;
    }
    return null;
  }

  Future<void> _handleSave() async {
    if (!_canSave) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final today = ref.homeNow();
    final identity = _resolveHouseholdIdentity(ref);
    final whoUserId = _whose == V3IncomeWhose.partner
        ? identity.partnerUserId
        : identity.viewerUserId;
    final cleanName = _nameController.text.trim();
    final cleanFrom = _fromController.text.trim();
    final cleanNote = _noteDraft.trim();
    final amt = _amount;

    setState(() => _saving = true);
    try {
      final controller = ref.read(incomeControllerProvider);
      final IncomeMutationResult result;
      if (_isMonthly) {
        if (!isValidIncomeDayOfMonth(_dayOfMonth)) return;
        result = await controller.addMonthlyIncome(
          name: cleanName.isNotEmpty ? cleanName : null,
          category: _category,
          source: cleanFrom,
          whoUserId: whoUserId,
          amount: amt,
          dayOfMonth: _dayOfMonth,
          markedHow: _markedHow,
          startsOn: formatIncomeDateKey(_effectiveStartsOn(today)),
          visibility: _visibility,
          accountRef: _accountRef,
          paidFor: _paidFor,
          note: cleanNote.isNotEmpty ? cleanNote : null,
          nowOverride: today,
        );
      } else {
        final goal = _resolvePutAsideGoal();
        final receivedOn = _expected
            ? _effectiveExpectedOn(today)
            : _effectiveReceivedOn(today);
        final incomeRes = await controller.addOneTimeIncome(
          name: cleanName.isNotEmpty ? cleanName : null,
          category: _category,
          source: cleanFrom,
          whoUserId: whoUserId,
          amount: amt,
          receivedOn: formatIncomeDateKey(receivedOn),
          visibility: _visibility,
          accountRef: _accountRef,
          goalRef: goal?.id,
          note: cleanNote.isNotEmpty ? cleanNote : null,
          nowOverride: today,
        );
        if (goal == null) {
          result = incomeRes;
        } else {
          // `V3.6i`: the allocation records where this one-time money went.
          // It is written `ended` because allocations repeat every month from
          // their start month and this money arrives once; an `ended` row
          // never counts in a month's pay plan.
          final allocRes =
              await ref.read(payAllocationsControllerProvider).addAllocation(
                    month: formatIncomeMonthKey(receivedOn),
                    label: goal.name,
                    amountPerMonth: amt,
                    goalRef: goal.id,
                    status: PayAllocationStatus.ended,
                    nowOverride: today,
                  );
          SavingMutationResult? savingRes;
          if (mounted) {
            savingRes = await putOneTimeSavingIntoGoal(
              ref: ref,
              goalId: goal.id,
              amount: amt,
              accountRef: _accountRef,
            );
          }
          result = IncomeMutationResult(
            incomeId: incomeRes.incomeId,
            onUndo: () async {
              await savingRes?.undo();
              await allocRes.undo();
              await incomeRes.undo();
            },
          );
        }
      }

      if (!mounted) return;
      final savedMsg = 'Saved ₹${formatCoveAmount(amt)} income';
      showV3IncomeToast(
        context: widget.hostContext ?? context,
        toastHost: widget.toastHost,
        message: savedMsg,
        onUndo: () => unawaited(result.undo()),
      );
      _closeSheet(result.incomeId);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(homeClockNowProvider);
    final identity = _resolveHouseholdIdentity(ref);
    final providerCategories = ref.watch(v3IncomeCategoriesProvider);
    final categories = buildIncomeCategoryList(
      customCategories: <String>[
        ...providerCategories,
        ..._localCustomCategories,
        _category,
      ],
    );

    // Goals are read only for one-time income (the only place the chips show).
    final goals = _isMonthly
        ? const <MoneyGoalSummary>[]
        : ref.watch(v3SavingsGoalsProvider);
    final chipRunSpacing =
        MediaQuery.textScalerOf(context).scale(1.0) > 1.2
            ? V3Space.navPadding
            : 0.0;
    final title = _isMonthly ? 'New income' : 'One-time income';
    final subtitle = _isMonthly
        ? 'Add it once. Cove does the rest.'
        : 'Freelance, a bonus or rent. Add it when it comes in, or when you '
            'expect it.';
    final whoseDisplay =
        _whose == V3IncomeWhose.partner ? identity.otherPersonName : 'You';
    final visibilityDisplay = _visibility == IncomeVisibility.total
        ? 'Only the total'
        : 'The amount';

    return V3IncomeSheetShell(
      key: V3AddIncomeSheet.sheetKey,
      topTrailing: V3IncomeKindSwitch(
        selected: _kind,
        onChanged: _handleSwitchKind,
      ),
      hasUnsavedInput: _hasUnsavedInput,
      onCloseConfirmed: _closeSheet,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: V3Space.xs),
          Semantics(
            header: true,
            child: Text(
              title,
              key: V3AddIncomeSheet.titleKey,
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.sheetTopPadding),
          Text(
            subtitle,
            key: V3AddIncomeSheet.subtitleKey,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xl),
          V3IncomeUnderlineTextField(
            fieldKey: V3AddIncomeSheet.nameInputKey,
            capsLabel: 'NAME',
            semanticLabel: 'Income name',
            hintText: _category,
            controller: _nameController,
            focusNode: _nameFocusNode,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: V3Space.md),
          V3IncomeCategoryChips(
            categories: categories,
            selectedCategory: _category,
            onSelectCategory: _handleSelectCategory,
            onAddCustomCategory: _handleAddCustomCategory,
            onCustomDraftChanged: (draft) {
              if (_customCategoryTyping != draft) {
                setState(() => _customCategoryTyping = draft);
              }
            },
          ),
          const SizedBox(height: V3Space.md),
          V3IncomeUnderlineTextField(
            fieldKey: V3AddIncomeSheet.fromInputKey,
            capsLabel: 'FROM',
            semanticLabel: 'From',
            hintText: _isMonthly ? 'Employer' : 'Who paid you',
            controller: _fromController,
            focusNode: _fromFocusNode,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: V3Space.xl),
          V3IncomeAmountField(
            fieldKey: V3AddIncomeSheet.amountInputKey,
            capsLabel: _isMonthly ? 'EVERY MONTH' : 'AMOUNT',
            semanticLabel: _isMonthly ? 'Every month amount' : 'Amount',
            controller: _amountController,
            focusNode: _amountFocusNode,
            largeFigure: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: V3Space.sm),
          if (_isMonthly) ...[
            V3IncomeActionRow(
              rowKey: V3AddIncomeSheet.comesInOnRowKey,
              label: 'Comes in on',
              valueText: formatIncomeComesInOnLabel(_dayOfMonth),
              onTap: () => _openDayOfMonthPicker(today),
            ),
            const SizedBox(height: V3Space.md),
            V3IncomePaidForRow(
              value: _paidFor,
              payday: _effectiveStartsOn(today),
              onChanged: (v) => setState(() => _paidFor = v),
            ),
            const SizedBox(height: V3Space.md),
            Text(
              'HOW IT’S MARKED',
              style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.xs),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: 0.0,
              children: [
                V3Chip(
                  key: V3AddIncomeSheet.markedAutoChipKey,
                  label: 'Auto, on the day',
                  selected: _markedHow == IncomeMarkedHow.auto,
                  onSelected: (_) =>
                      setState(() => _markedHow = IncomeMarkedHow.auto),
                ),
                V3Chip(
                  key: V3AddIncomeSheet.markedManualChipKey,
                  label: 'I’ll tick it',
                  selected: _markedHow == IncomeMarkedHow.manual,
                  onSelected: (_) =>
                      setState(() => _markedHow = IncomeMarkedHow.manual),
                ),
              ],
            ),
            const SizedBox(height: V3Space.md),
          ] else ...[
            Text(
              'STATUS',
              style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.xs),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: chipRunSpacing,
              children: [
                V3Chip(
                  key: V3AddIncomeSheet.cameInChipKey,
                  label: 'Received',
                  selected: !_expected,
                  onSelected: (_) => setState(() => _expected = false),
                ),
                V3Chip(
                  key: V3AddIncomeSheet.expectedChipKey,
                  label: 'Expected',
                  selected: _expected,
                  onSelected: (_) => setState(() => _expected = true),
                ),
              ],
            ),
            const SizedBox(height: V3Space.md),
          ],
          if (!_isMonthly && _expected) ...[
            Column(
              key: V3AddIncomeSheet.expectedOnGroupKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'EXPECTED ON',
                  style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
                ),
                const SizedBox(height: V3Space.xs),
                Wrap(
                  spacing: V3Space.sm,
                  runSpacing: chipRunSpacing,
                  children: [
                    for (final o in buildExpectedOnOptions(today))
                      V3Chip(
                        key: V3AddIncomeSheet.expectedOnChipKey(o.date.day),
                        label:
                            '${o.label} · ${formatIncomeDayMon(o.date, referenceYear: today.year)}',
                        monoFigures: true,
                        selected: o.date == _effectiveExpectedOn(today),
                        onSelected: (_) =>
                            setState(() => _expectedOn = o.date),
                      ),
                  ],
                ),
                const SizedBox(height: V3Space.xs),
                Text(
                  'It counts once it lands. Till then, Money shows the date.',
                  style: V3Text.small.copyWith(color: V3Colors.graphite),
                ),
              ],
            ),
            const SizedBox(height: V3Space.md),
          ] else if (!_isMonthly) ...[
            V3IncomeActionRow(
              rowKey: V3AddIncomeSheet.comesInOnRowKey,
              label: resolveAddOneTimeDateRowTitle(
                selectedDate: _effectiveReceivedOn(today),
                today: today,
              ),
              valueText: formatAddOneTimeDateLabel(
                selectedDate: _effectiveReceivedOn(today),
                today: today,
              ),
              onTap: () => _openReceivedOnPicker(today),
            ),
            const SizedBox(height: V3Space.md),
          ],
          V3AccountChips(
            key: V3AddIncomeSheet.accountChipsKey,
            place: AccountChipPlace.income,
            selectedAccountId: _accountRef,
            toastHost: widget.toastHost,
            onSelected: (nextAccountId) {
              setState(() => _accountRef = nextAccountId);
            },
          ),
          const SizedBox(height: V3Space.gridGap),
          V3IncomeActionRow(
            rowKey: V3AddIncomeSheet.whoseRowKey,
            label: 'Whose',
            valueText: whoseDisplay,
            showTopBorder: true,
            expanded: _whoseExpanded,
            onTap: () {
              FocusManager.instance.primaryFocus?.unfocus();
              setState(() => _whoseExpanded = !_whoseExpanded);
            },
          ),
          if (_whoseExpanded)
            Padding(
              padding: const EdgeInsets.only(bottom: V3Space.gridGap),
              child: Wrap(
                spacing: V3Space.sm,
                runSpacing: 0.0,
                children: [
                  V3Chip(
                    key: V3AddIncomeSheet.whoseChipKey(V3IncomeWhose.you),
                    label: 'You',
                    selected: _whose == V3IncomeWhose.you,
                    onSelected: (_) => setState(() {
                      _whose = V3IncomeWhose.you;
                      _whoseExpanded = false;
                    }),
                  ),
                  V3Chip(
                    key: V3AddIncomeSheet.whoseChipKey(V3IncomeWhose.partner),
                    label: identity.otherPersonName,
                    selected: _whose == V3IncomeWhose.partner,
                    onSelected: (_) => setState(() {
                      _whose = V3IncomeWhose.partner;
                      _whoseExpanded = false;
                    }),
                  ),
                ],
              ),
            ),
          if (_isMonthly) ...[
            V3IncomeActionRow(
              rowKey: V3AddIncomeSheet.startsRowKey,
              label: 'Starts',
              valueText: formatIncomeShortWeekdayDate(
                _effectiveStartsOn(today),
                referenceYear: today.year,
              ),
              showTopBorder: true,
              onTap: () => _openStartsPicker(today),
            ),
            V3IncomeActionRow(
              rowKey: V3AddIncomeSheet.visibilityRowKey,
              label: '${identity.otherPersonName} sees',
              valueText: visibilityDisplay,
              showTopBorder: true,
              expanded: _visibilityExpanded,
              onTap: () {
                FocusManager.instance.primaryFocus?.unfocus();
                setState(() => _visibilityExpanded = !_visibilityExpanded);
              },
            ),
            if (_visibilityExpanded)
              Padding(
                padding: const EdgeInsets.only(bottom: V3Space.gridGap),
                child: Wrap(
                  spacing: V3Space.sm,
                  runSpacing: 0.0,
                  children: [
                    V3Chip(
                      key: V3AddIncomeSheet.visibilityChipKey(
                        IncomeVisibility.amount,
                      ),
                      label: 'The amount',
                      selected: _visibility == IncomeVisibility.amount,
                      onSelected: (_) => setState(() {
                        _visibility = IncomeVisibility.amount;
                        _visibilityExpanded = false;
                      }),
                    ),
                    V3Chip(
                      key: V3AddIncomeSheet.visibilityChipKey(
                        IncomeVisibility.total,
                      ),
                      label: 'Only the total',
                      selected: _visibility == IncomeVisibility.total,
                      onSelected: (_) => setState(() {
                        _visibility = IncomeVisibility.total;
                        _visibilityExpanded = false;
                      }),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: V3Space.navPadding),
            V3InlineMonoText(
              key: V3AddIncomeSheet.helperLineKey,
              text: formatNewMonthlyHelperLine(
                markedHow: _markedHow,
                dayOfMonth: _dayOfMonth,
                visibility: _visibility,
                otherPersonName: identity.otherPersonName,
              ),
              proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ],
          if (!_isMonthly && goals.isNotEmpty) ...[
            const SizedBox(height: V3Space.pickerSectionTop),
            Text(
              'PUT SOME ASIDE? · OPTIONAL',
              key: V3AddIncomeSheet.putAsideHeaderKey,
              style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.xs),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: chipRunSpacing,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final goal in goals)
                  V3Chip(
                    key: V3AddIncomeSheet.goalChipKey(goal.id),
                    label: goal.name,
                    selected: _putAsideGoalId == goal.id,
                    onSelected: (_) => setState(() {
                      _putAsideGoalId =
                          _putAsideGoalId == goal.id ? null : goal.id;
                    }),
                  ),
                V3Chip(
                  key: V3AddIncomeSheet.noGoalChipKey,
                  label: 'No goal',
                  selected: _putAsideGoalId == null,
                  onSelected: (_) => setState(() => _putAsideGoalId = null),
                ),
                V3DashedSavingChip(
                  key: V3AddIncomeSheet.newGoalChipKey,
                  label: '+ New goal',
                  semanticLabel: 'Add new goal',
                  onTap: _handleAddGoalTap,
                ),
              ],
            ),
            const SizedBox(height: V3Space.sm),
            Text(
              'Pick a goal and Cove adds a one-time saving for it too.',
              key: V3AddIncomeSheet.putAsideHelperKey,
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
          ],
          const SizedBox(height: V3Space.pickerSectionTop),
          Text(
            'OPTIONAL',
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xxs),
          V3IncomeActionRow(
            rowKey: V3AddIncomeSheet.noteRowKey,
            label: 'Note',
            valueText: _noteDraft.trim().isNotEmpty ? _noteDraft.trim() : 'Add',
            isPlaceholder: _noteDraft.trim().isEmpty,
            onTap: _openNoteSheet,
          ),
          const SizedBox(height: V3Space.xl),
          V3Button.primary(
            key: V3AddIncomeSheet.saveButtonKey,
            label: 'Save income',
            expand: true,
            onPressed: _canSave ? _handleSave : null,
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 2. EDIT SALARY SHEET (`V3.3c` items 2, 3, 5)
// =============================================================================

/// Edit monthly salary bottom sheet (`V3.3c` item 3; Figma `486:12515` &
/// `486:13026`):
///
/// - Same fields as `New income · Every month`, replacing `"Starts"` with
///   `"New amount from"` (defaulting to the next payday, displayed as
///   `"Sun 1 Nov · next payday"`).
/// - Helper line built from real previous month & scheduled amount:
///   `"October stays ₹3.2L. Past months keep their income."`
/// - Includes `"GOES INTO"` ([V3AccountChips] with bank accounts and
///   `"+ Add account"`, written to `accountRef`, `V3.5d` item 5), and saves
///   raises as a new dated [LocalIncomeAmounts] row so past months stay
///   untouched.
/// - The raise card (`486:13026`, `V3.6i`), shown when a savings goal exists
///   and the new amount is higher: `"Your pay goes up ₹20K"`, `"Put half, ₹10K,
///   into a SIP from 1 Nov? You won’t miss what you never had."` and the
///   `"Yes, save half"` / `"Not this time"` switch (on by default, as in the
///   frame). With it on, `"Save changes"` saves the salary, then opens the SIP
///   sheet with half the raise prefilled; no SIP is written unless that sheet
///   is saved.
/// - Primary `"Save changes"` button + `"Stop this salary"` burnt text button
///   with `"Stop this salary?"` confirmation and `3.2 s` `Undo` toast.
class V3EditSalarySheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_edit_salary_sheet');
  static const ValueKey<String> raiseCardKey =
      ValueKey<String>('v3_edit_salary_raise_card');
  static const ValueKey<String> raiseTitleKey =
      ValueKey<String>('v3_edit_salary_raise_title');
  static const ValueKey<String> raiseBodyKey =
      ValueKey<String>('v3_edit_salary_raise_body');
  static const ValueKey<String> raiseToggleKey =
      ValueKey<String>('v3_edit_salary_raise_toggle');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_edit_salary_title');
  static const ValueKey<String> nameInputKey =
      ValueKey<String>('v3_edit_salary_name_input');
  static const ValueKey<String> fromInputKey =
      ValueKey<String>('v3_edit_salary_from_input');
  static const ValueKey<String> amountInputKey =
      ValueKey<String>('v3_edit_salary_amount_input');
  static const ValueKey<String> comesInOnRowKey =
      ValueKey<String>('v3_edit_salary_comes_in_on_row');
  static const ValueKey<String> markedAutoChipKey =
      ValueKey<String>('v3_edit_salary_marked_auto');
  static const ValueKey<String> markedManualChipKey =
      ValueKey<String>('v3_edit_salary_marked_manual');
  static const ValueKey<String> accountChipsKey =
      ValueKey<String>('v3_edit_salary_account_chips');
  static const ValueKey<String> openLinkedAccountRowKey =
      ValueKey<String>('v3_edit_salary_open_linked_account_row');
  static const ValueKey<String> whoseRowKey =
      ValueKey<String>('v3_edit_salary_whose_row');
  static const ValueKey<String> newAmountFromRowKey =
      ValueKey<String>('v3_edit_salary_new_amount_from_row');
  static const ValueKey<String> visibilityRowKey =
      ValueKey<String>('v3_edit_salary_visibility_row');
  static const ValueKey<String> pastMonthsLineKey =
      ValueKey<String>('v3_edit_salary_past_months_line');

  /// `V3.11b`: the line that says an edit would hide a month.
  static const ValueKey<String> hiddenMonthsLineKey =
      ValueKey<String>('v3_edit_salary_hidden_months_line');
  static const ValueKey<String> noteRowKey =
      ValueKey<String>('v3_edit_salary_note_row');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_edit_salary_save_button');
  static const ValueKey<String> stopButtonKey =
      ValueKey<String>('v3_edit_salary_stop_button');

  /// `V3.11c`: the start date row, the line under it, and the complete
  /// delete under `"Stop this salary"`.
  static const ValueKey<String> startsRowKey =
      ValueKey<String>('v3_edit_salary_starts_row');
  static const ValueKey<String> startChangeLineKey =
      ValueKey<String>('v3_edit_salary_start_change_line');
  static const ValueKey<String> deleteButtonKey =
      ValueKey<String>('v3_edit_salary_delete_button');

  static ValueKey<String> whoseChipKey(V3IncomeWhose whose) =>
      ValueKey<String>('v3_edit_salary_whose_${whose.name}');

  static ValueKey<String> visibilityChipKey(IncomeVisibility v) =>
      ValueKey<String>('v3_edit_salary_visibility_${v.name}');

  final LocalIncome income;
  final List<LocalIncomeAmount> existingAmounts;

  /// Optional initial amount text override for golden previews (e.g. `'3,40,000'`
  /// matching Figma `486:12515`).
  final String? initialRawAmountOverride;
  final BuildContext? hostContext;
  final V3ToastHostState? toastHost;
  final ValueChanged<bool>? onClose;

  /// Set when Edit salary lives inside the income's item sheet (V3.14d):
  /// the shell, the big title and the bottom Save go; the bar's Save saves
  /// and lands on the view.
  final V3ItemForm? form;

  /// Called after `"Save changes"` with the raise card's switch on, with the
  /// SIP draft (half the raise); [show] opens the SIP sheet with it once this
  /// sheet has closed (`V3.6i`).
  final ValueChanged<V3AddSavingDraft>? onSaveHalf;

  const V3EditSalarySheet({
    super.key,
    required this.income,
    required this.existingAmounts,
    this.initialRawAmountOverride,
    this.hostContext,
    this.toastHost,
    this.onClose,
    this.onSaveHalf,
    this.form,
  });

  static Future<bool> show({
    required BuildContext context,
    required LocalIncome income,
    required List<LocalIncomeAmount> existingAmounts,
    V3ToastHostState? toastHost,
  }) async {
    final resolvedToastHost = toastHost ?? V3ToastHost.maybeOf(context);
    V3AddSavingDraft? saveHalfDraft;
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Dismiss edit salary',
      builder: (dialogContext) => _buildIncomeModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_edit_salary_scrim_tap',
        sheet: V3EditSalarySheet(
          income: income,
          existingAmounts: existingAmounts,
          hostContext: context,
          toastHost: resolvedToastHost,
          onClose: (changed) => Navigator.of(dialogContext).pop(changed),
          onSaveHalf: (draft) => saveHalfDraft = draft,
        ),
      ),
    );
    final draft = saveHalfDraft;
    if (draft != null && context.mounted) {
      await openAddSaving(
        context,
        tab: V3SavingTab.sip,
        initialDraft: draft,
        toastHost: resolvedToastHost,
      );
    }
    return result == true;
  }

  @override
  ConsumerState<V3EditSalarySheet> createState() => _V3EditSalarySheetState();
}

class _V3EditSalarySheetState extends ConsumerState<V3EditSalarySheet> {
  late final TextEditingController _nameController;
  late final FocusNode _nameFocusNode;
  late final TextEditingController _fromController;
  late final FocusNode _fromFocusNode;
  late final TextEditingController _amountController;
  late final FocusNode _amountFocusNode;

  late final double _initialScheduledAmount;
  late String _category;
  final List<String> _localCustomCategories = <String>[];
  String _customCategoryTyping = '';

  late int _dayOfMonth;
  late IncomeMarkedHow _markedHow;
  late IncomePaidFor _paidFor;
  String? _accountRef;
  String? _initialAccountRef;
  V3IncomeWhose? _whoseOverride;
  DateTime? _customNewAmountFrom;
  DateTime? _customStartsOn;
  late IncomeVisibility _visibility;
  late String _noteDraft;

  bool _whoseExpanded = false;
  bool _visibilityExpanded = false;
  bool _saving = false;

  /// The raise card's `"Yes, save half"` switch (on by default, `486:13026`).
  bool _saveHalf = true;

  @override
  void initState() {
    super.initState();
    final now = ref.homeNow();
    final curMonth = formatIncomeMonthKey(now);
    final currentScheduled = resolveIncomeAmountForMonth(
          income: widget.income,
          month: curMonth,
          amounts: widget.existingAmounts,
        ) ??
        widget.existingAmounts.lastOrNull?.amount ??
        0.0;
    _initialScheduledAmount = currentScheduled;

    _category = normalizeIncomeCategory(
      widget.income.category,
      fallbackKind: IncomeKind.monthly,
    );
    _nameController = TextEditingController(text: widget.income.name);
    _fromController = TextEditingController(text: widget.income.source);
    _amountController = TextEditingController(
      text: widget.initialRawAmountOverride ??
          formatV3IncomeInitialAmount(currentScheduled),
    );

    _nameFocusNode = FocusNode()..addListener(_onFocusChange);
    _fromFocusNode = FocusNode()..addListener(_onFocusChange);
    _amountFocusNode = FocusNode()..addListener(_onFocusChange);

    _dayOfMonth = widget.income.dayOfMonth ?? 1;
    _markedHow = IncomeMarkedHow.fromWire(widget.income.markedHow);
    _paidFor = IncomePaidFor.fromWire(widget.income.paidFor);
    final rawAcc = widget.income.accountRef?.trim();
    _accountRef = (rawAcc != null && rawAcc.isNotEmpty) ? rawAcc : null;
    _initialAccountRef = _accountRef;
    _visibility = IncomeVisibility.fromWire(widget.income.visibility);
    _noteDraft = widget.income.note ?? '';
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocusNode.dispose();
    _fromController.dispose();
    _fromFocusNode.dispose();
    _amountController.dispose();
    _amountFocusNode.dispose();
    super.dispose();
  }

  double get _amount => parseV3IncomeInputAmount(_amountController.text);

  bool get _hasPositiveAmount => moneyAmountInPaise(_amount) > 0;

  bool get _canSave =>
      !_saving && _hasPositiveAmount && isValidIncomeDayOfMonth(_dayOfMonth);

  /// `V3.11c`: the start date this sheet would save.
  String? get _nextStartsOn => _customStartsOn != null
      ? formatIncomeDateKey(incomeCalendarDateUtc(_customStartsOn!))
      : widget.income.startsOn;

  bool get _startChanged => _nextStartsOn != widget.income.startsOn;

  DateTime _effectiveStartsOn(DateTime today) {
    final key = _nextStartsOn;
    if (key != null && isValidIncomeDateKey(key)) {
      return parseIncomeDateKey(key);
    }
    return incomeCalendarDateUtc(today);
  }

  /// `true` when the picked start is on or after the day it stopped.
  bool get _startAfterStop {
    final stopped = widget.income.stoppedOn;
    final next = _nextStartsOn;
    return _startChanged &&
        stopped != null &&
        next != null &&
        isValidIncomeDateKey(stopped) &&
        next.compareTo(stopped) >= 0;
  }

  /// The amount rows before the edit, plus the start row a moved start needs
  /// (as [IncomeController.editMonthlyIncome] writes it).
  List<LocalIncomeAmount> get _baseAmounts {
    final next = _nextStartsOn;
    final startRow = _startChanged && next != null
        ? monthlyIncomeStartRowFor(
            incomeId: widget.income.id,
            startsOn: next,
            amounts: widget.existingAmounts,
          )
        : null;
    return <LocalIncomeAmount>[...widget.existingAmounts, ?startRow];
  }

  LocalIncome get _incomeWithNextStart =>
      widget.income.copyWith(startsOn: Value(_nextStartsOn));

  /// `V3.11c`: which months the new start date changes, and the marks that
  /// would go with them.
  IncomeStartChange _previewStartChange(
    DateTime today,
    Iterable<LocalIncomeReceipt> receipts,
  ) {
    if (!_startChanged || _startAfterStop) return const IncomeStartChange();
    return describeMonthlyIncomeStartChange(
      before: widget.income,
      amountsBefore: widget.existingAmounts,
      after: _incomeWithNextStart.copyWith(dayOfMonth: Value(_dayOfMonth)),
      amountsAfter: _amountsAfter(today),
      receipts: receipts,
    );
  }

  /// The rows the edit would leave (start row and the new amount row).
  List<LocalIncomeAmount> _amountsAfter(DateTime today) {
    final base = _baseAmounts;
    final fromKey = formatIncomeDateKey(_effectiveNewAmountFrom(today));
    final amountsAfter = <LocalIncomeAmount>[...base];
    if (_hasPositiveAmount) {
      LocalIncomeAmount? current;
      for (final row in widget.existingAmounts) {
        if (row.effectiveFrom.compareTo(fromKey) <= 0 &&
            (current == null ||
                row.effectiveFrom.compareTo(current.effectiveFrom) >= 0)) {
          current = row;
        }
      }
      current ??= widget.existingAmounts.lastOrNull;
      if (current == null || !areSameMoneyAmounts(current.amount, _amount)) {
        amountsAfter
          ..removeWhere((r) => r.effectiveFrom == fromKey)
          ..add(
            LocalIncomeAmount(
              incomeId: widget.income.id,
              effectiveFrom: fromKey,
              amount: _amount,
            ),
          );
      }
    }
    return amountsAfter;
  }

  /// `V3.11b`: the calendar months this edit would hide, read from the same
  /// rows [IncomeController.editMonthlyIncome] would write. A new start
  /// date drops the months before it on purpose (`V3.11c`), so the check
  /// reads the income as if it had always started there.
  List<String> _previewHiddenMonths(DateTime today) {
    if (!isValidIncomeDayOfMonth(_dayOfMonth)) return const <String>[];
    if (_startAfterStop) return const <String>[];
    return monthsHiddenByMonthlyIncomeEdit(
      before: _incomeWithNextStart,
      amountsBefore: _baseAmounts,
      after: _incomeWithNextStart.copyWith(dayOfMonth: Value(_dayOfMonth)),
      amountsAfter: _amountsAfter(today),
      throughMonth: shiftIncomeMonthKey(formatIncomeMonthKey(today), 24),
    );
  }

  /// How much the pay goes up (`0` when it does not).
  double get _raise {
    final paise = moneyAmountInPaise(_amount) -
        moneyAmountInPaise(_initialScheduledAmount);
    return paise > 0 ? paiseToRupees(paise) : 0.0;
  }

  bool _showRaiseCard(bool hasGoals) =>
      hasGoals && moneyAmountInPaise(_raise) > 0;

  V3IncomeWhose _initialWhose({
    required String viewerUserId,
    required String partnerUserId,
    required String viewerProfileName,
    required String otherPersonName,
  }) {
    final byViewer = isIncomeEarnedByViewer(
      widget.income,
      currentUserId: viewerUserId,
      partnerUserId: partnerUserId,
      viewerProfileName: viewerProfileName,
      partnerProfileName: otherPersonName,
    );
    return byViewer ? V3IncomeWhose.you : V3IncomeWhose.partner;
  }

  DateTime _defaultNewAmountFrom(DateTime today) {
    return computeDefaultNewAmountFromDate(
      today: today,
      dayOfMonth: _dayOfMonth,
      existingAmounts: widget.existingAmounts,
    );
  }

  DateTime _effectiveNewAmountFrom(DateTime today) {
    if (_customNewAmountFrom != null) {
      return incomeCalendarDateUtc(_customNewAmountFrom!);
    }
    return _defaultNewAmountFrom(today);
  }

  bool _computeHasUnsavedChanges({
    required DateTime today,
    required V3IncomeWhose initialWhose,
  }) {
    final resolvedName = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : _category;
    if (resolvedName != widget.income.name.trim()) return true;
    if (_category.toLowerCase() != widget.income.category.trim().toLowerCase()) {
      return true;
    }
    if (_fromController.text.trim() != widget.income.source.trim()) return true;
    if (!areSameMoneyAmounts(_amount, _initialScheduledAmount)) return true;
    if (_dayOfMonth != (widget.income.dayOfMonth ?? 1)) return true;
    if (_startChanged) return true;
    if (_markedHow != IncomeMarkedHow.fromWire(widget.income.markedHow)) {
      return true;
    }
    if (_accountRef != _initialAccountRef) return true;
    if (_paidFor != IncomePaidFor.fromWire(widget.income.paidFor)) return true;
    if ((_whoseOverride ?? initialWhose) != initialWhose) return true;
    if (_customNewAmountFrom != null &&
        incomeCalendarDateUtc(_customNewAmountFrom!) !=
            _defaultNewAmountFrom(today)) {
      return true;
    }
    if (_visibility != IncomeVisibility.fromWire(widget.income.visibility)) {
      return true;
    }
    if (_noteDraft.trim() != (widget.income.note ?? '').trim()) return true;
    if (_customCategoryTyping.trim().isNotEmpty) return true;
    return false;
  }

  void _closeSheet([bool changed = false, bool saved = false]) {
    final form = widget.form;
    if (form != null) {
      if (saved) {
        form.saved();
      } else {
        form.closeSheet();
      }
      return;
    }
    if (widget.onClose != null) {
      widget.onClose!(changed);
    } else {
      Navigator.of(context).pop(changed);
    }
  }

  void _handleAddCustomCategory(String rawCat) {
    final normalized = normalizeIncomeCategory(
      rawCat,
      fallbackKind: IncomeKind.monthly,
    );
    setState(() {
      if (!_localCustomCategories.any(
        (c) => c.toLowerCase() == normalized.toLowerCase(),
      )) {
        _localCustomCategories.add(normalized);
      }
      _category = normalized;
    });
    unawaited(
      ref.read(customIncomeCategoriesProvider.notifier).addCategory(normalized),
    );
  }

  Future<void> _openDayOfMonthPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showV3DayOfMonthPicker(
      context,
      day: _dayOfMonth,
      today: today,
      allowLastDay: false,
    );
    if (!mounted || picked == null || picked.cleared) return;
    setState(() => _dayOfMonth = picked.day);
  }

  /// `V3.11c`: the same `"Starts on"` picker and shortcuts as the Add sheet.
  Future<void> _openStartsPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final defaultNext = computeNextPaydayOnOrAfterToday(
      today: today,
      dayOfMonth: _dayOfMonth,
    );
    final thisMonthDay = resolveMonthlyPaydayDay(
      year: today.year,
      month: today.month,
      dayOfMonth: _dayOfMonth.clamp(1, 31),
    );
    final thisMonthPayday = DateTime.utc(today.year, today.month, thisMonthDay);
    final picked = await V3IncomeDatePickerSheet.show(
      context: context,
      title: 'Starts on',
      initialDate: _effectiveStartsOn(today),
      today: today,
      shortcuts: <V3IncomeDateShortcut>[
        V3IncomeDateShortcut(
          label:
              'Next payday · ${formatIncomeDayMon(defaultNext, referenceYear: today.year)}',
          date: defaultNext,
        ),
        if (thisMonthPayday != defaultNext)
          V3IncomeDateShortcut(
            label:
                'This month · ${formatIncomeDayMon(thisMonthPayday, referenceYear: today.year)}',
            date: thisMonthPayday,
          ),
      ],
    );
    if (!mounted || picked == null) return;
    setState(() => _customStartsOn = picked);
  }

  List<LocalIncomeReceipt> _receipts() {
    final all = ref.read(activeHomeIncomeReceiptsProvider).value ??
        const <LocalIncomeReceipt>[];
    return <LocalIncomeReceipt>[
      for (final r in all)
        if (r.incomeId == widget.income.id) r,
    ];
  }

  Future<void> _openNewAmountFromPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final defaultNext = _defaultNewAmountFrom(today);
    final minAllowed = computeEarliestNewAmountFromDate(widget.existingAmounts);
    final picked = await V3IncomeDatePickerSheet.show(
      context: context,
      title: 'New amount from',
      initialDate: _effectiveNewAmountFrom(today),
      today: today,
      earliestAllowedDate: minAllowed,
      shortcuts: <V3IncomeDateShortcut>[
        V3IncomeDateShortcut(
          label:
              'Next payday · ${formatIncomeDayMon(defaultNext, referenceYear: today.year)}',
          date: defaultNext,
        ),
      ],
    );
    if (!mounted || picked == null) return;
    setState(() => _customNewAmountFrom = picked);
  }

  Future<void> _openNoteSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await V3IncomeNoteSheet.show(
      context: context,
      initialNote: _noteDraft,
    );
    if (!mounted || result == null) return;
    setState(() => _noteDraft = result);
  }

  Future<void> _handleSaveChanges() async {
    if (!_canSave) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final today = ref.homeNow();
    if (_previewHiddenMonths(today).isNotEmpty) return;
    if (_startAfterStop) return;
    // V3.11c (rule 6): a start date that removes marked months asks first.
    final marks = _previewStartChange(today, _receipts()).receiptsToRemove;
    if (marks.isNotEmpty) {
      final ok = await V3IncomeConfirmSheet.show(
        context: context,
        sheetKey: V3IncomeConfirmSheet.startSheetKey,
        title: 'Change the start date?',
        body: formatIncomeStartMarksConfirmBody(
          marks,
          income: widget.income,
          referenceYear: today.year,
        ),
        confirmLabel: 'Change it',
        keepLabel: 'Keep it',
      );
      if (!ok || !mounted) return;
    }
    final identity = _resolveHouseholdIdentity(ref);
    final initWhose = _initialWhose(
      viewerUserId: identity.viewerUserId,
      partnerUserId: identity.partnerUserId,
      viewerProfileName: identity.viewerProfileName,
      otherPersonName: identity.otherPersonName,
    );
    final selectedWhose = _whoseOverride ?? initWhose;
    final whoUserId = selectedWhose == V3IncomeWhose.partner
        ? identity.partnerUserId
        : identity.viewerUserId;

    final effectiveFromDate = _effectiveNewAmountFrom(today);
    final effectiveFromKey = formatIncomeDateKey(effectiveFromDate);
    final amt = _amount;
    final cleanName = _nameController.text.trim();
    final cleanFrom = _fromController.text.trim();
    final cleanNote = _noteDraft.trim();

    LocalIncomeAmount? currentAtTarget;
    for (final row in widget.existingAmounts) {
      if (row.effectiveFrom.compareTo(effectiveFromKey) <= 0) {
        if (currentAtTarget == null ||
            row.effectiveFrom.compareTo(currentAtTarget.effectiveFrom) >= 0) {
          currentAtTarget = row;
        }
      }
    }
    currentAtTarget ??= widget.existingAmounts.lastOrNull;
    final amountChanged = currentAtTarget == null ||
        !areSameMoneyAmounts(currentAtTarget.amount, amt);

    setState(() => _saving = true);
    try {
      final result =
          await ref.read(incomeControllerProvider).editMonthlyIncome(
                id: widget.income.id,
                name: cleanName.isNotEmpty ? cleanName : _category,
                category: _category,
                source: cleanFrom,
                whoUserId: whoUserId,
                dayOfMonth: _dayOfMonth,
                markedHow: _markedHow,
                visibility: _visibility,
                accountRef: _accountRef,
                clearAccountRef:
                    _accountRef == null && _initialAccountRef != null,
                note: cleanNote.isNotEmpty ? cleanNote : null,
                clearNote: cleanNote.isEmpty && widget.income.note != null,
                amount: amt,
                newAmountFrom: effectiveFromKey,
                paidFor: _paidFor,
                startsOn: _startChanged ? _nextStartsOn : null,
                nowOverride: today,
              );

      if (!mounted) return;
      final toastMsg = amountChanged && widget.form == null
          ? 'From ${formatIncomeDayMon(effectiveFromDate, referenceYear: today.year)}: ₹${formatCoveAmount(amt)} a month'
          : 'Saved changes';
      showV3IncomeToast(
        context: widget.hostContext ?? context,
        toastHost: widget.form?.toastHost ?? widget.toastHost,
        message: toastMsg,
        onUndo: () => unawaited(result.undo()),
      );
      final saveHalfDraft =
          _saveHalf && _showRaiseCard(ref.read(v3HasSavingsGoalsProvider))
              ? buildRaiseSaveHalfSipDraft(
                  raise: _raise,
                  startsOn: effectiveFromDate,
                )
              : null;
      _closeSheet(true, true);
      if (saveHalfDraft != null) {
        final host = widget.hostContext;
        if (widget.onSaveHalf != null) {
          widget.onSaveHalf!(saveHalfDraft);
        } else if (host != null && host.mounted) {
          unawaited(
            openAddSaving(
              host,
              tab: V3SavingTab.sip,
              initialDraft: saveHalfDraft,
              toastHost: widget.toastHost,
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _handleStopSalary() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final confirmed = await V3StopSalaryConfirmSheet.show(context);
    if (!confirmed || !mounted) return;

    final today = ref.homeNow();
    final stopDate = computeDefaultStopSalaryDate(
      income: widget.income,
      today: today,
    );

    setState(() => _saving = true);
    try {
      final result = await ref.read(incomeControllerProvider).stopIncome(
            id: widget.income.id,
            stoppedOn: formatIncomeDateKey(stopDate),
            nowOverride: today,
          );
      if (!mounted) return;
      final monthName = fullSpendMonthName(stopDate.month);
      showV3IncomeToast(
        context: widget.hostContext ?? context,
        toastHost: widget.toastHost,
        message: 'Salary stopped from $monthName',
        onUndo: () => unawaited(result.undo()),
      );
      _closeSheet(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// `V3.11c` (finding 20): deletes the monthly income and all its records
  /// after a rule-6 confirm, with a `3.2 s` Undo toast.
  Future<void> _handleDeleteSalary() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final noun = incomeDeleteNoun(widget.income);
    final confirmed = await V3IncomeConfirmSheet.show(
      context: context,
      sheetKey: V3IncomeConfirmSheet.deleteSheetKey,
      title: 'Delete this $noun?',
      body: formatDeleteMonthlyIncomeBody(widget.income),
      confirmLabel: 'Delete',
      keepLabel: 'Cancel',
    );
    if (!confirmed || !mounted) return;

    final today = ref.homeNow();
    setState(() => _saving = true);
    try {
      final result =
          await ref.read(incomeControllerProvider).deleteMonthlyIncome(
                id: widget.income.id,
                nowOverride: today,
              );
      if (!mounted) return;
      showV3IncomeToast(
        context: widget.hostContext ?? context,
        toastHost: widget.toastHost,
        message: '${widget.income.name} deleted',
        onUndo: () => unawaited(result.undo()),
      );
      _closeSheet(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(homeClockNowProvider);
    final identity = _resolveHouseholdIdentity(ref);
    final initWhose = _initialWhose(
      viewerUserId: identity.viewerUserId,
      partnerUserId: identity.partnerUserId,
      viewerProfileName: identity.viewerProfileName,
      otherPersonName: identity.otherPersonName,
    );
    final effectiveWhose = _whoseOverride ?? initWhose;
    final whoseDisplay = effectiveWhose == V3IncomeWhose.partner
        ? identity.otherPersonName
        : 'You';
    final visibilityDisplay = _visibility == IncomeVisibility.total
        ? 'Only the total'
        : 'The amount';
    // V3.11c: the line under "Starts" (only once the start is changed).
    String? startLine;
    if (_startChanged) {
      final stopped = widget.income.stoppedOn;
      if (_startAfterStop && stopped != null) {
        startLine = formatIncomeStartAfterStopLine(
          stoppedOn: stopped,
          referenceYear: today.year,
        );
      } else {
        ref.watch(activeHomeIncomeReceiptsProvider);
        startLine = formatIncomeStartChangeLine(
          _previewStartChange(today, _receipts()),
          referenceYear: today.year,
        );
      }
    }

    final providerCategories = ref.watch(v3IncomeCategoriesProvider);
    final categories = buildIncomeCategoryList(
      customCategories: <String>[
        ...providerCategories,
        ..._localCustomCategories,
        _category,
      ],
    );

    final defaultNextPayday = _defaultNewAmountFrom(today);
    final effectiveNewFrom = _effectiveNewAmountFrom(today);
    final pastMonthsLine = formatEditSalaryPastMonthsLine(
      income: widget.income,
      existingAmounts: widget.existingAmounts,
      newAmountFrom: effectiveNewFrom,
      today: today,
    );
    final hasUnsavedChanges = _computeHasUnsavedChanges(
      today: today,
      initialWhose: initWhose,
    );
    final hiddenLine = formatIncomeEditHiddenLine(
      hiddenMonths: _previewHiddenMonths(today),
      income: _incomeWithNextStart,
      dayOfMonth: _dayOfMonth,
      referenceYear: today.year,
    );

    final embedded = widget.form;
    final canSave = _canSave && hiddenLine == null && !_startAfterStop;
    if (embedded != null) {
      embedded.isChanged = () => hasUnsavedChanges;
      embedded.setSave(canSave ? _handleSaveChanges : null);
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
              'Edit salary',
              key: V3EditSalarySheet.titleKey,
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.sheetTopPadding),
        ],
        Text(
          // V3.14d: change 27's line under the Cancel · Edit salary · Save
          // bar (the frame 692:14232 still has the older line).
          embedded != null
              ? 'Changes count from today. Past months stay.'
              : 'A raise or a new job? Change it here.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.xl),
        V3IncomeUnderlineTextField(
          fieldKey: V3EditSalarySheet.nameInputKey,
          capsLabel: 'NAME',
          semanticLabel: 'Income name',
          hintText: _category,
          controller: _nameController,
          focusNode: _nameFocusNode,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: V3Space.md),
        V3IncomeCategoryChips(
          categories: categories,
          selectedCategory: _category,
          onSelectCategory: (cat) => setState(() => _category = cat),
          onAddCustomCategory: _handleAddCustomCategory,
          onCustomDraftChanged: (draft) {
            if (_customCategoryTyping != draft) {
              setState(() => _customCategoryTyping = draft);
            }
          },
        ),
        const SizedBox(height: V3Space.md),
        V3IncomeUnderlineTextField(
          fieldKey: V3EditSalarySheet.fromInputKey,
          capsLabel: 'FROM',
          semanticLabel: 'From',
          hintText: 'Employer',
          controller: _fromController,
          focusNode: _fromFocusNode,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: V3Space.xl),
        V3IncomeAmountField(
          fieldKey: V3EditSalarySheet.amountInputKey,
          capsLabel: 'EVERY MONTH',
          semanticLabel: 'Every month amount',
          controller: _amountController,
          focusNode: _amountFocusNode,
          largeFigure: false,
          onChanged: (_) => setState(() {}),
        ),
        // Goals are read only once the pay goes up.
        if (moneyAmountInPaise(_raise) > 0 &&
            _showRaiseCard(ref.watch(v3HasSavingsGoalsProvider))) ...[
          const SizedBox(height: V3Space.md),
          V3IncomeRaiseCard(
            raise: _raise,
            startsOn: _effectiveNewAmountFrom(today),
            referenceYear: today.year,
            saveHalf: _saveHalf,
            onToggle: () => setState(() => _saveHalf = !_saveHalf),
          ),
        ],
        const SizedBox(height: V3Space.sm),
        V3IncomeActionRow(
          rowKey: V3EditSalarySheet.comesInOnRowKey,
          label: 'Comes in on',
          valueText: formatIncomeComesInOnLabel(_dayOfMonth),
          onTap: () => _openDayOfMonthPicker(today),
        ),
        if (hiddenLine != null) ...[
          const SizedBox(height: V3Space.xs),
          // NO-FRAME: Edit salary, the line that says an edit would hide a
          // month (V3.11b, PROPOSED wording for Ancy). Save stays off.
          V3InlineMonoText(
            key: V3EditSalarySheet.hiddenMonthsLineKey,
            text: hiddenLine,
            proseStyle: V3Text.small.copyWith(color: V3Colors.burnt),
            monoStyle: V3Text.monoSmall.copyWith(color: V3Colors.burnt),
          ),
        ],
        const SizedBox(height: V3Space.md),
        V3IncomePaidForRow(
          value: _paidFor,
          payday: computeNextPaydayOnOrAfterToday(
            today: today,
            dayOfMonth: _dayOfMonth,
          ),
          onChanged: (v) => setState(() => _paidFor = v),
        ),
        const SizedBox(height: V3Space.md),
        Text(
          'HOW IT’S MARKED',
          style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: 0.0,
          children: [
            V3Chip(
              key: V3EditSalarySheet.markedAutoChipKey,
              label: 'Auto, on the day',
              selected: _markedHow == IncomeMarkedHow.auto,
              onSelected: (_) =>
                  setState(() => _markedHow = IncomeMarkedHow.auto),
            ),
            V3Chip(
              key: V3EditSalarySheet.markedManualChipKey,
              label: 'I’ll tick it',
              selected: _markedHow == IncomeMarkedHow.manual,
              onSelected: (_) =>
                  setState(() => _markedHow = IncomeMarkedHow.manual),
            ),
          ],
        ),
        const SizedBox(height: V3Space.md),
        V3AccountChips(
          key: V3EditSalarySheet.accountChipsKey,
          place: AccountChipPlace.income,
          selectedAccountId: _accountRef,
          toastHost: widget.toastHost,
          onSelected: (nextAccountId) {
            setState(() => _accountRef = nextAccountId);
          },
        ),
        if (_accountRef != null && widget.initialRawAmountOverride == null)
          Builder(
            builder: (rowContext) {
              final acc = ref.watch(v3RawAccountByIdProvider(_accountRef!));
              if (acc == null) return const SizedBox.shrink();
              final accLabel = formatAccountDisplayLabel(
                nickname: acc.nickname,
                last4: acc.last4,
              );
              return Padding(
                padding: const EdgeInsets.only(top: V3Space.gridGap),
                child: V3IncomeActionRow(
                  rowKey: V3EditSalarySheet.openLinkedAccountRowKey,
                  label: 'Goes into',
                  valueText: accLabel,
                  showTopBorder: true,
                  onTap: () {
                    final rootContext =
                        widget.hostContext ?? Navigator.of(rowContext).context;
                    final targetId = acc.id;
                    if (widget.form != null) {
                      widget.form!.closeSheet();
                    } else if (widget.onClose != null) {
                      widget.onClose!(false);
                    } else if (Navigator.of(rowContext).canPop()) {
                      Navigator.of(rowContext).pop(false);
                    }
                    if (rootContext.mounted) {
                      unawaited(
                        openAccountPage(
                          rootContext,
                          targetId,
                          fallbackKind: AccountKind.bank,
                          fallbackAccount: acc,
                        ),
                      );
                    }
                  },
                ),
              );
            },
          ),
        const SizedBox(height: V3Space.gridGap),
        V3IncomeActionRow(
          rowKey: V3EditSalarySheet.whoseRowKey,
          label: 'Whose',
          valueText: whoseDisplay,
          showTopBorder: true,
          expanded: _whoseExpanded,
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            setState(() => _whoseExpanded = !_whoseExpanded);
          },
        ),
        if (_whoseExpanded)
          Padding(
            padding: const EdgeInsets.only(bottom: V3Space.gridGap),
            child: Wrap(
              spacing: V3Space.sm,
              runSpacing: 0.0,
              children: [
                V3Chip(
                  key: V3EditSalarySheet.whoseChipKey(V3IncomeWhose.you),
                  label: 'You',
                  selected: effectiveWhose == V3IncomeWhose.you,
                  onSelected: (_) => setState(() {
                    _whoseOverride = V3IncomeWhose.you;
                    _whoseExpanded = false;
                  }),
                ),
                V3Chip(
                  key: V3EditSalarySheet.whoseChipKey(V3IncomeWhose.partner),
                  label: identity.otherPersonName,
                  selected: effectiveWhose == V3IncomeWhose.partner,
                  onSelected: (_) => setState(() {
                    _whoseOverride = V3IncomeWhose.partner;
                    _whoseExpanded = false;
                  }),
                ),
              ],
            ),
          ),
        V3IncomeActionRow(
          rowKey: V3EditSalarySheet.startsRowKey,
          label: 'Starts',
          valueText: formatIncomeShortWeekdayDate(
            _effectiveStartsOn(today),
            referenceYear: today.year,
          ),
          showTopBorder: true,
          onTap: () => _openStartsPicker(today),
        ),
        if (startLine != null)
          Padding(
            padding: const EdgeInsets.only(bottom: V3Space.gridGap),
            // NO-FRAME: Edit salary, the line under "Starts" that says which
            // months a new start date changes (V3.11c, PROPOSED wording for
            // Ancy). Burnt when the start is after the stop (Save off).
            child: V3InlineMonoText(
              key: V3EditSalarySheet.startChangeLineKey,
              text: startLine,
              proseStyle: V3Text.small.copyWith(
                color: _startAfterStop ? V3Colors.burnt : V3Colors.graphite,
              ),
              monoStyle: V3Text.monoSmall.copyWith(
                color: _startAfterStop ? V3Colors.burnt : V3Colors.graphite,
              ),
            ),
          ),
        V3IncomeActionRow(
          rowKey: V3EditSalarySheet.newAmountFromRowKey,
          label: 'New amount from',
          valueText: formatIncomeNewAmountFromLabel(
            selectedDate: effectiveNewFrom,
            defaultNextPayday: defaultNextPayday,
            referenceYear: today.year,
          ),
          showTopBorder: true,
          onTap: () => _openNewAmountFromPicker(today),
        ),
        V3IncomeActionRow(
          rowKey: V3EditSalarySheet.visibilityRowKey,
          label: '${identity.otherPersonName} sees',
          valueText: visibilityDisplay,
          showTopBorder: true,
          expanded: _visibilityExpanded,
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            setState(() => _visibilityExpanded = !_visibilityExpanded);
          },
        ),
        if (_visibilityExpanded)
          Padding(
            padding: const EdgeInsets.only(bottom: V3Space.gridGap),
            child: Wrap(
              spacing: V3Space.sm,
              runSpacing: 0.0,
              children: [
                V3Chip(
                  key: V3EditSalarySheet.visibilityChipKey(
                    IncomeVisibility.amount,
                  ),
                  label: 'The amount',
                  selected: _visibility == IncomeVisibility.amount,
                  onSelected: (_) => setState(() {
                    _visibility = IncomeVisibility.amount;
                    _visibilityExpanded = false;
                  }),
                ),
                V3Chip(
                  key: V3EditSalarySheet.visibilityChipKey(
                    IncomeVisibility.total,
                  ),
                  label: 'Only the total',
                  selected: _visibility == IncomeVisibility.total,
                  onSelected: (_) => setState(() {
                    _visibility = IncomeVisibility.total;
                    _visibilityExpanded = false;
                  }),
                ),
              ],
            ),
          ),
        const SizedBox(height: V3Space.navPadding),
        V3InlineMonoText(
          key: V3EditSalarySheet.pastMonthsLineKey,
          text: pastMonthsLine,
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
        const SizedBox(height: V3Space.pickerSectionTop),
        Text(
          'OPTIONAL',
          style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.xxs),
        V3IncomeActionRow(
          rowKey: V3EditSalarySheet.noteRowKey,
          label: 'Note',
          valueText: _noteDraft.trim().isNotEmpty ? _noteDraft.trim() : 'Add',
          isPlaceholder: _noteDraft.trim().isEmpty,
          onTap: _openNoteSheet,
        ),
        const SizedBox(height: V3Space.xl),
        if (embedded == null) ...[
          V3Button.primary(
            key: V3EditSalarySheet.saveButtonKey,
            label: 'Save changes',
            expand: true,
            onPressed: canSave ? _handleSaveChanges : null,
          ),
          const SizedBox(height: V3Space.sm),
        ],
        V3IncomeDangerTextButton(
          buttonKey: V3EditSalarySheet.stopButtonKey,
          label: 'Stop this salary',
          onPressed: _saving ? null : _handleStopSalary,
        ),
        // V3.11c (finding 20): styled like the one-time sheet's delete.
        V3DeleteLink(
          buttonKey: V3EditSalarySheet.deleteButtonKey,
          label: 'Delete this ${incomeDeleteNoun(widget.income)}',
          onPressed: _saving ? null : _handleDeleteSalary,
        ),
      ],
    );

    if (embedded != null) {
      return KeyedSubtree(
        key: V3EditSalarySheet.sheetKey,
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

    return V3IncomeSheetShell(
      key: V3EditSalarySheet.sheetKey,
      hasUnsavedInput: hasUnsavedChanges,
      onCloseConfirmed: () => _closeSheet(false),
      child: column,
    );
  }
}

// =============================================================================
// 3. EDIT A ONE-TIME INCOME SHEET (`V3.3c` items 2, 4, 5)
// =============================================================================

/// Edit one-time income bottom sheet (`V3.3c` item 4; Figma `486:13195` &
/// `wave1.js:386-404`):
///
/// - Top-right `"<OWNER> · <D MON>"` uppercase caption (`"YOU · 21 OCT"`).
/// - Title: real `income.name` (`"Logo for Ria’s café"`).
/// - Subtitle: `"Freelance from Ria’s café. Change it, or delete it if it didn’t come in."`
///   built from real `category` + `source`.
/// - Fields: `AMOUNT`, `Came in on`, and `"GOES INTO"` ([V3AccountChips] with
///   bank accounts and `"+ Add account"`, written to `accountRef`, `V3.5d` item 5).
/// - Buttons: `"Save changes"` (`V3Button.primary`) and `"Delete this income"`
///   (writes `LocalDeletedTombstones` via `IncomeController.deleteOneTimeIncome`
///   with `3.2 s` `Undo` toast).
class V3EditOneTimeIncomeSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> putAsideGoalChipKey =
      ValueKey<String>('v3_edit_one_time_put_aside_goal');
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_edit_one_time_income_sheet');
  static const ValueKey<String> topMetaKey =
      ValueKey<String>('v3_edit_one_time_top_meta');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_edit_one_time_title');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_edit_one_time_subtitle');
  static const ValueKey<String> amountInputKey =
      ValueKey<String>('v3_edit_one_time_amount_input');
  static const ValueKey<String> cameInOnRowKey =
      ValueKey<String>('v3_edit_one_time_came_in_on_row');
  static const ValueKey<String> accountChipsKey =
      ValueKey<String>('v3_edit_one_time_account_chips');
  static const ValueKey<String> openLinkedAccountRowKey =
      ValueKey<String>('v3_edit_one_time_open_linked_account_row');
  static const ValueKey<String> saveButtonKey =
      ValueKey<String>('v3_edit_one_time_save_button');
  static const ValueKey<String> deleteButtonKey =
      ValueKey<String>('v3_edit_one_time_delete_button');

  final LocalIncome income;
  final List<LocalIncomeAmount> existingAmounts;
  final BuildContext? hostContext;
  final V3ToastHostState? toastHost;
  final ValueChanged<bool>? onClose;

  /// Set when Edit income lives inside the income's item sheet (V3.14d).
  final V3ItemForm? form;

  const V3EditOneTimeIncomeSheet({
    super.key,
    required this.income,
    required this.existingAmounts,
    this.hostContext,
    this.toastHost,
    this.onClose,
    this.form,
  });

  static Future<bool> show({
    required BuildContext context,
    required LocalIncome income,
    required List<LocalIncomeAmount> existingAmounts,
    V3ToastHostState? toastHost,
  }) async {
    final resolvedToastHost = toastHost ?? V3ToastHost.maybeOf(context);
    final result = await V3Sheet.show<bool>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Dismiss edit one-time income',
      builder: (dialogContext) => _buildIncomeModalBackdrop(
        dialogContext: dialogContext,
        scrimKeyName: 'v3_edit_one_time_scrim_tap',
        sheet: V3EditOneTimeIncomeSheet(
          income: income,
          existingAmounts: existingAmounts,
          hostContext: context,
          toastHost: resolvedToastHost,
          onClose: (changed) => Navigator.of(dialogContext).pop(changed),
        ),
      ),
    );
    return result == true;
  }

  @override
  ConsumerState<V3EditOneTimeIncomeSheet> createState() =>
      _V3EditOneTimeIncomeSheetState();
}

class _V3EditOneTimeIncomeSheetState
    extends ConsumerState<V3EditOneTimeIncomeSheet> {
  late final double _initialAmount;
  late final DateTime _initialDate;
  String? _accountRef;
  String? _initialAccountRef;
  late final TextEditingController _amountController;
  late final FocusNode _amountFocusNode;
  late DateTime _selectedDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final now = ref.homeNow();
    _initialAmount = widget.existingAmounts.lastOrNull?.amount ?? 0.0;
    final rawReceived = widget.income.receivedOn;
    _initialDate = (rawReceived != null && isValidIncomeDateKey(rawReceived))
        ? parseIncomeDateKey(rawReceived)
        : incomeCalendarDateUtc(now);
    _selectedDate = _initialDate;
    final rawAcc = widget.income.accountRef?.trim();
    _accountRef = (rawAcc != null && rawAcc.isNotEmpty) ? rawAcc : null;
    _initialAccountRef = _accountRef;

    _amountController = TextEditingController(
      text: formatV3IncomeInitialAmount(_initialAmount),
    );
    _amountFocusNode = FocusNode()
      ..addListener(() {
        if (mounted) setState(() {});
      });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _amountFocusNode.dispose();
    super.dispose();
  }

  double get _amount => parseV3IncomeInputAmount(_amountController.text);

  bool get _hasPositiveAmount => moneyAmountInPaise(_amount) > 0;

  bool get _canSave => !_saving && _hasPositiveAmount;

  bool get _hasUnsavedChanges {
    if (!areSameMoneyAmounts(_amount, _initialAmount)) return true;
    if (incomeCalendarDateUtc(_selectedDate) !=
        incomeCalendarDateUtc(_initialDate)) {
      return true;
    }
    if (_accountRef != _initialAccountRef) return true;
    return false;
  }

  void _closeSheet([bool changed = false, bool saved = false]) {
    final form = widget.form;
    if (form != null) {
      if (saved) {
        form.saved();
      } else {
        form.closeSheet();
      }
      return;
    }
    if (widget.onClose != null) {
      widget.onClose!(changed);
    } else {
      Navigator.of(context).pop(changed);
    }
  }

  Future<void> _openCameInOnPicker(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final cleanToday = incomeCalendarDateUtc(today);
    final yesterday = DateTime.utc(
      cleanToday.year,
      cleanToday.month,
      cleanToday.day - 1,
    );
    final picked = await V3IncomeDatePickerSheet.show(
      context: context,
      title: 'Came in on',
      initialDate: _selectedDate,
      today: today,
      shortcuts: <V3IncomeDateShortcut>[
        V3IncomeDateShortcut(label: 'Today', date: cleanToday),
        V3IncomeDateShortcut(label: 'Yesterday', date: yesterday),
      ],
    );
    if (!mounted || picked == null) return;
    setState(() => _selectedDate = incomeCalendarDateUtc(picked));
  }

  Future<void> _handleSaveChanges() async {
    if (!_canSave) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final today = ref.homeNow();
    final amt = _amount;
    final dateKey = formatIncomeDateKey(_selectedDate);

    setState(() => _saving = true);
    try {
      final result =
          await ref.read(incomeControllerProvider).editOneTimeIncome(
                id: widget.income.id,
                amount: amt,
                receivedOn: dateKey,
                accountRef: _accountRef,
                clearAccountRef:
                    _accountRef == null && _initialAccountRef != null,
                nowOverride: today,
              );
      if (!mounted) return;
      showV3IncomeToast(
        context: widget.hostContext ?? context,
        toastHost: widget.form?.toastHost ?? widget.toastHost,
        message: 'Saved changes',
        onUndo: () => unawaited(result.undo()),
      );
      _closeSheet(true, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _handleDeleteIncome() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    // V3.14b: asks once (NO-FRAME confirm, PROPOSED 2).
    final confirmed = await V3DeleteConfirm.ask(
      context,
      kind: V3DeleteKind.income,
      name: widget.income.name,
    );
    if (!confirmed || !mounted) return;

    final today = ref.homeNow();
    setState(() => _saving = true);
    try {
      final result =
          await ref.read(incomeControllerProvider).deleteOneTimeIncome(
                id: widget.income.id,
                nowOverride: today,
              );
      if (!mounted) return;
      showV3IncomeToast(
        context: widget.hostContext ?? context,
        toastHost: widget.toastHost,
        message: '${widget.income.name} deleted',
        onUndo: () => unawaited(result.undo()),
      );
      _closeSheet(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(homeClockNowProvider);
    final identity = _resolveHouseholdIdentity(ref);
    final byViewer = isIncomeEarnedByViewer(
      widget.income,
      currentUserId: identity.viewerUserId,
      partnerUserId: identity.partnerUserId,
      viewerProfileName: identity.viewerProfileName,
      partnerProfileName: identity.otherPersonName,
    );
    final ownerLabel = byViewer ? 'You' : identity.otherPersonName;
    final topMeta = formatEditOneTimeTopRightMeta(
      ownerLabel: ownerLabel,
      receivedDate: _selectedDate,
      referenceYear: today.year,
    );
    final subtitle = formatEditOneTimeSubtitle(
      category: widget.income.category,
      source: widget.income.source,
    );
    final dateLabel = formatIncomeDayMon(
      _selectedDate,
      referenceYear: today.year,
    );
    final goalRef = widget.income.goalRef;
    MoneyGoalSummary? putAsideGoal;
    if (goalRef != null) {
      for (final g in ref.watch(v3SavingsGoalsProvider)) {
        if (g.id == goalRef) putAsideGoal = g;
      }
    }

    final embedded = widget.form;
    if (embedded != null) {
      embedded.isChanged = () => _hasUnsavedChanges;
      embedded.setSave(_canSave ? _handleSaveChanges : null);
    }

    // No-op wrapper: keeps the pre-V3.14d indent of these rows.
    final column = KeyedSubtree(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: V3Space.xs),
          Semantics(
            header: true,
            child: Text(
              widget.income.name,
              key: V3EditOneTimeIncomeSheet.titleKey,
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.sheetTopPadding),
          Text(
            subtitle,
            key: V3EditOneTimeIncomeSheet.subtitleKey,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xl),
          V3IncomeAmountField(
            fieldKey: V3EditOneTimeIncomeSheet.amountInputKey,
            capsLabel: 'AMOUNT',
            semanticLabel: 'Amount',
            controller: _amountController,
            focusNode: _amountFocusNode,
            largeFigure: false,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: V3Space.sm),
          V3IncomeActionRow(
            rowKey: V3EditOneTimeIncomeSheet.cameInOnRowKey,
            label: 'Came in on',
            valueText: dateLabel,
            monoOnlyValue: true,
            onTap: () => _openCameInOnPicker(today),
          ),
          const SizedBox(height: V3Space.md),
          V3AccountChips(
            key: V3EditOneTimeIncomeSheet.accountChipsKey,
            place: AccountChipPlace.income,
            selectedAccountId: _accountRef,
            toastHost: widget.toastHost,
            onSelected: (nextAccountId) {
              setState(() => _accountRef = nextAccountId);
            },
          ),
          if (_accountRef != null)
            Builder(
              builder: (rowContext) {
                final acc = ref.watch(v3RawAccountByIdProvider(_accountRef!));
                if (acc == null) return const SizedBox.shrink();
                final accLabel = formatAccountDisplayLabel(
                  nickname: acc.nickname,
                  last4: acc.last4,
                );
                return Padding(
                  padding: const EdgeInsets.only(top: V3Space.gridGap),
                  child: V3IncomeActionRow(
                    rowKey: V3EditOneTimeIncomeSheet.openLinkedAccountRowKey,
                    label: 'Goes into',
                    valueText: accLabel,
                    showTopBorder: true,
                    onTap: () {
                      final rootContext =
                          widget.hostContext ?? Navigator.of(rowContext).context;
                      final targetId = acc.id;
                      if (widget.form != null) {
                        widget.form!.closeSheet();
                      } else if (widget.onClose != null) {
                        widget.onClose!(false);
                      } else if (Navigator.of(rowContext).canPop()) {
                        Navigator.of(rowContext).pop(false);
                      }
                      if (rootContext.mounted) {
                        unawaited(
                          openAccountPage(
                            rootContext,
                            targetId,
                            fallbackKind: AccountKind.bank,
                            fallbackAccount: acc,
                          ),
                        );
                      }
                    },
                  ),
                );
              },
            ),
          // `V3.6i`: the goal this income put some aside for stays visible
          // (read only; the one-time saving it wrote is edited in Savings).
          if (putAsideGoal != null) ...[
            const SizedBox(height: V3Space.pickerSectionTop),
            Text(
              'PUT SOME ASIDE? · OPTIONAL',
              style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.xs),
            Wrap(
              children: [
                V3Chip(
                  key: V3EditOneTimeIncomeSheet.putAsideGoalChipKey,
                  label: putAsideGoal.name,
                  selected: true,
                  onSelected: (_) {},
                ),
              ],
            ),
          ],
          const SizedBox(height: V3Space.xl),
          if (embedded == null) ...[
            V3Button.primary(
              key: V3EditOneTimeIncomeSheet.saveButtonKey,
              label: 'Save changes',
              expand: true,
              onPressed: _canSave ? _handleSaveChanges : null,
            ),
            const SizedBox(height: V3Space.sm),
          ],
          V3DeleteLink(
            buttonKey: V3EditOneTimeIncomeSheet.deleteButtonKey,
            label: 'Delete this income',
            onPressed: _saving ? null : _handleDeleteIncome,
          ),
        ],
      ),
    );

    if (embedded != null) {
      return KeyedSubtree(
        key: V3EditOneTimeIncomeSheet.sheetKey,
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

    return V3IncomeSheetShell(
      key: V3EditOneTimeIncomeSheet.sheetKey,
      topTrailing: Text(
        topMeta,
        key: V3EditOneTimeIncomeSheet.topMetaKey,
        style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
      ),
      hasUnsavedInput: _hasUnsavedChanges,
      onCloseConfirmed: () => _closeSheet(false),
      child: column,
    );
  }
}

// =============================================================================
// RAISE CARD (`V3.6i`; Figma `486:13026`, `wave1.js:430-438`)
// =============================================================================

/// Half of a raise, in whole rupees (`₹20K` raise -> `₹10K`).
double raiseSaveHalfAmount(double raise) =>
    moneyAmountInPaise(raise) <= 0 ? 0.0 : (raise / 2).roundToDouble();

/// `"Your pay goes up ₹20K"`.
String formatRaiseCardTitle(double raise) =>
    'Your pay goes up ${formatCoveCurrency(raise, '₹', compact: true)}';

/// `"Put half, ₹10K, into a SIP from 1 Nov? You won’t miss what you never had."`.
String formatRaiseCardBody({
  required double raise,
  required DateTime startsOn,
  required int referenceYear,
}) {
  final half = formatCoveCurrency(
    raiseSaveHalfAmount(raise),
    '₹',
    compact: true,
  );
  final from = formatIncomeDayMon(startsOn, referenceYear: referenceYear);
  return 'Put half, $half, into a SIP from $from? '
      'You won’t miss what you never had.';
}

/// The SIP sheet draft for `"Yes, save half"`: half the raise, starting on
/// the day the new amount starts and due on that day of the month.
V3AddSavingDraft buildRaiseSaveHalfSipDraft({
  required double raise,
  required DateTime startsOn,
}) {
  final day = startsOn.day;
  return V3AddSavingDraft(
    rawAmount: raiseSaveHalfAmount(raise).round().toString(),
    dueDay: day <= 28 ? day : kDefaultSipDueDay,
    startsOn: formatIncomeDateKey(startsOn),
  );
}

/// The white raise card on Edit salary (`486:13026`).
class V3IncomeRaiseCard extends StatelessWidget {
  final double raise;
  final DateTime startsOn;
  final int referenceYear;
  final bool saveHalf;
  final VoidCallback onToggle;

  const V3IncomeRaiseCard({
    super.key,
    required this.raise,
    required this.startsOn,
    required this.referenceYear,
    required this.saveHalf,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final label = saveHalf ? 'Yes, save half' : 'Not this time';
    return DecoratedBox(
      key: V3EditSalarySheet.raiseCardKey,
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          V3Space.md,
          V3Space.md,
          V3Space.md,
          V3Space.xs,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            V3InlineMonoText(
              key: V3EditSalarySheet.raiseTitleKey,
              text: formatRaiseCardTitle(raise),
              proseStyle: V3Text.cardTitle.copyWith(color: V3Colors.ink),
              monoStyle: V3Text.monoRow.copyWith(color: V3Colors.ink),
            ),
            const SizedBox(height: V3Space.xxs),
            V3InlineMonoText(
              key: V3EditSalarySheet.raiseBodyKey,
              text: formatRaiseCardBody(
                raise: raise,
                startsOn: startsOn,
                referenceYear: referenceYear,
              ),
              proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
            Semantics(
              toggled: saveHalf,
              button: true,
              label: label,
              excludeSemantics: true,
              onTap: onToggle,
              child: InkWell(
                key: V3EditSalarySheet.raiseToggleKey,
                onTap: onToggle,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: V3Size.minTapTarget,
                  ),
                  child: Row(
                    children: [
                      _V3RaiseSwitch(on: saveHalf),
                      const SizedBox(width: V3Space.sm),
                      Flexible(
                        child: Text(
                          label,
                          style: V3Text.pill.copyWith(color: V3Colors.ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The small green switch on the raise card (`486:13026`): a 42×24 pill, good
/// green with a white knob on the right when on, a line outline when off.
class _V3RaiseSwitch extends StatelessWidget {
  final bool on;

  const _V3RaiseSwitch({required this.on});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 24,
      padding: const EdgeInsets.all(3),
      decoration: ShapeDecoration(
        color: on ? V3Colors.good : V3Colors.paper,
        shape: CoveShape.border(
          V3Radius.pill,
          side: on
              ? BorderSide.none
              : const BorderSide(color: V3Colors.midMark),
          smoothing: 0,
        ),
      ),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: on ? V3Colors.paper : V3Colors.midMark,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// `"PAID FOR"` row on the Add and Edit income sheets for a monthly income
/// (`V3.10c`): two chips and a helper line that follows the pay day and the
/// choice. Read by a screen reader as one control that switches the choice.
///
/// NO-FRAME: "Paid for" row on the income sheet, built from the
/// `HOW IT'S MARKED` chip pattern. Wording ("Paid for", "The same month",
/// "The month after", "Pay day 28 Nov, paid for December.") for Ancy.
class V3IncomePaidForRow extends StatelessWidget {
  static const ValueKey<String> rowKey =
      ValueKey<String>('v3_income_paid_for_row');
  static const ValueKey<String> sameMonthChipKey =
      ValueKey<String>('v3_income_paid_for_same_month');
  static const ValueKey<String> nextMonthChipKey =
      ValueKey<String>('v3_income_paid_for_next_month');
  static const ValueKey<String> helperLineKey =
      ValueKey<String>('v3_income_paid_for_helper');

  final IncomePaidFor value;

  /// The next pay day the helper line describes.
  final DateTime payday;
  final ValueChanged<IncomePaidFor> onChanged;

  const V3IncomePaidForRow({
    super.key,
    required this.value,
    required this.payday,
    required this.onChanged,
  });

  static String labelFor(IncomePaidFor v) =>
      v == IncomePaidFor.nextMonth ? 'The month after' : 'The same month';

  @override
  Widget build(BuildContext context) {
    final helper = formatPaidForHelperLine(payday: payday, paidFor: value);
    return Semantics(
      key: rowKey,
      container: true,
      button: true,
      label: 'Paid for',
      value: '${labelFor(value)}. $helper',
      hint: 'Switch to ${labelFor(value.other).toLowerCase()}',
      onTap: () => onChanged(value.other),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PAID FOR',
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xs),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: 0.0,
            children: [
              V3Chip(
                key: sameMonthChipKey,
                label: labelFor(IncomePaidFor.sameMonth),
                selected: value == IncomePaidFor.sameMonth,
                onSelected: (_) => onChanged(IncomePaidFor.sameMonth),
              ),
              V3Chip(
                key: nextMonthChipKey,
                label: labelFor(IncomePaidFor.nextMonth),
                selected: value == IncomePaidFor.nextMonth,
                onSelected: (_) => onChanged(IncomePaidFor.nextMonth),
              ),
            ],
          ),
          V3InlineMonoText(
            key: helperLineKey,
            text: helper,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ],
      ),
    );
  }
}
