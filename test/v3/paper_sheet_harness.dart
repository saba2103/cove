import 'package:cove/v3/documents/v3_paper_item_sheet.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';

/// V3.14f: a paper (was `V3PaperPage`) as its tall item sheet drawn inline
/// over the dim, no route (goldens, render and a11y checks).
Widget paperSheetPreview(String paperId, {String? name}) => V3ToastHost(
      child: V3ItemSheetPreview(
        background: const ColoredBox(color: V3Colors.bg),
        page: V3PaperItem.page(paperId, name: name),
      ),
    );
