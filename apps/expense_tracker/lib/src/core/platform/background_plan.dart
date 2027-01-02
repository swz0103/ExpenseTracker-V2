import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:vault/backup_security.dart' show DeviceKeyWrapper;

import 'app_files.dart';
import 'replaced_files.dart';
import 'state_files.dart';

/// Google Drive, when linked: with the photos or not, on Wi-Fi only with
/// them, since when, and its last backup.
typedef DriveHanded = ({
  bool photos,
  bool photosOnWifi,
  DateTime? since,
  DateTime? at,
  int? revision,
});

/// The phone's folder, when chosen, with its id, its rhythm and its last
/// backup.
typedef PhoneHanded = ({
  String folder,
  String id,
  bool daily,
  DateTime? at,
  int? revision,
});

/// What the background jobs are handed of the settings: whether to look
/// for a newer version, the build passed over and until when they are put
/// off, whether the app opens itself after one, Drive and the phone's
/// folder (plain here, sealed in the file).
typedef BackgroundChoices = ({
  bool updateChecks,
  int? updateSkipped,
  DateTime? updateLaterUntil,
  bool? updateOpens,
  DriveHanded? drive,
  PhoneHanded? phone,
});

/// The file the background jobs read the settings from, and no more
/// ([AppFiles.background]): written after the choices it holds change,
/// a moment later, off the UI thread, beside and renamed over. The jobs
/// read none of the settings' own files.
final class BackgroundPlan {
  /// The file in [files], its folder sealed with `keystore`; `choices`
  /// says what to write, asked as it is written.
  BackgroundPlan(this.files, this._keystore, this._choices);

  final Directory files;
  final DeviceKeyWrapper _keystore;
  final BackgroundChoices Function() _choices;

  /// What the phone folder is sealed for; the background job opens it
  /// with the same (`QuickSeal.FOLDER_CONTEXT`).
  static const folderContext = 'expense_tracker/backup-folder';

  File get file => File('${files.path}/${AppFiles.background}');

  /// Whether the background jobs have no file of what they read yet.
  Future<bool> missing() async => !await file.exists();

  /// Copies a stop part way through a write left beside the file.
  Future<void> clearHalfWritten() => clearBeside(files, [file]);

  /// The folder as last sealed, and the file as last written.
  (String, String)? _folderSealed;
  String? _written;

  late final _writes = WriteLater(_write);

  /// Done once every change so far is written (or could not be).
  Future<void> get saved => _writes.saved;

  /// Writes what the jobs are handed now, a moment later.
  void save() => _writes.save();

  /// Times are milliseconds since 1970.
  Future<void> _write() async {
    final choices = _choices();
    final phone = choices.phone;
    String? sealedFolder;
    if (phone != null) {
      final folder = phone.folder;
      final sealed = _folderSealed;
      if (sealed != null && sealed.$1 == folder) {
        sealedFolder = sealed.$2;
      } else {
        sealedFolder = base64.encode(
          await _keystore.wrap(utf8.encode(folder), utf8.encode(folderContext)),
        );
        _folderSealed = (folder, sealedFolder);
      }
    }
    final text = jsonEncode(
      plan(
        updateChecks: choices.updateChecks,
        updateSkipped: choices.updateSkipped,
        updateLaterUntil: choices.updateLaterUntil,
        updateOpens: choices.updateOpens,
        drive: choices.drive,
        phone: phone == null || sealedFolder == null
            ? null
            : (
                folder: sealedFolder,
                id: phone.id,
                daily: phone.daily,
                at: phone.at,
                revision: phone.revision,
              ),
      ),
    );
    if (text == _written) return;
    await files.create(recursive: true);
    await replaceFile(file, utf8.encode(text));
    _written = text;
  }

  /// What the background jobs are handed ([AppFiles.background]); the
  /// keys `BackupWorker.kt`, `UpdateWorker.kt` and `AfterUpdate.kt` read.
  @visibleForTesting
  static Map<String, Object?> plan({
    required bool updateChecks,
    required int? updateSkipped,
    required DateTime? updateLaterUntil,
    required bool? updateOpens,
    required DriveHanded? drive,
    required PhoneHanded? phone,
  }) => {
    'v': 1,
    'updateChecks': updateChecks,
    'updateSkipped': updateSkipped,
    'updateLaterUntil': updateLaterUntil?.millisecondsSinceEpoch,
    'updateOpens': updateOpens,
    'drive': switch (drive) {
      null => null,
      final d => {
        'photos': d.photos,
        'photosOnWifi': d.photosOnWifi,
        'since': d.since?.millisecondsSinceEpoch,
        'at': d.at?.millisecondsSinceEpoch,
        'revision': d.revision,
      },
    },
    'phone': switch (phone) {
      null => null,
      final p => {
        'folder': p.folder,
        'id': p.id,
        'daily': p.daily,
        'at': p.at?.millisecondsSinceEpoch,
        'revision': p.revision,
      },
    },
  };
}
