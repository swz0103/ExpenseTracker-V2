import 'package:core/foundation_values.dart';
import 'package:domain/data_exchange.dart';
import 'package:test/test.dart';

/// D93: four digits are a Gregorian year, three a Republic of China one,
/// one or two refused with why; nothing before 1950.
void main() {
  // The book is kept in Taipei, eight hours ahead of UTC, whatever zone
  // the machine running the tests is in.
  DateTime taipei(DateTime moment) => moment.add(const Duration(hours: 8));
  BusinessDate? read(String text) =>
      switch (readImportDay(text, local: taipei)) {
        DayRead(:final date) => date,
        DayRefused() => null,
      };
  DayProblem? problem(String text) =>
      switch (readImportDay(text, local: taipei)) {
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

  test('a time in UTC or another zone is on the day it is in Taipei; one '
      'with no zone is on the day written', () {
    // 16:30 UTC is 00:30 the next morning in Taipei.
    expect(read('2026-03-05T16:30:00Z'), BusinessDate(2026, 3, 6));
    expect(read('2026-03-05T23:30:00Z'), BusinessDate(2026, 3, 6));
    expect(read('2026-03-05T15:59:59Z'), BusinessDate(2026, 3, 5));
    // Taipei's own offset keeps the day; 20:00 in New York is 09:00
    // the next morning in Taipei.
    expect(read('2026-03-06T00:30:00+08:00'), BusinessDate(2026, 3, 6));
    expect(read('2026-03-05T20:00-05:00'), BusinessDate(2026, 3, 6));
    expect(read('2026-03-05 23:30'), BusinessDate(2026, 3, 5));
    // A year's last evening in UTC is the next year's first day.
    expect(read('2026-12-31T18:00Z'), BusinessDate(2027, 1, 1));
    // Past the last day an entry may have once moved there.
    expect(
      readImportDay(
        '2026-10-01T20:00Z',
        latest: BusinessDate(2026, 10, 1),
        local: taipei,
      ),
      isA<DayRefused>().having((d) => d.problem, 'problem', DayProblem.tooLate),
    );
  });

  test('review 66 6: an ISO tail is read past; a time that is no time of '
      'day is refused', () {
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
