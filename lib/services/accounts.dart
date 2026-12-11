import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'drive_backup.dart';
import 'ledger_controller.dart';
import 'local_ledger_store.dart';

final accounts = Accounts();

/// The ledger always lives on this device. Signing in with Google only adds
/// private Drive backups; signing out keeps the device data.
class Accounts extends ChangeNotifier {
  static const webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const deviceOwner = 'device';
  static bool get supportsGoogle =>
      webClientId.isNotEmpty &&
      (kIsWeb || defaultTargetPlatform == TargetPlatform.android);

  static const _startedKey = 'started';
  static const _googleKey = 'restore_google';
  static const _driveAccountKey = 'drive_account';

  /// Null until the person chooses how to start on the welcome screen.
  LedgerController? ledger;
  GoogleSignInAccount? google;
  bool googleReady = false;
  String? googleError;
  SharedPreferences? _prefs;

  /// True when Google was connected last time, even if it has not
  /// reconnected yet in this session.
  bool get wantsGoogle => _prefs?.getBool(_googleKey) ?? false;

  Future<void> start() async {
    final prefs = _prefs = await SharedPreferences.getInstance();
    if ((prefs.getBool(_startedKey) ?? false) || wantsGoogle) _openLedger();
    if (supportsGoogle) unawaited(_startGoogle());
  }

  void _openLedger() {
    if (ledger != null) return;
    final next = ledger = LedgerController(LocalLedgerStore(deviceOwner));
    notifyListeners();
    unawaited(next.refresh());
  }

  Future<void> useOnThisDevice() async {
    await _prefs!.setBool(_startedKey, true);
    _openLedger();
  }

  Future<void> _startGoogle() async {
    final sdk = GoogleSignIn.instance;
    try {
      await sdk.initialize(
          clientId: kIsWeb ? webClientId : null,
          serverClientId: kIsWeb ? null : webClientId);
      sdk.authenticationEvents.listen((event) async {
        if (event is GoogleSignInAuthenticationEventSignIn) {
          await _connected(event.user);
        } else if (event is GoogleSignInAuthenticationEventSignOut) {
          await _disconnected();
        }
      }, onError: (Object e) {
        googleError = e.toString();
        notifyListeners();
      });
      googleReady = true;
      notifyListeners();
      if (wantsGoogle) await sdk.attemptLightweightAuthentication();
    } catch (e) {
      googleError = e.toString();
      notifyListeners();
    }
  }

  Future<void> _connected(GoogleSignInAccount user) async {
    if (google?.id == user.id) return;
    google = user;
    googleError = null;
    final prefs = _prefs!;
    final previous = prefs.getString(_driveAccountKey);
    await prefs.setBool(_startedKey, true);
    await prefs.setBool(_googleKey, true);
    await prefs.setString(_driveAccountKey, user.id);
    _openLedger();
    notifyListeners();
    await ledger!.connectDrive(_driveFor(user),
        newAccount: previous != null && previous != user.id);
  }

  DriveBackup _driveFor(GoogleSignInAccount user) =>
      DriveBackup(user.id, user.email, (interactive) async {
        if (google?.id != user.id) {
          throw StateError('Google account changed.');
        }
        final authorization = user.authorizationClient;
        const scopes = [DriveBackup.scope];
        final token = interactive
            ? await authorization.authorizeScopes(scopes)
            : await authorization.authorizationForScopes(scopes);
        if (token == null) {
          throw StateError('Allow Google Drive backup in Settings.');
        }
        return {'Authorization': 'Bearer ${token.accessToken}'};
      },
          clearToken: (token) => user.authorizationClient
              .clearAuthorizationToken(accessToken: token));

  /// Native platforms only; the web uses Google's own rendered button.
  Future<void> signInGoogle() => GoogleSignIn.instance.authenticate();

  Future<void> disconnectGoogle() async {
    await GoogleSignIn.instance.signOut();
    await _disconnected();
  }

  Future<void> _disconnected() async {
    if (google == null) return;
    google = null;
    await _prefs!.setBool(_googleKey, false);
    await ledger?.connectDrive(null);
    notifyListeners();
  }
}
