import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iou_tracker/services/drive_backup.dart';
import 'package:iou_tracker/services/ledger_controller.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  final files = <String, Map<String, dynamic>>{};
  final content = <String, String>{};
  const email = 'demo@example.test';
  String authorizedEmail = email;
  int nextFile = 0, listings = 0;
  int? downloadError, uploadError;
  bool loseUploadResponse = false;
  Completer<void>? downloadStarted, resumeDownload;
  Completer<void>? uploadStarted, resumeUpload;
  http.Response json(Object value) =>
      http.Response.bytes(utf8.encode(jsonEncode(value)), 200);
  Future<http.Response> driveApi(http.Request request) async {
    expect(request.headers['Authorization'], 'Bearer test');
    if (request.url.path == '/drive/v3/about') {
      return json({
        'user': {'emailAddress': authorizedEmail},
      });
    }
    if (request.method == 'POST') {
      expect(request.url.queryParameters['uploadType'], 'multipart');
      final boundary = request.headers['content-type']!.split('boundary=').last;
      final parts = utf8.decode(request.bodyBytes).split('--$boundary');
      final meta = jsonDecode(parts[1].split('\r\n\r\n').last.trim());
      expect(meta['parents'], ['appDataFolder']);
      final id = 'file-${nextFile++}';
      if (uploadStarted != null && !uploadStarted!.isCompleted) {
        uploadStarted!.complete();
      }
      await resumeUpload?.future;
      if (uploadError != null) return http.Response('', uploadError!);
      files[id] = {
        'id': id,
        'createdTime': DateTime.now().toUtc().toIso8601String(),
        'appProperties': meta['appProperties'],
      };
      content[id] = parts[2].split('\r\n\r\n').last.trim();
      if (loseUploadResponse) throw http.ClientException('connection lost');
      return json({'id': id});
    }
    if (request.url.path == '/drive/v3/files') {
      listings++;
      expect(request.url.queryParameters['spaces'], 'appDataFolder');
      return json({'files': files.values.toList()});
    }
    if (request.method == 'DELETE') {
      files.remove(request.url.pathSegments.last);
      return http.Response('', 204);
    }
    if (downloadError != null) return http.Response('', downloadError!);
    downloadStarted?.complete();
    await resumeDownload?.future;
    expect(request.url.queryParameters['alt'], 'media');
    return http.Response.bytes(
      utf8.encode(content[request.url.pathSegments.last]!),
      200,
    );
  }

  Future<LedgerController> device() async {
    final db = await newDatabaseFactoryMemory().openDatabase('ledger');
    final drive = DriveBackup(
      '123',
      email,
      (_) async => {'Authorization': 'Bearer test'},
      client: MockClient(driveApi),
    );
    final ledger = LedgerController(
      LocalLedgerStore('device', database: Future.value(db)),
      drive: drive,
    );
    addTearDown(() async {
      ledger.dispose();
      await db.close();
    });
    await ledger.refresh();
    return ledger;
  }

  setUp(() {
    files.clear();
    content.clear();
    authorizedEmail = email;
    uploadStarted = resumeUpload = downloadStarted = resumeDownload = null;
    downloadError = uploadError = null;
    loseUploadResponse = false;
  });

  test('two devices must review competing changes; both previous copies remain restorable', () async {
    final first = await device();
    await first.addPerson(name: 'Asha', avatarColorIndex: 0);
    await first.backUp();
    final second = await device();
    final original = (await second.drive!.list()).single;
    await second.restore(original, 'empty');
    await first.addPerson(name: 'Bo', avatarColorIndex: 1);
    await first.backUp();
    await second.addPerson(name: 'Di', avatarColorIndex: 1);
    await expectLater(second.backUp(), throwsA(isA<DriveConflict>()));
    expect(second.book.people.values.map((p) => p.name), contains('Di'));
    expect(files.length, 2);
    await second.backUp(reviewedHeads: {first.snapshot!.version});
    final all = await first.drive!.list();
    expect(DriveRevision.heads(all).single.version, second.snapshot!.version);
    expect(all.length, 3);
    await first.restore(
      DriveRevision.heads(all).single,
      first.snapshot!.version,
    );
    expect(first.book.people.values.map((p) => p.name), ['Asha', 'Di']);
  });

  test('local changes can finish during a slow upload and are never marked as backed up prematurely', () async {
    final ledger = await device();
    await ledger.addPerson(name: 'Asha', avatarColorIndex: 0);
    final first = ledger.snapshot!.version;
    uploadStarted = Completer();
    resumeUpload = Completer();
    final uploading = ledger.backUp();
    await uploadStarted!.future;
    await ledger.addPerson(name: 'Bo', avatarColorIndex: 1);
    resumeUpload!.complete();
    await uploading;
    expect(ledger.snapshot!.backedUpVersion, first);
    expect(ledger.snapshot!.version, isNot(first));
    expect(ledger.book.people.length, 2);
  });

  test(
    'Drive must belong to signed-in account before data can leave the device',
    () async {
      authorizedEmail = 'someone-else@example.test';
      final ledger = await device();
      await expectLater(ledger.backUp(), throwsStateError);
      expect(files, isEmpty);
    },
  );

  test('two simultaneous first backups are kept, and a resolution must cover both heads', () async {
    final first = await device();
    final second = await device();
    await first.addPerson(name: 'Asha', avatarColorIndex: 0);
    await second.addPerson(name: 'Bo', avatarColorIndex: 0);
    uploadStarted = Completer();
    resumeUpload = Completer();
    final firstUpload = first.backUp();
    await uploadStarted!.future;
    uploadStarted = Completer();
    final secondUpload = second.backUp();
    await uploadStarted!.future;
    resumeUpload!.complete();
    await Future.wait([firstUpload, secondUpload]);
    final heads = DriveRevision.heads(await first.drive!.list());
    expect(heads.length, 2);
    await expectLater(
      first.backUp(reviewedHeads: {heads.first.version}),
      throwsA(isA<DriveConflict>()),
    );
    await first.backUp(reviewedHeads: heads.map((h) => h.version).toSet());
    final versions = await first.drive!.list();
    expect(versions.length, 3);
    expect(DriveRevision.heads(versions).single.parents.length, 2);
  });

  test('a malformed backup cannot replace local data', () async {
    final ledger = await device();
    await ledger.addPerson(name: 'Asha', avatarColorIndex: 0);
    await ledger.backUp();
    final version = ledger.snapshot!.version;
    final revision = (await ledger.drive!.list()).single;
    content[revision.fileId] = jsonEncode({
      'owner': 'different-account',
      'version': version,
      'book': ledger.book.toJson(),
    });
    await expectLater(ledger.restore(revision, version), throwsFormatException);
    content[revision.fileId] = jsonEncode({
      'owner': '123',
      'version': version,
      'book': {...ledger.book.toJson(), 'people': []},
    });
    await expectLater(ledger.restore(revision, version), throwsFormatException);
    expect(ledger.snapshot!.version, version);
    expect(ledger.book.people.values.single.name, 'Asha');
  });

  test('disconnecting keeps device data; another Google account reviews its own backups first', () async {
    final ledger = await device();
    await ledger.addPerson(name: 'Asha', avatarColorIndex: 0);
    await ledger.backUp();
    expect(ledger.hasUnbackedChanges, isFalse);

    await ledger.connectDrive(null);
    expect(ledger.drive, isNull);
    await ledger.addPerson(name: 'Bo', avatarColorIndex: 1);
    await ledger.backUp(); // no-op without Google
    expect(ledger.book.people.length, 2);
    expect(files.length, 1);

    // Another account whose Drive already holds a backup from account 123.
    await ledger.connectDrive(
      DriveBackup(
        '456',
        email,
        (_) async => {'Authorization': 'Bearer test'},
        client: MockClient(driveApi),
      ),
      newAccount: true,
    );
    expect(ledger.snapshot!.backedUpVersion, isNull);
    await expectLater(ledger.backUp(), throwsA(isA<DriveConflict>()));
    expect(files.length, 1);
  });

  test(
    'a backup made before device ledgers restores into this device',
    () async {
      final ledger = await device();
      await ledger.addPerson(name: 'Asha', avatarColorIndex: 0);
      await ledger.backUp();
      final revision = (await ledger.drive!.list()).single;
      final book = ledger.book.toJson();
      for (final p in book['people'] as List) {
        p['user_id'] = '123'; // v1.0.2 keyed people by Google account
      }
      content[revision.fileId] = jsonEncode({
        'owner': '123',
        'version': revision.version,
        'book': book,
      });
      final fresh = await device();
      await fresh.restore(revision, 'empty');
      expect(fresh.book.people.values.single.userId, 'device');
      expect(fresh.book.people.values.single.name, 'Asha');
    },
  );

  test(
    'when Google needs a tap, backups pause until the user resumes them',
    () async {
      var granted = false;
      final db = await newDatabaseFactoryMemory().openDatabase('tap');
      final ledger = LedgerController(
        LocalLedgerStore('device', database: Future.value(db)),
        drive: DriveBackup('123', email, (interactive) async {
          if (interactive) granted = true;
          if (!granted) throw const DriveNeedsTap();
          return {'Authorization': 'Bearer test'};
        }, client: MockClient(driveApi)),
      );
      addTearDown(() async {
        ledger.dispose();
        await db.close();
      });
      await ledger.refresh();
      await ledger.addPerson(name: 'Asha', avatarColorIndex: 0);
      await expectLater(ledger.backUp(), throwsA(isA<DriveNeedsTap>()));
      expect(files, isEmpty);
      await ledger.resumeBackup();
      expect(files.length, 1);
      expect(ledger.hasUnbackedChanges, isFalse);
      expect(ledger.backupNeedsTap, isFalse);
    },
  );
  test('upload lost response is recognized on retry; failures leave local edits usable', () async {
    final ledger = await device();
    await ledger.addPerson(name: 'A', avatarColorIndex: 0);
    for (final status in [401, 403, 507]) {
      uploadError = status;
      await expectLater(
        ledger.backUp(),
        throwsA(status == 401 ? isA<DriveNeedsTap>() : isA<StateError>()),
      );
      expect(ledger.backupMessage, isNotNull);
      expect(ledger.hasUnbackedChanges, isTrue);
      expect(files, isEmpty);
    }
    await ledger.addPerson(name: 'B', avatarColorIndex: 0);
    uploadError = null;
    loseUploadResponse = true;
    await expectLater(ledger.backUp(), throwsA(isA<http.ClientException>()));
    expect(files.length, 1);
    await ledger.backUp();
    expect(files.length, 1);
    expect(ledger.hasUnbackedChanges, isFalse);
    expect(ledger.book.people.length, 2);
  });

  test(
    'failed downloads and edits during a restore preserve the local ledger',
    () async {
      final ledger = await device();
      await ledger.addPerson(name: 'A', avatarColorIndex: 0);
      await ledger.backUp();
      final revision = (await ledger.drive!.list()).single;
      downloadError = 503;
      await expectLater(
        ledger.restore(revision, ledger.snapshot!.version),
        throwsStateError,
      );
      downloadError = null;
      downloadStarted = Completer();
      resumeDownload = Completer();
      final restoring = ledger.restore(revision, ledger.snapshot!.version);
      await downloadStarted!.future;
      await ledger.addPerson(name: 'B', avatarColorIndex: 1);
      resumeDownload!.complete();
      await expectLater(restoring, throwsA(isA<LedgerChanged>()));
      expect(ledger.book.people.length, 2);
      expect(ledger.hasUnbackedChanges, isTrue);
    },
  );

  test('cleanup preserves retained ancestry and stops on changed or competing heads', () async {
    final now = DateTime.now().toUtc();
    for (var i = 0; i < 50; i++) {
      final t = i < 10
          ? DateTime.utc(now.year - 2, 1, i + 1)
          : now.subtract(Duration(days: 49 - i));
      files['f$i'] = {
        'id': 'f$i',
        'createdTime': t.toIso8601String(),
        'appProperties': {
          'version': 'v$i',
          'entries': '0',
          'people': '0',
          if (i > 0) 'parent_0': 'v${i - 1}',
        },
      };
    }
    final ledger = await device();
    final drive = ledger.drive!;
    final all = await drive.list();
    final candidates = DriveRevision.cleanupCandidates(all, now);
    expect(candidates.length, greaterThanOrEqualTo(10));
    expect(candidates.length, lessThanOrEqualTo(20));
    files['branch'] = {
      ...files['f49']!,
      'id': 'branch',
      'appProperties': {
        'version': 'other',
        'parent_0': 'v3',
        'people': '0',
        'entries': '0',
      },
    };
    expect(DriveRevision.cleanupCandidates(await drive.list(), now), isEmpty);
    await expectLater(drive.cleanup(candidates), throwsStateError);
    expect(files.length, 51);
    files.remove('branch');
    content['f49'] = jsonEncode({
      'owner': '123',
      'version': 'v49',
      'book': {'schema': 1, 'people': [], 'entries': []},
    });

    listings = 0;
    await drive.cleanup(candidates);
    expect(listings, 1 + (candidates.length / 5).ceil());
    final kept = await drive.list();
    expect(kept.length, 50 - candidates.length);
    expect(DriveRevision.heads(kept).single.version, 'v49');
    expect(DriveRevision.cleanupCandidates(kept, now), isEmpty);
  });

  test('a file ID cannot change which address is called', () async {
    final called = <Uri>[];
    final drive = DriveBackup(
      '123',
      email,
      (_) async => {'Authorization': 'Bearer test'},
      client: MockClient((request) async {
        called.add(request.url);
        return request.url.path == '/drive/v3/about'
            ? driveApi(request)
            : http.Response('', 404);
      }),
    );
    const id = '../about?alt=x#y z';
    final revision = DriveRevision(id, 'v', {}, DateTime(2026), 0, 0);
    await expectLater(drive.download(revision, 'device'), throwsStateError);
    expect(called.last.pathSegments, ['drive', 'v3', 'files', id]);
    expect(called.last.queryParameters, {'alt': 'media'});
  });
}
