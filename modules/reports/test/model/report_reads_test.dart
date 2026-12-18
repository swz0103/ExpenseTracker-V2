import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/model/report_reads.dart';

void main() {
  test('a category as the report draws it', () {
    const c = ReportCategory('飲食', 'food', 0xFF5C9A83);
    expect((c.name, c.icon, c.color), ('飲食', 'food', 0xFF5C9A83));
  });
}
