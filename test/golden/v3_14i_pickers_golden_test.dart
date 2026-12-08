// V3.14i: the pickers of who and which at 393 and 320 (Figma "Pickers (from
// the developer)" 692:45435: Who 692:45833, Who puts in 692:45854, Which
// fund 692:45908, Goal 692:45934 as change 67 coloured it, Pause a habit
// 692:45967, Move a plan 692:46070, Add to what's there? 692:45621), and Pays
// from as a menu under its row in Edit SIP, closed and open (692:46103).
import 'package:clock/clock.dart';
import 'package:cove/v3/pickers/picker_maths.dart';
import 'package:cove/v3/pickers/v3_choice_pickers.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

const _sizes = [Size(393, 852), Size(320, 568)];
const _saba = V3AvatarPerson(name: 'Saba');
const _ancy = V3AvatarPerson(name: 'Ancy');

/// A grey page that opens [open] once it is on screen.
class _Opener extends StatefulWidget {
  final void Function(BuildContext context) open;
  const _Opener(this.open);
  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.open(context));
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: V3Colors.bg, body: SizedBox.expand());
}

Future<void> _golden(
  WidgetTester tester,
  String name,
  void Function(BuildContext) open,
) => v3ScreenGoldenMatrix(
  tester,
  name,
  _Opener(open),
  widths: _sizes,
  textScales: const [1.0],
);

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('Who', (tester) async {
    await _golden(
      tester,
      'v3_14i_picker_who',
      (c) => showV3WhoPicker(
        c,
        current: V3WhoPick.both,
        you: _saba,
        partner: _ancy,
      ),
    );
  });

  testWidgets('Who puts in', (tester) async {
    await _golden(
      tester,
      'v3_14i_picker_who_puts_in',
      (c) => showV3WhoPutsInPicker(
        c,
        current: V3WhoPick.both,
        you: _saba,
        partner: _ancy,
        amount: 15000,
        monthly: true,
      ),
    );
  });

  testWidgets('Which fund', (tester) async {
    await _golden(
      tester,
      'v3_14i_picker_fund',
      (c) => showV3FundPicker(
        c,
        funds: const [
          'Parag Parikh Flexi Cap',
          'HDFC Liquid Fund',
          'UTI Nifty 50 Index',
          'Axis Small Cap',
        ],
        current: 'HDFC Liquid Fund',
      ),
    );
  });

  testWidgets('Goal', (tester) async {
    await _golden(
      tester,
      'v3_14i_picker_goal',
      (c) => showV3GoalPicker(
        c,
        current: 'g1',
        goals: const [
          V3GoalOption(
            id: 'g1',
            name: 'Emergency fund',
            putIn: 180000,
            target: 300000,
            when: 'Done by May 2027',
          ),
          V3GoalOption(
            id: 'g2',
            name: 'Amma & Appa’s gift',
            putIn: 27500,
            target: 40000,
            when: 'Done by Jan 2027',
          ),
          V3GoalOption(
            id: 'g3',
            name: 'Goa trip',
            putIn: 0,
            target: 50000,
            when: 'Starts 25 Nov',
            started: false,
          ),
        ],
      ),
    );
  });

  testWidgets('Pause a habit', (tester) async {
    await _golden(
      tester,
      'v3_14i_picker_pause',
      (c) => showV3PausePicker(
        c,
        today: DateTime.utc(2026, 10, 21),
        pickDate: (_, _) async => null,
      ),
    );
  });

  testWidgets('Move a plan', (tester) async {
    final wed = DateTime.utc(2026, 10, 21);
    await _golden(
      tester,
      'v3_14i_picker_move',
      (c) => showV3MovePicker(
        c,
        name: 'Movie night',
        day: wed,
        start: 19 * 60 + 30,
        tells: 'Ancy',
        options: [
          V3MoveOption(
            move: PickerMove.laterToday,
            day: wed,
            start: 21 * 60,
            who: 'Both free',
            free: true,
          ),
          V3MoveOption(
            move: PickerMove.tomorrow,
            day: DateTime.utc(2026, 10, 22),
            start: 19 * 60 + 30,
            who: 'Ancy has Call with Amma',
            free: false,
          ),
          V3MoveOption(
            move: PickerMove.weekend,
            day: DateTime.utc(2026, 10, 24),
            start: 19 * 60 + 30,
            who: 'Both free',
            free: true,
          ),
        ],
      ),
    );
  });

  testWidgets("Add to what's there?", (tester) async {
    await _golden(
      tester,
      'v3_14i_picker_add_to',
      (c) => showV3AddToWhatsTherePicker(
        c,
        kind: 'Mutual funds',
        worth: 242500,
        putIn: 220000,
      ),
    );
  });

  group('Pays from in Edit SIP', () {
    setUp(V3SavingCelebrationActedNotifier.resetTestState);

    Future<void> editSip(WidgetTester tester, String name, {required bool open}) {
      final fixture = V3SavingsFixtures.today();
      return v3ScreenGoldenMatrix(
        tester,
        name,
        V3ToastHost(
          child: V3ItemSheetPreview(
            background: const ColoredBox(color: V3Colors.bg),
            page: V3SavingItem.pageById(
              V3SavingsFixture.goaSipId,
              name: 'Goa trip',
            ),
          ),
        ),
        widths: _sizes,
        textScales: const [1.0],
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
        onCapture: (t, path, _, _) async {
          await t.tap(find.byKey(V3SavingDetailSheet.editButtonKey));
          await t.pumpAndSettle();
          final row = find.byKey(V3SavingSheet.paysFromRowKey);
          await t.ensureVisible(row);
          await t.pumpAndSettle();
          if (open) {
            await t.tap(row);
            await t.pumpAndSettle();
          }
          await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
          await t.pumpWidget(const SizedBox());
        },
      );
    }

    testWidgets('closed', (tester) async {
      await editSip(tester, 'v3_14i_pays_from_closed', open: false);
    });

    testWidgets('open', (tester) async {
      await editSip(tester, 'v3_14i_pays_from_open', open: true);
    });
  });
}
