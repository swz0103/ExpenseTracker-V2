import 'package:design/words/status_words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one word for an entry not counted until its day (D25), as the '
      'entry rows and 財務報表 say it (review 71, 2)', () {
    expect(StatusWords.planned, '預定');
    expect(StatusWords.over, '超支');
  });
}
