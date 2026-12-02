import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/fx/dated_figures.dart' show DatedFigures, MarketHistory;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/accounts/model/stale_rates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Ledger book(DateTime today) => Ledger(
    today: today,
    accounts: [
      Account('bank', '銀行', AccountKind.bank, 0),
      Account('usd', '美元戶', AccountKind.bank, 0, currency: 'USD'),
      Account('usd2', '美元卡', AccountKind.card, 0, currency: 'USD'),
      Account('jpy', '日圓戶', AccountKind.bank, 0, currency: 'JPY'),
    ],
    categories: const [],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    rates: const {'USD': 32, 'JPY': 0.21},
    history: MarketHistory(
      buying: DatedFigures({
        'USD': {BusinessDate(2026, 9, 1): 32},
        'JPY': {BusinessDate(2026, 11, 27): 0.21},
      }),
    ),
  );

  test('a rate kept from more than a week ago says the day it stopped, '
      'once a currency', () {
    final ledger = book(DateTime.utc(2026, 12, 1));
    final stale = staleRates(
      ledger.accounts.all,
      ledger.marketData,
      ledger.today,
    );
    expect(stale, [('USD', BusinessDate(2026, 9, 1))]);
    expect(staleRatesNote(stale), '美元匯率停在 9/1');
    expect(staleRatesNote(const []), isNull);
  });

  test('a rate of a few days ago, over a weekend, says nothing', () {
    final ledger = book(DateTime.utc(2026, 9, 7));
    expect(
      staleRates(ledger.accounts.all, ledger.marketData, ledger.today),
      isEmpty,
    );
  });

  group('counted in board days (FIX-R53, review 80 #4)', () {
    Ledger closedFrom(
      DateTime today,
      Map<String, Map<BusinessDate, double>> kept,
    ) => Ledger(
      today: today,
      accounts: [
        Account('usd', '美元戶', AccountKind.bank, 0, currency: 'USD'),
        Account('jpy', '日圓戶', AccountKind.bank, 0, currency: 'JPY'),
      ],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      history: MarketHistory(buying: DatedFigures(kept)),
    );
    List<(String, BusinessDate)> staleOn(Ledger ledger) =>
        staleRates(ledger.accounts.all, ledger.marketData, ledger.today);

    test('the Lunar New Year closure: no board from 1/24 to 2/3 is not '
        'a stale rate', () {
      final kept = {
        'USD': {BusinessDate(2025, 1, 24): 32.5},
        'JPY': {BusinessDate(2025, 1, 24): 0.21},
      };
      // Nine and ten calendar days on, no board since.
      expect(staleOn(closedFrom(DateTime.utc(2025, 2, 2), kept)), isEmpty);
      expect(staleOn(closedFrom(DateTime.utc(2025, 2, 3), kept)), isEmpty);
      // Five business days after the board, with none newer: stopped.
      expect(staleOn(closedFrom(DateTime.utc(2025, 2, 10), kept)), [
        ('USD', BusinessDate(2025, 1, 24)),
        ('JPY', BusinessDate(2025, 1, 24)),
      ]);
    });

    test('a later board without the currency: stopped, however recent', () {
      final ledger = closedFrom(DateTime.utc(2026, 12, 2), {
        'USD': {BusinessDate(2026, 11, 30): 32},
        'JPY': {
          BusinessDate(2026, 11, 30): 0.21,
          BusinessDate(2026, 12, 1): 0.21,
        },
      });
      expect(staleOn(ledger), [('USD', BusinessDate(2026, 11, 30))]);
    });
  });
}
