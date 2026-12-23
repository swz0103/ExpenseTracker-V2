import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model/category.dart';
import 'package:ledger_import_export/src/model/words.dart';

void main() {
  test('掃發票 names an invoice already kept by its number', () {
    expect(InvoiceMessages.recorded('AB12345678'), '發票 AB12345678 已經記過了');
    expect(InvoiceMessages.filledWithoutItems, startsWith('品項未讀到：'));
  });

  test('a merchant hints at one category only', () {
    final hinted = [for (final (_, words) in merchantHints) ...words];
    expect(hinted.toSet().length, hinted.length);
    // Each hint is keyed by a starter category's mark.
    final marks = {for (final c in starterCategories()) c.icon};
    expect(marks, containsAll({for (final (mark, _) in merchantHints) mark}));
    expect(importCardEnding, '卡');
  });
}
