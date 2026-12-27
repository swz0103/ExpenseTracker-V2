import 'package:design/glyphs.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_reads.dart';
import '../support/fake_source.dart';

void main() {
  test(
    'the book keeps its reads and view, and writes amounts as the view says',
    () {
      final today = DateTime.utc(2026, 9, 10);
      final reads = FakeReads(
        [
          earn(DateTime.utc(2026, 9, 1), 1000),
          spend(DateTime.utc(2026, 9, 2), 300, '早餐', tags: ['x']),
        ],
        today: today,
        parents: {'早餐': '飲食'},
      );
      final book = bookOf(reads);
      expect(book.view.today, today);
      expect(book.reads.revision, 0);
      expect(book.reads.firstDay, DateTime.utc(2026, 9, 1));
      expect(book.reads.monthTotals(2026, 9), (1000, 300));
      expect(book.reads.tallyBetween(today, today).expense, 0);
      expect(book.reads.tallyBetween(DateTime.utc(2026, 9), today).spending, {
        '早餐': 300,
      });
      expect(book.reads.netWorthAt(today), 700);
      expect(book.reads.inMonth(2026, 9), hasLength(2));
      expect(book.reads.parentOf('早餐'), '飲食');
      expect(book.reads.tagStats, [('x', 1, 300)]);
      expect(book.reads.hasHoldings, isFalse);
      expect(book.reads.category('飲食').name, '飲食');
      expect(book.glyphOf(book.reads.category('飲食')), Glyph.grid);
      expect(book.money(1000), '1,000');
      expect(book.moneySigned(-5), isNotEmpty);
      reads.hidden = true;
      expect(book.view.amountsHidden, isTrue);
      expect(book.orDots('1,000'), isNot('1,000'));
      expect(book.spoken(5), isNotEmpty);
      expect(book.watch(), isNotNull);
    },
  );
}
