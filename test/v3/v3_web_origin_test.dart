// V3.21n: the web address for alpha is https://covepro.vercel.app, kept in one
// place (tool/cove_web_origin.sh), and the App Links file is hosted at
// web/.well-known/assetlinks.json.
import 'dart:convert';
import 'dart:io';

import 'package:cove/sync/key_management/invite_link.dart';
import 'package:flutter_test/flutter_test.dart';

import 'joining_harness.dart';

const _cove = 'https://covepro.vercel.app';
const _other = 'https://cove.example.app';

String _read(String path) => File(path).readAsStringSync();

void main() {
  group('the three states of the address', () {
    test('none (this test build sets no define): as alpha.11 and alpha.12', () {
      expect(InviteLink.webOrigin, isEmpty);
      expect(InviteQr.payloadFor(kJoinCode), kJoinCode);
      expect(InviteLink.urlFor(kLinkToken), 'cove://join#$kLinkToken');
    });

    test("Cove's address: the QR and the 7-day link point at it", () {
      expect(
        InviteQr.payloadFor(kJoinCode, origin: _cove),
        '$_cove/join#c=$kJoinCode',
      );
      expect(
        InviteLink.urlFor(kLinkToken, origin: _cove),
        '$_cove/join#$kLinkToken',
      );
      expect(InviteLink.shortHead(origin: _cove), 'covepro.vercel.app/join/…');
    });

    test('another address: that one is used', () {
      expect(
        InviteQr.payloadFor(kJoinCode, origin: _other),
        '$_other/join#c=$kJoinCode',
      );
      expect(
        InviteLink.urlFor(kLinkToken, origin: _other),
        '$_other/join#$kLinkToken',
      );
    });
  });

  group('one place for the address', () {
    final file = _read('tool/cove_web_origin.sh');

    test('tool/cove_web_origin.sh holds the default; empty stays empty', () {
      expect(file, contains('COVE_WEB_ORIGIN_DEFAULT="$_cove"'));
      // `-` not `:-`: COVE_WEB_ORIGIN= (set, empty) builds with no address.
      expect(
        file,
        contains(r'COVE_WEB_ORIGIN="${COVE_WEB_ORIGIN-$COVE_WEB_ORIGIN_DEFAULT}"'),
      );
    });

    test('build.sh, the smoke test and the manifest check read it', () {
      for (final script in [
        'build.sh',
        'tool/web_smoke.sh',
        'tool/check_app_links_manifest.sh',
      ]) {
        expect(_read(script), contains('cove_web_origin.sh'), reason: script);
      }
      expect(
        _read('build.sh'),
        contains(
          'flutter build web --release --dart-define=COVE_WEB_ORIGIN="\$COVE_WEB_ORIGIN"',
        ),
      );
    });

    test('the APK command in APP_LINKS_SETUP.md uses the same address', () {
      expect(
        _read('product/APP_LINKS_SETUP.md'),
        contains(
          'flutter build apk --release --dart-define=COVE_WEB_ORIGIN=$_cove',
        ),
      );
    });
  });

  group('web/.well-known/assetlinks.json', () {
    final json = jsonDecode(_read('web/.well-known/assetlinks.json')) as List;
    final entry = json.single as Map<String, dynamic>;
    final target = entry['target'] as Map<String, dynamic>;

    test('valid, for com.app.cove, every URL', () {
      expect(entry['relation'], [
        'delegate_permission/common.handle_all_urls',
      ]);
      expect(target['namespace'], 'android_app');
      expect(target['package_name'], 'com.app.cove');
    });

    test('carries real SHA-256 fingerprints, no placeholder', () {
      final fps = (target['sha256_cert_fingerprints'] as List).cast<String>();
      expect(fps, isNotEmpty);
      final shape = RegExp(r'^([0-9A-F]{2}:){31}[0-9A-F]{2}$');
      for (final f in fps) {
        expect(shape.hasMatch(f), isTrue, reason: f);
      }
      // The debug key's, which release builds are signed with today.
      expect(
        fps,
        contains(
          '8F:F2:0D:1D:C1:81:6E:9E:50:CE:29:A9:DD:B5:AB:32:'
          '9C:21:D7:69:54:3F:FB:83:60:97:7A:C8:60:AF:9B:E4',
        ),
      );
    });

    test('vercel.json serves build/web, so the file is reachable', () {
      final v = jsonDecode(_read('vercel.json')) as Map<String, dynamic>;
      expect(v['outputDirectory'], 'build/web');
    });
  });
}
