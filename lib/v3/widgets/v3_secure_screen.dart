import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Marks the window secure while a paper is on screen (`V3.11f` item 1):
/// on Android, FLAG_SECURE, so screenshots, screen recording and the app
/// switcher's thumbnail show a blank screen.
///
/// One counter for the whole app, so two secure pages never clear each
/// other: the first [acquire] sets the flag, the last [release] clears it.
/// With no platform side (tests, web, desktop) every call is silent.
class V3SecureScreen {
  static const MethodChannel defaultChannel = MethodChannel('cove/secure');

  /// The one the app uses; tests may swap it.
  static V3SecureScreen instance = V3SecureScreen();

  final MethodChannel channel;
  V3SecureScreen({this.channel = defaultChannel});

  int _count = 0;
  AppLifecycleListener? _lifecycle;

  /// How many secure pages are open now.
  int get count => _count;

  bool get isSecure => _count > 0;

  void acquire() {
    _count++;
    if (_count == 1) {
      _send(true);
      // Back from the background: say it again, in case the window was
      // made anew while away.
      try {
        _lifecycle ??= AppLifecycleListener(onResume: () => _send(isSecure));
      } catch (_) {}
    }
  }

  void release() {
    if (_count == 0) return;
    _count--;
    if (_count == 0) {
      _send(false);
      _lifecycle?.dispose();
      _lifecycle = null;
    }
  }

  void _send(bool on) {
    try {
      unawaited(channel.invokeMethod<void>('set', on).then<void>((_) {}, onError: (Object _) {}));
    } catch (_) {
      // No platform at all (no binding): nothing to mark.
    }
  }
}

/// Keeps the window secure while [child] is in the tree: on from the
/// moment the page is built, off when it is popped, replaced or removed.
class V3SecureScope extends StatefulWidget {
  final Widget child;
  const V3SecureScope({super.key, required this.child});

  @override
  State<V3SecureScope> createState() => _V3SecureScopeState();
}

class _V3SecureScopeState extends State<V3SecureScope> {
  late final V3SecureScreen _screen = V3SecureScreen.instance;

  @override
  void initState() {
    super.initState();
    _screen.acquire();
  }

  @override
  void dispose() {
    _screen.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
