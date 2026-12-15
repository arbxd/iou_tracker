import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/services/drive_backup.dart';
import 'package:iou_tracker/services/ledger_controller.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Store implements LedgerStore {
  LedgerSnapshot state = LedgerSnapshot(Ledger(), 'empty');
  @override
  String get owner => 'device';
  @override
  Future<LedgerSnapshot> read() async => state;
  @override
  Future<void> save(String expected, LedgerSnapshot next) async => state = next;
}

/// Automatic backups, in widget tests for their fake clock.
void main() {
  var uploads = 0, listings = 0;
  int? failWith;

  Future<http.Response> api(http.Request request) async {
    if (request.url.path == '/drive/v3/about') {
      return http.Response(
        jsonEncode({
          'user': {'emailAddress': 'demo@example.test'},
        }),
        200,
      );
    }
    if (request.method == 'POST') {
      uploads++;
      return http.Response('{"id": "1"}', 200);
    }
    listings++;
    if (failWith != null) return http.Response('', failWith!);
    return http.Response('{"files": []}', 200);
  }

  DriveBackup drive() => DriveBackup(
    '123',
    'demo@example.test',
    (_) async => {'Authorization': 'Bearer test'},
    client: MockClient(api),
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    uploads = listings = 0;
    failWith = null;
  });

  Future<LedgerController> start(WidgetTester tester) async {
    final ledger = LedgerController(_Store(), drive: drive());
    addTearDown(ledger.dispose);
    await ledger.refresh();
    await ledger.addPerson(name: 'Asha', avatarColorIndex: 0);
    return ledger;
  }

  testWidgets('a change is backed up after three seconds', (tester) async {
    final ledger = await start(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(uploads, 0);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(uploads, 1);
    expect(ledger.hasUnbackedChanges, isFalse);
  });

  testWidgets('signing out before the timer fires backs nothing up', (
    tester,
  ) async {
    final ledger = await start(tester);
    await tester.pump(const Duration(seconds: 2));
    await ledger.connectDrive(null);
    await tester.pump(const Duration(minutes: 1));
    expect(listings + uploads, 0);
    expect(ledger.backupMessage, isNull);
  });

  testWidgets('failed backups are retried less and less often', (tester) async {
    failWith = 503;
    final ledger = await start(tester);
    // The wait doubles from 3 seconds and stays at 96.
    for (final (i, wait) in [3, 6, 12, 24, 48, 96, 96].indexed) {
      await tester.pump(Duration(seconds: wait - 1));
      expect(listings, i, reason: 'not before $wait s');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(listings, i + 1);
      expect(ledger.backupMessage, contains('503'));
    }

    failWith = null;
    await tester.pump(const Duration(seconds: 96));
    await tester.pump();
    expect(uploads, 1);
    expect(ledger.backupMessage, isNull);

    // A success resets the wait, and nothing is left to retry.
    listings = 0;
    await tester.pump(const Duration(minutes: 10));
    expect(listings, 0);
    await ledger.addPerson(name: 'Bo', avatarColorIndex: 0);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(listings, 1);
  });

  testWidgets('backups that need the owner are not retried', (tester) async {
    failWith = 401;
    final ledger = await start(tester);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(ledger.backupNeedsTap, isTrue);
    expect(listings, 1);
    await tester.pump(const Duration(minutes: 10));
    expect(listings, 1);
  });
}
