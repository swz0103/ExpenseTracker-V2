import 'package:expense_tracker/src/core/messages/report_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the 分類 tab\'s words', () {
    expect(ReportText.biggest('交通', '75%'), '最大分類 交通 75%');
    expect(ReportText.refunded('飲食', '−1,000'), '飲食 退款 −1,000');
  });
}
