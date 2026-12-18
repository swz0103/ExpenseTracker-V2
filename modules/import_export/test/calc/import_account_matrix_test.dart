import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';

// Review 121: every way a file may name its accounts, read into every
// kind of book, of every kind of account of one name; review 123 adds a
// book whose accounts were renamed before a month's export is read, and
// one holding a line of a foreign account in its NT\$ namesake. Each line's money
// lands in the account it was written from, in its currency, once; a
// line not booked is said why; every question can be answered.

/// How the file names its accounts.
enum _Format {
  /// The app's own: 帳戶編號 and 轉入帳戶編號.
  app,

  /// An earlier version's: names alone.
  names,

  /// The app's, a line of each name written by hand after it.
  mixed,
}

/// The book read into.
enum _Book {
  /// None of the accounts.
  empty,

  /// Accounts of the same names and currencies, by other ids (another
  /// phone's, the person's own).
  sameNames,

  /// The file read into an empty book, then read again.
  again,

  /// The file read into an empty book; then more written, the book
  /// exported again and read again.
  later,

  /// The file read into an empty book; its accounts renamed in the book;
  /// then only what was written since exported and read (review 123,
  /// R123-1).
  renamed,

  /// As [sameNames], the first line of each foreign account booked in
  /// the NT\$ account of its name, as an earlier version did; the file,
  /// with what was written since, read (review 123, R123-2).
  misbooked,
}

/// What [_Book.renamed] calls an account [name] once renamed.
String _renamedOf(String name) => '$name改';

/// The accounts of the book written from.
enum _Data {
  /// Two NT\$ 現金, and a transfer between them.
  twins,

  /// A NT\$ and a US\$ 國泰.
  currencies,

  /// A NT\$ and a US\$ 國泰 and a 現金, transfers into the US\$ one.
  transfers,

  /// Two NT\$ 現金, one archived.
  archived,
}

Entry _spent(String id, int amount, String account, {int day = 3}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: EntryType.expense,
  amount: amount,
  account: account,
  category: '飲食日常',
);

Entry _moved(
  String id,
  int amount,
  String from,
  String to, {
  int? received,
  int day = 3,
}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: EntryType.transfer,
  amount: amount,
  account: from,
  to: to,
  received: received,
);

typedef _Source = ({
  List<Account> accounts,
  List<Entry> entries,
  List<Entry> later,
});

_Source _source(_Data data) => switch (data) {
  _Data.twins => (
    accounts: [
      Account('w1', '現金', AccountKind.cash, 0),
      Account('w2', '現金', AccountKind.cash, 0),
    ],
    entries: [
      _spent('f1', 300, 'w1'),
      _spent('f2', 500, 'w2'),
      _moved('f3', 70, 'w2', 'w1'),
    ],
    later: [
      _spent('f4', 40, 'w2', day: 7),
      _spent('f5', 60, 'w1', day: 7),
      _moved('f6', 20, 'w1', 'w2', day: 7),
    ],
  ),
  _Data.currencies => (
    accounts: [
      Account('a1', '國泰', AccountKind.bank, 0),
      Account('a2', '國泰', AccountKind.bank, 0, currency: 'USD'),
    ],
    entries: [_spent('e1', 300, 'a1'), _spent('e2', 1250, 'a2')],
    later: [_spent('e3', 100, 'a2', day: 7), _spent('e4', 200, 'a1', day: 7)],
  ),
  _Data.transfers => (
    accounts: [
      Account('k1', '國泰', AccountKind.bank, 0),
      Account('k2', '國泰', AccountKind.bank, 0, currency: 'USD'),
      Account('k3', '現金', AccountKind.cash, 0),
    ],
    entries: [
      _spent('g1', 300, 'k1'),
      _moved('g2', 3200, 'k1', 'k2', received: 1000),
      _spent('g3', 500, 'k2'),
      _moved('g4', 200, 'k3', 'k1'),
    ],
    later: [
      _moved('g5', 640, 'k3', 'k2', received: 200, day: 7),
      _spent('g6', 50, 'k2', day: 7),
    ],
  ),
  _Data.archived => (
    accounts: [
      Account('x1', '現金', AccountKind.cash, 0, archived: true),
      Account('x2', '現金', AccountKind.cash, 0),
    ],
    entries: [_spent('h1', 100, 'x1', day: 1), _spent('h2', 200, 'x2')],
    later: [_spent('h3', 300, 'x2', day: 7)],
  ),
};

final _rates = {'USD': (32.0, FoundOn.theDay)};

/// The first line of each foreign account of [source], booked in the
/// NT\$ account of its name of the book [_target] makes.
List<Entry> _misbooked(_Source source) => [
  for (final a in source.accounts)
    if (a.currency != homeCode)
      if (source.accounts.where((h) => h.name == a.name && !h.foreign)
          case Iterable(:final first))
        if (source.entries.where((e) => e.account == a.id && e.to == null)
            case Iterable(first: final e))
          Entry(
            id: e.id,
            date: e.date,
            type: e.type,
            amount: e.amount,
            account: 't_${first.id}',
            category: e.category,
          ),
];

FakeBook _target(_Book kind, _Source source) => FakeBook(
  accounts: [
    Account('other', '錢包', AccountKind.cash, 0),
    if (kind == _Book.sameNames || kind == _Book.misbooked)
      for (final a in source.accounts)
        Account(
          't_${a.id}',
          a.name,
          a.kind,
          0,
          currency: a.currency,
          archived: a.archived,
        ),
  ],
  entries: [if (kind == _Book.misbooked) ..._misbooked(source)],
  rates: _rates,
);

/// The file of [entries] of [source], as [format] writes it.
String _file(_Format format, _Source source, List<Entry> entries) {
  final book = FakeBook(accounts: source.accounts, rates: _rates);
  final text = toCsv(book.account, entries);
  final lines = [
    for (final l in text.split('\r\n'))
      if (l.isNotEmpty) l,
  ];
  return switch (format) {
    _Format.app => text,
    // Without the last two columns, 帳戶編號 and 轉入帳戶編號.
    _Format.names => [
      for (final l in lines) (l.split(',')..length -= 2).join(','),
    ].join('\n'),
    _Format.mixed => [
      ...lines,
      for (final (name, currency) in _named(source))
        '2026-10-06,支出,${currency == homeCode ? '999' : '$currency 9.99'},'
            '$name,飲食日常',
    ].join('\n'),
  };
}

/// Each name and currency of [source]'s accounts, once.
Set<(String, String)> _named(_Source source) => {
  for (final a in source.accounts) (a.name, a.currency),
};

/// Whether [source] has two accounts of one name and currency.
bool _twinned(_Source source) => _named(source).length < source.accounts.length;

/// [text] read into [book] and the questions answered by [answer],
/// read again until none is left: the reading at last, and how many
/// reads it took.
(Import, int) _settled(
  FakeBook book,
  String text,
  String Function(AccountQuestion q) answer,
) {
  final chosen = <AccountKey, String>{};
  for (var reads = 1; reads <= 5; reads++) {
    final found = importCsv(book, text, fallback: 'other', accounts: chosen);
    if (found.asking.isEmpty) return (found, reads);
    for (final q in found.asking) {
      chosen[q.key] = answer(q);
    }
  }
  fail('still asking after five reads');
}

int _lines(String text) =>
    text.split(RegExp(r'\r?\n')).where((l) => l.isNotEmpty).length - 1;

void main() {
  for (final format in _Format.values) {
    for (final kind in _Book.values) {
      for (final data in _Data.values) {
        test('${format.name} × ${kind.name} × ${data.name}', () {
          _run(format, kind, data);
        });
      }
    }
  }
}

void _run(_Format format, _Book kind, _Data data) {
  final source = _source(data);
  final byId = {for (final a in source.accounts) a.id: a};
  final book = _target(kind, source);
  final seeded = {for (final e in book.entries) e.id};
  final sameNames = kind == _Book.sameNames || kind == _Book.misbooked;
  // Which account of the book each of the file's is: of another phone's
  // accounts of the name, the one made for it; once read, where it went.
  final truth = <String, String>{
    if (sameNames)
      for (final a in source.accounts) a.id: 't_${a.id}',
  };
  String answer(AccountQuestion q) {
    final id = q.key.fileId;
    if (id != null) {
      // Of the book's account of the id, renamed or archived since: it.
      final right = truth[id] ?? (q.among.any((a) => a.id == id) ? id : null);
      return q.among.any((a) => a.id == right) ? right! : addAccountAnswer;
    }
    // A name alone: the file cannot tell which; the first offered.
    return q.among.isEmpty ? addAccountAnswer : q.among.first.id;
  }

  final reads = <(String, Import)>[];
  void read(String text) {
    final (found, _) = _settled(book, text, answer);
    // Nothing left out unsaid: each line booked or said why.
    expect(found.entries.length + found.skipped, _lines(text));
    expect(found.problems, hasLength(found.skipped));
    book.accounts.addAll(found.accounts);
    book.entries.addAll(found.entries);
    reads.add((text, found));
    // What each account of the file was found to be, for the next read.
    for (final e in found.entries) {
      if (byId.containsKey(e.account)) continue;
      final from = source.entries
          .followedBy(source.later)
          .where((s) => s.id == e.id)
          .firstOrNull;
      if (from == null) continue;
      truth.putIfAbsent(from.account, () => e.account);
      if ((from.to, e.to) case (final s?, final t?)) {
        truth.putIfAbsent(s, () => t);
      }
    }
  }

  // Read later: first only what the first account had then, the others
  // with no entry yet (review 121, R121-1).
  final written = [
    for (final s in source.entries)
      if (kind != _Book.later ||
          s.account == source.accounts.first.id && s.to == null)
        s,
    if (kind == _Book.misbooked) ...source.later,
  ];
  final first = _file(format, source, written);
  read(first);
  if (kind == _Book.again) {
    read(first);
    final (_, again) = reads.last;
    // Read again: nothing added, nothing asked.
    expect(
      again.entries.where((e) => written.any((s) => s.id == e.id)),
      isEmpty,
    );
    expect(again.accounts, isEmpty);
  }
  if (kind == _Book.renamed) {
    for (final (i, a) in book.accounts.indexed) {
      if (a.id == 'other') continue;
      book.accounts[i] = Account(
        a.id,
        _renamedOf(a.name),
        a.kind,
        a.opening,
        currency: a.currency,
        archived: a.archived,
      );
    }
    // A month's export: only what was written since (R123-1); each line
    // of either read checked below.
    read(_file(format, source, source.later));
    written.addAll(source.later);
  }
  if (kind == _Book.later) {
    written
      ..clear()
      ..addAll([...source.entries, ...source.later]);
    read(_file(format, source, written));
  }

  // No entry twice.
  final ids = [for (final e in book.entries) e.id];
  expect(ids.toSet(), hasLength(ids.length));

  // Each entry of the source: in the book in an account of its name and
  // currency, of its amount; or said why not.
  final into = <String, String>{};
  final problems = [for (final (_, f) in reads) ...f.problems];
  for (final s in written) {
    if (seeded.contains(s.id)) continue;
    final e = book.entries.where((e) => e.id == s.id).firstOrNull;
    if (e == null) {
      // Only of a file of names alone, which cannot tell two accounts of
      // one name apart: their transfer, or a line of another currency
      // than the one account of its name the book has, said left out.
      expect(format, _Format.names, reason: '${s.id} lost');
      final name = byId[s.account]!.name;
      // The last read that has the line ([_Book.renamed]'s second has
      // only what was written since).
      final (text, last) = reads.lastWhere((r) => r.$1.contains(s.id));
      final line =
          text.split(RegExp(r'\r?\n')).indexWhere((l) => l.contains(s.id)) + 1;
      expect(
        last.problems,
        contains(
          allOf(
            startsWith(ImportLineWords.skipped(line, '')),
            anyOf(
              endsWith(importSameAccountWords(name)),
              contains('帳戶「$name」是'),
              contains('帳戶「${byId[s.to]?.name}」是'),
            ),
          ),
        ),
        reason: '${s.id} lost unsaid',
      );
      continue;
    }
    void same(String from, String to) {
      expect(book.holdsAccount(to), isTrue, reason: '${s.id} in $to');
      final (a, b) = (byId[from]!, book.account(to));
      final name = kind == _Book.renamed && b.name == _renamedOf(a.name)
          ? a.name
          : b.name;
      expect((name, b.currency), (a.name, a.currency), reason: s.id);
      // A file of names alone cannot tell a renamed account its own.
      if (format == _Format.names && kind == _Book.renamed) return;
      expect(into.putIfAbsent(from, () => to), to, reason: '$from split');
    }

    same(s.account, e.account);
    if (s.to case final to?) same(to, e.to!);
    expect((e.amount, e.type), (s.amount, s.type), reason: s.id);
    if (s.received case final received?) expect(e.received, received);
  }

  // Of a file that tells its accounts apart, each its own account of the
  // book: the one the person said, or one added.
  if (format != _Format.names || !_twinned(source)) {
    expect(into.values.toSet(), hasLength(into.length), reason: '$into');
  }
  if (format != _Format.names && sameNames) {
    expect(into, {for (final a in source.accounts) a.id: 't_${a.id}'});
  }
  if (format != _Format.names) {
    expect(problems.where((p) => !p.endsWith(ImportLineWords.inBook)), isEmpty);
  }

  // A line by hand: in an account of its name and currency.
  if (format == _Format.mixed) {
    final byHand = [
      for (final e in book.entries)
        if (e.amount == 999) e,
    ];
    final named = _named(source);
    final count = switch (kind) {
      _Book.again || _Book.later || _Book.renamed => 2,
      _ => 1,
    };
    expect(byHand.length, lessThanOrEqualTo(named.length * count));
    for (final e in byHand) {
      final a = book.account(e.account);
      final name = kind == _Book.renamed && a.name.endsWith('改')
          ? a.name.substring(0, a.name.length - 1)
          : a.name;
      expect(named, contains((name, a.currency)), reason: '$e');
    }
  }
}
