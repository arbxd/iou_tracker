import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/services/google_account_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Unavailable extends FlutterSecureStorage {
  const _Unavailable();
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw StateError('secret store unavailable');
}

void main() {
  const store = GoogleAccountStore();
  const storage = FlutterSecureStorage();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('the account is kept out of plain settings', () async {
    await store.save('123', 'demo@example.test');
    expect(await store.read(), (id: '123', email: 'demo@example.test'));
    expect(await storage.readAll(), hasLength(2));
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);

    await store.forgetEmail();
    expect(await store.read(), (id: '123', email: null));
  });

  test('an account saved by an earlier version is moved', () async {
    SharedPreferences.setMockInitialValues({
      'google_id': '123',
      'google_email': 'demo@example.test',
      'theme': 'dark',
    });
    expect(await store.read(), (id: '123', email: 'demo@example.test'));
    expect((await SharedPreferences.getInstance()).getKeys(), {'theme'});
    expect(await store.read(), (id: '123', email: 'demo@example.test'));
  });

  test('backups keep working if the account cannot be moved yet', () async {
    SharedPreferences.setMockInitialValues({
      'google_id': '123',
      'google_email': 'demo@example.test',
    });
    const broken = GoogleAccountStore(_Unavailable());
    expect(await broken.read(), (id: '123', email: 'demo@example.test'));
    expect((await SharedPreferences.getInstance()).getKeys(), hasLength(2));
    expect(await store.read(), (id: '123', email: 'demo@example.test'));
  });
}
