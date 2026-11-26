import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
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
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:integration_test/integration_test.dart';

class _ProfileAuthNotifier extends Notifier<AsyncValue<CoveUser?>>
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

class _ProfileActiveHomeNotifier extends Notifier<String?>
    implements ActiveHomeNotifier {
  @override
  String? build() => 'home_profile';
  @override
  void setActiveHome(String homeId) => state = homeId;
}

class _ProfileHasPartnerNotifier extends ActiveHomePartnerNotifier {
  @override
  bool build() => true;
}

class _ProfileUserProfileNotifier extends UserProfileNotifier {
  @override
  UserProfileState build() =>
      const UserProfileState(displayName: 'Priya', email: 'priya@cove.test');
}

class _ProfilePartnerProfileNotifier extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() =>
      const PartnerProfileState(displayName: 'Rohan', userId: 'user_rohan');
}

class _ProfileMonthlyBudgetNotifier extends MonthlyBudgetNotifier {
  @override
  double? build() => 50000.0;
}

class _ProfileHomePhotoNotifier extends V3HomePhotoNotifier {
  final V3HomePhotoState initial;
  _ProfileHomePhotoNotifier(this.initial);

  @override
  V3HomePhotoState build() => initial;
}

class _ProfileReminderNotifier extends ReminderNotifier {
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

class _ProfileCoupleImage extends ImageProvider<_ProfileCoupleImage> {
  final ui.Image image;
  const _ProfileCoupleImage(this.image);

  @override
  Future<_ProfileCoupleImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_ProfileCoupleImage>(this);

  @override
  ImageStreamCompleter loadImage(
    _ProfileCoupleImage key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
    );
  }

  @override
  bool operator ==(Object other) => other is _ProfileCoupleImage;

  @override
  int get hashCode => 23;
}

Future<ImageProvider> _buildCouplePhoto() async {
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
  final img = await pic.toImage(240, 240);
  pic.dispose();
  return _ProfileCoupleImage(img);
}

final DateTime _kNow = DateTime(2026, 10, 26, 18, 30);

List<Override> _buildOverrides(ImageProvider photo) {
  final home = LocalHome(
    id: 'home_profile',
    name: 'Our Cove',
    createdAt: DateTime(2026, 1, 1),
    createdBy: 'user_priya',
    currency: 'INR',
  );
  final readHabit = LocalHabit(
    id: 'hab_read',
    homeId: 'home_profile',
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
      homeId: 'home_profile',
      habitId: 'hab_read',
      memberId: 'user_priya',
      checkinDate: HabitStreakCalculator.formatDate(day),
      createdAt: day,
    );
  });
  final list = LocalList(
    id: 'list_1',
    homeId: 'home_profile',
    name: 'General',
    isArchived: false,
    createdAt: _kNow,
    createdBy: 'user_priya',
  );
  final items = <LocalListItem>[
    LocalListItem(
      id: 'item_1',
      homeId: 'home_profile',
      listId: 'list_1',
      title: 'Dishwasher tablets',
      isCompleted: false,
      owner: 'user_rohan',
      createdAt: _kNow,
      createdBy: 'user_rohan',
    ),
    LocalListItem(
      id: 'item_2',
      homeId: 'home_profile',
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
    checkinRemindersProvider.overrideWith(_ProfileReminderNotifier.new),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    authProvider.overrideWith(_ProfileAuthNotifier.new),
    activeHomeIdProvider.overrideWith(_ProfileActiveHomeNotifier.new),
    activeHomeHasPartnerProvider.overrideWith(_ProfileHasPartnerNotifier.new),
    userProfileProvider.overrideWith(_ProfileUserProfileNotifier.new),
    partnerProfileProvider.overrideWith(_ProfilePartnerProfileNotifier.new),
    monthlyBudgetProvider.overrideWith(_ProfileMonthlyBudgetNotifier.new),
    v3HomePhotoProvider.overrideWith(
      () => _ProfileHomePhotoNotifier(V3HomePhotoState(imageOverride: photo)),
    ),
    activeHomeExpensesProvider.overrideWith(
      (ref) => Stream.value(<LocalExpense>[
        LocalExpense(
          id: 'exp_1',
          homeId: 'home_profile',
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
          homeId: 'home_profile',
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
          homeId: 'home_profile',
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
          homeId: 'home_profile',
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

Map<String, dynamic> _summarizeFrameTimings(List<FrameTiming> timings) {
  if (timings.isEmpty) {
    return <String, dynamic>{
      'frames': 0,
      'build_p50_ms': 0.0,
      'build_p90_ms': 0.0,
      'build_worst_ms': 0.0,
      'raster_p50_ms': 0.0,
      'raster_p90_ms': 0.0,
      'raster_worst_ms': 0.0,
      'total_p50_ms': 0.0,
      'total_p90_ms': 0.0,
      'total_worst_ms': 0.0,
    };
  }
  final buildMs = timings
      .map((t) => t.buildDuration.inMicroseconds / 1000.0)
      .toList()
    ..sort();
  final rasterMs = timings
      .map((t) => t.rasterDuration.inMicroseconds / 1000.0)
      .toList()
    ..sort();
  final totalMs = timings
      .map((t) => t.totalSpan.inMicroseconds / 1000.0)
      .toList()
    ..sort();

  double pct(List<double> sorted, double p) {
    final idx = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
    return double.parse(sorted[idx].toStringAsFixed(2));
  }

  return <String, dynamic>{
    'frames': timings.length,
    'build_p50_ms': pct(buildMs, 0.50),
    'build_p90_ms': pct(buildMs, 0.90),
    'build_worst_ms': double.parse(buildMs.last.toStringAsFixed(2)),
    'raster_p50_ms': pct(rasterMs, 0.50),
    'raster_p90_ms': pct(rasterMs, 0.90),
    'raster_worst_ms': double.parse(rasterMs.last.toStringAsFixed(2)),
    'total_p50_ms': pct(totalMs, 0.50),
    'total_p90_ms': pct(totalMs, 0.90),
    'total_worst_ms': double.parse(totalMs.last.toStringAsFixed(2)),
  };
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'V3.1g profile FrameTiming benchmark: Home scroll and V3Nav indicator animation (< 16ms)',
    (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      await V3Icons.precacheAll();
      final photo = await _buildCouplePhoto();
      final selectedPlace = ValueNotifier<V3NavPlace>(V3NavPlace.home);
      addTearDown(selectedPlace.dispose);

      await withClock(Clock.fixed(_kNow), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: _buildOverrides(photo),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: CoveTheme.lightTheme,
              home: Center(
                child: SizedBox(
                  width: 411,
                  height: 760,
                  child: ValueListenableBuilder<V3NavPlace>(
                    valueListenable: selectedPlace,
                    builder: (context, active, _) {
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
                                  selected: active,
                                  onSelect: (p) => selectedPlace.value = p,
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

        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byKey(V3Home.pageKey),
            matching: find.byType(Scrollable),
          ),
        );
        final pos = scrollable.position;
        final maxExtent = pos.maxScrollExtent;

        // Warmup scroll + nav indicator glide before attaching FrameTiming callback.
        unawaited(
          pos.animateTo(
            maxExtent,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
          ),
        );
        await tester.pumpAndSettle();
        unawaited(
          pos.animateTo(
            0.0,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
          ),
        );
        await tester.pumpAndSettle();
        selectedPlace.value = V3NavPlace.money;
        await tester.pumpAndSettle();
        selectedPlace.value = V3NavPlace.home;
        await tester.pumpAndSettle();
        await Future<void>.delayed(const Duration(milliseconds: 250));

        // 1. Measure Home scrolling (3 full round-trips).
        final scrollTimings = <FrameTiming>[];
        void onScrollTimings(List<FrameTiming> list) =>
            scrollTimings.addAll(list);
        SchedulerBinding.instance.addTimingsCallback(onScrollTimings);

        await binding.traceAction(() async {
          for (var pass = 0; pass < 3; pass++) {
            unawaited(
              pos.animateTo(
                maxExtent,
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeInOut,
              ),
            );
            await tester.pumpAndSettle();
            unawaited(
              pos.animateTo(
                0.0,
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeInOut,
              ),
            );
            await tester.pumpAndSettle();
          }
        }, reportKey: 'v3_home_scroll');

        await Future<void>.delayed(const Duration(milliseconds: 250));
        SchedulerBinding.instance.removeTimingsCallback(onScrollTimings);

        // 2. Measure V3Nav 450ms indicator glide across all 4 places (2 cycles).
        final navTimings = <FrameTiming>[];
        void onNavTimings(List<FrameTiming> list) => navTimings.addAll(list);
        SchedulerBinding.instance.addTimingsCallback(onNavTimings);

        await binding.traceAction(() async {
          for (var cycle = 0; cycle < 2; cycle++) {
            for (final place in <V3NavPlace>[
              V3NavPlace.money,
              V3NavPlace.time,
              V3NavPlace.more,
              V3NavPlace.home,
            ]) {
              selectedPlace.value = place;
              await tester.pumpAndSettle();
            }
          }
        }, reportKey: 'v3_nav_indicator');

        await Future<void>.delayed(const Duration(milliseconds: 250));
        SchedulerBinding.instance.removeTimingsCallback(onNavTimings);

        final scrollSummary = _summarizeFrameTimings(scrollTimings);
        final navSummary = _summarizeFrameTimings(navTimings);
        final report = <String, dynamic>{
          'home_scroll': scrollSummary,
          'nav_indicator': navSummary,
        };
        (binding.reportData ??= <String, dynamic>{})[
          'v3_home_profile_timings'
        ] = report;
        // ignore: avoid_print
        print('V3_HOME_PROFILE_TIMINGS:${jsonEncode(report)}');

        expect(scrollSummary['frames'] as int, greaterThan(20));
        expect(navSummary['frames'] as int, greaterThan(20));
        expect(scrollSummary['build_worst_ms'] as double, lessThan(16.0));
        expect(scrollSummary['raster_worst_ms'] as double, lessThan(16.0));
        expect(navSummary['build_worst_ms'] as double, lessThan(16.0));
        expect(navSummary['raster_worst_ms'] as double, lessThan(16.0));
      });
    },
  );
}
