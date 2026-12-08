import 'package:flutter_riverpod/flutter_riverpod.dart';

// The view switch (`V3.15b`, change log 16, 25, 36, 66 and 74): whose copy of
// a shared page is showing. One value for the whole app, held in memory only
// (not on the phone, not synced).
//
// - Every tab opens on Together. A pick holds while you move around inside
//   the tab (Money to Bills to a bill) and goes back to Together when you
//   switch tabs (66): the app shell calls [V3ViewController.tabChanged].
// - Habits opens on your own view and leaves this value alone, so leaving
//   Habits puts back the view you had (74). The Habits page keeps its own
//   pick (see `V3HabitsPage`).
//
// Tabs (`V3NavPlace`): Home (Home and what it opens); Money (Money, Spends,
// Income, Bills, Loans, Savings, Accounts); Time (Calendar Day, Week and
// Month, Routines, Habits); More (To-do, Mood, Documents, Profile).

/// Together (both of you), the viewer (the person holding the phone) or the
/// partner.
enum V3View { together, viewer, partner }

/// Holds the view for the tab that is showing.
class V3ViewController extends Notifier<V3View> {
  /// [initial] is for tests; the app always starts on Together.
  V3ViewController([this.initial = V3View.together]);

  final V3View initial;

  @override
  V3View build() => initial;

  /// The pill's menu picked [view].
  void pick(V3View view) => state = view;

  /// The shell moved to another tab: back to Together.
  void tabChanged() => state = V3View.together;
}

final v3ViewProvider = NotifierProvider<V3ViewController, V3View>(
  V3ViewController.new,
);

/// The name a view goes by: "Together", or the person's real name (the
/// viewer's own row says the viewer's name, not "You").
String viewLabel(
  V3View view, {
  required String viewerName,
  required String partnerName,
}) => switch (view) {
  V3View.together => 'Together',
  V3View.viewer => viewerName,
  V3View.partner => partnerName,
};

/// The sub-line that names a person's view (change 16): "Saba's share", or
/// "Saba's share · ₹82,352 a month" with [rest]. Null in Together (the page
/// keeps its own sub-line).
String? viewSub(
  V3View view, {
  required String viewerName,
  required String partnerName,
  String? rest,
}) {
  if (view == V3View.together) return null;
  final name = view == V3View.viewer ? viewerName : partnerName;
  final share = "$name's share";
  return rest == null || rest.isEmpty ? share : '$share · $rest';
}
