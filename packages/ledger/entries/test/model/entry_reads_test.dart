import 'package:ledger_entries/model.dart';
import 'package:test/test.dart';

void main() {
  final e = Entry(
    id: 'e',
    date: DateTime.utc(2026, 12, 15),
    type: EntryType.expense,
    amount: 120,
    account: 'a',
  );

  test('a read of the date or the amount is counted, nothing else is', () {
    EntryReads.reset();
    expect(e.date, DateTime.utc(2026, 12, 15));
    expect(e.amount, 120);
    expect(EntryReads.count, 2);
    expect(e.id, 'e');
    expect(e.category, '');
    expect(EntryReads.count, 2);
    EntryReads.reset();
    expect(EntryReads.count, 0);
  });

  test('a copy keeps the date and the amount without reading them', () {
    EntryReads.reset();
    final copy = e.inGroup('g');
    expect(EntryReads.count, 0);
    expect((copy.date, copy.amount), (e.date, e.amount));
  });
}
