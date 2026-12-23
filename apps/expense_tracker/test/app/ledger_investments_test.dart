import 'package:expense_tracker/src/app/ledger_investments.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/seeded_book.dart' show emptyBook;

/// The short names given to stocks (改簡稱) as 投資 reads them: the
/// book's own (D212).
void main() {
  test('投資 reads, keeps and hears the names the book keeps', () {
    final ledger = emptyBook();
    final kept = LedgerInvestments(ledger).shortNames;
    var heard = 0;
    void hear() => heard++;
    kept.addListener(hear);
    kept.keep('2330', '台積');
    expect(kept.of('2330'), '台積');
    expect(kept.of('0050'), isNull);
    expect(ledger.settings.stockNames, {'2330': '台積'});
    expect(heard, 1);
    kept.removeListener(hear);
    kept.keep('2330', null);
    expect(kept.of('2330'), isNull);
    expect(heard, 1);
  });
}
