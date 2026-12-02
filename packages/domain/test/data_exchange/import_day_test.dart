import 'package:core/foundation_values.dart';
import 'package:domain/data_exchange.dart';
import 'package:test/test.dart';

/// D93: four digits are a Gregorian year, three a Republic of China one,
/// one or two refused with why; nothing before 1950.
void main() {
  BusinessDate? read(String text) => switch (readImportDay(text)) {
    DayRead(:final date) => date,
    DayRefused() => null,
  };
  DayProblem? problem(String text) => switch (readImportDay(text)) {
    DayRead() => null,
    DayRefused(:final problem) => problem,
  };

  test('a four-digit year is Gregorian, in every form', () {
    for (final text in ['2026-03-05', '2026/3/5', '2026.3.5', '20260305']) {
      expect(read(text), BusinessDate(2026, 3, 5), reason: text);
    }
    expect(read(' 2026-03-05 '), BusinessDate(2026, 3, 5));
  });

  test('review 53 6: 年月日 written out, and a time of day after the date', () {
    for (final text in [
      '2026年3月5日',
      '2026年03月05日',
      '2026/03/05 14:22',
      '2026/03/05 14:22:01',
      '2026-03-05T14:22',
      '115年3月5日',
    ]) {
      expect(read(text), BusinessDate(2026, 3, 5), reason: text);
    }
    // A time with nothing before it, or a day not of the calendar, still
    // is not one.
    expect(problem('14:22'), DayProblem.unreadable);
    expect(problem('2026年2月30日 10:00'), DayProblem.unreadable);
  });

  test('review 66 6: an ISO tail is read past, the day kept as written; '
      'a time that is no time of day is refused', () {
    for (final text in [
      '2026-03-05T14:22:01Z',
      '2026-03-05T14:22:01.250Z',
      '2026-03-05T23:59:59+08:00',
      '2026-03-05T00:30:00-0500',
      '2026-03-05 14:22 +08:00',
      '2026/03/05 23:59',
    ]) {
      expect(read(text), BusinessDate(2026, 3, 5), reason: text);
    }
    for (final text in [
      '2026/03/05 25:99',
      '2026/03/05 24:00',
      '2026-03-05T14:60',
      '2026-03-05T14:22:61Z',
      '2026-03-05T',
    ]) {
      expect(problem(text), DayProblem.unreadable, reason: text);
    }
  });

  test('a three-digit year is the Republic of China\'s', () {
    // 115 + 1911 = 2026.
    expect(read('115/3/5'), BusinessDate(2026, 3, 5));
    expect(read('1150305'), BusinessDate(2026, 3, 5));
    // 39 + 1911 = 1950, the earliest taken.
    expect(read('039/1/1'), BusinessDate(1950, 1, 1));
  });

  test('a year of one or two digits is refused, never guessed (F4)', () {
    // 26/10/01 was read as 26 + 1911 = 1937.
    expect(problem('26/10/01'), DayProblem.shortYear);
    expect(problem('6/1/1'), DayProblem.shortYear);
    expect(problem('261001'), DayProblem.shortYear);
  });

  test('a day before 1950 is refused (F4)', () {
    // The e-invoice M line 0261003: 26 + 1911 = 1937.
    expect(problem('0261003'), DayProblem.tooEarly);
    expect(problem('1949-12-31'), DayProblem.tooEarly);
    expect(read('1950-01-01'), BusinessDate(1950, 1, 1));
    expect(earliestImportYear, 1950);
  });

  test('what is not a day of the calendar is unreadable', () {
    for (final text in [
      '2026-02-30',
      '2026-13-01',
      '2026-00-10',
      '20261340',
      'abc',
      '',
      '2026-03',
      '12345-01-01',
      '2026-1-1-1',
    ]) {
      expect(problem(text), DayProblem.unreadable, reason: text);
    }
    expect(read('2028-02-29'), BusinessDate(2028, 2, 29));
  });

  test('a day later than an entry may be dated is refused (r13 F6)', () {
    final latest = BusinessDate(2027, 10, 4);
    // ROC 999 is 999 + 1911 = 2910.
    expect(
      readImportDay('999/1/1', latest: latest),
      isA<DayRefused>().having((d) => d.problem, 'problem', DayProblem.tooLate),
    );
    expect(readImportDay('2027-10-04', latest: latest), isA<DayRead>());
    expect(
      readImportDay('2027-10-05', latest: latest),
      isA<DayRefused>().having((d) => d.problem, 'problem', DayProblem.tooLate),
    );
  });
}
