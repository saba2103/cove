import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../accounts/v3_accounts.dart';
import '../charts/v3_charts.dart';
import '../income/v3_income_page.dart';
import '../shell/v3_nav.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';

/// Debug-only launcher and route guard for [V3GalleryScreen].
///
/// Unreachable in release builds: [pushIfDebug] is a no-op returning `false`
/// whenever [isDebugOverride] (`kDebugMode` by default) is `false`.
abstract final class V3DebugGallery {
  static const String routeName = '/debug/v3-gallery';

  /// Pushes [V3GalleryScreen] onto [Navigator.of(context)] only in debug mode.
  /// Returns `true` when the route was pushed and `false` in release/profile.
  static bool pushIfDebug(
    BuildContext context, {
    bool isDebugOverride = kDebugMode,
  }) {
    if (!isDebugOverride) return false;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: routeName),
        builder: (_) => V3GalleryScreen(isDebugOverride: isDebugOverride),
      ),
    );
    return true;
  }
}

/// Debug-only review gallery listing every Cove v3 primitive from `V3.0b` to
/// `V3.0f` (`V3Text`, `CoveAmount`, `lib/v3/widgets/`, `lib/v3/charts/`,
/// `V3Nav`, `V3Icons`, and `V3Illustration`) with realistic household fixture
/// data.
class V3GalleryScreen extends StatefulWidget {
  static const ValueKey<String> openIncomePageButtonKey =
      ValueKey<String>('v3_gallery_open_income_page');
  static const ValueKey<String> accountsSectionKey =
      ValueKey<String>('v3_gallery_accounts_section');
  static const ValueKey<String> chipsNoneKey =
      ValueKey<String>('v3_gallery_account_chips_none');
  static const ValueKey<String> chipsOneBankKey =
      ValueKey<String>('v3_gallery_account_chips_one_bank');
  static const ValueKey<String> chipsManyKey =
      ValueKey<String>('v3_gallery_account_chips_many');
  static const ValueKey<String> chipsLongNicknamesKey =
      ValueKey<String>('v3_gallery_account_chips_long_nicknames');
  static const ValueKey<String> chips200TextKey =
      ValueKey<String>('v3_gallery_account_chips_200_text');
  static const ValueKey<String> openAddBankButtonKey =
      ValueKey<String>('v3_gallery_open_add_bank_account');
  static const ValueKey<String> openAddCardButtonKey =
      ValueKey<String>('v3_gallery_open_add_card');
  static const ValueKey<String> openEditAccountButtonKey =
      ValueKey<String>('v3_gallery_open_edit_account');
  static const ValueKey<String> openEmiOfferButtonKey =
      ValueKey<String>('v3_gallery_open_emi_offer');

  final bool isDebugOverride;

  const V3GalleryScreen({
    super.key,
    this.isDebugOverride = kDebugMode,
  });

  @override
  State<V3GalleryScreen> createState() => _V3GalleryScreenState();
}

class _V3GalleryScreenState extends State<V3GalleryScreen> {
  final GlobalKey<V3ToastHostState> _toastHostKey =
      GlobalKey<V3ToastHostState>();
  V3NavPlace _selectedPlace = V3NavPlace.home;
  int _selectedCategoryChip = 0;
  int _selectedViewTab = 0;
  bool _habitDoneToday = false;
  String? _selectedOneBankId = 'gal_bank_7781';
  String? _selectedManyAccountId = 'gal_card_4521';
  String? _selectedLongAccountId = 'gal_long_bank';
  String? _selected200AccountId = 'gal_bank_7781';

  static final DateTime _kGalleryAnchorUtc = DateTime.utc(2026, 6, 1, 9, 0);

  static final LocalAccount _kGalleryBank7781 = LocalAccount(
    id: 'gal_bank_7781',
    homeId: 'home_1',
    kind: AccountKind.bank.wireValue,
    nickname: 'Bank',
    last4: '7781',
    ownerUserId: 'user_saba',
    topUpDay: kDefaultBankTopUpDay,
    createdAt: _kGalleryAnchorUtc,
    createdBy: 'user_saba',
    updatedAt: _kGalleryAnchorUtc,
  );

  static final LocalAccount _kGalleryBank2290 = LocalAccount(
    id: 'gal_bank_2290',
    homeId: 'home_1',
    kind: AccountKind.bank.wireValue,
    nickname: 'Bank',
    last4: '2290',
    ownerUserId: 'user_ancy',
    topUpDay: kDefaultBankTopUpDay,
    createdAt: _kGalleryAnchorUtc,
    createdBy: 'user_ancy',
    updatedAt: _kGalleryAnchorUtc,
  );

  static final LocalAccount _kGalleryCard4521 = LocalAccount(
    id: 'gal_card_4521',
    homeId: 'home_1',
    kind: AccountKind.card.wireValue,
    nickname: 'HDFC Regalia',
    last4: '4521',
    ownerUserId: 'user_saba',
    statementDay: 12,
    dueDay: 2,
    topUpDay: kDefaultBankTopUpDay,
    createdAt: _kGalleryAnchorUtc,
    createdBy: 'user_saba',
    updatedAt: _kGalleryAnchorUtc,
  );

  static final LocalAccount _kGalleryCard1009 = LocalAccount(
    id: 'gal_card_1009',
    homeId: 'home_1',
    kind: AccountKind.card.wireValue,
    nickname: 'Amex',
    last4: '1009',
    ownerUserId: 'user_saba',
    statementDay: 18,
    topUpDay: kDefaultBankTopUpDay,
    createdAt: _kGalleryAnchorUtc,
    createdBy: 'user_saba',
    updatedAt: _kGalleryAnchorUtc,
  );

  static final LocalAccount _kGalleryLongBank = LocalAccount(
    id: 'gal_long_bank',
    homeId: 'home_1',
    kind: AccountKind.bank.wireValue,
    nickname: 'Joint Household Salary and Auto-Debit Bank Account',
    last4: '7781',
    ownerUserId: 'user_saba',
    topUpDay: kDefaultBankTopUpDay,
    createdAt: _kGalleryAnchorUtc,
    createdBy: 'user_saba',
    updatedAt: _kGalleryAnchorUtc,
  );

  static final LocalAccount _kGalleryLongCard = LocalAccount(
    id: 'gal_long_card',
    homeId: 'home_1',
    kind: AccountKind.card.wireValue,
    nickname: 'HDFC Diners Club Black Metal Edition',
    last4: '4521',
    ownerUserId: 'user_saba',
    statementDay: 12,
    topUpDay: kDefaultBankTopUpDay,
    createdAt: _kGalleryAnchorUtc,
    createdBy: 'user_saba',
    updatedAt: _kGalleryAnchorUtc,
  );

  static final CardEmiLinkOffer _kGallerySampleEmiOffer = CardEmiLinkOffer(
    card: _kGalleryCard1009,
    matchingEmis: <LocalSubscription>[
      LocalSubscription(
        id: 'gal_emi_1',
        homeId: 'home_1',
        name: 'MacBook EMI',
        amount: 5500,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime.utc(2026, 11, 18),
        isActive: true,
        isPrivate: false,
        kind: 'loan',
        loanType: 'card_emi',
        lender: 'Amex card',
        dueDay: 18,
        markedHow: 'manual',
        whoPays: 'you',
        totalInstallments: 12,
        paidInstallments: 4,
        createdAt: _kGalleryAnchorUtc,
        createdBy: 'user_saba',
      ),
      LocalSubscription(
        id: 'gal_emi_2',
        homeId: 'home_1',
        name: 'Camera lens EMI',
        amount: 2500,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime.utc(2026, 11, 18),
        isActive: true,
        isPrivate: false,
        kind: 'loan',
        loanType: 'card_emi',
        lender: 'Amex card',
        dueDay: 18,
        markedHow: 'manual',
        whoPays: 'you',
        totalInstallments: 6,
        paidInstallments: 2,
        createdAt: _kGalleryAnchorUtc,
        createdBy: 'user_saba',
      ),
    ],
  );

  static const List<String> _kCategoryChips = <String>[
    'Groceries',
    'Eating out',
    'Home',
    'Travel',
  ];

  static final List<V3TimeSlotKind> _kFixtureDaySlots =
      List<V3TimeSlotKind>.generate(68, (i) {
        final hour = 6.0 + i * 0.25;
        if ((hour >= 11.0 && hour < 12.0) ||
            (hour >= 13.0 && hour < 14.0) ||
            (hour >= 16.0 && hour < 17.0) ||
            (hour >= 19.0 && hour < 19.5)) {
          return V3TimeSlotKind.plan;
        }
        if ((hour >= 6.0 && hour < 8.5) ||
            (hour >= 18.0 && hour < 19.0) ||
            (hour >= 20.0 && hour < 21.5) ||
            (hour >= 22.0 && hour <= 23.0)) {
          return V3TimeSlotKind.routine;
        }
        if ((hour >= 19.5 && hour < 20.0) || (hour >= 21.5 && hour < 22.0)) {
          return V3TimeSlotKind.freeTogether;
        }
        return V3TimeSlotKind.quiet;
      });

  void _triggerToast(String message, {VoidCallback? onUndo}) {
    _toastHostKey.currentState?.show(
      CoveToastEntry(
        message: message,
        onUndo: onUndo,
      ),
    );
  }

  Future<void> _openSampleSheet() async {
    await V3Sheet.show<void>(
      context: context,
      builder: (sheetContext) => V3Sheet(
        capsLabel: 'ADD',
        title: 'What are you adding?',
        onDismiss: () => Navigator.of(sheetContext).pop(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Wrap(
              spacing: V3Space.sm,
              runSpacing: V3Space.sm,
              children: [
                V3Chip(label: 'Spend', selected: true),
                V3Chip(label: 'Saving', selected: false),
                V3Chip(label: 'Plan', selected: false),
                V3Chip(label: 'To-do', selected: false),
              ],
            ),
            const SizedBox(height: V3Space.md),
            Row(
              children: [
                Expanded(
                  child: V3Button.primary(
                    size: V3ButtonSize.compact,
                    label: 'Save changes',
                    expand: true,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _triggerToast(
                        'Saved ₹842 at Namdhari’s',
                        onUndo: () => _triggerToast('Undone'),
                      );
                    },
                  ),
                ),
                const SizedBox(width: V3Space.sm),
                Expanded(
                  child: V3Button.secondary(
                    size: V3ButtonSize.compact,
                    label: 'Cancel',
                    expand: true,
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isDebugOverride) {
      return const SizedBox.shrink();
    }

    final shares = largestRemainderShares(const <num>[207363, 19000, 323637]);

    return V3ToastHost(
      key: _toastHostKey,
      child: V3Scaffold(
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                V3HeaderIconButton(
                  semanticLabel: 'Back',
                  onTap: () => Navigator.of(context).maybePop(),
                  icon: V3Icons.of(
                    V3IconKey.chevronLeft,
                    size: V3Size.navIcon,
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(width: V3Space.sm),
                Expanded(
                  child: Text(
                    'DEBUG PRIMITIVE GALLERY',
                    style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
                  ),
                ),
              ],
            ),
            const SizedBox(height: V3Space.sm),
            V3PageHeader(
              title: 'Gallery',
              subtitle: 'Active tab: ${_selectedPlace.label}',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3HeaderMonthPill(
                    label: 'October',
                    onTap: () => _triggerToast('Month picker tapped'),
                  ),
                  const SizedBox(width: V3Space.xs),
                  V3HeaderIconButton.add(onTap: _openSampleSheet),
                ],
              ),
            ),
          ],
        ),
        bottomBar: V3Nav(
          selected: _selectedPlace,
          onSelect: (next) => setState(() => _selectedPlace = next),
          onAdd: _openSampleSheet,
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // --- 1. V3.0b Typography & Amounts ---
            const V3Section(
              label: 'Typography and amounts',
              readout: 'V3.0b',
            ),
            const SizedBox(height: V3Space.sm),
            V3WidgetCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Free at 7:30.',
                    style: V3Text.headline.copyWith(color: V3Colors.ink),
                  ),
                  Text(
                    'Movie night?',
                    style: V3Text.headline.copyWith(
                      color: V3Colors.ghostLarge,
                    ),
                  ),
                  const SizedBox(height: V3Space.gridGap),
                  const CoveAmount(
                    amount: 550000,
                    style: V3Text.monoHero,
                    color: V3Colors.ink,
                  ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.gridGap),
            V3WidgetCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: V3Space.gridGap,
                    runSpacing: V3Space.xs,
                    children: [
                      const CoveAmount(
                        amount: 38420,
                        compact: true,
                        style: V3Text.monoCard,
                        color: V3Colors.ink,
                      ),
                      const CoveAmount(
                        amount: 145907,
                        compact: true,
                        style: V3Text.monoCard,
                        color: V3Colors.billsText,
                      ),
                      const CoveAmount(
                        amount: -2340,
                        compact: true,
                        style: V3Text.monoCard,
                        color: V3Colors.burnt,
                      ),
                      Text(
                        'Shares: ${shares[0]}% · ${shares[1]}% · ${shares[2]}%',
                        style: V3Text.monoSmall.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.gridGap),
                  for (final entry in V3Text.allStyles.entries) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: V3Space.xxs,
                      ),
                      child: Text(
                        '${entry.key} · ₹842',
                        style: entry.value.copyWith(color: V3Colors.ink),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: V3Space.lg),

            // --- 2. V3.0c Core Surfaces & Controls ---
            const V3Section(
              label: 'Core surfaces and controls',
              readout: 'V3.0c',
            ),
            const SizedBox(height: V3Space.sm),
            Row(
              children: [
                Expanded(
                  child: V3WidgetCard(
                    variant: V3CardVariant.paper,
                    onTap: () => _triggerToast('Tapped paper card'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PAPER',
                          style: V3Text.widgetCaps.copyWith(
                            color: V3Colors.graphite,
                          ),
                        ),
                        const SizedBox(height: V3Space.xs),
                        const CoveAmount(
                          amount: 11580,
                          compact: true,
                          style: V3Text.monoWidget,
                          color: V3Colors.ink,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: V3Space.gridGap),
                Expanded(
                  child: V3WidgetCard(
                    variant: V3CardVariant.goodTint,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            V3Icons.of(
                              V3IconKey.tick,
                              size: V3Size.chevron,
                              color: V3Colors.good,
                              excludeFromSemantics: true,
                            ),
                            const SizedBox(width: V3Space.xs),
                            Text(
                              'BILLS',
                              style: V3Text.widgetCaps.copyWith(
                                color: V3Colors.goodText,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: V3Space.xs),
                        Text(
                          'All paid!',
                          style: V3Text.planTitle.copyWith(
                            color: V3Colors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: V3Space.gridGap),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: V3Space.xs,
              children: [
                for (var i = 0; i < _kCategoryChips.length; i++)
                  V3Chip(
                    label: _kCategoryChips[i],
                    selected: _selectedCategoryChip == i,
                    onSelected: (_) =>
                        setState(() => _selectedCategoryChip = i),
                  ),
              ],
            ),
            const SizedBox(height: V3Space.xs),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: V3Space.xs,
              children: [
                V3Chip.solid(
                  label: 'Spends',
                  selected: _selectedViewTab == 0,
                  onSelected: (_) => setState(() => _selectedViewTab = 0),
                ),
                V3Chip.solid(
                  label: 'Daily',
                  selected: _selectedViewTab == 1,
                  onSelected: (_) => setState(() => _selectedViewTab = 1),
                ),
                const V3Chip(
                  label: 'Both of you',
                  selected: true,
                  hasLeadingAvatar: true,
                  leading: V3AvatarStack(
                    size: V3AvatarSize.s24,
                    people: [
                      V3AvatarPerson(name: 'Saba'),
                      V3AvatarPerson(name: 'Ancy'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: V3Space.gridGap),
            V3Button.secondary(
              label: 'Open sample bottom sheet',
              expand: true,
              onPressed: _openSampleSheet,
            ),
            const SizedBox(height: V3Space.sm),
            V3Button.secondary(
              key: V3GalleryScreen.openIncomePageButtonKey,
              label: 'Open Income page',
              expand: true,
              onPressed: () => V3DebugIncome.pushIfDebug(
                context,
                isDebugOverride: widget.isDebugOverride,
              ),
            ),
            const SizedBox(height: V3Space.sm),
            Row(
              children: [
                Expanded(
                  child: V3Button.secondary(
                    size: V3ButtonSize.small,
                    outlined: true,
                    label: 'Show undo toast',
                    expand: true,
                    onPressed: () => _triggerToast(
                      'Deleted spend · ₹842',
                      onUndo: () => _triggerToast('Restored spend'),
                    ),
                  ),
                ),
                const SizedBox(width: V3Space.sm),
                V3Button.quiet(
                  label: 'See all',
                  trailing: V3Icons.of(
                    V3IconKey.arrowRight,
                    size: V3Size.linkArrow,
                    color: V3Colors.midText,
                    excludeFromSemantics: true,
                  ),
                  onPressed: () => _triggerToast('See all tapped'),
                ),
              ],
            ),
            const SizedBox(height: V3Space.gridGap),
            V3Row(
              showTopSeparator: true,
              leading: const V3AvatarStack(
                people: [
                  V3AvatarPerson(name: 'Saba'),
                  V3AvatarPerson(name: 'Ancy'),
                ],
              ),
              title: 'Namdhari’s Fresh',
              subLine: 'Groceries · both of you · UPI',
              trailing: const CoveAmount(
                amount: 842,
                style: V3Text.monoAmount,
                color: V3Colors.ink,
              ),
              onTap: () => _triggerToast('Opened Namdhari’s Fresh'),
            ),
            V3Row(
              leadingIcon: V3Icons.of(
                V3IconKey.calendar,
                size: V3Space.pageMargin,
                excludeFromSemantics: true,
              ),
              title: 'Calendar',
              subLine: '4 plans today · Call with Amma, 7 PM',
              trailing: V3Icons.of(
                V3IconKey.chevronRight,
                size: V3Size.chevron,
                color: V3Colors.midMark,
                excludeFromSemantics: true,
              ),
              onTap: () => _triggerToast('Opened Calendar'),
            ),
            const SizedBox(height: V3Space.lg),

            // --- 3. V3.0d Charts Kit ---
            const V3Section(
              label: 'Charts kit',
              readout: 'V3.0d · 9 widgets',
            ),
            const SizedBox(height: V3Space.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: V3WidgetCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SPENT',
                          style: V3Text.widgetCaps.copyWith(
                            color: V3Colors.graphite,
                          ),
                        ),
                        const SizedBox(height: V3Space.sm),
                        const V3TickBar(
                          count: 32,
                          filledShare: 38420 / 50000,
                          color: V3Colors.ink,
                          height: V3Size.spentTrackHeight,
                          trackColor: V3Colors.mist,
                          trackPadding: EdgeInsets.symmetric(
                            horizontal: V3Space.sm,
                          ),
                          expand: true,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: V3Space.gridGap),
                Expanded(
                  child: V3WidgetCard(
                    variant: V3CardVariant.burnt,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'LOAN-FREE IN',
                          style: V3Text.widgetCaps.copyWith(
                            color: V3Colors.paper,
                          ),
                        ),
                        const SizedBox(height: V3Space.gridGap),
                        const V3Candles.onBurnt(
                          counts: [
                            48,
                            44,
                            40,
                            34,
                            28,
                            22,
                            16,
                            11,
                            8,
                            5,
                            3,
                            1,
                          ],
                          paidCount: 3,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: V3Space.gridGap),
            const V3SplitBars(
              items: [
                V3SplitBarItem(
                  label: 'Left',
                  amount: 207363,
                  barColor: V3Colors.burnt,
                ),
                V3SplitBarItem(
                  label: 'Saved',
                  amount: 19000,
                  barColor: V3Colors.good,
                  amountColor: V3Colors.goodTextOnBg,
                ),
                V3SplitBarItem(
                  label: 'Others',
                  amount: 38420,
                  barColor: V3Colors.ink,
                ),
                V3SplitBarItem(
                  label: 'Loans',
                  amount: 139310,
                  barColor: V3Colors.midMark,
                  amountColor: V3Colors.graphite,
                ),
                V3SplitBarItem(
                  label: 'Bills',
                  amount: 145907,
                  barColor: V3Colors.billsFillMark,
                  amountColor: V3Colors.billsText,
                ),
              ],
            ),
            const SizedBox(height: V3Space.gridGap),
            const V3WidgetCard(
              variant: V3CardVariant.mist,
              child: V3ArcGauge(
                progress: 27500 / 40000,
                nextShare: 31500 / 40000,
                centerSemanticValue: '₹27.5K',
                center: CoveAmount(
                  amount: 27500,
                  compact: true,
                  style: V3Text.monoWidget,
                  color: V3Colors.ink,
                ),
                leftLabel: 'Goal',
                leftValue: '₹40K',
                rightLabel: 'By when',
                rightValue: 'Jan 2027',
              ),
            ),
            const SizedBox(height: V3Space.gridGap),
            const V3WidgetCard(
              child: V3TimeStrip(pinHour: 19.0),
            ),
            const SizedBox(height: V3Space.gridGap),
            V3WidgetCard(
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      V3DayRing(
                        remainingShare: 0.31,
                        isDone: _habitDoneToday,
                        timeLeftText: '5h 30m left',
                        onTap: () => setState(
                          () => _habitDoneToday = !_habitDoneToday,
                        ),
                      ),
                      const V3DayRing(
                        remainingShare: 0.11,
                        isDone: false,
                        isUrgent: true,
                        timeLeftText: '1h 30m left',
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.gridGap),
                  V3WeekDots(
                    states: [
                      V3WeekDotState.ticked,
                      V3WeekDotState.ticked,
                      _habitDoneToday
                          ? V3WeekDotState.ticked
                          : V3WeekDotState.today,
                      V3WeekDotState.empty,
                      V3WeekDotState.empty,
                      V3WeekDotState.empty,
                      V3WeekDotState.empty,
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.gridGap),
            V3WidgetCard(
              child: V3FreeStrip(
                slots: _kFixtureDaySlots,
                nowIndex: 50,
                showLegend: true,
              ),
            ),
            const SizedBox(height: V3Space.gridGap),
            const V3WidgetCard(
              child: V3GrowthBars(
                pastPutIn: [392000, 449000, 506000, 563000, 601000],
                pastWorth: [399000, 462500, 528800, 597300, 648500],
                futureWorth: [
                  716000,
                  858000,
                  1008000,
                  1168000,
                  1337000,
                  1517000,
                  1708000,
                  1911000,
                  2030000,
                ],
                projectionSuffix: "by Dec '30",
                startLabel: "Nov '25",
                endLabel: 'At this pace',
              ),
            ),
            const SizedBox(height: V3Space.lg),

            // --- 4. V3.0f Icons & Illustration Slots ---
            V3Section(
              label: 'Icons and illustrations',
              readout: '${V3IconKey.values.length} icons',
            ),
            const SizedBox(height: V3Space.sm),
            V3WidgetCard(
              child: Wrap(
                spacing: V3Space.gridGap,
                runSpacing: V3Space.gridGap,
                children: [
                  for (final iconKey in V3IconKey.values)
                    SizedBox(
                      width: V3Size.addButton,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          V3Icons.of(
                            iconKey,
                            size: V3Size.navIcon,
                            semanticLabel: iconKey.name,
                          ),
                          const SizedBox(height: V3Space.xs),
                          Text(
                            iconKey.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: V3Text.small.copyWith(
                              color: V3Colors.graphite,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.gridGap),
            const V3WidgetCard(
              child: Wrap(
                spacing: V3Space.gridGap,
                runSpacing: V3Space.gridGap,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  V3Illustration(
                    'day-one-money',
                    size: V3Size.illustrationSmall,
                  ),
                  V3Illustration(
                    'welcome',
                    size: V3Size.illustrationMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.lg),

            // --- 5. V3.5b Account Chips & Sheets ---
            const V3Section(
              key: V3GalleryScreen.accountsSectionKey,
              label: 'Account chips and sheets',
              readout: 'V3.5b',
            ),
            const SizedBox(height: V3Space.sm),
            V3WidgetCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'NONE',
                    style: V3Text.tinyCaps.copyWith(color: V3Colors.midText),
                  ),
                  const SizedBox(height: V3Space.xs),
                  V3AccountChips(
                    key: V3GalleryScreen.chipsNoneKey,
                    place: AccountChipPlace.spend,
                    accountsOverride: const <LocalAccount>[],
                    toastHost: _toastHostKey.currentState,
                  ),
                  const SizedBox(height: V3Space.md),
                  Text(
                    'ONE BANK',
                    style: V3Text.tinyCaps.copyWith(color: V3Colors.midText),
                  ),
                  const SizedBox(height: V3Space.xs),
                  V3AccountChips(
                    key: V3GalleryScreen.chipsOneBankKey,
                    place: AccountChipPlace.income,
                    accountsOverride: <LocalAccount>[_kGalleryBank7781],
                    selectedAccountId: _selectedOneBankId,
                    onSelected: (next) =>
                        setState(() => _selectedOneBankId = next),
                    toastHost: _toastHostKey.currentState,
                  ),
                  const SizedBox(height: V3Space.md),
                  Text(
                    'MANY + SELECTED',
                    style: V3Text.tinyCaps.copyWith(color: V3Colors.midText),
                  ),
                  const SizedBox(height: V3Space.xs),
                  V3AccountChips(
                    key: V3GalleryScreen.chipsManyKey,
                    place: AccountChipPlace.spend,
                    accountsOverride: <LocalAccount>[
                      _kGalleryCard4521,
                      _kGalleryCard1009,
                      _kGalleryBank7781,
                      _kGalleryBank2290,
                    ],
                    selectedAccountId: _selectedManyAccountId,
                    onSelected: (next) =>
                        setState(() => _selectedManyAccountId = next),
                    toastHost: _toastHostKey.currentState,
                  ),
                  const SizedBox(height: V3Space.md),
                  Text(
                    'LONG NICKNAMES',
                    style: V3Text.tinyCaps.copyWith(color: V3Colors.midText),
                  ),
                  const SizedBox(height: V3Space.xs),
                  V3AccountChips(
                    key: V3GalleryScreen.chipsLongNicknamesKey,
                    place: AccountChipPlace.spend,
                    label: 'PAID FROM',
                    accountsOverride: <LocalAccount>[
                      _kGalleryLongBank,
                      _kGalleryLongCard,
                    ],
                    selectedAccountId: _selectedLongAccountId,
                    onSelected: (next) =>
                        setState(() => _selectedLongAccountId = next),
                    toastHost: _toastHostKey.currentState,
                  ),
                  const SizedBox(height: V3Space.md),
                  Text(
                    '200% TEXT SCALE',
                    style: V3Text.tinyCaps.copyWith(color: V3Colors.midText),
                  ),
                  const SizedBox(height: V3Space.xs),
                  Builder(
                    builder: (innerContext) => MediaQuery(
                      data: MediaQuery.of(innerContext).copyWith(
                        textScaler: const TextScaler.linear(2.0),
                      ),
                      child: V3AccountChips(
                        key: V3GalleryScreen.chips200TextKey,
                        place: AccountChipPlace.spend,
                        accountsOverride: <LocalAccount>[
                          _kGalleryBank7781,
                          _kGalleryCard4521,
                        ],
                        selectedAccountId: _selected200AccountId,
                        onSelected: (next) =>
                            setState(() => _selected200AccountId = next),
                        toastHost: _toastHostKey.currentState,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.gridGap),
            Row(
              children: [
                Expanded(
                  child: V3Button.secondary(
                    key: V3GalleryScreen.openAddBankButtonKey,
                    size: V3ButtonSize.compact,
                    label: 'Add bank',
                    expand: true,
                    onPressed: () => openAddAccount(
                      context,
                      kind: AccountKind.bank,
                      toastHost: _toastHostKey.currentState,
                    ),
                  ),
                ),
                const SizedBox(width: V3Space.sm),
                Expanded(
                  child: V3Button.secondary(
                    key: V3GalleryScreen.openAddCardButtonKey,
                    size: V3ButtonSize.compact,
                    label: 'Add card',
                    expand: true,
                    onPressed: () => openAddAccount(
                      context,
                      kind: AccountKind.card,
                      toastHost: _toastHostKey.currentState,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: V3Space.sm),
            Row(
              children: [
                Expanded(
                  child: V3Button.secondary(
                    key: V3GalleryScreen.openEditAccountButtonKey,
                    size: V3ButtonSize.compact,
                    label: 'Edit account',
                    expand: true,
                    onPressed: () => V3AccountSheet.showEdit(
                      context: context,
                      account: _kGalleryCard4521,
                      toastHost: _toastHostKey.currentState,
                    ),
                  ),
                ),
                const SizedBox(width: V3Space.sm),
                Expanded(
                  child: V3Button.secondary(
                    key: V3GalleryScreen.openEmiOfferButtonKey,
                    size: V3ButtonSize.compact,
                    label: 'EMI link offer',
                    expand: true,
                    onPressed: () async {
                      final linked = await V3EmiLinkOfferSheet.show(
                        context: context,
                        offer: _kGallerySampleEmiOffer,
                      );
                      if (linked) {
                        _triggerToast(
                          'Linked 2 EMIs to Amex',
                          onUndo: () => _triggerToast('Unlinked EMIs'),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
