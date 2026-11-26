import 'dart:convert' show jsonEncode;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/habits/habit_streak_calculator.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

class _PerfAuthNotifier extends Notifier<AsyncValue<CoveUser?>>
    implements AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData(
        CoveUser(
          id: 'user_priya',
          email: 'priya@cove.test',
          displayName: 'Priya',
        ),
      );
  @override
  Future<void> signInWithGoogle() async {}
  @override
  void signInWithDemoUser([String name = 'Priya', String email = 'a@b.c']) {}
  @override
  Future<void> signOut() async {}
}

class _PerfActiveHomeNotifier extends Notifier<String?>
    implements ActiveHomeNotifier {
  @override
  String? build() => 'home_perf';
  @override
  void setActiveHome(String homeId) => state = homeId;
}

class _PerfHasPartnerNotifier extends ActiveHomePartnerNotifier {
  @override
  bool build() => true;
}

class _PerfUserProfileNotifier extends UserProfileNotifier {
  @override
  UserProfileState build() =>
      const UserProfileState(displayName: 'Priya', email: 'priya@cove.test');
}

class _PerfPartnerProfileNotifier extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() =>
      const PartnerProfileState(displayName: 'Rohan', userId: 'user_rohan');
}

class _PerfMonthlyBudgetNotifier extends MonthlyBudgetNotifier {
  @override
  double? build() => 50000.0;
}

class _PerfHomePhotoNotifier extends V3HomePhotoNotifier {
  final V3HomePhotoState initial;
  _PerfHomePhotoNotifier(this.initial);

  @override
  V3HomePhotoState build() => initial;
}

class _PerfReminderNotifier extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _StubAppDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;
  @override
  Future<void> close() async {}
}

class _PerfCoupleImage extends ImageProvider<_PerfCoupleImage> {
  final ui.Image image;
  const _PerfCoupleImage(this.image);

  @override
  Future<_PerfCoupleImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_PerfCoupleImage>(this);

  @override
  ImageStreamCompleter loadImage(
    _PerfCoupleImage key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
    );
  }

  @override
  bool operator ==(Object other) => other is _PerfCoupleImage;

  @override
  int get hashCode => 17;
}

Future<ImageProvider> _buildPhoto(WidgetTester tester) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 240, 240),
    Paint()..color = const Color(0xFF8C928B),
  );
  canvas.drawCircle(
    const Offset(120, 110),
    48,
    Paint()..color = const Color(0xFFE6E6E2),
  );
  final pic = recorder.endRecording();
  final img = await tester.runAsync(() => pic.toImage(240, 240));
  pic.dispose();
  return _PerfCoupleImage(img!);
}

final DateTime _kNow = DateTime(2026, 10, 26, 18, 30);

List<Override> _buildPerfOverrides(ImageProvider photo) {
  final home = LocalHome(
    id: 'home_perf',
    name: 'Our Cove',
    createdAt: DateTime(2026, 1, 1),
    createdBy: 'user_priya',
    currency: 'INR',
  );
  final readHabit = LocalHabit(
    id: 'hab_read',
    homeId: 'home_perf',
    name: 'Read before bed',
    cadence: 'daily',
    targetDaysPerWeek: 7,
    isArchived: false,
    createdBy: 'user_priya',
    createdAt: DateTime(2026, 1, 1),
  );
  final checkins = List<LocalHabitCheckin>.generate(17, (i) {
    final day = DateTime(2026, 10, 25 - i);
    return LocalHabitCheckin(
      id: 'chk_$i',
      homeId: 'home_perf',
      habitId: 'hab_read',
      memberId: 'user_priya',
      checkinDate: HabitStreakCalculator.formatDate(day),
      createdAt: day,
    );
  });
  final list = LocalList(
    id: 'list_1',
    homeId: 'home_perf',
    name: 'General',
    isArchived: false,
    createdAt: _kNow,
    createdBy: 'user_priya',
  );
  final items = <LocalListItem>[
    LocalListItem(
      id: 'item_1',
      homeId: 'home_perf',
      listId: 'list_1',
      title: 'Dishwasher tablets',
      isCompleted: false,
      owner: 'user_rohan',
      createdAt: _kNow,
      createdBy: 'user_rohan',
    ),
    LocalListItem(
      id: 'item_2',
      homeId: 'home_perf',
      listId: 'list_1',
      title: 'Gas cylinder',
      isCompleted: false,
      owner: 'user_priya',
      createdAt: _kNow,
      createdBy: 'user_priya',
    ),
  ];

  return <Override>[
    appDatabaseProvider.overrideWithValue(_StubAppDatabase()),
    activeHomeProvider.overrideWith((ref) => Stream.value(home)),
    checkinRemindersProvider.overrideWith(_PerfReminderNotifier.new),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    authProvider.overrideWith(_PerfAuthNotifier.new),
    activeHomeIdProvider.overrideWith(_PerfActiveHomeNotifier.new),
    activeHomeHasPartnerProvider.overrideWith(_PerfHasPartnerNotifier.new),
    userProfileProvider.overrideWith(_PerfUserProfileNotifier.new),
    partnerProfileProvider.overrideWith(_PerfPartnerProfileNotifier.new),
    monthlyBudgetProvider.overrideWith(_PerfMonthlyBudgetNotifier.new),
    v3HomePhotoProvider.overrideWith(
      () => _PerfHomePhotoNotifier(V3HomePhotoState(imageOverride: photo)),
    ),
    activeHomeExpensesProvider.overrideWith(
      (ref) => Stream.value(<LocalExpense>[
        LocalExpense(
          id: 'exp_1',
          homeId: 'home_perf',
          title: 'Monthly groceries',
          amount: 38400,
          currency: 'INR',
          paidBy: 'user_priya',
          splitRatio: 0.5,
          isTransfer: false,
          expenseDate: _kNow,
          createdAt: _kNow,
        ),
      ]),
    ),
    activeHomeSubscriptionsProvider.overrideWith(
      (ref) => Stream.value(<LocalSubscription>[
        LocalSubscription(
          id: 'sub_car',
          homeId: 'home_perf',
          name: 'Car insurance',
          amount: 3600,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 10, 28),
          category: 'Utilities',
          isActive: true,
          isPrivate: false,
          createdBy: 'user_priya',
          createdAt: DateTime(2026, 1, 1),
        ),
        LocalSubscription(
          id: 'emi_wedding',
          homeId: 'home_perf',
          name: 'Wedding loan',
          amount: 25201,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 10, 25),
          category: 'EMI',
          isActive: true,
          isPrivate: false,
          totalInstallments: 60,
          paidInstallments: 26,
          createdBy: 'user_priya',
          createdAt: DateTime(2026, 1, 1),
        ),
      ]),
    ),
    activeHomeCalendarEventsProvider.overrideWith(
      (ref) => Stream.value(<LocalCalendarEvent>[
        LocalCalendarEvent(
          id: 'ev_1',
          homeId: 'home_perf',
          title: 'Call with Amma',
          startTime: DateTime(2026, 10, 26, 19, 0),
          endTime: DateTime(2026, 10, 26, 19, 30),
          isAllDay: false,
          owner: 'both',
          createdBy: 'user_priya',
          createdAt: _kNow,
        ),
      ]),
    ),
    activeHomeRoutinesProvider.overrideWith(
      (ref) => Stream.value(const <Routine>[]),
    ),
    activeHomeAllRoutineEventsProvider.overrideWith(
      (ref) => Stream.value(const <RoutineEvent>[]),
    ),
    activeHomeHabitsProvider.overrideWith(
      (ref) => Stream.value(<LocalHabit>[readHabit]),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWith(
      (ref) => Stream.value(checkins),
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

Map<String, double> _stats(List<double> samples) {
  final sorted = List<double>.from(samples)..sort();
  double pct(double p) {
    final idx = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
    return double.parse(sorted[idx].toStringAsFixed(2));
  }

  return <String, double>{
    'p50_ms': pct(0.50),
    'p90_ms': pct(0.90),
    'worst_ms': double.parse(sorted.last.toStringAsFixed(2)),
  };
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  testWidgets(
    'V3.1g Home scroll and V3Nav indicator animation stay strictly under 16ms per frame',
    (tester) async {
      // Pixel 6 logical viewport: 411 x 914dp @ 2.625 DPR.
      tester.view
        ..physicalSize = const Size(411 * 2.625, 914 * 2.625)
        ..devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);

      final photo = await _buildPhoto(tester);
      final boundaryKey = GlobalKey();
      final selectedNotifier = ValueNotifier<V3NavPlace>(V3NavPlace.home);
      addTearDown(selectedNotifier.dispose);

      await withClock(Clock.fixed(_kNow), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: _buildPerfOverrides(photo),
            child: RepaintBoundary(
              key: boundaryKey,
              child: MediaQuery(
                data: const MediaQueryData(
                  size: CoveWidth.phone,
                  textScaler: TextScaler.linear(1.0),
                  disableAnimations: false,
                ),
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: buildV3GoldenTheme(),
                  home: ValueListenableBuilder<V3NavPlace>(
                    valueListenable: selectedNotifier,
                    builder: (context, selectedPlace, _) {
                      return Scaffold(
                        backgroundColor: V3Colors.bg,
                        body: Stack(
                          fit: StackFit.expand,
                          children: [
                            const Positioned.fill(child: V3Home()),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: RepaintBoundary(
                                child: V3Nav(
                                  selected: selectedPlace,
                                  onSelect: (p) => selectedNotifier.value = p,
                                  onAdd: () {},
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        Future<double> pumpAndMeasureFrame(Duration delta) async {
          final sw = Stopwatch()..start();
          await tester.pump(delta);
          final boundary = boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final layer = boundary.debugLayer! as OffsetLayer;
          final builder = ui.SceneBuilder();
          layer.addToScene(builder);
          final scene = builder.build();
          scene.dispose();
          sw.stop();
          return sw.elapsedMicroseconds / 1000.0;
        }

        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byKey(V3Home.pageKey),
            matching: find.byType(Scrollable),
          ),
        );
        final pos = scrollable.position;
        final maxExtent = pos.maxScrollExtent;
        expect(maxExtent, greaterThan(100.0));

        // 1. Warmup scroll + nav indicator glide to warm JIT & SquirclePathCache.
        const scrollSteps = 40;
        for (var i = 1; i <= scrollSteps; i++) {
          pos.jumpTo(maxExtent * (i / scrollSteps));
          await pumpAndMeasureFrame(const Duration(milliseconds: 16));
        }
        for (var i = scrollSteps - 1; i >= 0; i--) {
          pos.jumpTo(maxExtent * (i / scrollSteps));
          await pumpAndMeasureFrame(const Duration(milliseconds: 16));
        }
        for (final place in <V3NavPlace>[
          V3NavPlace.money,
          V3NavPlace.home,
        ]) {
          selectedNotifier.value = place;
          for (var f = 0; f < 30; f++) {
            await pumpAndMeasureFrame(const Duration(milliseconds: 16));
          }
        }

        // 2. Timed Home scroll benchmark (80 frames @ 16ms).
        final scrollFrames = <double>[];
        for (var i = 1; i <= scrollSteps; i++) {
          pos.jumpTo(maxExtent * (i / scrollSteps));
          scrollFrames.add(
            await pumpAndMeasureFrame(const Duration(milliseconds: 16)),
          );
        }
        for (var i = scrollSteps - 1; i >= 0; i--) {
          pos.jumpTo(maxExtent * (i / scrollSteps));
          scrollFrames.add(
            await pumpAndMeasureFrame(const Duration(milliseconds: 16)),
          );
        }

        // 3. Timed V3Nav 450ms indicator glide across all 4 places (120 frames).
        final navFrames = <double>[];
        for (final place in <V3NavPlace>[
          V3NavPlace.money,
          V3NavPlace.time,
          V3NavPlace.more,
          V3NavPlace.home,
        ]) {
          selectedNotifier.value = place;
          for (var f = 0; f < 30; f++) {
            navFrames.add(
              await pumpAndMeasureFrame(const Duration(milliseconds: 16)),
            );
          }
        }

        final scrollStats = _stats(scrollFrames);
        final navStats = _stats(navFrames);
        final report = <String, Object>{
          'home_scroll_80f': scrollStats,
          'nav_indicator_120f': navStats,
        };
        // ignore: avoid_print
        print('V3_HOME_PERF_SUMMARY:${jsonEncode(report)}');

        expect(scrollStats['worst_ms']!, lessThan(16.0));
        expect(navStats['worst_ms']!, lessThan(16.0));
      });
    },
  );
}
