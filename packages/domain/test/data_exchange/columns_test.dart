import 'package:domain/data_exchange.dart';
import 'package:test/test.dart';

void main() {
  test('the NT\$ worth column keeps the name files were written with', () {
    expect(homeAmountColumn, '台幣金額');
    expect(ExchangeColumn.home.name, '台幣金額');
  });

  test('the header: the columns of files written before, in their order, '
      'then those added since', () {
    expect(exchangeHeader, [
      '日期',
      '類型',
      '金額',
      '帳戶',
      '轉入帳戶',
      '分類',
      '商家',
      '標籤',
      '備註',
      '代號',
      '股數',
      '手續費',
      '稅',
      '分期',
      '轉入金額',
      '台幣金額',
      '成本算法',
      '當沖',
      '標記',
      '編號',
      '退款對象',
      '群組',
      '定期',
      // What tells two accounts of one name apart.
      '帳戶編號',
      '轉入帳戶編號',
      '還款期數',
      '抵銷對象',
      '手續費分類',
      '帳戶種類',
      '轉入帳戶種類',
      '成交價',
    ]);
  });

  test('a column added since is written only when a line has words in it, so '
      'a file with no use for it is the file written before', () {
    List<String> row(Map<ExchangeColumn, String> cells) => [
      for (final c in ExchangeColumn.values) cells[c] ?? '',
    ];
    const before = 25;
    final plain = exchangeTable([
      row({ExchangeColumn.date: '2026-10-01', ExchangeColumn.amount: '120'}),
    ]);
    expect(plain.first, exchangeHeader.take(before));
    expect(plain.last, hasLength(before));
    expect(exchangeTable(const []), [exchangeHeader.take(before)]);

    final used = exchangeTable([
      row({ExchangeColumn.amount: '120'}),
      row({ExchangeColumn.amount: '500', ExchangeColumn.settles: 'l2'}),
    ]);
    expect(used.first, [...exchangeHeader.take(before), '抵銷對象']);
    expect([for (final r in used.skip(1)) r.last], ['', 'l2']);
  });

  test('only 日期 and 金額 are required', () {
    expect(
      [
        for (final c in ExchangeColumn.values)
          if (c.required) c.name,
      ],
      ['日期', '金額'],
    );
  });

  group('a file\'s header', () {
    test('finds columns by name, trimmed, the first of two', () {
      final header = ExchangeHeader([' 金額 ', '備註', '日期', '備註']);
      expect(header.missing, isEmpty);
      expect(header.has(ExchangeColumn.kind), isFalse);
      final row = ['120', ' 午餐 ', '2026-10-01', '晚餐'];
      expect(header.cell(row, ExchangeColumn.amount), '120');
      expect(header.cell(row, ExchangeColumn.note), '午餐');
      // No such column, and a row that stops short.
      expect(header.cell(row, ExchangeColumn.kind), '');
      expect(header.cell(['120'], ExchangeColumn.date), '');
    });

    test('takes another app\'s name for the kind when it has no 類型', () {
      for (final name in ['收支', '收/支', '收／支', '收支類型']) {
        final header = ExchangeHeader(['日期', '金額', name]);
        final row = ['2026-10-01', '120', '支出'];
        expect(header.has(ExchangeColumn.kind), isTrue, reason: name);
        expect(header.cell(row, ExchangeColumn.kind), '支出', reason: name);
      }
      // Its own name first, wherever it stands; and never written so.
      expect(
        ExchangeHeader(['收支', '類型']).cell(['支出', '收入'], ExchangeColumn.kind),
        '收入',
      );
      expect(exchangeHeader, isNot(contains('收支')));
    });

    test('names the required columns it lacks', () {
      expect(ExchangeHeader(['備註']).missing, [
        ExchangeColumn.date,
        ExchangeColumn.amount,
      ]);
      expect(ExchangeHeader(['日期']).missing, [ExchangeColumn.amount]);
    });
  });
}
