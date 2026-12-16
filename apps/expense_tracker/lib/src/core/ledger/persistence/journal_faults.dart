import 'package:storage/storage.dart' show EncryptedDatabase, isNoSpace;

import '../../diagnostics/app_fault.dart';
import 'damage_report.dart';

/// What a fault of the journal's work (journal_keeper.dart) calls for.
///
/// A page of its tables found damaged is told ([damaged], D102): the
/// connection is of no more use, and the database is to be made again
/// from its records.
///
/// The phone found full is told once ([full], PRF-06), and the journal is
/// [held]: it is not posted afresh again this run of the app ([check]),
/// since posting the whole book is what needs the room, and it failed
/// at every opening, unseen, for seconds each time. Opened again once
/// room is made (the note says so), the app tries again.
final class JournalFaults {
  /// Told of damage; answers whether it was acted on. Once one was, it is
  /// not told again this run ([DamageReport]).
  Future<bool> Function(Object error)? get damaged => _damage.tell;
  set damaged(Future<bool> Function(Object error)? tell) => _damage.tell = tell;

  final _damage = DamageReport();

  /// Told when the phone is found full: the person is asked to make
  /// room.
  void Function()? full;

  /// The phone was found full this run: the journal is not posted afresh.
  bool get held => _held;
  var _held = false;

  /// Takes in [error], a fault of the journal's work.
  void call(Object error) {
    if (EncryptedDatabase.damageIn(error)) return _damage(error);
    if (!isNoSpace(error)) return;
    _held = true;
    full?.call();
  }

  /// Throws [JournalHeld] while [held]: asked before the whole book is
  /// posted afresh.
  void check() {
    if (_held) throw const JournalHeld();
  }
}

/// The journal was not posted afresh: the phone was found full this run
/// ([JournalFaults.held]). Kept as it stands, posted afresh at the next
/// opening of a later run.
final class JournalHeld implements AppFault {
  const JournalHeld();

  @override
  String toString() => 'JournalHeld';
}
