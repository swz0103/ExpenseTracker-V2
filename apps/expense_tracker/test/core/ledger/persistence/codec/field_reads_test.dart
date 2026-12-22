import 'package:expense_tracker/src/core/ledger/persistence/codec/field_reads.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const row = <String, Object?>{
    'words': '早餐',
    'number': 80,
    'object': <String, Object?>{'a': 1},
    'list': <Object?>[1],
    'none': null,
  };
  Matcher slip(String says) =>
      throwsA(isA<FormatException>().having((e) => e.message, 'message', says));

  test('a field is read as its type, one not there as none', () {
    expect(needWords(row, 'words'), '早餐');
    expect(wordsOrNone(row, 'words'), '早餐');
    expect(needObject(row, 'object'), {'a': 1});
    expect(objectOrNone(row, 'object'), {'a': 1});
    expect(listOrNone(row, 'list'), [1]);
    expect(intOf(row['number']), 80);
    expect(intOrNone(row['number']), 80);
    expect(wordsOf(row['words']), '早餐');
    for (final key in ['none', 'gone']) {
      expect(wordsOrNone(row, key), isNull);
      expect(objectOrNone(row, key), isNull);
      expect(listOrNone(row, key), isNull);
      expect(intOrNone(row[key]), isNull);
      expect(intOf(row[key]), 0);
    }
  });

  test('a field of another type is a slip named by its field', () {
    expect(
      () => needWords(row, 'none'),
      slip('none: expected words, found nothing'),
    );
    expect(
      () => needWords(row, 'number'),
      slip('number: expected words, found int'),
    );
    expect(
      () => wordsOrNone(row, 'number'),
      slip('number: expected words, found int'),
    );
    expect(
      () => needObject(row, 'words'),
      slip('words: expected an object, found String'),
    );
    expect(
      () => objectOrNone(row, 'words'),
      slip('words: expected an object, found String'),
    );
    expect(
      () => listOrNone(row, 'words'),
      slip('words: expected a list, found String'),
    );
    expect(() => intOrNone('80'), slip('Expected a whole number'));
    expect(() => wordsOf(80), slip('Expected words'));
  });

  test('any slip in the shape of a row is a FormatException', () {
    expect(readRecord(() => 1), 1);
    expect(
      () => readRecord(() => throw const FormatException('as it was')),
      slip('as it was'),
    );
    expect(
      () => readRecord<int>(() => (row['words'] as Object) as int),
      throwsFormatException,
    );
  });

  test('a day is written as its date, and read back as its midnight', () {
    final day = DateTime.utc(2026, 10, 4);
    expect(dayText(day), '2026-10-04');
    expect(dateOf('2026-10-04'), day);
    expect(() => dateOf('2026-13-04'), throwsFormatException);
  });
}
