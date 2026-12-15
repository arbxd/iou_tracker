import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/app_lock.dart';

/// Covers the whole app with a lock screen while [AppLock.locked], and asks
/// for the phone's check once each time it locks, or for the passphrase on the
/// web. Put it in `MaterialApp.builder` so it sits above every route.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  String? _message;
  bool _busy = false;
  Timer? _idleCheck;

  @override
  void initState() {
    super.initState();
    if (AppLock.usesPassphrase) {
      HardwareKeyboard.instance.addHandler(_keyPressed);
      _idleCheck = Timer.periodic(
        const Duration(seconds: 15),
        (_) => AppLock.lockIfIdle(),
      );
    }
    WidgetsBinding.instance.addObserver(this);
    AppLock.locked.addListener(_lockChanged);
    if (AppLock.locked.value) _promptSoon();
  }

  @override
  void dispose() {
    _idleCheck?.cancel();
    HardwareKeyboard.instance.removeHandler(_keyPressed);
    AppLock.locked.removeListener(_lockChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      AppLock.left();
    } else if (state == AppLifecycleState.resumed) {
      AppLock.returned();
    }
  }

  bool _keyPressed(KeyEvent _) {
    _active();
    return false; // Only noticed, never consumed.
  }

  void _active([PointerEvent? _]) {
    if (!AppLock.locked.value) AppLock.active();
  }

  void _lockChanged() {
    if (!mounted) return;
    setState(() => _message = null);
    if (AppLock.locked.value) _promptSoon();
  }

  // Once per lock: after a cancel the owner taps Unlock themselves.
  void _promptSoon() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());

  Future<void> _unlock() async {
    if (_busy || !mounted || !AppLock.locked.value) return;
    if (AppLock.usesPassphrase) return; // Waits for it to be typed.
    setState(() => _busy = true);
    final result = await AppLock.unlock();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = switch (result) {
        UnlockResult.unlocked => null,
        UnlockResult.cancelled => null,
        UnlockResult.unavailable =>
          'App lock is off because this phone no longer has a screen lock.',
        UnlockResult.lockedOut => 'Too many attempts. Try again in a moment.',
        UnlockResult.failed => 'Couldn’t check it’s you. Try again.',
      };
    });
    if (result == UnlockResult.unavailable && mounted) {
      // The gate is open now; tell the owner why on the next screen.
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(_message!)));
    }
  }

  Future<void> _unlockWith(String passphrase) async {
    if (_busy || passphrase.isEmpty) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await AppLock.unlockWith(passphrase);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result != UnlockResult.unlocked) {
        _message = 'That passphrase is not right. Try again.';
      }
    });
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: AppLock.locked,
    builder: (context, locked, child) => Stack(
      children: [
        // Hidden from screen readers, touch and the keyboard while locked.
        ExcludeSemantics(
          excluding: locked,
          child: ExcludeFocus(
            excluding: locked,
            child: AbsorbPointer(absorbing: locked, child: child),
          ),
        ),
        if (locked)
          _LockScreen(
            busy: _busy,
            message: _message,
            onUnlock: _unlock,
            onPassphrase: AppLock.usesPassphrase ? _unlockWith : null,
          ),
      ],
    ),
    child: Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _active,
      onPointerHover: _active,
      onPointerSignal: _active,
      child: widget.child,
    ),
  );
}

class _LockScreen extends StatelessWidget {
  const _LockScreen({
    required this.busy,
    required this.message,
    required this.onUnlock,
    this.onPassphrase,
  });
  final bool busy;
  final String? message;
  final VoidCallback onUnlock;

  /// Set when the passphrase unlocks the app instead of the phone's check.
  final ValueChanged<String>? onPassphrase;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Above the navigator, so a text field here needs its own overlay.
    return Positioned.fill(
      child: Overlay.wrap(
        child: Material(
          color: scheme.surface,
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_outline, size: 48, color: scheme.primary),
                    const SizedBox(height: 16),
                    Text(
                      'IOU Tracker is locked',
                      style: Theme.of(context).textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      message ??
                          (onPassphrase == null
                              ? 'Use your fingerprint, face or phone screen lock to open it.'
                              : 'Enter your passphrase to continue.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 24),
                    if (onPassphrase != null)
                      _PassphraseField(busy: busy, onSubmit: onPassphrase!)
                    else
                      FilledButton.icon(
                        onPressed: busy ? null : onUnlock,
                        icon: const Icon(Icons.fingerprint),
                        label: const Text('Unlock'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PassphraseField extends StatefulWidget {
  const _PassphraseField({required this.busy, required this.onSubmit});
  final bool busy;
  final ValueChanged<String> onSubmit;

  @override
  State<_PassphraseField> createState() => _PassphraseFieldState();
}

class _PassphraseFieldState extends State<_PassphraseField> {
  final _passphrase = TextEditingController();

  @override
  void dispose() {
    _passphrase.dispose();
    super.dispose();
  }

  void _submit() => widget.onSubmit(_passphrase.text);

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 400),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _passphrase,
          obscureText: true,
          autofocus: true,
          onSubmitted: (_) => _submit(),
          decoration: const InputDecoration(labelText: 'Passphrase'),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: widget.busy ? null : _submit,
          child: Text(widget.busy ? 'Checking…' : 'Unlock'),
        ),
      ],
    ),
  );
}
