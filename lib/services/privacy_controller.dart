import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The "Hide in recent apps" setting. On Android it blanks the app in the
/// app switcher and blocks screenshots; other platforms have no such switch.
class PrivacyController {
  PrivacyController._();

  static const _prefsKey = 'hide_in_recents';
  static const _channel = MethodChannel('iou_tracker/privacy');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static final ValueNotifier<bool> hideInRecents = ValueNotifier(false);

  /// Loads and applies the saved choice. Call once before runApp.
  static Future<void> load() async {
    if (!supported) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      hideInRecents.value = prefs.getBool(_prefsKey) ?? false;
      if (hideInRecents.value) await _apply(true);
    } catch (_) {
      // Never block start-up over this: the app works without it.
    }
  }

  static Future<void> set(bool hide) async {
    await _apply(hide);
    hideInRecents.value = hide;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, hide);
  }

  static Future<void> _apply(bool hide) =>
      _channel.invokeMethod<void>('setSecure', hide);
}
