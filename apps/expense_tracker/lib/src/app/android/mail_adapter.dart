import 'dart:io';

import '../../core/platform/bounded_https.dart';
import '../../features/backup/model/drive_backup.dart';
import '../../features/captures/model/mail_box.dart';
import 'google_adapter.dart';

/// [MailPort] on the phone: a GET to Gmail and nowhere else.
final class IoMailPort implements MailPort {
  const IoMailPort({this._client = BoundedHttps.client});

  /// Makes the client a request goes through; another in tests.
  final HttpClient Function() _client;

  /// The most one answer may be: a mail's words and page, or a file sent
  /// along with it, a bill's being a quarter of this.
  static const maxAnswerBytes = 4 * 1024 * 1024;

  /// How long an answer is waited for, and how long it may stop arriving.
  static const answerWait = Duration(seconds: 30);

  @override
  Future<({int status, String body})> get(
    Uri url, {
    required Map<String, String> headers,
  }) async {
    final client = _client();
    try {
      final response = await BoundedHttps.open(
        client,
        'GET',
        url,
        allowed: (to) => to.host == url.host,
        headers: headers,
        wait: answerWait,
      );
      return (
        status: response.statusCode,
        body: await BoundedHttps.text(
          response,
          maxAnswerBytes,
          uri: url,
          stall: answerWait,
        ),
      );
    } finally {
      client.close(force: true);
    }
  }
}

/// The person's Gmail through the phone's Google account.
MailBox androidMailBox() => MailBox(
  const IoMailPort(),
  token: ({required interactive}) =>
      androidGoogleToken('mailToken', interactive: interactive),
  forget: androidClearGoogleToken,
  revoke: (token) => DriveBackup.revoke(
    const IoDriveHttp(saveLimit: IoMailPort.maxAnswerBytes),
    token,
  ),
);
