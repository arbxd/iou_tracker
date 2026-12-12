import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/ledger.dart';
import '../../models/person.dart';
import '../../services/statement.dart';

/// Saves a CSV statement of everyone, or of [person].
Future<void> exportStatement(
  BuildContext context,
  Ledger book, {
  Person? person,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final count = book.history(person?.id).length;
  if (count == 0) {
    messenger.showSnackBar(
      const SnackBar(content: Text('No transactions to export yet.')),
    );
    return;
  }
  try {
    final saved = await FilePicker.saveFile(
      fileName: Statement.fileName(DateTime.now(), person: person),
      bytes: utf8.encode(Statement.csv(book, personId: person?.id)),
      mimeType: 'text/csv',
    );
    if (saved != null || kIsWeb) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Saved a statement of $count '
            'transaction${count == 1 ? '' : 's'}',
          ),
        ),
      );
    }
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not save the file: $e')),
    );
  }
}

/// Lets the user edit a reminder for [person] and copy it to send from
/// their own messaging app. Nothing is sent from here.
Future<void> showReminder(BuildContext context, Ledger book, Person person) {
  final text = Statement.reminder(book, person.id, DateTime.now());
  if (text == null) return Future.value();
  return showDialog<void>(
    context: context,
    builder: (_) => _ReminderDialog(text: text),
  );
}

class _ReminderDialog extends StatefulWidget {
  const _ReminderDialog({required this.text});
  final String text;

  @override
  State<_ReminderDialog> createState() => _ReminderDialogState();
}

class _ReminderDialogState extends State<_ReminderDialog> {
  late final _message = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: _message.text.trim()));
    if (!mounted) return;
    Navigator.pop(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Message copied. Paste it into WhatsApp, SMS or '
          'email to send it.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Payment reminder'),
    content: SizedBox(
      width: 420,
      child: TextField(
        controller: _message,
        minLines: 4,
        maxLines: 8,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          helperText: 'Edit it if you like. Nothing is sent from here.',
          helperMaxLines: 2,
        ),
        onChanged: (_) => setState(() {}),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton.icon(
        onPressed: _message.text.trim().isEmpty ? null : _copy,
        icon: const Icon(Icons.copy_rounded),
        label: const Text('Copy message'),
      ),
    ],
  );
}
