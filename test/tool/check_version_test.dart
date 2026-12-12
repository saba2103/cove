import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_version.dart';

void main() {
  group('displayVersion (V3.12a scheme)', () {
    const table = <String, String>{
      '3.0.0-alpha.9': 'v3-alpha.9',
      '3.1.0-alpha.1': 'v3.1-alpha.1',
      '3.2.0-alpha.3': 'v3.2-alpha.3',
      '3.0.0-beta.3': 'v3-beta.3',
      '1.0.0-beta.1': 'v1-beta.1',
      '1.0.0': 'v1',
      '3.0.0': 'v3',
    };
    for (final e in table.entries) {
      test('${e.key} -> ${e.value}', () {
        expect(displayVersion(e.key), e.value);
      });
    }
  });

  group('checkVersion', () {
    const pubspec = 'name: cove\nversion: 3.0.0-alpha.9+14\n';
    const models = "const String kCoveCurrentAppVersion = '3.0.0-alpha.9';";
    const about = "Text('Cove v3-alpha.9 (14) · Designed for Two')";

    test('passes when pubspec, the constant and About agree', () {
      expect(checkVersion(pubspec: pubspec, models: models, about: about), isNull);
    });

    test('fails when the constant disagrees with pubspec', () {
      expect(
        checkVersion(
          pubspec: pubspec,
          models: "const String kCoveCurrentAppVersion = '3.0.0';",
          about: about,
        ),
        contains('kCoveCurrentAppVersion says 3.0.0'),
      );
    });

    test('fails when the build number constant disagrees with pubspec', () {
      expect(
        checkVersion(
          pubspec: pubspec,
          models: "$models\nconst int kCoveCurrentBuildNumber = 13;",
          about: about,
        ),
        contains('kCoveCurrentBuildNumber says 13'),
      );
      expect(
        checkVersion(
          pubspec: pubspec,
          models: "$models\nconst int kCoveCurrentBuildNumber = 14;",
          about: about,
        ),
        isNull,
      );
    });

    test('fails when About shows another label', () {
      expect(
        checkVersion(pubspec: pubspec, models: models, about: "Text('Cove v3 (14)')"),
        contains('Cove v3-alpha.9 (14)'),
      );
    });

    test('fails when About shows another build number', () {
      expect(
        checkVersion(
          pubspec: pubspec,
          models: models,
          about: "Text('Cove v3-alpha.9 (15)')",
        ),
        isNotNull,
      );
    });

    test('fails with no version line', () {
      expect(checkVersion(pubspec: 'name: cove\n', models: models, about: about), isNotNull);
    });

    test('the repo itself passes', () {
      expect(
        checkVersion(
          pubspec: File('pubspec.yaml').readAsStringSync(),
          models: File('lib/features/changelog/changelog_models.dart').readAsStringSync(),
          about: File('lib/features/home/about_cove_screen.dart').readAsStringSync(),
        ),
        isNull,
      );
    });
  });
}
