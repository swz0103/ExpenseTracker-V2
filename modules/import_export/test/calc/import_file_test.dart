import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/time/work_slice.dart';
import 'package:domain/data_exchange.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/model/import_book.dart';
import 'package:ledger_import_export/src/model/import_reads.dart';
import 'package:ledger_import_export/src/model/words.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_book.dart';
import '../support/fake_reads.dart';

Import _csv(FakeBook book, String text, {SpendingSigns? signs}) =>
    importCsv(book, text, fallback: 'cash', signs: signs);

Entry _spent(String id, int amount, {String shop = '', String note = ''}) =>
    Entry(
      id: id,
      date: DateTime.utc(2026, 10, 3),
      type: EntryType.expense,
      amount: amount,
      account: 'cash',
      category: '飲食日常',
      merchant: shop,
      note: note,
    );

void main() {
  test('an empty file, one without 日期 and 金額, and one with a quote left '
      'open read as nothing, each saying why', () {
    final book = FakeBook();
    expect(_csv(book, '').entries, isEmpty);
    expect(_csv(book, '備註\nx\n').problems, [importHeaderWords]);
    final open = _csv(book, '日期,金額\n2026-10-01,"5\n');
    expect(open.problems.single, contains('引號'));
  });

  test('spending written plain or signed, read the way found or flipped '
      '(D139, D140); a refund only at the same shop', () {
    final book = FakeBook(entries: [_spent('old', 300, shop: '全聯')]);
    const text =
        '日期,類型,金額,帳戶,分類,商家\n'
        '2026-10-03,支出,120,現金,飲食日常,全聯\n'
        '2026-10-04,支出,-50,現金,飲食日常,全聯\n'
        '2026-10-04,支出,-30,現金,飲食日常,別家\n'
        '2026-10-05,收入,1000,現金,薪資收入,\n';
    final plain = _csv(book, text);
    expect(plain.signs, SpendingSigns.plain);
    expect(plain.signsWords, plainSpendingWords);
    expect(
      [for (final e in plain.entries) e.isRefund],
      [false, true, false, false],
    );
    final signed = _csv(book, text, signs: SpendingSigns.signed);
    expect(signed.signsWords, signedSpendingWords);
    expect(signed.totals((_) => homeCode), {
      homeCode: 1000 - 120 + 50 + 30 + 80,
    });
    expect(const Import([], 0).signsWords, isNull);
  });

  test('a small file whose 支出 are mostly negative, too few to tell, asks '
      'about each it reads as income rather than tick it', () {
    for (final amount in ['-100', '(100)']) {
      final found = _csv(
        FakeBook(),
        '日期,類型,金額,帳戶,分類,商家\n'
        '2026-10-03,支出,"$amount",現金,飲食日常,全家\n',
      );
      expect(found.signs, SpendingSigns.plain);
      final odd = found.entries.single;
      expect(odd.type, EntryType.income);
      final doubt = found.doubtful[odd.id]!;
      expect(doubt.reason, importFewSignedWords);
      expect(doubt.other, isNull);
      expect(found.held, isEmpty, reason: amount);
      // Read signed as the person says, it is spending, asked nothing.
      final signed = _csv(
        FakeBook(),
        '日期,類型,金額,帳戶,分類,商家\n'
        '2026-10-03,支出,"$amount",現金,飲食日常,全家\n',
        signs: SpendingSigns.signed,
      );
      expect(signed.entries.single.type, EntryType.expense);
      expect(signed.doubtful, isEmpty);
    }
    // Most positive: a negative one is a return, booked as income
    // unasked, as before.
    final plain = _csv(
      FakeBook(),
      '日期,類型,金額,帳戶,分類,商家\n'
      '2026-10-03,支出,100,現金,飲食日常,全家\n'
      '2026-10-03,支出,80,現金,飲食日常,全家\n'
      '2026-10-04,支出,-30,現金,飲食日常,別家\n',
    );
    expect(plain.entries.last.type, EntryType.income);
    expect(plain.doubtful, isEmpty);
  });

  test('review 80, 6: a positive 支出 the book would refuse as spending '
      'says why on its line, and is not offered as spending', () {
    final found = _csv(
      FakeBook(),
      '日期,類型,金額,帳戶,分類,商家\n'
      '2026-10-05,支出,80,現金,飲食日常=60;交通=10,別家\n',
      signs: SpendingSigns.signed,
    );
    final odd = found.entries.single;
    expect(odd.type, EntryType.income);
    final doubt = found.doubtful[odd.id]!;
    expect(doubt.other, isNull);
    expect(doubt.reason, startsWith('正數支出，找不到同商家消費；不能記成支出：'));
    // Asked to read it the other way, it stays as it is.
    expect(found.readOtherWay({odd.id}).entries.single.type, EntryType.income);
  });

  test('review 80, 1 (R80-P2): a positive 支出 booked as spending is '
      'left out when the file is read again, not read as its refund', () {
    final book = FakeBook();
    const text =
        '日期,類型,金額,帳戶,分類,商家\n'
        '2026-10-03,支出,-120,現金,飲食日常,全聯\n'
        '2026-10-04,支出,-30,現金,飲食日常,別家\n'
        '2026-10-05,支出,80,現金,文具,別家\n';
    final first = _csv(book, text, signs: SpendingSigns.signed);
    expect(first.entries, hasLength(3));
    expect(first.doubtful, hasLength(1));
    final odd = first.doubtful.keys.single;
    book.entries.addAll(first.readOtherWay({odd}).entries);
    final again = _csv(book, text, signs: SpendingSigns.signed);
    expect(again.entries, isEmpty);
    expect(again.skipped, 3);
    expect(again.doubtful, isEmpty);
  });

  test('review 83, 2: a same-day reversal of a purchase typed in by hand '
      'is booked as its refund, not left out as in the book', () {
    final bought = _spent('b', 80, shop: '別家');
    final book = FakeBook(entries: [bought]);
    final found = _csv(
      book,
      '日期,類型,金額,帳戶,分類,商家\n'
      '2026-10-03,支出,80,現金,飲食日常,別家\n',
      signs: SpendingSigns.signed,
    );
    expect(found.skipped, 0);
    final back = found.entries.single;
    expect(back.refundOf, 'b');
    // The same as the purchase, unmarked (R84-9): asked about, but read
    // as its refund and ticked.
    expect(found.doubtful[back.id], (
      reason: importMaybeBookedWords(bought),
      other: null,
    ));
    expect(found.doubtful[back.id]!.reason, contains('10/3 別家）'));
    expect(found.ticked, {back.id});
  });

  test('R84-9: spending a D147 build booked from a positive 支出 with no '
      'mark is not taken back silently when the file is read again', () {
    // Booked by that build: spending of the line, with no mark.
    final flipped = _spent('f', 80, shop: '別家', note: '退貨');
    final book = FakeBook(entries: [flipped]);
    const text =
        '日期,類型,金額,帳戶,分類,商家,備註\n'
        '2026-10-03,支出,-30,現金,飲食日常,全聯,\n'
        '2026-10-03,支出,80,現金,飲食日常,別家,退貨\n';
    final again = _csv(book, text, signs: SpendingSigns.signed);
    final odd = again.entries.singleWhere((e) => e.amount == 80);
    expect(odd.refundOf, 'f');
    expect(again.doubtful[odd.id]!.reason, importMaybeBookedWords(flipped));
    expect(again.ticked, {odd.id});
    // Only that line: the other is plain spending.
    expect(again.doubtful, hasLength(1));
    // Kept through a choice of lines, and dropped with its line.
    expect(again.only({again.entries.indexOf(odd)}).ticked, {odd.id});
    expect(again.only({}).ticked, isEmpty);
    // Left out, the purchase is marked as that line (review 88, R88-1);
    // kept, nothing is marked.
    expect(again.only({}).marking.single.mark, EntryMark.readAsSpending);
    expect(again.only({}).marking.single.id, 'f');
    expect(again.only({again.entries.indexOf(odd)}).marking, isEmpty);
    expect(again.readOtherWay({odd.id}).ticked, {odd.id});
    // A note or an amount apart, or a 退款對象 named, is no such line.
    for (final (entries, line) in [
      ([_spent('f', 80, shop: '別家')], '2026-10-03,支出,80,現金,飲食日常,別家,退貨,'),
      (
        [_spent('f', 90, shop: '別家', note: '退貨')],
        '2026-10-03,支出,80,現金,飲食日常,別家,退貨,',
      ),
      ([flipped], '2026-10-03,支出,80,現金,飲食日常,別家,退貨,f'),
    ]) {
      final found = _csv(
        FakeBook(entries: entries),
        '日期,類型,金額,帳戶,分類,商家,備註,退款對象\n$line\n',
        signs: SpendingSigns.signed,
      );
      expect(found.entries.single.refundOf, 'f', reason: line);
      expect(found.doubtful, isEmpty, reason: line);
      expect(found.ticked, isEmpty, reason: line);
    }
    // Marked by this version, it is left out as in the book (review 80,
    // 1), as before.
    final marked = _csv(
      FakeBook(entries: [flipped.withLinks(mark: EntryMark.readAsSpending)]),
      text,
      signs: SpendingSigns.signed,
    );
    expect(marked.entries.single.amount, 30);
    expect(marked.skipped, 1);
  });

  test('review 88, R88-1: left out, the purchase is marked with the '
      'import, and the line is not asked again', () {
    final flipped = _spent('f', 80, shop: '別家', note: '退貨');
    const text =
        '日期,類型,金額,帳戶,分類,商家,備註\n'
        '2026-10-03,支出,80,現金,飲食日常,別家,退貨\n';
    final reads = FakeReads(FakeBook(entries: [flipped]));
    final first = _csv(reads.book, text, signs: SpendingSigns.signed);
    final undo = addImport(reads, first.only({}));
    expect(reads.book.entries.single.mark, EntryMark.readAsSpending);
    final again = _csv(reads.book, text, signs: SpendingSigns.signed);
    expect(again.entries, isEmpty);
    expect(again.skipped, 1);
    // Taken back with the import.
    undo();
    expect(reads.book.entries.single.mark, isNull);
    expect(
      _csv(reads.book, text, signs: SpendingSigns.signed).ticked,
      hasLength(1),
    );
  });

  test('review 88, R88-2: a file holding the purchase too asks nothing, '
      'in either order and with two purchases', () {
    for (final lines in [
      ['2026-10-03,支出,-80,現金,飲食日常,別家', '2026-10-03,支出,80,現金,飲食日常,別家'],
      ['2026-10-03,支出,80,現金,飲食日常,別家', '2026-10-03,支出,-80,現金,飲食日常,別家'],
    ]) {
      final found = _csv(
        FakeBook(entries: [_spent('b', 80, shop: '別家')]),
        '日期,類型,金額,帳戶,分類,商家\n${lines.join('\n')}\n',
        signs: SpendingSigns.signed,
      );
      expect(found.skipped, 1, reason: '$lines');
      expect(found.entries.single.refundOf, 'b', reason: '$lines');
      expect(found.doubtful, isEmpty, reason: '$lines');
    }
    // Two held, one of them in the file: still asked.
    final two = _csv(
      FakeBook(
        entries: [
          _spent('a', 80, shop: '別家'),
          _spent('b', 80, shop: '別家'),
        ],
      ),
      '日期,類型,金額,帳戶,分類,商家\n'
      '2026-10-03,支出,-80,現金,飲食日常,別家\n'
      '2026-10-03,支出,80,現金,飲食日常,別家\n',
      signs: SpendingSigns.signed,
    );
    expect(two.ticked, hasLength(1));
  });

  test('review 88, R88-3: only the purchase the line refunds is asked '
      'about, and named', () {
    final other = _spent('q', 80, shop: '全聯');
    final older = Entry(
      id: 'b',
      date: DateTime.utc(2026, 10, 1),
      type: EntryType.expense,
      amount: 80,
      account: 'cash',
      category: '飲食日常',
      merchant: '別家',
    );
    final found = _csv(
      FakeBook(entries: [older, other]),
      '日期,類型,金額,帳戶,分類,商家\n2026-10-03,支出,80,現金,飲食日常,別家\n',
      signs: SpendingSigns.signed,
    );
    expect(found.entries.single.refundOf, 'b');
    expect(found.doubtful, isEmpty);
  });

  test('review 94, R94-1: the exact twin is taken back and asked about, '
      'whatever was written before it that day', () {
    final big = _spent('big', 200, shop: '別家', note: '飲料');
    final twin = _spent('twin', 80, shop: '別家', note: '午餐');
    final marked = _spent(
      'q',
      80,
      shop: '別家',
      note: '午餐',
    ).withLinks(mark: EntryMark.readAsSpending);
    // The marked one is the first line, in the book; the second line is
    // the twin's.
    for (final (entries, lines) in [
      ([big, twin], 1),
      ([twin, big], 1),
      ([marked, twin], 2),
    ]) {
      final found = _csv(
        FakeBook(entries: entries),
        '日期,類型,金額,帳戶,分類,商家,備註\n'
        '2026-10-03,支出,-30,現金,飲食日常,全聯,\n'
        '${'2026-10-03,支出,80,現金,飲食日常,別家,午餐\n' * lines}',
        signs: SpendingSigns.signed,
      );
      final back = found.entries.singleWhere((e) => e.isRefund);
      final order = [for (final e in entries) e.id];
      expect(back.refundOf, 'twin', reason: '$order');
      expect(found.ticked, {back.id}, reason: '$order');
      expect(
        found.doubtful[back.id]!.reason,
        importMaybeBookedWords(twin),
        reason: '$order',
      );
    }
    // No twin: the purchase picked as before, and nothing asked.
    final found = _csv(
      FakeBook(entries: [big]),
      '日期,類型,金額,帳戶,分類,商家,備註\n'
      '2026-10-03,支出,-30,現金,飲食日常,全聯,\n'
      '2026-10-03,支出,80,現金,飲食日常,別家,午餐\n',
      signs: SpendingSigns.signed,
    );
    expect(found.entries.singleWhere((e) => e.isRefund).refundOf, 'big');
    expect(found.doubtful, isEmpty);
  });

  test('review 91, R91-4: a refund of a purchase of the file is left out '
      'with it', () {
    final found = _csv(
      FakeBook(),
      '日期,類型,金額,帳戶,分類,商家\n'
      '2026-10-03,支出,-4321,現金,飲食日常,無此店\n'
      '2026-10-04,支出,1000,現金,飲食日常,無此店\n'
      '2026-10-05,支出,-50,現金,飲食日常,全聯\n',
      signs: SpendingSigns.signed,
    );
    final back = found.entries.indexWhere((e) => e.isRefund);
    final bought = found.purchaseOfPlace(back)!;
    expect(found.entries[back].refundOf, found.entries[bought].id);
    expect(found.refundsOfPlace(bought), {back});
    expect(found.purchaseOfPlace(bought), isNull);
    final other = {0, 1, 2}.difference({back, bought}).single;
    // The purchase left out: its refund too.
    expect(
      [
        for (final e in found.only({back, other}).entries) e.id,
      ],
      [found.entries[other].id],
    );
    // Both kept: both booked.
    expect(found.only({back, bought}).entries, hasLength(2));
  });

  test('review 97, R97-1: answered once, a re-import asks nothing, in '
      'either line order', () {
    final plain = _spent('p', 80, shop: '別家');
    final marked = _spent(
      'm',
      80,
      shop: '別家',
    ).withLinks(mark: EntryMark.readAsSpending);
    for (final lines in [
      ['2026-10-03,支出,-80,現金,飲食日常,別家', '2026-10-03,支出,80,現金,飲食日常,別家'],
      ['2026-10-03,支出,80,現金,飲食日常,別家', '2026-10-03,支出,-80,現金,飲食日常,別家'],
    ]) {
      final again = _csv(
        FakeBook(entries: [plain, marked]),
        '日期,類型,金額,帳戶,分類,商家\n${lines.join('\n')}\n',
        signs: SpendingSigns.signed,
      );
      expect(again.entries, isEmpty, reason: '$lines');
      expect(again.skipped, 2, reason: '$lines');
      expect(again.doubtful, isEmpty, reason: '$lines');
    }
    // The answer first given, then the file again: nothing asked.
    final reads = FakeReads(
      FakeBook(
        entries: [
          plain,
          _spent('q', 80, shop: '別家'),
        ],
      ),
    );
    const text =
        '日期,類型,金額,帳戶,分類,商家\n'
        '2026-10-03,支出,-80,現金,飲食日常,別家\n'
        '2026-10-03,支出,80,現金,飲食日常,別家\n';
    final first = _csv(reads.book, text, signs: SpendingSigns.signed);
    expect(first.ticked, hasLength(1));
    addImport(reads, first.only({}));
    final second = _csv(reads.book, text, signs: SpendingSigns.signed);
    expect(second.entries, isEmpty);
    expect(second.doubtful, isEmpty);
    // The app's own export of both, one marked 改記支出: both in the book.
    final own = _csv(
      FakeBook(entries: [plain, marked]),
      '日期,類型,金額,帳戶,分類,商家,標記\n'
      '2026-10-03,支出,-80,現金,飲食日常,別家,改記支出\n'
      '2026-10-03,支出,-80,現金,飲食日常,別家,\n',
      signs: SpendingSigns.signed,
    );
    expect(own.entries, isEmpty);
    expect(own.skipped, 2);
  });

  test('review 100, R100-1: a positive line has the marked entry first, '
      'in either line order', () {
    final marked = _spent(
      'm',
      80,
      shop: '別家',
    ).withLinks(mark: EntryMark.readAsSpending);
    for (final lines in [
      ['2026-10-03,支出,-80,現金,飲食日常,別家', '2026-10-03,支出,80,現金,飲食日常,別家'],
      ['2026-10-03,支出,80,現金,飲食日常,別家', '2026-10-03,支出,-80,現金,飲食日常,別家'],
    ]) {
      final again = _csv(
        FakeBook(entries: [marked]),
        '日期,類型,金額,帳戶,分類,商家\n${lines.join('\n')}\n',
        signs: SpendingSigns.signed,
      );
      // The positive line is the marked entry; the purchase, not in the
      // book, is one to add, never a refund of the marked one.
      expect(again.skipped, 1, reason: '$lines');
      expect(
        [for (final e in again.entries) (e.type, e.refundOf)],
        [(EntryType.expense, null)],
        reason: '$lines',
      );
      expect(again.doubtful, isEmpty, reason: '$lines');
      expect(again.problems, hasLength(1), reason: '$lines');
    }
  });

  test('review 100, R100-3: a 退款對象 not found leaves the line out, said '
      'why, never on another purchase', () {
    const text =
        '日期,類型,金額,帳戶,分類,商家,編號,退款對象\n'
        '2026-10-04,退款,200,現金,飲食日常,,r1,gone123\n';
    for (final trashed in [false, true]) {
      final found = _csv(
        FakeBook(
          entries: [_spent('x', 900, shop: '鼎泰豐')],
          trashed: {if (trashed) 'gone123'},
        ),
        text,
      );
      expect(found.entries, isEmpty, reason: '$trashed');
      expect(found.problems, [
        ImportLineWords.skipped(
          2,
          importRefundTargetMissingWords('gone123', trashed: trashed),
        ),
      ], reason: '$trashed');
    }
  });

  test('review 83, 2: the spending a positive 支出 is booked as is marked, '
      'and the mark is what a later import finds', () {
    final book = FakeBook();
    final first = _csv(
      book,
      '日期,類型,金額,帳戶,分類,商家\n'
      '2026-10-05,支出,80,現金,文具,別家\n',
      signs: SpendingSigns.signed,
    );
    final odd = first.entries.single;
    expect(odd.mark, isNull);
    final spent = first.readOtherWay({odd.id}).entries.single;
    expect(spent.type, EntryType.expense);
    expect(spent.mark, EntryMark.readAsSpending);
  });

  test('review 83, 2: a purchase kept with no refund and a file of it and '
      'its refund, the refund first, adds the refund only', () {
    final book = FakeBook(entries: [_spent('b', 80, shop: '別家')]);
    final found = _csv(
      book,
      '日期,類型,金額,帳戶,分類,商家\n'
      '2026-10-03,支出,80,現金,飲食日常,別家\n'
      '2026-10-03,支出,-80,現金,飲食日常,別家\n',
      signs: SpendingSigns.signed,
    );
    expect(found.skipped, 1);
    expect(found.entries.single.refundOf, 'b');
  });

  test('review 80, 1: a purchase and its refund kept are each left out '
      'when read again, in either order', () {
    for (final text in [
      '日期,類型,金額,帳戶,分類,商家\n'
          '2026-10-03,支出,-80,現金,飲食日常,別家\n'
          '2026-10-03,支出,80,現金,飲食日常,別家\n',
      '日期,類型,金額,帳戶,分類,商家\n'
          '2026-10-03,支出,80,現金,飲食日常,別家\n'
          '2026-10-03,支出,-80,現金,飲食日常,別家\n',
    ]) {
      final bought = _spent('b', 80, shop: '別家');
      final book = FakeBook(
        entries: [
          bought,
          Entry(
            id: 'r',
            date: bought.date,
            type: EntryType.income,
            amount: 80,
            account: 'cash',
            category: '飲食日常',
            merchant: '別家',
            refundOf: 'b',
          ),
        ],
      );
      final again = _csv(book, text, signs: SpendingSigns.signed);
      expect(again.entries, isEmpty, reason: text);
      expect(again.skipped, 2);
    }
  });

  test('D147: in a signed file, a positive 支出 no purchase of the same '
      'shop takes back is left for the person, with why and both readings', () {
    final book = FakeBook(entries: [_spent('old', 300, shop: '全聯')]);
    const text =
        '日期,類型,金額,帳戶,分類,商家\n'
        '2026-10-03,支出,-120,現金,飲食日常,全聯\n'
        '2026-10-04,支出,-50,現金,飲食日常,全聯\n'
        '2026-10-04,支出,-30,現金,飲食日常,別家\n'
        '2026-10-05,支出,80,現金,文具,別家\n'
        '2026-10-06,支出,40,現金,飲食日常,全聯\n';
    final found = _csv(book, text);
    expect(found.signs, SpendingSigns.signed);
    // 全聯's 40 takes back the purchase kept; 別家's 80 has none.
    final back = found.entries.singleWhere((e) => e.amount == 40);
    expect(back.isRefund, isTrue);
    expect(found.doubtful.keys, isNot(contains(back.id)));
    final odd = found.entries.singleWhere((e) => e.amount == 80);
    expect(odd.type, EntryType.income);
    final doubt = found.doubtful[odd.id]!;
    expect(doubt.reason, importPositiveSpendingWords);
    expect(doubt.reason, '正數支出，找不到同商家消費');
    expect(doubt.other!.type, EntryType.expense);
    expect(doubt.other!.category, '文具');
    // A tick books it as it stands; read the other way, as spending, at
    // the same place, and back again.
    final place = found.entries.indexOf(odd);
    final spent = found.readOtherWay({odd.id});
    expect(spent.entries[place].type, EntryType.expense);
    expect(spent.doubtful[odd.id]!.other!.type, EntryType.income);
    expect(spent.readOtherWay({odd.id}).entries[place].type, EntryType.income);
    expect(found.readOtherWay(const {}), same(found));
    // Kept alone, the new spending category comes with it.
    final only = spent.only({place});
    expect(only.entries.single.type, EntryType.expense);
    expect(only.doubtful.keys, [odd.id]);
    expect([for (final c in only.categories) c.name], contains('文具'));
    // Read plain, nothing is left for the person.
    expect(_csv(book, text, signs: SpendingSigns.plain).doubtful, isEmpty);
  });

  test('a line the book holds is left out once for each it holds; one '
      'with an id the book or the file has is left out', () {
    // A line whose 編號 the book holds is that entry, no other line's
    // (review 105, rule 1).
    final book = FakeBook(
      entries: [
        _spent('e1', 120, note: '午餐'),
        _spent('e2', 10),
      ],
    );
    final found = _csv(
      book,
      '日期,類型,金額,帳戶,分類,備註,編號\n'
      '2026-10-03,支出,120,現金,飲食日常,午餐,\n'
      '2026-10-03,支出,120,現金,飲食日常,午餐,\n'
      '2026-10-03,支出,10,現金,飲食日常,,e2\n'
      '2026-10-03,支出,10,現金,飲食日常,,x\n'
      '2026-10-03,支出,10,現金,飲食日常,,x\n'
      '2026-10-03,支出,10,現金,飲食日常,,gone\n',
    );
    expect(found.entries, hasLength(3));
    expect(found.skipped, 3);
    expect(
      found.problems.first,
      ImportLineWords.skipped(2, ImportLineWords.inBook),
    );
  });

  test('a line at another shop is not the book\'s purchase of the same day, '
      'amount and account; at the same shop, or where either names none, '
      'it is', () {
    final book = FakeBook(entries: [_spent('held', 100, shop: '全家')]);
    const head = '日期,類型,金額,帳戶,分類,商家\n';
    // Another shop: a purchase of its own, booked.
    final other = _csv(book, '${head}2026-10-03,支出,100,現金,飲食日常,7-ELEVEN\n');
    expect(other.skipped, 0);
    expect(other.entries.single.merchant, '7-ELEVEN');
    // The same shop: in the book.
    final same = _csv(book, '${head}2026-10-03,支出,100,現金,飲食日常,全家\n');
    expect(same.entries, isEmpty);
    expect(same.skipped, 1);
    // A file of no 商家 column, as one written before shops were: in the
    // book, as it always was.
    final old = _csv(book, '日期,類型,金額,帳戶,分類\n2026-10-03,支出,100,現金,飲食日常\n');
    expect(old.entries, isEmpty);
    expect(old.skipped, 1);
    // A book entry of no shop is the line's at any shop.
    final plain = FakeBook(entries: [_spent('held', 100)]);
    final named = _csv(plain, '${head}2026-10-03,支出,100,現金,飲食日常,全家\n');
    expect(named.entries, isEmpty);
    expect(named.skipped, 1);
  });

  test('the app\'s own file read back into the book it came from is all '
      'in the book, whatever its words start with; read elsewhere, they '
      'are what the file shows, made plain', () {
    final words = [
      '=HYPERLINK("http://x","y")',
      '@SUM(1+1)',
      '-1+2',
      '\t=1+1',
      ' =1+1',
      '\u200b=1+1',
      '午餐\u200b ',
      '\u202e全家',
    ];
    final book = FakeBook(
      entries: [
        for (final (i, w) in words.indexed)
          _spent('e$i', 100 + i, note: w, shop: w),
      ],
    );
    final text = toCsv(book.account, book.entries);
    final again = _csv(book, text);
    expect(again.entries, isEmpty);
    expect(again.skipped, words.length);
    // Found by their words too, not only by 編號: the file with that
    // column taken out, as a spreadsheet may leave it.
    final rows = readCsv(text);
    final idAt = rows.first.indexOf(ExchangeColumn.id.name);
    final noIds = writeCsv([
      for (final row in rows) [...row.take(idAt), ...row.skip(idAt + 1)],
    ]);
    final byWords = _csv(book, noIds);
    expect(byWords.entries, isEmpty);
    expect(byWords.skipped, words.length);
    // Into a book without them: what cannot be seen and the spaces around
    // the words are not brought in; the guard is taken off.
    final fresh = _csv(FakeBook(), text);
    expect(
      [for (final e in fresh.entries) e.note],
      [
        '=HYPERLINK("http://x","y")',
        '@SUM(1+1)',
        '-1+2',
        '=1+1',
        '=1+1',
        '=1+1',
        '午餐',
        '全家',
      ],
    );
  });

  test('a 編號 not of an id\'s shape is not kept as the entry\'s id: a new '
      'one is given, and a refund naming it still finds its purchase', () {
    final long = 'x' * 5000;
    final found = _csv(
      FakeBook(),
      '日期,類型,金額,帳戶,分類,商家,編號,退款對象\n'
      '2026-10-03,支出,100,現金,飲食日常,全家,$long,\n'
      '2026-10-04,支出,50,現金,飲食日常,全家,a:b/../z,\n'
      '2026-10-05,退款,40,現金,,全家,ok_1,a:b/../z\n'
      '2026-10-05,支出,7,現金,飲食日常,全家,0190abcd-0000-7000-8000-000000000001,\n',
    );
    expect(found.problems, isEmpty);
    final ids = [for (final e in found.entries) e.id];
    expect(ids[0], isNot(long));
    expect(ids[1], isNot('a:b/../z'));
    expect(ids.every((id) => !id.contains(':') && id.length <= 64), isTrue);
    // Of an id's shape: kept as written.
    expect(ids.sublist(2), ['ok_1', '0190abcd-0000-7000-8000-000000000001']);
    expect(found.entries[2].refundOf, ids[1]);
  });

  test('of two lines at two shops, each is the book\'s entry at its own '
      'shop, whatever order the file and the book have them in', () {
    for (final (first, second) in [('全家', '7-ELEVEN'), ('7-ELEVEN', '全家')]) {
      final book = FakeBook(
        entries: [
          _spent('a', 100, shop: first),
          _spent('b', 100, shop: second),
          _spent('c', 100, shop: '全家'),
        ],
      );
      // Two of 全家 and one of 7-ELEVEN in the book; the file has one of
      // each and one of 萊爾富: only 萊爾富's is new.
      final found = _csv(
        book,
        '日期,類型,金額,帳戶,分類,商家\n'
        '2026-10-03,支出,100,現金,飲食日常,7-ELEVEN\n'
        '2026-10-03,支出,100,現金,飲食日常,全家\n'
        '2026-10-03,支出,100,現金,飲食日常,萊爾富\n',
      );
      expect(
        [for (final e in found.entries) e.merchant],
        ['萊爾富'],
        reason: '$first first',
      );
      expect(found.skipped, 2);
    }
  });

  test('accounts and categories the book lacks are added, their kind told '
      'by name; only those used are kept', () {
    final book = FakeBook(trashed: {'gone'});
    final found = _csv(
      book,
      '日期,類型,金額,帳戶,分類,轉入帳戶,群組\n'
      '2026-10-03,支出,120,玉山信用卡,咖啡,,\n'
      '2026-10-03,收入,9,零錢包,紅利,,\n'
      '2026-10-03,支出,9,現金,紅利,,\n'
      '2026-10-03,支出,9,,,,g\n'
      '2026-10-03,轉帳,9,現金,,悠遊卡,\n',
    );
    expect(
      [for (final a in found.accounts) (a.name, a.kind)],
      [
        ('玉山信用卡', AccountKind.card),
        ('零錢包', AccountKind.cash),
        ('悠遊卡', AccountKind.wallet),
      ],
    );
    expect(
      [for (final c in found.categories) (c.name, c.income)],
      [('咖啡', false), ('紅利', true)],
    );
    expect(found.entries[2].category, feeCategory);
    expect(found.entries[3].group, 'g');
    final only = found.only({0});
    expect(only.accounts.single.name, '玉山信用卡');
    expect(only.categories.single.name, '咖啡');
  });

  test('transfers and trades are checked as typed in', () {
    final book = FakeBook(
      rates: {'USD': (32.0, FoundOn.todayEarlierTooOld)},
      recurring: {'r1'},
    );
    final found = _csv(
      book,
      '日期,類型,金額,帳戶,轉入帳戶,手續費,代號,股數,稅,台幣金額,定期\n'
      '2026-10-03,轉帳,100,現金,,,,,,,\n'
      '2026-10-03,轉帳,100,國泰卡,現金,,,,,,\n'
      '2026-10-03,轉帳,100,現金,國泰卡,5,,,,,\n'
      '2026-10-03,轉帳,100,美元,現金,5,,,,,\n'
      '2026-10-03,轉帳,1000,現金,房貸,15,,,,,r1\n'
      '2026-10-03,買進,1000,國泰卡,,,2330,1,,,\n'
      '2026-10-03,買進,1000,證券,,,,1,,,\n'
      '2026-10-03,買進,1000,證券,,,2330,,,,\n'
      '2026-10-04,買進,1000,證券,,1,2330,10,,,\n'
      '2026-10-05,賣出,500,證券,,1,2330,20,1,,\n'
      '2026-10-05,股息,50,證券,,,2330,,,,\n'
      '2026-10-05,減資,50,證券,,,2330,1,,,\n'
      '2026-10-02,支出,10,美元,,,,,,,\n'
      '2026-10-02,支出,10,現金,,,,,,abc,\n',
    );
    expect(found.problems, [
      ImportLineWords.skipped(2, ImportLineWords.transferInto),
      // The book's rules, in its words (review 101, R101-3).
      ImportLineWords.skipped(3, 'issue:CardTransferOut'),
      ImportLineWords.skipped(4, 'issue:CardPaymentFee'),
      ImportLineWords.skipped(5, 'issue:ForeignTransferFee'),
      ImportLineWords.skipped(7, ImportLineWords.cardTrade),
      ImportLineWords.skipped(8, ImportLineWords.code),
      ImportLineWords.skipped(9, ImportLineWords.shares),
      // In the file's order (review 105).
      ImportLineWords.skipped(11, ImportLineWords.short('2330')),
      contains('台幣金額'),
    ]);
    final loan = found.entries.firstWhere((e) => e.to == 'loan');
    expect(loan.feeAs, '利息');
    expect(loan.recurring, 'r1');
    expect(found.categories.map((c) => c.name), contains('利息'));
    // Kept through a choice of lines: only() counts the fee's category
    // as result() does (review 91, R91-3).
    final onlyLoan = found.only({found.entries.indexOf(loan)});
    expect(onlyLoan.categories.map((c) => c.name), contains('利息'));
    // Every line kept: the very categories result() gave.
    expect(
      [
        for (final c in found.only({
          for (var i = 0; i < found.entries.length; i++) i,
        }).categories)
          c.name,
      ],
      [for (final c in found.categories) c.name],
    );
    final dollars = found.entries.firstWhere((e) => e.account == 'usd');
    expect(found.estimated[dollars.id], FoundOn.todayEarlierTooOld);
  });

  test('a refund names the spending it takes back, in the book or the '
      'file, up to what is left', () {
    final book = FakeBook(entries: [_spent('s1', 100, shop: '全聯')]);
    final found = _csv(
      book,
      '日期,類型,金額,帳戶,退款對象,編號\n'
      '2026-10-04,退款,60,現金,s1,\n'
      '2026-10-04,退款,60,現金,s1,\n'
      '2026-10-04,支出,80,現金,,f1\n'
      '2026-10-05,退款,30,現金,f1,\n'
      '2026-10-05,退款,30,現金,nope,\n'
      '2026-10-05,奇怪,30,現金,,\n',
    );
    // A 退款對象 not found (nope) is left out, not taken back from the
    // latest purchase (review 100, R100-3).
    expect(found.entries.where((e) => e.isRefund), hasLength(2));
    expect(found.problems, hasLength(3));
    expect(found.problems[1], contains('nope'));
    expect(found.problems.last, contains('奇怪'));
  });

  test('a book\'s entries written out read back as they were', () {
    final accounts = FakeBook().accounts;
    Account of(String id) => accounts.firstWhere((a) => a.id == id);
    final entries = [
      _spent('a', 120, shop: '全聯', note: '午餐'),
      Entry(
        id: 'b',
        date: DateTime.utc(2026, 10, 4),
        type: EntryType.transfer,
        amount: 1000,
        account: 'cash',
        to: 'usd',
        received: 3000,
      ),
      Entry(
        id: 'c',
        date: DateTime.utc(2026, 10, 4),
        type: EntryType.sell,
        amount: 1000,
        account: 'broker',
        holding: '2330',
        shares: 1,
        fee: 1,
        tax: 3,
        average: true,
      ),
    ];
    final text = toCsv(of, entries);
    expect(text, contains('USD 30.00'));
    final back = _csv(FakeBook(accounts: accounts), text);
    expect([for (final e in back.entries) e.id], ['a', 'b']);
    expect(back.problems.single, contains('2330'));
  });

  test('a long file is read apart, a slice at a time, as at once', () async {
    final rows = [
      '日期,類型,金額,帳戶',
      for (var i = 0; i < 6000; i++) '2026-10-0${1 + i % 9},支出,${i + 1},現金',
    ].join('\n');
    expect(rows.length, greaterThan(readApartFrom));
    var apart = 0;
    final found = await importCsvApart(
      FakeBook(),
      rows,
      fallback: 'cash',
      due: () => true,
      apart: (text) async {
        apart++;
        return readCsvText(text);
      },
    );
    expect(apart, 1);
    expect(found.entries, hasLength(_csv(FakeBook(), rows).entries.length));
    final open = await importCsvApart(
      FakeBook(),
      '日期,金額\n2026-10-01,"5\n',
      fallback: 'cash',
      due: () => true,
      apart: (text) async => readCsvText(text),
    );
    expect(open.skipped, 1);
  });

  test('invoices are spending at the shop on the account chosen, the shop\'s '
      'usual one if open, those held or refused left out', () {
    final book = FakeBook(entries: [_spent('x', 9, shop: '乙店')]);
    const text =
        'M|手機條碼|/ABC123|20261003|12345678|甲店|AB00000001|268|開立\n'
        'D|AB00000001|1|鮮奶\n'
        'M|手機條碼|/ABC123|20261003|12345678|乙店|AB00000002|120|開立\n'
        'M|手機條碼|/ABC123|20261003|12345678|丙店|AB00000003|0|開立\n'
        'M|手機條碼|/ABC123|20261003|12345678|丁店|AB00000004|50|作廢\n';
    final found = importInvoices(book, text, account: 'card');
    expect(
      [for (final e in found.entries) (e.merchant, e.account)],
      [('甲店', 'card'), ('乙店', 'cash')],
    );
    expect(found.entries.first.note, contains('鮮奶'));
    expect(found.skipped, 2);
    final again = FakeBook(entries: found.entries);
    expect(
      again.holdsInvoice(
        DateTime.utc(2026, 10, 3),
        'AB00000001',
        shop: '甲店',
        amount: 268,
      ),
      isTrue,
    );
    expect(importInvoices(again, text, account: 'card').entries, isEmpty);
    expect(importInvoices(book, text, account: 'usd').problems, [
      invoiceForeignAccountWords,
    ]);
    expect(importInvoices(book, 'nonsense', account: 'card').entries, isEmpty);
  });

  test('text with no invoice line says it is no e-invoice file and how many '
      'lines it has', () {
    final found = importInvoices(
      FakeBook(),
      '這不是發票 hello,world\n\n123\n',
      account: 'card',
    );
    expect(found.entries, isEmpty);
    expect(found.skipped, 2);
    expect(found.problems, [invoiceNothingReadWords(2)]);
    expect(importInvoices(FakeBook(), '', account: 'card').problems, isEmpty);
  });

  test('a long e-invoice file is read apart and matched a slice at a time, '
      'to what reading it at once finds', () async {
    final lines = StringBuffer();
    for (var i = 0; lines.length < readApartFrom; i++) {
      final number = 'AB${i.toString().padLeft(8, '0')}';
      lines
        ..writeln('M|手機條碼|/ABC123|20261003|12345678|店$i|$number|${i + 1}|開立')
        ..writeln('D|$number|1|品項$i');
    }
    final text = lines.toString();
    var apart = 0;
    var slices = 0;
    final found = await importInvoicesApart(
      FakeBook(),
      text,
      account: 'card',
      apart: (read) async {
        apart++;
        return readInvoiceText(read);
      },
      due: () {
        slices++;
        return slices.isEven;
      },
    );
    expect(apart, 1);
    final once = importInvoices(FakeBook(), text, account: 'card');
    expect(found.entries, hasLength(once.entries.length));
    expect(
      [for (final e in found.entries) (e.merchant, e.amount)],
      [for (final e in once.entries) (e.merchant, e.amount)],
    );
    // A step an invoice at least: the screen can be drawn between them.
    expect(slices, greaterThan(once.entries.length));
    // A short one is read here, not sent apart.
    final short = await importInvoicesApart(
      FakeBook(),
      'M|手機條碼|x|2026/10/03|x|全聯|AB12345678|268|開立\n',
      account: 'card',
      apart: (read) => throw StateError('sent apart'),
      due: () => false,
    );
    expect(short.entries, hasLength(1));
  });

  test('an amount is read in its currency, empty as none, or why not', () {
    final book = FakeBook();
    String cell(ExchangeColumn c) => switch (c) {
      ExchangeColumn.fee => '12',
      ExchangeColumn.tax => 'x',
      _ => '',
    };
    expect(readCellAmount(book, cell, ExchangeColumn.fee), (12, null));
    expect(readCellAmount(book, cell, ExchangeColumn.home), (null, null));
    final (none, why) = readCellAmount(book, cell, ExchangeColumn.tax);
    expect(none, isNull);
    expect(why, unreadableColumnWords('稅', 'amount:notANumber'));
  });

  test('review 79 #1: a slow frame does not eat the next slice', () {
    var time = Duration.zero;
    final due = sliceDueOn(() => time);
    // Steps of 1 ms until a slice is spent, then a 12 ms frame drawn.
    int stepsToSlice() {
      var steps = 0;
      do {
        time += const Duration(milliseconds: 1);
        steps++;
      } while (!due());
      time += const Duration(milliseconds: 12);
      return steps;
    }

    // A whole slice of steps each time, not one step and a yield, as
    // when the frame counted against the slice after it.
    final slices = [for (var i = 0; i < 4; i++) stepsToSlice()];
    expect(slices, everyElement(greaterThan(workSlice.inMilliseconds)));
  });
}
