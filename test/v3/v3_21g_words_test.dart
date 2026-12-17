// V3.21g (Saba, 13 Dec 2026): Documents, not Papers; "<name> said no.";
// no "Partner" as a name; the typing page's words. The delete-ask pages are
// in v3_delete_ask_test.dart, the typing page in v3_ten_second_code_test.dart
// and the grep tests in v3_phase6_hardening_test.dart.
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/v3/documents/documents_copy.dart';
import 'package:cove/v3/more/export/v3_export_sheet.dart';
import 'package:cove/v3/more/profile/delete_ask_flow.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/view/partner_words.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_profile_golden_test.dart';

Future<void> _pump(
  WidgetTester tester,
  List<Override> overrides,
  Widget home, {
  Size size = const Size(393, 2400),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(autoDismiss: false, child: home),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _Partner extends PartnerProfileNotifier {
  _Partner(this.name);
  final String name;
  @override
  PartnerProfileState build() => PartnerProfileState(displayName: name);
}

/// No partner; a partner who joined with no name yet; a partner named Ancy.
const _states = <(String, String?, bool)>[
  ('no partner', null, false),
  ('a partner with no name', null, true),
  ('a partner named Ancy', 'Ancy', true),
];

void main() {
  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('the placeholder "Partner" is not a name', () {
    expect(partnerNameOf('Partner'), '');
    expect(partnerNameOf('  '), '');
    expect(partnerNameOf(' Ancy '), 'Ancy');
    expect(partnerOrYourPartner('Partner'), 'Your partner');
    expect(partnerOrYourPartner('Ancy'), 'Ancy');
    expect(partnerMidSentence(kYourPartner), 'your partner');
    expect(partnerMidSentence('Ancy'), 'Ancy');
  });

  test('Documents, not Papers, where a person reads it', () {
    expect(V3ShareCopy.papersLabel, 'Documents');
    expect(V3ShareCopy.papers, 'Documents');
    expect(V3PrivacyCopy.sharedLines.join(' '), isNot(contains('Papers')));
    expect(V3PrivacyCopy.privateLines.join(' '), isNot(contains('Papers')));
    expect(ExportCopy.papers, 'Documents');
    expect(ExportCopy.papersLine, startsWith('Documents '));
    expect(folderPapersLine(1), '1 document');
    expect(folderPapersLine(3), '3 documents');
    expect(paperCountLine(19), '19 documents · locked');
    expect(V3NotificationsPage.copyFor(V3NotifArea.documents), (
      'Documents',
      'Documents about to run out',
    ));
  });

  for (final (label, name, has) in _states) {
    final word = name ?? 'your partner';
    for (final (where, size, scale) in [
      ('393 wide', const Size(393, 2400), 1.0),
      ('320 wide at 200% text', const Size(320, 4800), 2.0),
    ]) {
      testWidgets('Profile with $label, $where', (tester) async {
        await _pump(
          tester,
          profileOverrides(partner: name, hasPartner: has),
          const V3ProfilePage(),
          size: size,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Partner'), findsNothing);
        expect(find.text('What $word sees, document by document'), findsOneWidget);
        if (!has) {
          expect(find.text('Invite your partner'), findsOneWidget);
          expect(
            find.text('Signs out of your account on this phone'),
            findsOneWidget,
          );
        } else {
          expect(find.text('You and $word'), findsOneWidget);
          expect(find.text('Your Cove stays on $word’s phone'), findsOneWidget);
          expect(find.text('Stop sharing with $word'), findsOneWidget);
        }
        expect(
          find.text('Spends, bills and documents, as a file'),
          findsOneWidget,
        );
      });

      testWidgets('Privacy with $label, $where', (tester) async {
        await _pump(
          tester,
          profileOverrides(partner: name, hasPartner: has),
          const V3PrivacyPage(),
          size: size,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Partner'), findsNothing);
        expect(find.textContaining('Papers'), findsNothing);
        expect(find.text('What $word sees'), findsOneWidget);
        expect(find.text('Documents'), findsWidgets);
        // V3.21s: the longest new singular, on one row, with its label.
        expect(find.text('You pick who sees each document'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Documents. You pick who sees each document'),
          findsOneWidget,
        );
        expect(find.textContaining('paper'), findsNothing);
        // The same-switches line names the partner, so it needs a name.
        expect(
          find.textContaining('has the same switches'),
          name == null ? findsNothing : findsOneWidget,
        );
      });
    }
  }

  for (final stored in ['Partner', '', 'Ancy']) {
    testWidgets('the alone Delete everything page, partner profile '
        '"$stored"', (tester) async {
      await _pump(
        tester,
        [
          ...profileOverrides(partner: null),
          deleteAskPartnerIdProvider.overrideWithValue(''),
          partnerProfileProvider.overrideWith(() => _Partner(stored)),
        ],
        Builder(
          builder: (c) => TextButton(
            onPressed: () => V3Popup.show<void>(
              context: c,
              builder: (_) => V3DeleteEverythingSheet(
                onDelete: (_) async {},
                hasOpenLink: (_) async => false,
              ),
            ),
            child: const Text('open'),
          ),
        ),
        size: const Size(393, 852),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Partner'), findsNothing);
      expect(find.textContaining('documents and their files'), findsOneWidget);
      expect(
        find.textContaining(
          stored == 'Ancy'
              ? "Ancy's phone keeps the home"
              : "Your partner's phone, if connected, keeps the home",
        ),
        findsOneWidget,
      );
    });
  }
}
