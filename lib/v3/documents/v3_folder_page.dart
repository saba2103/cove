import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';

import '../shell/v3_nav.dart';
import 'v3_documents_page.dart';
import 'v3_documents_stack.dart';

/// A folder reached from outside Documents (a deep link): the Documents page
/// with that folder already open in place (`V3.19b` item 5; prototype
/// `SCREENS.folder`). Its arrow goes back where it came from, not to the
/// stack. Inside Documents a folder opens in place, never as a page.
class V3FolderPage extends StatelessWidget {
  static const String routeName = '/v3/more/documents/folder';

  /// The page and its parts (the Documents page's own keys).
  static const ValueKey<String> pageKey = V3DocumentsPage.pageKey;
  static const ValueKey<String> backKey = V3DocumentsPage.backKey;
  static const ValueKey<String> addKey = V3DocStack.addPaperKey;
  static ValueKey<String> paperRowKey(String id) => V3DocStack.paperRowKey(id);
  static ValueKey<String> countKey(String folderId) => V3DocStack.countKey(folderId);

  final String folderId;
  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3FolderPage({super.key, required this.folderId, this.hasBottomNav = true, this.onSelectNavPlace});

  static Future<void> push(
    BuildContext context, {
    required String folderId,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          settings: RouteSettings(name: routeName, arguments: folderId),
          builder: (_) => V3FolderPage(folderId: folderId, hasBottomNav: hasBottomNav, onSelectNavPlace: onSelectNavPlace),
        ),
      );

  @override
  Widget build(BuildContext context) => V3DocumentsPage(
        hasBottomNav: hasBottomNav,
        onSelectNavPlace: onSelectNavPlace,
        initialFolderId: folderId,
        folderOnly: true,
      );
}
