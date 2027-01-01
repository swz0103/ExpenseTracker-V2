// DATA FILE: edit the table, not the code around it.
//
// The ETFs that split (分割) or joined (反分割) their shares on TWSE, by the
// day they traded again: that day's trades are in the new shares, those
// before it in the old.
//
// Source: 臺灣證券交易所「ETF分割(反分割)恢復買賣參考價格」(TWTCAU),
//   https://www.twse.com.tw/zh/announcement/split/twtcau.html, for
//   2025-01-01 to 2026-12-31. Retrieved: 2027-01-01. The ratio is the close
//   before over the reference price after, which the test checks.
//
// To add one: append its row. A split not listed here, such as one before
// 2025, one of a stock or one over the counter, is written by hand: as 配股
// in 過往投資, or as 分割 among the records.

/// The table, one row per line: `code,day,shares before,shares after`.
const taiwanSplitTable = '''
00676R,2025-02-19,6,1
00663L,2025-06-11,1,7
0050,2025-06-18,1,4
00673R,2025-10-22,4,1
00706L,2025-10-22,4,1
0052,2025-11-26,1,7
00715L,2025-12-10,2,1
00631L,2026-03-31,1,22
00674R,2026-04-22,5,1
00685L,2026-07-07,1,24
00662,2026-11-17,1,5
0053,2026-12-08,1,8
''';

/// [from] shares of [code] became [to] on [day], the first it traded in
/// the new ones.
final class StockSplit {
  const StockSplit(this.code, this.day, {required this.from, required this.to});

  final String code;

  /// Midnight UTC of the day.
  final DateTime day;
  final int from;
  final int to;

  /// What [shares] became: the part of a share is paid in cash.
  int after(int shares) => shares * to ~/ from;
}

/// The splits of [code] up to [until], oldest first.
List<StockSplit> taiwanSplitsOf(String code, {required DateTime until}) => [
  for (final split in _splits)
    if (split.code == code && !split.day.isAfter(until)) split,
];

final _splits = [
  for (final line in taiwanSplitTable.trim().split('\n'))
    if (line.split(',') case [final code, final day, final from, final to])
      StockSplit(
        code,
        DateTime.parse('${day}T00:00:00Z'),
        from: int.parse(from),
        to: int.parse(to),
      ),
]..sort((a, b) => a.day.compareTo(b.day));
