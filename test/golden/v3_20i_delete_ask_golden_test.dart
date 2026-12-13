// V3.20i: Delete everything with a partner (692:13524 with the new line),
// and the NO-FRAME pages built from the confirm shape of change 49: the
// waiting page, the other phone's confirm, "<name> said no." (V3.21g) and the done page,
// at 393 and 320. Plus 200 percent on 320 x 568: each scrolls, none clips.
import 'package:clock/clock.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/delete_ask.dart';
import 'package:cove/v3/more/profile/delete_ask_flow.dart';
import 'package:cove/v3/more/profile/v3_delete_ask_pages.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

const _sizes = [Size(393, 852), Size(320, 568)];

final _now = DateTime.utc(2026, 12, 12, 10, 30);
final _ask = DeleteAsk(
  id: 'ask1',
  askerId: 'user_saba',
  at: DateTime.utc(2026, 12, 12, 10),
);

class _Partner extends PartnerProfileNotifier {
  _Partner(this.name);
  final String name;
  @override
  PartnerProfileState build() =>
      PartnerProfileState(displayName: name, hasCustomName: true);
}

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

List<Override> _overrides(DeleteAskState state, {String partner = 'Ancy'}) => [
  partnerProfileProvider.overrideWith(() => _Partner(partner)),
  deleteAskPartnerIdProvider.overrideWithValue('user_partner'),
  deleteAskStateProvider.overrideWith((ref) => Stream.value(state)),
];

Widget _sheet() => V3DeleteEverythingSheet(
  onDelete: (_) async {},
  hasOpenLink: (_) async => false,
  onAsk: (_) async {},
);

final _pages = <String, (void Function(BuildContext), List<Override>)>{
  'v3_20i_delete_everything_partner': (
    (c) => V3Popup.show<void>(context: c, builder: (_) => _sheet()),
    _overrides(DeleteAskState.none),
  ),
  'v3_20i_waiting': (
    (c) => V3DeleteAskWaitingPage.show(c),
    _overrides(DeleteAskState(mine: _ask)),
  ),
  'v3_20i_other_phone_confirm': (
    (c) => V3DeleteAskConfirm.show(c, _ask),
    _overrides(DeleteAskState(theirs: _ask), partner: 'Saba'),
  ),
  'v3_20i_said_no': (
    (c) => V3DeleteAskWaitingPage.show(c),
    _overrides(DeleteAskState(mine: _ask, answer: DeleteAskAnswer.no)),
  ),
  'v3_20i_done': (
    (c) => V3Popup.show<void>(
      context: c,
      builder: (_) => const V3DeleteAskDonePage(partner: 'Ancy'),
    ),
    _overrides(DeleteAskState.none),
  ),
};

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  for (final e in _pages.entries) {
    testWidgets(e.key, (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        e.key,
        _Opener(e.value.$1),
        widths: _sizes,
        textScales: const [1.0],
        overrides: e.value.$2,
        clock: Clock.fixed(_now),
      );
    });

    testWidgets('${e.key} at 200 percent on 320 x 568 scrolls, no clip', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await withClock(Clock.fixed(_now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: e.value.$2,
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: _Opener(e.value.$1),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
      expect(tester.takeException(), isNull);
      expect(
        find.descendant(
          of: find.byKey(V3Popup.cardKey),
          matching: find.byType(SingleChildScrollView),
        ),
        findsOneWidget,
      );
    });
  }
}
