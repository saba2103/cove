// V3.14b (change 49): nothing in lib/v3 deletes, stops, cancels or closes
// something without asking first. Scans the UI files for each destructive
// action and requires a confirm in the same function (from its start to the
// call). Actions that are not destructive (an Undo, a goal marked reached,
// the joining screen's other account) are allowed by name, each with why.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The destructive actions a person can start from a v3 screen.
final Map<String, RegExp> _actions = {
  'deleteCommitment': RegExp(r'\.deleteCommitment\('),
  'closeCommitment': RegExp(r'\.closeCommitment\('),
  'deleteGoal': RegExp(r'\.deleteGoal\('),
  'closeGoal': RegExp(r'\.closeGoal\('),
  'stopSip': RegExp(r'\.stopSip\('),
  'deleteSip': RegExp(r'\.deleteSip\('),
  'deleteSavingEntry': RegExp(r'\.deleteSavingEntry\('),
  'deletePaper': RegExp(r'\.deletePaper\('),
  'cancelPlan': RegExp(r'\.cancelPlan\('),
  'deleteMonthlyIncome': RegExp(r'\.deleteMonthlyIncome\('),
  'deleteOneTimeIncome': RegExp(r'\.deleteOneTimeIncome\('),
  'stopIncome': RegExp(r'\.stopIncome\('),
  'deleteAccount': RegExp(r'\.deleteAccount\('),
  'stopTrackingAccount': RegExp(r'\.stopTrackingAccount\('),
  'leaveHome': RegExp(r'\.leaveHome\('),
  'signOut': RegExp(r'\.signOut\('),
  'wipe': RegExp(r'\bonDelete\(ref\)'),
  'scheduleDelete': RegExp(r'\.scheduleDelete\('),
  'deleteList': RegExp(r'\.deleteList\('),
  'deleteExpense': RegExp(r'\.deleteExpense\('),
  'stopHabit': RegExp(r'writer\.stop\([^)]*stopped: true'),
  'stopRoutine': RegExp(r'\.setActive\([^)]*active: false'),
  'deleteMonthBudget': RegExp(r'\.deleteMonthBudget\('),
  'cancelInviteLink': RegExp(r'\.cancelInviteLink\('),
  'removeCategory': RegExp(r'editor\.remove\('),
  'dbDelete': RegExp(r'\(db\.delete\('),
};

/// What counts as asking first.
final RegExp _confirm = RegExp(
  r'\w*(Confirm|Delete|Cannot)\w*(Sheet|Popup)?\.(show|ask)\(|'
  r'confirmAnd\w+\(|V3DiscardGuard',
);

/// Data layers are not screens: they hold the actions the screens call.
final RegExp _dataFile = RegExp(
  r'(_data|_repository|repository|_providers|_writer|_projection|'
  r'_controller|_maths|_files|_fixtures|_store)\.dart$',
);

/// `file::function::action` that run without a confirm, and why that is fine.
const Map<String, String> _allow = {
  // V3.20i: both run only after the typed DELETE confirm (the frame's
  // pop-up, the other phone's confirm, or Delete only on this phone?).
  'lib/v3/more/profile/delete_ask_flow.dart::wipeAndSignOut::signOut':
      'The last step of a wipe already confirmed by typing DELETE.',
  'lib/v3/more/profile/delete_ask_flow.dart::sendConfirmed::dbDelete':
      'Takes this phone\'s own unsent answer back out of the outbox, so a '
      'yes that never reached the relay never goes later.',
  'lib/v3/add/v3_add_again_spend_sheet.dart::_handleSave::deleteExpense':
      'Undo in the "spend added" toast: takes back what was just added.',
  'lib/v3/add/v3_add_spend_step2_sheet.dart::_attemptSave::deleteExpense':
      'Undo in the "spend added" toast: takes back what was just added.',
  'lib/v3/spends/category_edits.dart::edit::deleteMonthBudget':
      'Undo of Edit category: puts this month\'s budget back as it was.',
  'lib/v3/spends/v3_budget_setup_sheet.dart::_handleSave::deleteMonthBudget':
      'Undo in the "budget saved" toast: puts the month back as it was.',
  'lib/v3/savings/saving_celebrations.dart::recordSavingGoalCrossingFor::closeGoal':
      'Marks a goal reached (closeGoalNow: false); nothing closes or goes.',
  'lib/v3/joining/v3_welcome_screen.dart::build::signOut':
      'The joining screen before any home exists: "use another account" '
          'loses nothing.',
  'lib/v3/joining/v3_invite_screen.dart::_cancelLink::cancelInviteLink':
      'Cancels an unused invite link the person just made; a new one is '
          'one tap.',
  'lib/v3/more/profile/v3_profile_sheets.dart::_delete::wipe':
      'Runs from the Delete everything pop-up\'s own Yes, after DELETE is '
          'typed.',
  'lib/v3/more/v3_todo_page.dart::_deleteItem::scheduleDelete':
      'Runs after the item sheet\'s "Delete this to-do?" (V3DeleteConfirm in '
          'v3_todo_sheets.dart, V3.14j), then a toast with Undo.',
  'lib/v3/more/files/file_transfers.dart::removeForParent::dbDelete':
      'Drops local transfer bookkeeping (V3.18b); no file or record goes.',
  'lib/v3/more/files/file_transfers.dart::unqueueUp::dbDelete':
      'Takes back not-yet-sent uploads of a paper made "Just you" (V3.18e); '
          'no file or record goes.',
  'lib/v3/more/mood/mood_file_sync.dart::place::dbDelete':
      'A received photo or voice note takes the place of the one its author '
          'replaced (V3.18g); the person sees no delete.',
  'lib/v3/more/files/file_transfers.dart::drop::dbDelete':
      'Drops one finished or moot transfer row (V3.18d); no file or record '
          'goes.',
  'lib/v3/more/mood/mood_form.dart::drop::dbDelete':
      'Save mood: a photo or voice note taken off or replaced in the form goes.',
};

final RegExp _member = RegExp(
  r'^(  )?(static )?(Future<[^ ]*>|void|bool|Widget|String\??)\s+[_a-zA-Z]\w*\s*\(|'
  r'^(Future|void)\b',
);

void main() {
  test('every Delete / Stop / Cancel / Close in lib/v3 asks first', () {
    final missing = <String>[];
    final seen = <String>{};
    final files = Directory('lib/v3')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart') && !_dataFile.hasMatch(f.path));
    for (final f in files) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        if (line.startsWith('//')) continue;
        for (final a in _actions.entries) {
          if (!a.value.hasMatch(lines[i])) continue;
          var j = i;
          while (j > 0 && !_member.hasMatch(lines[j])) {
            j--;
          }
          final fn =
              RegExp(r'([_a-zA-Z]\w*)\s*\(').firstMatch(lines[j])?[1] ?? '?';
          final name = a.key;
          final key = '${f.path}::$fn::$name';
          final body = lines.sublist(j, i + 1).join('\n');
          if (_confirm.hasMatch(body)) continue;
          seen.add(key);
          if (!_allow.containsKey(key)) missing.add('$key (line ${i + 1})');
        }
      }
    }
    expect(
      missing,
      isEmpty,
      reason:
          'These run without a confirm. Ask first (V3ConfirmPopup or a '
          'feature confirm), or add them to _allow with the reason:\n'
          '${missing.join('\n')}',
    );
    // Every allow-list entry still exists; a stale entry hides nothing.
    final stale = _allow.keys.where((k) => !seen.contains(k)).toList();
    expect(stale, isEmpty, reason: 'Stale allow-list entries: $stale');
  });

  test('the confirms that guard them say what they do on the burnt button', () {
    // No colour-only meaning: each Yes names its action (change 49 table).
    const yes = {
      'lib/v3/bills/v3_bill_pickers.dart': ["'Stop bill'", "'Cancel it'"],
      'lib/v3/savings/v3_saving_pickers.dart': ["'Stop it'", "'Close goal'"],
      'lib/v3/time/habits/v3_habit_sheets.dart': ["'Stop habit'"],
      'lib/v3/time/routines/v3_routine_form.dart': ["'Stop routine'"],
      'lib/v3/time/sheets/v3_plan_sheet.dart': ["'Cancel plan'"],
      'lib/v3/more/profile/v3_profile_sheets.dart': [
        "'Sign out'",
        "'Leave'",
        "'Delete everything'",
      ],
      'lib/v3/widgets/v3_delete_confirm.dart': ["'Delete'"],
    };
    for (final e in yes.entries) {
      final src = File(e.key).readAsStringSync();
      for (final w in e.value) {
        expect(src, contains(w), reason: '${e.key} $w');
      }
    }
  });
}
