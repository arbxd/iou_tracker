import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/config/app_info.dart';

void main() {
  test('Settings shows the version in pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*([^+\s]+)',
      multiLine: true,
    ).firstMatch(pubspec)!;
    expect(appVersion, version[1]);
  });
}
