import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'services/app_lock.dart';
import 'services/due_reminders.dart';
import 'services/privacy_controller.dart';
import 'services/theme_controller.dart';
import 'app.dart';
import 'services/accounts.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Inter',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  await ThemeController.load();
  await PrivacyController.load();
  await AppLock.load();
  await DueReminders.load();

  await accounts.start();
  runApp(const IOUTrackerApp());
}
