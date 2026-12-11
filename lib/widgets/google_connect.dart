import 'package:material_ui/material_ui.dart';
import '../services/accounts.dart';
import 'google_button.dart'
    if (dart.library.js_interop) 'google_button_web.dart';

/// Google's sign-in button, or why it is not available yet.
class GoogleConnect extends StatelessWidget {
  const GoogleConnect({super.key, required this.accounts});
  final Accounts accounts;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: accounts,
      builder: (context, _) => Column(children: [
            if (accounts.googleReady)
              googleButton(() async {
                try {
                  await accounts.signInGoogle();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text('$e'),
                        behavior: SnackBarBehavior.floating));
                  }
                }
              })
            else ...[
              const OutlinedButton(
                  onPressed: null, child: Text('Continue with Google')),
              if (accounts.googleError == null)
                const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('Connecting to Google…',
                        textAlign: TextAlign.center)),
            ],
            if (accounts.googleError != null)
              Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child:
                      Text(accounts.googleError!, textAlign: TextAlign.center)),
          ]));
}
