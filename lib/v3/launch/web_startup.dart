import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/cove_theme.dart';
import '../../core/widgets/cove_error_state.dart';

/// V3.21m: a startup service (Firebase, Supabase, sodium) on web fails with
/// a [TimeoutException] after [timeout] instead of waiting forever (a missing
/// `sodium.js` used to leave the page blank). On the phone the future is
/// returned as it is: no timeout, exactly as before.
Future<T> webStartupTimeout<T>(
  Future<T> future, {
  bool isWeb = kIsWeb,
  Duration timeout = const Duration(seconds: 15),
}) =>
    isWeb ? future.timeout(timeout) : future;

/// V3.21m: what the web build shows when a startup service it needs fails,
/// in place of a blank page. The nearest existing error page
/// ([CoveErrorState.generic]: "Something went wrong", "Try again").
// NO-FRAME: the web startup error page.
class CoveStartupErrorApp extends StatelessWidget {
  final VoidCallback onRetry;

  static const Key pageKey = ValueKey('cove_startup_error_page');

  const CoveStartupErrorApp({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cove',
      debugShowCheckedModeBanner: false,
      theme: CoveTheme.lightTheme,
      themeMode: ThemeMode.light,
      home: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: CoveErrorState.generic(
                    key: pageKey,
                    onRetry: onRetry,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
