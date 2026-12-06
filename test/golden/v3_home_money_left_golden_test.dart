import 'package:clock/clock.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_edit_sheets.dart';
import 'package:cove/v3/home/v3_home_grid.dart';
import 'package:cove/v3/home/v3_home_money_left_data.dart';
import 'package:cove/v3/home/v3_home_savings_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/money_left_widget.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

// V3.12p: the Money left widget (Figma `Widget/Money left` 692:12914) on Home
// and in Add a widget (692:12858), at 393 and 320.

const _saba = V3AvatarPerson(name: 'Saba');
const _ancy = V3AvatarPerson(name: 'Ancy');
final _now = DateTime(2026, 10, 21, 18, 30);
const _widths = <Size>[Size(393, 852), CoveWidth.cover];

const _states = <String, V3MoneyLeftWidgetData>{
  'positive': V3MoneyLeftWidgetData(
    left: 207363,
    hasIncome: true,
    expenses: 323637,
    saved: 19000,
    daysToPayday: 11,
  ),
  'negative': V3MoneyLeftWidgetData(
    left: -2340,
    hasIncome: true,
    expenses: 102340,
    daysToPayday: 4,
  ),
  'no_data': V3MoneyLeftWidgetData.empty(),
};

V3HomeData _data(V3MoneyLeftWidgetData moneyLeft) => V3HomeData(
      viewer: _saba,
      partner: _ancy,
      headline: ('Free at 7:30.', 'Movie night?'),
      spent: const V3SpentWidgetData(spent: 38400, budget: 50000),
      bills: const V3BillsWidgetData.empty(monthName: 'October'),
      nextPlan: V3NextPlanWidgetData(now: _now),
      todo: const V3TodoWidgetData(openCount: 0, items: <V3TodoItemEntry>[]),
      savings: const V3SavingsWidgetData(savedSoFar: 649000, savedThisMonth: 19000),
      routines: const V3RoutinesWidgetData(hasRoutines: false),
      freeTogether: const V3FreeTogetherWidgetData(hasCalendar: false),
      moneyLeft: moneyLeft,
    );

void main() {
  group('V3.12p — Money left widget', () {
    for (final e in _states.entries) {
      testWidgets(e.key, (tester) async {
        await v3AtomGoldenMatrix(
          tester,
          'v3_money_left_widget_${e.key}',
          () => V3MoneyLeftWidget(data: e.value, onTap: () {}),
          widths: _widths,
          height: 240,
          clock: Clock.fixed(_now),
        );
      });
    }
  });

  group('V3.12p — Home with Money left added', () {
    for (final e in _states.entries) {
      testWidgets(e.key, (tester) async {
        await v3AtomGoldenMatrix(
          tester,
          'v3_home_money_left_${e.key}',
          () => V3HomeGrid(
            data: _data(e.value),
            order: const <HomeWidgetKind>[
              HomeWidgetKind.spent,
              HomeWidgetKind.bills,
              HomeWidgetKind.nextPlan,
              HomeWidgetKind.moneyLeft,
            ],
          ),
          widths: _widths,
          height: 640,
          clock: Clock.fixed(_now),
        );
      });
    }
  });

  group('V3.12p — Add a widget lists Money left last', () {
    testWidgets('Savings, the four, Money left', (tester) async {
      final data = _data(_states['positive']!);
      await v3AtomGoldenMatrix(
        tester,
        'v3_money_left_add_a_widget',
        () => V3Sheet(
          onDismiss: () {},
          child: V3AddWidgetSheet(
            data: data,
            addableKinds: const <HomeWidgetKind>[
              HomeWidgetKind.savings,
              HomeWidgetKind.routines,
              HomeWidgetKind.freeTogether,
              HomeWidgetKind.moneyLeft,
            ],
            onAddWidget: (_) {},
          ),
        ),
        widths: _widths,
        height: 760,
        clock: Clock.fixed(_now),
      );
    });
  });
}
