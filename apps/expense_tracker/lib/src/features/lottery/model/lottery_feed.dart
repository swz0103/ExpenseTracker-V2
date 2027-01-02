import 'package:ledger_import_export/ledger_import_export.dart'
    show invoiceNumberIn, invoiceNumberShape, namesBusiness;
import 'package:ledger_lottery/ledger_lottery.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/lottery_messages.dart';
import '../../../core/platform/sync_job.dart';
import 'lottery_numbers.dart';

/// Where the winning numbers come from: the ministry's feed, as text.
abstract interface class LotteryPort {
  Future<String> feed();
}

/// The winning numbers of the invoice lottery, downloaded into [numbers]:
/// when 發票對獎 is opened, and as the app is opened or comes back while
/// the last draw's are missing and the book holds an invoice for it
/// ([wanted]). The feed is one file, the same for everyone: nothing of the
/// book is sent, not even how many invoices there are (docs/privacy.md).
final class LotteryFeed extends SyncJob {
  LotteryFeed(this.numbers, {this._port, super.clock})
    : super(LotteryMessages.job, gap: tryAgainAfter);

  /// How long after a try the next one waits, unless asked for outright:
  /// on the day of a draw the numbers come in the afternoon.
  static const tryAgainAfter = Duration(hours: 1);

  final LotteryNumbers numbers;

  /// None in the preview and in most tests: nothing is downloaded there.
  final LotteryPort? _port;

  bool get canFetch => _port != null;

  @override
  Future<void> refresh({bool force = false}) async {
    final port = _port;
    if (port == null) return;
    await attempt(() async {
      final read = readNumbersFeed(await port.feed());
      if (read.isEmpty) return LotteryMessages.unreadable;
      numbers.keep(read);
      return null;
    }, force: force);
  }

  /// Whether the numbers of the last draw are to be looked for by
  /// themselves on [today]: there are none of the ministry's yet, and
  /// [entries] hold an invoice they could be held against.
  bool wanted(EntryReader entries, DateTime today) {
    final last = DrawPeriod.latestDrawn(today);
    return (numbers[last]?.typed ?? true) &&
        lotteryInvoices(entries, last, today).isNotEmpty;
  }
}

/// The invoices of [period] among [entries] as of [today]: each entry
/// whose note carries an invoice's number, as a scan or an import writes
/// it, and does not say it is made out to a business, which cannot claim.
List<LotteryInvoice> lotteryInvoices(
  EntryReader entries,
  DrawPeriod period,
  DateTime today,
) => invoicesOf(
  [
    for (final month in [period.first, period.second])
      // Exception to as-of-today: invoicesOf leaves out what is still
      // to come.
      ...entries.inMonth(month.year, month.month),
  ],
  today,
  numberIn: _numberIn,
);

/// The number in [entry]'s note when it is whole; a note can say 發票 and
/// then anything.
String? _numberIn(Entry entry) {
  final number = invoiceNumberIn(entry.note);
  return number != null && _whole.hasMatch(number) && !namesBusiness(entry.note)
      ? number
      : null;
}

final _whole = RegExp('^$invoiceNumberShape\$');
