import 'package:material_ui/material_ui.dart';
import 'services/theme_controller.dart';
import 'app.dart';
import 'services/accounts.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeController.load();

  await accounts.start();
  runApp(const IOUTrackerApp());
}
