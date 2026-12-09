// Review 57: random small books, the app's figures cross-checked against
// the kernel's and against themselves. Fixed seeds; about 7 s, tagged
// `fuzz` so a quick loop may leave it out (`--exclude-tags fuzz`); CI
// runs it with the rest.
@Tags(['fuzz'])
library;

import 'dart:math';

import 'package:core/foundation_values.dart';
import 'package:core/fx/dated_figures.dart';
import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:ledger_reports/calc/report.dart';
import 'package:ledger_reports/calc/report_period.dart';
import 'package:expense_tracker/src/app/ledger_reports.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';

import '../../../core/ledger/journal/posted_book.dart';

final today = DateTime.utc(2026, 11, 25);
final monthEnds = [
  DateTime.utc(2026, 10, 31),
  DateTime.utc(2026, 9, 30),
  DateTime.utc(2026, 8, 31),
];

Entry copy(
  Entry e, {
  int? amount,
  int? home,
  int? received,
  int? fee,
  DateTime? date,
  String? category,
}) => Entry(
  id: e.id,
  date: date ?? e.date,
  type: e.type,
  amount: amount ?? e.amount,
  account: e.account,
  category: category ?? e.category,
  note: e.note,
  to: e.to,
  holding: e.holding,
  shares: e.shares,
  recurring: e.recurring,
  merchant: e.merchant,
  tags: e.tags,
  parts: e.parts,
  fee: fee ?? e.fee,
  tax: e.tax,
  refundOf: e.refundOf,
  installments: e.installments,
  average: e.average,
  split: e.split,
  home: home ?? e.home,
  received: received ?? e.received,
  group: e.group,
  dayTrade: e.dayTrade,
  mark: e.mark,
);

/// How many purchases were edited with their refund in the trash.
var refundedEdits = 0;

/// One generated step: 'add' an entry, 'edit' an entry's amount (scale
/// in percent), 'trash' (and restore at once, checked), 'drop' (trash
/// and keep in the trash), 'editRefunded' (trash a refund, then edit its
/// purchase's amount and day while the refund is in the trash: FIX-R51).
typedef Op = ({String kind, Entry? entry, String? target, int scale});

const accounts = [
  Account('bank', '銀行', AccountKind.bank, 20000),
  Account('cash', '現金', AccountKind.cash, 500),
  Account('usd', '美元', AccountKind.bank, 10000, currency: 'USD'),
  Account('card', '信用卡', AccountKind.card, 0, closingDay: 5, dueDay: 20),
  Account('hide', '不計', AccountKind.cash, 300, inNetWorth: false),
];

final buying = <BusinessDate, double>{};
double rateOn(DateTime d) {
  final b = BusinessDate.of(d);
  double? r;
  for (final MapEntry(:key, :value) in buying.entries) {
    if (key.compareTo(b) <= 0) r = value;
  }
  return r ?? buying.values.first;
}

/// A purchase and its refund dated two days before it, as a book from
/// before review 63 #1 may hold: ids start `legacy-`.
List<Entry> legacyPair() {
  final day = today.subtract(const Duration(days: 40));
  return [
    Entry(
      id: 'legacy-buy',
      date: day,
      type: EntryType.expense,
      amount: 800,
      account: 'bank',
      category: '飲食',
    ),
    Entry(
      id: 'legacy-ref',
      date: day.subtract(const Duration(days: 2)),
      type: EntryType.income,
      amount: 300,
      account: 'bank',
      category: '飲食',
      refundOf: 'legacy-buy',
    ),
  ];
}

Ledger build(List<Op> ops) {
  final l = Ledger(
    today: today,
    accounts: accounts,
    categories: [
      Category('飲食', 'food', 0xFF5C9A83),
      Category('薪資', 'other', 0xFF5B8DB0),
      Category('手續費', 'other', 0xFFB07A8C),
    ],
    // An older book's pair, written before refunds had to follow their
    // purchase: it must still trash, restore and undo (review 65 #1).
    entries: legacyPair(),
    holdings: const [],
    budgets: const [],
    recurring: const [],
    rates: {'USD': buying.values.last},
    sellRates: {'USD': buying.values.last + 0.3},
    history: MarketHistory(
      buying: DatedFigures({'USD': buying}),
      selling: DatedFigures({
        'USD': {for (final e in buying.entries) e.key: e.value + 0.3},
      }),
    ),
  );
  for (final op in ops) {
    final c = l.entryCommands;
    switch (op.kind) {
      case 'add':
        // A refund of an entry no longer in the book is skipped.
        final e = op.entry!;
        if (e.refundOf != null && l.entries.byId(e.refundOf!) == null) {
          continue;
        }
        try {
          c.add(e);
        } catch (_) {}
      case 'edit':
        final e = l.entries.byId(op.target!);
        if (e == null) continue;
        final a = max(1, e.amount * op.scale ~/ 100);
        final h = e.home == null ? null : max(1, e.home! * op.scale ~/ 100);
        final r = e.received == null
            ? null
            : max(1, e.received! * op.scale ~/ 100);
        try {
          c.replace(copy(e, amount: a, home: h, received: r));
        } catch (_) {}
      // A day moved by [Op.scale] days, which a refund before its
      // purchase or a purchase after its refund refuses (review 63 #1).
      case 'redate':
        final e = l.entries.byId(op.target!);
        if (e == null) continue;
        try {
          c.replace(copy(e, date: e.date.add(Duration(days: op.scale))));
        } catch (_) {}
      // Spending moved between its two categories.
      case 'recategorise':
        final e = l.entries.byId(op.target!);
        if (e == null || e.type != EntryType.expense) continue;
        try {
          c.replace(copy(e, category: e.category == '飲食' ? '手續費' : '飲食'));
        } catch (_) {}
      case 'drop':
        if (l.entries.byId(op.target!) == null) continue;
        c.remove(op.target!);
      case 'editRefunded':
        final refund = l.entries.byId(op.target!);
        final of = refund?.refundOf;
        final p = of == null ? null : l.entries.byId(of);
        if (refund == null || p == null) continue;
        c.remove(refund.id);
        final a = max(1, p.amount * op.scale ~/ 100);
        final h = p.home == null ? null : max(1, p.home! * op.scale ~/ 100);
        try {
          c.replace(
            copy(
              p,
              amount: a,
              home: h,
              date: p.date.add(Duration(days: op.scale % 7 - 3)),
            ),
          );
          refundedEdits++;
        } catch (_) {}
    }
  }
  return l;
}

List<Op> generate(Random r) {
  buying.clear();
  for (var m = 5; m <= 11; m++) {
    buying[BusinessDate(2026, m, 1)] = 29.5 + r.nextInt(350) / 100;
  }
  final ops = <Op>[];
  final ids = <String>[];
  final purchases = <Entry>[];
  DateTime day() {
    // Mostly June..today, some 預定 (up to 10 days ahead).
    final n = r.nextInt(190) - 10;
    return today.subtract(Duration(days: n));
  }

  final count = 4 + r.nextInt(14);
  for (var i = 0; i < count; i++) {
    final id = 'e$i';
    final d = day();
    final k = r.nextInt(100);
    Entry? e;
    if (k < 30) {
      // Expense in NT$ (bank, cash, card, hide).
      final acc = ['bank', 'cash', 'card', 'card', 'hide'][r.nextInt(5)];
      e = Entry(
        id: id,
        date: d,
        type: EntryType.expense,
        amount: 1 + r.nextInt(3000),
        account: acc,
        category: '飲食',
      );
      purchases.add(e);
    } else if (k < 45) {
      // Expense in US$, cents, home at that day's rate.
      final cents = 1 + r.nextInt(20000);
      e = Entry(
        id: id,
        date: d,
        type: EntryType.expense,
        amount: cents,
        account: 'usd',
        category: '飲食',
        home: (cents * rateOn(d) / 100).round(),
      );
      purchases.add(e);
    } else if (k < 55) {
      final usd = r.nextBool();
      final amt = usd ? 1 + r.nextInt(300000) : 1 + r.nextInt(60000);
      e = Entry(
        id: id,
        date: d,
        type: EntryType.income,
        amount: amt,
        account: usd ? 'usd' : 'bank',
        category: '薪資',
        home: usd ? (amt * rateOn(d) / 100).round() : null,
      );
    } else if (k < 65 && purchases.isNotEmpty) {
      // Refund of an earlier purchase, part or whole, on its day or
      // after, as the rules allow (review 63 #1).
      final p = purchases[r.nextInt(purchases.length)];
      final part = max(1, p.amount * (1 + r.nextInt(100)) ~/ 100);
      final rd = p.date.add(Duration(days: r.nextInt(20)));
      e = Entry(
        id: id,
        date: rd,
        type: EntryType.income,
        amount: part,
        account: p.account,
        category: p.category,
        refundOf: p.id,
        home: p.home == null ? null : (p.home! * part / p.amount).round(),
      );
    } else if (k < 75) {
      // NT$ transfer with a fee (bank->cash, cash->bank, bank->hide).
      final pair = [
        ('bank', 'cash'),
        ('cash', 'bank'),
        ('bank', 'hide'),
      ][r.nextInt(3)];
      e = Entry(
        id: id,
        date: d,
        type: EntryType.transfer,
        amount: 1 + r.nextInt(5000),
        account: pair.$1,
        to: pair.$2,
        fee: r.nextInt(3) == 0 ? 0 : 1 + r.nextInt(30),
      );
    } else if (k < 87) {
      // Cross-currency transfer, with a fee in the from side's money.
      final toUsd = r.nextBool();
      final rate = rateOn(d);
      if (toUsd) {
        final nt = 100 + r.nextInt(30000);
        e = Entry(
          id: id,
          date: d,
          type: EntryType.transfer,
          amount: nt,
          account: 'bank',
          to: 'usd',
          received: (nt / rate * 100).round(),
          fee: r.nextBool() ? 0 : 1 + r.nextInt(50),
        );
      } else {
        final cents = 100 + r.nextInt(50000);
        e = Entry(
          id: id,
          date: d,
          type: EntryType.transfer,
          amount: cents,
          account: 'usd',
          to: 'bank',
          received: (cents * rate / 100).round(),
          fee: r.nextBool() ? 0 : 1 + r.nextInt(500), // US cents
        );
      }
    } else {
      // Card payment (statement).
      e = Entry(
        id: id,
        date: d,
        type: EntryType.transfer,
        amount: 1 + r.nextInt(4000),
        account: 'bank',
        to: 'card',
      );
    }
    ops.add((kind: 'add', entry: e, target: null, scale: 0));
    ids.add(id);
    if (r.nextInt(6) == 0) {
      ops.add((
        kind: 'edit',
        entry: null,
        target: ids[r.nextInt(ids.length)],
        scale: 10 + r.nextInt(250),
      ));
    }
    if (r.nextInt(6) == 0) {
      ops.add((
        kind: 'redate',
        entry: null,
        target: ids[r.nextInt(ids.length)],
        scale: r.nextInt(31) - 15,
      ));
    }
    if (r.nextInt(8) == 0) {
      ops.add((
        kind: 'recategorise',
        entry: null,
        target: ids[r.nextInt(ids.length)],
        scale: 0,
      ));
    }
    if (r.nextInt(10) == 0) {
      ops.add((
        kind: 'drop',
        entry: null,
        target: ids[r.nextInt(ids.length)],
        scale: 0,
      ));
    }
  }
  // Drawn after every other step, so the books of each seed are as
  // before with these steps added at their end.
  for (final op in [...ops]) {
    final e = op.entry;
    if (e?.refundOf == null || r.nextInt(3) != 0) continue;
    ops.add((
      kind: 'editRefunded',
      entry: null,
      target: e!.id,
      scale: 10 + r.nextInt(250),
    ));
  }
  return ops;
}

Map<String, int> figures(Ledger l) {
  final b = l.balanceService;
  final f = <String, int>{};
  for (final d in [today, ...monthEnds]) {
    f['nw@${d.month}/${d.day}'] = b.netWorthAt(d);
    for (final a in l.accounts.all) {
      f['bal ${a.id}@${d.month}/${d.day}'] = b.balance(a.id, until: d);
    }
  }
  for (var m = 6; m <= 12; m++) {
    f['in $m'] = l.reportService.income(2026, m);
    f['ex $m'] = l.reportService.expense(2026, m);
  }
  for (final a in l.accounts.all) {
    if (a.kind == AccountKind.card) {
      f['due ${a.id}'] = l.statementService.statementDue(a);
    }
  }
  return f;
}

Map<String, String> diff(Map<String, int> a, Map<String, int> b) => {
  for (final k in {...a.keys, ...b.keys})
    if (a[k] != b[k]) k: '${a[k]} -> ${b[k]}',
};

/// Which invariants [ops] breaks, by name, with a detail.
Future<Map<String, String>> check(List<Op> ops) async {
  final bad = <String, String>{};
  final l = build(ops);
  final posted = await post(l);
  final reader = posted.reader;
  final b = l.balanceService;
  // 1. kernel balance sheet == app net worth, today and 3 month ends.
  for (final d in [today, ...monthEnds]) {
    final sheet = reader.balanceSheet(Day.of(BusinessDate.of(d)));
    final app = b.netWorthAt(d);
    if (sheet.net != app) {
      bad['I1 ${d.month}/${d.day}'] = 'kernel ${sheet.net} app $app';
    }
    final rows =
        sheet.rows.fold(0, (s, r) => s + r.worth) + sheet.unclaimed.worth;
    if (rows != sheet.net) bad['I1rows ${d.month}/${d.day}'] = '$rows';
  }
  // 2. per-account worths sum to assets - liabilities.
  for (final d in [today, ...monthEnds]) {
    final nw = b.netWorth(d);
    final sum = l.accounts.all
        .where((a) => a.inNetWorth)
        .fold(0, (s, a) => s + b.worthOf(a, until: d));
    if (sum != nw.net || nw.saved + nw.lent - nw.owed != nw.net) {
      bad['I2 ${d.month}/${d.day}'] = 'sum $sum net ${nw.net}';
    }
    final k = reader.netWorth(Day.of(BusinessDate.of(d)));
    final ksum = k.values.values.fold(0, (s, v) => s + v);
    if (ksum != k.assets - k.liabilities) bad['I2k ${d.month}/${d.day}'] = '';
  }
  // 3. reports' month income - expense == home 本月 (reportService).
  for (var m = 6; m <= 11; m++) {
    final p = ReportPeriod(
      ReportSpan.month,
      DateTime.utc(2026, m),
      DateTime.utc(2026, m),
    );
    final rep = Report.of(p, source: LedgerReports(l), today: today);
    final home =
        l.reportService.income(2026, m) - l.reportService.expense(2026, m);
    if (rep.income - rep.expense != home) {
      bad['I3 $m'] = 'report ${rep.income - rep.expense} home $home';
    }
  }
  // Extra: the app's own full parity check (balances, months, dues).
  final par = await checkParity(
    today: figuresOf(l),
    reader: reader,
    everyDay: false,
    unposted: posted.report.unposted,
    shapes: posted.report.shapes,
  );
  if (par is OutOfParity) {
    bad['parity'] = par.differences
        .take(4)
        .map(
          (d) =>
              '${d.figure.name} ${d.subject} ${d.at} '
              'app ${d.app} posted ${d.postings}',
        )
        .join('; ');
  }
  // 6. no NEW refund is dated before its purchase, however the days were
  // moved (review 63 #1); the legacy pair seeded into every book is.
  for (final e in l.entries.all) {
    if (e.id.startsWith('legacy-')) continue;
    final of = e.refundOf == null ? null : l.entries.byId(e.refundOf!);
    if (of != null && e.date.isBefore(of.date)) {
      bad['I6 ${e.id}'] = 'refund ${e.date} before purchase ${of.date}';
    }
  }
  // 4. trash then restore each entry: every figure unchanged. No refund
  // is left without its purchase (D126, D127), so none is set apart.
  final before = figures(l);
  for (final e in [...l.entries.all]) {
    if (l.entries.byId(e.id) == null) continue;
    final gone = l.entryCommands.remove(e.id);
    if (gone == null) continue;
    if (!l.entryCommands.restore(gone)) {
      bad['I4 ${e.id}'] = 'stayed in trash';
      continue;
    }
    final d = diff(before, figures(l));
    if (d.isNotEmpty) {
      bad['I4 ${e.id}'] = d.entries.take(3).join(', ');
      break;
    }
  }
  // 5. a rebuild from the kept records (entries in place + trash).
  final again = Ledger(
    today: today,
    accounts: l.accounts.all,
    categories: l.categories.all,
    entries: l.entries.all,
    holdings: const [],
    budgets: const [],
    recurring: const [],
    trash: l.trash.all,
    rates: {'USD': buying.values.last},
    sellRates: {'USD': buying.values.last + 0.3},
    history: l.marketData.history,
  );
  final d5 = diff(figures(l), figures(again));
  if (d5.isNotEmpty) bad['I5'] = d5.entries.take(3).join(', ');
  return bad;
}

void main() {
  test('review 57, 63: 200 random books, with refunds and edits of day and '
      'category, keep every invariant', () async {
    final failures = <String>[];
    for (var seed = 57000; seed < 57200; seed++) {
      final bad = await check(generate(Random(seed)));
      for (final MapEntry(:key, :value) in bad.entries) {
        failures.add('seed $seed $key: $value');
      }
    }
    expect(failures, isEmpty);
    // The step ran, not only was drawn.
    expect(refundedEdits, greaterThan(20));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
