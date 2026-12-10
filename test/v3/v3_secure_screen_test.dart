import 'dart:io';

import 'package:cove/v3/widgets/v3_secure_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// V3.11f item 1 and 4: the window is secure while a paper is open.
void main() {
  late List<Object?> calls;

  setUp(() {
    calls = [];
    V3SecureScreen.instance = V3SecureScreen();
  });

  void listen(WidgetTester tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(V3SecureScreen.defaultChannel, (call) async {
      expect(call.method, 'set');
      calls.add(call.arguments);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(V3SecureScreen.defaultChannel, null));
  }

  Widget page(String name, {bool secure = true}) {
    final body = Scaffold(body: Text(name));
    return secure ? V3SecureScope(child: body) : body;
  }

  Future<NavigatorState> app(WidgetTester tester) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: nav, home: page('Papers', secure: false)));
    return nav.currentState!;
  }

  testWidgets('set on enter, cleared on leave', (tester) async {
    listen(tester);
    final nav = await app(tester);
    expect(calls, isEmpty, reason: 'the Papers list is not secure');
    nav.push(MaterialPageRoute<void>(builder: (_) => page('Car insurance')));
    await tester.pumpAndSettle();
    expect(calls, [true]);
    expect(V3SecureScreen.instance.isSecure, isTrue);
    nav.pop();
    await tester.pumpAndSettle();
    expect(calls, [true, false]);
    expect(V3SecureScreen.instance.isSecure, isFalse);
  });

  testWidgets('two secure pages stacked never clear each other', (tester) async {
    listen(tester);
    final nav = await app(tester);
    nav.push(MaterialPageRoute<void>(builder: (_) => page('Car insurance')));
    await tester.pumpAndSettle();
    nav.push(MaterialPageRoute<void>(builder: (_) => page('Viewer')));
    await tester.pumpAndSettle();
    expect(V3SecureScreen.instance.count, 2);
    expect(calls, [true], reason: 'the second page does not send again');
    nav.pop();
    await tester.pumpAndSettle();
    expect(calls, [true], reason: 'the paper page under it is still open');
    expect(V3SecureScreen.instance.isSecure, isTrue);
    nav.pop();
    await tester.pumpAndSettle();
    expect(calls, [true, false]);
  });

  testWidgets('cleared when the route is replaced', (tester) async {
    listen(tester);
    final nav = await app(tester);
    nav.push(MaterialPageRoute<void>(builder: (_) => page('Car insurance')));
    await tester.pumpAndSettle();
    unawaitedReplace(nav, page('Money', secure: false));
    await tester.pumpAndSettle();
    expect(find.text('Money'), findsOneWidget);
    expect(calls, [true, false]);
    expect(V3SecureScreen.instance.isSecure, isFalse);
  });

  testWidgets('cleared when the whole tree goes', (tester) async {
    listen(tester);
    await tester.pumpWidget(MaterialApp(home: page('Car insurance')));
    await tester.pumpWidget(const SizedBox());
    expect(calls, [true, false]);
  });

  testWidgets('said again when the app returns from the background', (tester) async {
    listen(tester);
    await tester.pumpWidget(MaterialApp(home: page('Car insurance')));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, [true, true]);
    await tester.pumpWidget(const SizedBox());
    expect(calls, [true, true, false]);
  });

  testWidgets('silent without a platform: no handler, nothing thrown', (tester) async {
    await tester.pumpWidget(MaterialApp(home: page('Car insurance')));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(V3SecureScreen.instance.isSecure, isFalse);
  });

  test('silent with no binding at all, and an extra release is harmless', () {
    final s = V3SecureScreen(channel: const MethodChannel('cove/secure_test_none'));
    s.release();
    expect(s.count, 0);
    s.acquire();
    s.release();
    expect(s.isSecure, isFalse);
  });

  test('guard: every route that shows a paper goes through V3SecureScope', () {
    // Every page that draws a paper's decrypted file (grep: the readers of
    // the paper file store, and the pages that push the viewers).
    final readers = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final src = f.readAsStringSync();
      if (src.contains('v3PaperFileStoreProvider).read(') || src.contains('.read(f, homeId:')) readers.add(f.path);
    }
    expect(readers, ['lib/v3/documents/v3_paper_view.dart'], reason: 'a new place reads paper files: make it secure');
    final src = File('lib/v3/documents/v3_paper_view.dart').readAsStringSync();
    for (final cls in ['_V3PaperViewState', '_V3PaperViewerPageState']) {
      final start = src.indexOf('class $cls');
      final end = src.indexOf('\nclass ', start + 1);
      final body = src.substring(start, end < 0 ? src.length : end);
      expect(body, contains('V3SecureScope('), reason: '$cls must be secure');
    }
    // The photo viewer of a paper opens only from the paper's sheet, which
    // stays mounted (and secure) under it.
    final pushes = RegExp(r'V3PhotoViewerPage\.push\(').allMatches(src).length;
    expect(pushes, 1);
    // V3.14f: a paper is an item sheet, not a route; the viewer is pushed
    // only from the paper's view. Edit paper is secure too.
    final edit = File('lib/v3/documents/v3_add_paper_sheet.dart').readAsStringSync();
    final editStart = edit.indexOf('Widget _buildEdit(');
    expect(edit.substring(editStart, edit.indexOf('static bool _hasCovers', editStart)), contains('V3SecureScope('));
    final pushers = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final s = f.readAsStringSync();
      if (s.contains('V3PaperItem.open(') || s.contains('V3PaperViewerPage(versionId')) pushers.add(f.path);
    }
    pushers.sort();
    // V3.19b: Documents opens the papers of the folder open in place.
    expect(pushers, [
      'lib/v3/documents/v3_documents_page.dart',
      'lib/v3/documents/v3_paper_view.dart',
    ]);
  });
}

void unawaitedReplace(NavigatorState nav, Widget next) {
  // ignore: discarded_futures
  nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => next));
}
