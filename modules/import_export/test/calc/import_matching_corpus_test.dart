import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';

/// The import's matching of file lines to the book (D139, D140, D147,
/// D148, D150), held to one corpus: every probe of reviews 80 to 105, a
/// row each, with what each line of the file comes to. A line is
/// - `new`: an entry to add, ticked;
/// - `skip`: left out as in the book (帳本裡已經有這一筆);
/// - `refund:X`: a refund of the book's X, or of the file's line N
///   (`refund:line N`), ticked;
/// - `+ask` after it: asked about, ticked (R84-9);
/// - `+doubt` after it: asked about, unticked (D147);
/// - `note:words`: left out, said why (the words a part of it).
void main() {
  for (final c in _corpus) {
    test('${c.name}: ${c.file.length} lines', () {
      expect(_outcomes(c), c.expected, reason: c.name);
    });
  }

  // D155: a file with no 類型 column is read only once the person says
  // what its positive amounts are.
  for (final (reading, expected) in [
    (null, <String>[]),
    (UntypedReading.spending, ['new expense', 'refund:b', 'new income']),
    (UntypedReading.income, ['new income', 'new expense', 'new expense']),
  ]) {
    test('D155 no 類型 column, read as $reading', () {
      FakeBook book() => FakeBook(entries: [_spent('b', 80, shop: '別家')]);
      final found = importCsv(
        book(),
        '日期,金額,帳戶,分類,商家\n'
        '2026-10-04,120,現金,飲食日常,麵店\n'
        '2026-10-04,-30,現金,飲食日常,別家\n'
        '2026-10-04,-50,現金,飲食日常,沒來過\n',
        fallback: 'cash',
        reading: reading,
      );
      expect(found.untyped, isTrue);
      expect(found.reading, reading);
      expect([
        for (final e in found.entries)
          e.refundOf != null ? 'refund:${e.refundOf}' : 'new ${e.type.name}',
      ], expected);
      if (reading == null) expect(found.skipped, 0);
    });
  }
  // R110-1: a 類型 column blank on some lines, or on all of them, asks
  // too; the answer reads the blank lines only, a typed line as typed. As
  // spending, the -40 at the shop takes back its 120 (D139).
  for (final (name, rows, reading, expected) in [
    (
      'partly blank, not answered',
      ['2026-10-04,,120', '2026-10-04,支出,80', '2026-10-04,,-40'],
      null,
      <String>[],
    ),
    (
      'partly blank, as spending',
      ['2026-10-04,,120', '2026-10-04,支出,80', '2026-10-04,,-40'],
      UntypedReading.spending,
      ['new expense', 'new expense', 'refund of line 2'],
    ),
    (
      'partly blank, as income',
      ['2026-10-04,,120', '2026-10-04,支出,80', '2026-10-04,,-40'],
      UntypedReading.income,
      ['new income', 'new expense', 'new expense'],
    ),
    (
      'all blank, as spending',
      ['2026-10-04,,120', '2026-10-04,,-40'],
      UntypedReading.spending,
      ['new expense', 'refund of line 2'],
    ),
    (
      'all blank, as income',
      ['2026-10-04,,120', '2026-10-04,,-40'],
      UntypedReading.income,
      ['new income', 'new expense'],
    ),
  ]) {
    test('R110-1 a blank 類型, $name', () {
      final found = importCsv(
        FakeBook(),
        '日期,類型,金額,帳戶,分類,商家\n'
        '${[for (final r in rows) '$r,現金,飲食日常,麵店'].join('\n')}\n',
        fallback: 'cash',
        reading: reading,
      );
      expect(found.untyped, isTrue);
      expect([
        for (final e in found.entries)
          e.refundOf != null
              ? 'refund of line ${found.lineOf(found.entries.indexWhere((x) => x.id == e.refundOf))}'
              : 'new ${e.type.name}',
      ], expected);
    });
  }

  // R110-2: the same file with no 類型, read again with the other answer:
  // each line the book holds the other way round is asked, unticked.
  for (final (first, then) in [
    (UntypedReading.income, UntypedReading.spending),
    (UntypedReading.spending, UntypedReading.income),
  ]) {
    test('R110-2 read as $first, then as $then', () {
      const text =
          '日期,金額,帳戶,分類,商家\n'
          '2026-10-04,120,現金,飲食日常,麵店\n'
          '2026-10-04,-30,現金,飲食日常,麵店\n'
          '2026-10-04,-70,現金,飲食日常,沒來過\n';
      final book = FakeBook();
      final once = importCsv(book, text, fallback: 'cash', reading: first);
      book.entries.addAll(once.entries);
      final again = importCsv(book, text, fallback: 'cash', reading: then);
      expect(again.entries, hasLength(3));
      for (final e in again.entries) {
        // As spending, the -30 at 麵店 takes back the book's 30 there
        // (D139): a refund of the book's purchase is that reading, never
        // asked as the file read before (review 113, R113-2).
        if (book.entry(e.refundOf ?? '') != null) {
          expect(then, UntypedReading.spending);
          expect(again.doubtful, isNot(contains(e.id)));
          continue;
        }
        expect(again.doubtful[e.id]?.reason, importOtherWayInBookWords);
        expect(again.ticked, isNot(contains(e.id)));
      }
      // The same answer again: each in the book, asked nothing.
      final same = importCsv(book, text, fallback: 'cash', reading: first);
      expect(same.entries, isEmpty);
      expect(same.skipped, 3);
    });
  }

  // R113-2, R113-5: the R110-2 doubt is looked for once every line is
  // built: never for a book entry a line of the file is, whatever order
  // the lines come in; only at the same shop; never for a refund of the
  // book's purchase; and each book entry the reason for one line at most,
  // the first in the file's order. Each row read as the file is, then
  // with its lines the other way round.
  for (final (name, book, rows, reading, expected, reversed) in [
    (
      'A a repayment and the dinner the book holds, read as income',
      _of([_spent('dinner', 1000, shop: '', day: 4)]),
      ['2026-10-04,1000,現金,飲食日常,', '2026-10-04,-1000,現金,飲食日常,'],
      UntypedReading.income,
      ['new', 'skip'],
      ['skip', 'new'],
    ),
    (
      'A a repayment, the dinner the book holds at another shop',
      _of([_spent('dinner', 1000, shop: '餐廳', day: 4)]),
      ['2026-10-04,1000,現金,飲食日常,', '2026-10-04,50,現金,飲食日常,'],
      UntypedReading.income,
      ['new', 'new'],
      ['new', 'new'],
    ),
    (
      'B the same day\'s full refund of the book\'s purchase, as spending',
      _of([_spent('p', 500, shop: '全聯', day: 4)]),
      ['2026-10-04,-500,現金,飲食日常,全聯', '2026-10-04,120,現金,飲食日常,麵店'],
      UntypedReading.spending,
      ['refund:p', 'new'],
      ['new', 'refund:p'],
    ),
    (
      'C two lines the same, one income the other way round, as spending',
      _of([_earned('in', 120, day: 4)]),
      [
        '2026-10-04,120,現金,飲食日常,',
        '2026-10-04,120,現金,飲食日常,',
        '2026-10-04,50,現金,飲食日常,',
      ],
      UntypedReading.spending,
      ['new+doubt', 'new', 'new'],
      ['new', 'new+doubt', 'new'],
    ),
    (
      'C two lines the same, two incomes the other way round, as spending',
      _of([_earned('in', 120, day: 4), _earned('in2', 120, day: 4)]),
      [
        '2026-10-04,120,現金,飲食日常,',
        '2026-10-04,120,現金,飲食日常,',
        '2026-10-04,50,現金,飲食日常,',
      ],
      UntypedReading.spending,
      ['new+doubt', 'new+doubt', 'new'],
      ['new', 'new+doubt', 'new+doubt'],
    ),
  ]) {
    for (final (order, lines, outcomes) in [
      ('in order', rows, expected),
      ('the other way round', rows.reversed.toList(), reversed),
    ]) {
      test('R113 $name, $order', () {
        final found = importCsv(
          book(),
          '日期,金額,帳戶,分類,商家\n${lines.join('\n')}\n',
          fallback: 'cash',
          reading: reading,
        );
        final bookIds = {for (final e in book().entries) e.id};
        final lineOfId = {
          for (final (i, e) in found.entries.indexed) e.id: found.lineOf(i),
        };
        expect([
          for (var n = 2; n < lines.length + 2; n++)
            _outcome(n, found, bookIds, lineOfId),
        ], outcomes);
        for (final why in found.doubtful.values) {
          expect(why.reason, importOtherWayInBookWords);
        }
      });
    }
  }

  // R110-6: the lines with no 類型 counted as D139 counts a signed file;
  // a typed 支出 is not one of them.
  for (final (text, mostly) in [
    (
      '日期,類型,金額\n2026-10-01,,-1\n2026-10-02,,-2\n'
          '2026-10-03,,-3\n2026-10-04,,4\n',
      true,
    ),
    (
      '日期,類型,金額\n2026-10-01,,-1\n2026-10-02,,-2\n'
          '2026-10-03,支出,-3\n2026-10-04,,4\n',
      false,
    ),
    ('日期,金額\n2026-10-01,-1\n2026-10-02,2\n2026-10-03,3\n', false),
  ]) {
    test('R110-6 mostly negative: $mostly for ${text.split('\n')[1]}', () {
      for (final reading in UntypedReading.values) {
        final found = importCsv(
          FakeBook(),
          text,
          fallback: 'cash',
          reading: reading,
        );
        expect(found.untypedMostlyNegative, mostly);
      }
      // Not asked yet: nothing read, nothing said.
      final asked = importCsv(FakeBook(), text, fallback: 'cash');
      expect(asked.untypedMostlyNegative, isFalse);
    });
  }

  test('D155 a file with a 類型 column is never asked', () {
    final found = importCsv(
      FakeBook(),
      '$_head\n${_line(80)}\n',
      fallback: 'cash',
    );
    expect(found.untyped, isFalse);
    expect(found.entries, hasLength(1));
  });

  test('R105-5 C: a day\'s entries in the file\'s order, whatever order they '
      'were matched in', () {
    final found = importCsv(
      FakeBook(entries: [_spent('m', 80, marked: true)]),
      '$_head\n${[_line(-80), _line(-100, shop: '麵店'), _line(80)].join('\n')}\n',
      fallback: 'cash',
      signs: _signed,
    );
    expect(found.lines, [2, 3]);
    expect([for (final e in found.entries) e.amount], [80, 100]);
  });
}

/// What each data line of [c]'s file comes to, in the file's order.
List<String> _outcomes(_Case c) {
  final text = '${c.head}\n${c.file.join('\n')}\n';
  final found = importCsv(c.book(), text, fallback: 'cash', signs: c.signs);
  final bookIds = {for (final e in c.book().entries) e.id};
  final lineOfId = {
    for (final (i, e) in found.entries.indexed) e.id: found.lineOf(i),
  };
  return [
    for (var n = 2; n < c.file.length + 2; n++)
      _outcome(n, found, bookIds, lineOfId),
  ];
}

String _outcome(
  int n,
  Import found,
  Set<String> bookIds,
  Map<String, int> lineOfId,
) {
  final said = ImportLineWords.skipped(n, '');
  for (final p in found.problems) {
    if (!p.startsWith(said)) continue;
    final why = p.substring(said.length);
    return why == ImportLineWords.inBook ? 'skip' : 'note:$why';
  }
  for (final (i, e) in found.entries.indexed) {
    if (found.lineOf(i) != n) continue;
    final of = e.refundOf;
    final what = of == null
        ? 'new'
        : bookIds.contains(of)
        ? 'refund:$of'
        : 'refund:line ${lineOfId[of]}';
    final asked = found.doubtful.containsKey(e.id)
        ? found.ticked.contains(e.id)
              ? '+ask'
              : '+doubt'
        : '';
    return '$what$asked';
  }
  return 'missing';
}

typedef _Case = ({
  String name,
  FakeBook Function() book,
  String head,
  List<String> file,
  SpendingSigns? signs,
  List<String> expected,
});

const _head = '日期,類型,金額,帳戶,分類,商家,備註';
const _headIds = '日期,類型,金額,帳戶,分類,商家,備註,編號,退款對象,標記';

Entry _spent(
  String id,
  int amount, {
  String shop = '別家',
  String note = '',
  int day = 3,
  bool marked = false,
}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: EntryType.expense,
  amount: amount,
  account: 'cash',
  category: '飲食日常',
  merchant: shop,
  note: note,
  mark: marked ? EntryMark.readAsSpending : null,
);

Entry _back(String id, int amount, String of, {int day = 3}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: EntryType.income,
  amount: amount,
  account: 'cash',
  category: '飲食日常',
  merchant: '別家',
  refundOf: of,
);

Entry _earned(String id, int amount, {int day = 3}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: EntryType.income,
  amount: amount,
  account: 'cash',
  category: '飲食日常',
);

/// A line of [_head]: 支出 of [amount] (negative for spending in a
/// signed file) at [shop] on 10/[day].
String _line(int amount, {String shop = '別家', String note = '', int day = 3}) =>
    '2026-10-${day.toString().padLeft(2, '0')},支出,$amount,現金,飲食日常,'
    '$shop,$note';

FakeBook Function() _of(
  List<Entry> entries, {
  Set<String> trashed = const {},
}) =>
    () => FakeBook(entries: [...entries], trashed: trashed);

const _signed = SpendingSigns.signed;

final List<_Case> _corpus = [
  // Review 80, 1 (R80-P2): spending booked from a positive 支出, marked,
  // and the file read again.
  (
    name: 'R80-1 marked spending, file again',
    book: _of([
      _spent('p1', 120, shop: '全聯'),
      _spent('p2', 30, day: 4),
      _spent('m', 80, day: 5, marked: true),
    ]),
    head: _head,
    file: [
      _line(-120, shop: '全聯'),
      _line(-30, day: 4),
      _line(80, day: 5),
    ],
    signs: _signed,
    expected: ['skip', 'skip', 'skip'],
  ),
  // Review 80, 1: a purchase and its refund kept, read again, either order.
  (
    name: 'R80-1 purchase and refund kept',
    book: _of([_spent('b', 80), _back('r', 80, 'b')]),
    head: _head,
    file: [_line(-80), _line(80)],
    signs: _signed,
    expected: ['skip', 'skip'],
  ),
  (
    name: 'R80-1 purchase and refund kept, refund first',
    book: _of([_spent('b', 80), _back('r', 80, 'b')]),
    head: _head,
    file: [_line(80), _line(-80)],
    signs: _signed,
    expected: ['skip', 'skip'],
  ),
  // Review 83, 2: a same-day reversal of a purchase typed in by hand.
  (
    name: 'R83-2 reversal of a typed purchase',
    book: _of([_spent('b', 80)]),
    head: _head,
    file: [_line(80)],
    signs: _signed,
    expected: ['refund:b+ask'],
  ),
  // Review 83, 2 / 88, 2: the purchase and its refund, the refund first.
  (
    name: 'R83-2 refund first, purchase in the file',
    book: _of([_spent('b', 80)]),
    head: _head,
    file: [_line(80), _line(-80)],
    signs: _signed,
    expected: ['refund:b', 'skip'],
  ),
  (
    name: 'R88-2 purchase first',
    book: _of([_spent('b', 80)]),
    head: _head,
    file: [_line(-80), _line(80)],
    signs: _signed,
    expected: ['skip', 'refund:b'],
  ),
  (
    name: 'R88-2 two held, one in the file',
    book: _of([_spent('a', 80), _spent('b', 80)]),
    head: _head,
    file: [_line(-80), _line(80)],
    signs: _signed,
    expected: ['skip', 'refund:b+ask'],
  ),
  // D147: a positive 支出 no purchase of its shop takes back.
  (
    name: 'D147 asked, unticked',
    book: _of([_spent('old', 300, shop: '全聯')]),
    head: _head,
    file: [
      _line(-120, shop: '全聯'),
      _line(-50, shop: '全聯', day: 4),
      _line(-30, day: 4),
      _line(80, day: 5),
    ],
    signs: null,
    expected: ['new', 'new', 'new', 'new+doubt'],
  ),
  // R84-9: spending a D147 build booked with no mark.
  (
    name: 'R84-9 unmarked flip asked, ticked',
    book: _of([_spent('f', 80, note: '退貨')]),
    head: _head,
    file: [
      _line(-30, shop: '全聯'),
      _line(80, note: '退貨'),
    ],
    signs: _signed,
    expected: ['new', 'refund:f+ask'],
  ),
  // R88-3: only the purchase the line refunds is asked about.
  (
    name: 'R88-3 other shop is no twin',
    book: _of([_spent('b', 80, day: 1), _spent('q', 80, shop: '全聯')]),
    head: _head,
    file: [_line(80)],
    signs: _signed,
    expected: ['refund:b'],
  ),
  // R94-1: the exact twin, whatever was written before it.
  (
    name: 'R94-1 twin after a bigger purchase',
    book: _of([_spent('big', 200, note: '飲料'), _spent('twin', 80, note: '午餐')]),
    head: _head,
    file: [
      _line(-30, shop: '全聯'),
      _line(80, note: '午餐'),
    ],
    signs: _signed,
    expected: ['new', 'refund:twin+ask'],
  ),
  (
    name: 'R94-1 twin before a bigger purchase',
    book: _of([_spent('twin', 80, note: '午餐'), _spent('big', 200, note: '飲料')]),
    head: _head,
    file: [
      _line(-30, shop: '全聯'),
      _line(80, note: '午餐'),
    ],
    signs: _signed,
    expected: ['new', 'refund:twin+ask'],
  ),
  (
    name: 'R94-1 a marked one of the key, then the twin',
    book: _of([
      _spent('q', 80, note: '午餐', marked: true),
      _spent('twin', 80, note: '午餐'),
    ]),
    head: _head,
    file: [
      _line(-30, shop: '全聯'),
      _line(80, note: '午餐'),
      _line(80, note: '午餐'),
    ],
    signs: _signed,
    expected: ['new', 'skip', 'refund:twin+ask'],
  ),
  // R97-1: answered once, the file again, either order.
  (
    name: 'R97-1 purchase then positive',
    book: _of([_spent('p', 80), _spent('m', 80, marked: true)]),
    head: _head,
    file: [_line(-80), _line(80)],
    signs: _signed,
    expected: ['skip', 'skip'],
  ),
  (
    name: 'R97-1 positive then purchase',
    book: _of([_spent('p', 80), _spent('m', 80, marked: true)]),
    head: _head,
    file: [_line(80), _line(-80)],
    signs: _signed,
    expected: ['skip', 'skip'],
  ),
  // R100-1 P4: only the marked entry, the purchase deleted.
  (
    name: 'R100-1 P4 bank order',
    book: _of([_spent('m', 80, marked: true)]),
    head: _head,
    file: [_line(-80), _line(80)],
    signs: _signed,
    expected: ['new', 'skip'],
  ),
  (
    name: 'R100-1 P4 other order',
    book: _of([_spent('m', 80, marked: true)]),
    head: _head,
    file: [_line(80), _line(-80)],
    signs: _signed,
    expected: ['skip', 'new'],
  ),
  // R100-3 P5: a 退款對象 written and not found.
  (
    name: 'R100-3 P5 target missing',
    book: _of([_spent('x', 900, shop: '鼎泰豐')]),
    head: _headIds,
    file: ['2026-10-04,退款,200,現金,飲食日常,,,r1,gone123,'],
    signs: null,
    expected: ['note:「退款對象」gone123：帳本和檔案裡都沒有這筆原支出'],
  ),
  (
    name: 'R100-3 P5 target in the trash',
    book: _of([_spent('x', 900, shop: '鼎泰豐')], trashed: {'gone123'}),
    head: _headIds,
    file: ['2026-10-04,退款,200,現金,飲食日常,,,r1,gone123,'],
    signs: null,
    expected: ['note:「退款對象」gone123：原支出在「最近刪除」，請先放回再匯入'],
  ),
  // R105-1 D: a positive line is never a refund of the marked entry
  // another line of the file is.
  (
    name: 'R105-1 D marked claimed, a second positive',
    book: _of([_spent('m', 80, marked: true)]),
    head: _head,
    file: [_line(-80), _line(80), _line(80)],
    signs: _signed,
    expected: ['new', 'skip', 'refund:line 2'],
  ),
  // R105-1 G: a partial refund, the marked entry not its purchase.
  (
    name: 'R105-1 G partial refund',
    book: _of([_spent('m', 80, marked: true)]),
    head: _head,
    file: [_line(-80), _line(30)],
    signs: _signed,
    expected: ['new', 'refund:line 2'],
  ),
  // R105-2 A: the app's export of P and M, P deleted since.
  (
    name: 'R105-2 A own export, purchase deleted',
    book: _of([_spent('m1', 80, marked: true)], trashed: {'p1'}),
    head: _headIds,
    file: [
      '2026-10-03,支出,80,現金,飲食日常,別家,,p1,,',
      '2026-10-03,支出,80,現金,飲食日常,別家,,m1,,改記支出',
    ],
    signs: null,
    expected: ['new', 'skip'],
  ),
  // R105-2 B: two identical lunches, one deleted since.
  (
    name: 'R105-2 B two lunches, one deleted',
    book: _of([_spent('l1', 120, shop: '麵店')], trashed: {'l2'}),
    head: _headIds,
    file: [
      '2026-10-03,支出,120,現金,飲食日常,麵店,,l1,,',
      '2026-10-03,支出,120,現金,飲食日常,麵店,,l2,,',
    ],
    signs: null,
    expected: ['skip', 'new'],
  ),
  // R105-3 E: a refund naming a file line in the book under another id.
  (
    name: 'R105-3 E refund of a line in the book, kept',
    book: _of([_spent('x', 80), _back('rx', 30, 'x', day: 4)]),
    head: _headIds,
    file: [
      '2026-10-03,支出,80,現金,飲食日常,別家,,pold,,',
      '2026-10-04,退款,30,現金,飲食日常,別家,,rold,pold,',
    ],
    signs: null,
    expected: ['skip', 'skip'],
  ),
  (
    name: 'R105-3 E refund of a line in the book, new',
    book: _of([_spent('x', 80)]),
    head: _headIds,
    file: [
      '2026-10-03,支出,80,現金,飲食日常,別家,,pold,,',
      '2026-10-04,退款,30,現金,飲食日常,別家,,rold,pold,',
    ],
    signs: null,
    expected: ['skip', 'refund:x'],
  ),
];
