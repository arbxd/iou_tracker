import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'drive_backup.dart';
import 'ledger_controller.dart';
import 'local_ledger_store.dart';

final accounts = Accounts();

/// The Google account that backs up this device's ledger.
class GoogleUser {
  const GoogleUser(this.id, this.email);
  final String id, email;
}

/// The ledger always lives on this device and opens straight away. Turning on
/// Google backup signs in and grants Drive access in one flow; turning it off
/// keeps the device data.
class Accounts extends ChangeNotifier {
  static const webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const deviceOwner = 'device';
  static bool get supportsGoogle =>
      webClientId.isNotEmpty &&
      (kIsWeb || defaultTargetPlatform == TargetPlatform.android);

  // On the web there is no separate sign-in: one authorization popup
  // identifies the account and grants Drive access together.
  static const _webScopes = ['openid', 'email', DriveBackup.scope];
  static const _idKey = 'google_id';
  static const _emailKey = 'google_email';

  late final LedgerController ledger;
  GoogleUser? google;
  SharedPreferences? _prefs;
  Future<void>? _sdkReady;

  Future<void> start() async {
    ledger = LedgerController(LocalLedgerStore(deviceOwner));
    unawaited(ledger.refresh());
    if (!supportsGoogle) return;
    final prefs = _prefs = await SharedPreferences.getInstance();
    _initializeGoogle().ignore();
    final id = prefs.getString(_idKey), email = prefs.getString(_emailKey);
    if (id != null && email != null) {
      google = GoogleUser(id, email);
      await ledger.connectDrive(_driveFor(google!));
    }
  }

  Future<void> _initializeGoogle() => _sdkReady ??= GoogleSignIn.instance
          .initialize(
              clientId: kIsWeb ? webClientId : null,
              serverClientId: kIsWeb ? null : webClientId)
          .catchError((Object error, StackTrace stack) {
        _sdkReady = null;
        Error.throwWithStackTrace(error, stack);
      });

  /// Signs in and grants Drive access. Call it straight from a tap: browsers
  /// only allow the Google popup in response to one.
  Future<GoogleUser> connectGoogle() async {
    await _initializeGoogle();
    final GoogleUser user;
    if (kIsWeb) {
      final token = await GoogleSignIn.instance.authorizationClient
          .authorizeScopes(_webScopes);
      user = await _whoIs(token.accessToken);
    } else {
      final account = await GoogleSignIn.instance
          .authenticate(scopeHint: const [DriveBackup.scope]);
      await account.authorizationClient
          .authorizeScopes(const [DriveBackup.scope]);
      user = GoogleUser(account.id, account.email);
    }
    final prefs = _prefs!;
    final previous = prefs.getString(_idKey);
    await prefs.remove(_emailKey);
    await ledger.connectDrive(_driveFor(user), newAccount: previous != user.id);
    await prefs.setString(_idKey, user.id);
    await prefs.setString(_emailKey, user.email);
    google = user;
    notifyListeners();
    return user;
  }

  Future<void> disconnectGoogle() async {
    // The ID stays, so reconnecting the same account keeps its backup history.
    await _prefs!.remove(_emailKey);
    google = null;
    await ledger.connectDrive(null);
    notifyListeners();
    try {
      await _initializeGoogle();
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Already disconnected here; ending the Google session is best effort.
    }
  }

  static Future<GoogleUser> _whoIs(String token) async {
    final response = await http.get(
        Uri.https('openidconnect.googleapis.com', '/v1/userinfo'),
        headers: {
          'Authorization': 'Bearer $token'
        }).timeout(const Duration(seconds: 45));
    if (response.statusCode != 200) {
      throw StateError(
          'Could not read your Google account (${response.statusCode}).');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return GoogleUser(data['sub'] as String, data['email'] as String);
  }

  /// Drive token for the saved account on Android. It asks Google's
  /// authorization API for that account by email instead of signing in again:
  /// sign-in shows an account picker whenever it cannot auto-select (several
  /// accounts on the phone), which popped up on every launch.
  static Future<GoogleSignInClientAuthorization?> _androidToken(
      GoogleUser user, bool interactive) async {
    final tokens = await GoogleSignInPlatform.instance
        .clientAuthorizationTokensForScopes(
            ClientAuthorizationTokensForScopesParameters(
                request: AuthorizationRequestDetails(
                    scopes: const [DriveBackup.scope],
                    userId: user.id,
                    email: user.email,
                    promptIfUnauthorized: interactive)));
    return tokens == null
        ? null
        : GoogleSignInClientAuthorization(accessToken: tokens.accessToken);
  }

  DriveBackup _driveFor(GoogleUser user) =>
      DriveBackup(user.id, user.email, (interactive) async {
        final prefs = _prefs!;
        await prefs.reload();
        if (google?.id != user.id ||
            prefs.getString(_idKey) != user.id ||
            prefs.getString(_emailKey) != user.email) {
          throw StateError('Google account changed.');
        }
        await _initializeGoogle();
        final GoogleSignInClientAuthorization? token;
        if (kIsWeb) {
          final client = GoogleSignIn.instance.authorizationClient;
          token = interactive
              ? await client.authorizeScopes(_webScopes)
              : await client.authorizationForScopes(_webScopes);
        } else {
          token = await _androidToken(user, interactive);
        }
        if (token == null) throw const DriveNeedsTap();
        return {'Authorization': 'Bearer ${token.accessToken}'};
      },
          clearToken: (token) => GoogleSignIn.instance.authorizationClient
              .clearAuthorizationToken(accessToken: token));
}
