import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/ui/record_lines.dart';
import 'package:flutter_test/flutter_test.dart';

/// 紀錄 by week (2026-12-20): this week open, the weeks before it folded
/// to one line each until opened.
void main() {
  // Thursday 2026-10-15; its week runs from Sunday 10/11.
  final today = DateTime.utc(2026, 10, 15);
  Entry on(int day, [String id = '']) => Entry(
    id: 'e$day$id',
    date: DateTime.utc(2026, 10, day),
    type: EntryType.expense,
    amount: 100,
    account: 'cash',
    category: '飲食',
  );
  List<({Entry entry, bool merge})> rows(List<Entry> entries) => [
    for (final e in entries) (entry: e, merge: false),
  ];

  test('weeks before this one fold; this one and later stay open', () {
    final days = [
      for (final d in [17, 15, 12, 9, 3]) DateTime.utc(2026, 10, d),
    ];
    expect(foldedWeeks(days, today), {
      DateTime.utc(2026, 10, 4),
      DateTime.utc(2026, 9, 27),
    });
  });

  test('a month gone by keeps its newest week open', () {
    final days = [
      for (final d in [28, 20, 2]) DateTime.utc(2026, 9, d),
    ];
    expect(foldedWeeks(days, today), {
      DateTime.utc(2026, 9, 20),
      DateTime.utc(2026, 8, 30),
    });
  });

  test('a folded week is one line with its days and count', () {
    final lines = recordLines(
      rows([on(15), on(15, 'b'), on(12), on(9), on(8)]),
      today: today,
    );
    expect(lines.map((l) => l.runtimeType), [
      // This week stays open and needs no line (2026-12-25).
      DayLine, EntryLine, EntryLine, DayLine, EntryLine, //
      WeekLine,
    ]);
    final folded = lines.last as WeekLine;
    expect(folded.folded, isTrue);
    expect(folded.count, 2);
    expect(
      (folded.from, folded.end),
      (DateTime.utc(2026, 10, 8), DateTime.utc(2026, 10, 9)),
    );
    // The line of marks runs within a day only.
    final rowsOf15 = lines.whereType<EntryLine>().take(2).toList();
    expect([rowsOf15[0].first, rowsOf15[0].last], [true, false]);
    expect([rowsOf15[1].first, rowsOf15[1].last], [false, true]);
  });

  test('an opened week lists its days again', () {
    final lines = recordLines(
      rows([on(15), on(9)]),
      today: today,
      opened: {DateTime.utc(2026, 10, 4)},
    );
    expect(lines.whereType<EntryLine>(), hasLength(2));
    expect(lines.map((l) => l.runtimeType), [
      DayLine, EntryLine, WeekLine, DayLine, EntryLine, //
    ]);
    expect((lines[2] as WeekLine).folded, isFalse);
  });

  test('without today (a search or a filter) the list goes by day only', () {
    final lines = recordLines(rows([on(15), on(9)]));
    expect(lines.whereType<WeekLine>(), isEmpty);
    expect(lines.whereType<EntryLine>(), hasLength(2));
  });
}
