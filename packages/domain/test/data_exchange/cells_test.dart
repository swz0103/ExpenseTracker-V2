import 'dart:math' show Random;

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/money/amount_parser.dart';
import 'package:domain/data_exchange.dart';
import 'package:test/test.dart';

void main() {
  test('a day is written as 2026-03-05 and read by the import rule', () {
    const cell = DayCell();
    expect(cell.write(BusinessDate(2026, 3, 5)), '2026-03-05');
    expect((cell.read('115/3/5') as DayRead).date, BusinessDate(2026, 3, 5));
    expect(
      (cell.read(
        '2026-10-02',
        latest: BusinessDate(2026, 10, 1),
      ) as DayRefused).problem,
      DayProblem.tooLate,
    );
  });

  group('amounts', () {
    const cell = AmountCell();
    test('in the currency\'s smallest unit, NT\$ and commas read', () {
      expect(cell.read('1,200', 'TWD').minorOrNull, 1200);
      expect(cell.read('NT\$ 85', 'TWD').minorOrNull, 85);
      expect(cell.read('-NT\$5', 'TWD').minorOrNull, -5);
      // 12.5 dollars is 1250 cents.
      expect(cell.read('12.5', 'USD').minorOrNull, 1250);
    });
    test('what could be read two ways is refused, empty is empty', () {
      expect(
        (cell.read('1.234,50', 'TWD') as AmountRefused).problem,
        AmountProblem.ambiguous,
      );
      expect(
        (cell.read('', 'TWD') as AmountRefused).problem,
        AmountProblem.empty,
      );
    });
    test('written as typed into a field', () {
      expect(cell.write(123450, 'USD'), '1234.50');
      expect(cell.write(300, 'TWD'), '300');
      expect(cell.write(null, 'TWD'), '');
    });
    test('an accountant\'s negative, (1,200) or 1,200-', () {
      expect(cell.read('(1,200)', 'TWD').minorOrNull, -1200);
      expect(cell.read('1,200-', 'TWD').minorOrNull, -1200);
      // 12.50 dollars is 1250 cents.
      expect(cell.read('(12.50)', 'USD').minorOrNull, -1250);
      expect(cell.read('(-5)', 'TWD'), isA<AmountRefused>());
      expect(cell.read('5--', 'TWD'), isA<AmountRefused>());
    });

    test('NT\$ inside or outside the brackets', () {
      for (final text in [
        'NT\$(1,200)',
        '(NT\$1,200)',
        r'($1,200)',
        '(NT\$ 1,200)',
      ]) {
        expect(cell.read(text, 'TWD').minorOrNull, -1200, reason: text);
      }
      expect(cell.read('(NT\$)', 'TWD'), isA<AmountRefused>());
    });

    test('a coded amount names its currency first, read past it', () {
      expect(cell.write(1250, 'USD', coded: true), 'USD 12.50');
      expect(cell.write(300, 'JPY', coded: true), 'JPY 300');
      expect(cell.write(null, 'USD', coded: true), '');
      expect(AmountCell.codeOf('USD 12.50'), 'USD');
      expect(AmountCell.codeOf(' JPY  300'), 'JPY');
      // Not a code the app offers, no space after it, or none at all.
      expect(AmountCell.codeOf('XYZ 12.50'), isNull);
      expect(AmountCell.codeOf('USD12.50'), isNull);
      expect(AmountCell.codeOf('12.50'), isNull);
      // 12.50 dollars is 1250 cents.
      expect(cell.read('USD 12.50', 'USD').minorOrNull, 1250);
      expect(cell.read('JPY 300', 'JPY').minorOrNull, 300);
      expect(cell.read('USD -12.50', 'USD').minorOrNull, -1250);
      // An unknown code is not read past.
      expect(cell.read('XYZ 12.50', 'USD'), isA<AmountRefused>());
    });

    test('an amount named in another currency than the account\'s is '
        'refused, never read in the account\'s', () {
      for (final (text, currency) in [
        ('USD 12.50', 'TWD'),
        ('JPY 300', 'USD'),
        ('TWD 100', 'JPY'),
      ]) {
        expect(
          cell.read(text, currency),
          isA<AmountRefused>().having(
            (r) => r.problem,
            'problem',
            AmountProblem.otherCurrency,
          ),
          reason: '$text in $currency',
        );
      }
      expect(cell.read('TWD 100', 'TWD').minorOrNull, 100);
    });
  });

  test('counts: empty for 0, commas read, words refused', () {
    const cell = CountCell();
    expect(cell.write(0), '');
    expect(cell.write(1000), '1000');
    expect(cell.read(''), 0);
    expect(cell.read('1,000'), 1000);
    expect(cell.read('很多'), isNull);
    // A count is never below zero.
    expect(cell.read('-5'), isNull);
    expect(cell.read('-1,000'), isNull);
    expect(cell.read('0'), 0);
  });

  test('a share\'s price: a plain decimal as the quote writes it, empty for '
      'none', () {
    const cell = PriceCell();
    expect(cell.write(96.35), '96.35');
    expect(cell.write(96.3571), '96.3571');
    expect(cell.write(1200), '1200');
    expect(cell.write(0.05), '0.05');
    expect(cell.write(null), '');
    for (final price in [96.35, 96.3571, 1200.0, 0.05, 999999999.0]) {
      expect(cell.read(cell.write(price)), price);
    }
    expect(cell.read(''), 0);
    expect(cell.read(' 1,234.5 '), 1234.5);
    expect(cell.read('NT\$96.35'), 96.35);
    expect(cell.read('-96.35'), -96.35);
    // Finer than a step of a quote: rounded to it.
    expect(cell.read('96.33335'), 96.3334);
    for (final odd in ['市價', '96,35', '1.234,5', '96.35 元', 'USD 96.35']) {
      expect(cell.read(odd), isNull, reason: odd);
    }
    // More than any amount is.
    expect(cell.read('1,000,000,000'), isNull);
  });

  test('flags: 是 or empty; other words say neither', () {
    const cell = FlagCell();
    expect(cell.write(true), '是');
    expect(cell.write(false), '');
    expect(cell.read('是'), isTrue);
    expect(cell.read('TRUE'), isTrue);
    expect(cell.read(''), isFalse);
    expect(cell.read('否'), isFalse);
    expect(cell.read('也許'), isNull);
  });

  test('tags: split at 、 or ; when there, else at spaces', () {
    const cell = TagsCell();
    expect(cell.write(['家用', '早餐']), '家用、早餐');
    // One tag with a space is read back whole.
    expect(cell.write(['出差 台北']), '出差 台北、');
    expect(cell.read('出差 台北、'), ['出差 台北']);
    expect(cell.read('家用、早餐'), ['家用', '早餐']);
    expect(cell.read('出差 台北;家用'), ['出差 台北', '家用']);
    expect(cell.read('家用 早餐'), ['家用', '早餐']);
    expect(cell.read(''), isEmpty);
    // Each once, where first written.
    expect(cell.read('旅行、家用、旅行'), ['旅行', '家用']);
    expect(cell.read('旅行 旅行'), ['旅行']);
  });

  group('tags holding 、 or ;', () {
    const cell = TagsCell();
    test('read back as written, each whole', () {
      for (final tags in [
        ['早;午'],
        ['台北、高雄', '出差'],
        ['a；b', 'c'],
        ['出差 台北;家用'],
        [r'C:\\x、y', r'z\'],
        ['家用', '早餐'],
        ['出差 台北'],
        [r'a\b'],
      ]) {
        expect(cell.read(cell.write(tags)), tags, reason: '$tags');
      }
    });
    test('written as before when nothing needs it', () {
      expect(cell.write(['家用', r'a\b']), r'家用、a\b');
      expect(cell.write(['台北、高雄', '出差']), r'台北\、高雄、出差');
    });
  });

  group('categories holding ; or ；', () {
    const cell = CategoryCell();
    List<(String, int)>? partsOf(CategoryRead read) =>
        read is SplitCategory ? read.parts : null;
    String? nameOf(CategoryRead read) => read is OneCategory ? read.name : null;
    test('a split reads back as written', () {
      for (final parts in [
        [('外食；聚餐', 200), ('飲食', 100)],
        [('a;b', 1), ('c；d;e', 2), (r'f\', 3)],
        [('飲食', 200), ('居家', 100)],
        [(r'x\;y', 5), ('z', 6)],
      ]) {
        expect(
          partsOf(cell.read(cell.write('', parts, 'TWD'), 'TWD')),
          parts,
          reason: '$parts',
        );
      }
    });
    test('one category reads back as written', () {
      for (final name in ['外食；聚餐', '飲食=200;居家=100', r'a\;b', 'A=B', '飲食']) {
        expect(
          nameOf(cell.read(cell.write(name, const [], 'TWD'), 'TWD')),
          name,
          reason: name,
        );
      }
      expect(cell.write('外食；聚餐', const [], 'TWD'), '外食；聚餐');
    });
    test(
      'a file of before, a name with ； in a split, is read as the split',
      () {
        expect(partsOf(cell.read('外食；聚餐=200;飲食=100', 'TWD')), [
          ('外食；聚餐', 200),
          ('飲食', 100),
        ]);
      },
    );
    test('any names of separators, \\, = and spaces read back', () {
      final random = Random(4);
      const letters = ['a', '食', ';', '；', '、', r'\', '=', '1', ' ', ','];
      String name() {
        final n = StringBuffer();
        for (var i = random.nextInt(6); i >= 0; i--) {
          n.write(letters[random.nextInt(letters.length)]);
        }
        final trimmed = n.toString().trim();
        return trimmed.isEmpty ? 'x' : trimmed;
      }

      const tags = TagsCell();
      for (var round = 0; round < 2000; round++) {
        final names = [for (var i = random.nextInt(3); i >= 0; i--) name()];
        final one = names.first;
        expect(nameOf(cell.read(cell.write(one, const [], 'TWD'), 'TWD')), one);
        expect(
          nameOf(
            cell.read(cell.write(one, const [], 'TWD'), 'TWD', split: false),
          ),
          one,
        );
        final parts = [
          for (final (i, n) in names.indexed) (n, 100 + i),
          ('z', 7),
        ];
        expect(
          partsOf(cell.read(cell.write('', parts, 'TWD'), 'TWD')),
          parts,
          reason: '$parts',
        );
        final unique = names.toSet().toList();
        expect(tags.read(tags.write(unique)), unique, reason: '$unique');
      }
    });
  });

  group('categories', () {
    const cell = CategoryCell();
    test('a split is written and read as name=amount parts', () {
      expect(
        cell.write('飲食', const [('飲食', 200), ('居家', 100)], 'TWD'),
        '飲食=200;居家=100',
      );
      expect(cell.write('飲食', const [], 'TWD'), '飲食');
      final read = cell.read('飲食=200;居家=100', 'TWD') as SplitCategory;
      expect(read.parts, [('飲食', 200), ('居家', 100)]);
    });
    test('a name with an = is a name; one part is a name as written', () {
      expect((cell.read('A=B', 'TWD') as OneCategory).name, 'A=B');
      expect((cell.read('飲食=200', 'TWD') as OneCategory).name, '飲食=200');
      expect(
        (cell.read('飲食=200;居家=100', 'TWD', split: false) as OneCategory).name,
        '飲食=200;居家=100',
      );
    });
    test('a part of no amount is refused', () {
      expect(cell.read('飲食=0;居家=100', 'TWD'), isA<SplitUnreadable>());
    });
  });

  test('kinds: written by their word, read by others too', () {
    const cell = KindCell();
    expect(
      [for (final k in LineKind.values) cell.write(k)],
      ['支出', '收入', '轉帳', '買進', '賣出', '股息', '配股', '分割', '減資', '退款'],
    );
    expect((cell.read('買入') as KindNamed).kind, LineKind.buy);
    expect((cell.read('Expense') as KindNamed).kind, LineKind.expense);
    expect((cell.read('支') as KindNamed).kind, LineKind.expense);
    expect((cell.read('收') as KindNamed).kind, LineKind.income);
    expect((cell.read('現金股利') as KindNamed).kind, LineKind.cash);
    expect((cell.read('') as KindNamed).kind, isNull);
    expect((cell.read('魔法') as KindUnknown).words, '魔法');
  });

  test('marks: 回饋, 年費, 發票, 改記支出, 對帳調整 or none', () {
    const cell = MarkCell();
    expect(
      [for (final m in LineMark.values) cell.write(m)],
      ['回饋', '年費', '發票', '改記支出', '對帳調整'],
    );
    expect(cell.write(null), '');
    for (final mark in LineMark.values) {
      expect((cell.read(mark.word) as MarkNamed).mark, mark);
    }
    expect((cell.read('') as MarkNamed).mark, isNull);
    expect((cell.read('紅利') as MarkUnknown).words, '紅利');
  });

  test('kinds of account, or none for words that name none', () {
    const cell = AccountKindCell();
    expect(
      [for (final k in FileAccountKind.values) cell.write(k)],
      ['現金', '銀行帳戶', '電子支付', '信用卡', '貸款', '代墊與應收'],
    );
    expect(cell.write(null), '');
    for (final kind in FileAccountKind.values) {
      expect(cell.read(kind.word), kind);
    }
    expect(cell.read(''), isNull);
    expect(cell.read('保險'), isNull);
  });

  test('costing: 平均成本 for the average price', () {
    const cell = CostCell();
    expect(cell.write(average: true), '平均成本');
    expect(cell.write(average: false), '');
    expect(cell.read('平均成本'), isTrue);
    expect(cell.read('平均'), isTrue);
    expect(cell.read(''), isFalse);
  });

  test('words are kept as they are', () {
    const cell = TextCell();
    expect(cell.read('午餐'), '午餐');
    expect(cell.write(null), '');
    expect(cell.write('g-1'), 'g-1');
  });
}
