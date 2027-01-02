import 'package:core/foundation_values.dart' show BusinessDate, HolidayCalendar;
import 'package:flutter_test/flutter_test.dart';

import '../support/screen.dart';

void main() {
  test('amounts are dots, and said to be hidden, while they are hidden', () {
    final book = FakeBook(autumnEntries);
    final shown = scopeOf(book);
    expect(shown.money(1200), '1,200');
    expect(shown.spoken(1200), '1,200 元');
    final hidden = scopeOf(book, FakeFrame()..amountsHidden = true);
    expect(hidden.money(1200), isNot(contains('1,200')));
    expect(hidden.spoken(1200), isNot(contains('1,200')));
  });

  test('the days left are counted by the days off the book gives', () {
    final book = FakeBook(autumnEntries);
    final scope = scopeOf(book);
    expect(scope.claimUntil(autumn), DateTime.utc(2027, 3, 5));
    expect(scope.claimDaysLeft(autumn), 73);
    book.holidays = HolidayCalendar(
      years: const {2027},
      holidays: {BusinessDate(2027, 3, 5): '補假'},
      workdays: const {},
    );
    expect(scope.claimUntil(autumn), DateTime.utc(2027, 3, 8));
    expect(scope.claimDaysLeft(autumn), 76);
  });

  test('a period is held against its own numbers', () {
    final scope = scopeOf(FakeBook(autumnEntries));
    expect(scope.checkOf(autumn).won, 1200);
    expect(scope.checkOf(autumn.previous).won, 0);
    expect(scope.changes, same(scope.book));
  });
}
