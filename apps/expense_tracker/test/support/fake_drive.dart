import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:expense_tracker/src/core/platform/bounded_https.dart';
import 'package:expense_tracker/src/features/backup/model/drive_backup.dart';
import 'package:flutter_test/flutter_test.dart';

typedef DriveSent = ({String method, Uri url, Map<String, String> headers});

/// A file kept on the fake Drive.
final class DriveRow {
  DriveRow(
    this.name,
    this.bytes,
    this.at,
    this.ledger, {
    this.epoch,
    this.lineage,
    this.revision,
  });

  final String name;
  final List<int> bytes;
  final DateTime at;
  final String? ledger;

  /// The key epoch it went up marked with; null when unmarked.
  final String? epoch;

  /// The history of the book it holds it went up marked with; null when
  /// unmarked.
  final String? lineage;

  /// The ledger's revision it went up marked with; null when unmarked.
  final String? revision;
  var trashed = false;
}

/// A Drive in memory: one folder and its files, answering as the REST API
/// does for the requests [DriveBackup] makes.
final class FakeDrive implements DriveHttp {
  final sent = <DriveSent>[];
  final files = <String, DriveRow>{};
  final revoked = <String>[];
  final _sessions = <String, Map<String, Object?>?>{};

  /// What each upload asked Drive to say of it once it has it whole.
  final _asked = <String, List<String>>{};
  String? folder;
  var _next = 0;
  var _clock = DateTime.utc(2026, 10, 1);

  /// How far Drive's own clock moves on between two files it is given:
  /// a minute, or a day for backups sent a day apart.
  var step = const Duration(minutes: 1);

  /// Answers 401 to this many requests first.
  var expired = 0;

  /// Moving files to the trash fails.
  var trashFails = false;

  /// The Google account Drive says it is; null when it says none.
  String? account = 'me@example.com';

  /// Where Drive says to send a backup's bytes.
  var uploadAt = 'https://www.googleapis.com';

  /// The size Drive says for a file, by id, in place of its real one;
  /// null for none said.
  final sizeSaid = <String, String?>{};

  /// Drive keeps only this many bytes of what it is sent, its last one
  /// changed when [spoils]; all of them when null.
  int? keeps;
  var spoils = false;

  /// Drive says its list of a ledger's backups is not all of them.
  var incomplete = false;

  /// Drive always has one page more.
  var endless = false;

  /// Files Drive's list leaves out without a word, as one just sent may be.
  final unlisted = <String>{};

  /// Files that are not in the trash.
  Iterable<DriveRow> get kept => files.values.where((f) => !f.trashed);

  /// Puts a backup on Drive as another ledger or an older version did.
  void seed(String name, {String? ledger, int? epoch}) {
    _clock = _clock.add(const Duration(minutes: 1));
    files['s${_next++}'] = DriveRow(
      name,
      const [1],
      _clock,
      ledger,
      epoch: epoch == null ? null : '$epoch',
    );
  }

  @override
  Future<DriveResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? text,
    File? file,
    File? saveTo,
    int? saveLimit,
  }) async {
    sent.add((method: method, url: url, headers: headers));
    if (url.host == 'oauth2.googleapis.com') {
      revoked.add(Uri.splitQueryString(text!)['token']!);
      return const DriveResponse(200);
    }
    if (expired > 0) {
      expired--;
      return const DriveResponse(401);
    }
    final path = url.path;
    if (method == 'GET' && path == '/drive/v3/about') {
      return _json({
        if (account case final address?) 'user': {'emailAddress': address},
      });
    }
    if (method == 'GET' && path == '/drive/v3/files') {
      final q = url.queryParameters['q']!;
      if (q.contains('mimeType')) {
        return _json({
          'files': [
            if (folder case final id?) {'id': id},
          ],
        });
      }
      final only = RegExp(r"value='([^']*)'").firstMatch(q)?.group(1);
      final rows = [
        for (final MapEntry(key: id, value: row) in files.entries)
          if (!row.trashed &&
              (only == null || row.ledger == only) &&
              !unlisted.contains(row.name))
            {
              'id': id,
              'name': row.name,
              'size': '${row.bytes.length}',
              'modifiedTime': row.at.toIso8601String(),
              if (row.epoch != null ||
                  row.lineage != null ||
                  row.revision != null)
                'appProperties': {
                  'ledger': ?row.ledger,
                  DriveBackup.epochProperty: ?row.epoch,
                  DriveBackup.lineageProperty: ?row.lineage,
                  DriveBackup.revisionProperty: ?row.revision,
                },
            },
      ];
      // A page of pageSize rows from pageToken on, as Drive gives them.
      final size = int.tryParse(url.queryParameters['pageSize'] ?? '');
      if (size == null) return _json({'files': rows});
      final from = int.tryParse(url.queryParameters['pageToken'] ?? '') ?? 0;
      final to = from + size < rows.length ? from + size : rows.length;
      return _json({
        'files': rows.sublist(from, to),
        if (to < rows.length || endless) 'nextPageToken': '$to',
        'incompleteSearch': incomplete,
      });
    }
    if (method == 'POST' && path == '/drive/v3/files') {
      final body = jsonDecode(text!) as Map<String, Object?>;
      expect(body['name'], DriveBackup.folderName);
      folder = 'folder';
      return _json({'id': 'folder'});
    }
    if (method == 'POST' && path == '/upload/drive/v3/files') {
      final body = jsonDecode(text!) as Map<String, Object?>;
      expect(body['parents'], [folder]);
      final id = 'f${_next++}';
      _sessions[id] = body['appProperties'] as Map<String, Object?>?;
      _asked[id] = url.queryParameters['fields']!.split(',');
      return DriveResponse(
        200,
        headers: {
          'location':
              '$uploadAt/upload/session/$id?name='
              '${Uri.encodeComponent(body['name']! as String)}',
        },
      );
    }
    if (method == 'PUT' && path.startsWith('/upload/session/')) {
      final id = path.split('/').last;
      _clock = _clock.add(step);
      final bytes = await file!.readAsBytes();
      final held = bytes.sublist(0, keeps ?? bytes.length);
      if (spoils) held.last ^= 1;
      files[id] = DriveRow(
        url.queryParameters['name']!,
        held,
        _clock,
        _sessions[id]?['ledger'] as String?,
        epoch: _sessions[id]?[DriveBackup.epochProperty] as String?,
        lineage: _sessions[id]?[DriveBackup.lineageProperty] as String?,
        revision: _sessions[id]?[DriveBackup.revisionProperty] as String?,
      );
      final said = {
        'id': id,
        'size': '${held.length}',
        'sha256Checksum': '${sha256.convert(held)}',
      };
      return _json({for (final field in _asked[id]!) field: ?said[field]});
    }
    if (method == 'PATCH') {
      if (trashFails) return const DriveResponse(500);
      final row = files[path.split('/').last];
      if (row == null) return const DriveResponse(404);
      expect(jsonDecode(text!), {'trashed': true});
      row.trashed = true;
      return _json({'id': path.split('/').last});
    }
    if (method == 'DELETE') {
      fail('Backups go to the trash; nothing is deleted for good.');
    }
    if (method == 'GET' && url.queryParameters['fields'] == 'size') {
      final id = path.split('/').last;
      final found = files[id];
      if (found == null) return const DriveResponse(404);
      final size = sizeSaid.containsKey(id)
          ? sizeSaid[id]
          : '${found.bytes.length}';
      return _json({'size': ?size});
    }
    if (method == 'GET' && url.queryParameters['alt'] == 'media') {
      final found = files[path.split('/').last];
      if (found == null) return const DriveResponse(404);
      // As IoDriveHttp: past the limit, refused.
      if (found.bytes.length > saveLimit!) {
        throw AnswerTooLarge(saveLimit, url);
      }
      await saveTo!.writeAsBytes(found.bytes);
      return const DriveResponse(200);
    }
    return const DriveResponse(400);
  }

  DriveResponse _json(Object body) =>
      DriveResponse(200, body: jsonEncode(body));
}
