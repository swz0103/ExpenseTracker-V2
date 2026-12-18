import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/calc/import_lines.dart';

import '../support/fake_book.dart';

/// The duplicate check of rule 2 found through a per-month index of
/// [sameEntryKey] (review 155, R155-5) reads every random book and file
/// exactly as the month scan it replaced: each import's outcome is held
/// in the golden file, written by the scan (the build before the index) and
/// compared line for line. The books and files hold what the matching
/// turns on: marks of 改記支出, refunds, two identical lines for two (or
/// one) identical entries, signed and plain 支出, lines with no 類型
/// read either way and the book holding them the other way round, two
/// months, two accounts, notes.
///
/// `UPDATE_IMPORT_GOLDEN=1 flutter test test/calc/import_matching_index_test.dart`
/// writes the file again: only for a change of the matching's meaning,
/// never to make this pass.
void main() {
  final golden = File('test/calc/import_matching_index.golden.txt');
  final cases = [for (var seed = 0; seed < _seeds; seed++) _outcome(seed)];

  if (Platform.environment['UPDATE_IMPORT_GOLDEN'] == '1') {
    golden.writeAsStringSync('${cases.join('\n')}\n');
  }
  final held = golden.readAsStringSync().trimRight().split('\n');

  test('the golden holds every seed', () {
    expect(held, hasLength(_seeds));
  });
  for (var seed = 0; seed < _seeds; seed++) {
    test('random book and file ($seed) read as the month scan read it', () {
      expect(cases[seed], held[seed]);
    });
  }

  test('a month of 3,000 entries, a file of 500 lines: each key made once '
      '(at most M + 2L per month)', () {
    for (final inBook in [false, true]) {
      final book = FakeBook(
        entries: [
          for (var i = 0; i < 3000; i++)
            Entry(
              id: 'e$i',
              date: DateTime.utc(2026, 9, 1 + i % 28),
              type: EntryType.expense,
              amount: 100 + i,
              account: 'cash',
              category: '飲食日常',
            ),
        ],
      );
      final text = StringBuffer('日期,類型,金額,帳戶,分類\n');
      for (var i = 0; i < 500; i++) {
        final day = (1 + i % 28).toString().padLeft(2, '0');
        text.writeln(
          '2026-09-$day,支出,${inBook ? 100 + i : 900000 + i},現金,飲食日常',
        );
      }
      final before = sameEntryKeysMade;
      final found = importCsv(book, text.toString(), fallback: 'cash');
      final made = sameEntryKeysMade - before;
      expect(found.entries, hasLength(inBook ? 0 : 500));
      // The month scan made 1,500,500 (none in the book) and 657,132
      // (all in it) here.
      expect(made, lessThanOrEqualTo(3000 + 2 * 500), reason: 'inBook $inBook');
    }
  });

  test('a signed file of positive 支出 against marked spending, and lines '
      'with no 類型 against the book the other way round: at most M + 2L', () {
    final r = Random(7);
    final entries = [
      for (var i = 0; i < 400; i++)
        Entry(
          id: 'e$i',
          date: DateTime.utc(2026, 10, 1 + i % 14),
          type: i.isEven ? EntryType.expense : EntryType.income,
          amount: 10 + r.nextInt(40),
          account: 'cash',
          category: i.isEven ? '飲食日常' : '薪資收入',
          mark: i % 4 == 0 ? EntryMark.readAsSpending : null,
        ),
    ];
    for (final (header, line) in [
      ('日期,類型,金額,帳戶,分類', (int i) => '支出,${10 + i % 40}'),
      ('日期,類型,金額,帳戶,分類', (int i) => ',${i.isEven ? '-' : ''}${10 + i % 40}'),
    ]) {
      final text = StringBuffer('$header\n');
      for (var i = 0; i < 100; i++) {
        final day = (1 + i % 14).toString().padLeft(2, '0');
        text.writeln('2026-10-$day,${line(i)},現金,飲食日常');
      }
      for (final signs in [SpendingSigns.signed, SpendingSigns.plain]) {
        for (final reading in UntypedReading.values) {
          final before = sameEntryKeysMade;
          importCsv(
            FakeBook(entries: entries),
            text.toString(),
            fallback: 'cash',
            signs: signs,
            reading: reading,
          );
          expect(
            sameEntryKeysMade - before,
            lessThanOrEqualTo(400 + 2 * 100),
            reason: '$header $signs $reading',
          );
        }
      }
    }
  });
}

const _seeds = 1000;

const _shops = ['別家', '全聯', ''];
const _notes = ['', '午餐'];
const _amounts = [30, 80, 120];
const _accounts = [('cash', '現金'), ('card', '國泰卡')];

/// The import of seed [seed]'s random book and file, said in one line:
/// each entry made, each line left out and why, each line asked about,
/// each book entry the import marks.
String _outcome(int seed) {
  final r = Random(seed);
  T pick<T>(List<T> xs) => xs[r.nextInt(xs.length)];
  DateTime day() => r.nextInt(4) == 0
      ? DateTime.utc(2026, 9, 28 + r.nextInt(2))
      : DateTime.utc(2026, 10, 3 + r.nextInt(2));

  final entries = <Entry>[];
  for (var i = 0; i < r.nextInt(9); i++) {
    final income = r.nextInt(4) == 0;
    entries.add(
      Entry(
        id: 'b$i',
        date: day(),
        type: income ? EntryType.income : EntryType.expense,
        amount: pick(_amounts),
        account: pick(_accounts).$1,
        category: income ? '薪資收入' : '飲食日常',
        merchant: pick(_shops),
        note: pick(_notes),
        mark: !income && r.nextInt(3) == 0 ? EntryMark.readAsSpending : null,
      ),
    );
  }
  // Entries the same as another (its shop, category or mark aside), now
  // and then: one line or two may be them, and which one a line claims
  // shows in what is left for the rest.
  for (var i = 0; i < r.nextInt(4) && entries.isNotEmpty; i++) {
    final twin = pick(entries);
    entries.add(
      Entry(
        id: 'b${entries.length}',
        date: twin.date,
        type: twin.type,
        amount: twin.amount,
        account: twin.account,
        category: twin.category,
        merchant: r.nextBool() ? twin.merchant : pick(_shops),
        note: twin.note,
        mark: twin.type == EntryType.income || r.nextBool()
            ? twin.mark
            : EntryMark.readAsSpending,
      ),
    );
  }
  // Now and then a refund of a purchase, in full.
  for (var i = 0; i < r.nextInt(3); i++) {
    final spent = [
      for (final e in entries)
        if (e.type == EntryType.expense) e,
    ];
    if (spent.isEmpty) break;
    final of = pick(spent);
    entries.add(
      Entry(
        id: 'r$i${of.id}',
        date: of.date,
        type: EntryType.income,
        amount: r.nextBool() ? of.amount : of.amount ~/ 2,
        account: of.account,
        category: of.category,
        note: of.note,
        refundOf: of.id,
      ),
    );
  }

  final typed = r.nextInt(3) != 0;
  final marked = typed && r.nextBool();
  final header = [
    '日期',
    if (typed) '類型',
    '金額',
    '帳戶',
    '分類',
    '商家',
    '備註',
    if (marked) '標記',
  ].join(',');
  String date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
  String lineOf({
    required DateTime on,
    required String kind,
    required String amount,
    required String account,
    required String shop,
    required String note,
    required bool asSpending,
  }) => [
    date(on),
    if (typed) kind,
    amount,
    account,
    kind == '收入' ? '薪資收入' : '飲食日常',
    shop,
    note,
    if (marked) asSpending ? '改記支出' : '',
  ].join(',');

  final lines = <String>[];
  for (var i = 0; i < 1 + r.nextInt(8); i++) {
    // Half the lines are of the book's entries, as written or the other
    // way round; the rest anew.
    final from = entries.isNotEmpty && r.nextBool() ? pick(entries) : null;
    final other = from != null && r.nextInt(4) == 0;
    final income = from == null
        ? r.nextInt(4) == 0
        : (from.type == EntryType.income) != other;
    final amount = from?.amount ?? pick(_amounts);
    final kind = !typed || r.nextInt(6) == 0
        ? ''
        : income
        ? '收入'
        : '支出';
    final negative = kind == '' ? !income : r.nextInt(3) != 0;
    lines.add(
      lineOf(
        on: from?.date ?? day(),
        kind: kind,
        amount: '${negative ? '-' : ''}$amount',
        account: from == null
            ? pick(_accounts).$2
            : _accounts.firstWhere((a) => a.$1 == from.account).$2,
        shop: from?.merchant ?? pick(_shops),
        note: from?.note ?? pick(_notes),
        asSpending:
            kind == '支出' &&
            (from?.mark == EntryMark.readAsSpending || r.nextInt(4) == 0),
      ),
    );
    // Two identical lines, now and then.
    if (r.nextInt(5) == 0) lines.add(lines.last);
  }
  if (r.nextBool()) lines.shuffle(r);
  final text = '$header\n${lines.join('\n')}\n';
  final signs = pick([SpendingSigns.signed, SpendingSigns.plain, null]);
  final reading = pick([null, ...UntypedReading.values]);

  final found = importCsv(
    FakeBook(entries: entries),
    text,
    fallback: 'cash',
    signs: signs,
    reading: reading,
  );
  String said(Entry e) =>
      '${e.id}:${e.type.name}:${e.amount}:${e.account}:'
      '${e.date.month}-${e.date.day}:${e.refundOf ?? ''}:'
      '${e.mark?.name ?? ''}';
  return [
    'seed $seed',
    'made ${found.entries.map(said).join(' ')}',
    'left ${found.problems.join(' / ')}',
    'asked ${[for (final MapEntry(:key, :value) in found.doubtful.entries) '$key=${value.reason}'].join(' ')}',
    'held ${[for (final MapEntry(:key, :value) in found.held.entries) '$key=${value.id}'].join(' ')}',
    'marking ${found.marking.map((e) => e.id).join(' ')}',
    'skipped ${found.skipped}',
  ].join(' | ').replaceAll('\n', ' ');
}
