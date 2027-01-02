// DATA FILE: edit the table, not the code around it.
//
// Last checked: 2027-01-01. Next check: 2027-04-01.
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
// To add one: append its row. A split in neither table here, such as one
// before 2025 or one of an ETF over the counter, is written by hand: as 配股
// in 過往投資, or as 分割 among the records. Where the closes tell of it, the
// holding's page asks.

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

/// The shares cut up by a change of par value (變更股票面額), in the rows of
/// [taiwanSplitTable].
///
/// Last checked: 2027-01-02. Next check: 2027-04-01.
///
/// Source: 證券櫃檯買賣中心「變更股票面額恢復買賣參考價格」,
///   https://www.tpex.org.tw/www/zh-tw/bulletin/pvChgRslt, for 2025-01-01
///   to 2026-12-31. Retrieved: 2027-01-02. The ratio is the exchange's own
///   變更股票面額換股率.
/// Those of listed stocks are at 臺灣證券交易所, which did not answer the
/// retrieval, and are not in it yet:
///   https://www.twse.com.tw/zh/announcement/change/twtb8u.html
const taiwanParChangeTable = '''
5314,2025-03-31,1,20
8932,2026-03-09,1,2
8937,2026-04-13,1,4
3086,2026-04-20,1,10
5904,2026-08-10,1,10
4747,2026-08-31,1,2
6870,2026-12-28,1,4
''';

/// [from] shares of [code] became [to] on [day], the first it traded in
/// the new ones.
final class StockSplit {
  const StockSplit(
    this.code,
    this.day, {
    required this.from,
    required this.to,
    this.parChange = false,
  });

  final String code;

  /// Midnight UTC of the day.
  final DateTime day;
  final int from;
  final int to;

  /// Whether it is a company's change of par value rather than an ETF's
  /// split: these came to be known after books had trades of them.
  final bool parChange;

  /// What [shares] became: the part of a share is paid in cash.
  int after(int shares) => shares * to ~/ from;
}

/// The splits of [code] up to [until], oldest first.
List<StockSplit> taiwanSplitsOf(String code, {required DateTime until}) => [
  for (final split in _splits)
    if (split.code == code && !split.day.isAfter(until)) split,
];

final _splits = [
  for (final table in [taiwanSplitTable, taiwanParChangeTable])
    for (final line in table.trim().split('\n'))
      if (line.split(',') case [final code, final day, final from, final to])
        StockSplit(
          code,
          DateTime.parse('${day}T00:00:00Z'),
          from: int.parse(from),
          to: int.parse(to),
          parChange: identical(table, taiwanParChangeTable),
        ),
]..sort((a, b) => a.day.compareTo(b.day));
