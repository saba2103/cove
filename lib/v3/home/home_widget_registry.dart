import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'v3_home_data.dart';
import 'v3_home_money_left_data.dart';
import 'v3_home_more_widgets_data.dart';
import 'v3_home_time_widgets_data.dart';
import 'widgets/big_days_widget.dart';
import 'widgets/bills_widget.dart';
import 'widgets/documents_widget.dart';
import 'widgets/free_together_widget.dart';
import 'widgets/goal_widget.dart';
import 'widgets/habit_widget.dart';
import 'widgets/loan_free_widget.dart';
import 'widgets/money_left_widget.dart';
import 'widgets/mood_widget.dart';
import 'widgets/next_plan_widget.dart';
import 'widgets/photo_widget.dart';
import 'widgets/routines_widget.dart';
import 'widgets/savings_widget.dart';
import 'widgets/spent_widget.dart';
import 'widgets/todo_widget.dart';

/// Every Home widget kind in Cove v3 ("Ancy's Cove", `486:11462`).
enum HomeWidgetKind {
  spent,
  bills,
  nextPlan,
  habit,
  todo,
  bigDays,
  goal,
  loanFree,
  savings,
  moneyLeft,
  photo,

  /// Added from Add a widget only (change 18, `V3.12i`).
  mood,
  documents,

  /// Added from Add a widget only (`V3.12j`).
  routines,
  freeTogether,
}

/// Column span of a Home widget inside [V3HomeGrid].
enum HomeWidgetSize {
  /// Occupies one of the two half-width columns (`170.5dp` at `393dp`).
  half,

  /// Spans both columns (`353dp` at `393dp`).
  wide,
}

/// Builder signature for a registered Home widget.
typedef HomeWidgetBuilder = Widget Function(
  BuildContext context,
  V3HomeData data,
);

/// Availability predicate for a registered Home widget.
typedef HomeWidgetAvailability = bool Function(V3HomeData data);

/// Registry descriptor mapping a [HomeWidgetKind] to its [size], [isTall]
/// two-row span, [builder], and [isAvailable] predicate.
@immutable
class HomeWidgetSpec {
  final HomeWidgetKind kind;
  final String displayName;
  final HomeWidgetSize size;

  /// When `true` (`HomeWidgetKind.habit`), the half-width widget spans two
  /// vertical rows (`340dp` at `1.0x`, `486:11482`).
  final bool isTall;
  final HomeWidgetBuilder builder;
  final HomeWidgetAvailability isAvailable;

  /// Whether `Add a widget` offers this kind. Defaults to [isAvailable];
  /// `moneyLeft` (`V3.12p`) is offered only once income has landed this
  /// month, while one already on Home stays and shows its day-one state.
  final HomeWidgetAvailability? offeredWhen;

  const HomeWidgetSpec({
    required this.kind,
    required this.displayName,
    required this.size,
    this.isTall = false,
    required this.builder,
    required this.isAvailable,
    this.offeredWhen,
  });

  bool isOffered(V3HomeData data) => (offeredWhen ?? isAvailable)(data);
}

bool _alwaysAvailable(V3HomeData _) => true;

bool _loanFreeAvailable(V3HomeData data) => data.loanFree != null;

/// Money left is offered once income has landed this month (`V3.12p`, the
/// Add keypad's rule).
bool _moneyLeftOffered(V3HomeData data) => data.moneyLeft?.hasIncome ?? false;

bool _goalAvailable(V3HomeData data) => data.goals != null;

bool _bigDaysAvailable(V3HomeData data) => data.bigDays != null;

bool _savingsAvailable(V3HomeData data) => data.savings != null;

/// Documents never opens on the web build (`v3DocumentsAccessProvider`).
bool _documentsAvailable(V3HomeData _) => !kIsWeb;

/// Central registry for every [HomeWidgetKind] entry (`V3.1c`–`V3.1d`).
///
/// - `goal` and `savings` (`V3.6i`) are available only when the home has an
///   open goal / savings records.
/// - `bigDays` (`V3.7m`) is available only while a big day is ahead.
/// - `moneyLeft` (`V3.12p`) is on Home only once added; `Add a widget` offers
///   it only once income has landed this month ([HomeWidgetSpec.isOffered]).
/// - `loanFree` reports `isAvailable(data) == (data.loanFree != null)` so it is
///   hidden automatically when the household has no active EMIs.
abstract final class HomeWidgetRegistry {
  /// Default Home placement order when no `LocalHomeLayouts` row exists (`V3.1e` Step 2):
  /// `Spent, Bills, Next plan, Habit, To-do, Loan-free`, then any other available kind.
  /// `Goal` sits before `To-do` and `Savings` after `Loan-free` as in
  /// `486:11462` (`V3.6i`); both are left out with no savings, so the order
  /// of everything else is unchanged.
  static const List<HomeWidgetKind> defaultOrder = <HomeWidgetKind>[
    HomeWidgetKind.spent,
    HomeWidgetKind.bills,
    HomeWidgetKind.nextPlan,
    HomeWidgetKind.habit,
    HomeWidgetKind.goal,
    HomeWidgetKind.todo,
    HomeWidgetKind.loanFree,
    HomeWidgetKind.savings,
    HomeWidgetKind.photo,
    HomeWidgetKind.bigDays,
  ];

  /// Order of the `Add a widget` sheet (`V3.12i`, Figma 692:12858): the
  /// default kinds, then Mood, Documents, Routines and Free together, with
  /// Money left last. These five are not in [defaultOrder]: they are on Home
  /// only once added (Money left since `V3.12p`).
  static const List<HomeWidgetKind> addAWidgetOrder = <HomeWidgetKind>[
    HomeWidgetKind.spent,
    HomeWidgetKind.bills,
    HomeWidgetKind.nextPlan,
    HomeWidgetKind.habit,
    HomeWidgetKind.goal,
    HomeWidgetKind.todo,
    HomeWidgetKind.loanFree,
    HomeWidgetKind.savings,
    HomeWidgetKind.photo,
    HomeWidgetKind.bigDays,
    HomeWidgetKind.mood,
    HomeWidgetKind.documents,
    HomeWidgetKind.routines,
    HomeWidgetKind.freeTogether,
    HomeWidgetKind.moneyLeft,
  ];

  /// Kinds that never appear in `Add a widget` (`486:11634` lists Savings and
  /// Money left, not Goal; `V3.6i`).
  static const Set<HomeWidgetKind> notInAddAWidget = <HomeWidgetKind>{
    HomeWidgetKind.goal,
  };

  /// Complete map from every [HomeWidgetKind] to its [HomeWidgetSpec].
  static final Map<HomeWidgetKind, HomeWidgetSpec> entries =
      Map<HomeWidgetKind, HomeWidgetSpec>.unmodifiable(
    <HomeWidgetKind, HomeWidgetSpec>{
      HomeWidgetKind.spent: HomeWidgetSpec(
        kind: HomeWidgetKind.spent,
        displayName: 'Spent',
        size: HomeWidgetSize.half,
        isAvailable: _alwaysAvailable,
        builder: (context, data) => V3SpentWidget(data: data.spent),
      ),
      HomeWidgetKind.bills: HomeWidgetSpec(
        kind: HomeWidgetKind.bills,
        displayName: 'Bills',
        size: HomeWidgetSize.half,
        isAvailable: _alwaysAvailable,
        builder: (context, data) => V3BillsWidget(data: data.bills),
      ),
      HomeWidgetKind.nextPlan: HomeWidgetSpec(
        kind: HomeWidgetKind.nextPlan,
        displayName: 'Next plan',
        size: HomeWidgetSize.wide,
        isAvailable: _alwaysAvailable,
        builder: (context, data) => V3NextPlanWidget(data: data.nextPlan),
      ),
      HomeWidgetKind.habit: HomeWidgetSpec(
        kind: HomeWidgetKind.habit,
        displayName: 'Streak',
        size: HomeWidgetSize.half,
        isTall: true,
        isAvailable: _alwaysAvailable,
        builder: (context, data) => V3HabitWidget(data: data.habit),
      ),
      HomeWidgetKind.todo: HomeWidgetSpec(
        kind: HomeWidgetKind.todo,
        displayName: 'To-do',
        size: HomeWidgetSize.wide,
        isAvailable: _alwaysAvailable,
        builder: (context, data) => V3TodoWidget(data: data.todo),
      ),
      HomeWidgetKind.bigDays: HomeWidgetSpec(
        kind: HomeWidgetKind.bigDays,
        displayName: 'Big days',
        size: HomeWidgetSize.half,
        isAvailable: _bigDaysAvailable,
        builder: (context, data) => data.bigDays == null
            ? const SizedBox.shrink()
            : V3BigDaysWidget(data: data.bigDays!),
      ),
      HomeWidgetKind.goal: HomeWidgetSpec(
        kind: HomeWidgetKind.goal,
        displayName: 'Goals',
        size: HomeWidgetSize.wide,
        isAvailable: _goalAvailable,
        builder: (context, data) => data.goals == null
            ? const SizedBox.shrink()
            : V3GoalWidget(data: data.goals!),
      ),
      HomeWidgetKind.loanFree: HomeWidgetSpec(
        kind: HomeWidgetKind.loanFree,
        displayName: 'Loan-free in',
        size: HomeWidgetSize.half,
        isAvailable: _loanFreeAvailable,
        builder: (context, data) => data.loanFree == null
            ? const SizedBox.shrink()
            : V3LoanFreeWidget(data: data.loanFree!),
      ),
      HomeWidgetKind.savings: HomeWidgetSpec(
        kind: HomeWidgetKind.savings,
        displayName: 'Savings',
        size: HomeWidgetSize.half,
        isAvailable: _savingsAvailable,
        builder: (context, data) => data.savings == null
            ? const SizedBox.shrink()
            : V3SavingsWidget(data: data.savings!),
      ),
      HomeWidgetKind.moneyLeft: HomeWidgetSpec(
        kind: HomeWidgetKind.moneyLeft,
        displayName: 'Money left',
        size: HomeWidgetSize.wide,
        isAvailable: _alwaysAvailable,
        offeredWhen: _moneyLeftOffered,
        builder: (context, data) => data.moneyLeft != null
            ? V3MoneyLeftWidget(data: data.moneyLeft!)
            : Consumer(
                builder: (context, ref, _) => V3MoneyLeftWidget(
                  data: ref.watch(v3MoneyLeftWidgetDataProvider),
                ),
              ),
      ),
      HomeWidgetKind.photo: HomeWidgetSpec(
        kind: HomeWidgetKind.photo,
        displayName: 'Photos',
        size: HomeWidgetSize.half,
        isAvailable: _alwaysAvailable,
        builder: (context, data) => V3PhotoWidget(
          state: data.photo,
          isEditing: data.isEditing,
        ),
      ),
      HomeWidgetKind.mood: HomeWidgetSpec(
        kind: HomeWidgetKind.mood,
        displayName: 'Mood',
        size: HomeWidgetSize.half,
        isAvailable: _alwaysAvailable,
        builder: (context, data) => data.mood != null
            ? V3MoodWidget(data: data.mood)
            : Consumer(
                builder: (context, ref, _) =>
                    V3MoodWidget(data: ref.watch(v3MoodWidgetDataProvider)),
              ),
      ),
      HomeWidgetKind.documents: HomeWidgetSpec(
        kind: HomeWidgetKind.documents,
        displayName: 'Documents',
        size: HomeWidgetSize.half,
        isAvailable: _documentsAvailable,
        builder: (context, data) => data.documents != null
            ? V3DocumentsWidget(data: data.documents)
            : Consumer(
                builder: (context, ref, _) => V3DocumentsWidget(
                  data: ref.watch(v3DocumentsWidgetDataProvider),
                ),
              ),
      ),
      HomeWidgetKind.routines: HomeWidgetSpec(
        kind: HomeWidgetKind.routines,
        displayName: 'Routines',
        size: HomeWidgetSize.half,
        isAvailable: _alwaysAvailable,
        builder: (context, data) => data.routines != null
            ? V3RoutinesWidget(data: data.routines)
            : Consumer(
                builder: (context, ref, _) => V3RoutinesWidget(
                  data: ref.watch(v3RoutinesWidgetDataProvider),
                ),
              ),
      ),
      HomeWidgetKind.freeTogether: HomeWidgetSpec(
        kind: HomeWidgetKind.freeTogether,
        displayName: 'Free together',
        size: HomeWidgetSize.half,
        isAvailable: _alwaysAvailable,
        builder: (context, data) => data.freeTogether != null
            ? V3FreeTogetherWidget(data: data.freeTogether)
            : Consumer(
                builder: (context, ref, _) => V3FreeTogetherWidget(
                  data: ref.watch(v3FreeTogetherWidgetDataProvider),
                ),
              ),
      ),
    },
  );

  /// Looks up the [HomeWidgetSpec] for [kind].
  static HomeWidgetSpec specFor(HomeWidgetKind kind) => entries[kind]!;

  /// Filters [order] (defaulting to [defaultOrder]) to widgets currently
  /// reporting `isAvailable(data) == true`.
  static List<HomeWidgetKind> resolveAvailableKinds(
    V3HomeData data, {
    List<HomeWidgetKind> order = defaultOrder,
  }) {
    return order
        .where((kind) => specFor(kind).isAvailable(data))
        .toList(growable: false);
  }
}
