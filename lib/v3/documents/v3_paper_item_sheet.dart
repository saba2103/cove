import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/v3_widgets.dart';
import 'documents_providers.dart';
import 'paper_lock.dart';
import 'v3_add_paper_sheet.dart';
import 'v3_paper_view.dart';

/// A paper as a tall item sheet (V3.14f, changes 27, 34 and 44; Figma
/// `692:44282` Car insurance, `692:46366` Edit paper, `692:44595` Delete
/// this paper).
///
/// Replaces the paper page (`V3PaperPage`, V3.8h). Documents and its folders
/// stay pages; a paper opens over the page it was tapped on (PROPOSED 1).
/// The pencil turns the same sheet into Edit paper (the Add a paper form
/// filled in) with "Delete this paper" at its end. The file viewer and Add a
/// paper stay as they are.
abstract final class V3PaperItem {
  static const String editTitle = 'Edit document';

  /// The paper as a tall sheet page; [name] labels it until the row loads.
  static V3ItemPage page(String paperId, {String? name}) {
    final label = (name ?? '').trim();
    return V3ItemPage(
      id: 'paper:$paperId',
      name: label.isEmpty ? 'Document' : label,
      tall: true,
      editTitle: editTitle,
      editKey: V3PaperView.editKey,
      view: (_) => V3PaperView(paperId: paperId),
      edit: (_, form) => V3AddPaperSheet(
        key: ValueKey<String>('v3_edit_paper_form_$paperId'),
        editPaperId: paperId,
        form: form,
      ),
    );
  }

  /// Opens the paper over the page [context] is on. A locked Documents asks
  /// to unlock first; the sheet opens only once it is unlocked.
  static Future<void> open(BuildContext context, String paperId) async {
    final container = ProviderScope.containerOf(context, listen: false);
    if (container.read(paperLockProvider) != PaperLockState.unlocked) {
      await container.read(paperLockProvider.notifier).unlock();
      if (container.read(paperLockProvider) != PaperLockState.unlocked) return;
    }
    if (!context.mounted) return;
    final name = container.read(v3PaperByIdProvider(paperId)).value?.name;
    return V3ItemSheet.open(context, page(paperId, name: name));
  }
}
