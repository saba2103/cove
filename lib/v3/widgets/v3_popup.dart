import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_max_width.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_button.dart';
import 'v3_sheet.dart';
import 'v3_toast.dart';

/// The pop-up surface for quick decisions (change 59; Figma `692:19283`,
/// prototype `.sw-wrap.pop .sheet`): a card in the middle of the screen.
///
/// - 20 from each side (353 wide at 393), radius [V3Radius.sheet] (24), no
///   grabber, [V3Colors.bg] like the sheet.
/// - Inside: 24 above and below, 20 at the sides (Figma `692:19286`; the
///   prototype's `.body` has 20 below, Figma wins for layout).
/// - Two soft shadows ([V3Shadow.popup]: 2 / 6 at 6%, 20 / 48 at 18%).
/// - Scrolls inside when the screen is shorter than the card.
class V3Popup extends StatelessWidget {
  static const ValueKey<String> cardKey = ValueKey<String>('v3_popup_card');

  /// Inside padding (Figma `692:19286`: question at 24, buttons end 24 above
  /// the card's foot, 20 at the sides).
  static const EdgeInsets padding = EdgeInsets.fromLTRB(
    V3Space.pageMargin,
    V3Space.lg,
    V3Space.pageMargin,
    V3Space.lg,
  );

  /// Scale the card starts from (prototype `scale(.96)`).
  static const double startScale = 0.96;

  final Widget child;

  /// The dialog's name for a screen reader (the question).
  final String? semanticLabel;

  /// V3.14j: the caps line and the title a small choice carried as a
  /// sheet, drawn the same way at the top of the card.
  final String? capsLabel;
  final String? title;

  const V3Popup({
    super.key,
    required this.child,
    this.semanticLabel,
    this.capsLabel,
    this.title,
  });

  /// Shows [builder]'s widget (usually a [V3Popup]) as a centred pop-up over
  /// [V3Colors.scrim]. A tap on the dim and Android back both pop with `null`,
  /// the same as the No button. The keyboard lifts the card. While it is
  /// mounted, [V3Sheet.hasOpenModalSheet] is `true` ([V3ModalTracker]).
  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
    String barrierLabel = 'Close',
  }) {
    return Navigator.of(context).push<T>(
      V3PopupRoute<T>(
        builder: builder,
        dismissible: barrierDismissible,
        label: barrierLabel,
        reduceMotion: MediaQuery.disableAnimationsOf(context),
      ),
    );
  }

  Widget _content() {
    if (capsLabel == null && title == null) return child;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (capsLabel != null) ...[
          Text(
            capsLabel!.toUpperCase(),
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.sm),
        ],
        if (title != null) ...[
          Semantics(
            header: true,
            child: Text(
              title!,
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.md),
        ],
        child,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget card = DecoratedBox(
      key: cardKey,
      decoration: CoveShape.decoration(
        V3Radius.sheet,
        color: V3Colors.bg,
        shadows: V3Shadow.popup,
        smoothing: V3Radius.smoothing,
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(
          shape: CoveShape.border(
            V3Radius.sheet,
            smoothing: V3Radius.smoothing,
          ),
        ),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: padding,
          child: SizedBox(width: double.infinity, child: _content()),
        ),
      ),
    );
    if (Material.maybeOf(context) == null) {
      card = Material(type: MaterialType.transparency, child: card);
    }
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: semanticLabel ?? title ?? capsLabel,
      child: card,
    );
  }
}

/// The route behind [V3Popup.show]: the dim is ink at 42% and is not a
/// screen-reader stop; the card scales in from 96% and fades in over
/// [V3Motion.popup] (260 ms). Reduce Motion gives a plain fade.
class V3PopupRoute<T> extends PopupRoute<T> {
  final WidgetBuilder builder;
  final bool dismissible;
  final String label;
  final bool reduceMotion;

  V3PopupRoute({
    required this.builder,
    required this.dismissible,
    required this.label,
    required this.reduceMotion,
  });

  @override
  Color? get barrierColor => V3Colors.scrim;

  @override
  bool get barrierDismissible => dismissible;

  @override
  String? get barrierLabel => label;

  @override
  bool get semanticsDismissible => false;

  @override
  Duration get transitionDuration => V3Motion.popup;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return V3ModalTracker(
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: Center(
            child: ConstrainedBox(
              constraints: CoveMaxWidth.constraintsFor(context),
              child: Padding(
                padding: const EdgeInsets.all(V3Space.pageMargin),
                child: Builder(builder: builder),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: V3Motion.easing,
      reverseCurve: V3Motion.easing.flipped,
    );
    final fade = FadeTransition(opacity: curved, child: child);
    if (reduceMotion || MediaQuery.disableAnimationsOf(context)) return fade;
    return ScaleTransition(
      scale: Tween<double>(begin: V3Popup.startScale, end: 1).animate(curved),
      child: fade,
    );
  }
}

/// One quiet row in a confirm: a label and a value with mono digits, a
/// hairline under it (change 57: **Stops · ₹15,000 a month**).
class V3ConfirmRow {
  final String label;
  final String value;
  const V3ConfirmRow(this.label, this.value);
}

/// The one confirm (changes 49 and 57; Figma `692:19283`): the question in
/// caps, the thing's name alone, optional quiet rows, one line on what
/// happens, a burnt Yes and a white No side by side. The Yes button takes
/// focus first. With [requireTyped], Yes stays at 40% until the word is typed.
class V3ConfirmPopup extends StatefulWidget {
  static const ValueKey<String> popupKey = ValueKey<String>('v3_confirm_popup');
  static const ValueKey<String> defaultYesKey = ValueKey<String>(
    'v3_confirm_yes',
  );
  static const ValueKey<String> defaultNoKey = ValueKey<String>(
    'v3_confirm_no',
  );
  static const ValueKey<String> defaultTypedKey = ValueKey<String>(
    'v3_confirm_typed',
  );

  /// Disabled Yes opacity while [requireTyped] is not met (prototype
  /// `.btn[disabled]{opacity:.4}`).
  static const double disabledOpacity = 0.4;

  final String question;
  final String? title;
  final Widget? titleWidget;
  final List<V3ConfirmRow> rows;
  final String? line;
  final Widget? lineWidget;

  /// Anything that sits between the line and the buttons (a choice of
  /// chips, a field); `null` for a plain confirm.
  final Widget? extra;

  /// A quiet note under the buttons (Delete this spend's budget line).
  final Widget? footer;
  final String yesLabel;
  final String noLabel;
  final VoidCallback? onYes;
  final VoidCallback? onNo;
  final Key? yesKey;
  final Key? noKey;
  final Key? questionKey;
  final Key? titleKey;
  final Key? lineKey;
  final String? requireTyped;
  final Key? typedFieldKey;

  /// Disables both buttons (an action is running).
  final bool busy;

  /// Yes above No, full width: for a Yes too long for half the row (the
  /// burnt "Delete everything", which would wrap inside the pill).
  final bool stackButtons;

  const V3ConfirmPopup({
    super.key,
    required this.question,
    this.title,
    this.titleWidget,
    this.rows = const [],
    this.line,
    this.lineWidget,
    this.extra,
    this.footer,
    required this.yesLabel,
    required this.noLabel,
    this.onYes,
    this.onNo,
    this.yesKey,
    this.noKey,
    this.questionKey,
    this.titleKey,
    this.lineKey,
    this.requireTyped,
    this.typedFieldKey,
    this.busy = false,
    this.stackButtons = false,
  });

  /// Shows a [V3ConfirmPopup] and resolves to `true` on Yes. A tap on the dim,
  /// Android back and No resolve to `false`. When [undoToast] is given and
  /// the answer is Yes, it is shown (the toast with Undo where the thing can
  /// come back; leave it `null` for a paper or for everything).
  static Future<bool> ask(
    BuildContext context, {
    Key? key,
    required String question,
    String? title,
    Widget? titleWidget,
    List<V3ConfirmRow> rows = const [],
    String? line,
    Widget? lineWidget,
    Widget? extra,
    Widget? footer,
    required String yesLabel,
    required String noLabel,
    Key? yesKey,
    Key? noKey,
    Key? questionKey,
    Key? titleKey,
    Key? lineKey,
    String? requireTyped,
    Key? typedFieldKey,
    CoveToastEntry? undoToast,
  }) async {
    final toasts = V3ToastHost.maybeOf(context);
    final res = await V3Popup.show<bool>(
      context: context,
      barrierLabel: noLabel,
      builder: (_) => V3ConfirmPopup(
        key: key ?? popupKey,
        question: question,
        title: title,
        titleWidget: titleWidget,
        rows: rows,
        line: line,
        lineWidget: lineWidget,
        extra: extra,
        footer: footer,
        yesLabel: yesLabel,
        noLabel: noLabel,
        yesKey: yesKey,
        noKey: noKey,
        questionKey: questionKey,
        titleKey: titleKey,
        lineKey: lineKey,
        requireTyped: requireTyped,
        typedFieldKey: typedFieldKey,
      ),
    );
    final yes = res == true;
    if (yes && undoToast != null) toasts?.show(undoToast);
    return yes;
  }

  @override
  State<V3ConfirmPopup> createState() => _V3ConfirmPopupState();
}

class _V3ConfirmPopupState extends State<V3ConfirmPopup> {
  // Change 57: the line under a confirm has line height 22 on 15.
  static const double _lineHeight = 22 / 15;

  final TextEditingController _typed = TextEditingController();

  bool get _typedOk =>
      widget.requireTyped == null ||
      _typed.text.trim().toUpperCase() == widget.requireTyped;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _yes() =>
      widget.onYes != null ? widget.onYes!() : Navigator.of(context).pop(true);

  void _no() =>
      widget.onNo != null ? widget.onNo!() : Navigator.of(context).pop(false);

  @override
  Widget build(BuildContext context) {
    final proseLine = V3Text.secondary.copyWith(
      color: V3Colors.graphite,
      height: _lineHeight,
    );
    final monoLine = proseLine.copyWith(
      fontFamily: V3Text.monoFamily,
      fontWeight: FontWeight.w400,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final rowLabel = V3Text.rowTitle.copyWith(
      color: V3Colors.ink,
      fontWeight: FontWeight.w500,
    );
    final rowValue = rowLabel.copyWith(color: V3Colors.graphite);

    final yesEnabled = _typedOk && !widget.busy;
    final yes = V3Button.primary(
      key: widget.yesKey ?? V3ConfirmPopup.defaultYesKey,
      label: widget.yesLabel,
      expand: true,
      // V3.20i: with a word to type, focus lands on the field instead.
      autofocus: widget.requireTyped == null,
      disabledOpacity: V3ConfirmPopup.disabledOpacity,
      onPressed: yesEnabled ? _yes : null,
    );
    final no = V3Button.secondary(
      key: widget.noKey ?? V3ConfirmPopup.defaultNoKey,
      label: widget.noLabel,
      expand: true,
      onPressed: widget.busy ? null : _no,
    );

    final hasTitle = widget.titleWidget != null || widget.title != null;
    final hasLine = widget.lineWidget != null || widget.line != null;

    return V3Popup(
      semanticLabel: widget.question,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              widget.question.toUpperCase(),
              key: widget.questionKey,
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            ),
          ),
          if (hasTitle) ...[
            const SizedBox(height: V3Space.sm),
            widget.titleWidget ??
                Text(
                  widget.title!,
                  key: widget.titleKey,
                  style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
                ),
          ],
          if (widget.rows.isNotEmpty) ...[
            const SizedBox(height: V3Space.sheetTopPadding),
            for (final r in widget.rows)
              Container(
                padding: const EdgeInsets.symmetric(vertical: V3Space.md),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: V3Colors.line,
                      width: V3Size.hairline,
                    ),
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, box) => Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                        child: Text(r.label, style: rowLabel),
                      ),
                      const SizedBox(width: V3Space.gridGap),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: V3InlineMonoText(
                            text: r.value,
                            textAlign: TextAlign.right,
                            proseStyle: rowValue,
                            monoStyle: rowValue.copyWith(
                              fontFamily: V3Text.monoFamily,
                              fontWeight: FontWeight.w400,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
          if (hasLine) ...[
            SizedBox(
              height: widget.rows.isNotEmpty
                  ? V3Space.gridGap
                  : (hasTitle ? V3Space.sheetTopPadding : V3Space.sm),
            ),
            widget.lineWidget ??
                V3InlineMonoText(
                  key: widget.lineKey,
                  text: widget.line!,
                  proseStyle: proseLine,
                  monoStyle: monoLine,
                ),
          ],
          if (widget.extra != null) ...[
            const SizedBox(height: V3Space.md),
            widget.extra!,
          ],
          if (widget.requireTyped != null) ...[
            const SizedBox(height: V3Space.md),
            // V3.20i: the field carries the words as its label.
            ExcludeSemantics(
              child: Text(
                'TYPE ${widget.requireTyped} TO CONFIRM',
                style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              ),
            ),
            Semantics(
              label: 'Type ${widget.requireTyped} to confirm',
              child: TextField(
                key: widget.typedFieldKey ?? V3ConfirmPopup.defaultTypedKey,
                controller: _typed,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [UpperCaseTextFormatter()],
                style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                cursorColor: V3Colors.ink,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: widget.requireTyped,
                  hintStyle: V3Text.rowTitle.copyWith(color: V3Colors.midText),
                  semanticCounterText: '',
                  isDense: true,
                  // A 48 tap target (Android guideline); the frame's field is 41.
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: V3Space.md,
                  ),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: V3Colors.midMark),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: V3Colors.ink),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: V3Space.pickerSectionTop),
          LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(1.0);
              if (widget.stackButtons ||
                  scale > 1.35 ||
                  constraints.maxWidth < 260.0) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    yes,
                    const SizedBox(height: V3Space.sheetTopPadding),
                    no,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: yes),
                  const SizedBox(width: V3Space.sheetTopPadding),
                  Expanded(child: no),
                ],
              );
            },
          ),
          if (widget.footer != null) ...[
            const SizedBox(height: V3Space.gridGap),
            widget.footer!,
          ],
        ],
      ),
    );
  }
}

/// Upper-cases what is typed (the DELETE field).
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}
