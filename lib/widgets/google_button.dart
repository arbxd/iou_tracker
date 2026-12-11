import 'package:material_ui/material_ui.dart';

Widget googleButton(VoidCallback onPressed) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: const Icon(Icons.account_circle_outlined),
    label: const Text('Continue with Google'));
