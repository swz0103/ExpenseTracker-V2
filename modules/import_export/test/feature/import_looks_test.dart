import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/src/feature/import_looks.dart';

import '../support/fake_book.dart';
import '../support/fake_reads.dart';

void main() {
  test('the book reads what an import reads, and says amounts as shown, '
      'hidden or not', () {
    final book = FakeBook();
    final looks = FakeLooks().looks;
    final shown = ImportExportBook(FakeReads(book), FakeView(), looks);
    expect(shown.importBook(), same(book));
    expect(shown.orDots('x'), 'x');
    final hidden = ImportExportBook(
      FakeReads(book),
      FakeView(hidden: true),
      looks,
    );
    expect(hidden.orDots('x'), isNot('x'));
    expect(hidden.moneySigned(5), hidden.orDots(shown.moneySigned(5)));
  });
}
