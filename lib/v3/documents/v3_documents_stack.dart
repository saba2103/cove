import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../sync/db/app_database.dart';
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

  final double tabH;
  final double stepH;
  final double bodyH;
  final double countTop;

  const V3DocStackMetrics({
    required this.tabH,
    required this.stepH,
    required this.bodyH,
    required this.countTop,
  });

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
    );
  }
}

/// The closed stack: one folder per name, overlapping, each one button.
class V3DocStack extends StatelessWidget {
  static const ValueKey<String> stackKey = ValueKey('v3_documents_stack');
  static ValueKey<String> folderKey(String id) => ValueKey('v3_documents_folder_$id');
  static ValueKey<String> tabKey(String id) => ValueKey('v3_documents_folder_tab_$id');
  static ValueKey<String> nameKey(String id) => ValueKey('v3_documents_folder_name_$id');
  static ValueKey<String> countKey(String id) => ValueKey('v3_documents_folder_count_$id');
  static ValueKey<String> lockKey(String id) => ValueKey('v3_documents_folder_lock_$id');
  static ValueKey<String> dueKey(String id) => ValueKey('v3_documents_folder_due_$id');

  /// Name 15 SemiBold ink; count 13 Medium graphite (digits mono); the date
  /// mono 12 white.
  static final TextStyle nameStyle = V3Text.pill.copyWith(color: V3Colors.ink);
  static final TextStyle countStyle = V3Text.small.copyWith(color: V3Colors.graphite);
  static final TextStyle countMonoStyle =
      V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite);
  static final TextStyle dueStyle =
      V3Text.monoCaps.copyWith(fontWeight: FontWeight.w400, letterSpacing: 0, color: V3Colors.paper);

  final List<V3DocStackFolder> folders;
  final ValueChanged<String> onOpen;

  const V3DocStack({super.key, required this.folders, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    if (folders.isEmpty) return const SizedBox.shrink(key: stackKey);
    final m = V3DocStackMetrics.of(context);
    final height = (folders.length - 1) * m.stepH + m.tabH + m.bodyH + 1;
    return LayoutBuilder(
      builder: (context, c) => SizedBox(
        key: stackKey,
        width: c.maxWidth,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var k = 0; k < folders.length; k++)
              Positioned(
                left: 0,
                right: 0,
                top: k * m.stepH,
                height: m.tabH + m.bodyH + 1,
                child: _Folder(
                  folder: folders[k],
                  metrics: m,
                  width: c.maxWidth,
                  last: k == folders.length - 1,
                  onTap: () => onOpen(folders[k].id),
                ),
              ),
          ],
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

  const _Folder({
    required this.folder,
    required this.metrics,
    required this.width,
    required this.last,
    required this.onTap,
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
    final due = f.due == null ? null : paperDayMonth(f.due!);
    final dueW = due == null
        ? 0.0
        : math.min(
            width / 2,
            math.max(V3DocStackMetrics.minDueTab, _textWidth(context, due, V3DocStack.dueStyle) + V3DocStackMetrics.dueExtra),
          );
    // The tab fits the name, and stops short of the due tab (or the corner).
    final maxTab = width - (due == null ? V3Space.lg : dueW + V3Space.sm + V3Space.xs);
    final tabW = math.min(
      maxTab,
      math.max(V3DocStackMetrics.minTab, _textWidth(context, f.name, V3DocStack.nameStyle) + V3DocStackMetrics.tabExtra),
    );
    final count = f.papers == 0 ? 'Empty' : folderPapersLine(f.papers);
    // The name ellipsizes, but never inside a word: when its longest word is
    // wider than the tab, the name's text comes down just enough (as
    // `V3PageTitleText`, V3.8l).
    final scaler = MediaQuery.textScalerOf(context);
    final nameRoom = tabW - V3DocStackMetrics.inset - V3DocStackMetrics.tabSlant;
    final bold = MediaQuery.boldTextOf(context);
    final measured = bold ? V3DocStack.nameStyle.merge(const TextStyle(fontWeight: FontWeight.bold)) : V3DocStack.nameStyle;
    var widest = 0.0;
    for (final word in f.name.split(RegExp(r'\s+'))) {
      if (word.isNotEmpty) widest = math.max(widest, _textWidth(context, word, measured));
    }
    final nameScaler =
        widest <= nameRoom ? scaler : TextScaler.linear(scaler.scale(1) * (nameRoom / widest) * 0.98);

    return Stack(
      key: V3DocStack.folderKey(f.id),
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _FolderPainter(tabW: tabW, tabH: m.tabH, bodyH: m.bodyH, dueW: due == null ? null : dueW),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          width: tabW,
          height: m.tabH,
          child: ExcludeSemantics(
            child: Padding(
              key: V3DocStack.tabKey(f.id),
              padding: const EdgeInsets.only(left: t, right: V3DocStackMetrics.tabSlant),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  f.name,
                  key: V3DocStack.nameKey(f.id),
                  style: V3DocStack.nameStyle,
                  textScaler: nameScaler,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ),
        if (due != null)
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
                  child: Text(due, style: V3DocStack.dueStyle, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          ),
        Positioned(
          left: t,
          right: t,
          top: m.countTop,
          child: ExcludeSemantics(
            child: Row(
              key: V3DocStack.countKey(f.id),
              mainAxisAlignment: MainAxisAlignment.end,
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
                    text: count,
                    textAlign: TextAlign.end,
                    proseStyle: V3DocStack.countStyle,
                    monoStyle: V3DocStack.countMonoStyle,
                  ),
                ),
              ],
            ),
          ),
        ),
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
        ),
      ],
    );
  }
}

/// The folder (a tab with a slanted right edge over a body with radius 12
/// corners, white with a 1 px `line` edge) and the ink due tab on the right
/// (`dkSvg`).
class _FolderPainter extends CustomPainter {
  final double tabW;
  final double tabH;
  final double bodyH;
  final double? dueW;

  const _FolderPainter({required this.tabW, required this.tabH, required this.bodyH, this.dueW});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final th = tabH;
    final b = th + bodyH;
    final dw = dueW;
    if (dw != null) {
      final x = w - dw;
      final due = Path()
        ..moveTo(x, th)
        ..lineTo(x + 14, 4)
        ..quadraticBezierTo(x + 16.5, 0, x + 21, 0)
        ..lineTo(w - 8, 0)
        ..quadraticBezierTo(w, 0, w, 8)
        ..lineTo(w, th)
        ..close();
      canvas.drawPath(due, Paint()..color = V3Colors.ink);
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
      old.tabW != tabW || old.tabH != tabH || old.bodyH != bodyH || old.dueW != dueW;
}
