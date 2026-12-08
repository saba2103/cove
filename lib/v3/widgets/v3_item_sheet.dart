import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_discard_guard.dart';
import 'v3_icons.dart';
import 'v3_page_header.dart';
import 'v3_sheet.dart';
import 'v3_toast.dart';

/// Builds the form an item's pencil turns its sheet into.
typedef V3ItemFormBuilder =
    Widget Function(BuildContext context, V3ItemForm form);

/// One item shown in a [V3ItemSheet] (change 44): its read-only view and,
/// when it can change, the form the pencil opens.
@immutable
class V3ItemPage {
  /// Identity, so the same item is not stacked twice.
  final String id;

  /// The thing's name: the dialog label, `Edit <name>` on the pencil and the
  /// `‹ <name>` back row of a view stacked on it.
  final String name;

  /// Big items (a category, a loan, a goal...) open 54dp from the top and
  /// scroll inside; short ones are as tall as their content.
  final bool tall;

  final WidgetBuilder view;

  /// Title in the Cancel · Edit … · Save bar.
  final String? editTitle;
  final V3ItemFormBuilder? edit;

  /// Key for this item's pencil (keeps older test keys working).
  final Key? editKey;

  /// The thing's icon on the left of the top row (change 44: bills, incomes,
  /// routines and plans keep their icon); the ‹ back row takes its place when
  /// a view is stacked.
  final Widget? leading;

  /// Wraps the pencil so a live item can hide it (a loan that closes while
  /// its sheet is open). Returns [pencil] or nothing.
  final Widget Function(BuildContext context, Widget pencil)? editGate;

  const V3ItemPage({
    required this.id,
    required this.name,
    required this.view,
    this.tall = false,
    this.editTitle,
    this.edit,
    this.editKey,
    this.leading,
    this.editGate,
  });

  bool get canEdit => edit != null;
}

/// What the item sheet hands an edit form: the bar's Save, the form's own
/// sense of a change, and the ways back to the view.
class V3ItemForm {
  final V3ItemSheetState _sheet;
  VoidCallback? _save;
  bool _canSave = false;

  V3ItemForm._(this._sheet);

  /// The form's own sense of a change (or-ed with the tap mark of
  /// [V3DiscardGuard]).
  bool Function()? isChanged;

  /// Hooks the bar's Save to [save]; `null` dims it. Safe to call in build.
  void setSave(VoidCallback? save) {
    _save = save;
    final can = save != null;
    if (can == _canSave) return;
    _canSave = can;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_sheet.mounted) _sheet._refresh();
    });
  }

  /// Saved: the sheet becomes the view again ([replaceWith] when the item's
  /// id changed on save).
  void saved({V3ItemPage? replaceWith}) => _sheet._endEdit(replaceWith);

  /// Closes the whole sheet without asking (after a confirmed delete).
  void closeSheet() => _sheet._closeNow();

  /// The toast host above the sheet (Saved changes shows over the view),
  /// or the page's when the sheet opened straight into the form and closes
  /// on Save.
  V3ToastHostState? get toastHost =>
      _sheet.widget.editFirst ? _sheet.widget.pageToastHost : _sheet.toastHost;

  /// The toast host of the page under the sheet (a delete's Undo).
  V3ToastHostState? get pageToastHost => _sheet.widget.pageToastHost;
}

/// The item sheet (V3.14c, change 44; Figma `692:16547`, `692:16264`,
/// `692:43826`; prototype `wave8.js` `IV`, `SHEETS.itemView`, `ivChrome`).
///
/// - **View:** over the dimmed page, radius 24 on top, a grabber, a top row
///   with the pencil and close (40dp round `paper` buttons, 8 apart, top
///   right). Close, a drag down and a tap on the dim close it.
/// - **Edit:** the pencil turns the same widget into the form at full
///   height, with one bar: Cancel · Edit … · Save. Save or Cancel land on
///   the view; a changed form asks "Discard this?" first.
/// - **Stacked:** [push] swaps a view in place; the top row then shows
///   `‹ <first view>` on the left.
/// - Android back: from a view closes, from a stacked view goes back one,
///   from a form does the same as Cancel.
class V3ItemSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>('v3_item_sheet');
  static const ValueKey<String> closeKey = ValueKey<String>(
    'v3_item_sheet_close',
  );
  static const ValueKey<String> editKey = ValueKey<String>(
    'v3_item_sheet_edit',
  );
  static const ValueKey<String> backKey = ValueKey<String>(
    'v3_item_sheet_back',
  );
  static const ValueKey<String> cancelKey = ValueKey<String>(
    'v3_item_sheet_cancel',
  );
  static const ValueKey<String> saveKey = ValueKey<String>(
    'v3_item_sheet_save',
  );
  static const ValueKey<String> barTitleKey = ValueKey<String>(
    'v3_item_sheet_bar_title',
  );
  static const ValueKey<String> dimKey = ValueKey<String>('v3_item_sheet_dim');

  final V3ItemPage initial;

  /// Runs instead of `Navigator.pop` when the sheet closes.
  final VoidCallback? onClose;

  /// The page's toast host, captured when the sheet opened.
  final V3ToastHostState? pageToastHost;

  /// Opens straight into the form (V3.14g: a category's swipe pencil);
  /// Cancel and Save then close the sheet instead of showing the view.
  final bool editFirst;

  const V3ItemSheet({
    super.key,
    required this.initial,
    this.onClose,
    this.pageToastHost,
    this.editFirst = false,
  });

  /// Opens [page] as a sheet over the page [context] belongs to
  /// (PROPOSED 1: an item opened from anywhere opens over where you are).
  static Future<void> show(
    BuildContext context,
    V3ItemPage page, {
    V3ToastHostState? pageToastHost,
    bool editFirst = false,
  }) {
    final pageToasts = pageToastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Close',
      builder: (_) => V3ItemSheet(
        initial: page,
        pageToastHost: pageToasts,
        editFirst: editFirst,
      ),
    );
  }

  static V3ItemSheetState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<V3ItemSheetState>();

  /// Opens [page] in place when [context] is inside an item sheet, else as
  /// a new sheet over the page.
  static Future<void> open(
    BuildContext context,
    V3ItemPage page, {
    V3ToastHostState? pageToastHost,
  }) {
    final sheet = maybeOf(context);
    if (sheet != null) {
      sheet.push(page);
      return Future<void>.value();
    }
    return show(context, page, pageToastHost: pageToastHost);
  }

  @override
  State<V3ItemSheet> createState() => V3ItemSheetState();
}

class V3ItemSheetState extends State<V3ItemSheet> {
  final GlobalKey<V3ToastHostState> _toastKey = GlobalKey<V3ToastHostState>();
  final GlobalKey<V3DiscardGuardState> _guardKey =
      GlobalKey<V3DiscardGuardState>();
  late final List<V3ItemPage> _stack = [widget.initial];

  /// The sheet's one scroll view: a view swapped in starts at its top, and
  /// ‹ back returns to where the view under it was (V3.14e).
  final ScrollController _scroll = ScrollController();
  final List<double> _offsets = [];
  V3ItemForm? _form;
  bool _closing = false;

  V3ItemPage get current => _stack.last;
  int get depth => _stack.length;
  bool get editing => _form != null;

  V3ToastHostState? get toastHost => _toastKey.currentState;

  @override
  void initState() {
    super.initState();
    if (widget.editFirst && current.canEdit) _form = V3ItemForm._(this);
  }

  @override
  void didUpdateWidget(covariant V3ItemSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initial.id != widget.initial.id) {
      _stack
        ..clear()
        ..add(widget.initial);
      _offsets.clear();
      _form = null;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  void _jumpAfterLayout(double offset) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final p = _scroll.position;
      _scroll.jumpTo(offset.clamp(p.minScrollExtent, p.maxScrollExtent));
    });
  }

  /// Swaps [page] in over the current view.
  void push(V3ItemPage page) {
    if (editing || page.id == current.id) return;
    _offsets.add(_scroll.hasClients ? _scroll.offset : 0.0);
    setState(() => _stack.add(page));
    _jumpAfterLayout(0.0);
  }

  /// Back one view, or closes from the first.
  void back() {
    if (_stack.length > 1) {
      setState(_stack.removeLast);
      _jumpAfterLayout(_offsets.isEmpty ? 0.0 : _offsets.removeLast());
    } else {
      _closeNow();
    }
  }

  /// Replaces the current view (an item whose id changed).
  void replace(V3ItemPage page) => setState(() => _stack.last = page);

  void startEdit() {
    if (!current.canEdit || editing) return;
    setState(() => _form = V3ItemForm._(this));
  }

  void _endEdit(V3ItemPage? replaceWith) {
    if (!mounted) return;
    if (widget.editFirst && _stack.length == 1) {
      _closeNow();
      return;
    }
    setState(() {
      _form = null;
      if (replaceWith != null) _stack.last = replaceWith;
    });
  }

  Future<bool> _confirmLeaveForm() async {
    final form = _form;
    if (form == null) return true;
    final guard = _guardKey.currentState;
    if (guard != null) return guard.confirmLeave();
    if (form.isChanged?.call() ?? false) return V3DiscardPopup.ask(context);
    return true;
  }

  /// Cancel: back to the view, asking first when the form changed.
  Future<void> cancelEdit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!await _confirmLeaveForm() || !mounted) return;
    _endEdit(null);
  }

  /// Close, the dim or a drag down.
  Future<void> close() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!await _confirmLeaveForm() || !mounted) return;
    _closeNow();
  }

  void _closeNow() {
    if (_closing || !mounted) return;
    _closing = true;
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      Navigator.of(context).pop();
    }
  }

  void _handleBack() {
    if (editing) {
      unawaited(cancelEdit());
    } else {
      back();
    }
  }

  Widget _roundButton({
    required Key key,
    required V3IconKey icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return V3HeaderIconButton(
      key: key,
      semanticLabel: label,
      onTap: onTap,
      icon: V3Icons.of(
        icon,
        size: V3Size.itemSheetIcon,
        color: V3Colors.ink,
        excludeFromSemantics: true,
      ),
    );
  }

  Widget _topRow(BuildContext context) {
    final page = current;
    final prev = _stack.length > 1 ? _stack[_stack.length - 2] : null;
    final backLabel = prev == null
        ? null
        : Semantics(
            button: true,
            // NO-FRAME: the spoken label of ‹ <name>; no frame gives it.
            label: 'Back to ${prev.name}',
            excludeSemantics: true,
            onTap: back,
            child: InkWell(
              key: V3ItemSheet.backKey,
              customBorder: CoveShape.border(
                V3Radius.pill,
                smoothing: V3Radius.smoothing,
              ),
              onTap: back,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.minTapTarget,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    V3Icons.of(
                      V3IconKey.chevronLeft,
                      size: V3Size.addHeaderChevron,
                      color: V3Colors.ink,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(width: V3Space.xs),
                    Flexible(
                      child: Text(
                        prev.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: V3Text.pill.copyWith(color: V3Colors.ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
    // The circles' 48dp hit areas overlap the 20dp margin by 4dp so the
    // circles sit flush with the content edge, 8 apart (692:16704).
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: backLabel ?? page.leading ?? const SizedBox.shrink(),
          ),
        ),
        Transform.translate(
          offset: const Offset(V3Space.xs, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (page.canEdit)
                Builder(
                  builder: (context) {
                    final pencil = _roundButton(
                      key: page.editKey ?? V3ItemSheet.editKey,
                      icon: V3IconKey.edit,
                      label: 'Edit ${page.name}',
                      onTap: startEdit,
                    );
                    return page.editGate?.call(context, pencil) ?? pencil;
                  },
                ),
              _roundButton(
                key: V3ItemSheet.closeKey,
                icon: V3IconKey.close,
                label: 'Close',
                onTap: () => unawaited(close()),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _editBar(BuildContext context) {
    final form = _form!;
    Widget link({
      required Key key,
      required String label,
      required TextStyle style,
      required VoidCallback? onTap,
    }) {
      return Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          key: key,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: V3Size.minTapTarget,
              minWidth: V3Size.minTapTarget,
            ),
            child: Center(widthFactor: 1, child: Text(label, style: style)),
          ),
        ),
      );
    }

    final save = form._save;
    final cancelStyle = V3Text.cardTitle.copyWith(color: V3Colors.ink);
    final saveStyle = V3Text.cardTitle.copyWith(
      color: save == null ? V3Colors.midText : V3Colors.burnt,
    );
    // Equal side slots as wide as the wider link keep the title centred; the
    // title wraps between them at large text sizes instead of overflowing.
    final scaler = MediaQuery.textScalerOf(context);
    double width(String label, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    final side = math.max(
      V3Size.minTapTarget,
      math.max(width('Cancel', cancelStyle), width('Save', saveStyle)) + 1,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final slot = math.min(side, constraints.maxWidth / 3);
        return Row(
          children: [
            SizedBox(
              width: slot,
              child: Align(
                alignment: Alignment.centerLeft,
                child: link(
                  key: V3ItemSheet.cancelKey,
                  label: 'Cancel',
                  style: cancelStyle,
                  onTap: () => unawaited(cancelEdit()),
                ),
              ),
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  current.editTitle ?? 'Edit ${current.name}',
                  key: V3ItemSheet.barTitleKey,
                  textAlign: TextAlign.center,
                  style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                ),
              ),
            ),
            SizedBox(
              width: slot,
              child: Align(
                alignment: Alignment.centerRight,
                child: link(
                  key: V3ItemSheet.saveKey,
                  label: 'Save',
                  style: saveStyle,
                  onTap: save == null
                      ? null
                      : () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          form._save?.call();
                        },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = current;
    final form = _form;
    final Widget body;
    if (form != null) {
      body = Column(
        key: ValueKey<String>('v3_item_sheet_form_${page.id}'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
            child: _editBar(context),
          ),
          const SizedBox(height: V3Space.gridGap),
          V3DiscardGuard(
            key: _guardKey,
            interceptBack: false,
            isChanged: () => form.isChanged?.call() ?? false,
            child: Builder(builder: (c) => page.edit!(c, form)),
          ),
        ],
      );
    } else {
      body = Column(
        key: ValueKey<String>('v3_item_sheet_view_${page.id}'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
            child: _topRow(context),
          ),
          const SizedBox(height: V3Space.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
            child: Builder(builder: page.view),
          ),
        ],
      );
    }

    final sheet = V3Sheet(
      key: V3ItemSheet.sheetKey,
      semanticLabel: page.name,
      fillHeight: page.tall || form != null,
      grabberBottomGap: V3Space.navPadding,
      childHorizontalPadding: 0.0,
      onDismiss: () => unawaited(close()),
      scrollController: _scroll,
      child: body,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: V3ToastHost(
        key: _toastKey,
        aboveNavBar: false,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(
              child: GestureDetector(
                key: V3ItemSheet.dimKey,
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(close()),
                child: const SizedBox.expand(),
              ),
            ),
            Align(alignment: Alignment.bottomCenter, child: sheet),
          ],
        ),
      ),
    );
  }
}

/// An item sheet drawn over [background] and the dim without a route (goldens
/// and inline previews).
class V3ItemSheetPreview extends StatelessWidget {
  final Widget background;
  final V3ItemPage page;

  const V3ItemSheetPreview({
    super.key,
    required this.background,
    required this.page,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        background,
        const ColoredBox(color: V3Colors.scrim),
        V3ItemSheet(initial: page, onClose: () {}),
      ],
    );
  }
}
