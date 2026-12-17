import 'dart:async';

import '../documents/documents_providers.dart' show syncPaperRemindersFromWidget;
import '../documents/v3_documents_page.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import 'profile/v3_profile_page.dart';
import '../accounts/account_page_helpers.dart';
import '../accounts/account_providers.dart';
import '../accounts/v3_accounts_and_cards_page.dart';
import '../accounts/v3_statement_check_sheet.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/v3_home_actions.dart' show showV3OrLegacyUndoToast;
import '../home/v3_home_data.dart';
import '../shell/v3_nav.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'more_page_providers.dart';
import 'mood/v3_mood_page.dart';
import 'v3_todo_page.dart';

/// The pages behind the More cards (`V3.8b` item 2).
enum V3MoreDoor { todo, mood, documents, accounts }

/// Cove v3 **More** front page (`V3.8b`, Figma `486:32987`):
/// - "More" with the viewer's photo (opens Profile and settings).
/// - The Statement check card, only while a card's statement waits for a
///   check; "Later" puts that statement off on this phone.
/// - Four cards: To-do lists, Mood, Documents, Accounts and cards. Cards whose
///   page has not shipped show only outside release builds.
/// - The "Profile and settings" row.
///
/// Every page it opens is pushed on the root navigator, so back returns here;
/// back from More itself returns to Home (`AppShell`).
class V3MorePage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_more_page');
  static const ValueKey<String> profileButtonKey = ValueKey<String>(
    'v3_more_profile_button',
  );
  static const ValueKey<String> statementCardKey = ValueKey<String>(
    'v3_more_statement_card',
  );
  static const ValueKey<String> checkItKey = ValueKey<String>(
    'v3_more_statement_check_it',
  );
  /// Toast after "Later" on the Statement check card. Ancy confirms wording.
  static const String laterToastMessage = 'Hidden for this statement';
  static const ValueKey<String> laterKey = ValueKey<String>(
    'v3_more_statement_later',
  );
  static const ValueKey<String> profileRowKey = ValueKey<String>(
    'v3_more_profile_row',
  );

  static ValueKey<String> doorKey(V3MoreDoor door) =>
      ValueKey<String>('v3_more_door_${door.name}');

  /// Shipped doors (`V3.8c` to `V3.8j` add theirs here).
  static const Set<V3MoreDoor> shippedDoors = {
    V3MoreDoor.todo,
    V3MoreDoor.mood,
    V3MoreDoor.documents,
    V3MoreDoor.accounts,
  };

  final ScrollController? scrollController;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;
  final VoidCallback? onOpenProfile;
  final ValueChanged<V3MoreDoor>? onOpenDoor;

  const V3MorePage({
    super.key,
    this.scrollController,
    this.onSelectNavPlace,
    this.onOpenProfile,
    this.onOpenDoor,
  });

  void _openProfile(BuildContext context) {
    if (onOpenProfile != null) return onOpenProfile!();
    unawaited(
      V3ProfilePage.push(context, onSelectNavPlace: onSelectNavPlace),
    );
  }

  void _openDoor(BuildContext context, V3MoreDoor door) {
    if (onOpenDoor != null) return onOpenDoor!(door);
    if (door == V3MoreDoor.todo) {
      unawaited(
        V3TodoPage.push(context, onSelectNavPlace: onSelectNavPlace),
      );
      return;
    }
    if (door == V3MoreDoor.mood) {
      unawaited(
        V3MoodPage.push(context, onSelectNavPlace: onSelectNavPlace),
      );
      return;
    }
    if (door == V3MoreDoor.documents) {
      unawaited(
        V3DocumentsPage.push(context, onSelectNavPlace: onSelectNavPlace),
      );
      return;
    }
    if (door == V3MoreDoor.accounts) {
      unawaited(
        openAccountsAndCardsPage(context, onSelectNavPlace: onSelectNavPlace),
      );
      return;
    }
    unawaited(V3MoreComingPage.push(context, title: _doorTitle(door)));
  }

  static String _doorTitle(V3MoreDoor door) => switch (door) {
    V3MoreDoor.todo => 'To-do lists',
    V3MoreDoor.mood => 'Mood',
    V3MoreDoor.documents => 'Documents',
    V3MoreDoor.accounts => 'Accounts & cards',
  };

  String? _doorLine(WidgetRef ref, V3MoreDoor door) {
    switch (door) {
      case V3MoreDoor.todo:
        final open = ref.watch(v3MoreOpenTodosProvider).value;
        final any = ref.watch(v3MoreHasTodosProvider).value;
        if (open == null || any == null) return null;
        // Day one (692:46500): each card says what to add first.
        if (!any) return 'Nothing on the list yet';
        return open == 0 ? 'All done' : '$open open';
      case V3MoreDoor.mood:
        final checkedIn = ref.watch(v3MoreMoodCheckedInTodayProvider).value;
        final entries = ref.watch(v3MoreMoodEntriesProvider).value;
        if (checkedIn == null || entries == null) return null;
        if (entries.isEmpty) return 'Check in tonight';
        return checkedIn ? 'Checked in' : 'How was today?';
      case V3MoreDoor.documents:
        switch (ref.watch(v3DocumentsAccessProvider)) {
          case V3DocumentsAccess.web:
            return 'Available in the Cove Android app';
          case V3DocumentsAccess.noScreenLock:
            return 'Set a screen lock on this phone to keep documents safe.';
          case V3DocumentsAccess.available:
            break;
        }
        final counts = ref.watch(v3MorePaperCountsProvider).value;
        if (counts == null) return null;
        if (counts.papers == 0) return 'Add your first document';
        final papers =
            '${counts.papers} ${counts.papers == 1 ? 'document' : 'documents'}';
        return counts.due == 0 ? papers : '$papers · ${counts.due} due';
      case V3MoreDoor.accounts:
        if (ref.watch(v3AccountsOverviewProvider).isEmpty) {
          return 'Add a card or an account';
        }
        final c = ref.watch(v3MoreAccountCountsProvider);
        return '${c.cards} ${c.cards == 1 ? 'card' : 'cards'} · '
            '${c.banks} ${c.banks == 1 ? 'account' : 'accounts'}';
    }
  }

  static V3IconKey _doorIcon(V3MoreDoor door) => switch (door) {
    V3MoreDoor.todo => V3IconKey.tasks,
    V3MoreDoor.mood => V3IconKey.smile,
    V3MoreDoor.documents => V3IconKey.folder,
    V3MoreDoor.accounts => V3IconKey.card,
  };

  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A shared paper arriving or withdrawn while More is open moves its
    // reminders (`V3.8g` item 5). The first load is covered by app resume.
    ref.listen(v3MorePapersProvider, (prev, next) {
      final before = prev?.value;
      if (before != null && next.hasValue && before != next.value) {
        syncPaperRemindersFromWidget(ref);
      }
    });
    final header = ref.watch(v3HomeHeaderProvider);
    final viewer = header.viewer;
    final profileLine = v3MoreProfileLine(header.partner?.name);
    final nudge = ref.watch(v3MoreStatementNudgeProvider);
    final showUnshipped = ref.watch(v3MoreShowUnshippedProvider);
    final doors = [
      for (final d in V3MoreDoor.values)
        if (showUnshipped || shippedDoors.contains(d)) d,
    ];

    return V3Scaffold(
      key: pageKey,
      controller: scrollController,
      topPadding: V3Scaffold.topPaddingFor(context),
      headerGap: V3Space.pickerGap,
      header: _sorted(
        1.0,
        V3PageHeader(
          title: 'More',
          trailing: V3AvatarStack(
            key: profileButtonKey,
            people: [viewer],
            size: V3AvatarSize.s32,
            semanticLabel: 'Profile and settings',
            onTap: () => _openProfile(context),
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (nudge != null) ...[
            _sorted(
              2.0,
              V3MoreStatementCard(
                details: nudge,
                onLater: () {
                  final statementOn =
                      nudge.statementInStatus.statementOnKey ??
                      nudge.lastPassedCycle.cycle.statementOnKey;
                  final key = v3MoreStatementKey(nudge.card.id, statementOn);
                  final later = ref.read(v3MoreStatementLaterProvider.notifier);
                  unawaited(later.later(key));
                  // Saba, 4 Dec 2026: "Later" gets a small Undo toast.
                  // Ancy confirms wording.
                  showV3OrLegacyUndoToast(
                    context,
                    message: laterToastMessage,
                    onUndo: () => later.undoLater(key),
                  );
                },
              ),
            ),
            const SizedBox(height: V3Space.lg),
          ],
          _sorted(
            3.0,
            _V3MoreDoorGrid(
              children: [
                for (final d in doors)
                  V3MoreDoorCard(
                    key: doorKey(d),
                    icon: _doorIcon(d),
                    title: _doorTitle(d),
                    line: _doorLine(ref, d),
                    onTap: () => _openDoor(context, d),
                  ),
              ],
            ),
          ),
          const SizedBox(height: V3Space.lg),
          _sorted(
            4.0,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(height: V3Size.hairline, color: V3Colors.ink),
                const SizedBox(height: V3Space.xs),
                V3Row(
                  key: profileRowKey,
                  title: 'Profile and settings',
                  subLine: profileLine,
                  leadingIcon: V3Icons.of(
                    V3IconKey.user,
                    size: V3Space.pageMargin,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
                  ),
                  trailing: V3Icons.of(
                    V3IconKey.chevronRight,
                    size: V3Size.chevron,
                    color: V3Colors.graphite,
                    excludeFromSemantics: true,
                  ),
                  showSeparator: false,
                  onTap: () => _openProfile(context),
                  semanticLabel: 'Profile and settings. $profileLine',
                  excludeSemanticsWhenLabeled: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// More's Profile row line (change 41, 692:42829): "You and Ancy, privacy,
/// reminders"; "Your profile, privacy, reminders" with no partner.
String v3MoreProfileLine(String? partnerName) {
  final p = partnerName?.trim() ?? '';
  return p.isEmpty
      ? 'Your profile, privacy, reminders'
      : 'You and $p, privacy, reminders';
}

/// Two cards a row; one a row when the text is large.
class _V3MoreDoorGrid extends StatelessWidget {
  final List<Widget> children;

  const _V3MoreDoorGrid({required this.children});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final columns = textScale >= 1.6 ? 1 : 2;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      if (rows.isNotEmpty) {
        rows.add(const SizedBox(height: V3Space.sheetTopPadding));
      }
      final slice = children.sublist(
        i,
        (i + columns).clamp(0, children.length),
      );
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) const SizedBox(width: V3Space.sheetTopPadding),
                Expanded(
                  child: j < slice.length ? slice[j] : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: rows,
    );
  }
}

/// White `r14` More card (`486:33001`): a `40` mist icon plate, a chevron,
/// the title and one grey line. [line] is `null` while the records load.
class V3MoreDoorCard extends StatelessWidget {
  static const double _kMinHeight = 132.0;

  final V3IconKey icon;
  final String title;
  final String? line;
  final VoidCallback onTap;

  const V3MoreDoorCard({
    super.key,
    required this.icon,
    required this.title,
    required this.line,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      button: true,
      label: line == null ? title : '$title. $line',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: V3Colors.paper,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _kMinHeight),
            child: Padding(
              padding: const EdgeInsets.all(V3Space.cardPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: V3Size.iconPlate,
                        height: V3Size.iconPlate,
                        decoration: CoveShape.decoration(
                          V3Radius.iconPlate,
                          color: V3Colors.mist,
                          smoothing: V3Radius.smoothing,
                        ),
                        alignment: Alignment.center,
                        child: V3Icons.of(
                          icon,
                          size: V3Space.pageMargin,
                          color: V3Colors.ink,
                          excludeFromSemantics: true,
                        ),
                      ),
                      const Spacer(),
                      V3Icons.of(
                        V3IconKey.chevronRight,
                        size: V3Size.chevron,
                        color: V3Colors.graphite,
                        excludeFromSemantics: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.cardPadding),
                  Text(
                    title,
                    style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                  ),
                  const SizedBox(height: V3Space.xxs),
                  V3InlineMonoText(
                    text: line ?? '',
                    proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                    monoStyle: V3Text.monoSmall.copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.graphite,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Statement check nudge at the top of More (`486:32992`).
class V3MoreStatementCard extends ConsumerWidget {
  static const double _kSmallButtonOverhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final V3CardCycleDetails details;
  final VoidCallback onLater;

  const V3MoreStatementCard({
    super.key,
    required this.details,
    required this.onLater,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nickname = details.card.nickname.trim();
    final name = nickname.isEmpty ? '··${details.card.last4}' : nickname;
    final title = '$name’s statement is in.';
    final body = V3AccountPageHelpers.formatStatementCheckCardBody(
      total: details.lastPassedCycle.total,
      currencySymbol: '₹',
    );

    return DecoratedBox(
      key: V3MorePage.statementCardKey,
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
              label: 'Statement check. $title $body',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'STATEMENT CHECK',
                    style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
                  ),
                  const SizedBox(height: V3Space.xs),
                  Text(
                    title,
                    style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  ),
                  const SizedBox(height: V3Space.xs),
                  V3InlineMonoText(
                    text: body,
                    proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                    monoStyle: V3Text.monoSmall.copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.graphite,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.pickerGap - _kSmallButtonOverhang),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: V3Space.xxs,
              children: [
                V3Button.primary(
                  key: V3MorePage.checkItKey,
                  label: 'Check it',
                  size: V3ButtonSize.small,
                  semanticLabel: 'Check $name’s statement',
                  onPressed: () => unawaited(
                    openStatementCheckSheet(context, details: details),
                  ),
                ),
                V3Button.secondary(
                  key: V3MorePage.laterKey,
                  label: 'Later',
                  size: V3ButtonSize.small,
                  outlined: true,
                  semanticLabel: 'Put off $name’s statement check',
                  onPressed: onLater,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Debug-only stand-in for a More page that has not shipped (`V3.8b` item 2).
// NO-FRAME: More placeholder page (debug builds only; built from the V3.2c
// plain page pattern: back, title, one grey line).
class V3MoreComingPage extends StatelessWidget {
  static const ValueKey<String> pageKey = ValueKey<String>(
    'v3_more_coming_page',
  );

  final String title;

  const V3MoreComingPage({super.key, required this.title});

  static Future<void> push(BuildContext context, {required String title}) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(builder: (_) => V3MoreComingPage(title: title)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return V3Scaffold(
      key: pageKey,
      hasBottomNav: false,
      header: V3PageHeader(
        title: title,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: Text(
        'This page is coming in a later build.',
        style: V3Text.secondary.copyWith(color: V3Colors.graphite),
      ),
    );
  }
}
