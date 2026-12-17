import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../sync/db/app_database.dart';
import '../../core/shape/cove_shape.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'documents_copy.dart';
import 'papers_repository.dart';

// The Documents stack, closed (`V3.19a`; Figma 692:44177, 692:44459; change
// log 03 and 76; prototype `wave5.js` `DK`, `dkSvg`, `docStack`).

/// One folder in the stack, as the viewer sees it.
@immutable
class V3DocStackFolder {
  final String id;
  final String name;
  final int papers;

  /// The viewer's own "Just you" papers in it (the lock shows when > 0).
  final int private;

  /// The earliest date of a paper in it that runs out soon, or null.
  final DateTime? due;

  const V3DocStackFolder({
    required this.id,
    required this.name,
    required this.papers,
    this.private = 0,
    this.due,
  });

  /// "Insurance, 3 papers, next due 22 Nov" (`V3.19a` item 7).
  String get semanticLabel => [
        name,
        papers == 0 ? 'empty' : folderPapersLine(papers),
        if (due != null) 'next due ${paperDayMonth(due!)}',
      ].join(', ');
}

/// The stack's folders: each folder the couple made, in order, then any
/// [extra] (the "Other papers" folder). Counts and the due date follow
/// [paperVisibleTo]: the other person's "Just them" papers never count.
/// "Due" is [papersDue]: the More card's rule (30 days or past).
List<V3DocStackFolder> docStackFolders({
  required List<LocalDocFolder> folders,
  required List<LocalPaper> papers,
  required String viewerId,
  required DateTime today,
  ({String id, String name})? extra,
}) {
  final counts = paperCountsByFolder(papers, viewerId);
  final due = <String, DateTime>{};
  for (final p in papersDue(papers, viewerId: viewerId, today: today)) {
    due.putIfAbsent(p.folderId, () => parsePaperDate(p.endsOn)!);
  }
  final known = {for (final f in folders) f.id};
  V3DocStackFolder one(String id, String name, Iterable<LocalPaper> inIt) {
    final c = id == extra?.id
        ? PaperFolderCount(
            papers: inIt.length,
            private: inIt.where((p) => p.visibility == 'justOwner').length,
          )
        : counts[id] ?? PaperFolderCount.zero;
    DateTime? d = due[id];
    if (id == extra?.id) {
      final soon = papersDue(inIt, viewerId: viewerId, today: today);
      d = soon.isEmpty ? null : parsePaperDate(soon.first.endsOn);
    }
    return V3DocStackFolder(id: id, name: name, papers: c.papers, private: c.private, due: d);
  }

  final other = papers.where((p) => paperVisibleTo(p, viewerId) && !known.contains(p.folderId)).toList();
  return [
    for (final f in folders) one(f.id, f.name, const []),
    if (extra != null && other.isNotEmpty) one(extra.id, extra.name, other),
  ];
}

/// Papers that run out soon, earliest first: ended, or ending within
/// [kPaperUrgentDays] (30, the first reminder). PROPOSED (V3.19a): the same
/// window as the More card's "N due" (`V3MorePaperCounts.dueWindowDays`), so
/// both say the same number.
List<LocalPaper> papersDue(Iterable<LocalPaper> papers, {required String viewerId, required DateTime today}) =>
    papersComingUp(papers, viewerId: viewerId, today: today, days: kPaperUrgentDays);

/// The measures of the stack at the reader's text size. At 100% they are
/// the frame's: tab 32, folders 70 apart, the count 44 from the folder top,
/// a 72 body. Larger text makes the tab and strip taller so nothing touches.
@immutable
class V3DocStackMetrics {
  /// Tab height (`DK.TH`).
  static const double tab = 32;

  /// Between folder tops (`DK.STEP`).
  static const double step = 70;

  /// The last folder's body (`DK.BODY`).
  static const double body = 72;

  /// The count's top, below the tab (44 − 32).
  static const double countBelowTab = 12;

  /// The body under the next folder's tab (72 − 38).
  static const double bodyUnder = body - (step - tab);

  /// Name 16 from the left, count 16 from the right (`.dk-name`, `.dk-n`).
  static const double inset = 16;

  /// The due date 14 from the right (`.dk-due`).
  static const double dueInset = 14;

  /// The narrowest tab and due tab (`dkSvg`: 112, and 104 from the right).
  static const double minTab = 112;
  static const double minDueTab = 104;

  /// The tab's width beyond its name: 16 before, 26 for the slant (`+ 44`).
  static const double tabExtra = 44;

  /// Where the tab's flat top ends, from its right edge (`tw - 26`).
  static const double tabSlant = 26;

  /// The due tab's width beyond its date: 14 after, the 21 slant and 5
  /// before it (only matters past the 104 minimum, at large text).
  static const double dueExtra = 40;

  /// Lock icon and its gap to the count (`.dk-n` 13, gap 6).
  static const double lock = 13;
  static const double lockGap = 6;

  /// An open folder's first paper row, from the folder top (`.dk-in`).
  static const double rowsTop = 76;

  /// The gap from the count to the first row at larger text (76 − 44 − 18).
  static const double rowsGap = 14;

  /// A paper row (`DK.ROW`) and the Add a paper row (`.dk-add`).
  static const double row = 68;
  static const double addRow = 56;

  /// The paper's line under its name (`.dk-rs` margin 3).
  static const double subGap = 3;

  /// The date pill's padding (`.dk-pill`: 3 by 9).
  static const double pillX = 9;
  static const double pillY = 3;

  /// Under Add a paper, to the folder's bottom (`dkOpenH`: 60 − 56).
  static const double openFoot = 4;

  final double tabH;
  final double stepH;
  final double bodyH;
  final double countTop;

  /// Where the open folder's papers start (76 at 100%).
  final double papersTop;

  const V3DocStackMetrics({
    required this.tabH,
    required this.stepH,
    required this.bodyH,
    required this.countTop,
    required this.papersTop,
  });

  /// The whole closed stack of [n] folders, with the last one's 1 px edge.
  double closedHeight(int n) => n == 0 ? 0 : (n - 1) * stepH + tabH + bodyH + 1;

  /// A closed folder drawn whole: its tab, its body and the 1 px edge.
  double get closedFolder => tabH + bodyH + 1;

  static double _lineHeight(TextStyle style, TextScaler scaler) {
    final p = TextPainter(
      text: TextSpan(text: 'Ag 0', style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final h = p.height;
    p.dispose();
    return h;
  }

  factory V3DocStackMetrics.of(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final nameH = _lineHeight(V3DocStack.nameStyle, scaler);
    final countH = math.max(_lineHeight(V3DocStack.countStyle, scaler), lock);
    final tabH = math.max(tab, nameH + 12);
    final strip = math.max(step - tab, countBelowTab + countH + 10);
    return V3DocStackMetrics(
      tabH: tabH,
      stepH: tabH + strip,
      bodyH: strip + bodyUnder,
      countTop: tabH + countBelowTab,
      papersTop: math.max(rowsTop, tabH + countBelowTab + countH + rowsGap),
    );
  }
}

// --- the open and close move (`V3.19b`) ----------------------------------------

/// The move that opens and closes a folder in place (`V3.19b`; change log 03,
/// 08 and 75; prototype `wave5.js` `dkAnimate`, `ACT.dkOpen`, `ACT.dkClose`,
/// `dkClip`, `dkGlide`). Every time is in seconds from the tap.
abstract final class V3DocMotion {
  /// `DK_EASE`: the lift, the slides and the count's glide.
  static const Cubic ease = Cubic(0.22, 1, 0.36, 1);

  /// `DK_GROW`: the body growing and shrinking, and the stack's height.
  static const Cubic grow = Cubic(0.4, 0, 0.2, 1);

  /// CSS `ease`: the fades.
  static const Curve fade = Curves.ease;

  // Opening.
  /// The folder lifts to the top of the stack.
  static const double liftS = 0.45;

  /// The other folders fade out, gone before the body grows over them (75).
  static const double othersFadeS = 0.14;

  /// ...and step back: the ones above up 24, the ones below down 90.
  static const double othersSlideS = 0.40;
  static const double othersUp = 24;
  static const double othersDown = 90;

  /// The body grows down into a sheet, revealed from the top.
  static const double growFromS = 0.16;
  static const double growS = 0.48;

  /// The stack's height follows (`.dk` height, 0.5 s from 0.16 s).
  static const double heightS = 0.50;

  /// The count glides from the strip's right to under the name.
  static const double countS = 0.42;

  /// The due tab fades out (the papers carry the date).
  static const double dueOutS = 0.20;

  /// The papers fade in as the body grows.
  static const double papersFromS = 0.20;
  static const double papersS = 0.28;

  /// The foot line hides, waits out the move, then comes back (08).
  static const double noteOutS = 0.12;
  static const double noteFromS = 0.52;
  static const double noteS = 0.25;

  // Closing: two beats.
  /// Beat one: the papers fade, the sheet shrinks back to the closed folder.
  static const double papersOutS = 0.15;
  static const double shrinkS = 0.32;

  /// Beat two starts here (`setTimeout(…, 300)`): the folder slides home,
  /// the count glides back, the others settle in, the due tab returns.
  static const double homeAtS = 0.30;
  static const double homeS = 0.45;
  static const double heightBackS = 0.50;
  static const double othersBackFromS = 0.05;
  static const double othersBackFadeS = 0.30;
  static const double othersBackSlideS = 0.45;
  static const double dueBackFromS = 0.20;
  static const double dueBackS = 0.25;

  /// With "remove animations" on: a short cross-fade, no movement.
  static const double crossFadeS = 0.20;

  /// The whole open (the foot line is the last to land).
  static const double openS = noteFromS + noteS;

  /// The whole close.
  static const double closeS = homeAtS + noteFromS + noteS;

  static double seconds(V3DocMove move) => switch (move) {
    V3DocMove.open => openS,
    V3DocMove.close => closeS,
    V3DocMove.fadeOpen || V3DocMove.fadeClose => crossFadeS,
  };

  /// 0 before [from], 1 after [from] + [dur], [curve] between.
  static double at(double s, double from, double dur, Curve curve) {
    if (s <= from) return 0;
    if (s >= from + dur) return 1;
    return curve.transform((s - from) / dur);
  }

  /// The foot line's opacity [s] seconds into [move].
  static double noteOpacity(V3DocMove move, double s) {
    switch (move) {
      case V3DocMove.open:
        return s < noteFromS ? 1 - at(s, 0, noteOutS, fade) : at(s, noteFromS, noteS, fade);
      case V3DocMove.close:
        final back = homeAtS + noteFromS;
        return s < back ? 1 - at(s, 0, noteOutS, fade) : at(s, back, noteS, fade);
      case V3DocMove.fadeOpen:
      case V3DocMove.fadeClose:
        return 1;
    }
  }
}

/// What the stack is doing.
enum V3DocMove { open, close, fadeOpen, fadeClose }

/// Where everything sits [s] seconds into [move] (`dkAnimate`).
@immutable
class V3DocFrame {
  /// 0 = the folder in its place in the stack, 1 = at the top.
  final double lift;

  /// The others: opacity, and 0 = in place, 1 = stepped back.
  final double others;
  final double away;

  /// 0 = closed folder, 1 = the whole open sheet (the clip, and the
  /// stack's height).
  final double reveal;
  final double height;

  /// 0 = the count at the strip's right, 1 = under the name.
  final double count;
  final double due;
  final double papers;

  const V3DocFrame({
    required this.lift,
    required this.others,
    required this.away,
    required this.reveal,
    required this.height,
    required this.count,
    required this.due,
    required this.papers,
  });

  factory V3DocFrame.at(V3DocMove move, double s) {
    const m = V3DocMotion.at;
    const e = V3DocMotion.ease, g = V3DocMotion.grow, f = V3DocMotion.fade;
    if (move == V3DocMove.open) {
      return V3DocFrame(
        lift: m(s, 0, V3DocMotion.liftS, e),
        others: 1 - m(s, 0, V3DocMotion.othersFadeS, f),
        away: m(s, 0, V3DocMotion.othersSlideS, e),
        reveal: m(s, V3DocMotion.growFromS, V3DocMotion.growS, g),
        height: m(s, V3DocMotion.growFromS, V3DocMotion.heightS, g),
        count: m(s, 0, V3DocMotion.countS, e),
        due: 1 - m(s, 0, V3DocMotion.dueOutS, f),
        papers: m(s, V3DocMotion.papersFromS, V3DocMotion.papersS, f),
      );
    }
    // Closing: beat one, then beat two from [V3DocMotion.homeAtS].
    final b = s - V3DocMotion.homeAtS;
    return V3DocFrame(
      lift: 1 - m(b, 0, V3DocMotion.homeS, e),
      others: m(b, V3DocMotion.othersBackFromS, V3DocMotion.othersBackFadeS, f),
      away: 1 - m(b, V3DocMotion.othersBackFromS, V3DocMotion.othersBackSlideS, e),
      reveal: 1 - m(s, 0, V3DocMotion.shrinkS, g),
      height: 1 - m(b, 0, V3DocMotion.heightBackS, e),
      count: 1 - m(b, 0, V3DocMotion.countS, e),
      due: m(b, V3DocMotion.dueBackFromS, V3DocMotion.dueBackS, f),
      papers: 1 - m(s, 0, V3DocMotion.papersOutS, f),
    );
  }
}

/// The Documents stack: closed (`V3.19a`), or with one folder open in place
/// (`V3.19b`, 692:44242), or moving between the two. One [clock] (the page's
/// one animation controller, 0 to 1 over the move) drives every move; the
/// folders and the papers are built once per move, only their places,
/// opacities and the clip change per frame.
class V3DocStack extends StatelessWidget {
  static const ValueKey<String> stackKey = ValueKey('v3_documents_stack');
  static const ValueKey<String> addPaperKey = ValueKey('v3_documents_folder_add_paper');
  static ValueKey<String> folderKey(String id) => ValueKey('v3_documents_folder_$id');
  static ValueKey<String> tabKey(String id) => ValueKey('v3_documents_folder_tab_$id');
  static ValueKey<String> nameKey(String id) => ValueKey('v3_documents_folder_name_$id');
  static ValueKey<String> countKey(String id) => ValueKey('v3_documents_folder_count_$id');
  static ValueKey<String> lockKey(String id) => ValueKey('v3_documents_folder_lock_$id');
  static ValueKey<String> dueKey(String id) => ValueKey('v3_documents_folder_due_$id');
  static ValueKey<String> paperRowKey(String id) => ValueKey('v3_documents_paper_$id');
  static ValueKey<String> paperDueKey(String id) => ValueKey('v3_documents_paper_due_$id');

  /// Name 15 SemiBold ink; count 13 Medium graphite (digits mono); the date
  /// mono 12 white.
  static final TextStyle nameStyle = V3Text.pill.copyWith(color: V3Colors.ink);
  static final TextStyle countStyle = V3Text.small.copyWith(color: V3Colors.graphite);
  static final TextStyle countMonoStyle = V3Text.monoSmall.copyWith(
    fontWeight: FontWeight.w400,
    color: V3Colors.graphite,
  );
  static final TextStyle dueStyle = V3Text.monoCaps.copyWith(
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    color: V3Colors.paper,
  );

  final List<V3DocStackFolder> folders;
  final ValueChanged<String> onOpen;

  /// The open folder (or the one opening or closing); null when closed.
  final String? openId;

  /// The move under way, or null at rest.
  final V3DocMove? move;

  /// 0 to 1 over [move].
  final Animation<double>? clock;

  /// The open folder's papers and its Add a paper ([V3DocFolderPapers]).
  final Widget? papers;

  /// Closes the open folder (a tap on its tab).
  final VoidCallback? onClose;

  /// Takes the focus to the open folder's name.
  final FocusNode? nameFocus;

  const V3DocStack({
    super.key,
    required this.folders,
    required this.onOpen,
    this.openId,
    this.move,
    this.clock,
    this.papers,
    this.onClose,
    this.nameFocus,
  });

  @override
  Widget build(BuildContext context) {
    if (folders.isEmpty) return const SizedBox.shrink(key: stackKey);
    final m = V3DocStackMetrics.of(context);
    final i = openId == null ? -1 : folders.indexWhere((f) => f.id == openId);
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        _Folder folder(int k, {bool open = false}) => _Folder(
          folder: folders[k],
          metrics: m,
          width: w,
          last: k == folders.length - 1,
          onTap: () => onOpen(folders[k].id),
          open: open,
          papers: open ? papers : null,
          onClose: onClose,
          nameFocus: open ? nameFocus : null,
        );
        Widget closed() => _closed(m, w, [for (var k = 0; k < folders.length; k++) folder(k)]);
        if (i < 0) return closed();
        Widget opened() => SizedBox(key: stackKey, width: w, child: folder(i, open: true));
        final mv = move;
        final t = clock;
        if (mv == null || t == null) return opened();

        if (mv == V3DocMove.fadeOpen || mv == V3DocMove.fadeClose) {
          // No movement: the one state fades into the other.
          final from = mv == V3DocMove.fadeOpen ? closed() : opened();
          final to = mv == V3DocMove.fadeOpen ? opened() : closed();
          return IgnorePointer(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: FadeTransition(opacity: ReverseAnimation(t), child: from),
                ),
                FadeTransition(opacity: t, child: to),
              ],
            ),
          );
        }

        final others = [for (var k = 0; k < folders.length; k++) k == i ? null : folder(k)];
        final total = V3DocMotion.seconds(mv);
        final from = m.closedHeight(folders.length);
        return IgnorePointer(
          child: AnimatedBuilder(
            animation: t,
            builder: (context, _) {
              final f = V3DocFrame.at(mv, t.value * total);
              return _LerpHeight(
                key: stackKey,
                from: from,
                t: f.height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (var k = 0; k < folders.length; k++)
                      if (k == i)
                        Transform.translate(
                          offset: Offset(0, k * m.stepH * (1 - f.lift)),
                          child: SizedBox(
                            width: w,
                            child: _Folder(
                              folder: folders[k],
                              metrics: m,
                              width: w,
                              last: k == folders.length - 1,
                              onTap: () {},
                              open: true,
                              papers: papers,
                              reveal: f.reveal,
                              count: f.count,
                              due: f.due,
                              papersOpacity: f.papers,
                            ),
                          ),
                        )
                      else
                        Positioned(
                          left: 0,
                          right: 0,
                          top: k * m.stepH,
                          height: m.closedFolder,
                          child: Opacity(
                            opacity: f.others,
                            child: Transform.translate(
                              offset: Offset(0, f.away * (k < i ? -V3DocMotion.othersUp : V3DocMotion.othersDown)),
                              child: others[k],
                            ),
                          ),
                        ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _closed(V3DocStackMetrics m, double w, List<Widget> fs) => SizedBox(
    key: stackKey,
    width: w,
    height: m.closedHeight(fs.length),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        for (var k = 0; k < fs.length; k++)
          Positioned(left: 0, right: 0, top: k * m.stepH, height: m.closedFolder, child: fs[k]),
      ],
    ),
  );
}

/// Sizes to [from] at `t` 0 and to its child's own height at 1, and paints
/// the child whole: the stack's height grows and shrinks with the folder
/// while the page under it (the foot line) follows.
class _LerpHeight extends SingleChildRenderObjectWidget {
  final double from;
  final double t;

  const _LerpHeight({super.key, required this.from, required this.t, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLerpHeight(from, t);

  @override
  void updateRenderObject(BuildContext context, _RenderLerpHeight r) => r
    ..from = from
    ..t = t;
}

class _RenderLerpHeight extends RenderProxyBox {
  _RenderLerpHeight(this._from, this._t);

  double _from;
  double _t;

  set from(double v) {
    if (v == _from) return;
    _from = v;
    markNeedsLayout();
  }

  set t(double v) {
    if (v == _t) return;
    _t = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final c = child!..layout(constraints, parentUsesSize: true);
    size = constraints.constrain(Size(c.size.width, _from + (c.size.height - _from) * _t));
  }
}

/// The papers of an open folder (692:44242): one row per paper, 68 high
/// with a 1 px `line` above, then the burnt + Add a paper (56). Built once
/// per open; the move only fades it.
class V3DocFolderPapers extends StatelessWidget {
  final List<LocalPaper> papers;
  final DateTime today;

  /// The papers that run out soon (a black date pill).
  final Set<String> dueIds;
  final ValueChanged<String> onOpenPaper;
  final VoidCallback onAdd;

  const V3DocFolderPapers({
    super.key,
    required this.papers,
    required this.today,
    required this.dueIds,
    required this.onOpenPaper,
    required this.onAdd,
  });

  /// From this text size the date pill sits under the paper's line.
  static const double stackedTextScale = 1.3;

  static final TextStyle titleStyle = V3Text.cardTitle.copyWith(color: V3Colors.ink);
  static final TextStyle lineStyle = V3Text.small.copyWith(color: V3Colors.graphite);
  static final TextStyle lineMonoStyle = V3Text.monoSmall.copyWith(
    fontWeight: FontWeight.w400,
    color: V3Colors.graphite,
  );
  static final TextStyle addStyle = V3Text.pill.copyWith(color: V3Colors.burnt);

  static const BoxDecoration _lineAbove = BoxDecoration(
    border: Border(
      top: BorderSide(color: V3Colors.line, width: V3Size.hairline),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final p in papers) _row(p, stacked: MediaQuery.textScalerOf(context).scale(1) > stackedTextScale),
      Semantics(
        button: true,
        label: 'Add a document',
        excludeSemantics: true,
        onTap: onAdd,
        child: GestureDetector(
          key: V3DocStack.addPaperKey,
          behavior: HitTestBehavior.opaque,
          onTap: onAdd,
          child: Container(
            constraints: const BoxConstraints(minHeight: V3DocStackMetrics.addRow),
            decoration: _lineAbove,
            child: Row(
              children: [
                V3Icons.of(V3IconKey.plus, size: V3Space.md, color: V3Colors.burnt, excludeFromSemantics: true),
                const SizedBox(width: V3Space.sm),
                Flexible(child: Text('Add a document', style: addStyle)),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _row(LocalPaper p, {required bool stacked}) {
    final due = dueIds.contains(p.id);
    final ends = parsePaperDate(p.endsOn);
    final pill = due && ends != null
        ? Container(
            key: V3DocStack.paperDueKey(p.id),
            padding: const EdgeInsets.symmetric(horizontal: V3DocStackMetrics.pillX, vertical: V3DocStackMetrics.pillY),
            decoration: CoveShape.decoration(V3Radius.timeBubble, color: V3Colors.ink, smoothing: V3Radius.smoothing),
            child: Text(paperDayMonth(ends), style: V3DocStack.dueStyle),
          )
        : null;
    return Semantics(
      button: true,
      label: paperStackRowSemantics(p, today: today, dueSoon: due),
      excludeSemantics: true,
      onTap: () => onOpenPaper(p.id),
      child: GestureDetector(
        key: V3DocStack.paperRowKey(p.id),
        behavior: HitTestBehavior.opaque,
        onTap: () => onOpenPaper(p.id),
        child: Container(
          constraints: const BoxConstraints(minHeight: V3DocStackMetrics.row),
          padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
          decoration: _lineAbove,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(p.name, style: titleStyle),
                    const SizedBox(height: V3DocStackMetrics.subGap),
                    V3InlineMonoText(
                      text: paperStackRowLine(p, today: today),
                      proseStyle: lineStyle,
                      monoStyle: lineMonoStyle,
                    ),
                    // Large text: the date pill goes under the line, so the
                    // name keeps the row's width.
                    if (stacked && pill != null) ...[const SizedBox(height: V3Space.sm), pill],
                  ],
                ),
              ),
              const SizedBox(width: V3Space.gridGap),
              if (pill != null && !stacked)
                pill
              else if (pill == null)
                V3Icons.of(
                  V3IconKey.chevronRight,
                  size: V3Size.addHeaderChevron,
                  color: V3Colors.midMark,
                  excludeFromSemantics: true,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Folder extends StatelessWidget {
  final V3DocStackFolder folder;
  final V3DocStackMetrics metrics;
  final double width;
  final bool last;
  final VoidCallback onTap;

  /// Open: the count under the name, the papers below, the tab closes it.
  final bool open;
  final Widget? papers;
  final VoidCallback? onClose;
  final FocusNode? nameFocus;

  /// While moving: how much of the open sheet shows (0 = the closed folder,
  /// 1 = all of it; null = all, no clip), the count's glide (0 right,
  /// 1 under the name), the due tab's and the papers' opacity.
  final double? reveal;
  final double? count;
  final double due;
  final double papersOpacity;

  const _Folder({
    required this.folder,
    required this.metrics,
    required this.width,
    required this.last,
    required this.onTap,
    this.open = false,
    this.papers,
    this.onClose,
    this.nameFocus,
    this.reveal,
    this.count,
    this.due = 1,
    this.papersOpacity = 1,
  });

  double _textWidth(BuildContext context, String text, TextStyle style) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final w = p.width;
    p.dispose();
    return w;
  }

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    final f = folder;
    const t = V3DocStackMetrics.inset;
    // The due tab shows on a closed folder; an open one fades it out (the
    // papers carry the date).
    final showDue = f.due != null && (!open || reveal != null) && due > 0;
    final dueText = f.due == null ? null : paperDayMonth(f.due!);
    final dueW = dueText == null
        ? 0.0
        : math.min(
            width / 2,
            math.max(
              V3DocStackMetrics.minDueTab,
              _textWidth(context, dueText, V3DocStack.dueStyle) + V3DocStackMetrics.dueExtra,
            ),
          );
    // The tab fits the name, and stops short of the due tab (or the corner).
    final maxTab = width - (dueText == null ? V3Space.lg : dueW + V3Space.sm + V3Space.xs);
    final tabW = math.min(
      maxTab,
      math.max(
        V3DocStackMetrics.minTab,
        _textWidth(context, f.name, V3DocStack.nameStyle) + V3DocStackMetrics.tabExtra,
      ),
    );
    final countText = f.papers == 0 ? 'Empty' : folderPapersLine(f.papers);
    // The name ellipsizes, but never inside a word: when its longest word is
    // wider than the tab, the name's text comes down just enough (as
    // `V3PageTitleText`, V3.8l).
    final scaler = MediaQuery.textScalerOf(context);
    final nameRoom = tabW - V3DocStackMetrics.inset - V3DocStackMetrics.tabSlant;
    final bold = MediaQuery.boldTextOf(context);
    final measured = bold
        ? V3DocStack.nameStyle.merge(const TextStyle(fontWeight: FontWeight.bold))
        : V3DocStack.nameStyle;
    var widest = 0.0;
    for (final word in f.name.split(RegExp(r'\s+'))) {
      if (word.isNotEmpty) widest = math.max(widest, _textWidth(context, word, measured));
    }
    final nameScaler = widest <= nameRoom ? scaler : TextScaler.linear(scaler.scale(1) * (nameRoom / widest) * 0.98);

    // Where the count sits: 1 at the strip's right (closed), −1 under the
    // name (open).
    final glide = count ?? (open ? 1.0 : 0.0);
    Widget name = Text(
      f.name,
      key: V3DocStack.nameKey(f.id),
      style: V3DocStack.nameStyle,
      textScaler: nameScaler,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    );
    name = open && reveal == null
        ? Focus(
            focusNode: nameFocus,
            child: Semantics(
              header: true,
              focusable: true,
              label: '${f.name}, ${countText.toLowerCase()}',
              excludeSemantics: true,
              child: name,
            ),
          )
        : ExcludeSemantics(child: name);

    final countRow = ExcludeSemantics(
      child: Align(
        alignment: Alignment(1 - 2 * glide, 0),
        child: Row(
          key: V3DocStack.countKey(f.id),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (f.private > 0) ...[
              V3Icons.of(
                V3IconKey.lock,
                key: V3DocStack.lockKey(f.id),
                size: V3DocStackMetrics.lock,
                color: V3Colors.graphite,
                excludeFromSemantics: true,
              ),
              const SizedBox(width: V3DocStackMetrics.lockGap),
            ],
            Flexible(
              child: V3InlineMonoText(
                text: countText,
                textAlign: TextAlign.end,
                proseStyle: V3DocStack.countStyle,
                monoStyle: V3DocStack.countMonoStyle,
              ),
            ),
          ],
        ),
      ),
    );

    Widget? inside = papers;
    if (open && inside != null) {
      if (papersOpacity < 1) inside = Opacity(opacity: papersOpacity, child: inside);
      inside = Padding(padding: EdgeInsets.fromLTRB(t, m.papersTop, t, V3DocStackMetrics.openFoot + 1), child: inside);
    }

    final folderBox = _FolderShape(
      closedHeight: m.closedFolder,
      painter: _FolderPainter(
        tabW: tabW,
        tabH: m.tabH,
        dueW: dueText == null ? null : dueW,
        dueOpacity: showDue ? due : 0,
        closedHeight: m.closedFolder,
        reveal: reveal,
      ),
      inside: inside,
      children: [
        Positioned(
          left: 0,
          top: 0,
          width: tabW,
          height: m.tabH,
          child: Padding(
            key: V3DocStack.tabKey(f.id),
            padding: const EdgeInsets.only(left: t, right: V3DocStackMetrics.tabSlant),
            child: Align(alignment: Alignment.centerLeft, child: name),
          ),
        ),
        if (showDue)
          Positioned(
            key: V3DocStack.dueKey(f.id),
            right: 0,
            top: 0,
            width: dueW,
            height: m.tabH,
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(right: V3DocStackMetrics.dueInset),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    dueText!,
                    style: due < 1
                        ? V3DocStack.dueStyle.copyWith(color: V3Colors.paper.withValues(alpha: due))
                        : V3DocStack.dueStyle,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
        Positioned(left: t, right: t, top: m.countTop, child: countRow),
        if (!open)
          // The folder's button: its tab and strip (the next folder covers
          // the rest); the last folder, all of it.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: last ? m.tabH + m.bodyH : m.stepH,
            child: Semantics(
              button: true,
              container: true,
              label: f.semanticLabel,
              onTap: onTap,
              excludeSemantics: true,
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap),
            ),
          )
        else
          // A tap on the open folder's tab closes it (the arrow says so to
          // a screen reader).
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: m.tabH,
            child: ExcludeSemantics(
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onClose),
            ),
          ),
      ],
    );
    return KeyedSubtree(key: V3DocStack.folderKey(f.id), child: folderBox);
  }
}

/// The folder's shape under its [children]; [inside] (the open folder's
/// papers) sets its height. While it moves, only the top of it shows: from
/// the closed folder ([closedHeight]) at reveal 0 to all of it at 1.
class _FolderShape extends StatelessWidget {
  final double closedHeight;
  final _FolderPainter painter;
  final List<Widget> children;
  final Widget? inside;

  const _FolderShape({required this.closedHeight, required this.painter, required this.children, this.inside});

  @override
  Widget build(BuildContext context) {
    final stack = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: CustomPaint(painter: painter)),
        ?inside,
        ...children,
      ],
    );
    final r = painter.reveal;
    if (r == null) return stack;
    return ClipRect(clipper: _RevealClip(closedHeight, r), child: stack);
  }
}

/// The top of the folder down to its revealed edge (`dkClip`).
class _RevealClip extends CustomClipper<Rect> {
  final double closed;
  final double reveal;
  const _RevealClip(this.closed, this.reveal);

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(-1, -1, size.width + 2, 1 + closed + (math.max(closed, size.height) - closed) * reveal);

  @override
  bool shouldReclip(_RevealClip old) => old.closed != closed || old.reveal != reveal;
}

/// The folder (a tab with a slanted right edge over a body with radius 12
/// corners, white with a 1 px `line` edge) and the ink due tab on the right
/// (`dkSvg`). The body reaches the bottom of the box; while the folder
/// opens or closes it reaches only as far as it is revealed.
class _FolderPainter extends CustomPainter {
  final double tabW;
  final double tabH;
  final double? dueW;
  final double dueOpacity;
  final double closedHeight;
  final double? reveal;

  const _FolderPainter({
    required this.tabW,
    required this.tabH,
    this.dueW,
    this.dueOpacity = 1,
    required this.closedHeight,
    this.reveal,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final th = tabH;
    final r = reveal;
    final h = r == null ? size.height : closedHeight + (math.max(closedHeight, size.height) - closedHeight) * r;
    final b = h - 1;
    final dw = dueW;
    if (dw != null && dueOpacity > 0) {
      final x = w - dw;
      final due = Path()
        ..moveTo(x, th)
        ..lineTo(x + 14, 4)
        ..quadraticBezierTo(x + 16.5, 0, x + 21, 0)
        ..lineTo(w - 8, 0)
        ..quadraticBezierTo(w, 0, w, 8)
        ..lineTo(w, th)
        ..close();
      canvas.drawPath(due, Paint()..color = V3Colors.ink.withValues(alpha: dueOpacity));
    }
    final folder = Path()
      ..moveTo(0.5, th)
      ..lineTo(0.5, 8)
      ..quadraticBezierTo(0.5, 0.5, 8, 0.5)
      ..lineTo(tabW - 26, 0.5)
      ..quadraticBezierTo(tabW - 20, 0.5, tabW - 16, 5)
      ..lineTo(tabW - 4, th - 4)
      ..quadraticBezierTo(tabW, th, tabW + 6, th)
      ..lineTo(w - 12.5, th)
      ..quadraticBezierTo(w - 0.5, th, w - 0.5, th + 12)
      ..lineTo(w - 0.5, b - 12)
      ..quadraticBezierTo(w - 0.5, b, w - 12.5, b)
      ..lineTo(12.5, b)
      ..quadraticBezierTo(0.5, b, 0.5, b - 12)
      ..close();
    canvas.drawPath(folder, Paint()..color = V3Colors.paper);
    canvas.drawPath(
      folder,
      Paint()
        ..color = V3Colors.line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_FolderPainter old) =>
      old.tabW != tabW ||
      old.tabH != tabH ||
      old.dueW != dueW ||
      old.dueOpacity != dueOpacity ||
      old.closedHeight != closedHeight ||
      old.reveal != reveal;
}
