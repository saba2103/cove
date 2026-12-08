// Phase 14 (V3.14j) accessibility and text-scale surfaces: the screens
// Phase 14 added or changed that were not already surfaces. Already
// surfaces (updated in V3.14a to V3.14i): the confirm and Discard pop-ups,
// the Time and Day pickers, Pause and Add to what's there?, the plan and
// routine sheets, the paper sheet, the category view and its delete pop-up.
//
// New here: item views (spend, bill, loan, goal, card, habit, to-do) and
// Edit spend in the same sheet, a Delete confirm with no frame, the Who
// picker, Pays from open under its row, and Categories with a row swiped
// open.
//
// Each surface runs the Flutter accessibility guidelines (tap targets,
// labelled tap targets, text contrast) via `screens_a11y_test.dart`, and the
// 1.3x / 2.0x overflow, clip and ellipsis guard via
// `test/golden/text_scale_52_golden_test.dart` (none is a golden id there).
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/more/v3_todo_sheets.dart';
import 'package:cove/v3/pickers/v3_choice_pickers.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/habits/v3_habit_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../v3/time/habits_harness.dart';
import '../v3/time/time_page_harness.dart' show kTimePageNow;
import 'a11y_harness.dart';

const V3AvatarPerson _saba = V3AvatarPerson(name: 'Saba');
const V3AvatarPerson _ancy = V3AvatarPerson(name: 'Ancy');

/// A pop-up's card drawn inline on its grey page (the route's fade is
/// tested in V3.14a; here the finished card is checked).
Widget _inline(Widget card) => Scaffold(
  backgroundColor: V3Colors.bg,
  body: Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
      child: card,
    ),
  ),
);

Widget _sheet(V3ItemPage page) => V3ToastHost(
  child: V3ItemSheetPreview(
    background: const ColoredBox(color: V3Colors.bg),
    page: page,
  ),
);

Future<void> Function(WidgetTester) _tapKey(Key key) => (tester) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
};

A11ySurface _screen(
  String id,
  String title,
  Widget Function() build, {
  List<Override> Function()? overrides,
  Future<void> Function(WidgetTester tester)? afterPump,
  required Clock clock,
  Map<A11yCheckKey, String> skips = const <A11yCheckKey, String>{},
}) => A11ySurface(
  skips: skips,
  id: id,
  title: title,
  category: 'Screens',
  build: build,
  overrides: overrides ?? () => const <Override>[],
  wrap: wrapInAppShellConstraint,
  afterPump: afterPump,
  clock: clock,
  modes: const <Brightness>[Brightness.light],
  themeOverride: buildV3GoldenTheme(),
);

final LocalListItem _todo = LocalListItem(
  id: 'todo_gas',
  homeId: 'home',
  listId: 'list_general',
  title: 'Gas cylinder',
  notes: 'Ask for the 14 kg one',
  dueDate: DateTime(2026, 10, 24),
  isCompleted: false,
  createdAt: DateTime(2026, 10, 20),
  createdBy: 'user_saba',
  owner: 'user_saba',
  estimateMinutes: 15,
);

final List<LocalList> _lists = [
  LocalList(
    id: 'list_general',
    homeId: 'home',
    name: 'General',
    isArchived: false,
    createdAt: DateTime(2026, 10, 1),
    createdBy: 'user_saba',
  ),
];

/// The Phase 14 screens.
List<A11ySurface> buildV3Phase14ScreenA11ySurfaces() {
  final spends = V3SpendFixtures.today();
  final commitments = V3CommitmentFixtures.today();
  final savings = V3SavingsFixtures.goalsOnly();
  final sips = V3SavingsFixtures.today();
  final accounts = V3AccountFixtures.today();
  return <A11ySurface>[
    _screen(
      'v3_14j_spend_view',
      'Spend view, a short item sheet (692:16547)',
      () => _sheet(V3SpendSheet.pageById('s1')),
      overrides: spends.providerOverrides,
      clock: Clock.fixed(spends.now),
    ),
    _screen(
      'v3_14j_spend_edit',
      'Edit spend in the same sheet (692:16751)',
      () => _sheet(V3SpendSheet.pageById('s1')),
      overrides: spends.providerOverrides,
      afterPump: _tapKey(V3SpendSheet.editButtonKey),
      clock: Clock.fixed(spends.now),
    ),
    _screen(
      'v3_14j_bill_view',
      'Bill view (692:20199)',
      () => _sheet(
        V3BillItem.page(
          commitments.subscriptions.firstWhere((s) => s.id == 'u9'),
        ),
      ),
      overrides: commitments.providerOverrides,
      clock: Clock.fixed(commitments.now),
    ),
    _screen(
      'v3_14j_loan_view',
      'Loan view, the tall sheet (692:22609)',
      () => _sheet(V3LoanItem.pageById('e1')),
      overrides: commitments.providerOverrides,
      clock: Clock.fixed(commitments.now),
    ),
    _screen(
      'v3_14j_goal_view',
      'Goal view (692:28704)',
      () => _sheet(
        V3GoalItem.pageById(V3SavingsFixture.giftGoalId, name: 'Gift'),
      ),
      overrides: savings.providerOverrides,
      clock: Clock.fixed(savings.now),
    ),
    _screen(
      'v3_14j_card_view',
      'Card view (692:44807)',
      () => _sheet(
        V3AccountItem.pageById(V3AccountFixture.cardRegaliaId, isCard: true),
      ),
      overrides: accounts.providerOverrides,
      clock: Clock.fixed(accounts.now),
    ),
    _screen(
      'v3_14j_habit_view',
      'Habit view (692:40063)',
      () => _sheet(V3HabitItem.page('h_walk', name: 'Morning walk')),
      overrides: () => habitsOverrides(writer: FakeHabitWriter()),
      clock: Clock.fixed(kTimePageNow),
    ),
    _screen(
      'v3_14j_todo_view',
      'To-do view (NO-FRAME, V3.14j)',
      () => _sheet(
        V3TodoItem.page(
          item: _todo,
          lists: _lists,
          viewerId: 'user_saba',
          partnerId: 'user_ancy',
          partnerName: 'Ancy',
          addedBy: 'you',
          today: DateTime(2026, 10, 21),
          onSave: (_) async => null,
          onDelete: () async {},
        ),
      ),
      clock: Clock.fixed(DateTime(2026, 10, 21, 18, 30)),
    ),
    _screen(
      'v3_14j_delete_confirm',
      'Delete this loan? (PROPOSED 2, NO-FRAME)',
      () => _inline(
        V3DeleteConfirm(
          kind: V3DeleteKind.loan,
          name: 'Car loan',
          onYes: () {},
          onNo: () {},
        ),
      ),
      clock: Clock.fixed(DateTime(2026, 10, 21, 18, 30)),
    ),
    _screen(
      'v3_14j_who_picker',
      'Who picker (692:45833)',
      () => _inline(
        Builder(
          builder: (c) => v3WhoPicker(
            c,
            current: V3WhoPick.both,
            you: _saba,
            partner: _ancy,
          ),
        ),
      ),
      clock: Clock.fixed(DateTime(2026, 10, 21, 18, 30)),
      skips: const {
        (Brightness.light, A11yGuidelineKind.textContrast):
            'The checker reads the WHO caps label at its pop-up-local rect '
            '(20,24) and samples the page there. The label is graphite on '
            'bg, 5.2:1 (tool/check_contrast.py token pair).',
      },
    ),
    _screen(
      'v3_14j_pays_from_open',
      'Pays from open under its row in Edit SIP (692:46103)',
      () => _sheet(
        V3SavingItem.pageById(V3SavingsFixture.goaSipId, name: 'Goa trip'),
      ),
      overrides: sips.providerOverrides,
      afterPump: (t) async {
        await t.tap(find.byKey(V3SavingDetailSheet.editButtonKey));
        await t.pumpAndSettle();
        final row = find.byKey(V3SavingSheet.paysFromRowKey);
        await t.ensureVisible(row);
        await t.pumpAndSettle();
        await t.tap(row);
        await t.pumpAndSettle();
      },
      clock: Clock.fixed(sips.now),
    ),
    _screen(
      'v3_14j_categories_swiped',
      'Categories with Eating out swiped open (692:13295)',
      () => const V3ToastHost(autoDismiss: false, child: V3CategoriesPage()),
      overrides: spends.providerOverrides,
      afterPump: (t) async {
        V3SwipeRow.closeAll();
        final front = find.byKey(V3SwipeRow.frontKey('Eating out'));
        await Scrollable.ensureVisible(t.element(front), alignment: 0.3);
        await t.pumpAndSettle();
        await t.drag(front, const Offset(-150, 0));
        await t.pumpAndSettle();
      },
      clock: Clock.fixed(spends.now),
    ),
  ];
}
