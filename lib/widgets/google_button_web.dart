import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as google;

// Google Identity Services requires its own sign-in button on the web.
Widget googleButton(VoidCallback onPressed) => google.renderButton(
    configuration:
        google.GSIButtonConfiguration(text: google.GSIButtonText.continueWith));
