import 'package:material_ui/material_ui.dart';

import '../../utils/money_format.dart';
import '../../models/ledger.dart';
import '../../services/ledger_file.dart';

class ImportPreviewDialog extends StatefulWidget {
  const ImportPreviewDialog({
    super.key,
    required this.plan,
    required this.original,
    required this.owner,
  });
  final ImportPlan plan;
  final Ledger original;
  final String owner;
  @override
  State<ImportPreviewDialog> createState() => _ImportPreviewState();
}

class _ImportPreviewState extends State<ImportPreviewDialog> {
  bool replace = false;
  final links = <String, String>{};
  final incoming = <String>{};

  String describe(LedgerEntry e) => [
    e.kind.label,
    formatMoney(e.amountPaise),
    e.date.toLocal().toString(),
    if (e.note != null) e.note,
    if (e.dueDate != null) 'Due ${e.dueDate}',
    if (e.splitGroupId != null) 'Split ${e.splitGroupId}',
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final original = widget.original, plan = widget.plan;
    ImportPreview? preview;
    String? error;
    try {
      preview = plan.preview(
        original,
        widget.owner,
        links: links,
        useIncoming: incoming,
        replace: replace,
      );
    } on ImportFormatException catch (e) {
      error = e.message;
    }
    final result = preview;
    final balances = result?.book.balances;
    return AlertDialog(
      title: Text(replace ? 'Replace device ledger?' : 'Review backup'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            if (original.people.isNotEmpty && plan.skippedCurrencies.isEmpty)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: replace,
                title: const Text('Replace entire device ledger'),
                onChanged: (v) => setState(() => replace = v!),
              ),
            Text(
              replace
                  ? 'Replace all ${original.people.length} people and ${original.entries.length} transactions with ${plan.people.length} people and ${plan.entryCount} transactions from this file.'
                  : 'Merge new records. Existing contact details are kept.',
            ),
            for (final p in plan.people) ...[
              const Divider(),
              Text([p.name, if (p.phone != null) p.phone, p.id].join(' · ')),
              if (!replace && !p.native && !original.people.containsKey(p.id))
                _legacyDestination(p),
              if (balances != null)
                Text(
                  'Balance after import: ${formatMoney(balances[replace ? p.id : links[p.id] ?? p.id]!)}',
                ),
            ],
            for (final c
                in result?.conflicts.entries ??
                    <MapEntry<String, (LedgerEntry, LedgerEntry)>>[])
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Use file version for ${original.people[c.value.$1.personId]!.name}',
                ),
                subtitle: Text(
                  'Device: ${describe(c.value.$1)}\nFile: ${describe(c.value.$2)}',
                ),
                value: incoming.contains(c.key),
                onChanged: (v) => setState(() {
                  if (v!) {
                    incoming.add(c.key);
                  } else {
                    incoming.remove(c.key);
                  }
                }),
              ),
            for (final skipped in plan.skippedCurrencies.entries)
              Text('Skipped ${skipped.value} transactions in ${skipped.key}.'),
            if (!replace && result != null)
              Text(
                'Add ${result.addedPeople} people and ${result.addedEntries} transactions. Update ${result.updated} transactions.',
              ),
            if (error != null) Text(error),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: result == null
              ? null
              : () => Navigator.pop(context, (result, replace)),
          child: Text(replace ? 'Replace and restore' : 'Import'),
        ),
      ],
    );
  }

  Widget _legacyDestination(ImportPerson p) {
    final candidates = p.candidates(widget.original);
    if (candidates.isEmpty) return const SizedBox.shrink();
    return DropdownButton<String>(
      isExpanded: true,
      value: links[p.id],
      hint: const Text('Choose contact'),
      items: [
        DropdownMenuItem(
          value: p.id,
          child: const Text('Keep as separate contact'),
        ),
        for (final person in candidates)
          DropdownMenuItem(
            value: person.id,
            child: Text(
              'Link to ${person.name} · ${person.phone ?? person.id}',
            ),
          ),
      ],
      onChanged: (v) => setState(() {
        links[p.id] = v!;
      }),
    );
  }
}
