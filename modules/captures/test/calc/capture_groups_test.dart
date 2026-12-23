import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_captures/src/calc/capture_groups.dart';

import '../support/fake_book.dart';

void main() {
  test('a card at a time, the last spent on first; then cards the book does '
      'not know; the e-invoices, whatever pays them; then what could not '
      'be read', () {
    DateTime at(int hour) => DateTime.utc(2026, 12, 20, hour);
    final book =
        FakeBook([
            captureOf(
              'unread',
              at: at(23),
              text: '原文',
              amount: 0,
              lastFour: null,
            ),
            captureOf('strange', at: at(22), lastFour: '9999'),
            captureOf('none', at: at(21), lastFour: null),
            captureOf('second', at: at(20), lastFour: '5678'),
            captureOf('first', at: at(19)),
            invoiced('paper'),
            captureOf('second2', at: at(18), lastFour: '5678'),
          ])
          ..endsIn('other', '5678')
          ..lastPayer = 'cube';
    final groups = groupsOf(draftsOf(book));
    expect(
      [
        for (final g in groups)
          (g.card?.id, g.digits, g.unread, g.ids.join(' ')),
      ],
      [
        ('other', null, false, 'second second2'),
        ('cube', null, false, 'first'),
        (null, '9999', false, 'strange'),
        (null, null, false, 'none'),
        ('cube', null, false, 'paper'),
        (null, null, true, 'unread'),
      ],
    );
    expect([for (final g in groups) g.invoices].indexOf(true), 4);
    expect(groupsOf(const []), isEmpty);
  });
}
