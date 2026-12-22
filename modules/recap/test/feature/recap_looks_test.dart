import 'package:design/glyphs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recap/src/feature/recap_looks.dart';

import '../support/fake_reads.dart';

void main() {
  RecapScope scope({required bool hidden}) =>
      RecapScope(FakeReads(const []), looksOf(), hidden: hidden);

  test('amounts as written and as said, or as dots', () {
    final shown = scope(hidden: false);
    expect(shown.money(1234), '1,234');
    expect(shown.spoken(1234), contains('1,234'));
    final hidden = scope(hidden: true);
    expect(hidden.money(1234), isNot(contains('1')));
    expect(hidden.spoken(1234), isNot(contains('1')));
  });

  test("a category's own glyph and colour", () {
    expect(scope(hidden: false).glyphOf('飲食'), Glyph.food);
    expect(scope(hidden: false).colorOf('飲食').a, 1);
  });
}
