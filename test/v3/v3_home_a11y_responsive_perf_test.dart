import 'dart:async';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/habits/habit_controller.dart';
import 'package:cove/features/habits/habit_streak_calculator.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/charts/v3_candles.dart';
import 'package:cove/v3/charts/v3_day_ring.dart';
import 'package:cove/v3/charts/v3_tick_bar.dart';
import 'package:cove/v3/charts/v3_time_strip.dart';
import 'package:cove/v3/charts/v3_week_dots.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/v3_home_headline.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/habits/habit_writer.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

class _A11yAuthNotifier extends Notifier<AsyncValue<CoveUser?>>
    implements AuthNotifier {
  final CoveUser user;
  _A11yAuthNotifier(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData(user);

  @override
  Future<void> signInWithGoogle() async {}

  @override
  void signInWithDemoUser([
    String name = 'Priya',
    String email = 'priya@cove.local',
  ]) {}

  @override
  Future<void> signOut() async {}
}

class _A11yActiveHomeNotifier extends Notifier<String?>
    implements ActiveHomeNotifier {
  @override
  String? build() => 'home_a11y';

  @override
  void setActiveHome(String homeId) => state = homeId;
}

class _A11yHasPartnerNotifier extends ActiveHomePartnerNotifier {
  final bool hasPartner;
  _A11yHasPartnerNotifier(this.hasPartner);

  @override
  bool build() => hasPartner;
}

class _A11yUserProfileNotifier extends UserProfileNotifier {
  final UserProfileState initial;
  _A11yUserProfileNotifier(this.initial);

  @override
  UserProfileState build() => initial;
}

class _A11yPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _A11yPartnerProfileNotifier(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _A11yMonthlyBudgetNotifier extends MonthlyBudgetNotifier {
  final double? initial;
  _A11yMonthlyBudgetNotifier(this.initial);

  @override
  double? build() => initial;
}

class _MutableHomePhotoNotifier extends V3HomePhotoNotifier {
  final V3HomePhotoState initial;
  _MutableHomePhotoNotifier(this.initial);

  @override
  V3HomePhotoState build() => initial;

  void setPhotoState(V3HomePhotoState next) {
    state = next;
  }
}

class _A11yHomeEditingNotifier extends V3HomeEditingNotifier {
  final bool initial;
  _A11yHomeEditingNotifier(this.initial);

  @override
  bool build() => initial;
}

class _StubAppDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;

  @override
  Future<int> clearProfileActivityEvents() async => 0;

  @override
  Future<void> close() async {}
}

class _FakeReminderNotifier extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _NoopExpenseController extends Fake implements ExpenseController {}

class _RecordingListController extends Fake implements ListController {
  final List<(String, bool)> toggles = <(String, bool)>[];

  @override
  Future<void> ensureDefaultLists() async {}

  @override
  Future<void> toggleItem({
    required String itemId,
    required bool isCompleted,
    String? itemTitle,
    String? listName,
  }) async {
    toggles.add((itemId, isCompleted));
  }
}

/// Records keeps (V3.7m: Home keeps through the Habits page's writer).
class _RecordingHabitController extends Fake
    implements HabitController, V3HabitWriter {
  final List<(String, bool)> toggles = <(String, bool)>[];

  @override
  Future<void> keep(LocalHabit habit, DateTime date, {required bool kept}) =>
      toggleCheckin(habit: habit, date: date, checked: kept);

  @override
  Future<void> toggleCheckin({
    required LocalHabit habit,
    DateTime? date,
    required bool checked,
  }) async {
    toggles.add((habit.id, checked));
  }
}

class _RecordingSubController extends Fake implements SubscriptionController {
  final List<String> renewedIds = <String>[];

  @override
  Future<String?> renewOrPaySubscription(
    String id, {
    required bool isPrivate,
    bool logExpense = false,
  }) async {
    renewedIds.add(id);
    return null;
  }
}

class _RecordingCommitmentsController extends Fake
    implements CommitmentsController {
  final List<String> markedIds = <String>[];

  @override
  Future<CommitmentMutationResult> markCommitmentPaid({
    required String id,
    String? dueOn,
    String? paidOn,
    double? amount,
    CommitmentPaymentSource source = CommitmentPaymentSource.exact,
    bool? isPrivateOverride,
    DateTime? nowOverride,
  }) async {
    markedIds.add(id);
    return CommitmentMutationResult(
      subscriptionId: id,
      paymentId: 'pay_$id',
      dueOn: dueOn,
      onUndo: () async {},
    );
  }
}

class _SolidTestImageProvider extends ImageProvider<_SolidTestImageProvider> {
  final ui.Image image;
  final String tag;

  const _SolidTestImageProvider(this.image, this.tag);

  @override
  Future<_SolidTestImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<_SolidTestImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _SolidTestImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _SolidTestImageProvider && other.tag == tag;

  @override
  int get hashCode => tag.hashCode;
}

Future<ImageProvider> _createTestPhoto(
  WidgetTester tester, {
  String tag = 'photo_1',
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 120, 120),
    Paint()..color = const Color(0xFF8C928B),
  );
  canvas.drawCircle(
    const Offset(60, 56),
    24,
    Paint()..color = const Color(0xFFE5E5E0),
  );
  final picture = recorder.endRecording();
  final img = await tester.runAsync(() => picture.toImage(120, 120));
  picture.dispose();
  return _SolidTestImageProvider(img!, tag);
}

final LocalHome _kHome = LocalHome(
  id: 'home_a11y',
  name: 'Our Cove',
  createdAt: DateTime(2026, 1, 1),
  createdBy: 'user_priya',
  currency: 'INR',
);

final DateTime _kEveningNow = DateTime(2026, 10, 21, 18, 30);

LocalSubscription _makeBill({
  required String id,
  required String name,
  required double amount,
  required DateTime due,
}) {
  return LocalSubscription(
    id: id,
    homeId: 'home_a11y',
    name: name,
    amount: amount,
    currency: 'INR',
    billingCycle: 'monthly',
    nextBillingDate: due,
    category: 'Utilities',
    isActive: true,
    isPrivate: false,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
}

LocalSubscription _makeEmi({
  required String id,
  required String name,
  required double amount,
  required DateTime nextDue,
  required int totalInstallments,
  required int paidInstallments,
}) {
  return LocalSubscription(
    id: id,
    homeId: 'home_a11y',
    name: name,
    amount: amount,
    currency: 'INR',
    billingCycle: 'monthly',
    nextBillingDate: nextDue,
    category: 'EMI',
    isActive: true,
    isPrivate: false,
    totalInstallments: totalInstallments,
    paidInstallments: paidInstallments,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
}

/// Walks all live [RenderParagraph] nodes in the render tree (Phase 5.2 pattern)
/// and fails if any text is truncated (`didExceedMaxLines` / ellipsis) or
/// clipped inside its layout box or a non-scrollable ancestor clip.
void _assertNoTextClipOrEllipsis(
  WidgetTester tester, {
  required String contextLabel,
}) {
  final issues = <String>[];

  void visit(RenderObject node) {
    if (node is RenderParagraph && node.hasSize) {
      final plain = node.text.toPlainText().replaceAll('\n', '↵').trim();
      if (plain.isNotEmpty) {
        final boxSize = node.size;
        final textSize = node.textSize;
        if (boxSize.width > 0.1 && boxSize.height > 0.1) {
          if (node.didExceedMaxLines) {
            issues.add(
              'ELLIPSIS/MAXLINES on "$plain" '
              '(box=${boxSize.width.toStringAsFixed(1)}x${boxSize.height.toStringAsFixed(1)}, '
              'maxLines=${node.maxLines}, overflow=${node.overflow})',
            );
          } else if (textSize.width > boxSize.width + 1.0 ||
              textSize.height > boxSize.height + 1.0) {
            issues.add(
              'TEXT_CLIP on "$plain" '
              '(text=${textSize.width.toStringAsFixed(1)}x${textSize.height.toStringAsFixed(1)} > '
              'box=${boxSize.width.toStringAsFixed(1)}x${boxSize.height.toStringAsFixed(1)})',
            );
          } else {
            RenderObject? parent = node.parent;
            while (parent != null) {
              if (parent is RenderAbstractViewport) break;
              if (parent is RenderClipRect ||
                  parent is RenderClipRRect ||
                  parent is RenderClipPath) {
                if (parent is RenderBox && parent.hasSize) {
                  final topLeft = node.localToGlobal(
                    Offset.zero,
                    ancestor: parent,
                  );
                  final bottomRight = node.localToGlobal(
                    Offset(boxSize.width, boxSize.height),
                    ancestor: parent,
                  );
                  final pSize = parent.size;
                  if (bottomRight.dx > pSize.width + 1.5 || topLeft.dx < -1.5) {
                    issues.add(
                      'CLIP_X on "$plain" '
                      '(${topLeft.dx.toStringAsFixed(1)}..${bottomRight.dx.toStringAsFixed(1)} '
                      'in ${pSize.width.toStringAsFixed(1)})',
                    );
                    break;
                  }
                }
              }
              parent = parent.parent;
            }
          }
        }
      }
    }
    node.visitChildren(visit);
  }

  visit(tester.binding.renderViews.first);
  expect(issues, isEmpty, reason: '$contextLabel:\n${issues.join('\n')}');
}

List<Override> _buildFixtureOverrides({
  bool hasPartner = true,
  double? monthlyBudget = 50000,
  V3HomePhotoState photoState = const V3HomePhotoState(),
  _MutableHomePhotoNotifier? photoNotifier,
  bool isEditing = false,
  Stream<List<LocalExpense>>? expensesStream,
  List<LocalExpense>? expenses,
  Stream<List<LocalSubscription>>? subscriptionsStream,
  List<LocalSubscription>? subscriptions,
  Stream<List<LocalCalendarEvent>>? calendarStream,
  List<LocalCalendarEvent>? calendarEvents,
  Stream<List<LocalHabit>>? habitsStream,
  List<LocalHabit>? habits,
  Stream<List<LocalHabitCheckin>>? checkinsStream,
  List<LocalHabitCheckin>? checkins,
  Stream<List<LocalList>>? listsStream,
  List<LocalList>? lists,
  Stream<List<LocalListItem>>? listItemsStream,
  List<LocalListItem>? listItems,
  SubscriptionController? subController,
  CommitmentsController? commitmentsController,
  HabitController? habitController,
  ListController? listController,
}) {
  final defaultHabit = LocalHabit(
    id: 'hab_read',
    homeId: 'home_a11y',
    name: 'Read before bed',
    cadence: 'daily',
    targetDaysPerWeek: 7,
    isArchived: false,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
  final defaultWalk = LocalHabit(
    id: 'hab_walk',
    homeId: 'home_a11y',
    name: 'Morning walk',
    cadence: 'daily',
    targetDaysPerWeek: 7,
    isArchived: false,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
  final defaultCheckins = List<LocalHabitCheckin>.generate(17, (i) {
    final day = DateTime(2026, 10, 20 - i);
    return LocalHabitCheckin(
      id: 'chk_$i',
      homeId: 'home_a11y',
      habitId: 'hab_read',
      memberId: 'user_priya',
      checkinDate: HabitStreakCalculator.formatDate(day),
      createdAt: day,
    );
  });
  final defaultList = LocalList(
    id: 'list_1',
    homeId: 'home_a11y',
    name: 'General',
    isArchived: false,
    createdAt: _kEveningNow,
    createdBy: 'user_priya',
  );
  final defaultItems = <LocalListItem>[
    LocalListItem(
      id: 'item_1',
      homeId: 'home_a11y',
      listId: 'list_1',
      title: 'Dishwasher tablets',
      isCompleted: false,
      owner: 'user_rohan',
      createdAt: _kEveningNow,
      createdBy: 'user_rohan',
    ),
    LocalListItem(
      id: 'item_2',
      homeId: 'home_a11y',
      listId: 'list_1',
      title: 'Gas cylinder',
      isCompleted: false,
      owner: 'user_priya',
      createdAt: _kEveningNow,
      createdBy: 'user_priya',
    ),
  ];

  return <Override>[
    // V3.7m: Home now reads the Time rows; these tests keep the v2 lists.
    v3TimeSourcesProvider.overrideWithValue(const AsyncValue.loading()),
    v3TimeAsksProvider.overrideWith((ref) => Stream.value(const [])),
    appDatabaseProvider.overrideWithValue(_StubAppDatabase()),
    activeHomeProvider.overrideWith((ref) => Stream.value(_kHome)),
    checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    authProvider.overrideWith(
      () => _A11yAuthNotifier(
        const CoveUser(
          id: 'user_priya',
          email: 'priya@cove.test',
          displayName: 'Priya',
        ),
      ),
    ),
    activeHomeIdProvider.overrideWith(_A11yActiveHomeNotifier.new),
    activeHomeHasPartnerProvider.overrideWith(
      () => _A11yHasPartnerNotifier(hasPartner),
    ),
    userProfileProvider.overrideWith(
      () => _A11yUserProfileNotifier(
        const UserProfileState(displayName: 'Priya', email: 'priya@cove.test'),
      ),
    ),
    partnerProfileProvider.overrideWith(
      () => _A11yPartnerProfileNotifier(
        hasPartner
            ? const PartnerProfileState(
                displayName: 'Rohan',
                userId: 'user_rohan',
              )
            : const PartnerProfileState(),
      ),
    ),
    monthlyBudgetProvider.overrideWith(
      () => _A11yMonthlyBudgetNotifier(monthlyBudget),
    ),
    v3HomePhotoProvider.overrideWith(
      () => photoNotifier ?? _MutableHomePhotoNotifier(photoState),
    ),
    v3HomeEditingProvider.overrideWith(
      () => _A11yHomeEditingNotifier(isEditing),
    ),
    activeHomeExpensesProvider.overrideWith(
      (ref) =>
          expensesStream ??
          Stream.value(
            expenses ??
                <LocalExpense>[
                  LocalExpense(
                    id: 'exp_1',
                    homeId: 'home_a11y',
                    title: 'Monthly spends',
                    amount: 38400,
                    currency: 'INR',
                    paidBy: 'user_priya',
                    splitRatio: 0.5,
                    isTransfer: false,
                    expenseDate: _kEveningNow,
                    createdAt: _kEveningNow,
                  ),
                ],
          ),
    ),
    activeHomeSubscriptionsProvider.overrideWith(
      (ref) =>
          subscriptionsStream ??
          Stream.value(
            subscriptions ??
                <LocalSubscription>[
                  _makeBill(
                    id: 'sub_car',
                    name: 'Car insurance',
                    amount: 3600,
                    due: DateTime(2026, 10, 22),
                  ),
                  _makeBill(
                    id: 'sub_rent',
                    name: 'House rent & utilities',
                    amount: 142400,
                    due: DateTime(2026, 11, 2),
                  ),
                  _makeEmi(
                    id: 'emi_wedding',
                    name: 'Wedding loan',
                    amount: 55000,
                    nextDue: DateTime(2026, 11, 5),
                    totalInstallments: 60,
                    paidInstallments: 26,
                  ),
                ],
          ),
    ),
    activeHomeCalendarEventsProvider.overrideWith(
      (ref) =>
          calendarStream ??
          Stream.value(
            calendarEvents ??
                <LocalCalendarEvent>[
                  LocalCalendarEvent(
                    id: 'ev_1',
                    homeId: 'home_a11y',
                    title: 'Call with Amma',
                    startTime: DateTime(2026, 10, 21, 19, 0),
                    endTime: DateTime(2026, 10, 21, 19, 30),
                    isAllDay: false,
                    owner: 'both',
                    createdBy: 'user_priya',
                    createdAt: _kEveningNow,
                  ),
                ],
          ),
    ),
    activeHomeRoutinesProvider.overrideWith(
      (ref) => Stream.value(const <Routine>[]),
    ),
    activeHomeAllRoutineEventsProvider.overrideWith(
      (ref) => Stream.value(const <RoutineEvent>[]),
    ),
    activeHomeHabitsProvider.overrideWith(
      (ref) =>
          habitsStream ??
          Stream.value(habits ?? <LocalHabit>[defaultHabit, defaultWalk]),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWith(
      (ref) => checkinsStream ?? Stream.value(checkins ?? defaultCheckins),
    ),
    activeHomeListsProvider.overrideWith(
      (ref) => listsStream ?? Stream.value(lists ?? <LocalList>[defaultList]),
    ),
    activeHomeAllListItemsProvider.overrideWith(
      (ref) => listItemsStream ?? Stream.value(listItems ?? defaultItems),
    ),
    activeHomeOutboxProvider.overrideWith((ref) => Stream.value(const [])),
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    listControllerProvider.overrideWithValue(
      listController ?? _RecordingListController(),
    ),
    habitControllerProvider.overrideWithValue(
      habitController ?? _RecordingHabitController(),
    ),
    v3HabitWriterProvider.overrideWithValue(
      habitController is V3HabitWriter
          ? habitController as V3HabitWriter
          : _RecordingHabitController(),
    ),
    subscriptionControllerProvider.overrideWithValue(
      subController ?? _RecordingSubController(),
    ),
    commitmentsControllerProvider.overrideWithValue(
      commitmentsController ?? _RecordingCommitmentsController(),
    ),
    coveEmitActionProvider.overrideWithValue(
      ({
        required String eventType,
        required Map<String, dynamic> payload,
        String? targetHomeId,
      }) async {},
    ),
  ];
}

List<SemanticsNode> _collectSemanticsInTraversalOrder(SemanticsNode root) {
  final visited = <SemanticsNode>[];
  void walk(SemanticsNode node) {
    if (node.isInvisible || node.flagsCollection.isHidden) return;
    visited.add(node);
    final children = node.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    );
    for (final child in children) {
      walk(child);
    }
  }

  walk(root);
  return visited;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SelectedHomeHabitIdNotifier.resetTestState();
    V3HomeLayoutNotifier.resetTestState();
    V3HomePhotoNotifier.resetTestState();
  });

  group('V3.1g.1 — Text at 200% reflow & mono scale floor', () {
    testWidgets(
      'every Home state and Home sheet reflows at 1.3x and 2.0x across 320 / 411 / 840 with zero text clip or ellipsis',
      (tester) async {
        final photo = await _createTestPhoto(tester);
        final widths = <(String, Size)>[
          ('320dp', CoveWidth.cover),
          ('411dp', CoveWidth.phone),
          ('840dp', CoveWidth.wide),
        ];
        final scales = <double>[1.3, 2.0];

        final slippedEmi = _makeEmi(
          id: 'emi_slipped',
          name: 'Wedding loan',
          amount: 25201,
          nextDue: DateTime(2026, 10, 25),
          totalInstallments: 60,
          paidInstallments: 26,
        );
        final oldestBill = _makeBill(
          id: 'bill_old',
          name: 'Car insurance & roadside protection',
          amount: 3600,
          due: DateTime(2026, 10, 20),
        );

        final scenarios = <({
          String name,
          DateTime now,
          List<Override> overrides,
          Future<void> Function(WidgetTester)? openSheet,
        })>[
          (
            name: 'today_populated',
            now: _kEveningNow,
            overrides: _buildFixtureOverrides(
              photoState: V3HomePhotoState(imageOverride: photo),
            ),
            openSheet: null,
          ),
          (
            name: 'day_one_empty',
            now: _kEveningNow,
            overrides: _buildFixtureOverrides(
              hasPartner: false,
              monthlyBudget: null,
              expenses: const <LocalExpense>[],
              subscriptions: const <LocalSubscription>[],
              calendarEvents: const <LocalCalendarEvent>[],
              habits: const <LocalHabit>[],
              checkins: const <LocalHabitCheckin>[],
              lists: const <LocalList>[],
              listItems: const <LocalListItem>[],
            ),
            openSheet: null,
          ),
          (
            name: 'missed_payment_multi',
            now: DateTime(2026, 10, 26, 9, 40),
            overrides: _buildFixtureOverrides(
              photoState: V3HomePhotoState(imageOverride: photo),
              subscriptions: <LocalSubscription>[oldestBill, slippedEmi],
            ),
            openSheet: null,
          ),
          (
            name: 'over_budget',
            now: DateTime(2026, 10, 30, 8, 10),
            overrides: _buildFixtureOverrides(
              expenses: <LocalExpense>[
                LocalExpense(
                  id: 'exp_over',
                  homeId: 'home_a11y',
                  title: 'Over budget spends',
                  amount: 54900,
                  currency: 'INR',
                  paidBy: 'user_priya',
                  splitRatio: 0.5,
                  isTransfer: false,
                  expenseDate: DateTime(2026, 10, 29),
                  createdAt: DateTime(2026, 10, 29),
                ),
              ],
            ),
            openSheet: null,
          ),
          (
            name: 'month_end_all_paid',
            now: DateTime(2026, 11, 1, 10, 20),
            overrides: _buildFixtureOverrides(
              expenses: const <LocalExpense>[],
              subscriptions: <LocalSubscription>[
                _makeBill(
                  id: 'sub_rent_paid',
                  name: 'Rent',
                  amount: 146000,
                  due: DateTime(2026, 11, 2),
                ),
                _makeEmi(
                  id: 'emi_wedding',
                  name: 'Wedding loan',
                  amount: 55000,
                  nextDue: DateTime(2026, 11, 5),
                  totalInstallments: 60,
                  paidInstallments: 26,
                ),
              ],
            ),
            openSheet: null,
          ),
          (
            name: 'edit_home',
            now: _kEveningNow,
            overrides: _buildFixtureOverrides(
              photoState: V3HomePhotoState(imageOverride: photo),
              isEditing: true,
            ),
            openSheet: null,
          ),
          (
            name: 'add_widget_sheet',
            now: _kEveningNow,
            overrides: _buildFixtureOverrides(isEditing: true),
            openSheet: (tester) async {
              final tile = find.byKey(V3Home.addWidgetTileKey);
              await tester.ensureVisible(tile);
              await tester.pumpAndSettle();
              await tester.tap(tile);
              await tester.pumpAndSettle();
            },
          ),
          (
            name: 'habit_streak_sheet',
            now: _kEveningNow,
            overrides: _buildFixtureOverrides(),
            openSheet: (tester) async {
              final picker = find.byKey(V3HabitWidget.pickerButtonKey);
              await tester.ensureVisible(picker);
              await tester.pumpAndSettle();
              await tester.tap(picker);
              await tester.pumpAndSettle();
            },
          ),
        ];

        for (final scenario in scenarios) {
          for (final (widthLabel, size) in widths) {
            for (final scale in scales) {
              await tester.binding.setSurfaceSize(size);
              await withClock(Clock.fixed(scenario.now), () async {
                await tester.pumpWidget(
                  ProviderScope(
                    key: UniqueKey(),
                    overrides: scenario.overrides,
                    child: MediaQuery(
                      data: MediaQueryData(
                        size: size,
                        textScaler: TextScaler.linear(scale),
                        disableAnimations: true,
                      ),
                      child: MaterialApp(
                        debugShowCheckedModeBanner: false,
                        theme: buildV3GoldenTheme(),
                        home: V3Shell(
                          selected: V3NavPlace.home,
                          onSelect: (_) {},
                          onAdd: () {},
                        ),
                      ),
                    ),
                  ),
                );
                await tester.pumpAndSettle();

                if (scenario.openSheet != null) {
                  await scenario.openSheet!(tester);
                }

                expect(
                  tester.takeException(),
                  isNull,
                  reason: '${scenario.name} @ $widthLabel ${scale}x overflowed',
                );
                _assertNoTextClipOrEllipsis(
                  tester,
                  contextLabel: '${scenario.name} @ $widthLabel ${scale}x',
                );
              });
            }
          }
        }

        await tester.binding.setSurfaceSize(null);
      },
    );

    testWidgets(
      'V3MonoFloorBox scales mono figures down only to minScale floor and then wraps caption without truncating digits',
      (tester) async {
        final renderKey = GlobalKey();

        Widget buildSample({required double width, required double textScale}) {
          return MaterialApp(
            theme: buildV3GoldenTheme(),
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(411, 800),
                textScaler: TextScaler.linear(textScale),
              ),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: width,
                    child: V3MonoFloorBox.figureWithCaption(
                      key: renderKey,
                      minScale: 0.70,
                      figure: const CoveAmount(
                        amount: 38400,
                        compact: true,
                        style: V3Text.monoWidget,
                        color: V3Colors.ink,
                      ),
                      caption: Text(
                        'of ₹50K budget',
                        style: V3Text.small.copyWith(color: V3Colors.graphite),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        // 1. Roomy box at 1.0x: full scale (1.0), inline without wrapping.
        await tester.pumpWidget(buildSample(width: 280, textScale: 1.0));
        await tester.pumpAndSettle();
        var ro =
            renderKey.currentContext!.findRenderObject()!
                as RenderV3MonoFloorBox;
        expect(ro.effectiveFigureScale, equals(1.0));
        expect(ro.didWrapCaption, isFalse);
        _assertNoTextClipOrEllipsis(tester, contextLabel: 'floor roomy 1.0x');

        // 2. Tighter box where inline pair fits between 0.70 and 1.0: scales
        //    down smoothly without dropping below 0.70.
        await tester.pumpWidget(buildSample(width: 155, textScale: 1.0));
        await tester.pumpAndSettle();
        ro =
            renderKey.currentContext!.findRenderObject()!
                as RenderV3MonoFloorBox;
        expect(ro.effectiveFigureScale, greaterThanOrEqualTo(0.70));
        expect(ro.effectiveFigureScale, lessThan(1.0));
        expect(ro.didWrapCaption, isFalse);

        // 3. At 2.0x inside a 210dp box: inline pair would drop below 0.70, so
        //    V3MonoFloorBox wraps the caption onto line 2 while keeping the
        //    mono figure >= 0.70 with zero digit truncation!
        await tester.pumpWidget(buildSample(width: 210, textScale: 2.0));
        await tester.pumpAndSettle();
        ro =
            renderKey.currentContext!.findRenderObject()!
                as RenderV3MonoFloorBox;
        expect(ro.didWrapCaption, isTrue);
        expect(ro.effectiveFigureScale, greaterThanOrEqualTo(0.70));
        expect(find.text('₹38.4K', findRichText: true), findsOneWidget);
        _assertNoTextClipOrEllipsis(tester, contextLabel: 'floor wrapped 2.0x');
      },
    );
  });

  group('V3.1g.2 — Responsive breakpoints (320dp, <300dp, 840dp CoveMaxWidth)', () {
    testWidgets(
      'stays two columns down to 320dp and 300dp, collapses to one column below 300dp, and centres in CoveMaxWidth at 840dp',
      (tester) async {
        Future<void> pumpAtWidth(double width) async {
          final size = Size(width, 900);
          await tester.binding.setSurfaceSize(size);
          await withClock(Clock.fixed(_kEveningNow), () async {
            await tester.pumpWidget(
              ProviderScope(
                key: UniqueKey(),
                overrides: _buildFixtureOverrides(),
                child: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: const TextScaler.linear(1.0),
                    disableAnimations: true,
                  ),
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildV3GoldenTheme(),
                    home: V3Shell(
                      selected: V3NavPlace.home,
                      onSelect: (_) {},
                      onAdd: () {},
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
          });
        }

        // 1. 320dp (Fold folded): two columns (134dp each, 12dp gap).
        await pumpAtWidth(320);
        var spentRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)),
        );
        var billsRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
        );
        expect(spentRect.left, closeTo(20.0, 0.01));
        expect(spentRect.width, closeTo(134.0, 0.01));
        expect(billsRect.left, closeTo(166.0, 0.01));
        expect(billsRect.width, closeTo(134.0, 0.01));
        expect(spentRect.top, closeTo(billsRect.top, 0.01));
        _assertNoTextClipOrEllipsis(tester, contextLabel: '320dp 1x');

        // 2. 300dp exact boundary: still two columns (124dp each, 12dp gap).
        await pumpAtWidth(300);
        spentRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)),
        );
        billsRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
        );
        expect(spentRect.width, closeTo(124.0, 0.01));
        expect(billsRect.left, closeTo(156.0, 0.01));
        expect(spentRect.top, closeTo(billsRect.top, 0.01));

        // 3. Below 300dp (280dp): collapses cleanly to one column!
        await pumpAtWidth(280);
        spentRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)),
        );
        billsRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
        );
        expect(spentRect.left, closeTo(20.0, 0.01));
        expect(spentRect.width, closeTo(240.0, 0.01));
        expect(billsRect.left, closeTo(20.0, 0.01));
        expect(billsRect.width, closeTo(240.0, 0.01));
        expect(billsRect.top - spentRect.bottom, closeTo(12.0, 0.01));
        _assertNoTextClipOrEllipsis(tester, contextLabel: '280dp <300 1x');

        // 4. 840dp wide: uses CoveMaxWidth (420dp centred at 210..630), same
        //    two-column grid (204dp + 12dp + 204dp), nav centred underneath.
        await pumpAtWidth(840);
        expect(find.byType(CoveMaxWidth), findsWidgets);
        spentRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.spent)),
        );
        billsRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.bills)),
        );
        final nextPlanRect = tester.getRect(
          find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.nextPlan)),
        );
        final navBarRect = tester.getRect(find.byKey(V3Nav.barKey));
        final addBtnRect = tester.getRect(find.byKey(V3Nav.addKey));

        expect(spentRect.left, closeTo(210.0, 0.01));
        expect(spentRect.width, closeTo(204.0, 0.01));
        expect(billsRect.left, closeTo(426.0, 0.01));
        expect(billsRect.width, closeTo(204.0, 0.01));
        expect(billsRect.right, closeTo(630.0, 0.01));
        expect(nextPlanRect.left, closeTo(210.0, 0.01));
        expect(nextPlanRect.width, closeTo(420.0, 0.01));
        expect(navBarRect.left, closeTo(210.0, 0.01));
        expect(addBtnRect.right, closeTo(630.0, 0.01));
        _assertNoTextClipOrEllipsis(tester, contextLabel: '840dp wide 1x');

        await tester.binding.setSurfaceSize(null);
      },
    );
  });

  group('V3.1g.3 — Screen reader reading order, single widget focus stops, excluded charts & nav announcements', () {
    testWidgets(
      'traverses headline -> state card -> widgets in custom layout order -> Edit Home, with one focus stop per widget and charts excluded',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 1800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final semanticsHandle = tester.ensureSemantics();
        try {
          final photo = await _createTestPhoto(tester);
          final slippedEmi = _makeEmi(
            id: 'emi_wedding',
            name: 'Wedding loan',
            amount: 25201,
            nextDue: DateTime(2026, 10, 25),
            totalInstallments: 60,
            paidInstallments: 26,
          );
          final carBill = _makeBill(
            id: 'sub_car',
            name: 'Car insurance',
            amount: 3600,
            due: DateTime(2026, 10, 28),
          );
          final subCtrl = _RecordingSubController();
          final commitCtrl = _RecordingCommitmentsController();
          final habitCtrl = _RecordingHabitController();
          final listCtrl = _RecordingListController();

          // Custom layout order deliberately puts tall Habit first alongside
          // stacked Loan-free + Photo, followed by Spent, Bills, To-do, Next plan.
          const customOrder = <HomeWidgetKind>[
            HomeWidgetKind.habit,
            HomeWidgetKind.loanFree,
            HomeWidgetKind.photo,
            HomeWidgetKind.spent,
            HomeWidgetKind.bills,
            HomeWidgetKind.todo,
            HomeWidgetKind.nextPlan,
          ];

          final missedNow = DateTime(2026, 10, 26, 18, 30);
          await withClock(Clock.fixed(missedNow), () async {
            await tester.pumpWidget(
              ProviderScope(
                overrides: _buildFixtureOverrides(
                  photoState: V3HomePhotoState(imageOverride: photo),
                  subscriptions: <LocalSubscription>[slippedEmi, carBill],
                  calendarEvents: <LocalCalendarEvent>[
                    LocalCalendarEvent(
                      id: 'ev_1',
                      homeId: 'home_a11y',
                      title: 'Call with Amma',
                      startTime: DateTime(2026, 10, 26, 19, 0),
                      endTime: DateTime(2026, 10, 26, 19, 30),
                      isAllDay: false,
                      owner: 'both',
                      createdBy: 'user_priya',
                      createdAt: missedNow,
                    ),
                  ],
                  subController: subCtrl,
                  commitmentsController: commitCtrl,
                  habitController: habitCtrl,
                  listController: listCtrl,
                ),
                child: MediaQuery(
                  data: const MediaQueryData(
                    size: Size(393, 1800),
                    textScaler: TextScaler.linear(1.0),
                    disableAnimations: true,
                  ),
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildV3GoldenTheme(),
                    home: Scaffold(
                      backgroundColor: V3Colors.bg,
                      body: const V3Home(widgetOrder: customOrder),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            // 1. Verify charts & tick bars are rendered visually in the tree...
            expect(find.byType(V3TickBar), findsOneWidget);
            expect(find.byType(V3TimeStrip), findsOneWidget);
            expect(find.byType(V3DayRing), findsOneWidget);
            expect(find.byType(V3WeekDots), findsOneWidget);
            expect(find.byType(V3Candles), findsOneWidget);

            // ...yet excluded from separate focus stops (each chart resolves up
            // to its enclosing widget's single sentence!).
            expect(
              tester.getSemantics(find.byType(V3TickBar)).label,
              startsWith('Spent ₹38.4K of ₹50K budget'),
            );
            expect(
              tester.getSemantics(find.byType(V3TimeStrip)).label,
              startsWith('Next plan: Call with Amma'),
            );
            expect(
              tester.getSemantics(find.byType(V3DayRing)).label,
              startsWith('Habit: Read before bed'),
            );
            expect(
              tester.getSemantics(find.byType(V3WeekDots)).label,
              startsWith('Habit: Read before bed'),
            );
            expect(
              tester.getSemantics(find.byType(V3Candles)).label,
              startsWith('Loan-free in '),
            );

            // 2. Verify each of the 7 widgets has EXACTLY ONE focusable node
            //    with its tap action inside its slot!
            for (final kind in customOrder) {
              final slotNode = tester.getSemantics(
                find.byKey(V3HomeGrid.slotKey(kind)),
              );
              final descendants = _collectSemanticsInTraversalOrder(slotNode);
              final focusStops = descendants
                  .where(
                    (n) =>
                        n.getSemanticsData().hasAction(SemanticsAction.tap) ||
                        n.flagsCollection.isButton,
                  )
                  .toList();
              expect(
                focusStops,
                hasLength(1),
                reason: '$kind must be a single screen-reader focus stop',
              );
              expect(
                focusStops.single
                    .getSemanticsData()
                    .hasAction(SemanticsAction.tap),
                isTrue,
                reason: '$kind focus stop must expose primary tap action',
              );
            }

            // 3. Verify strict traversal order:
            //    headline -> state card -> widgets in customOrder -> Edit Home.
            SemanticsNode rootNode = tester.getSemantics(
              find.byKey(V3Home.pageKey),
            );
            while (rootNode.parent != null) {
              rootNode = rootNode.parent!;
            }
            final orderedLabels = _collectSemanticsInTraversalOrder(rootNode)
                .map((n) => n.label.trim())
                .where((l) => l.isNotEmpty)
                .toList();

            int indexMatching(Pattern pattern) {
              final idx = orderedLabels.indexWhere((l) => l.contains(pattern));
              expect(
                idx,
                greaterThanOrEqualTo(0),
                reason: 'Expected label matching $pattern in $orderedLabels',
              );
              return idx;
            }

            final headlineIdx = indexMatching('One EMI slipped by. Sort it today.');
            final stateCardIdx = indexMatching(
              'Missed payment, Wedding loan EMI, ₹25,201',
            );
            final stateMarkBtnIdx = indexMatching('Mark it paid, Wedding loan');
            final habitIdx = indexMatching('Habit: Read before bed');
            final loanFreeIdx = indexMatching('Loan-free in ');
            final photoIdx = indexMatching('Photo of the two of you on Home.');
            final spentIdx = indexMatching('Spent ₹38.4K of ₹50K budget');
            final billsIdx = indexMatching('Bills: ₹3.6K left of ₹3.6K');
            final todoIdx = indexMatching(
              'To-do: 2 open, Dishwasher tablets and Gas cylinder.',
            );
            final nextPlanIdx = indexMatching('Next plan: Call with Amma');
            final editHomeIdx = indexMatching('Edit Home');

            expect(headlineIdx, lessThan(stateCardIdx));
            expect(stateCardIdx, lessThan(stateMarkBtnIdx));
            expect(stateMarkBtnIdx, lessThan(habitIdx));
            expect(habitIdx, lessThan(loanFreeIdx));
            expect(loanFreeIdx, lessThan(photoIdx));
            expect(photoIdx, lessThan(spentIdx));
            expect(spentIdx, lessThan(billsIdx));
            expect(billsIdx, lessThan(todoIdx));
            expect(todoIdx, lessThan(nextPlanIdx));
            expect(nextPlanIdx, lessThan(editHomeIdx));

            // 4. Invoke CustomSemanticsActions on Bills, Habit, and To-do!
            int customActionIdFor(Finder widgetFinder, String label) {
              final data = tester.getSemantics(widgetFinder).getSemanticsData();
              for (final id in data.customSemanticsActionIds ?? const <int>[]) {
                if (CustomSemanticsAction.getAction(id)?.label == label) {
                  return id;
                }
              }
              fail('Missing CustomSemanticsAction "$label" on $widgetFinder');
            }

            tester.semantics.performAction(
              find.semantics.byLabel(RegExp(r'^Bills: ₹3\.6K')),
              SemanticsAction.customAction,
              args: customActionIdFor(
                find.byKey(V3BillsWidget.cardKey),
                'Mark Car insurance paid',
              ),
            );
            await tester.pumpAndSettle();
            expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);
            await tester.tap(find.byKey(V3DidYouPaySheet.yesButtonKey));
            await tester.pumpAndSettle();
            expect(commitCtrl.markedIds, equals(<String>['sub_car']));

            tester.semantics.performAction(
              find.semantics.byLabel(RegExp(r'^Habit: Read before bed')),
              SemanticsAction.customAction,
              args: customActionIdFor(
                find.byKey(V3HabitWidget.cardKey),
                'Mark Read before bed done for today',
              ),
            );
            await tester.pumpAndSettle();
            expect(habitCtrl.toggles, equals(<(String, bool)>[('hab_read', true)]));

            tester.semantics.performAction(
              find.semantics.byLabel(RegExp(r'^To-do: 2 open')),
              SemanticsAction.customAction,
              args: customActionIdFor(
                find.byKey(V3TodoWidget.cardKey),
                'Complete Dishwasher tablets',
              ),
            );
            await tester.pumpAndSettle();
            expect(listCtrl.toggles, equals(<(String, bool)>[('item_1', true)]));
          });
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'V3Nav exposes selected state, announces newly selected places, and scrolls Home to top on active-tab tap',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final announcements = <String>[];
        tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
          SystemChannels.accessibility,
          (Object? message) async {
            if (message is Map && message['type'] == 'announce') {
              final data = message['data'];
              if (data is Map && data['message'] is String) {
                announcements.add(data['message'] as String);
              }
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger
              .setMockDecodedMessageHandler<Object?>(
            SystemChannels.accessibility,
            null,
          );
        });

        final semanticsHandle = tester.ensureSemantics();
        try {
          var selectedPlace = V3NavPlace.home;
          await withClock(Clock.fixed(_kEveningNow), () async {
            await tester.pumpWidget(
              ProviderScope(
                overrides: _buildFixtureOverrides(),
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return MediaQuery(
                      data: const MediaQueryData(
                        size: Size(393, 700),
                        textScaler: TextScaler.linear(1.0),
                        disableAnimations: true,
                      ),
                      child: MaterialApp(
                        debugShowCheckedModeBanner: false,
                        theme: buildV3GoldenTheme(),
                        home: V3Shell(
                          selected: selectedPlace,
                          onSelect: (next) =>
                              setState(() => selectedPlace = next),
                          onAdd: () {},
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
            await tester.pumpAndSettle();

            // 1. Home is selected initially; scroll down and tap Home again -> scrolls back to 0!
            expect(
              tester.getSemantics(find.byKey(V3Nav.placeKey(V3NavPlace.home))),
              matchesSemantics(
                isButton: true,
                hasSelectedState: true,
                isSelected: true,
                hasEnabledState: true,
                isEnabled: true,
                hasTapAction: true,
                label: 'Home',
              ),
            );

            final scrollable = tester.state<ScrollableState>(
              find.descendant(
                of: find.byKey(V3Home.pageKey),
                matching: find.byType(Scrollable),
              ),
            );
            scrollable.position.jumpTo(180.0);
            await tester.pump();
            expect(scrollable.position.pixels, closeTo(180.0, 0.5));

            await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.home)));
            await tester.pumpAndSettle();
            expect(scrollable.position.pixels, closeTo(0.0, 0.5));

            // 2. Tap Money -> selected flag moves to Money AND announces 'Money, selected'!
            await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)));
            await tester.pumpAndSettle();

            expect(
              tester.getSemantics(find.byKey(V3Nav.placeKey(V3NavPlace.money))),
              matchesSemantics(
                isButton: true,
                hasSelectedState: true,
                isSelected: true,
                hasEnabledState: true,
                isEnabled: true,
                hasTapAction: true,
                label: 'Money',
              ),
            );
            expect(
              tester
                  .getSemantics(find.byKey(V3Nav.placeKey(V3NavPlace.home)))
                  .flagsCollection
                  .isSelected,
              equals(ui.Tristate.isFalse),
            );
            expect(announcements, contains('Money, selected'));
          });
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });

  group('V3.1g.4 — Reduce Motion, Bold Text & accessibility guidelines', () {
    testWidgets(
      'honours Reduce Motion (zero-duration nav indicator & chart transitions) and boldText across Home',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 1800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final semanticsHandle = tester.ensureSemantics();
        try {
          var selectedPlace = V3NavPlace.home;
          await withClock(Clock.fixed(_kEveningNow), () async {
            await tester.pumpWidget(
              ProviderScope(
                overrides: _buildFixtureOverrides(
                  subscriptions: <LocalSubscription>[
                    _makeEmi(
                      id: 'emi_slipped',
                      name: 'Wedding loan',
                      amount: 25201,
                      nextDue: DateTime(2026, 10, 20),
                      totalInstallments: 60,
                      paidInstallments: 26,
                    ),
                    _makeBill(
                      id: 'sub_car',
                      name: 'Car insurance',
                      amount: 3600,
                      due: DateTime(2026, 10, 22),
                    ),
                  ],
                ),
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return MediaQuery(
                      data: const MediaQueryData(
                        size: Size(393, 1800),
                        textScaler: TextScaler.linear(1.0),
                        boldText: true,
                        disableAnimations: true,
                      ),
                      child: MaterialApp(
                        debugShowCheckedModeBanner: false,
                        theme: buildV3GoldenTheme(),
                        home: V3Shell(
                          selected: selectedPlace,
                          onSelect: (p) => setState(() => selectedPlace = p),
                          onAdd: () {},
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
            await tester.pump();

            // 1. Bold text applies FontWeight.w700 across headline, CoveAmount,
            //    MissedPaymentCard, and widget RichText spans with zero clipping!
            _assertNoTextClipOrEllipsis(tester, contextLabel: 'boldText 1.0x');

            final headlineRichTexts = tester.widgetList<RichText>(
              find.descendant(
                of: find.byType(V3HomeHeadline),
                matching: find.byType(RichText),
              ),
            );
            expect(headlineRichTexts, isNotEmpty);
            for (final rt in headlineRichTexts) {
              final span = rt.text as TextSpan;
              for (final child in span.children ?? const <InlineSpan>[]) {
                if (child is TextSpan && child.style != null) {
                  expect(child.style!.fontWeight, equals(FontWeight.w700));
                }
              }
            }

            final spentAmountRich = tester.widget<RichText>(
              find.descendant(
                of: find.byKey(V3SpentWidget.amountKey),
                matching: find.byType(RichText),
              ),
            );
            expect(spentAmountRich.text.style?.fontWeight, equals(FontWeight.w700));

            // 2. Tap target & labeled tap target guidelines pass!
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

            // 3. Reduce Motion: tapping Time snaps V3Nav indicator on the very
            //    next single frame (0ms) without intermediate animation frames!
            final beforeLeft =
                tester.getRect(find.byKey(V3Nav.indicatorKey)).left;
            await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.more)));
            await tester.pump(); // single pump, NOT pumpAndSettle!
            final afterOneFrameLeft =
                tester.getRect(find.byKey(V3Nav.indicatorKey)).left;
            await tester.pump(const Duration(milliseconds: 500));
            final settledLeft =
                tester.getRect(find.byKey(V3Nav.indicatorKey)).left;

            expect(afterOneFrameLeft, greaterThan(beforeLeft + 80.0));
            expect(afterOneFrameLeft, closeTo(settledLeft, 0.01));
          });
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });

  group('V3.1g.5 — Per-widget Riverpod provider rebuild isolation', () {
    testWidgets(
      'changing one widget data stream rebuilds ONLY that widget and never rebuilds V3HomeGrid or sibling widgets',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 1800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final photo1 = await _createTestPhoto(tester, tag: 'iso_photo_1');
        final photo2 = await _createTestPhoto(tester, tag: 'iso_photo_2');
        final photoNotifier = _MutableHomePhotoNotifier(
          V3HomePhotoState(imageOverride: photo1),
        );

        final expensesCtrl = StreamController<List<LocalExpense>>.broadcast();
        final checkinsCtrl =
            StreamController<List<LocalHabitCheckin>>.broadcast();
        final listItemsCtrl = StreamController<List<LocalListItem>>.broadcast();
        addTearDown(() async {
          await expensesCtrl.close();
          await checkinsCtrl.close();
          await listItemsCtrl.close();
        });

        final initialExpenses = <LocalExpense>[
          LocalExpense(
            id: 'exp_1',
            homeId: 'home_a11y',
            title: 'Groceries',
            amount: 12000,
            currency: 'INR',
            paidBy: 'user_priya',
            splitRatio: 0.5,
            isTransfer: false,
            expenseDate: _kEveningNow,
            createdAt: _kEveningNow,
          ),
        ];
        final initialCheckins = <LocalHabitCheckin>[
          LocalHabitCheckin(
            id: 'chk_yesterday',
            homeId: 'home_a11y',
            habitId: 'hab_read',
            memberId: 'user_priya',
            checkinDate: '2026-10-20',
            createdAt: DateTime(2026, 10, 20),
          ),
        ];
        final initialItems = <LocalListItem>[
          LocalListItem(
            id: 'item_1',
            homeId: 'home_a11y',
            listId: 'list_1',
            title: 'Dishwasher tablets',
            isCompleted: false,
            owner: 'user_rohan',
            createdAt: _kEveningNow,
            createdBy: 'user_rohan',
          ),
        ];

        const trackedWidgetTypes = <Type>{
          V3HomeGrid,
          V3SpentWidget,
          V3BillsWidget,
          V3NextPlanWidget,
          V3HabitWidget,
          V3TodoWidget,
          V3LoanFreeWidget,
          V3PhotoWidget,
        };

        await withClock(Clock.fixed(_kEveningNow), () async {
          final singleReadHabit = LocalHabit(
            id: 'hab_read',
            homeId: 'home_a11y',
            name: 'Read before bed',
            cadence: 'daily',
            targetDaysPerWeek: 7,
            isArchived: false,
            createdBy: 'user_priya',
            createdAt: DateTime(2026, 1, 1),
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: _buildFixtureOverrides(
                photoNotifier: photoNotifier,
                habits: <LocalHabit>[singleReadHabit],
                expensesStream: expensesCtrl.stream,
                checkinsStream: checkinsCtrl.stream,
                listItemsStream: listItemsCtrl.stream,
              ),
              child: MediaQuery(
                data: const MediaQueryData(
                  size: Size(393, 1800),
                  textScaler: TextScaler.linear(1.0),
                  disableAnimations: true,
                ),
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: buildV3GoldenTheme(),
                  home: const V3Home(),
                ),
              ),
            ),
          );
          expensesCtrl.add(initialExpenses);
          checkinsCtrl.add(initialCheckins);
          listItemsCtrl.add(initialItems);
          await tester.pumpAndSettle();

          expect(find.text('₹12K', findRichText: true), findsOneWidget);
          expect(find.text('1'), findsOneWidget);
          expect(find.text('1 OPEN', findRichText: true), findsOneWidget);

          Future<Set<Type>> captureRebuiltTypes(
            Future<void> Function() mutate,
          ) async {
            final rebuilt = <Type>{};
            final previousHook = debugOnRebuildDirtyWidget;
            debugOnRebuildDirtyWidget = (Element element, bool builtOnce) {
              final type = element.widget.runtimeType;
              if (trackedWidgetTypes.contains(type)) {
                rebuilt.add(type);
              }
            };
            try {
              await mutate();
              await tester.pump();
              await tester.pump();
            } finally {
              debugOnRebuildDirtyWidget = previousHook;
            }
            return rebuilt;
          }

          // 1. Add an expense -> ONLY V3SpentWidget rebuilds (V3HomeGrid = 0!).
          final afterExpense = await captureRebuiltTypes(() async {
            expensesCtrl.add(<LocalExpense>[
              ...initialExpenses,
              LocalExpense(
                id: 'exp_2',
                homeId: 'home_a11y',
                title: 'Dinner',
                amount: 2400,
                currency: 'INR',
                paidBy: 'user_rohan',
                splitRatio: 0.5,
                isTransfer: false,
                expenseDate: _kEveningNow,
                createdAt: _kEveningNow,
              ),
            ]);
          });
          expect(find.text('₹14.4K', findRichText: true), findsOneWidget);
          expect(afterExpense, equals(<Type>{V3SpentWidget}));

          // 2. Add a habit check-in -> ONLY V3HabitWidget rebuilds (V3HomeGrid = 0!).
          final afterCheckin = await captureRebuiltTypes(() async {
            checkinsCtrl.add(<LocalHabitCheckin>[
              ...initialCheckins,
              LocalHabitCheckin(
                id: 'chk_today',
                homeId: 'home_a11y',
                habitId: 'hab_read',
                memberId: 'user_priya',
                checkinDate: '2026-10-21',
                createdAt: _kEveningNow,
              ),
            ]);
          });
          expect(find.text('2'), findsOneWidget);
          expect(afterCheckin, equals(<Type>{V3HabitWidget}));

          // 3. Add a to-do item -> ONLY V3TodoWidget rebuilds (V3HomeGrid = 0!).
          final afterTodo = await captureRebuiltTypes(() async {
            listItemsCtrl.add(<LocalListItem>[
              ...initialItems,
              LocalListItem(
                id: 'item_2',
                homeId: 'home_a11y',
                listId: 'list_1',
                title: 'Coffee beans',
                isCompleted: false,
                owner: 'user_priya',
                createdAt: _kEveningNow,
                createdBy: 'user_priya',
              ),
            ]);
          });
          expect(find.text('2 OPEN', findRichText: true), findsOneWidget);
          expect(afterTodo, equals(<Type>{V3TodoWidget}));

          // 4. Update local photo -> ONLY V3PhotoWidget rebuilds (V3HomeGrid = 0!).
          final afterPhoto = await captureRebuiltTypes(() async {
            photoNotifier.setPhotoState(
              V3HomePhotoState(imageOverride: photo2, revision: 2),
            );
          });
          expect(afterPhoto, equals(<Type>{V3PhotoWidget}));
        });
      },
    );
  });
}
