import 'package:flutter/material.dart';

import '../../documents/v3_documents_page.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_more_widgets_data.dart';
import 'home_small_widget.dart';

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Half-width Home `Documents` widget (change 18, Figma 692:12911,
/// `V3.12i`): "2 due soon · in 32 days", the next date ("22" in Space Mono
/// Cove 44 and "Nov") and "CAR INSURANCE RENEWS". A tap opens Documents
/// (behind the phone's lock, as from More).
///
/// Only the paper's name and date come onto Home. [data] null is the loading
/// state (NO-FRAME).
class V3DocumentsWidget extends StatelessWidget {
  static const ValueKey<String> cardKey =
      ValueKey<String>('v3_documents_widget');

  final V3DocumentsWidgetData? data;
  final VoidCallback? onTap;

  const V3DocumentsWidget({super.key, required this.data, this.onTap});

  @override
  Widget build(BuildContext context) {
    final d = data;
    final open = onTap ?? () => V3DocumentsPage.push(context);
    if (d == null) {
      // NO-FRAME: Documents widget loading (title and icon only).
      return V3HomeSmallWidget(
        key: cardKey,
        title: 'Documents',
        icon: V3IconKey.doc,
        semanticLabel: 'Documents',
        onTap: open,
      );
    }
    final boldText = MediaQuery.boldTextOf(context);
    final words = V3Text.small
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);
    final digits = V3Text.monoSmall
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);
    // Nothing due: the count of papers as the big thing (prototype
    // `docsWidget()`, NO-FRAME).
    final bigNumber = d.hasNext ? '${d.nextDate!.day}' : '${d.papers}';
    final bigWord = d.hasNext
        ? _months[d.nextDate!.month - 1]
        : (d.papers == 1 ? 'document' : 'documents');
    return V3HomeSmallWidget(
      key: cardKey,
      title: 'Documents',
      icon: V3IconKey.doc,
      semanticLabel: d.semanticLabel,
      onTap: open,
      line: V3HomeSmallWidget.monoDigits(d.line, words, digits),
      big: V3MonoFloorBox(
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: bigNumber,
                style: V3Text.monoBig
                    .copyWith(color: V3Colors.ink)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: ' $bigWord',
                style: V3Text.small
                    .copyWith(fontWeight: FontWeight.w600, color: V3Colors.ink)
                    .withBoldText(boldText),
              ),
            ],
          ),
        ),
      ),
      label: d.label,
    );
  }
}
