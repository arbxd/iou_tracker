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
}
