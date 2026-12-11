import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/ledger.dart';
import 'ledger_store.dart';
import 'legacy_ledger.dart';

/// Used only for email accounts and explicitly requested copies to Google.
class SupabaseService implements LedgerStore {
  SupabaseService(this.client, this.owner);
  final SupabaseClient client;
  @override
  final String owner;

  static bool get configured {
    final uri = Uri.tryParse(SupabaseConfig.url);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty &&
        !SupabaseConfig.url.contains('YOUR_PROJECT') &&
        SupabaseConfig.anonKey.isNotEmpty;
  }

  static Future<bool> hasSavedSession() async {
    // The key used by supabase_flutter in v1. Check local storage only;
    // a Google-only sign-in never starts a Supabase client.
    final project = Uri.parse(SupabaseConfig.url).host.split('.').first;
    final storage = SharedPreferencesLocalStorage(
        persistSessionKey: 'sb-$project-auth-token');
    await storage.initialize();
    return storage.hasAccessToken();
  }

  static Future<SupabaseClient> openEmailClient() async =>
      (await Supabase.initialize(
              url: SupabaseConfig.url, publishableKey: SupabaseConfig.anonKey))
          .client;

  @override
  Future<LedgerSnapshot> read() async {
    final Map<String, dynamic> data;
    try {
      data = await client.rpc<Map<String, dynamic>>('iou_read_ledger');
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202') throw const MissingLedgerMigration();
      rethrow;
    }
    final book = data.containsKey('legacy')
        ? convertLegacy(data['legacy'], owner)
        : Ledger.fromJson(data['book'], owner);
    return LedgerSnapshot(book, data['version'] as String);
  }

  @override
  Future<void> save(String expected, LedgerSnapshot next) async {
    final params = {
      'expected': expected,
      'next_version': next.version,
      'next_book': next.book.toJson()
    };
    Future<void> write() async {
      if (client.auth.currentUser?.id != owner) {
        throw StateError('Email account changed.');
      }
      await client.rpc('iou_save_ledger', params: params);
    }

    try {
      try {
        await write();
      } on Exception catch (error) {
        if (error is! TimeoutException && error is! http.ClientException) {
          rethrow;
        }
        // A lost response may be for a committed transaction. Retry its exact version.
        await write();
      }
    } on PostgrestException catch (e) {
      if (e.code == '40001') throw LedgerChanged();
      rethrow;
    }
  }

  /// Authenticate the source independently; never switch the active Google session.
  static Future<({String owner, Ledger book})> readForCopy(
      String email, String password,
      {http.Client? httpClient}) async {
    final source = SupabaseClient(SupabaseConfig.url, SupabaseConfig.anonKey,
        httpClient: httpClient);
    try {
      final auth = await source.auth
          .signInWithPassword(email: email, password: password);
      final owner = auth.user!.id;
      try {
        return (
          owner: owner,
          book: (await SupabaseService(source, owner).read()).book
        );
      } on MissingLedgerMigration {
        // Copying out of an unmodified v1 project requires no SQL deployment.
        // Recheck all pages before accepting a non-transactional REST export.
        final rows = await _readV1(source, owner);
        if (jsonEncode(rows) != jsonEncode(await _readV1(source, owner))) {
          throw LedgerChanged();
        }
        return (owner: owner, book: convertLegacy(rows, owner));
      }
    } finally {
      try {
        if (source.auth.currentSession != null) {
          await source.auth.signOut(scope: SignOutScope.local);
        }
      } finally {
        await source.dispose();
      }
    }
  }

  static Future<Map<String, dynamic>> _readV1(
      SupabaseClient client, String owner) async {
    final rows = <String, List<Map<String, dynamic>>>{};
    for (final table in ['people', 'debts', 'payments']) {
      final result = rows[table] = [];
      for (var start = 0;; start = result.length) {
        var query = client.from(table).select();
        // v1 payments are owner-scoped through their parent by RLS.
        if (table != 'payments') query = query.eq('user_id', owner);
        final page = await query.order('id').range(start, start + 499);
        result.addAll(page);
        if (page.isEmpty) break;
      }
    }
    return rows;
  }
}

class MissingLedgerMigration implements Exception {
  const MissingLedgerMigration();
  @override
  String toString() =>
      'Email accounts need supabase/migrations/002_person_ledger.sql. You can also sign in with Google and copy your existing email account in Settings.';
}
