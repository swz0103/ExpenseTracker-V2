import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/src/calc/subscriptions.dart';

import '../support/month.dart';

void main() {
  test('訂閱總覽: each running spending item over the next twelve months, '
      'the dearest first; income, paused and unrated items left out', () {
    expect(yearlyCosts(reads(), today: today), [
      (rent, 144000),
      (insurance, 6000),
      (netflix, 5760),
      (skipping, 1100),
    ]);
  });

  test('每月 is one rule, rounded half away from zero (review 81 #2)', () {
    expect(perMonth(1200), 100);
    expect(perMonth(1206), 101);
    expect(perMonth(1205), 100);
  });
}
