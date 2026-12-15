/// What Google Drive says back: an exchange, and a backup kept there
/// (`DriveFile`, kept in core for the lock screen).
library;

export '../../../core/platform/drive_backups.dart' show DriveFile;

/// One HTTP exchange with Google Drive: the status, the headers (lower
/// case) and, unless it was saved to a file, the body.
final class DriveResponse {
  const DriveResponse(this.status, {this.headers = const {}, this.body = ''});

  final int status;
  final Map<String, String> headers;
  final String body;

  bool get ok => status >= 200 && status < 300;
}
