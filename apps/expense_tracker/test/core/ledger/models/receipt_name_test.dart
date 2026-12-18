import 'package:expense_tracker/src/core/ledger/models/receipt_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names the app gives receipts are kept', () {
    for (final name in ['a1.jpg', 'r_2026-10-04.webp', '.hidden', 'a..b']) {
      expect(isReceiptName(name), isTrue, reason: name);
    }
  });

  test('a folder, a path or an empty name is not a receipt', () {
    for (final name in ['', '.', '..', '...', '../a', 'a/b', '照片.jpg']) {
      expect(isReceiptName(name), isFalse, reason: name);
    }
  });
}
