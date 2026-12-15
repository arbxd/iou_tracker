import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../config/theme.dart';
import '../../models/person.dart';
import '../../services/ledger_controller.dart';
import '../../widgets/ui_kit.dart';

/// Asks for a name and optional phone, saves the person and returns them
/// (null if cancelled). A name already in use is allowed, with a hint to add
/// a phone number so the two can be told apart.
Future<Person?> showAddPersonSheet(
  BuildContext context, {
  String? expectedVersion,
  String initialName = '',
}) async {
  final ledger = LedgerScope.read(context);
  final result = await showModalBottomSheet<(String, String?)>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _AddPersonForm(
      existing: ledger.book.people.values.map((p) => p.name).toList(),
      initialName: initialName,
    ),
  );
  if (result == null || !context.mounted) return null;
  try {
    final person = await ledger.addPerson(
      name: result.$1,
      phone: result.$2,
      avatarColorIndex: Random().nextInt(AppTheme.avatarColorCount),
      expected: expectedVersion,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Added ${person.name}')));
    }
    return person;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not add person: $e')));
    }
    return null;
  }
}

class _AddPersonForm extends StatefulWidget {
  const _AddPersonForm({required this.existing, this.initialName = ''});
  final List<String> existing;
  final String initialName;

  @override
  State<_AddPersonForm> createState() => _AddPersonFormState();
}

class _AddPersonFormState extends State<_AddPersonForm> {
  late final _name = TextEditingController(text: widget.initialName);
  final _phone = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  bool get _duplicate {
    final name = _name.text.trim().toLowerCase();
    return name.isNotEmpty &&
        widget.existing.any((n) => n.trim().toLowerCase() == name);
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name');
      return;
    }
    // Text carried over from a search is not cut by the field's own limit.
    if (name.characters.length > Person.maxNameLength) {
      setState(() => _error = 'Use up to ${Person.maxNameLength} characters');
      return;
    }
    final phone = _phone.text.trim();
    Navigator.pop(context, (name, phone.isEmpty ? null : phone));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Ui.maxContentWidth),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Add person',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                autofocus: true,
                maxLength: Person.maxNameLength,
                buildCounter: counterNearLimit,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() => _error = null),
                decoration: InputDecoration(
                  labelText: 'Name',
                  prefixIcon: const Icon(Icons.person_outline),
                  errorText: _error,
                  helperText: _duplicate
                      ? 'You already have someone with this name. '
                            'Add a phone number to tell them apart.'
                      : null,
                  helperMaxLines: 3,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: const InputDecoration(
                  labelText: 'Phone (optional)',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _save,
                  child: const Text('Add person'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
