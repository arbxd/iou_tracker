import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/services/app_lock.dart';
import 'package:iou_tracker/services/ledger_vault.dart';
import 'package:iou_tracker/widgets/app_lock_gate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuth implements DeviceAuth {
  bool available = true;
  final results = <UnlockResult>[];
  final reasons = <String>[];

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<UnlockResult> authenticate(String reason) async {
    reasons.add(reason);
    return results.isEmpty ? UnlockResult.unlocked : results.removeAt(0);
  }
}

class _Record implements VaultRecordStore {
  String? value;
  @override
  String? read() => value;
  @override
  void write(String? next) => value = next;
}

void main() {
  late _FakeAuth auth;
  var now = DateTime(2026, 12, 13, 10);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLock.reset();
    auth = _FakeAuth();
    AppLock.auth = auth;
    AppLock.clock = () => now;
  });
  tearDown(AppLock.reset);

  // As on Android, the only platform with the lock. Widget tests must not
  // leave the override set, so it is only on while loading.
  Future<void> load() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await AppLock.load();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => AppLockGate(child: child!),
      home: const Scaffold(body: Text('Balances')),
    ),
  );

  group('turning it on', () {
    test('needs a phone screen lock', () async {
      auth.available = false;
      expect(await AppLock.enable(), contains('Set up a screen lock'));
      expect(AppLock.enabled.value, isFalse);
      expect(auth.reasons, isEmpty);
    });

    test(
      'needs one successful check, so a broken setup is never saved',
      () async {
        auth.results.add(UnlockResult.cancelled);
        expect(await AppLock.enable(), 'App lock was not turned on.');
        expect(AppLock.enabled.value, isFalse);

        expect(await AppLock.enable(), isNull);
        expect(AppLock.enabled.value, isTrue);
        expect(AppLock.locked.value, isFalse, reason: 'no lock right after');
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('app_lock'), isTrue);
      },
    );
  });

  test('the recent-apps preview is blank while the lock is on', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final calls = <Object?>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('iou_tracker/privacy');
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'setRecentsPreview') calls.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<void> settle() => Future<void>.delayed(Duration.zero);
    await AppLock.enable();
    await settle();
    expect(calls, [false]);
    SharedPreferences.setMockInitialValues({'app_lock': true});
    await load();
    await settle();
    expect(calls, [false, false], reason: 'applied again at start-up');
    await AppLock.disable();
    await settle();
    expect(calls, [false, false, true]);
  });

  test('locks at start-up only when it is on', () async {
    await load();
    expect(AppLock.locked.value, isFalse);

    SharedPreferences.setMockInitialValues({'app_lock': true});
    await load();
    expect(AppLock.locked.value, isTrue);
  });

  test('locks again only after 30 seconds away', () async {
    await AppLock.enable();
    AppLock.left();
    now = now.add(const Duration(seconds: 29));
    AppLock.returned();
    expect(AppLock.locked.value, isFalse);

    AppLock.left();
    now = now.add(const Duration(seconds: 30));
    AppLock.returned();
    expect(AppLock.locked.value, isTrue);
  });

  test('the phone PIN screen during a check does not relock', () async {
    await AppLock.enable();
    AppLock.locked.value = true;
    auth.results.add(UnlockResult.unlocked);
    final unlocking = AppLock.unlock();
    AppLock.left(); // the system PIN screen covers the app
    now = now.add(const Duration(minutes: 2));
    await unlocking;
    AppLock.returned();
    expect(AppLock.locked.value, isFalse);
  });

  test('a phone with no screen lock any more is never locked out', () async {
    await AppLock.enable();
    AppLock.locked.value = true;
    auth.available = false;
    expect(await AppLock.unlock(), UnlockResult.unavailable);
    expect(AppLock.locked.value, isFalse);
    expect(AppLock.enabled.value, isFalse);
  });

  testWidgets('the lock screen covers the app until the check passes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app_lock': true});
    await load();
    auth.results.add(UnlockResult.cancelled);
    await pumpApp(tester);
    await tester.pumpAndSettle();

    // Asked once automatically; a cancel leaves it locked with a button.
    expect(auth.reasons, ['Unlock IOU Tracker']);
    expect(find.text('IOU Tracker is locked'), findsOneWidget);
    expect(find.text('Balances').hitTestable(), findsNothing);

    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(auth.reasons, hasLength(2));
    expect(find.text('IOU Tracker is locked'), findsNothing);
    expect(find.text('Balances').hitTestable(), findsOneWidget);
  });

  testWidgets('too many attempts says so and keeps it locked', (tester) async {
    SharedPreferences.setMockInitialValues({'app_lock': true});
    await load();
    auth.results.add(UnlockResult.lockedOut);
    await pumpApp(tester);
    await tester.pumpAndSettle();

    expect(
      find.text('Too many attempts. Try again in a moment.'),
      findsOneWidget,
    );
    expect(find.text('IOU Tracker is locked'), findsOneWidget);
  });

  testWidgets('relocks after time away and asks again', (tester) async {
    await AppLock.enable();
    await pumpApp(tester);
    expect(find.text('IOU Tracker is locked'), findsNothing);

    auth.results.add(UnlockResult.cancelled);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = now.add(const Duration(minutes: 5));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('IOU Tracker is locked'), findsOneWidget);
    expect(auth.reasons.last, 'Unlock IOU Tracker');
  });

  group('on the web', () {
    Future<void> openVault() async {
      final vault = LedgerVault(
        newDatabaseFactoryMemory(),
        _Record(),
        iterations: 10,
      );
      AppLock.vault = vault;
      await AppLock.load();
      await vault.create('correct horse');
    }

    test('it is on by default and can be turned off', () async {
      await openVault();
      expect(AppLock.supported, isTrue);
      expect(AppLock.enabled.value, isTrue);
      expect(AppLock.locked.value, isFalse, reason: 'just unlocked the ledger');

      await AppLock.disable();
      await AppLock.load();
      expect(AppLock.enabled.value, isFalse);
      AppLock.active();
      now = now.add(const Duration(hours: 1));
      AppLock.lockIfIdle();
      expect(AppLock.locked.value, isFalse);
      expect(await AppLock.enable(), isNull);
      expect(AppLock.enabled.value, isTrue);
    });

    test('never locks before the ledger has been opened', () async {
      AppLock.vault = LedgerVault(newDatabaseFactoryMemory(), _Record());
      await AppLock.load();
      AppLock.active();
      now = now.add(const Duration(hours: 1));
      AppLock.lockIfIdle();
      expect(AppLock.locked.value, isFalse);
    });

    testWidgets('locks after five idle minutes; the passphrase reopens it', (
      tester,
    ) async {
      await tester.runAsync(openVault);
      await pumpApp(tester);

      // Activity starts the five minutes again.
      await tester.tap(find.text('Balances'));
      now = now.add(const Duration(minutes: 4));
      await tester.tap(find.text('Balances'));
      now = now.add(const Duration(minutes: 4));
      await tester.pump(const Duration(seconds: 15));
      expect(AppLock.locked.value, isFalse);

      now = now.add(const Duration(minutes: 1));
      await tester.pump(const Duration(seconds: 15));
      await tester.pump();
      expect(find.text('IOU Tracker is locked'), findsOneWidget);
      expect(find.text('Balances').hitTestable(), findsNothing);
      expect(auth.reasons, isEmpty, reason: 'no phone check on the web');

      Future<void> enter(String passphrase) async {
        await tester.enterText(find.byType(TextField), passphrase);
        await tester.runAsync(() async {
          await tester.tap(find.text('Unlock'));
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await tester.pump();
      }

      await enter('wrong horse');
      expect(find.textContaining('not right'), findsOneWidget);
      expect(AppLock.locked.value, isTrue);
      await enter('correct horse');
      expect(find.text('IOU Tracker is locked'), findsNothing);
      expect(find.text('Balances').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
