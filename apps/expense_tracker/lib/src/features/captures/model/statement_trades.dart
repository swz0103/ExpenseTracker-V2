import 'package:domain/pdf.dart' show PdfFile, linesOf;
import 'package:ledger_captures/ledger_captures.dart' show TradesTold;
import 'package:ledger_investments/ledger_investments.dart'
    show StatementTrade, readStatementPages;

import '../../../core/ledger/ledger.dart' show CaptureTrade;

/// The trades on a broker's statement ([file]), read as 匯入對帳單 reads
/// one, as 通知匣 has them wait; null for a file with nothing that heads
/// any. One the broker lent money for is counted with those not read: what
/// is paid for it is not what its shares came to, as an entry has it.
TradesTold? readTradesOn(PdfFile file) {
  final read = readStatementPages(linesOf(file, every: true));
  if (read == null) return null;
  final paid = [
    for (final trade in read.trades)
      if (!trade.credit) trade,
  ];
  return (
    trades: [for (final trade in paid) (day: trade.day, trade: _heard(trade))],
    unread: read.unread + read.trades.length - paid.length,
  );
}

CaptureTrade _heard(StatementTrade trade) => CaptureTrade(
  sell: trade.sell,
  name: trade.name,
  code: trade.code,
  shares: trade.shares,
  price: trade.price,
  amount: trade.amount,
  fee: trade.fee,
  tax: trade.tax,
  dayTrade: trade.dayTrade,
  agrees: trade.agrees,
  settles: trade.settles,
);
