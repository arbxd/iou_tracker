import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/screens/auth/welcome_screen.dart';
import 'package:iou_tracker/services/accounts.dart';
import 'package:iou_tracker/widgets/google_connect.dart';
import 'package:material_ui/material_ui.dart';

class _TestAccounts extends Accounts {
  int deviceStarts = 0;
  void completeGoogleInitialization() {
    googleReady = true;
    notifyListeners();
  }

  @override
  Future<void> useOnThisDevice() async => deviceStarts++;
}

void main() {
  testWidgets('the Google button becomes available once Google has loaded',
      (tester) async {
    final session = _TestAccounts();
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: GoogleConnect(accounts: session))));
    final button = find.widgetWithText(OutlinedButton, 'Continue with Google');
    expect(tester.widget<OutlinedButton>(button).enabled, isFalse);

    session.completeGoogleInitialization();
    await tester.pump();

    expect(tester.widget<OutlinedButton>(button).enabled, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android), skip: kIsWeb);

  testWidgets('the welcome screen can start without an account',
      (tester) async {
    final session = _TestAccounts();
    await tester
        .pumpWidget(MaterialApp(home: WelcomeScreen(accounts: session)));
    expect(
        find.text('How would you like to keep your ledger?'), findsOneWidget);
    await tester.tap(find.text('Start without an account'));
    expect(session.deviceStarts, 1);
  });
}
