// V3.10i: the data behind the Phase 10 benchmarks (desktop and device).
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/spends/v3_spends.dart';

/// 32 categories after the eight.
class V3FortyCategories extends V3CategorySettingsNotifier {
  @override
  V3CategorySettings build() => V3CategorySettings(
    custom: [
      for (var i = 1; i <= 32; i++)
        V3CustomCategory(
          name: 'Category $i',
          swatch: V3CategorySwatch.values[i % 8],
        ),
    ],
  );
}

/// The car insurance paper with ten photo pages.
V3MoreFixture v3PaperWithTenPages() {
  final b = V3MoreFixture.today();
  const v = 'paper_car_insurance_v1';
  return V3MoreFixture(
    lists: b.lists,
    items: b.items,
    moodEntries: b.moodEntries,
    goodThings: b.goodThings,
    moodAttachments: b.moodAttachments,
    folders: b.folders,
    papers: b.papers,
    paperVersions: b.paperVersions,
    paperFiles: [
      ...b.paperFiles.where((f) => f.versionId != v),
      for (var p = 1; p <= 10; p++)
        LocalPaperFile(
          id: '${v}_p$p',
          versionId: v,
          position: p,
          localPath: 'papers/${v}_p$p.enc',
          bytes: 240000,
          mime: 'image/png',
        ),
    ],
  );
}
