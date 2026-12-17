import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// V3.14f guards for the paper as an item sheet. The behaviour (view read
/// only, the pencil, Save, Cancel and Discard, Delete with no Undo, the
/// unlock first, opening over Documents and a folder) is tested against a
/// real database in `v3_documents_pages_test.dart`, group "V3.14f".
void main() {
  Iterable<File> dartFiles(String dir) => Directory(dir)
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));

  test('no code names or pushes the old paper page any more', () {
    final hits = <String>[];
    final old = RegExp(r'\bV3PaperPage\b(?!`)');
    for (final f in dartFiles('lib')) {
      for (final (i, l) in f.readAsLinesSync().indexed) {
        final t = l.trimLeft();
        if (t.startsWith('//')) continue;
        if (old.hasMatch(l) || l.contains('v3_paper_page.dart')) {
          hits.add('${f.path}:${i + 1}');
        }
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
    expect(File('lib/v3/documents/v3_paper_page.dart').existsSync(), isFalse);
  });

  test('no route pushes the paper view; it opens through V3PaperItem', () {
    final hits = <String>[];
    final push = RegExp(r'(PageRoute|push)[^\n]*V3PaperView\(');
    for (final f in dartFiles('lib')) {
      final s = f.readAsStringSync();
      if (push.hasMatch(s)) hits.add(f.path);
    }
    expect(hits, isEmpty);
    // V3.19b: a folder opens in place on Documents, which opens its papers.
    for (final f in [
      'lib/v3/documents/v3_documents_page.dart',
    ]) {
      expect(File(f).readAsStringSync(), contains('V3PaperItem.open('), reason: f);
    }
  });

  test('the view and Edit document are secure and behind the lock gate', () {
    final view = File('lib/v3/documents/v3_paper_view.dart').readAsStringSync();
    final viewState = view.substring(
      view.indexOf('class _V3PaperViewState'),
      view.indexOf('class _PhotoStrip'),
    );
    expect(viewState, contains('V3SecureScope('));
    expect(viewState, contains('V3DocumentsLockGate('));
    final add = File('lib/v3/documents/v3_add_paper_sheet.dart').readAsStringSync();
    final edit = add.substring(add.indexOf('Widget _buildEdit('));
    expect(edit, contains('V3SecureScope('));
    expect(edit, contains('V3DocumentsLockGate('));
    // Delete moved from the view into Edit document (34).
    expect(view.contains("'Delete this document'"), isFalse);
    expect(edit, contains("label: 'Delete this document'"));
    // No Undo on a deleted paper (V3.14b).
    final del = add.substring(add.indexOf('Future<void> _deleteEdit('), add.indexOf('Future<void> _pickRemind('));
    expect(del.contains('onUndo'), isFalse);
  });
}
