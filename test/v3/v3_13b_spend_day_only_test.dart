// V3.13b (change 28): spends ask for the day only. Cove keeps the time a
// spend was added, quietly, to order a day's list and spot the same spend
// twice, but never asks for it and never shows it.
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/activity/activity_formatter.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/add_plan/add_plan_data.dart';
import 'package:cove/v3/time/time_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Re-dates every spend through the picker's rule, as Edit spend does when
/// its own day is picked again.
List<LocalExpense> _throughPicker(List<LocalExpense> spends, DateTime now) => [
      for (final e in spends)
        e.copyWith(
          expenseDate: v3SpendDayWithQuietTime(
            v3DateOnly(e.expenseDate),
            keepTimeOf: e.expenseDate,
            now: now,
          ),
        ),
    ];

String _order(V3MonthSpendSnapshot s) =>
    s.dayGroups.map((g) => g.spends.map((e) => e.id).join(',')).join('|');

Widget _host(Widget child, {double w = 393, double h = 852, double scale = 1}) {
  return ProviderScope(
    child: MaterialApp(
      theme: CoveTheme.lightTheme.copyWith(scaffoldBackgroundColor: V3Colors.bg),
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          size: Size(w, h),
          textScaler: TextScaler.linear(scale),
        ),
        child: inner!,
      ),
      home: Scaffold(
        body: Align(alignment: Alignment.bottomCenter, child: child),
      ),
    ),
  );
}

void main() {
  group('totals do not change for the same data', () {
    test('October fixture: month, day and budget totals are the pinned values '
        'before and after going through the picker', () {
      final f = V3SpendFixtures.today();
      final before = f.snapshotForMonth();

      // Pinned on the commit before V3.13b (build/tmp/totals_before.txt).
      expect(before.totals.spent, 38420.0);
      expect(before.totals.spendCount, 39);
      expect(before.totals.dailyBudget, 1613);
      expect(before.totals.left, 11580.0);
      expect(before.totals.keepTo, 1158);
      expect(
        before.dailySeries.days.take(21).map((d) => d.dayTotal).toList(),
        <double>[820, 640, 1120, 450, 1490, 760, 9200, 980, 530, 1180, 2860,
          690, 870, 1104, 4480, 760, 940, 760, 2250, 905, 5631],
      );
      expect(
        _order(before),
        's37,s38,s39|s35,s36|s33,s34|s30,s32,s31|s29,s28|s27,s26|s25|s24,s23|'
        's21,s22|s20,s19|s18|s17,s16|s15|s14,s13|s12|s10,s11|s9,s8|s7|s6,s5|'
        's4,s3|s1,s2',
      );

      final redated = _throughPicker(f.expenses, f.now);
      for (var i = 0; i < redated.length; i++) {
        expect(redated[i].expenseDate, f.expenses[i].expenseDate);
      }
      final after = V3SpendFixture(
        scenario: f.scenario,
        now: f.now,
        activeMonth: f.activeMonth,
        home: f.home,
        authUser: f.authUser,
        viewerProfile: f.viewerProfile,
        partnerProfile: f.partnerProfile,
        hasPartner: f.hasPartner,
        viewerAvatar: f.viewerAvatar,
        partnerAvatar: f.partnerAvatar,
        budgetRows: f.budgetRows,
        expenses: redated,
        subscriptions: f.subscriptions,
      ).snapshotForMonth();
      expect(after.totals, before.totals);
      expect(after.dailySeries, before.dailySeries);
      expect(_order(after), _order(before));
    });

    test('every scenario keeps its totals and calendar', () {
      for (final s in V3SpendScenario.values) {
        final f = V3SpendFixtures.forScenario(s);
        final before = f.snapshotForMonth();
        final redated = _throughPicker(f.expenses, f.now);
        final sorted = sortSpendsByDateDesc(redated).map((e) => e.id);
        expect(sorted, sortSpendsByDateDesc(f.expenses).map((e) => e.id),
            reason: '$s order');
        final after = V3SpendFixture(
          scenario: f.scenario,
          now: f.now,
          activeMonth: f.activeMonth,
          home: f.home,
          authUser: f.authUser,
          viewerProfile: f.viewerProfile,
          partnerProfile: f.partnerProfile,
          hasPartner: f.hasPartner,
          viewerAvatar: f.viewerAvatar,
          partnerAvatar: f.partnerAvatar,
          budgetRows: f.budgetRows,
          expenses: redated,
          subscriptions: f.subscriptions,
        ).snapshotForMonth();
        expect(after.totals, before.totals, reason: '$s totals');
        expect(after.dailySeries, before.dailySeries, reason: '$s calendar');
      }
    });
  });

  group('the quiet time', () {
    final now = DateTime(2026, 10, 21, 18, 30);

    test('a new spend today keeps the time it was entered', () {
      expect(
        v3SpendDayWithQuietTime(v3DateOnly(now), keepTimeOf: now, now: now),
        now,
      );
    });

    test('a spend for an earlier day takes the time it was entered', () {
      expect(
        v3SpendDayWithQuietTime(DateTime(2026, 10, 17),
            keepTimeOf: now, now: now),
        DateTime(2026, 10, 17, 18, 30),
      );
    });

    test('an edited spend keeps its own time; moved to today it is never '
        'later than now', () {
      final old = DateTime(2026, 10, 20, 21, 40);
      expect(
        v3SpendDayWithQuietTime(DateTime(2026, 10, 18), keepTimeOf: old, now: now),
        DateTime(2026, 10, 18, 21, 40),
      );
      expect(
        v3SpendDayWithQuietTime(DateTime(2026, 10, 21), keepTimeOf: old, now: now),
        now,
      );
    });

    test('the order within a day is stable: two spends on one day keep their '
        'entry order after one is moved there', () {
      LocalExpense e(String id, DateTime d) => LocalExpense(
            id: id,
            homeId: 'h',
            title: id,
            amount: 100,
            currency: 'INR',
            paidBy: 'u',
            splitRatio: 0.5,
            expenseDate: d,
            category: 'Groceries',
            isTransfer: false,
            createdAt: d,
          );
      final a = e('a', DateTime(2026, 10, 19, 9, 0));
      final b = e('b', DateTime(2026, 10, 19, 20, 0));
      // `c` was entered today at 18:30 for the 19th.
      final c = e(
        'c',
        v3SpendDayWithQuietTime(DateTime(2026, 10, 19), keepTimeOf: now, now: now),
      ).copyWith(createdAt: now);
      final order = sortSpendsByDateDesc([a, b, c]).map((x) => x.id).toList();
      expect(order, ['b', 'c', 'a']);
      expect(sortSpendsByDateDesc([c, a, b]).map((x) => x.id).toList(), order);
    });

    test('the same-spend check still finds a spend saved with a quiet time', () {
      final saved = LocalExpense(
        id: 'x',
        homeId: 'h',
        title: 'Namdhari’s',
        amount: 842,
        currency: 'INR',
        paidBy: 'u',
        splitRatio: 0.5,
        expenseDate:
            v3SpendDayWithQuietTime(v3DateOnly(now), keepTimeOf: now, now: now),
        category: 'Groceries',
        isTransfer: false,
        createdAt: now,
      );
      expect(
        detectSameSpend(
          title: 'Namdhari’s',
          amount: 842,
          expenses: [saved],
          now: now.add(const Duration(minutes: 20)),
        )?.id,
        'x',
      );
      // V3.16d (change 69): more than six days away is not the same spend.
      expect(
        detectSameSpend(
          title: 'Namdhari’s',
          amount: 842,
          expenses: [
            saved.copyWith(expenseDate: DateTime(2026, 10, 14, 18, 30)),
          ],
          now: now,
        ),
        isNull,
      );
    });
  });

  group('no time is shown for a spend', () {
    final now = DateTime(2026, 10, 21, 18, 30);

    test('When row, Edit row and Spend page read the day only', () {
      expect(formatV3SpendWhenRow(now, now: now), 'Today');
      expect(formatV3SpendWhenRow(DateTime(2026, 10, 19, 9), now: now),
          'Mon 19 Oct');
      expect(formatEditSpendWhenRowLabel(now, now: now), 'Today');
      expect(
        formatEditSpendWhenRowLabel(DateTime(2026, 10, 20, 21, 40), now: now),
        'Tue 20 Oct',
      );
      expect(
        formatSpendDetailWhenLabel(DateTime(2026, 10, 20, 21, 40), now: now),
        'Tue 20 Oct',
      );
      expect(
        formatSpendDetailWhenLabel(DateTime(2025, 10, 20, 21, 40), now: now),
        'Mon 20 Oct 2025',
      );
    });

    test('the activity feed shows the day for a spend, never a time', () {
      withClock(Clock.fixed(now), () {
        expect(ActivityFormatter.formatDayAgo(now.subtract(
            const Duration(minutes: 5))), 'Today');
        expect(ActivityFormatter.formatDayAgo(DateTime(2026, 10, 20, 23)),
            'Yesterday');
        expect(ActivityFormatter.formatDayAgo(DateTime(2026, 10, 12, 9)),
            'Oct 12');
        // Everything else keeps its time.
        expect(ActivityFormatter.formatTimeAgo(now.subtract(
            const Duration(minutes: 5))), '5m ago');
      });
    });

    test('a plan still shows its time', () {
      expect(addPlanTimeLabel(19 * 60, 21 * 60), '7 to 9 PM');
      expect(formatClock(19 * 60 + 30), '7:30 PM');
    });
  });

  group('Which day? picker', () {
    final now = DateTime(2026, 10, 21, 18, 30);

    testWidgets('seven days, no time wheel, Done returns the day with the '
        'quiet time', (tester) async {
      DateTime? picked;
      await tester.pumpWidget(_host(V3SpendWhenPickerSheet(
        initialDateTime: now,
        now: now,
        onDone: (d) => picked = d,
        onCancel: () {},
      )));
      await tester.pumpAndSettle();
      expect(find.text('Which day?'), findsOneWidget);
      expect(find.byType(ListWheelScrollView), findsNothing);
      expect(find.text('TIME'), findsNothing);
      expect(find.text('Pick a date'), findsNothing);
      for (var d = 15; d <= 21; d++) {
        expect(find.byKey(V3SpendWhenPickerSheet.dayTileKey(DateTime(2026, 10, d))),
            findsOneWidget);
      }
      expect(find.bySemanticsLabel('Monday 19 October'), findsOneWidget);
      await tester.tap(
          find.byKey(V3SpendWhenPickerSheet.dayTileKey(DateTime(2026, 10, 19))));
      await tester.pump();
      await tester.tap(find.byKey(V3SpendWhenPickerSheet.doneButtonKey));
      expect(picked, DateTime(2026, 10, 19, 18, 30));
    });

    testWidgets('PROPOSED 3: an old spend keeps its own date when edited',
        (tester) async {
      final old = DateTime(2026, 9, 28, 20, 15);
      DateTime? picked;
      await tester.pumpWidget(_host(V3SpendWhenPickerSheet(
        initialDateTime: old,
        now: now,
        onDone: (d) => picked = d,
        onCancel: () {},
      )));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendWhenPickerSheet.dayTileKey(old)), findsOneWidget);
      expect(find.bySemanticsLabel('Monday 28 September'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(V3SpendWhenPickerSheet.dayTileKey(old))),
        isSemantics(isSelected: true),
      );
      for (var d = 15; d <= 21; d++) {
        expect(find.byKey(V3SpendWhenPickerSheet.dayTileKey(DateTime(2026, 10, d))),
            findsOneWidget);
      }
      await tester.tap(find.byKey(V3SpendWhenPickerSheet.doneButtonKey));
      expect(picked, old);
    });

    testWidgets('320 x 568 at 200 percent text: no overflow, 44 dp tiles',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_host(
        V3SpendWhenPickerSheet(
          initialDateTime: now,
          now: now,
          onDone: (_) {},
          onCancel: () {},
        ),
        w: 320,
        h: 568,
        scale: 2,
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final size =
          tester.getSize(find.byKey(V3SpendWhenPickerSheet.dayTileKey(now)));
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
    });
  });
}
