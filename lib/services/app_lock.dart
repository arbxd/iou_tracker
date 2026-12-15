import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ledger_vault.dart';

enum UnlockResult { unlocked, cancelled, unavailable, lockedOut, failed }

/// The phone's own fingerprint, face or screen-lock check.
abstract class DeviceAuth {
  /// Whether the phone has a screen lock or biometrics that can be used.
  Future<bool> isAvailable();
  Future<UnlockResult> authenticate(String reason);
}

class LocalDeviceAuth implements DeviceAuth {
  final _auth = LocalAuthentication();

  @override
  Future<bool> isAvailable() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<UnlockResult> authenticate(String reason) async {
    try {
      // biometricOnly is false, so the phone's PIN, pattern or password is
      // always offered as well: a failed fingerprint can't lock anyone out.
      final ok = await _auth.authenticate(localizedReason: reason);
      return ok ? UnlockResult.unlocked : UnlockResult.failed;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.userRequestedFallback ||
        LocalAuthExceptionCode.authInProgress => UnlockResult.cancelled,
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.noBiometricsEnrolled => UnlockResult.unavailable,
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout => UnlockResult.lockedOut,
        _ => UnlockResult.failed,
      };
    } catch (_) {
      return UnlockResult.failed;
    }
  }
}

/// Optional app lock: asks for the phone's fingerprint, face or screen lock
/// when the app opens and when it comes back after [relockAfter] away.
///
/// Off by default on a phone. It can only be turned on after one successful
/// check, and it turns itself off if the phone no longer has any screen lock,
/// so it can never shut the owner out of their own data.
///
/// On the web there is no phone to ask, so it uses the passphrase that opened
/// the ledger ([vault]) and locks after [sessionTimeout] without any activity.
/// There it is on unless turned off: the passphrase already exists.
class AppLock {
  AppLock._();

  static const _prefsKey = 'app_lock';
  static const _channel = MethodChannel('iou_tracker/privacy');
  static const relockAfter = Duration(seconds: 10);
  static const sessionTimeout = Duration(minutes: 5);

  /// The passphrase-protected ledger on the web; null elsewhere.
  static LedgerVault? vault;
  static bool get usesPassphrase => vault != null;

  static DeviceAuth auth = LocalDeviceAuth();
  static DateTime Function() clock = DateTime.now;

  static bool get supported =>
      usesPassphrase ||
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  static final ValueNotifier<bool> enabled = ValueNotifier(false);
  static final ValueNotifier<bool> locked = ValueNotifier(false);

  static DateTime? _leftAt;
  static DateTime? _lastActivity;
  static bool _checking = false;

  /// Loads the saved choice and locks if it is on. Call once before runApp.
  static Future<void> load() async {
    if (!supported) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled.value = prefs.getBool(_prefsKey) ?? usesPassphrase;
    } catch (_) {
      enabled.value = usesPassphrase;
    }
    // Opening the ledger already asks for the passphrase.
    if (usesPassphrase) return;
    locked.value = enabled.value;
    if (enabled.value) _showInRecents(false);
  }

  /// Turns the lock on after a successful check. Returns why it could not
  /// be turned on, or null on success.
  static Future<String?> enable() async {
    if (usesPassphrase) {
      active();
      await _save(true);
      return null;
    }
    if (!await auth.isAvailable()) {
      return 'Set up a screen lock on your phone first, then turn this on.';
    }
    final result = await _check('Confirm it’s you to turn on app lock');
    if (result != UnlockResult.unlocked) {
      return result == UnlockResult.lockedOut
          ? 'Too many attempts. Try again in a moment.'
          : 'App lock was not turned on.';
    }
    await _save(true);
    return null;
  }

  static Future<void> disable() async {
    await _save(false);
    locked.value = false;
  }

  /// Shows the phone's check. When the phone no longer has a screen lock the
  /// app lock switches itself off and opens, and [UnlockResult.unavailable]
  /// is returned so the screen can say why.
  static Future<UnlockResult> unlock() async {
    if (!locked.value) return UnlockResult.unlocked;
    if (!await auth.isAvailable()) {
      await disable();
      return UnlockResult.unavailable;
    }
    final result = await _check('Unlock IOU Tracker');
    if (result == UnlockResult.unlocked) {
      locked.value = false;
    } else if (result == UnlockResult.unavailable) {
      await disable();
    }
    return result;
  }

  /// Unlocks with the ledger's passphrase, on the web.
  static Future<UnlockResult> unlockWith(String passphrase) async {
    if (!await vault!.verify(passphrase)) return UnlockResult.failed;
    active();
    locked.value = false;
    return UnlockResult.unlocked;
  }

  /// The owner did something: the session timeout starts again.
  static void active() => _lastActivity = clock();

  /// Locks an open ledger nobody has used for [sessionTimeout].
  static void lockIfIdle() {
    if (!enabled.value || locked.value || !(vault?.isOpen ?? false)) return;
    final last = _lastActivity ??= clock();
    if (clock().difference(last) >= sessionTimeout) locked.value = true;
  }

  /// The app went into the background.
  static void left() {
    // The phone's own PIN screen sends the app to the background too.
    if (_checking) return;
    _leftAt ??= clock();
  }

  /// The app is back in front.
  static void returned() {
    // A browser tab is hidden on every tab switch: only idle time counts.
    if (usesPassphrase) return lockIfIdle();
    final leftAt = _leftAt;
    _leftAt = null;
    if (_checking || !enabled.value || leftAt == null) return;
    if (clock().difference(leftAt) >= relockAfter) locked.value = true;
  }

  static Future<UnlockResult> _check(String reason) async {
    _checking = true;
    try {
      return await auth.authenticate(reason);
    } finally {
      _checking = false;
      _leftAt = null;
    }
  }

  /// While the lock is on, the recent-apps preview would show the last
  /// screen to anyone, so it is left blank (Android 13 and later).
  static void _showInRecents(bool show) {
    if (usesPassphrase) return;
    unawaited(
      _channel
          .invokeMethod<void>('setRecentsPreview', show)
          // Older Android or tests: the lock itself still works.
          .catchError((Object _) {}),
    );
  }

  static Future<void> _save(bool on) async {
    _showInRecents(!on);
    enabled.value = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, on);
  }

  @visibleForTesting
  static void reset() {
    enabled.value = false;
    locked.value = false;
    _leftAt = null;
    _lastActivity = null;
    _checking = false;
    vault = null;
    auth = LocalDeviceAuth();
    clock = DateTime.now;
  }
}
