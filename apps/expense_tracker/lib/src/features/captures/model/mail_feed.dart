import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_import_export/ledger_import_export.dart'
    show invoiceNote;

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/ledger/ledger.dart';
import '../../../core/platform/sync_job.dart';
import 'mail_box.dart';
import 'mail_settings.dart';
import 'self_booked.dart';

/// What the reading takes of the open book: what it has of the purchases
/// read, and where those a mail tells of go, which says what it booked of
/// them by itself.
typedef MailBook = ({
  CapturesBook captures,
  SelfBooked? Function(List<Capture> heard) take,
});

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

  @override
  BillLock get bill => _settings.billPassword != null
      ? BillLock.open
      : _billWrong
      ? BillLock.wrong
      : BillLock.shut;
  var _billWrong = false;

  @override
  BillFound? get billFound => _billFound;
  BillFound? _billFound;

  /// A person's number has its letter in capitals, as the bank wants it.
  @override
  Future<void> openBills(String? password) async {
    _billWrong = false;
    _billFound = null;
    _settings.openBillsWith(password?.trim().toUpperCase());
    notifyListeners();
    if (password != null) await refresh(force: true);
  }

  @override
  Future<void> disconnect() async {
    _billWrong = false;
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
            MailProblem.unreadable => CaptureWords.mailRefused,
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
    try {
      for (final reader in MailReader.values) {
        if (reader.locked && _settings.billPassword == null) continue;
        await for (final told in _new(reader, book)) {
          booked = bothBooked(booked, book.take(told));
        }
      }
      if (!_over) _settings.readUpTo(book.captures.today);
    } finally {
      // Also when a later mail stopped the run.
      if (booked != null && !_gone) _told(booked);
    }
  }

  /// What each of [reader]'s mails not read before tells of, the earliest
  /// first, so a run cut short goes on where it stopped; no more once it
  /// is not wanted, or one stays shut.
  Stream<List<Capture>> _new(MailReader reader, MailBook book) async* {
    final (:captures, take: _) = book;
    final found = await _box.find(
      reader.searchSince(_from(captures.today, reader)),
    );
    if (_over) return;
    final read = _readOf(reader, captures);
    for (final id in found.reversed) {
      if (read.contains(id) || _passed.contains(id)) continue;
      if (reader.locked && id == _settings.billRead) continue;
      final told = await _open(reader, id, captures);
      if (_over || told == null) return;
      if (told.isEmpty) {
        _passed.add(id);
        // A large file: not fetched again at the next start either.
        if (reader.locked) _settings.readBill(id);
      } else {
        yield told;
        // One the book has all of already is not opened again this run.
        if (!_readOf(reader, captures).contains(id)) _passed.add(id);
      }
    }
  }

  /// The mails of [reader] the book keeps a purchase of.
  static Set<String> _readOf(MailReader reader, CapturesBook captures) => {
    for (final c in [...captures.waiting, ...captures.done])
      for (final s in c.sources) ?reader.mailOf(s),
  };

  /// The purchases the mail [id] tells of; none when it is not [reader]'s,
  /// and null when its file did not open, with the password forgotten.
  Future<List<Capture>?> _open(
    MailReader reader,
    String id,
    CapturesBook captures,
  ) async {
    try {
      final mail = await _box.open(id, file: reader.file);
      if (!reader.reads(mail)) return const [];
      final told = reader.purchasesIn(mail, (
        noteOf: invoiceNote,
        inflate: _inflated,
        billPassword: _settings.billPassword,
        book: captures,
        onBill: (found) => _billFound = found,
      ));
      if (told == null) {
        // Asked for again, not tried again.
        _settings.openBillsWith(null);
        _billWrong = true;
      }
      return told;
    } on MailException catch (error, stack) {
      if (error.problem != MailProblem.unreadable) rethrow;
      // Told once, to be looked at in Gmail, rather than tried for good.
      ErrorLog.instance.record(label, error, stack);
      return [reader.unreadable(id, captures.today)];
    }
  }

  /// The most a packed part of a file may hold: a page's words are a
  /// thousandth of it. One made to fill the phone's memory is refused.
  static const mostInflated = 16 * 1024 * 1024;

  static List<int> _inflated(List<int> packed) {
    final out = BytesBuilder(copy: false);
    final into = ZLibDecoder().startChunkedConversion(_UpTo(out, mostInflated));
    const step = 16 * 1024;
    for (var at = 0; at < packed.length; at += step) {
      into.add(packed.sublist(at, min(at + step, packed.length)));
    }
    into.close();
    return out.takeBytes();
  }

  /// The day [reader]'s mails are looked for from on [today]: the day
  /// before they were last all read (that day's own may have come after),
  /// or [lookBack] where that is earlier; never before it was turned on,
  /// but for how much earlier the last one may have come
  /// ([MailReader.before]).
  DateTime _from(DateTime today, MailReader reader) {
    final since = (_settings.since ?? today).subtract(reader.before);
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

/// Gathers bytes in [_out], [_most] at most.
final class _UpTo extends ByteConversionSinkBase {
  _UpTo(this._out, this._most);

  final BytesBuilder _out;
  final int _most;

  @override
  void add(List<int> chunk) {
    if (_out.length + chunk.length > _most) {
      throw const FormatException('A file that unpacks to too much.');
    }
    _out.add(chunk);
  }

  @override
  void close() {}
}
