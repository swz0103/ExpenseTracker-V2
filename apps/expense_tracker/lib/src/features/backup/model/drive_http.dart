/// Requests to Google Drive and what it answers, apart from what is asked
/// of it (`DriveBackup`).
library;

import 'dart:convert';
import 'dart:io';

import '../../../core/platform/bounded_https.dart';
import 'drive_file.dart';

export 'drive_file.dart' show DriveResponse;

/// Sends requests to Google; [IoDriveHttp] on the phone, a fake in tests.
abstract interface class DriveHttp {
  /// Sends [method] to [url]. The body is [text], or the bytes of [file];
  /// with [saveTo] a successful body is written there instead of returned,
  /// refused past [saveLimit] bytes (required with [saveTo]).
  Future<DriveResponse> send(
    String method,
    Uri url, {
    Map<String, String> headers,
    String? text,
    File? file,
    File? saveTo,
    int? saveLimit,
  });
}

/// [DriveHttp] over dart:io, through [BoundedHttps]: a redirect is
/// followed only to `https`, an answer's words are read up to
/// [answerLimit] and a saved body up to the limit its request gives,
/// which may not pass [saveLimit].
final class IoDriveHttp implements DriveHttp {
  const IoDriveHttp({
    required this.saveLimit,
    this.answerLimit = maxAnswerBytes,
    this.sendStall = bodyStall,
  });

  /// The most any body saved to a file may weigh: no backup is larger
  /// (`LedgerBackup.maxBackupBytes`, given by the app). A request that
  /// allows more is refused before it is sent.
  final int saveLimit;

  /// The most a JSON answer from Drive may weigh: a page of
  /// `DriveBackup.pageSize` backups is some tens of kilobytes.
  static const maxAnswerBytes = 1024 * 1024;

  /// The most an answer read as words may weigh, in bytes.
  final int answerLimit;

  /// How long Drive's answer is waited for: an upload sends the whole
  /// backup first.
  static const answerWait = Duration(minutes: 5);

  /// How long a body, a backup saved or an answer read, may stop
  /// arriving before it is given up on.
  static const bodyStall = Duration(minutes: 1);

  /// How long none of an upload may be taken before it is given up on: a
  /// network joined that carries nothing would hold it, and every backup
  /// to Drive after it, for as long as the phone keeps the connection.
  final Duration sendStall;

  /// Any `https` address: Drive's own hosts move; the token goes only to
  /// the origin first asked ([BoundedHttps.open]).
  static bool _https(Uri to) => true;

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
    if (saveTo != null) {
      final allowed = saveLimit ?? (throw ArgumentError.notNull('saveLimit'));
      if (allowed > this.saveLimit) throw AnswerTooLarge(this.saveLimit, url);
    }
    final client = BoundedHttps.client();
    try {
      final response = await BoundedHttps.open(
        client,
        method,
        url,
        allowed: _https,
        headers: headers,
        wait: answerWait,
        send: (request) async {
          if (file != null) {
            request.contentLength = await file.length();
            await BoundedHttps.sendBody(
              request,
              file.openRead(),
              stall: sendStall,
            );
          } else if (text != null) {
            final bytes = utf8.encode(text);
            request.contentLength = bytes.length;
            request.add(bytes);
          } else {
            request.contentLength = 0;
          }
        },
      );
      final found = <String, String>{};
      response.headers.forEach((name, values) {
        found[name.toLowerCase()] = values.join(',');
      });
      final ok = response.statusCode >= 200 && response.statusCode < 300;
      if (saveTo != null && ok) {
        // A body that stops arriving for [bodyStall] is given up on.
        await BoundedHttps.save(
          response,
          saveTo,
          saveLimit!,
          uri: url,
          stall: bodyStall,
        );
        return DriveResponse(response.statusCode, headers: found);
      }
      final body = await BoundedHttps.text(
        response,
        answerLimit,
        uri: url,
        stall: bodyStall,
      );
      return DriveResponse(response.statusCode, headers: found, body: body);
    } finally {
      client.close(force: true);
    }
  }
}
