import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_edit_sheets.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/home/v3_home_savings_data.dart';
import 'package:cove/v3/home/widgets/documents_widget.dart';
import 'package:cove/v3/home/widgets/mood_widget.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

// V3.12i: the Mood and Documents widgets at 171 wide in each state, and Add a
// widget at 393 and 320 (Figma 692:12910, 692:12911, 692:12858).

const _me = 'user_saba';
const _her = 'user_ancy';
const _saba = V3AvatarPerson(name: 'Saba');
const _ancy = V3AvatarPerson(name: 'Ancy');
final _now = DateTime(2026, 10, 21, 18, 30);

LocalMoodEntry _mood(String member, int level, {bool shared = true}) => LocalMoodEntry(
      id: 'mood_$member',
      homeId: 'h',
      memberId: member,
      date: '2026-10-21',
      level: level,
      fine: level * 20 - 10,
      feelingsJson: '[]',
      isShared: shared,
      createdAt: _now,
      updatedAt: _now,
    );

V3MoodWidgetData _moodData(List<LocalMoodEntry> e, {bool partner = true}) => buildMoodWidgetData(
      entries: e,
      viewerId: _me,
      partnerId: partner ? _her : null,
      viewer: _saba,
      partner: partner ? _ancy : null,
      today: _now,
    );

LocalPaper _paper(String name, String? ends, {String kind = 'renews'}) => LocalPaper(
      id: 'p_$name',
      homeId: 'h',
      folderId: 'f',
      name: name,
      ownerMemberId: _me,
      visibility: 'both',
      endsOn: ends,
      kind: kind,
      remindDaysJson: '[30,7]',
      detailsJson: '{}',
      createdAt: _now,
      updatedAt: _now,
    );

V3DocumentsWidgetData _docs(List<LocalPaper> p) =>
    buildDocumentsWidgetData(papers: p, viewerId: _me, today: _now);

void main() {
  const card171 = <Size>[Size(171, 168)];

  Future<void> card(WidgetTester tester, String name, Widget Function() build) =>
      v3AtomGoldenMatrix(
        tester,
        name,
        build,
        widths: card171,
        padding: EdgeInsets.zero,
        constrainMaxWidth: false,
        clock: Clock.fixed(_now),
      );

  group('V3.12i — Mood widget at 171', () {
    final states = <String, V3MoodWidgetData?>{
      'loading': null,
      'none': _moodData([]),
      'mine': _moodData([_mood(_me, 4)]),
      'hers_shared': _moodData([_mood(_her, 4)]),
      'hers_not_shared': _moodData([_mood(_her, 4, shared: false)]),
      'both': _moodData([_mood(_me, 5), _mood(_her, 4)]),
      'solo': _moodData([_mood(_me, 2)], partner: false),
    };
    for (final e in states.entries) {
      testWidgets(e.key, (tester) async {
        await card(tester, 'v3_mood_widget_${e.key}', () => V3MoodWidget(data: e.value, onTap: () {}));
      });
    }
  });

  group('V3.12i — Documents widget at 171', () {
    final states = <String, V3DocumentsWidgetData?>{
      'loading': null,
      'none': _docs([]),
      'nothing_due': _docs([_paper('Passport', '2028-01-10'), _paper('Will', null)]),
      'one_due': _docs([_paper('Car insurance', '2026-11-22')]),
      'several_due': _docs([
        _paper('Car insurance', '2026-11-22'),
        _paper('Home insurance', '2027-01-05'),
      ]),
      'ran_out': _docs([_paper('PUC certificate', '2026-10-18', kind: 'ends')]),
    };
    for (final e in states.entries) {
      testWidgets(e.key, (tester) async {
        await card(tester, 'v3_documents_widget_${e.key}', () => V3DocumentsWidget(data: e.value, onTap: () {}));
      });
    }
  });

  group('V3.12i — Add a widget (393 / 320)', () {
    testWidgets('Savings, Mood and Documents to add', (tester) async {
      final data = V3HomeData(
        viewer: _saba,
        partner: _ancy,
        headline: ('Free at 7:30.', 'Movie night?'),
        spent: const V3SpentWidgetData(spent: 38400, budget: 50000),
        bills: const V3BillsWidgetData.empty(monthName: 'October'),
        nextPlan: V3NextPlanWidgetData(now: _now),
        todo: const V3TodoWidgetData(openCount: 0, items: <V3TodoItemEntry>[]),
        savings: const V3SavingsWidgetData(savedSoFar: 649000, savedThisMonth: 19000),
        mood: _moodData([_mood(_her, 4)]),
        documents: _docs([
          _paper('Car insurance', '2026-11-22'),
          _paper('Home insurance', '2027-01-05'),
        ]),
      );
      await v3AtomGoldenMatrix(
        tester,
        'v3_more_widgets_add_a_widget',
        () => V3Sheet(
          onDismiss: () {},
          child: V3AddWidgetSheet(
            data: data,
            addableKinds: const <HomeWidgetKind>[
              HomeWidgetKind.savings,
              HomeWidgetKind.mood,
              HomeWidgetKind.documents,
            ],
            onAddWidget: (_) {},
          ),
        ),
        widths: const <Size>[Size(393, 852), CoveWidth.cover],
        height: 640,
        clock: Clock.fixed(_now),
      );
    });
  });
}
