import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../models/ledger.dart';

class DriveRevision {
  DriveRevision(
    this.fileId,
    this.version,
    this.parents,
    this.createdAt,
    this.people,
    this.entries,
  );
  final String fileId, version;
  final Set<String> parents;
  final DateTime createdAt;
  final int people, entries;

  static List<DriveRevision> heads(List<DriveRevision> all) {
    final parents = {for (final r in all) ...r.parents};
    return all.where((r) => !parents.contains(r.version)).toList();
  }

  /// Old clients infer heads solely from direct parent references. Removing a
  /// middle snapshot would promote its retained parent to a false head. Only
  /// offer the oldest contiguous prefix of a single validated linear history.
  static List<DriveRevision> cleanupCandidates(
    List<DriveRevision> all,
    DateTime now,
  ) {
    if (all.length <= 20) return [];
    final byVersion = {for (final r in all) r.version: r};
    final tips = heads(all);
    if (tips.length != 1 || byVersion.length != all.length) return [];
    final newestFirst = <DriveRevision>[];
    final visited = <String>{};
    DriveRevision? node = tips.single;
    while (node != null) {
      if (!visited.add(node.version) || node.parents.length > 1) return [];
      newestFirst.add(node);
      node = byVersion[node.parents.firstOrNull];
    }
    if (newestFirst.length != all.length) return [];
    final keep = newestFirst.take(20).map((r) => r.version).toSet();
    final days = <DateTime>{}, months = <DateTime>{};
    final today = now.toUtc();
    final firstDay = DateTime.utc(today.year, today.month, today.day - 29);
    final firstMonth = DateTime.utc(today.year, today.month - 11);
    for (final r in newestFirst) {
      final d = r.createdAt.toUtc();
      final day = DateTime.utc(d.year, d.month, d.day);
      final month = DateTime.utc(d.year, d.month);
      if (!day.isBefore(firstDay) && days.add(day)) keep.add(r.version);
      if (!month.isBefore(firstMonth) && months.add(month)) keep.add(r.version);
    }
    return newestFirst.reversed
        .takeWhile((r) => !keep.contains(r.version))
        .toList();
  }
}

/// Google needs a tap before the app may use Drive again (on the web, after a
/// reload or when the hour-long access token expires).
class DriveNeedsTap implements Exception {
  const DriveNeedsTap();
  @override
  String toString() => 'Tap to resume Google Drive backups.';
}

class DriveConflict implements Exception {
  DriveConflict(this.heads);
  final List<DriveRevision> heads;
  @override
  String toString() =>
      'Drive has a different backup. Both copies are safe. Review them in Settings → Google Drive.';
}

/// Immutable backup files: even simultaneous first uploads on two devices
/// cannot overwrite each other. Parent versions expose competing branches.
class DriveBackup {
  DriveBackup(
    this.owner,
    this.email,
    this.headers, {
    this.clearToken,
    http.Client? client,
  }) : _client = client ?? http.Client();
  static const scope = 'https://www.googleapis.com/auth/drive.appdata';
  final String owner, email;
  final Future<Map<String, String>> Function(bool interactive) headers;
  final Future<void> Function(String token)? clearToken;
  String? _verifiedBearer;
  final http.Client _client;
  static const _timeout = Duration(seconds: 45);

  void close() => _client.close();

  /// [Uri.https] would escape the encoded ID a second time, so the address is
  /// parsed from text instead.
  static Uri _fileUri(String fileId, {String query = ''}) => Uri.parse(
    'https://www.googleapis.com/drive/v3/files/'
    '${Uri.encodeComponent(fileId)}$query',
  );

  Future<Map<String, dynamic>> _response(http.Response response) async {
    if (response.statusCode == 401) {
      final bearer =
          response.request?.headers['Authorization'] ?? _verifiedBearer;
      _verifiedBearer = null;
      if (bearer != null) {
        await clearToken?.call(bearer.substring('Bearer '.length));
      }
      throw const DriveNeedsTap();
    }
    if (response.statusCode == 403) {
      throw StateError(
        'Drive denied access. Check available storage and permissions, then reconnect if needed.',
      );
    }
    if (response.statusCode == 204) return {};
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Google Drive returned ${response.statusCode}. Check your connection and Drive access, then try again.',
      );
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<Map<String, String>> _authorized() async {
    final auth = await headers(false);
    final bearer = auth['Authorization'];
    if (bearer == null) throw StateError('Missing Drive authorization.');
    if (bearer != _verifiedBearer) {
      final uri = Uri.https('www.googleapis.com', '/drive/v3/about', {
        'fields': 'user(emailAddress)',
      });
      final about = await _response(
        await _client.get(uri, headers: auth).timeout(_timeout),
      );
      if ((about['user']['emailAddress'] as String).toLowerCase() !=
          email.toLowerCase()) {
        await clearToken?.call(bearer.substring('Bearer '.length));
        throw StateError('Choose the Drive account for $email.');
      }
      _verifiedBearer = bearer;
    }
    return auth;
  }

  Future<List<DriveRevision>> list() async {
    final auth = await _authorized();
    final results = <DriveRevision>[];
    String? page;
    do {
      final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
        'spaces': 'appDataFolder',
        'q': "trashed = false and appProperties has { key='format' and value='iou-ledger-1' }",
        'fields': 'nextPageToken,files(id,createdTime,appProperties)',
        'orderBy': 'createdTime desc',
        'pageSize': '100',
        if (page != null) 'pageToken': page,
      });
      final data = await _response(
        await _client.get(uri, headers: auth).timeout(_timeout),
      );
      for (final file in data['files'] as List) {
        final props = Map<String, String>.from(file['appProperties'] as Map);
        results.add(
          DriveRevision(
            file['id'],
            props['version']!,
            {
              for (final e in props.entries)
                if (e.key.startsWith('parent_')) e.value,
            },
            DateTime.parse(file['createdTime']).toLocal(),
            int.parse(props['people']!),
            int.parse(props['entries']!),
          ),
        );
      }
      page = data['nextPageToken'] as String?;
    } while (page != null);
    return results;
  }

  static const _cleanupBatch = 5;

  /// Deletes only the exact reviewed prefix, oldest first. Rechecks the graph
  /// before every batch so a failed or interrupted cleanup is safe to review
  /// again, without listing every file for each deletion.
  Future<void> cleanup(List<DriveRevision> reviewed) async {
    if (reviewed.isEmpty) return;
    final heads = DriveRevision.heads(await list());
    if (heads.length != 1) {
      throw StateError('Review the competing backups first.');
    }
    // Confirm the copy retained as current can actually be restored.
    await download(heads.single, owner);
    for (var done = 0; done < reviewed.length; done += _cleanupBatch) {
      final batch = reviewed.skip(done).take(_cleanupBatch).toList();
      final current = await list();
      final tips = DriveRevision.heads(current);
      if (tips.length != 1 || tips.single.fileId != heads.single.fileId) {
        throw StateError('Drive history changed. Review cleanup again.');
      }
      final oldest = DriveRevision.cleanupCandidates(
        current,
        DateTime.now(),
      ).take(_cleanupBatch).toList();
      for (final (i, r) in batch.indexed) {
        if (i >= oldest.length ||
            oldest[i].fileId != r.fileId ||
            oldest[i].version != r.version) {
          throw StateError('Drive history changed. Review cleanup again.');
        }
      }
      // One after another, oldest first: stopping anywhere leaves a history
      // without gaps.
      for (final r in batch) {
        await _response(
          await _client
              .delete(_fileUri(r.fileId), headers: await _authorized())
              .timeout(_timeout),
        );
      }
    }
  }

  Future<void> upload(Ledger book, String version, Set<String> parents) async {
    final boundary = const Uuid().v4();
    final metadata = {
      'name': 'iou-$version.json',
      'parents': ['appDataFolder'],
      'appProperties': {
        'format': 'iou-ledger-1',
        'version': version,
        'people': '${book.people.length}',
        'entries': '${book.entries.length}',
        for (final (index, parent) in parents.indexed) 'parent_$index': parent,
      },
    };
    final contents = jsonEncode({
      'owner': owner,
      'version': version,
      'book': book.toJson(),
    });
    final body =
        '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n${jsonEncode(metadata)}\r\n'
        '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$contents\r\n--$boundary--';
    final uri = Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
      'uploadType': 'multipart',
      'fields': 'id',
    });
    await _response(
      await _client
          .post(
            uri,
            headers: {
              ...await _authorized(),
              'Content-Type': 'multipart/related; boundary=$boundary',
            },
            body: utf8.encode(body),
          )
          .timeout(_timeout),
    );
  }

  /// Backups belong to the Google account [owner]; their contents are
  /// restored into the device ledger owned by [ledgerOwner].
  Future<Ledger> download(DriveRevision revision, String ledgerOwner) async {
    final uri = _fileUri(revision.fileId, query: '?alt=media');
    final data = await _response(
      await _client.get(uri, headers: await _authorized()).timeout(_timeout),
    );
    if (data['owner'] != owner || data['version'] != revision.version) {
      throw const FormatException('Backup account or version does not match.');
    }
    final book = Ledger.fromJson(data['book'], ledgerOwner, adopt: true);
    if (book.people.length != revision.people ||
        book.entries.length != revision.entries) {
      throw const FormatException('Backup contents do not match the preview.');
    }
    return book;
  }
}
