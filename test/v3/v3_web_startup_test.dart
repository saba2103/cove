// V3.21m: the web build opens. The browser paths cannot run on the VM, so
// each web guard is checked through its override, and web/index.html is read
// as text.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:cove/core/utils/isolate_ports.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/widgets/cove_widget_tick_service.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/v3/launch/web_startup.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => CoveIsolatePorts.debugSupportedOverride = null);

  group('v3 shell flag default', () {
    test('on for web, off for the phone release, on in debug', () {
      expect(
        V3ShellFlagNotifier.resolveDefault(isDebug: false, isWeb: true),
        isTrue,
      );
      expect(
        V3ShellFlagNotifier.resolveDefault(isDebug: false, isWeb: false),
        isFalse,
      );
      expect(
        V3ShellFlagNotifier.resolveDefault(isDebug: true, isWeb: false),
        isTrue,
      );
    });
  });

  group('webStartupTimeout', () {
    test('web: a service that never answers fails with a timeout', () async {
      await expectLater(
        webStartupTimeout(
          Completer<void>().future,
          isWeb: true,
          timeout: const Duration(milliseconds: 20),
        ),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('phone: no timeout, a slow service still finishes', () async {
      await expectLater(
        webStartupTimeout(
          Future<int>.delayed(const Duration(milliseconds: 60), () => 1),
          isWeb: false,
          timeout: const Duration(milliseconds: 10),
        ),
        completion(1),
      );
    });
  });

  group('isolate ports on web', () {
    test('NotificationService registers no port when ports are unsupported',
        () {
      CoveIsolatePorts.debugSupportedOverride = false;
      final service = NotificationService();
      service.registerMainIsolatePort();
      expect(
        IsolateNameServer.lookupPortByName(
          NotificationService.mainIsolatePortName,
        ),
        isNull,
      );
      service.unregisterMainIsolatePort();
    });

    test('NotificationService still registers on the phone', () {
      final service = NotificationService();
      service.registerMainIsolatePort();
      expect(
        IsolateNameServer.lookupPortByName(
          NotificationService.mainIsolatePortName,
        ),
        isNotNull,
      );
      service.unregisterMainIsolatePort();
      expect(
        IsolateNameServer.lookupPortByName(
          NotificationService.mainIsolatePortName,
        ),
        isNull,
      );
    });

    test('CoveWidgetTickService registers no port when unsupported', () {
      CoveIsolatePorts.debugSupportedOverride = false;
      final service = CoveWidgetTickService();
      service.registerMainIsolatePort();
      expect(
        IsolateNameServer.lookupPortByName(
          CoveWidgetTickService.mainIsolatePortName,
        ),
        isNull,
      );
      service.unregisterMainIsolatePort();
    });

    test('PendingDeleteService never reads Isolate.current on web', () async {
      final phone = await Isolate.run(
        PendingDeleteService.currentIsolateLooksBackground,
        debugName: 'background-test',
      );
      final web = await Isolate.run(
        () {
          CoveIsolatePorts.debugSupportedOverride = false;
          return PendingDeleteService.currentIsolateLooksBackground();
        },
        debugName: 'background-test',
      );
      expect(phone, isTrue);
      expect(web, isFalse);
    });
  });

  group('startup error page', () {
    testWidgets('shows Something went wrong and Try again starts over',
        (tester) async {
      var retries = 0;
      await tester.pumpWidget(CoveStartupErrorApp(onRetry: () => retries++));
      expect(find.text('Something went wrong'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(retries, 1);
    });

    testWidgets('fits 320 wide at 200% text', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(CoveStartupErrorApp(onRetry: () {}));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Try again'));
      expect(find.text('Try again').hitTestable(), findsOneWidget);
    });
  });

  group('web/index.html', () {
    final html = File('web/index.html').readAsStringSync();

    test('loads sodium.js, which web/ ships', () {
      expect(html, contains('src="sodium.js"'));
      expect(File('web/sodium.js').existsSync(), isTrue);
    });

    test('the splash is light and leaves on the first frame only', () {
      expect(html.toUpperCase(), isNot(contains('#0B1F1E')));
      expect(html, contains('background-color: #E8E8E8'));
      expect(html, contains('id="loading-splash"'));
      final listener = RegExp(
        r"addEventListener\('flutter-first-frame'[^}]*loading-splash[^}]*remove\(\)",
      );
      expect(listener.hasMatch(html), isTrue);
      // No timer removes it early over a page that never drew.
      expect(html, isNot(contains('setTimeout')));
    });
  });
}
