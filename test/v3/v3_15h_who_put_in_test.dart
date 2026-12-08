// V3.15h: each holding says who put in what (change log 24). The real split
// is stored as each person's put-ins (`putInBy`), so the holding's cards, its
// funds and the Savings totals all read it; a holding with only joint
// put-ins counts half each, and the other phone reads its own side.
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/commitments/commitment_backfill.dart'
    show CommitmentWhoPays;
import 'package:cove/v3/savings/saving_view.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_scope.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

LocalSavingEntry _entry(String id, double amount, String who, {String? note}) =>
    LocalSavingEntry(
      id: id,
      homeId: 'h',
      kindKey: 'gold',
      heldWith: 'Digital gold',
      amount: amount,
      onDate: '2026-10-01',
      source: SavingEntrySource.bringIn.wireValue,
      putInBy: who,
      note: note,
      createdAt: DateTime.utc(2026, 10, 1),
      createdBy: 'u',
    );

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3SavingCelebrationActedNotifier.resetTestState();
  });

  final f = V3SavingsFixtures.today();

  ProviderContainer container({V3View view = V3View.together}) {
    final c = ProviderContainer(
      overrides: <Override>[
        ...f.providerOverrides(),
        v3ViewProvider.overrideWith(() => V3ViewController(view)),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  group('a holding with a real split', () {
    test('the two cards add up to Put in, from either phone', () {
      final c = container();
      final mf = c.read(v3HoldingForKindProvider('mutual_funds'));
      final who = computeHoldingWho(
        entries: mf.entries,
        viewerRole: CommitmentWhoPays.you,
      );
      expect(who.kind, V3HoldingWhoKind.split);
      expect(
        who.breakdown.youPaise + who.breakdown.ancyPaise,
        mf.netPutInPaise,
      );
      expect(who.breakdown.youSharePct + who.breakdown.ancySharePct, 100);

      final onAncys = computeHoldingWho(
        entries: mf.entries,
        viewerRole: CommitmentWhoPays.ancy,
      );
      expect(onAncys.breakdown.youPaise, who.breakdown.ancyPaise);
      expect(onAncys.breakdown.ancyPaise, who.breakdown.youPaise);
    });

    test('each person’s funds: joint ones half each, worth adds up', () {
      final c = container();
      final mf = c.read(v3HoldingForKindProvider('mutual_funds'));
      final funds = computeHoldingPersonFunds(
        holding: mf,
        sips: c.read(v3SavingSipsProvider),
        viewerRole: CommitmentWhoPays.you,
        partnerName: 'Ancy',
      );
      expect(
        funds.viewer.worthPaise + funds.partner.worthPaise,
        mf.worthNowPaise,
      );
      expect(
        funds.viewer.putInPaise + funds.partner.putInPaise,
        mf.grossPutInPaise,
      );
      expect(
        funds.viewer.rows.map((r) => r.note),
        contains('your half'),
      );
      expect(
        funds.partner.rows.map((r) => r.note),
        contains('Ancy’s half'),
      );
      for (final r in [...funds.viewer.rows, ...funds.partner.rows]) {
        expect(r.subtitle, startsWith('Put in ₹'));
      }
    });
  });

  group('a holding without a recorded split', () {
    test('only joint put-ins: half each', () {
      final who = computeHoldingWho(
        entries: [_entry('a', 6000, 'both'), _entry('b', 4000, 'both')],
        viewerRole: CommitmentWhoPays.you,
      );
      expect(who.kind, V3HoldingWhoKind.bothHalf);
      expect(who.detailsValue('Ancy'), 'Both, ₹5,000 each');
    });

    test('one person’s: You or Ancy, read from each phone', () {
      final entries = [_entry('a', 6000, 'ancy')];
      expect(
        computeHoldingWho(entries: entries, viewerRole: CommitmentWhoPays.you)
            .detailsValue('Ancy'),
        'Ancy',
      );
      expect(
        computeHoldingWho(entries: entries, viewerRole: CommitmentWhoPays.ancy)
            .detailsValue('Saba'),
        'You',
      );
    });
  });

  group('Bring in’s split', () {
    test('You, Ancy, half each and set amounts; typed + rest = total', () {
      const total = 12000000;
      expect(
        const V3WhoPutInDraft(who: SavingPutInBy.you).splitOf(total),
        (viewerPaise: total, partnerPaise: 0),
      );
      expect(
        const V3WhoPutInDraft(who: SavingPutInBy.ancy).splitOf(total),
        (viewerPaise: 0, partnerPaise: total),
      );
      expect(
        const V3WhoPutInDraft().splitOf(total),
        (viewerPaise: 6000000, partnerPaise: 6000000),
      );
      const set = V3WhoPutInDraft(
        split: V3PutInSplit.setAmounts,
        rawYours: '70,000',
      );
      final s = set.splitOf(total);
      expect(s, (viewerPaise: 7000000, partnerPaise: 5000000));
      expect(s.viewerPaise + s.partnerPaise, total);
      expect(set.isTooMuchFor(total), isFalse);
      expect(set.copyWith(rawYours: '1,20,001').isTooMuchFor(total), isTrue);
    });
  });

  group('Savings totals use the real splits', () {
    test('Together: the two sides add up to Put in; a person’s view counts '
        'their part', () {
      final c = container();
      final sides = c.read(v3SavingWhoPutInSidesProvider)!;
      final putIn = c.read(v3PortfolioSummaryProvider).putInPaise;
      expect(((sides.viewer + sides.partner) * 100).round(), putIn);
      final real = computeWhoPutInBreakdown(
        entries: c.read(v3FilteredSavingEntriesProvider),
        now: f.now,
      );
      expect((sides.viewer * 100).round(), real.youPaise);

      final mine = container(view: V3View.viewer);
      expect(
        mine.read(v3ViewPortfolioSummaryProvider).putInPaise,
        (sides.viewer * 100).round(),
      );
      final hers = container(view: V3View.partner);
      expect(
        hers.read(v3ViewPortfolioSummaryProvider).putInPaise,
        (sides.partner * 100).round(),
      );
    });

    test('a set split counts each part, not half each', () {
      final base = [_entry('y', 70000, 'you'), _entry('a', 50000, 'ancy')];
      final b = computeWhoPutInBreakdown(entries: base);
      expect(b.youPaise, 7000000);
      expect(b.ancyPaise, 5000000);
      expect(
        V3ViewScope.together.isTogether,
        isTrue,
        reason: 'Together counts everything',
      );
    });
  });

  group('the Mutual funds sheet', () {
    Future<void> pump(WidgetTester tester, V3View view) async {
      await tester.binding.setSurfaceSize(const Size(393, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              ...f.providerOverrides(),
              v3ViewProvider.overrideWith(() => V3ViewController(view)),
            ],
            child: MaterialApp(
              theme: CoveTheme.lightTheme,
              home: V3ToastHost(
                child: V3ItemSheetPreview(
                  background: const ColoredBox(color: V3Colors.bg),
                  page: V3HoldingItem.pageById(
                    'mutual_funds',
                    name: 'Mutual funds',
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
    }

    testWidgets('Together: the cards and each person’s funds',
        (tester) async {
      await pump(tester, V3View.together);
      expect(find.byKey(V3HoldingView.whoCardsKey), findsOneWidget);
      expect(find.byKey(V3HoldingView.youFundsKey), findsOneWidget);
      expect(find.byKey(V3HoldingView.partnerFundsKey), findsOneWidget);
      expect(find.text('WHO PUT IT IN'), findsOneWidget);
      expect(find.textContaining('your half'), findsOneWidget);
    });

    testWidgets('a person’s view: no cards, the page is one person’s',
        (tester) async {
      await pump(tester, V3View.viewer);
      expect(find.byKey(V3HoldingView.whoCardsKey), findsNothing);
      expect(find.byKey(V3HoldingView.youFundsKey), findsNothing);
    });
  });
}
