import 'package:design/words/status_words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one word for an entry not counted until its day (D25), as the '
      'entry rows and 財務報表 say it (review 71, 2)', () {
    expect(StatusWords.planned, '預定');
    expect(StatusWords.over, '超支');
  });

  test('how a savings goal stands, one word each', () {
    final words = [
      StatusWords.onTrack,
      StatusWords.behind,
      StatusWords.pastDue,
      StatusWords.openEnded,
      StatusWords.reached,
      StatusWords.ended,
    ];
    expect(words, ['跟得上', '落後', '過了期限', '不設期限', '已存到', '已結束']);
  });
}
