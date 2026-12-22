import 'package:flutter_test/flutter_test.dart';

import '../support/fake_reads.dart';

void main() {
  test('how long the rest takes at the month\'s pace, rounded up', () {
    expect(goalOf(saved: 500).monthsMore, 5);
    expect(goalOf(saved: 501).monthsMore, 5);
    expect(goalOf(saved: 499).monthsMore, 6);
  });

  test('no telling with nothing put in, or once it is there', () {
    expect(goalOf(put: 0).monthsMore, isNull);
    expect(goalOf(put: -100).monthsMore, isNull);
    final done = goalOf(saved: 1200);
    expect((done.left, done.monthsMore), (0, null));
  });
}
