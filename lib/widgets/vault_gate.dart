import 'package:material_ui/material_ui.dart';

import '../services/ledger_vault.dart';

/// Asks for the passphrase that encrypts the web ledger, or to choose one on
/// first use, and shows [child] once the ledger is open.
class VaultGate extends StatefulWidget {
  const VaultGate({super.key, required this.vault, required this.child});
  final LedgerVault vault;
  final Widget child;

  @override
  State<VaultGate> createState() => _VaultGateState();
}

class _VaultGateState extends State<VaultGate> {
  final _passphrase = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _passphrase.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final vault = widget.vault;
    final creating = !vault.isSetUp;
    final passphrase = _passphrase.text;
    if (creating && passphrase.length < LedgerVault.minLength) {
      return setState(
        () => _error = 'Use at least ${LedgerVault.minLength} characters.',
      );
    }
    if (creating && passphrase != _confirm.text) {
      return setState(() => _error = 'The passphrases do not match.');
    }
    if (passphrase.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await (creating ? vault.create(passphrase) : vault.unlock(passphrase));
      _passphrase.clear();
      _confirm.clear();
    } on WrongPassphrase catch (e) {
      _error = '$e';
    } on VaultAlreadySetUp catch (e) {
      _passphrase.clear();
      _error = '$e';
    } catch (e) {
      _error = 'Could not open your ledger: $e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _forgot() async {
    final erase = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Forgotten your passphrase?'),
        content: const Text(
          'It cannot be recovered, and the ledger in this browser cannot be '
          'read without it. You can erase that ledger, choose a new '
          'passphrase and restore a Google Drive or file backup.\n\n'
          'Anything not backed up will be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('Erase ledger'),
          ),
        ],
      ),
    );
    if (erase != true || !mounted) return;
    try {
      await widget.vault.erase();
      _passphrase.clear();
      _error = null;
    } catch (e) {
      _error = 'Could not erase it: $e';
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (widget.vault.isOpen) return widget.child;
    final creating = !widget.vault.isSetUp;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.lock_outline, size: 48, color: scheme.primary),
                  const SizedBox(height: 16),
                  Text(
                    creating ? 'Protect your ledger' : 'Unlock your ledger',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    creating
                        ? 'Choose a passphrase to encrypt your ledger in this '
                              'browser. You need it each time you open the '
                              'app. It is not saved anywhere and cannot be '
                              'recovered, so keep a backup too.'
                        : 'Enter the passphrase you chose for this browser.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _passphrase,
                    obscureText: true,
                    autofocus: true,
                    enabled: !_busy,
                    textInputAction: creating
                        ? TextInputAction.next
                        : TextInputAction.done,
                    onSubmitted: creating ? null : (_) => _submit(),
                    decoration: const InputDecoration(labelText: 'Passphrase'),
                  ),
                  if (creating) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _confirm,
                      obscureText: true,
                      enabled: !_busy,
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Confirm passphrase',
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(
                      _busy
                          ? 'Opening…'
                          : creating
                          ? 'Encrypt and continue'
                          : 'Unlock',
                    ),
                  ),
                  if (!creating)
                    TextButton(
                      onPressed: _busy ? null : _forgot,
                      child: const Text('Forgot passphrase?'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
