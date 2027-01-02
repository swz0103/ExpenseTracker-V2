import 'package:flutter/foundation.dart' show compute;
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_import_export/ledger_import_export.dart'
    show invoiceNote;

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/ledger/ledger.dart';
import '../../../core/platform/sync_job.dart';
import '../../../core/platform/unpacked.dart';
import 'mail_box.dart';
import 'mail_settings.dart';
import 'self_booked.dart';
import 'statement_trades.dart';

/// What the reading takes of the open book: what it has of the purchases
/// read, and where those a mail tells of go, which says what it booked of
/// them by itself.
typedef MailBook = ({
  CapturesBook captures,
  SelfBooked? Function(List<Capture> heard) take,
});

/// What a mail opened tells of; when its file stayed shut, what stands for
/// it.
typedef _Opened = ({List<Capture> told, bool shut});

/// The mails a bank writes of each purchase and with each month's bill, and
/// the ministry of each month's e-invoices, read from the person's Gmail into 通知匣
/// ([MailReader]) while they have it on ([MailSettings]): as
/// the ledger is opened, and as the app comes back, at most once an hour
/// ([tryAgainAfter]). Which mails were read is known by the purchases the
/// book keeps, so a restored book reads again what it lacks.
final class MailFeed extends SyncJob implements MailAccess {
  MailFeed(
    this._settings,
    this._box, {
    required this._book,
    required this._told,
    required this._leaveShared,
    super.clock,
  }) : super(ErrorSteps.mail, gap: tryAgainAfter);

  /// How long after a try the next one waits, unless asked for outright:
  /// a bank writes once a day.
  static const tryAgainAfter = Duration(hours: 1);

  /// How far back the mails are read as it is turned on.
  static const firstLook = Duration(days: 7);

  /// How far back they are looked through every time, for a book restored
  /// from a backup made since.
  static const lookBack = Duration(days: 30);

  /// How often a mail is tried that Gmail fails to give, or that the app
  /// ends at as it is read, before it is told as one not read; and how
  /// many that fail stop a run, as it is then Gmail's fault.
  static const mostTries = 3;

  final MailSettings _settings;
  final MailBox _box;

  /// The open book; null before it is.
  final MailBook? Function() _book;

  /// Tells the person what a run booked by itself, once.
  final void Function(SelfBooked booked) _told;

  /// Whether the leave Google gives the app is used for something else
  /// too, the backups on Drive: it is taken back only whole.
  final bool Function() _leaveShared;

  /// Mails found and opened this run that were none after all.
  final _passed = <String>{};

  /// Let go (the ledger locked): what is still coming is not kept.
  var _gone = false;

  /// Whether what is still coming is not wanted any more.
  bool get _over => _gone || !on;

  @override
  bool get offered => true;

  @override
  bool get on => _settings.since != null;

  @override
  bool get stuck => _stuck;
  var _stuck = false;

  @override
  Future<void> connect() => _try(() async {
    if (!await _box.signIn()) {
      throw const MailException(MailProblem.notAllowed);
    }
    if (_book()?.captures.today case final today?) {
      _settings.turnOn(today.subtract(firstLook));
      await _readNew();
    }
  }, force: true);

  /// Those whose password opened none of their files, this run of the app.
  final _wrong = <MailReader>{};

  MailLock _lockOf(MailReader reader) => _settings.passwordOf(reader) != null
      ? MailLock.open
      : _wrong.contains(reader)
      ? MailLock.wrong
      : MailLock.shut;

  @override
  MailLock get bill => _lockOf(MailReader.cathayBill);

  @override
  BillFound? get billFound => _billFound;
  BillFound? _billFound;

  @override
  Future<void> openBills(String? password) async {
    _wrong.remove(MailReader.cathayBill);
    _billFound = null;
    _settings.openBillsWith(password == null ? null : _typed(password));
    notifyListeners();
    if (password != null) await refresh(force: true);
  }

  /// A person's number has its letter in capitals, as the banks want it.
  static String _typed(String password) => password.trim().toUpperCase();

  @override
  bool get tradesOn => _settings.tradesSince != null;

  @override
  MailLock get trades => _lockOf(MailReader.cathayTrades);

  @override
  int? get tradesFound => _tradesFound;
  int? _tradesFound;

  @override
  Future<void> openTrades(String? password) async {
    final today = _book()?.captures.today;
    if (password != null && today == null) return;
    _wrong.remove(MailReader.cathayTrades);
    _tradesFound = null;
    if (password == null) {
      _settings.stopTrades();
    } else {
      _settings.readTrades(today!.subtract(lookBack), _typed(password));
    }
    notifyListeners();
    if (password != null) await refresh(force: true);
  }

  @override
  Future<void> openTradesAsBills() async {
    if (_settings.passwordOf(MailReader.cathayBill) case final password?) {
      await openTrades(password);
    }
  }

  @override
  Future<void> disconnect() async {
    _wrong.clear();
    _settings.turnOff();
    notifyListeners();
    await _box.signOut(keepLeave: _leaveShared());
  }

  @override
  Future<void> refresh({bool force = false}) async {
    if (on) await _try(_readNew, force: force);
  }

  /// Runs [work] as one try, what Gmail said no to told in words of its
  /// own; the phone being offline as any download's is.
  Future<void> _try(Future<void> Function() work, {required bool force}) =>
      attempt(() async {
        _stuck = false;
        try {
          await work();
          return null;
        } on MailException catch (error, stack) {
          final words = switch (error.problem) {
            MailProblem.offline => null,
            MailProblem.notAllowed => CaptureWords.mailNotAllowed,
            MailProblem.notSetUp => CaptureWords.mailNotSetUp,
            MailProblem.refused ||
            MailProblem.unreadable ||
            MailProblem.failed ||
            MailProblem.gone => CaptureWords.mailRefused,
          };
          if (words == null) rethrow;
          ErrorLog.instance.record(label, error, stack);
          _stuck = true;
          return words;
        }
      }, force: force);

  Future<void> _readNew() async {
    final book = _book();
    if (book == null) return;
    SelfBooked? booked;
    final failed = <MailException>[];
    try {
      for (final reader in MailReader.values) {
        if (reader.locked && _settings.passwordOf(reader) == null) continue;
        await for (final told in _new(reader, book, failed)) {
          booked = bothBooked(booked, book.take(told));
        }
        if (failed.length >= mostTries) break;
      }
      if (_over) return;
      // Told of, and looked for again, once the others are in.
      // Exception to error data: one of the mail box's own, as it came.
      if (failed.firstOrNull case final error?) throw error;
      _settings.readUpTo(book.captures.today);
    } finally {
      // Also when a later mail stopped the run.
      if (booked != null && !_gone) _told(booked);
    }
  }

  /// What each of [reader]'s mails not read before tells of, the earliest
  /// first, so a run cut short goes on where it stopped; no more once it
  /// is not wanted. One Gmail fails to give is passed over and added to
  /// those that [failed], until they are too many ([mostTries]).
  ///
  /// One whose file stays shut says the password is wrong only when that
  /// opened none, this time or before: a mail locked with something else
  /// is easily sent. The password is forgotten then, to be asked for
  /// again, not tried again; otherwise such a mail is told as unread.
  Stream<List<Capture>> _new(
    MailReader reader,
    MailBook book,
    List<MailException> failed,
  ) async* {
    final (:captures, take: _) = book;
    final found = await _box.find(
      reader.searchSince(_from(captures.today, reader)),
    );
    if (_over) return;
    final bills = reader == MailReader.cathayBill;
    final read = _readOf(reader, captures);
    final shut = <Capture>[];
    final failedBefore = failed.length;
    for (final id in found.reversed) {
      if (read.contains(id) || _passed.contains(id)) continue;
      if (bills && id == _settings.billRead) continue;
      final _Opened opened;
      try {
        opened = await _open(reader, id, captures);
      } on MailException catch (error) {
        // Recorded as the run ends, which then says so.
        if (error.problem != MailProblem.failed) rethrow;
        failed.add(error);
        if (failed.length >= mostTries) return;
        continue;
      }
      if (_over) return;
      final told = opened.told;
      if (opened.shut) {
        shut.addAll(told);
      } else if (told.isEmpty) {
        _passed.add(id);
        // A large file: not fetched again at the next start either.
        if (bills) _settings.readBill(id);
      } else {
        yield told;
        // One the book has all of already is not opened again this run.
        if (!_readOf(reader, captures).contains(id)) _passed.add(id);
      }
    }
    if (shut.isEmpty) return;
    if (_settings.hasOpened(reader)) {
      yield shut;
    } else if (failed.length == failedBefore) {
      // None that may still come could show it to be right.
      _settings.letGoOf(reader);
      _wrong.add(reader);
    }
  }

  /// The mails of [reader] the book keeps a purchase of.
  static Set<String> _readOf(MailReader reader, CapturesBook captures) => {
    for (final c in [...captures.waiting, ...captures.done])
      for (final s in c.sources) ?reader.mailOf(s),
  };

  /// The purchases the mail [id] tells of; none when it is not [reader]'s
  /// or is gone. One that cannot be read, whatever is wrong with it, is
  /// told once by its subject, to be looked at in Gmail, rather than tried
  /// for good or left to hold up those after it.
  Future<_Opened> _open(
    MailReader reader,
    String id,
    CapturesBook captures,
  ) async {
    _Opened all(List<Capture> told) => (told: told, shut: false);
    final unread = all([reader.unreadable(id, captures.today)]);
    if (_settings.triesOf(id) >= mostTries) {
      _settings.endTries(id);
      return unread;
    }
    final Mail mail;
    try {
      mail = await _box.open(id, file: reader.file);
    } on MailException catch (error, stack) {
      switch (error.problem) {
        case MailProblem.gone:
          _settings.endTries(id);
          return all(const []);
        case MailProblem.failed:
          _settings.tryMail(id);
          if (_settings.triesOf(id) < mostTries) rethrow;
        case MailProblem.unreadable:
          break;
        case MailProblem.notAllowed ||
            MailProblem.offline ||
            MailProblem.notSetUp ||
            MailProblem.refused:
          rethrow;
      }
      ErrorLog.instance.record(label, error, stack);
      _settings.endTries(id);
      return unread;
    }
    // Kept first: one that ends the app is then not read at every start.
    _settings.tryMail(id);
    await _settings.saved;
    try {
      if (!reader.reads(mail)) return all(const []);
      final read = await compute(_readApart, (
        reader,
        mail,
        _settings.passwordOf(reader),
      ));
      if (read == null) return (told: [reader.unread(mail)], shut: true);
      if (read.unlocked) _settings.opened(reader);
      final told = read.newIn(captures, onBill: (found) => _billFound = found);
      if (reader == MailReader.cathayTrades) _countTrades(told);
      return all(told);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(label, error, stack);
      return all([reader.unread(mail)]);
    } finally {
      _settings.endTries(id);
    }
  }

  void _countTrades(List<Capture> told) => _tradesFound =
      (_tradesFound ?? 0) + told.where((c) => c.trade != null).length;

  /// What a mail tells of, on a thread of its own: a page or a file can be
  /// made to take a while.
  static MailRead? _readApart((MailReader, Mail, String? password) asked) {
    final (reader, mail, password) = asked;
    return reader.read(mail, (
      noteOf: invoiceNote,
      inflate: unpacked,
      password: password,
      readTrades: readTradesOn,
    ));
  }

  /// The day [reader]'s mails are looked for from on [today]: the day
  /// before they were last all read (that day's own may have come after),
  /// or [lookBack] where that is earlier; never before it was turned on,
  /// but for how much earlier the last one may have come
  /// ([MailReader.before]), nor before the trades were.
  DateTime _from(DateTime today, MailReader reader) {
    final on = (_settings.since ?? today).subtract(reader.before);
    final since = switch (_settings.tradesSince) {
      final own? when reader == MailReader.cathayTrades && own.isAfter(on) =>
        own,
      _ => on,
    };
    final readOn = _settings.readOn;
    if (readOn == null) return since;
    final last = readOn.subtract(const Duration(days: 1));
    final back = today.subtract(lookBack);
    final from = last.isBefore(back) ? last : back;
    return from.isBefore(since) ? since : from;
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}
