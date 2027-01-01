import 'package:core/time/utc_days.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_import_export/ledger_import_export.dart'
    show hasInvoice, invoiceNumberIn;

import '../core/diagnostics/error_log.dart';
import '../core/diagnostics/error_steps.dart';
import '../core/ledger/ledger.dart';
import '../features/captures/model/capture_settings.dart';
import '../features/captures/model/self_booked.dart';
import 'ledger_captures.dart';

/// Takes in the purchases heard of, from the phone's notices or the
/// person's mail: each kept in the book to wait in 通知匣, and, while
/// 刷卡自動入帳 is on, those that leave nothing to ask (`sureOf`) booked
/// at once.
final class CaptureIntake implements SelfBooking {
  CaptureIntake(this._settings);

  final CaptureSettings _settings;

  late final _changes = _settings.watch(const {CaptureTopic.booking});

  @override
  bool get on => _settings.bookSure;

  @override
  void turn({required bool on}) => _settings.update(bookSure: on);

  @override
  void addListener(void Function() listener) => _changes.addListener(listener);

  @override
  void removeListener(void Function() listener) =>
      _changes.removeListener(listener);

  /// Keeps [heard] in [ledger]; what was booked of it, for the person to
  /// be told, or null when nothing was.
  SelfBooked? take(Ledger ledger, List<Capture> heard) {
    final fresh = ledger.captureCommands.hear(_unrecorded(ledger, heard));
    if (!on || fresh.isEmpty) return null;
    final sure = [
      for (final draft in sureOf(LedgerCaptures(ledger), {
        for (final c in fresh) c.id,
      }))
        draft.entry,
    ];
    if (sure.isEmpty) return null;
    try {
      // Exception to undo rule: handed on, to be told with 復原.
      return (count: sure.length, undo: ledger.captureCommands.book(sure));
    } on RecordRefused catch (error, stack) {
      // They wait in 通知匣, where booking them says why it cannot be.
      ErrorLog.instance.record(ErrorSteps.captures, error, stack);
      return null;
    }
  }

  /// [heard] without the e-invoices the book has by their numbers, scanned,
  /// imported or told of by another mail; but one that may not be the
  /// ministry's does not stand for one that is.
  static List<Capture> _unrecorded(Ledger ledger, List<Capture> heard) {
    final known = {
      for (final c in ledger.captures.all)
        if (_numberOf(c) case final number?) (number, unverified: c.unverified),
    };
    bool isNew(Capture c) => switch (_numberOf(c)) {
      null => true,
      final number =>
        !known.contains((number, unverified: false)) &&
            !(c.unverified && known.contains((number, unverified: true))) &&
            !hasInvoice(
              ledger.entries.inMonth,
              dayOf(c.at),
              number,
              shop: c.merchant,
              amount: c.amount,
            ),
    };
    return heard.where(isNew).toList();
  }

  static String? _numberOf(Capture c) => switch (c.invoice) {
    final note? => invoiceNumberIn(note),
    null => null,
  };
}
