import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/screens/auth/login_screen.dart';
import 'package:iou_tracker/services/accounts.dart';
import 'package:material_ui/material_ui.dart';

class _TestAccounts extends Accounts {
  void completeGoogleInitialization() {
    googleReady = true;
    notifyListeners();
  }
}

void main() {
  testWidgets('the Google button becomes available on the open login screen',
      (tester) async {
    final session = _TestAccounts();
    await tester.pumpWidget(MaterialApp(home: LoginScreen(accounts: session)));
    final button = find.widgetWithText(OutlinedButton, 'Continue with Google');
    expect(tester.widget<OutlinedButton>(button).enabled, isFalse);

    session.completeGoogleInitialization();
    await tester.pump();

    expect(tester.widget<OutlinedButton>(button).enabled, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android), skip: kIsWeb);
}
