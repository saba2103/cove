import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../reports/v3_month_report_sheet.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_data.dart';

/// Pinned Home state card for an unseen completed monthly report (`V3.3h`
/// Part 2a; Figma `486:11757` inside `486:11744` `Home · Month end`,
/// `03-prototype/src/home.js:58`).
///
/// - White `paper` `r14` squircle card pinned above `V3HomeGrid` when no
///   payment has slipped and the completed previous month has unseen report
///   activity for the current viewer.
/// - Title: `"<Month> report is ready"` (`17dp` SemiBold `ink`).
/// - Subtitle: `"Ten minutes on the 1st, both of you. One look back, one decision."`
/// - Actions: burnt `"Open the report"` (opens [V3MonthReportSheet]) and
///   outlined `"Later"` (dismisses the Home card for this person & month with
///   a `3.2 s` Undo toast). Gone once marked seen or dismissed.
class V3MonthReportReadyCard extends ConsumerWidget {
  static const ValueKey<String> cardKey =
      ValueKey<String>('v3_month_report_ready_card');
  static const ValueKey<String> openReportButtonKey =
      ValueKey<String>('v3_month_report_ready_open_button');
  static const ValueKey<String> laterButtonKey =
      ValueKey<String>('v3_month_report_ready_later_button');

  static const double _kSmallButtonOverhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final V3MonthReportReadyCardData data;
  final VoidCallback? onOpenReport;
  final VoidCallback? onLater;

  const V3MonthReportReadyCard({
    super.key,
    required this.data,
    this.onOpenReport,
    this.onLater,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final titleText = '${data.monthName} report is ready';
    const subtitleText =
        'Ten minutes on the 1st, both of you. One look back, one decision.';

    void handleOpenReport() {
      if (onOpenReport != null) {
        onOpenReport!();
        return;
      }
      unawaited(
        V3MonthReportSheet.show(
          context: context,
          month: data.month,
        ),
      );
    }

    void handleLater() {
      if (onLater != null) {
        onLater!();
        return;
      }
      unawaited(
        dismissV3HomeMonthReportCardWithUndo(
          context,
          ref,
          month: data.month,
        ),
      );
    }

    return Semantics(
      key: cardKey,
      container: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: CoveShape.decoration(
          V3Radius.card,
          color: V3Colors.paper,
          smoothing: V3Radius.smoothing,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            V3Space.md,
            V3Space.md,
            V3Space.md,
            V3Space.md - _kSmallButtonOverhang,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                container: true,
                label: '$titleText. $subtitleText',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      titleText,
                      style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                    ),
                    const SizedBox(height: V3Space.xs),
                    V3InlineMonoText(
                      text: subtitleText,
                      proseStyle: V3Text.secondary.copyWith(
                        color: V3Colors.graphite,
                      ),
                      monoStyle: V3Text.monoRow.copyWith(
                        fontWeight: FontWeight.w400,
                        color: V3Colors.graphite,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(
                height: V3Space.cardPadding - _kSmallButtonOverhang,
              ),
              Wrap(
                spacing: V3Space.sm,
                runSpacing: V3Space.xxs,
                children: [
                  V3Button.primary(
                    key: openReportButtonKey,
                    label: 'Open the report',
                    size: V3ButtonSize.small,
                    semanticLabel: 'Open the ${data.monthName} report',
                    onPressed: handleOpenReport,
                  ),
                  V3Button.secondary(
                    key: laterButtonKey,
                    label: 'Later',
                    size: V3ButtonSize.small,
                    outlined: true,
                    semanticLabel: 'Dismiss ${data.monthName} report card for later',
                    onPressed: handleLater,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
