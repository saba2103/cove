import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_max_width.dart';
import '../../features/app_shell.dart' show AppShell;
import '../add/v3_inline_mono_text.dart';
import '../add/v3_add_picker_sheet.dart' show V3AddFlow;
import '../home/home_headline.dart' show HomeNowWidgetRef;
import '../savings/v3_saving_detail_widgets.dart' show V3SavingBackButton;
import '../shell/v3_nav.dart';
import '../shell/v3_shell.dart' show V3Shell;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'paper_lock.dart';

// Shared parts of the Documents pages (`V3.8h`): the lock gate, the top bar,
// the nav bar and the plain pickers built from the V3.2c sheet pattern.

/// "Unlock" on the lock gate (692:46619).
const String kPaperUnlockLabel = PaperLockCopy.unlock;

/// The bottom bar for a Documents page pushed over More (as Mood does).
Widget? v3DocumentsBottomBar(
  BuildContext context,
  WidgetRef ref, {
  required bool hasBottomNav,
  ScrollController? scroll,
  ValueChanged<V3NavPlace>? onSelectNavPlace,
}) {
  final insideShell = context.findAncestorWidgetOfExactType<V3Shell>() != null;
  if (!hasBottomNav || insideShell) return null;
  return Semantics(
    sortKey: const OrdinalSortKey(20),
    container: true,
    explicitChildNodes: true,
    child: Builder(
      builder: (navContext) => V3Nav(
        selected: V3NavPlace.more,
        onSelect: (place) {
          final nav = Navigator.of(navContext);
          if (place == V3NavPlace.more) {
            if (scroll != null && scroll.hasClients && scroll.offset > 0) {
              scroll.jumpTo(0);
            } else if (nav.canPop()) {
              nav.popUntil((r) => r.isFirst);
            }
            return;
          }
          if (nav.canPop()) nav.popUntil((r) => r.isFirst);
          if (onSelectNavPlace != null) return onSelectNavPlace(place);
          AppShell.maybeNavigateTo(navContext, switch (place) {
            V3NavPlace.home => 'home',
            V3NavPlace.money => 'money',
            V3NavPlace.time => 'day',
            V3NavPlace.more => 'more',
          });
        },
        onAdd: () => V3AddFlow.show(navContext, anchor: ref.homeNow()),
      ),
    ),
  );
}

/// The back chevron and an optional pill on the right (486:33676, 486:33719).
/// Kept for the paper page and Profile; pages reached from a tab use
/// `V3PageHeader(onBack:)` (`V3.13c`).
class V3DocumentsTopBar extends StatelessWidget {
  final Key? backKey;
  final Widget? trailing;
  const V3DocumentsTopBar({super.key, this.backKey, this.trailing});

  @override
  Widget build(BuildContext context) => Row(
        children: [
          V3SavingBackButton(key: backKey, onTap: () => Navigator.of(context).maybePop()),
          const Spacer(),
          if (trailing != null) V3Pinned(child: trailing!),
        ],
      );
}

/// A page title that wraps between words and never inside one: when its
/// longest word would not fit the line at the reader's text size, the text
/// size comes down just enough for it to fit (V3.8l; "Notifications" or
/// "certificate" at 200% on a 320 phone).
class V3PageTitleText extends StatelessWidget {
  final String text;
  final TextStyle style;
  const V3PageTitleText(this.text, {super.key, required this.style});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) {
          final scaler = MediaQuery.textScalerOf(context);
          final bold = MediaQuery.boldTextOf(context);
          final measured = bold ? style.merge(const TextStyle(fontWeight: FontWeight.bold)) : style;
          var widest = 0.0;
          for (final word in text.split(RegExp(r'\s+'))) {
            if (word.isEmpty) continue;
            final painter = TextPainter(
              text: TextSpan(text: word, style: measured),
              textDirection: Directionality.of(context),
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            if (painter.width > widest) widest = painter.width;
            painter.dispose();
          }
          final fits = !c.hasBoundedWidth || widest <= c.maxWidth;
          return Text(
            text,
            style: style,
            textScaler: fits ? scaler : TextScaler.linear(scaler.scale(1) * (c.maxWidth / widest) * 0.98),
          );
        },
      );
}

/// A white pill button in the top bar: "Rename", "Edit" (486:33676, 486:33719).
class V3DocumentsPillButton extends StatelessWidget {
  final String label;
  final String? semanticLabel;
  final VoidCallback onTap;
  const V3DocumentsPillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(V3Radius.monthPill, smoothing: V3Radius.smoothing);
    return Semantics(
      button: true,
      label: semanticLabel ?? label,
      onTap: onTap,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: V3Size.minTapTarget,
          minHeight: V3Size.minTapTarget,
        ),
        child: Align(
          alignment: Alignment.centerRight,
          widthFactor: 1,
          child: Material(
            color: V3Colors.paper,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: shape,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: V3Size.monthPillHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: V3Space.md,
                    vertical: V3Space.navPadding,
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(label, style: V3Text.pill.copyWith(color: V3Colors.ink)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Runs the phone's lock before a Documents page (`V3.8h` item 1). Until it
/// opens, the page shows nothing of the papers.
///
/// `V3.19c`: Locked (692:46619) is a lock, "Your papers are locked", its line
/// and a burnt **Unlock**; No screen lock (692:46691) is the same block with
/// "Set a screen lock first", its line and a white **Open settings**
/// (PROPOSED 6). Each block is read as one sentence. The web state keeps its
/// Phase 8 line (NO-FRAME).
class V3DocumentsLockGate extends ConsumerStatefulWidget {
  static const ValueKey<String> gateKey = ValueKey('v3_documents_lock_gate');
  static const ValueKey<String> unlockKey = ValueKey('v3_documents_unlock');
  static const ValueKey<String> settingsKey = ValueKey('v3_documents_open_settings');
  static const ValueKey<String> messageKey = ValueKey('v3_documents_lock_message');

  /// The block's top gap on a page (prototype `.dv-lock` margin-top 60).
  static const double pageTopGap = 60;

  /// The lock (prototype `i2('lock', 32)`).
  static const double lockSize = 32;

  final WidgetBuilder builder;
  final bool hasBottomNav;
  final Widget? bottomBar;

  /// True inside a sheet: no scaffold, just the message and the button.
  final bool compact;

  /// The page's title beside the back arrow while locked (72: Locked and No
  /// screen lock keep the arrow and title; only the + is hidden).
  final String? title;
  final Key? backKey;

  const V3DocumentsLockGate({
    super.key,
    required this.builder,
    this.hasBottomNav = true,
    this.bottomBar,
    this.compact = false,
    this.title,
    this.backKey,
  });

  @override
  ConsumerState<V3DocumentsLockGate> createState() => _V3DocumentsLockGateState();
}

class _V3DocumentsLockGateState extends ConsumerState<V3DocumentsLockGate> {
  bool _asked = false;

  void _maybeAsk(PaperLockState state) {
    if (state == PaperLockState.unlocked) {
      _asked = false;
      return;
    }
    if (state != PaperLockState.locked || _asked) return;
    _asked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(paperLockProvider.notifier).unlock());
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(paperLockProvider);
    _maybeAsk(state);
    if (state == PaperLockState.unlocked) return widget.builder(context);

    final (String? title, String? line, String? sub) = switch (state) {
      PaperLockState.locked => (PaperLockCopy.lockedTitle, PaperLockCopy.lockedLine, PaperLockCopy.lockedSub),
      PaperLockState.noScreenLock => (PaperLockCopy.noLockTitle, PaperLockCopy.noLockLine, PaperLockCopy.noLockSub),
      PaperLockState.web => (null, PaperLockCopy.web, null),
      _ => (null, null, null),
    };

    Widget? action;
    if (state == PaperLockState.locked) {
      action = V3Button.primary(
        key: V3DocumentsLockGate.unlockKey,
        label: PaperLockCopy.unlock,
        expand: true,
        onPressed: () => unawaited(ref.read(paperLockProvider.notifier).unlock()),
      );
    } else if (state == PaperLockState.noScreenLock) {
      action = V3Button.secondary(
        key: V3DocumentsLockGate.settingsKey,
        label: PaperLockCopy.openSettings,
        expand: true,
        onPressed: () => unawaited(ref.read(phoneSettingsProvider).openSecurity()),
      );
    }

    final content = Column(
      key: V3DocumentsLockGate.gateKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (line != null)
          // One sentence for a screen reader: the title and its line.
          Semantics(
            key: V3DocumentsLockGate.messageKey,
            container: true,
            label: title == null ? line : '$title. $line',
            excludeSemantics: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                V3Icons.of(
                  V3IconKey.lock,
                  size: V3DocumentsLockGate.lockSize,
                  color: V3Colors.ink,
                  excludeFromSemantics: true,
                ),
                if (title != null) ...[
                  const SizedBox(height: V3Space.gridGap),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: V3Text.planTitle.copyWith(fontWeight: FontWeight.w600, color: V3Colors.ink),
                  ),
                ],
                const SizedBox(height: V3Space.xs),
                Text(
                  line,
                  textAlign: TextAlign.center,
                  style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                ),
              ],
            ),
          ),
        if (action != null) ...[
          const SizedBox(height: V3Space.pickerGap),
          action,
        ],
      ],
    );
    if (widget.compact) return content;
    return V3Scaffold(
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context) - V3Space.gridGap,
      bottomBar: widget.bottomBar,
      header: widget.title == null
          ? const V3DocumentsTopBar()
          : V3PageHeader(
              title: widget.title!,
              subtitle: sub,
              onBack: () => Navigator.of(context).maybePop(),
              backButtonKey: widget.backKey,
            ),
      body: Padding(
        padding: const EdgeInsets.only(top: V3DocumentsLockGate.pageTopGap),
        child: content,
      ),
    );
  }
}

/// A plain list of choices in a pop-up (V3.2c pattern; a pop-up since
/// V3.14j). Returns the index.
// NO-FRAME: the pickers behind the paper's Details rows and the folder chips.
class V3PaperChoiceSheet extends StatelessWidget {
  static ValueKey<String> optionKey(int i) => ValueKey('v3_paper_choice_$i');

  final String title;
  final List<String> options;
  final int? selected;
  const V3PaperChoiceSheet({
    super.key,
    required this.title,
    required this.options,
    this.selected,
  });

  static Future<int?> show(
    BuildContext context, {
    required String title,
    required List<String> options,
    int? selected,
  }) =>
      V3Popup.show<int>(
        context: context,
        barrierLabel: 'Close',
        builder: (_) => V3PaperChoiceSheet(title: title, options: options, selected: selected),
      );

  @override
  // NO-FRAME (V3.14j): moved from a sheet to a pop-up (change 59).
  Widget build(BuildContext context) => V3Popup(
        title: title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < options.length; i++)
              V3Row(
                key: optionKey(i),
                title: options[i],
                semanticLabel: options[i],
                // Read once, as the button (V3.8l).
                excludeSemanticsWhenLabeled: true,
                showSeparator: i < options.length - 1,
                trailing: i == selected
                    ? V3Icons.of(
                        V3IconKey.check,
                        size: V3Size.addHeaderChevron,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      )
                    : null,
                onTap: () => Navigator.of(context).pop(i),
              ),
          ],
        ),
      );
}

/// One field and "Save" in a sheet (V3.2c pattern). Returns the text, or
/// null when closed. Closing with a change asks "Discard this?" is not needed
/// here: a one-field rename keeps nothing worth asking about.
// NO-FRAME: rename a folder or paper, and the insurer, policy number and
// covers fields.
class V3PaperTextSheet extends StatefulWidget {
  static const ValueKey<String> fieldKey = ValueKey('v3_paper_text_field');
  static const ValueKey<String> saveKey = ValueKey('v3_paper_text_save');

  final String title;
  final String initial;
  final String? hint;
  final List<TextInputFormatter>? formatters;
  final TextInputType? keyboard;
  final bool Function(String)? isValid;

  const V3PaperTextSheet({
    super.key,
    required this.title,
    this.initial = '',
    this.hint,
    this.formatters,
    this.keyboard,
    this.isValid,
  });

  static Future<String?> show(
    BuildContext context, {
    required String title,
    String initial = '',
    String? hint,
    List<TextInputFormatter>? formatters,
    TextInputType? keyboard,
    bool Function(String)? isValid,
  }) =>
      V3Sheet.show<String>(
        context: context,
        barrierLabel: 'Close',
        builder: (_) => V3PaperTextSheet(
          title: title,
          initial: initial,
          hint: hint,
          formatters: formatters,
          keyboard: keyboard,
          isValid: isValid,
        ),
      );

  @override
  State<V3PaperTextSheet> createState() => _V3PaperTextSheetState();
}

class _V3PaperTextSheetState extends State<V3PaperTextSheet> {
  final GlobalKey<V3DiscardGuardState> _guard = GlobalKey<V3DiscardGuardState>();
  late final TextEditingController _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool get _ok {
    final t = _c.text.trim();
    return widget.isValid?.call(t) ?? t.isNotEmpty;
  }

  void _save() {
    if (_ok) Navigator.of(context).pop(_c.text.trim());
  }

  @override
  Widget build(BuildContext context) => V3DiscardGuard(
        key: _guard,
        isChanged: () => _c.text.trim() != widget.initial.trim(),
        child: V3Sheet(
          title: widget.title,
          onDismiss: () => _guard.currentState?.requestClose<String>(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Named by the sheet's title, also when it holds text (V3.8l).
              MergeSemantics(
                child: Semantics(
                  label: widget.title,
                  child: TextField(
                    key: V3PaperTextSheet.fieldKey,
                    controller: _c,
                    autofocus: true,
                    inputFormatters: widget.formatters,
                    keyboardType: widget.keyboard,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _save(),
                    cursorColor: V3Colors.burnt,
                    style: V3Text.rowTitle.copyWith(fontWeight: FontWeight.w500, color: V3Colors.ink),
                    decoration: InputDecoration(
                      hintText: widget.hint,
                      hintStyle: V3Text.rowTitle.copyWith(
                        fontWeight: FontWeight.w500,
                        color: V3Colors.midText,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: V3Space.lg),
              V3Button.primary(
                key: V3PaperTextSheet.saveKey,
                label: 'Save',
                expand: true,
                onPressed: _ok ? _save : null,
              ),
            ],
          ),
        ),
      );
}

/// "Delete this paper?" saying what goes (rule 6; change 49 pop-up). No Undo:
/// the file's bytes are gone once deleted, so the pop-up says so. Returns
/// true to delete.
class V3DeletePaperSheet extends StatelessWidget {
  static const ValueKey<String> deleteKey = ValueKey('v3_delete_paper_confirm');
  static const ValueKey<String> keepKey = ValueKey('v3_delete_paper_keep');

  /// Change 49's line for a paper both of you see.
  static const String sharedLine = 'The file goes too, for both of you. You can’t undo this.';

  final String name;
  final String body;
  const V3DeletePaperSheet({super.key, required this.name, required this.body});

  static Future<bool> show(BuildContext context, {required String name, required String body}) async {
    final r = await V3Popup.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (_) => V3DeletePaperSheet(name: name, body: body),
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context) => V3ConfirmPopup(
        question: 'Delete this document?',
        title: name,
        line: body,
        yesLabel: 'Delete',
        noLabel: 'Keep it',
        yesKey: deleteKey,
        noKey: keepKey,
      );
}

/// What "Delete this paper" removes, in plain words (rule 6).
String paperDeleteBody({required int pages, required int earlier, required bool shared}) {
  final parts = <String>[
    pages == 0
        ? 'Its details go.'
        : 'Its details and ${pages == 1 ? 'its file' : 'its $pages pages'} go from this phone.',
    // V3.19c: History is now Earlier versions.
    if (earlier == 1) 'Its earlier version goes too.',
    if (earlier > 1) 'Its $earlier earlier versions go too.',
    if (shared) 'It goes from both phones.',
    'This cannot be undone.',
  ];
  return parts.join(' ');
}

/// The value side of a Details row: the value (numbers in mono) or "Add",
/// then a chevron.
class V3PaperValue extends StatelessWidget {
  final String? value;
  final bool showChevron;

  /// What an empty value reads: "Add" on a form row, "Not added" on the
  /// read-only view (change 27).
  final String emptyLabel;
  const V3PaperValue({super.key, this.value, this.showChevron = true, this.emptyLabel = 'Add'});

  @override
  Widget build(BuildContext context) {
    final v = value;
    final text = v == null || v.isEmpty
        ? Text(emptyLabel, style: V3Text.secondary.copyWith(color: V3Colors.midText))
        : V3InlineMonoText(
            text: v,
            textAlign: TextAlign.end,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
          );
    // The value takes at most half the row, then wraps. On a wide screen
    // the page is capped, so half of the cap (V3.8l: overflowed at 840).
    final width = MediaQuery.sizeOf(context).width;
    final page = width < CoveMaxWidth.maxWidthFor(context) ? width : CoveMaxWidth.maxWidthFor(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: page / 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: text),
          if (showChevron) ...[
            const SizedBox(width: V3Space.xs),
            V3Icons.of(V3IconKey.chevronRight, size: V3Size.addHeaderChevron, color: V3Colors.graphite, excludeFromSemantics: true),
          ],
        ],
      ),
    );
  }
}

/// A 48 by 48 icon button (remove a page, move a folder).
class V3PaperIconButton extends StatelessWidget {
  final V3IconKey icon;
  final String semanticLabel;
  final VoidCallback? onTap;

  /// The icon's colour when enabled (graphite; paper on the viewer's ground).
  final Color color;
  const V3PaperIconButton({super.key, required this.icon, required this.semanticLabel, this.onTap, this.color = V3Colors.graphite});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        label: semanticLabel,
        onTap: onTap,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: Center(
              child: V3Icons.of(
                icon,
                size: V3Size.addHeaderChevron,
                color: onTap == null ? V3Colors.ghost : color,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
      );
}
