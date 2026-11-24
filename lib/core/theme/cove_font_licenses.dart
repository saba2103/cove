import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool _coveFontLicensesRegistered = false;

/// Registers the bundled SIL Open Font Licence 1.1 texts for Cove's v3
/// (`Urbanist`, `SpaceMonoCove`) and v2 (`PlusJakartaSans`, `LibreBodoni`)
/// typefaces with Flutter's [LicenseRegistry].
///
/// Safe to call more than once; registration runs lazily only when licences
/// are queried.
void registerCoveFontLicenses({AssetBundle? bundle}) {
  if (_coveFontLicensesRegistered) return;
  _coveFontLicensesRegistered = true;

  final effectiveBundle = bundle ?? rootBundle;
  const entries = <(List<String>, String)>[
    (['Urbanist'], 'assets/fonts/OFL-Urbanist.txt'),
    (['SpaceMonoCove'], 'assets/fonts/OFL-SpaceMonoCove.txt'),
    (['PlusJakartaSans', 'LibreBodoni'], 'assets/fonts/OFL.txt'),
  ];

  LicenseRegistry.addLicense(() async* {
    for (final (packages, assetPath) in entries) {
      final text = await effectiveBundle.loadString(assetPath);
      yield LicenseEntryWithLineBreaks(packages, text);
    }
  });
}
