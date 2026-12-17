// V3.21t items 1 and 2: what the web smoke test and the App Links steps
// promise, pinned so they cannot drift. The browser run itself is
// tool/web_smoke.sh and the Gradle merge is tool/check_app_links_manifest.sh
// (both slow, both outside check.sh; their results are in the V3.21t
// report). The QR and link with and without the address are in
// v3_web_origin_test.dart; the error page and the splash in
// v3_web_startup_test.dart.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _fingerprint = RegExp(r'([0-9A-F]{2}:){31}[0-9A-F]{2}');

void main() {
  final doc = File('product/APP_LINKS_SETUP.md').readAsStringSync();
  final origin = RegExp(r'COVE_WEB_ORIGIN_DEFAULT="([^"]+)"')
      .firstMatch(File('tool/cove_web_origin.sh').readAsStringSync())!
      .group(1)!;

  group('web smoke', () {
    final smoke = File('tool/web_smoke.sh').readAsStringSync();

    test('loads the first screen, /join and both /join# forms, and fails on '
        'any console error', () {
      expect(smoke, contains('FIRST_SCREEN_TEXT="Sign in with Google"'));
      expect(smoke, contains(r'/join#c=123456'));
      expect(smoke, contains('"Open in Cove"'));
      expect(smoke, contains('assetlinks.json'));
      final mjs = File('tool/web_smoke.mjs').readAsStringSync();
      expect(mjs, contains('console error'));
      expect(mjs, contains('loading-splash'));
    });

    test('the words it looks for are on the screens it opens', () {
      bool inLib(String s) => Process.runSync(
            'git', ['grep', '-q', '-F', s, '--', 'lib'],
          ).exitCode == 0;
      expect(inLib('Sign in with Google'), isTrue);
      expect(inLib('Open in Cove'), isTrue);
      expect(inLib('You have an invite'), isTrue);
      // The error page's words are the existing generic error state.
      expect(inLib('Something went wrong'), isTrue);
      expect(inLib('We could not load this information right now.'), isTrue);
    });
  });

  group('App Links', () {
    final links = jsonDecode(
      File('web/.well-known/assetlinks.json').readAsStringSync(),
    ) as List;
    final fps = ((links.single as Map)['target']
            as Map)['sha256_cert_fingerprints'] as List;

    test("Cove's address is covepro.vercel.app, and the doc says so", () {
      expect(origin, 'https://covepro.vercel.app');
      expect(doc, contains('**The address for alpha is `$origin`**'));
      expect(doc,
          contains('flutter build apk --release --dart-define=COVE_WEB_ORIGIN=$origin'));
      expect(doc, contains('$origin/.well-known/assetlinks.json'));
      expect(doc, contains('covepro.vercel.app: verified'));
    });

    test("the doc's fingerprint is the one in assetlinks.json", () {
      final inDoc = {for (final m in _fingerprint.allMatches(doc)) m.group(0)};
      expect(inDoc, fps.toSet());
      expect(fps, [
        '8F:F2:0D:1D:C1:81:6E:9E:50:CE:29:A9:DD:B5:AB:32:9C:21:D7:69:54:3F:'
            'FB:83:60:97:7A:C8:60:AF:9B:E4',
      ]);
    });

    test("Saba's steps come in order: deploy, check public, install, "
        'verify, open', () {
      final order = [
        'Deploy the new web build to covepro.vercel.app',
        'Open https://covepro.vercel.app in a private window',
        'adb install -r',
        'adb shell pm verify-app-links --re-verify com.app.cove',
        'adb shell pm get-app-links com.app.cove',
        'adb shell am start -a android.intent.action.VIEW',
      ];
      var at = -1;
      for (final step in order) {
        final i = doc.indexOf(step, at + 1);
        expect(i, greaterThan(at), reason: step);
        at = i;
      }
    });

    test('the manifest adds the https filter only through the build flag',
        () {
      final m = File('android/app/src/appLinks/AndroidManifest.xml')
          .readAsStringSync();
      expect(m, contains('android:autoVerify="true"'));
      expect(m, contains(r'android:host="${coveWebHost}"'));
      expect(m, contains('android:pathPrefix="/join"'));
      final main = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(main.contains('android:scheme="https"'), isFalse,
          reason: 'a build with no address has no https filter');
      expect(main, contains('android:scheme="cove"'));
    });
  });
}
