import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_investments.dart';

void main() {
  test('the holdings split into held and sold out, amounts as the view shows '
      'them', () {
    final reads = FakeInvestments(
      holdings: const [
        Holding('2330', '台積電', shares: 100, price: 600, cost: 1, change: 0),
        Holding('2317', '鴻海', shares: 0, price: 100, cost: 0, change: 0),
      ],
    );
    final book = pageBook(reads);
    expect([for (final h in book.held) h.code], ['2330']);
    expect([for (final h in book.soldOut) h.code], ['2317']);
    expect(book.money(1234), contains('1,234'));
    expect(book.shares(1000), '1,000');
    expect(book.orDots('+5'), '+5');
    expect(book.spoken(-5), isNotEmpty);
    reads.hidden = true;
    expect(book.orDots('+5'), isNot('+5'));
  });

  test('a share\'s move today: how far with its arrow, neither while hidden '
      'or before a close came', () {
    final reads = FakeInvestments(quoted: {'2330'});
    final book = pageBook(reads);
    Holding moved(int change, {int shares = 1000, String code = '2330'}) =>
        Holding(
          code,
          '台積電',
          shares: shares,
          price: 600,
          cost: 1,
          change: change,
        );
    expect(book.move(moved(8000)), '▲8.00');
    expect(book.move(moved(-500)), '▼0.50');
    expect(book.move(moved(0)), '0.00');
    expect(book.move(moved(8000, code: '2317')), '—');
    expect(book.spokenMove(moved(8000)), '漲 8.00');
    expect(book.spokenMove(moved(-500)), '跌 0.50');
    expect(book.spokenMove(moved(0)), '沒有漲跌');
    expect(book.spokenMove(moved(8000, code: '2317')), startsWith('尚無收盤價'));
    reads.hidden = true;
    expect(book.move(moved(8000)), '8.00');
    expect(book.spokenMove(moved(8000)), '漲跌 8.00');
    expect(book.spokenMove(moved(-8000)), '漲跌 8.00');
  });

  test('a close of an earlier day, or a price typed by hand, tells no move '
      'of the latest day', () {
    final book = pageBook(
      FakeInvestments(
        quoted: const {'2330', '2317', '0050'},
        quotedOn: DateTime.utc(2026, 10, 8),
        olderDays: {'2317': DateTime.utc(2026, 9, 26)},
        typedDays: {'0050': DateTime.utc(2026, 10, 9)},
      ),
    );
    Holding of(String code) =>
        Holding(code, code, shares: 1000, price: 50, cost: 40000, change: 0);
    expect(book.moveKnown('2330'), isTrue);
    expect(book.moveKnown('2317'), isFalse);
    expect(book.move(of('2317')), '9/26 收盤');
    expect(book.spokenMove(of('2317')), '9/26 收盤');
    expect(book.moveKnown('0050'), isFalse);
    expect(book.move(of('0050')), '—');
    expect(book.spokenMove(of('0050')), '手動 · 10/9');
    expect(book.moveKnown('9999'), isFalse);
  });

  test('on the day a stock goes without its dividend, its move is not told '
      'rather than none', () {
    final book = pageBook(
      FakeInvestments(
        quoted: const {'2330', '2317'},
        quotedOn: DateTime.utc(2026, 12, 10),
        untold: const {'2330'},
      ),
    );
    Holding of(String code) =>
        Holding(code, code, shares: 1000, price: 2110, cost: 1, change: 0);
    expect(book.moveKnown('2330'), isFalse);
    expect(book.move(of('2330')), '—');
    expect(book.spokenMove(of('2330')), '當日不計漲跌');
    // One that did not move is still said not to have.
    expect(book.moveKnown('2317'), isTrue);
    expect(book.move(of('2317')), '0.00');
    expect(book.spokenMove(of('2317')), '沒有漲跌');
  });

  test('the dividends that came this year and this month', () {
    final book = pageBook(
      FakeInvestments(
        paid: {(2025, 12): 9, (2026, 1): 100, (2026, 10): 20},
        day: DateTime.utc(2026, 10, 9),
      ),
    );
    expect(book.dividendsThisYear, 120);
    expect(book.dividendsThisMonth, 20);
  });

  test('the short names: an ETF\'s own, and what the person gave', () {
    const holdings = [
      Holding('0050', '元大台灣50', shares: 1, price: 1, cost: 1, change: 0),
      Holding('2330', '台積電', shares: 1, price: 1, cost: 1, change: 0),
    ];
    expect(
      pageBook(FakeInvestments(holdings: holdings, etfs: {'0050'}))
          .shortNames(),
      {'0050': '台灣50', '2330': '台積電'},
    );
    expect(
      pageBook(
        FakeInvestments(
          holdings: holdings,
          etfs: {'0050'},
          shortNames: FakeShortNames({'2330': '護國神山'}),
        ),
      ).shortNames()['2330'],
      '護國神山',
    );
    expect(
      pageBook(
        FakeInvestments(
          holdings: holdings,
          shortNames: FakeShortNames({'2330': '護國神山'}),
        ),
      ).shortNames(given: false)['2330'],
      '台積電',
    );
  });
}
