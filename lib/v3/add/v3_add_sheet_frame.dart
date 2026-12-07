import 'package:flutter/material.dart';

import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_discard_guard.dart';
import '../widgets/v3_icons.dart';
import '../widgets/v3_primary_icons.dart';
import '../widgets/v3_sheet.dart';

/// Shared Add sheet frame used by all four v3 Add types (`Spend`, `Saving`,
/// `Plan`, `To-do`) and `Add again` (`V3.2c` item 2, Figma `486:15469` &
/// `486:15859`, `02-design/components.md`).
///
/// Provides:
/// - [V3Sheet] container (`24dp` top squircle, `36×4dp` drag handle, drag-down
///   to close).
/// - Shared top bar: `48×48dp` `<` back chevron ([backButtonKey]), optional
///   isometric [typeIcon], and [headerTitle] + optional [stepLabel]
///   (e.g. `"New spend · 1/2"` or `"Add again"`).
/// - Rule 6 `"Discard this?"` through [V3DiscardGuard]: closing after a tap
///   or typing inside the form, or with [hasUnsavedInput], asks first.
class V3AddSheetFrame extends StatefulWidget {
  static const ValueKey<String> frameKey =
      ValueKey<String>('v3_add_sheet_frame');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_add_sheet_back');
  static const ValueKey<String> headerLabelKey =
      ValueKey<String>('v3_add_sheet_header_label');

  /// Primary type icon shown next to [headerTitle] (e.g. [V3PrimaryIconKey.spend]).
  /// Omit (`null`) on sub-frames like `"Add again"` (`486:15859`) where Figma
  /// shows only `<` and the centred label.
  final V3PrimaryIconKey? typeIcon;

  /// Header label (`"New spend"`, `"Add again"`, `"New saving"`, `"New plan"`, `"New to-do"`).
  final String headerTitle;

  /// Optional step counter (`"1/2"`, `"2/2"`), rendered in `SpaceMonoCove` after `" · "`.
  final String? stepLabel;

  /// Whether the user has typed or entered unsaved input on the active sheet.
  /// When `true`, closing via drag-down, grabber, scrim, or system-back exit
  /// prompts `"Discard this?"` before dismissing.
  final bool hasUnsavedInput;

  /// Invoked when the `<` back chevron is tapped (for example, stepping back
  /// within a flow or returning to the `+` picker). When `null`, `<` requests
  /// closing the sheet (respecting [hasUnsavedInput]).
  final VoidCallback? onBack;

  /// Invoked when the sheet should close after passing the discard guard
  /// (`Navigator.of(context).pop()` by default).
  final VoidCallback? onCloseConfirmed;

  /// Intercepts system Back (`PopScope`). When `true`, system Back steps back
  /// via [onBack] when [hasUnsavedInput] is `false`, or prompts `"Discard this?"`
  /// when closing with unsaved input.
  final bool interceptSystemBack;

  /// Optional callback invoked inside a single-step sub-flow before closing on
  /// system Back (`true` if consumed by an inner step).
  final bool Function()? onTryStepBack;

  /// Horizontal inset applied around [child] inside [V3Sheet] (`20dp` by default;
  /// pass `0` when [child] renders full-bleed horizontal strips).
  final double bodyHorizontalPadding;

  /// Puts [stepLabel] at the right of the header instead of after the title
  /// (`"New plan"` ... `"1/2"`, 486:29793).
  final bool stepAtEnd;

  final Widget child;

  const V3AddSheetFrame({
    super.key,
    this.typeIcon,
    required this.headerTitle,
    this.stepLabel,
    this.hasUnsavedInput = false,
    this.onBack,
    this.onCloseConfirmed,
    this.interceptSystemBack = true,
    this.onTryStepBack,
    this.bodyHorizontalPadding = V3Space.pageMargin,
    this.stepAtEnd = false,
    required this.child,
  });

  @override
  State<V3AddSheetFrame> createState() => V3AddSheetFrameState();
}

class V3AddSheetFrameState extends State<V3AddSheetFrame> {
  final GlobalKey<V3DiscardGuardState> _guard =
      GlobalKey<V3DiscardGuardState>();

  bool get _changed =>
      _guard.currentState?.changed ?? widget.hasUnsavedInput;

  void _performClose() {
    if (!mounted) return;
    if (widget.onCloseConfirmed != null) {
      widget.onCloseConfirmed!();
    } else {
      Navigator.of(context).pop();
    }
  }

  /// Requests closing the sheet, presenting `"Discard this?"` only when
  /// [V3AddSheetFrame.hasUnsavedInput] is `true`.
  Future<void> requestClose() async {
    final guard = _guard.currentState;
    if (guard == null) return _performClose();
    await guard.requestClose<void>();
  }

  void _handleBackTap() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (widget.onBack != null) {
      widget.onBack!();
    } else {
      requestClose();
    }
  }

  Widget _buildHeader(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final backButton = Semantics(
      container: true,
      button: true,
      label: 'Back',
      onTap: _handleBackTap,
      excludeSemantics: true,
      child: GestureDetector(
        key: V3AddSheetFrame.backButtonKey,
        behavior: HitTestBehavior.opaque,
        onTap: _handleBackTap,
        child: const SizedBox(
          width: V3Size.minTapTarget,
          height: V3Size.minTapTarget,
          child: Align(
            alignment: Alignment.centerLeft,
            child: V3Icon(
              icon: V3IconKey.chevronLeft,
              size: V3Size.addHeaderChevron,
              color: V3Colors.graphite,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
    );

    final titleStyle = V3Text.pill
        .copyWith(color: V3Colors.graphite)
        .resolveBold(context);
    final stepStyle = V3Text.monoSmall
        .copyWith(
          fontWeight: FontWeight.w400,
          color: V3Colors.midText,
        )
        .resolveBold(context);

    final labelRich = Text.rich(
      key: V3AddSheetFrame.headerLabelKey,
      TextSpan(
        children: [
          TextSpan(text: widget.headerTitle),
          if (!widget.stepAtEnd &&
              widget.stepLabel != null &&
              widget.stepLabel!.isNotEmpty) ...[
            const TextSpan(text: ' · '),
            TextSpan(text: widget.stepLabel!, style: stepStyle),
          ],
        ],
      ),
      style: titleStyle,
      textAlign: TextAlign.center,
    );

    final centreGroup = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.typeIcon != null) ...[
          V3PrimaryIcon(
            icon: widget.typeIcon!,
            size: V3Size.fabIcon,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: V3Space.navPadding),
        ],
        Flexible(child: labelRich),
      ],
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          backButton,
          Expanded(
            child: Align(
              alignment: Alignment.center,
              child: centreGroup,
            ),
          ),
          if (widget.stepAtEnd && widget.stepLabel != null)
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: V3Size.minTapTarget),
              child: Text(
                widget.stepLabel!,
                textAlign: TextAlign.right,
                semanticsLabel: 'Step ${widget.stepLabel!.replaceAll('/', ' of ')}',
                style: stepStyle.copyWith(color: V3Colors.graphite),
              ),
            )
          else if (textScale <= 1.35)
            const SizedBox(width: V3Size.minTapTarget),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sheet = V3Sheet(
      key: V3AddSheetFrame.frameKey,
      topBar: _buildHeader(context),
      onDismiss: requestClose,
      childHorizontalPadding: widget.bodyHorizontalPadding,
      child: widget.child,
    );

    final guarded = V3DiscardGuard(
      key: _guard,
      isChanged: () => widget.hasUnsavedInput,
      onClose: _performClose,
      interceptBack: !widget.interceptSystemBack,
      child: sheet,
    );

    if (!widget.interceptSystemBack) {
      return guarded;
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (widget.onTryStepBack != null && widget.onTryStepBack!()) {
          return;
        }
        if (!_changed && widget.onBack != null) {
          widget.onBack!();
          return;
        }
        requestClose();
      },
      child: guarded,
    );
  }
}
