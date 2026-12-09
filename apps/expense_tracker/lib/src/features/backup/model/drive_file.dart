/// What Google Drive says back: an exchange, and a backup kept there
/// (`DriveBackup`).
library;

/// One HTTP exchange with Google Drive: the status, the headers (lower
/// case) and, unless it was saved to a file, the body.
final class DriveResponse {
  const DriveResponse(this.status, {this.headers = const {}, this.body = ''});

  final int status;
  final Map<String, String> headers;
  final String body;

  bool get ok => status >= 200 && status < 300;
}

/// A backup kept on Google Drive.
final class DriveFile {
  const DriveFile(
    this.id,
    this.name,
    this.modified,
    this.size, {
    this.epoch,
    this.lineage,
  });

  final String id;
  final String name;
  final DateTime modified;

  /// Bytes; 0 when Google did not say.
  final int size;

  /// The backup key epoch it was sealed with, as marked when it went up
  /// (its digits, as Drive keeps them); null for one sent before backups
  /// were so marked.
  final String? epoch;

  /// The history of the book it holds, as marked when it went up
  /// (`DriveBackup.lineageProperty`); null for one sent before.
  final String? lineage;
}
