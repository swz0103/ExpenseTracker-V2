import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
import 'package:vault/backup_security.dart' show DeviceKeyWrapper;

import '../formatting/json_fields.dart';
import '../diagnostics/error_log.dart';
import '../diagnostics/error_steps.dart';
import 'replaced_files.dart';
import 'saved_state.dart';

/// What one part keeps at one moment, as its files keep it: the plain
/// fields and the private ones. Made by a `SavedState` each time its
/// files are written.
final class KeptState {
  const KeptState({
    required this.plain,
    required this.private,
    required this.noPrivate,
    required this.privateChosen,
  });

  /// The fields of the plain file, choices only.
  final Map<String, Object?> plain;

  /// The fields that could say who the person is, sealed.
  final Map<String, Object?> private;

  /// Nothing private is kept: no sealed part is needed.
  final bool noPrivate;

  /// Something private was chosen (or cleared) since the start.
  final bool privateChosen;
}

/// The old file's sealed part (`AppFiles.preferencesSealed`), when moving
/// it could not open it: each part reads its own fields from it, in place
/// of a sealed file of its own, until it has one (`StateFolder`).
/// `waited` when the move noted this part as one of those (R114-3).
typedef SealedElsewhere = ({File file, List<int> context, bool waited});

/// The files one part of the saved choices is kept in, in the settings
/// folder: its plain choices (`<name>.json`) and its private part sealed
/// with the phone's Keystore (`<name>.sealed`). Each change is written a
/// moment later, off the UI thread, changes close together in one write
/// ([saved]); each file is written beside and renamed over.
final class StateFiles {
  /// The files of [part] in [folder], sealed with `keystore`; `kept`
  /// says what to write, asked as each file is written.
  StateFiles(
    this.folder,
    this.part,
    this._keystore,
    this._kept, {
    this.elsewhere,
  });

  final Directory folder;
  final StatePart part;
  final DeviceKeyWrapper _keystore;
  final KeptState Function() _kept;

  /// The old file's sealed part, read when this part's plain file says
  /// its private part is still there ([elsewhereKey]).
  final SealedElsewhere? elsewhere;

  /// The key in a plain file that says its private part is still in the
  /// old file's sealed part, which moving could not open.
  static const elsewhereKey = 'sealedElsewhere';

  /// What a part's private fields are sealed for; a blob sealed for
  /// another part, or another use, does not open as it.
  static List<int> contextOf(String part) =>
      utf8.encode('expense_tracker/settings/$part');

  File get file => File('${folder.path}/${part.name}.json');

  File get sealedFile => File('${folder.path}/${part.name}.sealed');

  /// The sealed file, kept aside when its key was found gone for good
  /// (review 127 LOW-1): read again at the next start, and put back when
  /// it opens; deleted only once the person chooses anew.
  File get lostFile => File('${folder.path}/${part.name}.sealed.lost');

  /// A sealed part whose key was found gone is kept (the copy aside, or
  /// the old file's pointer): nothing but a choice writes over it.
  var _keptAside = false;

  /// The private part is still in the old file's sealed part, which did
  /// not open: this part has no sealed file of its own yet, and nothing
  /// chosen since has written one. Said in the plain file
  /// ([elsewhereKey]) until then, so it is asked again at the next start.
  var _elsewhereUnread = false;

  /// This part's private fields were in the old sealed file at the move
  /// (`SealedElsewhere.waited`): while it has no sealed file of its own,
  /// they are there still, said in its plain file or not. So that this
  /// holds, it keeps a sealed file of its own from the first written, an
  /// empty one when nothing private is kept.
  bool get _waited => elsewhere?.waited ?? false;

  /// The private part was read from the old file's sealed part, and is
  /// to be sealed into this part's own.
  bool get sealedElsewhere => _readElsewhere;
  var _readElsewhere = false;

  /// Reads the plain file into [plain] and the sealed part into [sealed].
  /// False when the plain file was there and could not be read: the
  /// defaults stay, and it is not written over until a setting is
  /// changed.
  Future<bool> read({
    required void Function(JsonFields json) plain,
    required void Function(JsonFields json) sealed,
  }) async {
    var read = true;
    var elsewhereSaid = false;
    try {
      if (await file.exists()) {
        final json = JsonFields.decode(await file.readAsString());
        elsewhereSaid = json.flag(elsewhereKey) ?? false;
        plain(json);
      }
    } on Object catch (error, stack) {
      read = false;
      ErrorLog.instance.record(ErrorSteps.preferencesRead, error, stack);
      // What the plain file said is not known (R114-3): a part the move
      // left to read the old sealed file, with no sealed file of its own
      // since, reads it still, so the pointer is written again with the
      // next change rather than lost.
      elsewhereSaid = _waited;
    }
    final own = sealedFile;
    final lost = lostFile;
    final elsewhere = this.elsewhere;
    // Which file did not open: its own, the copy kept aside at an earlier
    // start, or the old file's sealed part.
    var from = 'own';
    try {
      if (await own.exists()) {
        final open = await _opened(own, contextOf(part.name), aside: lost);
        sealed(JsonFields.decode(utf8.decode(open)));
        _privateWritten = jsonEncode(_kept().private);
        // A copy kept aside before is older than what opened.
        await _dropLost();
      } else if (await lost.exists()) {
        from = 'lost';
        _keptAside = true;
        final open = await _unwrapped(
          await lost.readAsBytes(),
          contextOf(part.name),
        );
        sealed(JsonFields.decode(utf8.decode(open)));
        _privateWritten = jsonEncode(_kept().private);
        // The key works again: what it kept is back, as its own.
        try {
          await lost.rename(own.path);
          _keptAside = false;
        } on Object catch (error, stack) {
          // Read from the copy again at the next start.
          ErrorLog.instance.record(ErrorSteps.preferencesWrite, error, stack);
        }
      } else if (elsewhereSaid &&
          elsewhere != null &&
          await elsewhere.file.exists()) {
        from = 'elsewhere';
        _elsewhereUnread = true;
        final bytes = await elsewhere.file.readAsBytes();
        final open = await _unwrapped(bytes, elsewhere.context);
        sealed(JsonFields.decode(utf8.decode(open)));
        _elsewhereUnread = false;
        _readElsewhere = true;
      }
    } on Object catch (error, stack) {
      // A Keystore that refused this once (busy at the start) opens it at
      // the next start: the sealed file stays until the person chooses
      // the account or the folder anew, and what it keeps is not known.
      // A key gone for good (invalidated, or the Keystore reset) is never
      // taken on one reading (review 127 LOW-1): its own sealed file is
      // kept aside ([lostFile]) and read as one refused at this start;
      // only when the copy does not open at a later start either is the
      // folder to be chosen again, and the backup reminder may say so
      // (review 124 LOW-4). Nothing but a choice writes over the copy or
      // the old file's pointer: if the key works again, what they kept
      // comes back. What the plain file had stays.
      if (keyGone(error) && from != 'own') {
        _sealedUnread = false;
        _keptAside = true;
      } else {
        _sealedUnread = true;
      }
      ErrorLog.instance.record(ErrorSteps.preferencesRead, error, stack);
    }
    return read;
  }

  /// [file] opened for [context]; when its key is gone for good
  /// ([keyGone]), it is first moved to [aside], kept, and the error
  /// thrown.
  Future<List<int>> _opened(
    File file,
    List<int> context, {
    required File aside,
  }) async {
    try {
      return await _unwrapped(await file.readAsBytes(), context);
    } on Object catch (error) {
      if (keyGone(error)) {
        await file.rename(aside.path);
        _keptAside = true;
      }
      rethrow;
    }
  }

  /// Deletes the copy kept aside, once something newer is kept.
  Future<void> _dropLost() async {
    try {
      final lost = lostFile;
      if (await lost.exists()) await lost.delete();
      _keptAside = false;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.preferencesWrite, error, stack);
    }
  }

  /// Whether [error], from opening a sealed part, says the key it was
  /// sealed with is gone for good (`KeystoreHandler.kt`'s
  /// `key-invalidated`): no later start opens it either.
  static bool keyGone(Object error) =>
      error is PlatformException && error.code == 'key-invalidated';

  /// [sealed] opened by the Keystore for [context], asked twice: one busy
  /// at the start often opens it a moment later. The second refusal is
  /// thrown.
  Future<List<int>> _unwrapped(List<int> sealed, List<int> context) async {
    for (var tries = 2; ; tries--) {
      try {
        return await _keystore.unwrap(sealed, context);
      } on Object {
        if (tries == 1) rethrow;
      }
    }
  }

  /// Copies a stop part way through a write left beside the files.
  Future<void> clearHalfWritten() => clearBeside(folder, [file, sealedFile]);

  /// The private part as last sealed, so an unchanged one is not sealed
  /// again.
  String? _privateWritten;

  /// The sealed part did not open at the start: left as it is until the
  /// person chooses the account or the folder
  /// ([KeptState.privateChosen]), and then written over, a value cleared
  /// too, so that it never comes back.
  var _sealedUnread = false;

  /// The sealed part did not open at the start (the Keystore refused it)
  /// and nothing private was chosen since: what it keeps is not known,
  /// not absent. Not once its key was found gone for good ([keyGone]) at
  /// two starts in a row, or for the old file's sealed part: then it is
  /// kept aside, but not counted on.
  bool get sealedUnread => _sealedUnread;

  late final _writes = WriteLater(_writeOnce);

  /// Done once every change so far is written (or could not be).
  Future<void> get saved => _writes.saved;

  /// Writes what is kept now, a moment later.
  void save() => _writes.save();

  Future<void> _writeOnce() async {
    await folder.create(recursive: true);
    // The sealed part first: a stop between the two leaves the plain file
    // as it was, private fields and all, never neither.
    final sealedOk = await _writeSealed();
    final kept = _kept();
    await replaceFile(
      file,
      utf8.encode(
        jsonEncode({
          ...kept.plain,
          // Not sealed this time (the Keystore refused): what could say
          // who the person is stays in memory only, never written plain,
          // and is sealed at the next change; the sealed file keeps what
          // it had. Only a field that says nothing of the person is kept
          // plain, so it stays the same at the next start.
          if (!sealedOk)
            for (final key in part.plainWhenUnsealed)
              if (kept.private.containsKey(key)) key: kept.private[key],
          // Still to be read from the old file's sealed part: also when
          // it was read from there but could not be sealed here.
          if (_elsewhereUnread || (!sealedOk && _readElsewhere))
            elsewhereKey: true,
        }),
      ),
    );
  }

  /// Seals the private part into its file when it changed; false when it
  /// could not be sealed.
  Future<bool> _writeSealed() async {
    final sealed = sealedFile;
    final kept = _kept();
    final text = jsonEncode(kept.private);
    if (text == _privateWritten) return true;
    // Nothing chosen since the sealed part did not open: it stays, and
    // what is private now is kept in memory beside it for this turn.
    if ((_sealedUnread || _keptAside) && !kept.privateChosen) {
      return kept.noPrivate;
    }
    try {
      if (kept.noPrivate && !_waited) {
        _sealedUnread = false;
        if (await sealed.exists()) await sealed.delete();
      } else {
        _sealedUnread = false;
        await replaceFile(
          sealed,
          await _keystore.wrap(utf8.encode(text), contextOf(part.name)),
        );
      }
      _elsewhereUnread = false;
      _privateWritten = text;
      // Chosen anew: the copy kept aside is older than the choice.
      if (_keptAside) await _dropLost();
      return true;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.preferencesWrite, error, stack);
      return false;
    }
  }
}

/// Writes one at a time, a moment after asked: changes made together, in
/// the same turn, go in one write, and one asked while a write is under
/// way is written after it. A write that fails is kept in the error log;
/// the next change tries again.
final class WriteLater {
  WriteLater(this._write);

  final Future<void> Function() _write;

  /// The write under way; null when none is.
  Future<void>? _saving;

  /// A change came while [_saving] was under way: written after it.
  var _again = false;

  /// Done once every change so far is written (or could not be).
  Future<void> get saved => _saving ?? Future<void>.value();

  /// Writes what is kept now, a moment later.
  void save() {
    if (_saving != null) {
      _again = true;
      return;
    }
    _saving = _writeAll().whenComplete(() => _saving = null);
  }

  Future<void> _writeAll() async {
    // Changes made together, in the same turn, go in one write.
    await Future<void>.delayed(Duration.zero);
    do {
      _again = false;
      try {
        await _write();
      } on Object catch (error, stack) {
        // Kept in memory for this run; the next change tries again.
        ErrorLog.instance.record(ErrorSteps.preferencesWrite, error, stack);
      }
    } while (_again);
  }
}

/// Deletes the copies a stop part way through [replaceFile] left of
/// [files] in [folder]; one that will not go is noted, and tried again at
/// the next start.
Future<void> clearBeside(Directory folder, List<File> files) async {
  final names = {for (final kept in files) kept.uri.pathSegments.last};
  await clearReplaceLeftovers(
    folder,
    names.contains,
    failed: (error, stack) =>
        ErrorLog.instance.record(ErrorSteps.preferencesWrite, error, stack),
  );
}
