import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recap/ledger_recap.dart';

void main() {
  test('a picture is named by the app, the month and its card', () {
    expect(
      RecapWords.pictureName('2026-09', RecapWords.saved),
      'Extra記帳-2026-09-存下多少.png',
    );
  });

  test('the sum, a term at a time and as it is said', () {
    expect(RecapWords.sum('30', '20', '5', '15'), [
      '上月 30',
      '− 20',
      '＋ 5',
      '＝ 這月 15',
    ]);
    expect(RecapWords.sum('30', null, '5', '35'), ['上月 30', '＋ 5', '＝ 這月 35']);
    expect(
      RecapWords.spokenSum('30', '20', '5', '15'),
      '上月 30，省下 20，多花 5，這月 15',
    );
  });
}
