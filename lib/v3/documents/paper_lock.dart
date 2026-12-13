import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

/// The phone's own lock, behind one seam so tests never touch the plugin.
abstract class DeviceLock {
  /// True when the phone has a screen lock (PIN, pattern, password or a
  /// biometric) that can confirm it is the owner.
  Future<bool> hasScreenLock();

  /// Shows the system biometric / PIN prompt. True when it passed.
  /// Throws [DeviceLockNotSetException] when the phone has no screen lock.
  Future<bool> authenticate(String reason);
}

class DeviceLockNotSetException implements Exception {
  const DeviceLockNotSetException();
}

/// [DeviceLock] through `local_auth` (biometric or the phone's PIN).
class LocalAuthDeviceLock implements DeviceLock {
  final LocalAuthentication _auth = LocalAuthentication();

  @override
  Future<bool> hasScreenLock() => _auth.isDeviceSupported();

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason);
    } on LocalAuthException catch (e) {
      if (e.code == LocalAuthExceptionCode.noCredentialsSet ||
          e.code == LocalAuthExceptionCode.noBiometricHardware) {
        throw const DeviceLockNotSetException();
      }
      return false;
    }
  }
}

/// Where the Documents lock stands (`V3.8g` item 2).
enum PaperLockState {
  /// The web build: Documents is not offered ("Available in the Cove Android
  /// app").
  web,

  /// Still asking the phone whether it has a screen lock.
  checking,

  /// "Set a screen lock on this phone to keep papers safe."
  noScreenLock,

  locked,
  unlocked,
}

/// Lines for the lock (Phase 8 decisions). NO-FRAME: flagged in the report.
abstract final class PaperLockCopy {
  static const String reason = "Locked with your phone's lock.";
  static const String noScreenLock =
      'Set a screen lock on this phone to keep documents safe.';
  static const String web = 'Available in the Cove Android app';

  /// Locked (692:46619, prototype `dv_docsLocked`).
  static const String lockedSub = 'Locked';
  static const String lockedTitle = 'Your documents are locked';
  static const String lockedLine = 'Unlock with your phone’s lock to see them.';
  static const String unlock = 'Unlock';

  /// No screen lock (692:46691, prototype `dv_docsNoLock`).
  static const String noLockSub = 'Not locked';
  static const String noLockTitle = 'Set a screen lock first';
  static const String noLockLine =
      'Your phone has no lock, so anyone holding it could open your documents. '
      'Set one in your phone’s settings, then come back.';
  static const String openSettings = 'Open settings';
}

/// Opens the phone's own settings (`V3.19c`, PROPOSED 6): the security
/// settings where the platform allows it, else the general settings.
abstract class PhoneSettings {
  Future<void> openSecurity();
}

class ChannelPhoneSettings implements PhoneSettings {
  static const MethodChannel channel = MethodChannel('cove/settings');
  const ChannelPhoneSettings();

  @override
  Future<void> openSecurity() async {
    try {
      await channel.invokeMethod<bool>('security');
    } catch (_) {}
  }
}

final phoneSettingsProvider = Provider<PhoneSettings>((ref) => const ChannelPhoneSettings());

final deviceLockProvider = Provider<DeviceLock>((ref) => LocalAuthDeviceLock());

/// Whether this build is the web build (tests override).
final paperLockIsWebProvider = Provider<bool>((ref) => kIsWeb);

/// The clock the relock timer reads (tests override).
final paperLockClockProvider = Provider<DateTime Function()>((ref) => clock.now);

/// Locks Documents behind the phone's lock. Unlocks with the biometric or
/// PIN; relocks once the app has been out of the foreground for
/// [relockAfter] or more.
class PaperLockController extends Notifier<PaperLockState> {
  static const Duration relockAfter = Duration(minutes: 2);

  DateTime? _leftAt;

  DeviceLock get _lock => ref.read(deviceLockProvider);
  DateTime _now() => ref.read(paperLockClockProvider)();

  @override
  PaperLockState build() {
    if (ref.watch(paperLockIsWebProvider)) return PaperLockState.web;
    final listener = AppLifecycleListener(
      onHide: leftForeground,
      onPause: leftForeground,
      onResume: returnedToForeground,
    );
    ref.onDispose(listener.dispose);
    Future.microtask(_checkScreenLock);
    return PaperLockState.checking;
  }

  Future<void> _checkScreenLock() async {
    bool has;
    try {
      has = await _lock.hasScreenLock();
    } catch (_) {
      // The plugin is missing or failed: stay locked, never open.
      has = true;
    }
    if (!ref.mounted) return;
    if (!has) {
      state = PaperLockState.noScreenLock;
    } else if (state == PaperLockState.checking ||
        state == PaperLockState.noScreenLock) {
      state = PaperLockState.locked;
    }
  }

  /// Asks for the biometric or PIN. True when Documents is open after it.
  Future<bool> unlock() async {
    if (state == PaperLockState.web) return false;
    if (state == PaperLockState.unlocked) return true;
    try {
      final ok = await _lock.authenticate(PaperLockCopy.reason);
      if (!ref.mounted) return false;
      state = ok ? PaperLockState.unlocked : PaperLockState.locked;
      if (ok) _leftAt = null;
      return ok;
    } on DeviceLockNotSetException {
      if (ref.mounted) state = PaperLockState.noScreenLock;
      return false;
    } catch (_) {
      if (ref.mounted) state = PaperLockState.locked;
      return false;
    }
  }

  /// Locks now (for example when Documents is closed).
  void lock() {
    if (state == PaperLockState.unlocked) state = PaperLockState.locked;
  }

  /// The app went to the background (or another app covered it).
  void leftForeground() {
    _leftAt ??= _now();
  }

  /// The app came back: relock when it was away [relockAfter] or longer, and
  /// look again for a screen lock (the person may have removed or set one).
  void returnedToForeground() {
    final left = _leftAt;
    _leftAt = null;
    if (state == PaperLockState.web) return;
    if (left != null &&
        state == PaperLockState.unlocked &&
        _now().difference(left) >= relockAfter) {
      state = PaperLockState.locked;
    }
    _checkScreenLock();
  }
}

final paperLockProvider =
    NotifierProvider<PaperLockController, PaperLockState>(PaperLockController.new);
