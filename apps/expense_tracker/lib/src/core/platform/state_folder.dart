import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:vault/backup_security.dart' show DeviceKeyWrapper;

import '../formatting/json_fields.dart';
import '../diagnostics/error_log.dart';
import '../diagnostics/error_steps.dart';
import 'app_files.dart';
import 'saved_state.dart';
import 'state_files.dart';

/// The folder each feature keeps its choices in (`AppFiles.settings`), a
/// file or two for each part (`StatePart`), and the one move of the old
/// file into it.
///
/// Up to 0.22 every choice was in one file beside the ledger
/// (`AppFiles.preferences`, its private part `AppFiles.preferencesSealed`).
/// Opening the folder moves that file into the parts' files, each key as
/// it was to the part that lists it, all at once:
///
/// 1. The parts' files are written into a folder of their own beside, each
///    flushed, with a note of the old files as they were (`moved.json`).
/// 2. That folder is renamed to [AppFiles.settings]: before, the old file
///    is what is read; after, the new ones. A stop part way leaves the
///    folder beside, cleared at the next start, and the move is made
///    again.
///
/// The old files are never written or deleted: an older version given the
/// phone back reads them as they were at the move. One it wrote since
/// (they are not as `moved.json` noted them) is newer than the folder,
/// and is moved again, as an older version's change is the person's last.
/// A move that could not be finished (the folder cannot be written) reads
/// the old file for this run, in memory, and is tried at the next start.
/// An old file that cannot be read, with no folder yet, is the same
/// (R114-2): the defaults for this run, in memory, nothing written, and
/// the move tried at the next start; a folder already there is kept.
final class StateFolder {
  StateFolder._(this.files, this._keystore);

  /// The app's files directory, where the old file is and the folder goes.
  final Directory files;
  final DeviceKeyWrapper _keystore;

  /// The folder the parts' files are in.
  Directory get directory => Directory('${files.path}/${AppFiles.settings}');

  /// What each part keeps, read from the old file, when moving it could
  /// not be finished: read in memory for this run, written nowhere.
  Map<String, ({JsonFields plain, JsonFields private})>? _unmoved;

  /// The parts whose private fields were still in the old sealed file
  /// when it was moved, as `moved.json` lists them (R114-3).
  Set<String> _waited = const {};

  /// The note of the move, in [directory].
  static const movedName = 'moved.json';

  /// What the old file's private part was sealed for.
  static final formerContext = utf8.encode('expense_tracker/preferences');

  /// The folder in [files], the old file moved into it once for [parts],
  /// sealed with [keystore].
  static Future<StateFolder> open(
    Directory files, {
    required List<StatePart> parts,
    required DeviceKeyWrapper keystore,
  }) async {
    assert(_apart(parts), 'Each key in one part, each part named once.');
    final folder = StateFolder._(files, keystore);
    await folder._moveFormer(parts);
    return folder;
  }

  static bool _apart(List<StatePart> parts) {
    final keys = [for (final part in parts) ...part.every];
    final names = [for (final part in parts) part.name];
    return keys.toSet().length == keys.length &&
        names.toSet().length == names.length &&
        !names.contains('moved');
  }

  /// Reads [state] from its files and keeps it there from now on; in
  /// memory only, as the old file had it, when the move could not be
  /// finished. True when what was read was written again.
  Future<bool> keep(SavedState<Enum> state) async {
    final unmoved = _unmoved;
    if (unmoved != null) {
      final kept = unmoved[state.part.name];
      state.keepInMemory(
        kept?.plain ?? const JsonFields({}),
        kept?.private ?? const JsonFields({}),
      );
      return false;
    }
    return state.keepIn(
      (kept) => StateFiles(
        directory,
        state.part,
        _keystore,
        kept,
        elsewhere: (
          file: File('${files.path}/${AppFiles.preferencesSealed}'),
          context: formerContext,
          waited: _waited.contains(state.part.name),
        ),
      ),
    );
  }

  /// Whether the parts are kept in their files (and the jobs' file may be
  /// written): not while the old file is read in memory.
  bool get keeps => _unmoved == null;

  // ---- the move ----

  File get _formerPlain => File('${files.path}/${AppFiles.preferences}');
  File get _formerSealed => File('${files.path}/${AppFiles.preferencesSealed}');

  Future<void> _moveFormer(List<StatePart> parts) async {
    await _clearCutShort();
    final List<int>? plain;
    final List<int>? sealed;
    try {
      plain = await _bytesOf(_formerPlain);
      sealed = await _bytesOf(_formerSealed);
    } on Object catch (error, stack) {
      // Not read this time, and the move asked again at the next start.
      // A folder already there is kept as it is. With none, nothing is
      // written this run (R114-2): a part's file written now, with no
      // note of a move beside it, would be cleared by that move, and the
      // jobs' file written with none of the old file's choices.
      ErrorLog.instance.record(ErrorSteps.preferencesRead, error, stack);
      if (await _folderThere()) {
        _waited = {...?(await _note())?.texts('elsewhere')};
      } else {
        _unmoved = const {};
      }
      return;
    }
    if (plain == null && sealed == null) return;
    final from = {'plain': fingerprint(plain), 'sealed': fingerprint(sealed)};
    if (await _note() case final note?
        when mapEquals(note.object('from')?.json, from)) {
      _waited = {...?note.texts('elsewhere')};
      return;
    }
    final moved = await _read(plain, sealed, parts);
    try {
      _waited = await _write(moved, from);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.preferencesWrite, error, stack);
      _unmoved = {
        for (final MapEntry(:key, :value) in moved.parts.entries)
          key: (
            plain: JsonFields(value.plain),
            private: JsonFields(value.private),
          ),
      };
    }
  }

  /// The note of the move, `moved.json`: the old files as it found them
  /// (`from`), and the parts left to read the old sealed file
  /// (`elsewhere`); null when there is none.
  Future<JsonFields?> _note() async {
    try {
      final note = File('${directory.path}/$movedName');
      if (!await note.exists()) return null;
      return JsonFields.decode(await note.readAsString());
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.preferencesRead, error, stack);
      return null;
    }
  }

  /// Whether the folder is there; false when that cannot be told.
  Future<bool> _folderThere() async {
    try {
      return await directory.exists();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.preferencesRead, error, stack);
      return false;
    }
  }

  static Future<List<int>?> _bytesOf(File file) async =>
      await file.exists() ? await file.readAsBytes() : null;

  /// What the old files hold, part by part: each key of the plain file as
  /// it was, the private ones opened. Keys no part lists are kept in the
  /// note, so nothing of the old file is left out.
  Future<FormerFile> _read(
    List<int>? plain,
    List<int>? sealed,
    List<StatePart> parts,
  ) async {
    var former = const <String, Object?>{};
    if (plain != null) {
      try {
        former = JsonFields.decode(utf8.decode(plain)).json;
      } on Object catch (error, stack) {
        // As before: a file that cannot be read leaves the defaults.
        ErrorLog.instance.record(ErrorSteps.preferencesRead, error, stack);
      }
    }
    var private = const <String, Object?>{};
    var sealedOpen = true;
    if (sealed != null) {
      try {
        private = JsonFields.decode(utf8.decode(await _unwrapped(sealed))).json;
      } on Object catch (error, stack) {
        // Left where it is: each part with private fields reads it at the
        // next start, as the old file's would have been.
        sealedOpen = false;
        ErrorLog.instance.record(ErrorSteps.preferencesRead, error, stack);
      }
    }
    return FormerFile.split(former, private, parts, sealedOpen: sealedOpen);
  }

  /// [sealed] opened by the Keystore, asked twice, as each part's is.
  Future<List<int>> _unwrapped(List<int> sealed) async {
    for (var tries = 2; ; tries--) {
      try {
        return await _keystore.unwrap(sealed, formerContext);
      } on Object {
        if (tries == 1) rethrow;
      }
    }
  }

  /// Writes [moved] into a folder beside, then renames it to the
  /// settings folder: all of it, or none. Returns the parts left to read
  /// the old file's sealed part.
  Future<Set<String>> _write(
    FormerFile moved,
    Map<String, Object?> from,
  ) async {
    final mark = _random.nextInt(1 << 30);
    final next = Directory('${directory.path}.$mark.new');
    await next.create(recursive: true);
    final elsewhere = <String>{};
    for (final MapEntry(key: name, value: part) in moved.parts.entries) {
      final plain = {...part.plain};
      if (part.elsewhere) elsewhere.add(name);
      if (part.private.isNotEmpty) {
        try {
          await File('${next.path}/$name.sealed').writeAsBytes(
            await _keystore.wrap(
              utf8.encode(jsonEncode(part.private)),
              StateFiles.contextOf(name),
            ),
            flush: true,
          );
        } on Object catch (error, stack) {
          // Never written plain: the old file's sealed part, which opened
          // and is never deleted, is read again at the next start, as
          // for a part whose sealed part did not open, and sealed into
          // this part's own from there.
          ErrorLog.instance.record(ErrorSteps.preferencesWrite, error, stack);
          elsewhere.add(name);
        }
      }
      if (elsewhere.contains(name)) plain[StateFiles.elsewhereKey] = true;
      await File('${next.path}/$name.json')
          .writeAsString(jsonEncode(plain), flush: true);
    }
    await File('${next.path}/$movedName').writeAsString(
      jsonEncode({
        'v': 1,
        'from': from,
        'unclaimed': moved.unclaimed,
        // Never written again: which parts read the old sealed file, when
        // their own plain file, which says so too, cannot be read.
        'elsewhere': [...elsewhere],
      }),
      flush: true,
    );
    final settings = directory;
    Directory? old;
    if (await settings.exists()) {
      old = await settings.rename('${settings.path}.$mark.old');
    }
    await next.rename(settings.path);
    if (old != null) {
      try {
        await old.delete(recursive: true);
      } on Object catch (error, stack) {
        // Cleared at the next start.
        ErrorLog.instance.record(ErrorSteps.preferencesWrite, error, stack);
      }
    }
    return elsewhere;
  }

  /// Deletes what a move stopped part way left beside the folder, and the
  /// copies an older version's write stopped part way left of the old
  /// files.
  Future<void> _clearCutShort() async {
    final name = AppFiles.settings;
    try {
      if (!await files.exists()) return;
      await for (final entry in files.list()) {
        final last = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
        if (entry is Directory &&
            last.startsWith('$name.') &&
            (last.endsWith('.new') || last.endsWith('.old'))) {
          await entry.delete(recursive: true);
        }
      }
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.preferencesWrite, error, stack);
    }
    await clearBeside(files, [_formerPlain, _formerSealed]);
  }

  static final _random = Random.secure();

  /// What says whether a file is the one the move read: its length and a
  /// hash of its bytes (FNV-1a, 32 bits); null for no file.
  @visibleForTesting
  static String? fingerprint(List<int>? bytes) {
    if (bytes == null) return null;
    var hash = 0x811c9dc5;
    for (final byte in bytes) {
      // Exception to web bits: this file reads files with dart:io and never
      // runs on the web; on the VM an int is 64 bits, so the product is
      // whole before it is cut to 32.
      hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
    }
    return '${bytes.length}:${hash.toRadixString(16)}';
  }
}

/// The old file, split into the parts' files.
@visibleForTesting
final class FormerFile {
  FormerFile._(this.parts, this.unclaimed);

  /// [plain] and [private], the old file's plain and sealed parts, each
  /// key to the part that lists it; [sealedOpen] false when the sealed
  /// part did not open, so the parts with private keys read it later.
  factory FormerFile.split(
    Map<String, Object?> plain,
    Map<String, Object?> private,
    List<StatePart> parts, {
    bool sealedOpen = true,
  }) {
    final claimed = {for (final part in parts) ...part.every};
    return FormerFile._(
      {
        for (final part in parts)
          part.name: (
            plain: {
              for (final key in part.every)
                if (plain.containsKey(key)) key: plain[key],
            },
            private: {
              for (final key in part.privateKeys)
                if (private.containsKey(key)) key: private[key],
            },
            elsewhere: !sealedOpen && part.privateKeys.isNotEmpty,
          ),
      },
      {
        for (final MapEntry(:key, :value) in plain.entries)
          if (!claimed.contains(key)) key: value,
      },
    );
  }

  /// Each part's plain keys (private ones an older version kept plain
  /// among them, sealed when the part is read) and its sealed ones.
  final Map<
    String,
    ({Map<String, Object?> plain, Map<String, Object?> private, bool elsewhere})
  >
  parts;

  /// The plain file's keys no part lists, as they were.
  final Map<String, Object?> unclaimed;
}
