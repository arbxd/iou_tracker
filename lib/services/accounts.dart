import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'drive_backup.dart';
import 'ledger_controller.dart';
import 'local_ledger_store.dart';
import 'supabase_service.dart';

final accounts = Accounts();

class Accounts extends ChangeNotifier {
  static const webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static bool get supportsGoogle =>
      kIsWeb || defaultTargetPlatform == TargetPlatform.android;
  LedgerController? ledger;
  GoogleSignInAccount? _google;
  bool googleReady = false;
  String? googleError;
  String get email =>
      _google?.email ?? _emailClient?.auth.currentUser?.email ?? '';
  SupabaseClient? _emailClient;
  Future<SupabaseClient>? _openingEmail;
  late SharedPreferences _prefs;

  Future<void> start() async {
    _prefs = await SharedPreferences.getInstance();
    final restoreGoogle = _prefs.getBool('restore_google') ?? false;
    if (!restoreGoogle &&
        SupabaseService.configured &&
        (Uri.base.queryParameters.containsKey('code') ||
            Uri.base.fragment.contains('access_token=') ||
            await SupabaseService.hasSavedSession())) {
      await _email();
    }
    if (supportsGoogle && webClientId.isNotEmpty) unawaited(_startGoogle());
  }

  Future<SupabaseClient> _email() => _openingEmail ??= _connectEmail();

  Future<SupabaseClient> _connectEmail() async {
    try {
      final client = _emailClient = await SupabaseService.openEmailClient();
      void emailSession(Session? session) {
        if (_google != null) return;
        final id = session?.user.id;
        if (id == ledger?.owner) return;
        if (id != null) unawaited(_prefs.setBool('restore_google', false));
        _open(
            id == null ? null : LedgerController(SupabaseService(client, id)));
      }

      emailSession(client.auth.currentSession);
      client.auth.onAuthStateChange.listen(
          (state) => emailSession(state.session),
          onError: (Object e) => emailSession(client.auth.currentSession));
      return client;
    } catch (_) {
      _openingEmail = null;
      rethrow;
    }
  }

  Future<void> _startGoogle() async {
    final sdk = GoogleSignIn.instance;
    try {
      await sdk.initialize(
          clientId: kIsWeb ? webClientId : null,
          serverClientId: kIsWeb ? null : webClientId);
      sdk.authenticationEvents.listen((event) {
        if (event is GoogleSignInAuthenticationEventSignIn &&
            _emailClient?.auth.currentSession == null) {
          final user = event.user;
          if (_google?.id == user.id) return;
          _google = user;
          googleError = null;
          unawaited(_prefs.setBool('restore_google', true));
          final drive = DriveBackup(user.id, user.email, (interactive) async {
            if (_google?.id != user.id) {
              throw StateError('Google account changed.');
            }
            final authorization = user.authorizationClient;
            const scopes = [DriveBackup.scope];
            final token = interactive
                ? await authorization.authorizeScopes(scopes)
                : await authorization.authorizationForScopes(scopes);
            if (token == null) {
              throw StateError('Enable Google Drive backup in Settings.');
            }
            return {'Authorization': 'Bearer ${token.accessToken}'};
          },
              clearToken: (token) => user.authorizationClient
                  .clearAuthorizationToken(accessToken: token));
          _open(LedgerController(LocalLedgerStore(user.id), drive: drive));
        } else if (event is GoogleSignInAuthenticationEventSignOut &&
            _google != null) {
          _google = null;
          unawaited(_prefs.setBool('restore_google', false));
          _open(null);
        }
      }, onError: (Object e) {
        googleError = e.toString();
        notifyListeners();
      });
      googleReady = true;
      notifyListeners();
      if (ledger == null && (_prefs.getBool('restore_google') ?? false)) {
        await sdk.attemptLightweightAuthentication();
      }
    } catch (e) {
      googleError = e.toString();
      notifyListeners();
    }
  }

  void _open(LedgerController? next) {
    ledger?.dispose();
    ledger = next;
    notifyListeners();
    if (next != null) unawaited(next.refresh());
  }

  Future<void> signInGoogle() async {
    await GoogleSignIn.instance.authenticate();
  }

  Future<AuthResponse> signIn(String email, String password) async =>
      (await _email())
          .auth
          .signInWithPassword(email: email, password: password);
  Future<AuthResponse> signUp(String email, String password) async =>
      (await _email()).auth.signUp(email: email, password: password);
  Future<void> resetPassword() =>
      _emailClient!.auth.resetPasswordForEmail(email);
  Future<void> signOut() async {
    if (_google != null) {
      await GoogleSignIn.instance.signOut();
    } else {
      await _emailClient!.auth.signOut();
    }
  }
}
