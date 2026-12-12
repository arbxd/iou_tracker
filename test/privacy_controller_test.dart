import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/services/privacy_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('iou_tracker/privacy');
  final calls = <Object?>[];

  setUp(() {
    calls.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.arguments);
          return null;
        });
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('the choice is applied, saved and re-applied at start-up', () async {
    SharedPreferences.setMockInitialValues({});
    await PrivacyController.load();
    expect(calls, isEmpty, reason: 'off by default, nothing to apply');

    await PrivacyController.set(true);
    expect(calls, [true]);
    expect(PrivacyController.hideInRecents.value, isTrue);

    PrivacyController.hideInRecents.value = false; // as after a restart
    await PrivacyController.load();
    expect(PrivacyController.hideInRecents.value, isTrue);
    expect(calls, [true, true]);

    await PrivacyController.set(false);
    expect(calls.last, false);
  });

  test('a failing platform call never blocks start-up', () async {
    SharedPreferences.setMockInitialValues({'hide_in_recents': true});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) => throw PlatformException(code: 'x'),
        );
    await PrivacyController.load();
  });

  test('only offered on Android', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(PrivacyController.supported, isFalse);
  });
}
