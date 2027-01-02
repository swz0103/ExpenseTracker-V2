import 'package:vault/backup_security.dart' show InboxItem;

import '../core/diagnostics/error_log.dart';
import '../core/diagnostics/error_steps.dart';
import '../core/ledger/ledger.dart';
import '../core/messages/problem_messages.dart' show QuietStep;
import '../core/ledger/persistence/quarantine.dart';
import '../core/ledger/persistence/renamed_starters.dart' show Reconnected;
import '../core/ledger/persistence/sql_ledger_data_source.dart';
import '../core/ledger/persistence/upgrade_backup.dart';
import '../features/captures/model/self_booked.dart';
import '../features/reminders/model/inbox_apply.dart';
import 'inbox_book.dart';
import 'inbox_notices.dart';
import 'ledger_past_trades.dart';

/// The inbox of confirmations written while the ledger was locked
/// (「確認入帳」 on notifications): what is in it, and taking one out.
typedef InboxSource = ({
  Future<List<InboxItem>> Function() read,
  Future<void> Function(String name) remove,
});

/// What opening a ledger found to tell the person.
final class SessionStart {
  const SessionStart(
    this.ledger, {
    this.inbox,
    this.booked = 0,
    this.held = const [],
    this.selfBooked,
    this.quarantined = const [],
    this.reconnected = const [],
  });

  final Ledger ledger;

  /// The categories found to call 其他支出 and the like otherwise, what is
  /// kept under those names now under them: to tell, then keep.
  final List<Reconnected> reconnected;

  /// The rows of the book that could not be read and were set aside, the
  /// rest of the book open without them.
  final List<QuarantinedRow> quarantined;

  /// What the inbox brought; null when it was empty or could not be read.
  final InboxOutcome? inbox;

  /// Recurring items booked by themselves because their day had come.
  final int booked;

  /// Items marked to book themselves left for the person to confirm
  /// first, or that cannot be booked by themselves.
  final List<HeldBooking> held;

  /// The purchases in the inbox booked by themselves; null for none.
  final SelfBooked? selfBooked;
}

/// What coming back to an open ledger found to tell the person.
final class SessionResume {
  const SessionResume({
    this.inbox,
    this.booked = 0,
    this.held = const [],
    this.selfBooked,
  });

  /// What the inbox brought; null when it was empty or could not be read.
  final InboxOutcome? inbox;

  /// Recurring items booked by themselves because their day had come.
  final int booked;

  /// Items marked to book themselves left for the person to confirm
  /// first, or that cannot be booked by themselves.
  final List<HeldBooking> held;

  /// The purchases in the inbox booked by themselves; null for none.
  final SelfBooked? selfBooked;
}

/// The steps that change or check a ledger as it opens: bring it up to
/// this version ([prepare]), load it, apply the inbox, check it is whole,
/// and book what is due. Plain Dart, apart from the screens: they show
/// what [prepare] and [open] return. A step that fails is logged and the
/// others still run; only bringing up and loading stop the opening.
final class LedgerSession {
  LedgerSession({
    required this.load,
    this.bringUp,
    this.inbox,
    this.quarantined,
    this.reconnected,
    this.failed,
    this.take = keepAll,
  });

  /// The opening of the book [source] keeps.
  LedgerSession.over(
    SqlLedgerDataSource source, {
    this.inbox,
    this.failed,
    this.take = keepAll,
  }) : load = source.load,
       bringUp = source.bringUp,
       quarantined = (() => source.quarantined),
       reconnected = (() => source.reconnected);

  /// Told when booking by itself fails, from the inbox or what fell due,
  /// and when the check as it opens finds the book not whole, so the
  /// person hears of it once; none in tests that do not ask.
  final void Function(QuietStep step)? failed;

  /// Keeps the purchases the inbox tells of in the book; what was booked
  /// of them by itself. Unless given, none: all wait in 通知匣.
  final SelfBooked? Function(Ledger ledger, List<Capture> heard) take;

  static SelfBooked? keepAll(Ledger ledger, List<Capture> heard) {
    ledger.captureCommands.hear(heard);
    return null;
  }

  /// What [take] booked since it was last told.
  SelfBooked? _selfBooked;
  SelfBooked? _toTell() {
    final booked = _selfBooked;
    _selfBooked = null;
    return booked;
  }

  /// Reads the book from where it is kept.
  final Future<Ledger> Function() load;

  /// Brings a book kept by an earlier version up to this one, once a copy
  /// of it is kept, or without one when asked; the copy that could not be
  /// kept, the book left as it was. None where nothing is brought up.
  final Future<UpgradeBackupFailed?> Function({required bool withoutBackup})?
  bringUp;

  /// Before [open]: brings the book up to this version. A book kept
  /// by an earlier version is brought up only once a copy of it is kept;
  /// when that copy cannot be written, the book stays as it was and this
  /// says why, for the person to try again, or to go on [withoutBackup].
  Future<UpgradeBackupFailed?> prepare({bool withoutBackup = false}) async =>
      await bringUp?.call(withoutBackup: withoutBackup);

  /// Opens the inbox; none off Android.
  final Future<InboxSource> Function()? inbox;

  /// The rows the last [load] set aside; none where nothing is.
  final List<QuarantinedRow> Function()? quarantined;

  /// The categories the last [load] found renamed; none where none is.
  final List<Reconnected> Function()? reconnected;

  Future<SessionStart> open() async {
    final ledger = await load();
    final aside = quarantined?.call() ?? const <QuarantinedRow>[];
    final renamed = reconnected?.call() ?? const <Reconnected>[];
    final inbox = await readInbox(ledger);
    checkIntegrity(ledger);
    splitPast(ledger);
    final due = bookDue(ledger);
    return SessionStart(
      ledger,
      inbox: inbox,
      booked: due.booked,
      held: due.held,
      selfBooked: _toTell(),
      quarantined: aside,
      reconnected: renamed,
    );
  }

  /// The ledger came back to the front while open: what was confirmed on
  /// notifications meanwhile is booked, and what fell due is booked, as
  /// on opening it (the app may have stayed alive in the background, so
  /// opening is not the only way back).
  Future<SessionResume> resume(Ledger ledger) async {
    final inbox = await readInbox(ledger);
    splitPast(ledger);
    final due = bookDue(ledger);
    return SessionResume(
      inbox: inbox,
      booked: due.booked,
      held: due.held,
      selfBooked: _toTell(),
    );
  }

  /// The inbox read under way, so two (opening, then coming back at once)
  /// do not read the same items.
  Future<InboxOutcome?>? _reading;

  /// Applies the inbox, then empties it once what it booked is kept: an
  /// item stays until its booking is written to the book, so a write that
  /// fails, or the app stopped before it was done, leaves it to be
  /// applied again (applying one again books nothing twice: its day is
  /// booked already). Opening the inbox also writes its public key, which
  /// the notifications seal with.
  Future<InboxOutcome?> readInbox(Ledger ledger) async {
    for (var under = _reading; under != null; under = _reading) {
      await under;
    }
    final reading = _reading = _readInbox(ledger);
    try {
      return await reading;
    } finally {
      _reading = null;
    }
  }

  Future<InboxOutcome?> _readInbox(Ledger ledger) async {
    final open = inbox;
    if (open == null) return null;
    try {
      final source = await open();
      final items = await source.read();
      if (items.isEmpty) return null;
      final (:heard, :rest) = sortInbox(items);
      final booked = take(ledger, heard);
      final outcome = applyInbox(rest, inboxBookOf(ledger));
      if (!await ledger.keptAll()) {
        // The book is read back without the bookings; the items stay.
        ErrorLog.instance.record(
          ErrorSteps.inbox,
          StateError('bookings not kept'),
        );
        failed?.call(QuietStep.autoBooking);
        return null;
      }
      for (final item in items) {
        await source.remove(item.name);
      }
      _selfBooked = bothBooked(_selfBooked, booked);
      return outcome;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.inbox, error, stack);
      failed?.call(QuietStep.autoBooking);
      return null;
    }
  }

  /// Notes in the diagnostics log each kind of record that names another
  /// the book no longer has, once: the sums still add up, but the book is
  /// not as it was written. A check that cannot finish does not keep the
  /// book from opening. Either is told ([QuietStep.integrityCheck]).
  void checkIntegrity(Ledger ledger) {
    final List<IntegrityProblem> found;
    try {
      found = ledger.integrityService.problems();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.bookCheck, error, stack);
      failed?.call(QuietStep.integrityCheck);
      return;
    }
    final kinds = {for (final problem in found) '$problem': problem};
    for (final problem in kinds.values) {
      ErrorLog.instance.record(ErrorSteps.bookCheck, problem);
    }
    if (kinds.isNotEmpty) failed?.call(QuietStep.integrityCheck);
  }

  /// Puts the shares of 過往投資 through a split come into effect since
  /// the book was last open; tried again the next time when it fails.
  void splitPast(Ledger ledger) {
    try {
      LedgerPastTrades.catchUp(ledger);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.pastSplits, error, stack);
    }
  }

  /// Books the recurring items marked to book themselves whose day has
  /// come, and lists those left to confirm. Also when the app comes back,
  /// as days pass.
  AutoBooking bookDue(Ledger ledger) {
    try {
      return ledger.recurringCommands.bookDue();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.autoBooking, error, stack);
      failed?.call(QuietStep.autoBooking);
      return AutoBooking.none;
    }
  }
}
