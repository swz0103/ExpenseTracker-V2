import 'package:ledger_captures/ledger_captures.dart';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/ledger/ledger.dart';
import '../../../core/platform/sync_job.dart';
import 'mail_box.dart';
import 'mail_settings.dart';

/// What the reading takes of the open book: the day it is there, the
/// purchases it keeps, and where those a mail tells of go.
typedef MailBook = ({
  DateTime today,
  CaptureReader captures,
  void Function(List<Capture> heard) take,
});

/// The mails a bank writes of each purchase, read from the person's Gmail
/// into 通知匣 ([MailReader]) while they have it on ([MailSettings]): as
/// the ledger is opened, and as the app comes back, at most once an hour
/// ([tryAgainAfter]). Which mails were read is known by the purchases the
/// book keeps, so a restored book reads again what it lacks.
final class MailFeed extends SyncJob implements MailAccess {
  MailFeed(
    this._settings,
    this._box, {
    required this._book,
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
    if (_book()?.today case final today?) {
      _settings.turnOn(today.subtract(firstLook));
      await _readNew();
    }
  }, force: true);

  @override
  Future<void> disconnect() async {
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
    final (:today, :captures, :take) = book;
    for (final reader in MailReader.values) {
      final found = await _box.find(reader.searchSince(_from(today)));
      if (_over) return;
      final read = {
        for (final c in captures.all)
          for (final s in c.sources) ?reader.mailOf(s),
      };
      // The earliest first, so one cut short goes on where it stopped.
      for (final id in found.reversed) {
        if (read.contains(id) || _passed.contains(id)) continue;
        final told = await _open(reader, id, today);
        if (_over) return;
        told.isEmpty ? _passed.add(id) : take(told);
      }
    }
    _settings.readUpTo(today);
  }

  /// The purchases the mail [id] tells of; none when it is not [reader]'s.
  Future<List<Capture>> _open(
    MailReader reader,
    String id,
    DateTime today,
  ) async {
    try {
      final mail = await _box.open(id);
      return reader.reads(mail) ? reader.purchasesIn(mail) : const [];
    } on MailException catch (error, stack) {
      if (error.problem != MailProblem.unreadable) rethrow;
      // Told once, to be looked at in Gmail, rather than tried for good.
      ErrorLog.instance.record(label, error, stack);
      return [reader.unreadable(id, today)];
    }
  }

  /// The day the mails are looked for from on [today]: the day before they
  /// were last all read (that day's own may have come after), or
  /// [lookBack] where that is earlier; never before it was turned on.
  DateTime _from(DateTime today) {
    final since = _settings.since ?? today;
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
