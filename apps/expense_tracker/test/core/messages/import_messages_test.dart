import 'package:domain/data_exchange.dart';
import 'package:expense_tracker/src/core/messages/import_messages.dart';
import 'package:flutter_test/flutter_test.dart';

/// D93 and R12 F6: why a day or an invoice of a file is not taken.
void main() {
  test('each reason a day is refused has its words', () {
    expect(dayProblemWords(DayProblem.unreadable), '日期看不懂');
    expect(
      dayProblemWords(DayProblem.shortYear),
      '年份只有兩位數，請寫成西元四位數（例如 2026）或民國三位數（例如 115）',
    );
    expect(dayProblemWords(DayProblem.tooEarly), '日期早於 1950 年');
  });

  test('a day beyond the limit names the last day; a transfer, that it is '
      'not brought back so (review 38 1)', () {
    expect(
      importTooLateWords(DateTime.utc(2027, 10, 4), transfer: false),
      '日期晚於 2027/10/4，最多只能排到 365 天後',
    );
    expect(
      importTooLateWords(DateTime.utc(2027, 10, 4), transfer: true),
      '日期晚於 2027/10/4，最多只能排到 365 天後；這類轉帳（例如封存前的結清）不能用匯入帶回',
    );
  });

  test('each reason an invoice is left out has its words', () {
    expect(
      invoiceRefusalWords(InvoiceRefusal.rowsDisagree),
      '同一張發票的日期或商家前後不一致',
    );
    expect(invoiceRefusalWords(InvoiceRefusal.tooEarly), '日期早於 1950 年');
  });

  test('a file whose quote cannot be read, and how duplicates are told '
      '(review 48 #7: out of the model)', () {
    expect(unreadableFileWords(12), '第 12 行的引號看不懂，整個檔案沒有匯入');
    expect(duplicateRules, contains('標了「發票」標籤的紀錄'));
  });
}
