import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'secure_storage.dart';

/// Remembers which Google account backs up this device, in the platform's
/// secret store, which Android leaves out of its own device backups.
class GoogleAccountStore {
  const GoogleAccountStore([this._storage = secureStorage]);
  final FlutterSecureStorage _storage;

  static const _idKey = 'google_id';
  static const _emailKey = 'google_email';

  /// The saved account. The ID stays without an email after disconnecting,
  /// so reconnecting the same account keeps its backup history.
  Future<({String? id, String? email})> read() async {
    // Up to 1.0.9 these were plain settings: move them, and keep using them
    // there if the secret store cannot take them yet.
    final prefs = await SharedPreferences.getInstance();
    final oldId = prefs.getString(_idKey),
        oldEmail = prefs.getString(_emailKey);
    if (oldId != null || oldEmail != null) {
      try {
        await _set(_idKey, oldId);
        await _set(_emailKey, oldEmail);
      } catch (_) {
        return (id: oldId, email: oldEmail);
      }
      await _forgetOld(prefs);
      return (id: oldId, email: oldEmail);
    }
    return (
      id: await _storage.read(key: _idKey),
      email: await _storage.read(key: _emailKey),
    );
  }

  Future<void> save(String id, String email) async {
    await _set(_idKey, id);
    await _set(_emailKey, email);
    await _forgetOld(await SharedPreferences.getInstance());
  }

  Future<void> forgetEmail() async {
    await (await SharedPreferences.getInstance()).remove(_emailKey);
    await _set(_emailKey, null);
  }

  Future<void> _set(String key, String? value) =>
      _storage.write(key: key, value: value);

  Future<void> _forgetOld(SharedPreferences prefs) async {
    await prefs.remove(_idKey);
    await prefs.remove(_emailKey);
  }
}
