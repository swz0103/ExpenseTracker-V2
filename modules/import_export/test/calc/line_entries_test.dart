import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:domain/data_exchange.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/book_matches.dart';
import 'package:ledger_import_export/src/calc/file_categories.dart';
import 'package:ledger_import_export/src/calc/file_refunds.dart';
import 'package:ledger_import_export/src/calc/import_accounts.dart';
import 'package:ledger_import_export/src/calc/import_lines.dart';
import 'package:ledger_import_export/src/calc/line_entries.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';

final _day = DateTime.utc(2026, 9, 18);

LineEntries _entries(FakeBook book, {SpendingSigns signs = .none}) {
  final matches = BookMatches(book);
  return LineEntries(
    book,
    ImportAccounts(book, 'cash'),
    FileCategories(book),
    matches,
    FileRefunds(book, matches),
    signs: signs,
  );
}

ReadLine _line(
  FakeBook book,
  LineKind kind, {
  String account = 'cash',
  int amount = 120,
  String? into,
  LineKind? named,
  Map<ExchangeColumn, String> cells = const {},
}) => ReadLine(
  line: 2,
  cell: (column) => cells[column] ?? '',
  day: _day,
  account: account,
  from: book.account(account),
  amount: amount,
  note: '',
  kind: kind,
  into: into,
  named: named ?? kind,
  mark: null,
  dayTrade: false,
  fileId: '',
  id: 'new',
  blank: false,
);

final _bought = Entry(
  id: 'p',
  date: DateTime.utc(2026, 9, 1),
  type: EntryType.expense,
  amount: 500,
  account: 'cash',
  category: '飲食日常',
  merchant: '測試書店',
);

void main() {
  test('spending with its category, shop and tags', () {
    final book = FakeBook();
    final made = _entries(book).of(
      _line(
        book,
        LineKind.expense,
        cells: {
          ExchangeColumn.category: '飲食日常',
          ExchangeColumn.merchant: '測試早餐',
        },
      ),
    ) as Entry;
    expect(
      (made.id, made.type, made.amount, made.category, made.merchant),
      ('new', EntryType.expense, 120, '飲食日常', '測試早餐'),
    );
  });

  test('a refund takes back the same shop\'s purchase, in its category', () {
    final book = FakeBook(entries: [_bought]);
    final made = _entries(book).of(
      _line(book, LineKind.refund, cells: {ExchangeColumn.merchant: '測試書店'}),
    ) as Entry;
    expect((made.refundOf, made.category), ('p', '飲食日常'));
  });

  test('a refund of nothing there says so', () {
    final book = FakeBook();
    expect(
      _entries(book).of(_line(book, LineKind.refund)),
      importNoOriginalWords,
    );
    expect(
      _entries(book).of(
        _line(book, LineKind.refund, cells: {ExchangeColumn.refundOf: 'gone'}),
      ),
      importRefundTargetMissingWords('gone', trashed: false),
    );
  });

  group('a 支出 of a file that writes spending below zero', () {
    ReadLine positive(FakeBook book, String shop) => _line(
      book,
      LineKind.refund,
      named: LineKind.expense,
      amount: 500,
      cells: {ExchangeColumn.merchant: shop},
    );

    test('takes back its twin, asked about', () {
      final book = FakeBook(
        entries: [
          Entry(
            id: 'twin',
            date: _day,
            type: EntryType.expense,
            amount: 500,
            account: 'cash',
            category: '飲食日常',
            merchant: '測試書店',
          ),
        ],
      );
      final entries = _entries(book, signs: SpendingSigns.signed);
      expect((entries.of(positive(book, '測試書店')) as Entry).refundOf, 'twin');
      expect(entries.askedTwin!.id, 'twin');
      expect(entries.spent, isNull);
    });

    test('is income or spending where no shop\'s purchase is, and the next '
        'line starts clean', () {
      final book = FakeBook(entries: [_bought]);
      final entries = _entries(book, signs: SpendingSigns.signed);
      final made = entries.of(positive(book, '測試早餐')) as Entry;
      expect((made.type, made.refundOf), (EntryType.income, null));
      expect(entries.spent!.type, EntryType.expense);
      entries.of(_line(book, LineKind.expense));
      expect((entries.spent, entries.askedTwin), (null, null));
    });
  });

  test('a transfer needs an account to go to, and another one', () {
    final book = FakeBook();
    final entries = _entries(book);
    expect(
      entries.of(_line(book, LineKind.transfer)),
      ImportLineWords.transferInto,
    );
    expect(
      entries.of(_line(book, LineKind.transfer, into: 'cash')),
      importSameAccountWords('現金'),
    );
    final made =
        entries.of(_line(book, LineKind.transfer, into: 'broker')) as Entry;
    expect((made.type, made.to), (EntryType.transfer, 'broker'));
  });

  test('a trade needs a code and shares, and no card pays it', () {
    final book = FakeBook();
    final entries = _entries(book);
    Object buy(Map<ExchangeColumn, String> cells, {String at = 'broker'}) =>
        entries.of(_line(book, LineKind.buy, account: at, cells: cells));
    expect(buy({}), ImportLineWords.code);
    expect(buy({ExchangeColumn.code: '9999'}), ImportLineWords.shares);
    final cells = {ExchangeColumn.code: '9999', ExchangeColumn.shares: '10'};
    expect(buy(cells, at: 'card'), ImportLineWords.cardTrade);
    final made = buy(cells) as Entry;
    expect((made.type, made.holding, made.shares), (EntryType.buy, '9999', 10));
  });

  test('a foreign amount at today\'s rate for a day gone by is an '
      'estimate', () {
    final book = FakeBook(rates: {'USD': (32, FoundOn.today)});
    final entries = _entries(book);
    final made = entries.of(
      _line(book, LineKind.expense, account: 'usd', amount: 1000),
    ) as Entry;
    expect(made.home, book.toHomeOn(1000, 'USD', _day));
    expect(entries.estimated.keys, ['new']);
  });
}
