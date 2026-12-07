import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/habits/habit_streak_calculator.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/charts/v3_week_dots.dart';
import 'package:cove/v3/home/home_photo_focus.dart';
import 'package:cove/v3/home/home_photo_image.dart';
import 'package:cove/v3/home/home_photo_store.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/v3_home_photo_adjust_page.dart';
import 'package:cove/v3/home/v3_home_photos_page.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fixed_home_photos.dart';
import 'golden_harness.dart';

class _GoldenAuthNotifier extends Notifier<AsyncValue<CoveUser?>>
    implements AuthNotifier {
  final CoveUser user;
  _GoldenAuthNotifier(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData(user);

  @override
  Future<void> signInWithGoogle() async {}

  @override
  void signInWithDemoUser([
    String name = 'Priya',
    String email = 'priya@cove.local',
  ]) {}

  @override
  Future<void> signOut() async {}
}

class _GoldenActiveHomeNotifier extends Notifier<String?>
    implements ActiveHomeNotifier {
  @override
  String? build() => 'home_golden';

  @override
  void setActiveHome(String homeId) => state = homeId;
}

class _GoldenHasPartnerNotifier extends ActiveHomePartnerNotifier {
  final bool hasPartner;
  _GoldenHasPartnerNotifier(this.hasPartner);

  @override
  bool build() => hasPartner;
}

class _GoldenUserProfileNotifier extends UserProfileNotifier {
  final UserProfileState initial;
  _GoldenUserProfileNotifier(this.initial);

  @override
  UserProfileState build() => initial;
}

class _GoldenPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _GoldenPartnerProfileNotifier(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _GoldenMonthlyBudgetNotifier extends MonthlyBudgetNotifier {
  final double? initial;
  _GoldenMonthlyBudgetNotifier(this.initial);

  @override
  double? build() => initial;
}

class _GoldenHomePhotoNotifier extends V3HomePhotoNotifier {
  final V3HomePhotoState initial;
  _GoldenHomePhotoNotifier(this.initial);

  @override
  V3HomePhotoState build() => initial;
}

class _GoldenHomeEditingNotifier extends V3HomeEditingNotifier {
  final bool initial;
  _GoldenHomeEditingNotifier(this.initial);

  @override
  bool build() => initial;
}

class _GoldenStubDb extends Fake implements AppDatabase {
  @override
  Future<void> close() async {}
}

/// Deterministic synchronous [ImageProvider] backed by a painted [ui.Image] so
/// golden renders never block on platform codecs.
class _DeterministicCoupleImage extends ImageProvider<_DeterministicCoupleImage> {
  final ui.Image image;
  final String tag;

  const _DeterministicCoupleImage(this.image, this.tag);

  @override
  Future<_DeterministicCoupleImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<_DeterministicCoupleImage>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _DeterministicCoupleImage key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _DeterministicCoupleImage && other.tag == tag;

  @override
  int get hashCode => tag.hashCode;
}

Future<ImageProvider> _createCouplePhotoFixture(WidgetTester tester) async {
  const w = 342.0;
  const h = 328.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);

  // Soft sunlit park backdrop + warm couple silhouettes (rendered B&W by widget).
  final bgPaint = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(0, 0),
      const Offset(0, h),
      const <Color>[
        Color(0xFF9EA49D),
        Color(0xFF6B706A),
        Color(0xFFD2D5CE),
      ],
      const <double>[0.0, 0.58, 1.0],
    );
  canvas.drawRect(const Rect.fromLTWH(0, 0, w, h), bgPaint);

  // Soft bokeh foliage circles in background.
  for (final (dx, dy, r, alpha) in <(double, double, double, double)>[
    (56, 62, 42, 0.22),
    (148, 44, 54, 0.18),
    (272, 68, 48, 0.24),
    (310, 128, 36, 0.16),
  ]) {
    canvas.drawCircle(
      Offset(dx, dy),
      r,
      Paint()..color = Color.fromRGBO(245, 245, 242, alpha),
    );
  }

  // Rolling lawn foreground.
  final lawnPath = Path()
    ..moveTo(0, h * 0.68)
    ..quadraticBezierTo(w * 0.5, h * 0.60, w, h * 0.70)
    ..lineTo(w, h)
    ..lineTo(0, h)
    ..close();
  canvas.drawPath(lawnPath, Paint()..color = const Color(0xFFB7BBB3));

  // Left partner silhouette (light linen shirt + dark hair).
  canvas.drawRRect(
    RRect.fromRectAndCorners(
      const Rect.fromLTWH(78, 152, 98, 134),
      topLeft: const Radius.circular(44),
      topRight: const Radius.circular(44),
    ),
    Paint()..color = const Color(0xFFE6E6E2),
  );
  canvas.drawCircle(
    const Offset(128, 118),
    28,
    Paint()..color = const Color(0xFF3A3A38),
  );

  // Right partner silhouette leaning in.
  canvas.drawRRect(
    RRect.fromRectAndCorners(
      const Rect.fromLTWH(154, 162, 104, 128),
      topLeft: const Radius.circular(46),
      topRight: const Radius.circular(46),
    ),
    Paint()..color = const Color(0xFFDADAD5),
  );
  canvas.drawCircle(
    const Offset(198, 128),
    27,
    Paint()..color = const Color(0xFF2B2B29),
  );

  final picture = recorder.endRecording();
  final image = await tester.runAsync(
    () => picture.toImage(w.toInt(), h.toInt()),
  );
  picture.dispose();
  return _DeterministicCoupleImage(image!, 'couple_home_photo_v3');
}

/// V3.11i: a phone photo of [w] by [h] with two heads near the top, so a
/// centred crop cuts them and a moved one shows them.
Future<ImageProvider> _createHeadsPhotoFixture(WidgetTester tester, int w, int h, String tag) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final W = w.toDouble();
  final H = h.toDouble();
  canvas.drawRect(
    Rect.fromLTWH(0, 0, W, H),
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(W, H), const <Color>[Color(0xFFB8BDB5), Color(0xFF5E635C)]),
  );
  final r = (W < H ? W : H) * 0.1;
  for (final (cx, shade) in [(0.4, const Color(0xFF2E2E2C)), (0.6, const Color(0xFF3A3A38))]) {
    canvas.drawCircle(Offset(W * cx, H * 0.14 + r), r, Paint()..color = shade);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(W * cx - r * 1.4, H * 0.14 + r * 2.2, r * 2.8, H), Radius.circular(r)),
      Paint()..color = shade.withValues(alpha: 0.8),
    );
  }
  // A mark at the right edge, so a sideways move shows too.
  canvas.drawRect(Rect.fromLTWH(W * 0.9, H * 0.45, W * 0.1, H * 0.1), Paint()..color = const Color(0xFFEDEDEA));
  final picture = recorder.endRecording();
  final image = await tester.runAsync(() => picture.toImage(w, h));
  picture.dispose();
  return _DeterministicCoupleImage(image!, tag);
}

/// V3.11i: [n] photos drawn with [image], each at [focus].
V3HomePhotoState _movedPhotos(int n, ImageProvider image, HomePhotoFocus focus) => V3HomePhotoState(
  imageOverride: image,
  memoryBytes: kTinyPng,
  photos: [
    for (var i = 0; i < n; i++)
      V3HomePhoto(id: 'p$i', order: i, updatedAt: DateTime.utc(2026, 12, 1, 0, i), bytes: kTinyPng, focus: focus),
  ],
);

class _GoldenPhotoKeys extends HomeKeyStore {
  final Uint8List key = Uint8List.fromList(List<int>.generate(32, (i) => i * 3));
  @override
  Future<Uint8List?> getKey(String homeId) async => key;
}

/// The couple fixture as the other phone receives it (`V3.10d`): shrunk and
/// stripped to a JPEG, sealed and cut into `home_photo_set` parts on one
/// phone, put together and opened on the other, then decoded for Home.
Future<ImageProvider> createSharedHomePhotoFixture(WidgetTester tester) async {
  final source = await _createCouplePhotoFixture(tester) as _DeterministicCoupleImage;
  final image = await tester.runAsync(() async {
    final png = await source.image.toByteData(format: ui.ImageByteFormat.png);
    final jpeg = shrinkHomePhotoSync(png!.buffer.asUint8List())!;
    final tmp = await Directory.systemTemp.createTemp('cove_golden_photo_');
    try {
      final keys = _GoldenPhotoKeys();
      final sender = HomePhotoStore(keyStore: keys, root: () async => Directory('${tmp.path}/a'));
      final receiver = HomePhotoStore(keyStore: keys, root: () async => Directory('${tmp.path}/b'));
      final (stamp, sealed) = (await sender.saveLocal('home_golden', jpeg))!;
      for (final p in HomePhotoStore.setPayloads(stamp, sealed)) {
        await receiver.applyInbound(
          homeId: 'home_golden',
          eventType: HomePhotoEventTypes.set,
          payload: p,
        );
      }
      final received = (await receiver.readBytes('home_golden'))!;
      final codec = await ui.instantiateImageCodec(received);
      return (await codec.getNextFrame()).image;
    } finally {
      await tmp.delete(recursive: true);
    }
  });
  return _DeterministicCoupleImage(image!, 'shared_home_photo_v3_10d');
}

final LocalHome _kGoldenHome = LocalHome(
  id: 'home_golden',
  name: 'Our Cove',
  createdAt: DateTime(2026, 1, 1),
  createdBy: 'user_priya',
  currency: 'INR',
);

final DateTime _kEveningNow = DateTime(2026, 10, 21, 18, 30);
final Clock kHomeEveningClock = Clock.fixed(_kEveningNow);

const V3AvatarPerson _kPriya = V3AvatarPerson(name: 'Priya');
const V3AvatarPerson _kRohan = V3AvatarPerson(name: 'Rohan');

LocalSubscription _bill({
  required String id,
  required String name,
  required double amount,
  required DateTime due,
}) {
  return LocalSubscription(
    id: id,
    homeId: 'home_golden',
    name: name,
    amount: amount,
    currency: 'INR',
    billingCycle: 'monthly',
    nextBillingDate: due,
    category: 'Utilities',
    isActive: true,
    isPrivate: false,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
}

LocalSubscription _emi({
  required String id,
  required String name,
  required double amount,
  required DateTime nextDue,
  required int totalInstallments,
  required int paidInstallments,
}) {
  return LocalSubscription(
    id: id,
    homeId: 'home_golden',
    name: name,
    amount: amount,
    currency: 'INR',
    billingCycle: 'monthly',
    nextBillingDate: nextDue,
    category: 'EMI',
    isActive: true,
    isPrivate: false,
    totalInstallments: totalInstallments,
    paidInstallments: paidInstallments,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
}

Widget _halfColumnSlot(Widget child) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 353.0;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: V3HomeGrid.halfColumnWidthFor(width),
            child: child,
          ),
        ],
      );
    },
  );
}

/// V3.12b: at 320 the photo tile sits under the bar; scroll it into view so
/// the golden shows the carousel (and that it has no dots).
Future<void> _capturePhotoInView(WidgetTester tester, String path, Size size, double scale) async {
  if (size.width < 393) {
    await tester.ensureVisible(find.byKey(V3PhotoWidget.cardKey));
    await tester.pump();
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
}

List<Override> buildPopulatedHomeOverrides({
  required ImageProvider couplePhoto,
  int photoCount = 1,
  HomePhotoFocus? photoFocus,
  List<LocalExpense>? expenses,
  List<LocalSubscription>? subscriptions,
  List<LocalCalendarEvent>? calendarEvents,
}) {
  final list = LocalList(
    id: 'list_1',
    homeId: 'home_golden',
    name: 'General',
    isArchived: false,
    createdAt: _kEveningNow,
    createdBy: 'user_priya',
  );
  final items = <LocalListItem>[
    LocalListItem(
      id: 'item_1',
      homeId: 'home_golden',
      listId: 'list_1',
      title: 'Dishwasher tablets',
      isCompleted: false,
      owner: 'user_rohan',
      createdAt: _kEveningNow,
      createdBy: 'user_rohan',
    ),
    LocalListItem(
      id: 'item_2',
      homeId: 'home_golden',
      listId: 'list_1',
      title: 'Gas cylinder',
      isCompleted: false,
      owner: 'user_priya',
      createdAt: _kEveningNow,
      createdBy: 'user_priya',
    ),
  ];

  final readHabit = LocalHabit(
    id: 'hab_read',
    homeId: 'home_golden',
    name: 'Read before bed',
    cadence: 'daily',
    targetDaysPerWeek: 7,
    isArchived: false,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
  final walkHabit = LocalHabit(
    id: 'hab_walk',
    homeId: 'home_golden',
    name: 'Morning walk',
    cadence: 'daily',
    targetDaysPerWeek: 7,
    isArchived: false,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
  final readCheckins = List<LocalHabitCheckin>.generate(17, (i) {
    final day = DateTime(2026, 10, 20 - i);
    final dateStr = HabitStreakCalculator.formatDate(day);
    return LocalHabitCheckin(
      id: 'chk_read_$i',
      homeId: 'home_golden',
      habitId: 'hab_read',
      memberId: 'user_priya',
      checkinDate: dateStr,
      createdAt: day,
    );
  });

  return <Override>[
    appDatabaseProvider.overrideWithValue(_GoldenStubDb()),
    activeHomeProvider.overrideWith((ref) => Stream.value(_kGoldenHome)),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    authProvider.overrideWith(
      () => _GoldenAuthNotifier(
        const CoveUser(
          id: 'user_priya',
          email: 'priya@cove.test',
          displayName: 'Priya',
        ),
      ),
    ),
    activeHomeIdProvider.overrideWith(_GoldenActiveHomeNotifier.new),
    activeHomeHasPartnerProvider.overrideWith(
      () => _GoldenHasPartnerNotifier(true),
    ),
    userProfileProvider.overrideWith(
      () => _GoldenUserProfileNotifier(
        const UserProfileState(displayName: 'Priya', email: 'priya@cove.test'),
      ),
    ),
    partnerProfileProvider.overrideWith(
      () => _GoldenPartnerProfileNotifier(
        const PartnerProfileState(displayName: 'Rohan', userId: 'user_rohan'),
      ),
    ),
    monthlyBudgetProvider.overrideWith(
      () => _GoldenMonthlyBudgetNotifier(50000),
    ),
    v3HomePhotoProvider.overrideWith(
      () => _GoldenHomePhotoNotifier(
        photoFocus != null
            ? _movedPhotos(photoCount, couplePhoto, photoFocus)
            : photoCount > 1
                ? fixedHomePhotos(photoCount, image: couplePhoto)
                : V3HomePhotoState(imageOverride: couplePhoto),
      ),
    ),
    activeHomeExpensesProvider.overrideWith(
      (ref) => Stream.value(
        expenses ??
            <LocalExpense>[
              LocalExpense(
                id: 'exp_1',
                homeId: 'home_golden',
                title: 'Monthly groceries & dining',
                amount: 38400,
                currency: 'INR',
                paidBy: 'user_priya',
                splitRatio: 0.5,
                isTransfer: false,
                expenseDate: _kEveningNow,
                createdAt: _kEveningNow,
              ),
            ],
      ),
    ),
    activeHomeSubscriptionsProvider.overrideWith(
      (ref) => Stream.value(
        subscriptions ??
            <LocalSubscription>[
              _bill(
                id: 'sub_1',
                name: 'Car insurance',
                amount: 3600,
                due: DateTime(2026, 10, 22),
              ),
              _bill(
                id: 'sub_2',
                name: 'House rent & utilities',
                amount: 142400,
                due: DateTime(2026, 11, 2),
              ),
              _emi(
                id: 'emi_wedding',
                name: 'Wedding loan',
                amount: 55000,
                nextDue: DateTime(2026, 11, 5),
                totalInstallments: 60,
                paidInstallments: 26,
              ),
              _emi(
                id: 'emi_car',
                name: 'Car loan',
                amount: 23000,
                nextDue: DateTime(2026, 11, 10),
                totalInstallments: 47,
                paidInstallments: 27,
              ),
            ],
      ),
    ),
    activeHomeCalendarEventsProvider.overrideWith(
      (ref) => Stream.value(
        calendarEvents ??
            <LocalCalendarEvent>[
              LocalCalendarEvent(
                id: 'ev_1',
                homeId: 'home_golden',
                title: 'Call with Amma',
                startTime: DateTime(2026, 10, 21, 19, 0),
                endTime: DateTime(2026, 10, 21, 19, 30),
                isAllDay: false,
                owner: 'both',
                createdBy: 'user_priya',
                createdAt: _kEveningNow,
              ),
            ],
      ),
    ),
    activeHomeRoutinesProvider.overrideWith(
      (ref) => Stream.value(const <Routine>[]),
    ),
    activeHomeAllRoutineEventsProvider.overrideWith(
      (ref) => Stream.value(const <RoutineEvent>[]),
    ),
    activeHomeHabitsProvider.overrideWith(
      (ref) => Stream.value(<LocalHabit>[readHabit, walkHabit]),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWith(
      (ref) => Stream.value(readCheckins),
    ),
    activeHomeListsProvider.overrideWith(
      (ref) => Stream.value(<LocalList>[list]),
    ),
    activeHomeAllListItemsProvider.overrideWith(
      (ref) => Stream.value(items),
    ),
    activeHomeOutboxProvider.overrideWith((ref) => Stream.value(const [])),
  ];
}

List<Override> _buildEmptyHomeOverrides() {
  return <Override>[
    appDatabaseProvider.overrideWithValue(_GoldenStubDb()),
    activeHomeProvider.overrideWith((ref) => Stream.value(_kGoldenHome)),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    authProvider.overrideWith(
      () => _GoldenAuthNotifier(
        const CoveUser(
          id: 'user_priya',
          email: 'priya@cove.test',
          displayName: 'Priya',
        ),
      ),
    ),
    activeHomeIdProvider.overrideWith(_GoldenActiveHomeNotifier.new),
    activeHomeHasPartnerProvider.overrideWith(
      () => _GoldenHasPartnerNotifier(false),
    ),
    userProfileProvider.overrideWith(
      () => _GoldenUserProfileNotifier(
        const UserProfileState(displayName: 'Priya', email: 'priya@cove.test'),
      ),
    ),
    partnerProfileProvider.overrideWith(
      () => _GoldenPartnerProfileNotifier(const PartnerProfileState()),
    ),
    monthlyBudgetProvider.overrideWith(
      () => _GoldenMonthlyBudgetNotifier(null),
    ),
    v3HomePhotoProvider.overrideWith(
      () => _GoldenHomePhotoNotifier(const V3HomePhotoState()),
    ),
    activeHomeExpensesProvider.overrideWith(
      (ref) => Stream.value(const <LocalExpense>[]),
    ),
    activeHomeSubscriptionsProvider.overrideWith(
      (ref) => Stream.value(const <LocalSubscription>[]),
    ),
    activeHomeCalendarEventsProvider.overrideWith(
      (ref) => Stream.value(const <LocalCalendarEvent>[]),
    ),
    activeHomeRoutinesProvider.overrideWith(
      (ref) => Stream.value(const <Routine>[]),
    ),
    activeHomeAllRoutineEventsProvider.overrideWith(
      (ref) => Stream.value(const <RoutineEvent>[]),
    ),
    activeHomeHabitsProvider.overrideWith(
      (ref) => Stream.value(const <LocalHabit>[]),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWith(
      (ref) => Stream.value(const <LocalHabitCheckin>[]),
    ),
    activeHomeListsProvider.overrideWith(
      (ref) => Stream.value(const <LocalList>[]),
    ),
    activeHomeAllListItemsProvider.overrideWith(
      (ref) => Stream.value(const <LocalListItem>[]),
    ),
    activeHomeOutboxProvider.overrideWith((ref) => Stream.value(const [])),
  ];
}

/// The Over budget Home fixture (₹52.3K on ₹50K, 30 Oct), shared by the
/// V3.1f Home golden and the V3.12f Edit Home / Add a widget goldens.
List<Override> _overBudgetHomeOverrides(ImageProvider couplePhoto) {
  return buildPopulatedHomeOverrides(
    couplePhoto: couplePhoto,
    expenses: <LocalExpense>[
      LocalExpense(
        id: 'exp_over',
        homeId: 'home_golden',
        title: 'October spends over budget',
        amount: 52300,
        currency: 'INR',
        paidBy: 'user_priya',
        splitRatio: 0.5,
        isTransfer: false,
        expenseDate: DateTime(2026, 10, 29),
        createdAt: DateTime(2026, 10, 29),
      ),
    ],
    subscriptions: <LocalSubscription>[
      _bill(
        id: 'sub_rent',
        name: 'House rent & utilities',
        amount: 146000,
        due: DateTime(2026, 11, 2),
      ),
      _emi(
        id: 'emi_wedding',
        name: 'Wedding loan',
        amount: 55000,
        nextDue: DateTime(2026, 11, 5),
        totalInstallments: 60,
        paidInstallments: 26,
      ),
    ],
  );
}

/// The Add a widget sheet's live-preview data (V3.1e), with [spent] swapped
/// in so V3.12f can show the Spent preview over budget.
V3HomeData _addWidgetSheetData(ImageProvider couplePhoto, V3SpentWidgetData spent) {
  const readOption = V3HabitOptionItem(
    id: 'h_read',
    name: 'Read before bed',
    streak: 17,
    isDoneToday: false,
    isDueToday: true,
  );
  return V3HomeData(
    viewer: _kPriya,
    partner: _kRohan,
    headline: ('Free at 7:30.', 'Movie night?'),
    spent: spent,
    bills: const V3BillsWidgetData.empty(monthName: 'October'),
    nextPlan: V3NextPlanWidgetData(now: _kEveningNow),
    habit: V3HabitWidgetData(
      now: _kEveningNow,
      habits: const <V3HabitOptionItem>[readOption],
      selectedHabit: readOption,
      weekStates: const <V3WeekDotState>[
        V3WeekDotState.ticked,
        V3WeekDotState.ticked,
        V3WeekDotState.today,
        V3WeekDotState.empty,
        V3WeekDotState.empty,
        V3WeekDotState.empty,
        V3WeekDotState.empty,
      ],
    ),
    todo: const V3TodoWidgetData(openCount: 0, items: <V3TodoItemEntry>[]),
    loanFree: V3LoanFreeWidgetData(
      remainingAmount: 2330000,
      totalAmount: 4390000,
      lastInstalmentMonth: DateTime(2029, 8, 1),
      candleCounts: const <num>[48, 44, 40, 34, 28, 22, 16, 11, 8, 5, 3, 1],
      paidCandleCount: 3,
    ),
    photo: V3HomePhotoState(imageOverride: couplePhoto),
  );
}

void main() {
  _galleryGoldens();
  setUp(() {
    SelectedHomeHabitIdNotifier.resetTestState();
    V3HomeLayoutNotifier.resetTestState();
    V3HomePhotoNotifier.resetTestState();
  });

  group('V3.1c — Spent widget goldens (320 / 411 / 840)', () {
    testWidgets('on track / ink state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_spent_on_track',
        () => _halfColumnSlot(
          const V3SpentWidget(
            data: V3SpentWidgetData(spent: 38400, budget: 50000),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('over budget / burnt state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_spent_over_budget',
        () => _halfColumnSlot(
          const V3SpentWidget(
            data: V3SpentWidgetData(spent: 52300, budget: 50000),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('no budget set state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_spent_no_budget',
        () => _halfColumnSlot(
          const V3SpentWidget(
            data: V3SpentWidgetData(spent: 4200),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });
  });

  group('V3.12f — Spent widget over budget (171 wide; Home, Edit Home, Add a widget at 393 / 320)', () {
    const card171 = <Size>[Size(171, 168)];
    for (final (name, data) in <(String, V3SpentWidgetData)>[
      ('v3_spent_on_budget', const V3SpentWidgetData(spent: 38400, budget: 50000)),
      (
        'v3_spent_ahead_of_pace',
        const V3SpentWidgetData(spent: 38400, budget: 50000, isAheadOfPace: true),
      ),
      (
        'v3_spent_over_a_little',
        const V3SpentWidgetData(spent: 52340, budget: 50000, isAheadOfPace: true),
      ),
      (
        'v3_spent_over_a_lot',
        const V3SpentWidgetData(spent: 97300, budget: 50000, isAheadOfPace: true),
      ),
    ]) {
      testWidgets('$name at 171', (tester) async {
        await v3AtomGoldenMatrix(
          tester,
          name,
          () => V3SpentWidget(data: data),
          widths: card171,
          padding: EdgeInsets.zero,
          constrainMaxWidth: false,
          clock: kHomeEveningClock,
        );
      });
    }

    const phoneAndCover = <Size>[Size(393, 852), CoveWidth.cover];
    final overNow = DateTime(2026, 10, 30, 8, 10);

    testWidgets('Home over budget', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_spent_over_home',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        widths: phoneAndCover,
        textScales: const [1.0],
        overrides: _overBudgetHomeOverrides(couplePhoto),
        clock: Clock.fixed(overNow),
      );
    });

    testWidgets('Edit Home over budget', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_spent_over_edit_home',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        widths: phoneAndCover,
        textScales: const [1.0],
        overrides: <Override>[
          ..._overBudgetHomeOverrides(couplePhoto),
          v3HomeEditingProvider.overrideWith(
            () => _GoldenHomeEditingNotifier(true),
          ),
        ],
        clock: Clock.fixed(overNow),
      );
    });

    testWidgets('Add a widget with Spent over budget', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      final sheetData = _addWidgetSheetData(
        couplePhoto,
        const V3SpentWidgetData(spent: 52340, budget: 50000, isAheadOfPace: true),
      );
      await v3AtomGoldenMatrix(
        tester,
        'v3_spent_over_add_a_widget',
        () => V3Sheet(
          onDismiss: () {},
          child: V3AddWidgetSheet(
            data: sheetData,
            addableKinds: const <HomeWidgetKind>[
              HomeWidgetKind.spent,
              HomeWidgetKind.habit,
              HomeWidgetKind.loanFree,
            ],
            onAddWidget: (_) {},
          ),
        ),
        widths: phoneAndCover,
        height: 620,
        clock: Clock.fixed(overNow),
      );
    });
  });

  group('V3.1c — Bills widget goldens (320 / 411 / 840)', () {
    final carBill = _bill(
      id: 'b1',
      name: 'Car insurance',
      amount: 3600,
      due: DateTime(2026, 10, 22),
    );

    testWidgets('to pay state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_bills_to_pay',
        () => _halfColumnSlot(
          V3BillsWidget(
            data: V3BillsWidgetData(
              state: V3BillsState.toPay,
              leftAmount: 3600,
              totalMonthAmount: 146000,
              monthName: 'October',
              nextCommitment: carBill,
              dueDate: DateTime(2026, 10, 22),
            ),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('paid state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_bills_paid',
        () => _halfColumnSlot(
          V3BillsWidget(
            data: V3BillsWidgetData(
              state: V3BillsState.paid,
              totalMonthAmount: 146000,
              monthName: 'October',
              nextCommitment: carBill,
              dueDate: DateTime(2026, 10, 22),
            ),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('all paid state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_bills_all_paid',
        () => _halfColumnSlot(
          V3BillsWidget(
            data: V3BillsWidgetData(
              state: V3BillsState.allPaid,
              totalMonthAmount: 146000,
              monthName: 'October',
              dueDate: DateTime(2026, 11, 2),
            ),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('upcoming state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_bills_upcoming',
        () => _halfColumnSlot(
          V3BillsWidget(
            data: V3BillsWidgetData(
              state: V3BillsState.upcoming,
              totalMonthAmount: 146000,
              monthName: 'November',
              dueDate: DateTime(2026, 11, 2),
              upcomingBillCount: 22,
              firstUpcomingBillName: 'Rent',
            ),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('empty state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_bills_empty',
        () => _halfColumnSlot(
          const V3BillsWidget(
            data: V3BillsWidgetData.empty(monthName: 'October'),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });
  });

  group('V3.1c — Next plan widget goldens (320 / 411 / 840)', () {
    testWidgets('scheduled plan today', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_next_plan_scheduled',
        () => V3NextPlanWidget(
          data: V3NextPlanWidgetData(
            now: _kEveningNow,
            nextPlan: V3PlanItem(
              id: 'p1',
              title: 'Call with Amma',
              startTime: DateTime(2026, 10, 21, 19, 0),
              endTime: DateTime(2026, 10, 21, 19, 30),
              people: const <V3AvatarPerson>[_kPriya, _kRohan],
            ),
          ),
        ),
        height: 210,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('quiet no-plan-today state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_next_plan_empty',
        () => V3NextPlanWidget(
          data: V3NextPlanWidgetData(now: _kEveningNow),
        ),
        height: 120,
        clock: kHomeEveningClock,
      );
    });
  });

  group('V3.1c — To-do widget goldens (320 / 411 / 840)', () {
    testWidgets('open items state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_todo_open',
        () => const V3TodoWidget(
          data: V3TodoWidgetData(
            openCount: 2,
            items: <V3TodoItemEntry>[
              V3TodoItemEntry(
                id: 't1',
                title: 'Dishwasher tablets',
                listId: 'l1',
                listName: 'General',
                people: <V3AvatarPerson>[_kRohan],
              ),
              V3TodoItemEntry(
                id: 't2',
                title: 'Gas cylinder',
                listId: 'l1',
                listName: 'General',
                people: <V3AvatarPerson>[_kPriya],
              ),
            ],
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('all done state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_todo_all_done',
        () => const V3TodoWidget(
          data: V3TodoWidgetData(
            openCount: 0,
            items: <V3TodoItemEntry>[],
          ),
        ),
        height: 150,
        clock: kHomeEveningClock,
      );
    });
  });

  group('V3.1d — Habit widget & Show the streak for sheet goldens (320 / 411 / 840)', () {
    const readOption = V3HabitOptionItem(
      id: 'h_read',
      name: 'Read before bed',
      streak: 17,
      isDoneToday: false,
      isDueToday: true,
    );
    const walkOption = V3HabitOptionItem(
      id: 'h_walk',
      name: 'Morning walk',
      streak: 23,
      isDoneToday: true,
      isDueToday: true,
    );
    const gymOption = V3HabitOptionItem(
      id: 'h_gym',
      name: 'Gym',
      streak: 6,
      isDoneToday: false,
      isDueToday: true,
      isWeekly: true,
      targetPerWeek: 3,
      frequencyLabel: '3 a week',
    );
    const allOptions = <V3HabitOptionItem>[walkOption, readOption, gymOption];

    const midWeekDots = <V3WeekDotState>[
      V3WeekDotState.ticked,
      V3WeekDotState.ticked,
      V3WeekDotState.today,
      V3WeekDotState.empty,
      V3WeekDotState.empty,
      V3WeekDotState.empty,
      V3WeekDotState.empty,
    ];

    testWidgets('to do state (grey flame, 5h 30m left)', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_habit_todo',
        () => _halfColumnSlot(
          V3HabitWidget(
            data: V3HabitWidgetData(
              now: _kEveningNow,
              habits: allOptions,
              selectedHabit: readOption,
              weekStates: midWeekDots,
            ),
          ),
        ),
        height: 430,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('running out state (< 3h left, burnt arc)', (tester) async {
      final lateNight = DateTime(2026, 10, 21, 22, 30);
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_habit_urgent',
        () => _halfColumnSlot(
          V3HabitWidget(
            data: V3HabitWidgetData(
              now: lateNight,
              habits: allOptions,
              selectedHabit: readOption,
              weekStates: midWeekDots,
            ),
          ),
        ),
        height: 430,
        clock: Clock.fixed(lateNight),
      );
    });

    testWidgets('done for today state (lit burnt flame, DAY 18)', (tester) async {
      const doneRead = V3HabitOptionItem(
        id: 'h_read',
        name: 'Read before bed',
        streak: 18,
        isDoneToday: true,
        isDueToday: true,
      );
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_habit_done',
        () => _halfColumnSlot(
          V3HabitWidget(
            data: V3HabitWidgetData(
              now: _kEveningNow,
              habits: const <V3HabitOptionItem>[walkOption, doneRead, gymOption],
              selectedHabit: doneRead,
              weekStates: const <V3WeekDotState>[
                V3WeekDotState.ticked,
                V3WeekDotState.ticked,
                V3WeekDotState.ticked,
                V3WeekDotState.empty,
                V3WeekDotState.empty,
                V3WeekDotState.empty,
                V3WeekDotState.empty,
              ],
            ),
          ),
        ),
        height: 430,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('empty no-habits state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_habit_empty',
        () => _halfColumnSlot(
          V3HabitWidget(
            data: V3HabitWidgetData(now: _kEveningNow),
          ),
        ),
        height: 430,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('Show the streak for sheet', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_habit_streak_sheet',
        () => V3Sheet(
          capsLabel: 'SHOW THE STREAK FOR',
          onDismiss: () {},
          child: V3HabitStreakSheet(
            habits: allOptions,
            selectedHabitId: 'h_read',
            onSelectHabit: (_) {},
          ),
        ),
        height: 360,
        clock: kHomeEveningClock,
      );
    });
  });

  group('V3.1d — Loan-free widget goldens (320 / 411 / 840)', () {
    testWidgets('active EMIs burnt card state', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_loan_free',
        () => _halfColumnSlot(
          V3LoanFreeWidget(
            data: V3LoanFreeWidgetData(
              remainingAmount: 2330000,
              totalAmount: 4390000,
              lastInstalmentMonth: DateTime(2029, 8, 1),
              candleCounts: const <num>[
                48,
                44,
                40,
                34,
                28,
                22,
                16,
                11,
                8,
                5,
                3,
                1,
              ],
              paidCandleCount: 3,
            ),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });
  });

  group('V3.1d — Photo widget goldens (320 / 411 / 840)', () {
    testWidgets('empty white card state (486:11275)', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_photo_empty',
        () => _halfColumnSlot(
          const V3PhotoWidget(
            state: V3HomePhotoState(),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('filled B&W photo state', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_photo_filled',
        () => _halfColumnSlot(
          V3PhotoWidget(
            state: V3HomePhotoState(imageOverride: couplePhoto),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('V3.12b carousel of 3 photos, no dots', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_photo_carousel',
        () => _halfColumnSlot(
          V3PhotoWidget(state: fixedHomePhotos(3, image: couplePhoto)),
        ),
        height: 260,
        widths: const [Size(393, 260), CoveWidth.cover],
        clock: kHomeEveningClock,
      );
    });

    testWidgets('edit mode Replace and Remove overlay state', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_photo_editing',
        () => _halfColumnSlot(
          V3PhotoWidget(
            state: V3HomePhotoState(imageOverride: couplePhoto),
            isEditing: true,
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });
  });

  group('V3.1d — Full Home page goldens (320 / 411 / 840, 1x + 2x)', () {
    testWidgets('populated household fixture', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_populated',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        overrides: buildPopulatedHomeOverrides(couplePhoto: couplePhoto),
        clock: kHomeEveningClock,
      );
    });

    testWidgets('V3.12q Home header: two photos, the ring outside (393)', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      Future<ImageProvider> portrait(String tag, Color bg, Color fg) async {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawRect(const Rect.fromLTWH(0, 0, 64, 64), Paint()..color = bg);
        canvas.drawCircle(const Offset(32, 23), 11, Paint()..color = fg);
        canvas.drawOval(const Rect.fromLTWH(12, 39, 40, 30), Paint()..color = fg);
        final picture = recorder.endRecording();
        final image = await tester.runAsync(() => picture.toImage(64, 64));
        picture.dispose();
        return _DeterministicCoupleImage(image!, tag);
      }

      final saba = await portrait('saba', V3Colors.graphite, V3Colors.paper);
      final ancy = await portrait('ancy', V3Colors.ghost, V3Colors.ink);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_header_avatars',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        widths: const <Size>[Size(393, 852)],
        textScales: const [1.0],
        overrides: [
          ...buildPopulatedHomeOverrides(couplePhoto: couplePhoto),
          v3HomeHeaderProvider.overrideWithValue(
            V3HomeHeaderData(
              viewer: V3AvatarPerson(name: 'Saba', imageProvider: saba),
              partner: V3AvatarPerson(name: 'Ancy', imageProvider: ancy),
            ),
          ),
        ],
        clock: kHomeEveningClock,
      );
    });

    testWidgets('V3.10d Home with a shared photo (393 and 320)', (tester) async {
      final shared = await createSharedHomePhotoFixture(tester);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_shared_photo',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        widths: const [Size(393, 852), CoveWidth.cover],
        textScales: const [1.0],
        overrides: buildPopulatedHomeOverrides(couplePhoto: shared),
        clock: kHomeEveningClock,
      );
    });

    // V3.11i: a phone photo moved up so the heads show, at 393 and 320. The
    // tile Home draws is the shape the adjust screen uses.
    testWidgets('V3.11i Home with a moved photo (393 and 320)', (tester) async {
      final tall = await _createHeadsPhotoFixture(tester, 750, 1000, 'heads_tall_v3_11i');
      final drawn = <String, Size>{};
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_photo_moved',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        widths: const [Size(393, 852), CoveWidth.cover],
        textScales: const [1.0],
        overrides: buildPopulatedHomeOverrides(couplePhoto: tall, photoFocus: const HomePhotoFocus(0.5, 0.2)),
        clock: kHomeEveningClock,
        onCapture: (tester, path, size, scale) async {
          final card = tester.getSize(find.byKey(V3PhotoWidget.cardKey));
          expect(V3PhotoWidget.lastTileSize, card, reason: 'Home records the tile it draws');
          final image = tester.widget<Image>(
            find.descendant(of: find.byKey(V3PhotoWidget.cardKey), matching: find.byType(Image)),
          );
          expect((image.alignment as Alignment).y, lessThan(0), reason: 'moved up');
          drawn['${size.width.toInt()}'] = card;
          await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
        },
      );
      // V3.13e: the Habits caps label (NO-FRAME) makes the tall tile 14 taller,
      // so at 393 its two companions each grow 7 (was 163); 320 is unchanged.
      expect(drawn['393'], const Size(170.5, 170));
      expect(drawn['320'], const Size(134, 163));
    });

    // V3.11e: Home with one photo is `v3_home_shared_photo` above.
    // V3.12b: the carousel draws no dots at 1, 3 or 12 photos.
    testWidgets('V3.11e Home with 3 photos: the carousel (393 and 320)', (tester) async {
      final shared = await createSharedHomePhotoFixture(tester);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_photos_3',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        widths: const [Size(393, 852), CoveWidth.cover],
        textScales: const [1.0],
        overrides: buildPopulatedHomeOverrides(couplePhoto: shared, photoCount: 3),
        clock: kHomeEveningClock,
        onCapture: _capturePhotoInView,
      );
    });

    testWidgets('V3.12b Home with 12 photos: the carousel, no dots (393 and 320)', (tester) async {
      final shared = await createSharedHomePhotoFixture(tester);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_photos_12',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        widths: const [Size(393, 852), CoveWidth.cover],
        textScales: const [1.0],
        overrides: buildPopulatedHomeOverrides(couplePhoto: shared, photoCount: 12),
        clock: kHomeEveningClock,
        onCapture: _capturePhotoInView,
      );
    });

    testWidgets('empty Day-one home fixture', (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_empty',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        overrides: _buildEmptyHomeOverrides(),
        clock: kHomeEveningClock,
      );
    });
  });

  group('V3.1e — Edit Home, Add a widget & non-drag sheet goldens (320 / 411 / 840)', () {
    testWidgets('Edit Home full screen (1x + 2x)', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_edit',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        overrides: <Override>[
          ...buildPopulatedHomeOverrides(couplePhoto: couplePhoto),
          v3HomeEditingProvider.overrideWith(
            () => _GoldenHomeEditingNotifier(true),
          ),
        ],
        clock: kHomeEveningClock,
      );
    });

    testWidgets('Add a widget sheet with live previews', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      final sheetData = _addWidgetSheetData(
        couplePhoto,
        const V3SpentWidgetData(spent: 38400, budget: 50000),
      );

      await v3AtomGoldenMatrix(
        tester,
        'v3_home_add_widget_sheet',
        () => V3Sheet(
          onDismiss: () {},
          child: V3AddWidgetSheet(
            data: sheetData,
            addableKinds: const <HomeWidgetKind>[
              HomeWidgetKind.habit,
              HomeWidgetKind.photo,
              HomeWidgetKind.loanFree,
            ],
            onAddWidget: (_) {},
          ),
        ),
        height: 620,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('WCAG 2.5.7 non-drag widget actions sheet', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_edit_actions_sheet',
        () => V3Sheet(
          capsLabel: 'EDIT HOME',
          title: 'Bills',
          onDismiss: () {},
          child: V3EditWidgetActionsSheet(
            widgetTitle: 'Bills',
            canMoveEarlier: true,
            canMoveLater: true,
            onMoveEarlier: () {},
            onMoveLater: () {},
            onRemove: () {},
          ),
        ),
        height: 360,
        clock: kHomeEveningClock,
      );
    });
  });

  group('V3.1f — State cards, empty states & 5-state Home goldens (320 / 411 / 840)', () {
    final missedNow = DateTime(2026, 10, 26, 9, 40);
    final missedClock = Clock.fixed(missedNow);
    final overNow = DateTime(2026, 10, 30, 8, 10);
    final overClock = Clock.fixed(overNow);
    final monthEndNow = DateTime(2026, 11, 1, 10, 20);
    final monthEndClock = Clock.fixed(monthEndNow);

    final weddingEmiSlipped = _emi(
      id: 'emi_wedding',
      name: 'Wedding loan',
      amount: 25201,
      nextDue: DateTime(2026, 10, 25),
      totalInstallments: 60,
      paidInstallments: 26,
    );

    testWidgets('missed-payment card — single slipped EMI (486:11689)', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_missed_payment_card',
        () => V3MissedPaymentCard(
          data: V3MissedPaymentCardData(
            oldestCommitment: weddingEmiSlipped,
            dueDate: DateTime(2026, 10, 25),
            totalCount: 1,
          ),
        ),
        height: 300,
        clock: missedClock,
      );
    });

    testWidgets('missed-payment card — multiple slipped items (oldest + count)', (tester) async {
      final oldestBill = _bill(
        id: 'b_car',
        name: 'Car insurance',
        amount: 3600,
        due: DateTime(2026, 10, 20),
      );
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_missed_payment_multiple',
        () => V3MissedPaymentCard(
          data: V3MissedPaymentCardData(
            oldestCommitment: oldestBill,
            dueDate: DateTime(2026, 10, 20),
            totalCount: 3,
          ),
        ),
        height: 300,
        clock: missedClock,
      );
    });

    testWidgets('Bills nothing-due state (future-only commitment)', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_bills_nothing_due',
        () => _halfColumnSlot(
          V3BillsWidget(
            data: V3BillsWidgetData(
              state: V3BillsState.nothingDue,
              monthName: 'October',
              dueDate: DateTime(2027, 3, 15),
            ),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('Spent day-one state (empty track, ₹0, no budget pill)', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_spent_day_one',
        () => _halfColumnSlot(
          const V3SpentWidget(
            data: V3SpentWidgetData(spent: 0),
          ),
        ),
        height: 260,
        clock: kHomeEveningClock,
      );
    });

    testWidgets('Full Home — Missed a payment state (486:11689, 1x + 2x)', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_missed_payment',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        overrides: buildPopulatedHomeOverrides(
          couplePhoto: couplePhoto,
          expenses: <LocalExpense>[
            LocalExpense(
              id: 'exp_oct',
              homeId: 'home_golden',
              title: 'October spends',
              amount: 48000,
              currency: 'INR',
              paidBy: 'user_priya',
              splitRatio: 0.5,
              isTransfer: false,
              expenseDate: DateTime(2026, 10, 24),
              createdAt: DateTime(2026, 10, 24),
            ),
          ],
          subscriptions: <LocalSubscription>[
            _bill(
              id: 'sub_rent',
              name: 'House rent & utilities',
              amount: 146000,
              due: DateTime(2026, 11, 2),
            ),
            weddingEmiSlipped,
            _emi(
              id: 'emi_car',
              name: 'Car loan',
              amount: 23000,
              nextDue: DateTime(2026, 11, 10),
              totalInstallments: 47,
              paidInstallments: 27,
            ),
          ],
          calendarEvents: <LocalCalendarEvent>[
            LocalCalendarEvent(
              id: 'ev_missed_day',
              homeId: 'home_golden',
              title: 'Call with Amma',
              startTime: DateTime(2026, 10, 26, 10, 10),
              endTime: DateTime(2026, 10, 26, 10, 40),
              isAllDay: false,
              owner: 'both',
              createdBy: 'user_priya',
              createdAt: missedNow,
            ),
          ],
        ),
        clock: missedClock,
      );
    });

    testWidgets('Full Home — Over budget state (1x + 2x)', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_over_budget',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        overrides: _overBudgetHomeOverrides(couplePhoto),
        clock: overClock,
      );
    });

    testWidgets('Full Home — Month end / Payday state (486:11744, 1x + 2x)', (tester) async {
      final couplePhoto = await _createCouplePhotoFixture(tester);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_month_end',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        overrides: buildPopulatedHomeOverrides(
          couplePhoto: couplePhoto,
          expenses: <LocalExpense>[
            LocalExpense(
              id: 'exp_oct_month_end',
              homeId: 'home_golden',
              title: 'October spends',
              amount: 52340,
              currency: 'INR',
              paidBy: 'user_priya',
              splitRatio: 0.5,
              isTransfer: false,
              expenseDate: DateTime(2026, 10, 29),
              createdAt: DateTime(2026, 10, 29),
            ),
          ],
          subscriptions: <LocalSubscription>[
            _bill(
              id: 'sub_rent',
              name: 'Rent',
              amount: 146000,
              due: DateTime(2026, 11, 2),
            ),
            _emi(
              id: 'emi_wedding',
              name: 'Wedding loan',
              amount: 55000,
              nextDue: DateTime(2026, 11, 5),
              totalInstallments: 60,
              paidInstallments: 26,
            ),
            _emi(
              id: 'emi_car',
              name: 'Car loan',
              amount: 23000,
              nextDue: DateTime(2026, 11, 10),
              totalInstallments: 47,
              paidInstallments: 27,
            ),
          ],
          calendarEvents: <LocalCalendarEvent>[
            LocalCalendarEvent(
              id: 'ev_payday',
              homeId: 'home_golden',
              title: 'Call with Amma',
              startTime: DateTime(2026, 11, 1, 10, 50),
              endTime: DateTime(2026, 11, 1, 11, 20),
              isAllDay: false,
              owner: 'both',
              createdBy: 'user_priya',
              createdAt: monthEndNow,
            ),
          ],
        ),
        clock: monthEndClock,
      );
    });
  });
}

/// V3.11e: the Home photos gallery (NO-FRAME) at 393 and 320.
void _galleryGoldens() {
  // V3.11i: the adjust screen (NO-FRAME) with a tall and a wide photo, and
  // the gallery with moved thumbnails.
  group('V3.11i — adjust a Home photo (393 / 320)', () {
    for (final (name, w, h, focus) in [
      ('tall', 750, 1000, const HomePhotoFocus(0.5, 0.2)),
      ('wide', 1000, 600, const HomePhotoFocus(0.85, 0.5)),
    ]) {
      testWidgets('adjust screen, $name photo', (tester) async {
        V3PhotoWidget.lastTileSize = null;
        final photo = await _createHeadsPhotoFixture(tester, w, h, 'heads_${name}_v3_11i');
        await v3ScreenGoldenMatrix(
          tester,
          'v3_home_photo_adjust_$name',
          const V3HomePhotoAdjustPage(photoId: 'p0'),
          widths: const [Size(393, 852), CoveWidth.cover],
          textScales: const [1.0],
          overrides: [fixedHomePhotosOverride(_movedPhotos(1, photo, focus))],
          clock: kHomeEveningClock,
        );
      });
    }

    testWidgets('gallery with moved thumbnails', (tester) async {
      final photo = await _createHeadsPhotoFixture(tester, 750, 1000, 'heads_tall_v3_11i');
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_photos_gallery_moved',
        const V3HomePhotosPage(),
        widths: const [Size(393, 852), CoveWidth.cover],
        textScales: const [1.0],
        overrides: [fixedHomePhotosOverride(_movedPhotos(4, photo, const HomePhotoFocus(0.5, 0.2)))],
        clock: kHomeEveningClock,
      );
    });
  });

  group('V3.11e — Home photos gallery (393 / 320)', () {
    for (final (name, n, arriving) in [
      ('empty', 0, 0),
      ('six', 6, 0),
      ('limit', 12, 0),
      ('arriving', 4, 1),
    ]) {
      testWidgets('gallery $name', (tester) async {
        final shared = await createSharedHomePhotoFixture(tester);
        await v3ScreenGoldenMatrix(
          tester,
          'v3_home_photos_gallery_$name',
          const V3HomePhotosPage(),
          widths: const [Size(393, 852), CoveWidth.cover],
          textScales: const [1.0],
          overrides: [fixedHomePhotosOverride(fixedHomePhotos(n, image: shared, arriving: arriving))],
          clock: kHomeEveningClock,
        );
      });
    }
  });
}
