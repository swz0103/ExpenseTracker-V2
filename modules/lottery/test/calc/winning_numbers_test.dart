import 'package:core/foundation_values.dart' show YearMonth;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/calc/draw_period.dart';
import 'package:ledger_lottery/src/calc/winning_numbers.dart';

import '../support/fake_book.dart';

/// Two items of the ministry's own file, as it stood on 22 December 2026.
const feed = '''
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0">
  <channel>
    <title><![CDATA[統一發票中獎號碼]]></title>
    <item>
      <title><![CDATA[115年 09~10月]]></title>
      <link><![CDATA[https://www.etax.nat.gov.tw/etw-main/ETW183W2_11509]]></link>
      <pubDate>Wed, 25 Nov 2026 06:00:09 GMT</pubDate>
      <description><![CDATA[<p>特別獎：97606522</p><p>特獎：76160702</p><p>頭獎：02096005、28745017、76740352</p>]]></description>
    </item>
    <item>
      <title><![CDATA[114年 11~12月]]></title>
      <link><![CDATA[https://www.etax.nat.gov.tw/etw-main/ETW183W2_11411]]></link>
      <pubDate>Sun, 25 Jan 2026 04:59:47 GMT</pubDate>
      <description><![CDATA[<p>特別獎：97023797</p><p>特獎：00507588</p><p>頭獎：92377231、05232592、78125249</p>]]></description>
    </item>
  </channel>
</rss>
''';

/// An item titled [title] that says [words].
String itemOf(String title, String words) =>
    '<item><title><![CDATA[$title]]></title>'
    '<description><![CDATA[$words]]></description></item>';

const whole = '<p>特別獎：11111111</p><p>特獎：22222222</p><p>頭獎：33333333</p>';

void main() {
  group('what a number wins', () {
    for (final (digits, prize) in const [
      ('97606522', Prize.special),
      ('76160702', Prize.grand),
      ('02096005', Prize.first),
      ('76740352', Prize.first),
      ('12096005', Prize.second),
      ('10096005', Prize.third),
      ('10196005', Prize.fourth),
      ('10186005', Prize.fifth),
      ('10180005', Prize.sixth),
      ('10180017', Prize.sixth),
      ('10180105', null),
      // The last digits of 特別獎 and 特獎 win nothing.
      ('10006522', null),
      ('16160702', null),
      // Only the end of 頭獎 counts, not its start or its middle.
      ('02096999', null),
      ('10000874', null),
    ]) {
      test('$digits: ${prize?.name ?? 'nothing'}', () {
        expect(autumnNumbers.prizeOf(digits), prize);
      });
    }

    test('only the largest, when it comes to more than one', () {
      final numbers = WinningNumbers(
        special: '97606522',
        grand: '76160702',
        first: const ['11116522', '22206522'],
      );
      expect(numbers.prizeOf('97606522'), Prize.special);
      // 五獎 with the first, 四獎 with the second.
      expect(numbers.prizeOf('90006522'), Prize.fourth);
    });

    test('the prizes pay what the ministry says, and tax starts at 三獎', () {
      expect(
        [for (final prize in Prize.values) prize.pays],
        [10000000, 2000000, 200000, 40000, 10000, 4000, 1000, 200],
      );
      expect(
        [
          for (final prize in Prize.values)
            if (prize.isTaxed) prize,
        ],
        [Prize.special, Prize.grand, Prize.first, Prize.second, Prize.third],
      );
    });

    test('a shop pays 五獎 and 六獎; only 六獎 is free of stamp duty', () {
      expect(
        [
          for (final prize in Prize.values)
            if (prize.isPaidInShops) prize,
        ],
        [Prize.fifth, Prize.sixth],
      );
      expect(
        [
          for (final prize in Prize.values)
            if (!prize.isStamped) prize,
        ],
        [Prize.sixth],
      );
    });
  });

  group("the ministry's file", () {
    test('its periods and their numbers', () {
      final read = readNumbersFeed(feed);
      expect(read.keys, [autumn, DrawPeriod(YearMonth(2025, 11))]);
      expect(read[autumn], autumnNumbers);
      expect(read.values.last.special, '97023797');
      expect(read.values.last.grand, '00507588');
      expect(read.values.last.first, ['92377231', '05232592', '78125249']);
      expect(read.values.any((n) => n.typed), isFalse);
    });

    test('commas and spaces between the numbers do as well', () {
      final read = readNumbersFeed(
        itemOf(
          '115年 1-2月 (115年 01-02月)',
          '<p>特別獎: 11111111</p><p>特獎: 22222222</p>'
              '<p>頭獎: 33333333, 44444444，55555555</p>',
        ),
      );
      expect(read.keys.single, DrawPeriod(YearMonth(2026, 1)));
      expect(read.values.single.first, ['33333333', '44444444', '55555555']);
    });

    for (final (what, item) in [
      ('no period in its title', itemOf('統一發票', whole)),
      ('months that are not a period', itemOf('115年 10~11月', whole)),
      ('months too far apart', itemOf('115年 09~12月', whole)),
      ('no such month', itemOf('115年 13~14月', whole)),
      (
        'a number too short',
        itemOf('115年 09~10月', whole.replaceFirst('11111111', '1111111')),
      ),
      (
        'no 特獎',
        itemOf('115年 09~10月', whole.replaceFirst('<p>特獎：22222222</p>', '')),
      ),
      (
        'no 頭獎',
        itemOf('115年 09~10月', whole.replaceFirst('<p>頭獎：33333333</p>', '')),
      ),
    ]) {
      test('$what: left out, the others kept', () {
        final read = readNumbersFeed('$item${itemOf('115年 07~08月', whole)}');
        expect(read.keys, [autumn.previous]);
      });
    }

    test('a page that is not the file has none', () {
      expect(readNumbersFeed('<html>系統維護中</html>'), isEmpty);
      expect(readNumbersFeed(''), isEmpty);
    });
  });

  test('numbers are the same when each of them is, and who gave them', () {
    WinningNumbers numbers({
      String special = '11111111',
      String grand = '22222222',
      List<String> first = const ['33333333'],
      bool typed = false,
    }) => WinningNumbers(
      special: special,
      grand: grand,
      first: first,
      typed: typed,
    );
    expect(numbers(), numbers());
    expect(numbers().hashCode, numbers().hashCode);
    expect(numbers(), isNot(numbers(special: '11111112')));
    expect(numbers(), isNot(numbers(grand: '22222223')));
    expect(numbers(), isNot(numbers(first: const ['33333333', '44444444'])));
    expect(numbers(), isNot(numbers(typed: true)));
  });
}
