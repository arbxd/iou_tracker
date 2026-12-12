import 'package:material_ui/material_ui.dart';

import '../config/theme.dart';
import '../models/person.dart';
import '../screens/people/add_person_sheet.dart';
import '../services/ledger_controller.dart';
import '../utils/money_format.dart';
import 'person_avatar.dart';

/// A searchable list of people with their balances and an "Add new person"
/// row. Returns the chosen person, or null if dismissed. [expectedVersion]
/// is passed to the add-person save (see AddDebtScreen).
Future<Person?> pickPerson(
  BuildContext context, {
  String? expectedVersion,
}) async {
  final picked = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _PickerSheet(),
  );
  if (picked is Person) return picked;
  // A string means "add new", carrying whatever was typed in the search.
  if (picked is String && context.mounted) {
    return showAddPersonSheet(
      context,
      expectedVersion: expectedVersion,
      initialName: picked,
    );
  }
  return null;
}

class _PickerSheet extends StatefulWidget {
  const _PickerSheet();
  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final book = LedgerScope.of(context).book;
    final balances = book.balances;
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final q = _search.text.trim().toLowerCase();
    final people =
        book.people.values
            .where(
              (p) =>
                  q.isEmpty ||
                  p.name.toLowerCase().contains(q) ||
                  (p.phone?.contains(q) ?? false),
            )
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    final names = <String, int>{};
    for (final p in book.people.values) {
      names.update(
        p.name.trim().toLowerCase(),
        (n) => n + 1,
        ifAbsent: () => 1,
      );
    }
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: TextField(
                controller: _search,
                autofocus: book.people.length > 8,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Search people',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: scheme.primaryContainer,
                      child: Icon(
                        Icons.person_add_alt_1_rounded,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    title: Text(
                      q.isEmpty
                          ? 'Add new person'
                          : 'Add "${_search.text.trim()}"',
                      style: TextStyle(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () => Navigator.pop(context, _search.text.trim()),
                  ),
                  for (final p in people)
                    ListTile(
                      leading: PersonAvatar(
                        initials: p.initials,
                        colorIndex: p.avatarColorIndex,
                        size: 40,
                      ),
                      title: Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: p.phone != null
                          ? Text(p.phone!)
                          : names[p.name.trim().toLowerCase()]! > 1
                          ? const Text('No phone number')
                          : null,
                      trailing: Text(
                        balances[p.id] == 0
                            ? 'Settled'
                            : formatMoney(balances[p.id]!, signed: true),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: colors.forBalance(balances[p.id]!, scheme),
                          fontFeatures: Ui.tabular,
                        ),
                      ),
                      onTap: () => Navigator.pop(context, p),
                    ),
                  if (people.isEmpty && q.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No one matches "${_search.text.trim()}"',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
