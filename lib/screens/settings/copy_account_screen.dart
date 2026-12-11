import 'package:material_ui/material_ui.dart';
import '../../models/ledger.dart';
import '../../services/accounts.dart';
import '../../services/ledger_controller.dart';
import '../../services/supabase_service.dart';

class CopyAccountScreen extends StatefulWidget {
  const CopyAccountScreen({super.key});
  @override
  State<CopyAccountScreen> createState() => _CopyAccountScreenState();
}

class _CopyAccountScreenState extends State<CopyAccountScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  ({String owner, Ledger book})? _source;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final ledger = LedgerScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final source = _source;
      if (source == null) {
        final data = await SupabaseService.readForCopy(
            _email.text.trim(), _password.text);
        if (!mounted) return;
        _password.clear();
        if (ledger.book.copiedAccounts.contains(data.owner)) {
          throw StateError('This account was already copied.');
        }
        setState(() => _source = data);
      } else {
        await ledger.change((book) => book.copyAccount(source.book,
            from: source.owner, to: ledger.owner));
        if (mounted) Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _source?.book;
    final totals = data?.balances;
    return Scaffold(
        appBar: AppBar(title: const Text('Copy email account')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          Text(
              'Copy an existing IOU Tracker email account into ${accounts.email}. Each person and their history are added separately. The original account stays intact.'),
          const SizedBox(height: 16),
          if (data == null) ...[
            TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration:
                    const InputDecoration(labelText: 'Original account email')),
            const SizedBox(height: 12),
            TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Original account password')),
          ] else ...[
            Text(
                '${data.people.length} people · ${data.entries.length} transactions. Verified balances:'),
            for (final p in data.people.values)
              ListTile(
                  title: Text(p.name),
                  subtitle:
                      Text(Ledger.describeBalance(p.name, totals![p.id]!))),
          ],
          const SizedBox(height: 16),
          FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(data == null
                  ? 'Verify and preview'
                  : 'Copy to this Google account')),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Text(_error!),
        ]));
  }
}
