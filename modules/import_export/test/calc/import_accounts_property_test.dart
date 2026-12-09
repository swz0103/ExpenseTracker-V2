import 'dart:math';

import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/calc/import_file.dart';

import '../support/fake_book.dart';

/// The accounts a CSV's lines are booked in (review 125), against random
/// books and files of the app's own export: accounts of two names and
/// currencies, ids of an account's shape or not, one id of two names,
/// the book's accounts of the id renamed, archived, of another currency
/// or of another name, namesakes of another id, lines the book holds
/// (some booked before in an account of another currency), a month's
/// export, and lines by hand; every answer of every question tried.
/// Whatever is answered:
/// - an amount is booked in an account of its own currency;
/// - an account of another name than the file's only when chosen;
/// - the book's account of the id, of the name, never passed over;
/// - an account of the file is one account, and two of the file are one
///   only when each was chosen as it;
/// - every line read or said why not, and the questions end;
/// - an answer to add an account adds one, to put the lines in one this
///   import adds puts them there, as said.
/// Read again whole, after the book renames accounts: each account of
/// the file where it was booked the first time, unless asked.
void main() {
  test('one import, every answer', () {
    final broken = _Broken();
    for (var seed = 0; seed < 300; seed++) {
      final c = _generate(Random(seed));
      final entries = c.ranged ? c.late : [...c.early, ...c.late];
      if (entries.isEmpty && c.hand.isEmpty) continue;
      final text = _fileOf(c, entries);
      final book = _bookOf(c);
      _explore(book, text, broken, 'seed $seed', (found, asked) {
        _check(broken, c, book, text, found, asked, 'seed $seed');
      });
    }
    expect(broken.found, isEmpty, reason: broken.toString());
  });

  test('read again whole after the book renames accounts', () {
    final broken = _Broken();
    for (var seed = 0; seed < 300; seed++) {
      final r = Random(100000 + seed);
      final c = _generate(r, again: true);
      if (r.nextBool()) {
        c.bookAccounts.add(
          Account(
            'mine',
            _names[r.nextInt(2)],
            AccountKind.cash,
            0,
            archived: r.nextInt(4) == 0,
          ),
        );
      }
      if (c.early.isEmpty) continue;
      final book = _bookOf(c);
      final tag = 'again $seed';
      final first = _fileOf(c, c.early, hand: false);
      final chosen = <AccountKey, String>{};
      final asked = <_Asked>[];
      var found = _read(book, first, chosen);
      for (var round = 0; found.asking.isNotEmpty && round < 8; round++) {
        for (final q in found.asking) {
          final answers = _answers(q);
          chosen[q.key] = answers[r.nextInt(answers.length)];
          asked.add((q: q, answer: chosen[q.key]!));
        }
        found = _read(book, first, chosen);
      }
      if (found.asking.isNotEmpty) {
        broken.add('questions never end', tag);
        continue;
      }
      _check(broken, c, book, first, found, asked, tag);
      book.accounts.addAll(found.accounts);
      book.entries.addAll(found.entries);
      final byInner = {for (final s in c.src) s.inner: s};
      final where = <String, String>{};
      final early = {for (final e in c.early) e.id: e};
      for (final e in found.entries) {
        final s = early[e.id]!;
        where.putIfAbsent(s.account, () => e.account);
        if (s.to != null && e.to != null) where.putIfAbsent(s.to!, () => e.to!);
      }
      for (var j = 0; j < book.accounts.length; j++) {
        final a = book.accounts[j];
        if (a.id == 'other' || r.nextBool()) continue;
        book.accounts[j] = Account(
          a.id,
          '${a.name}改',
          a.kind,
          a.opening,
          currency: a.currency,
          archived: a.archived,
        );
      }
      final second = _fileOf(c, [...c.early, ...c.late], hand: false);
      final chosen2 = <AccountKey, String>{};
      final asked2 = <_Asked>[];
      var again = _read(book, second, chosen2);
      for (var round = 0; again.asking.isNotEmpty && round < 8; round++) {
        for (final q in again.asking) {
          final s = _sourceOf(c, q.key);
          final want = s == null ? null : where[s.inner];
          chosen2[q.key] = q.among.any((a) => a.id == want)
              ? want!
              : q.among.firstOrNull?.id ?? addAccountAnswer;
          asked2.add((q: q, answer: chosen2[q.key]!));
        }
        again = _read(book, second, chosen2);
      }
      if (again.asking.isNotEmpty) {
        broken.add('questions never end', tag);
        continue;
      }
      _check(broken, c, book, second, again, asked2, tag);
      final all = {
        for (final e in [...c.early, ...c.late]) e.id: e,
      };
      for (final e in again.entries) {
        final s = all[e.id]!;
        void same(String inner, String now) {
          final was = where[inner];
          if (was == null || was == now) return;
          final file = byInner[inner]!;
          if (asked2.any((a) => _isOf(a.q.key, file))) return;
          broken.add(
            'an account of the file booked elsewhere unasked',
            '$tag ${e.id} $file was $was now $now',
          );
        }

        same(s.account, e.account);
        if (s.to != null && e.to != null) same(s.to!, e.to!);
      }
    }
    expect(broken.found, isEmpty, reason: broken.toString());
  });
}

final _rates = {'USD': (32.0, FoundOn.theDay)};
const _names = ['現金', '國泰'];
const _odd = ['a:b', 'x y', '帳戶', 'cash', 'k/1', 'z.9', 'p+q'];

/// An account of the source book: its id there ([inner]), the id the
/// file gives it, its name and currency.
final class _Source {
  _Source(this.inner, this.fileId, this.name, this.currency);
  final String inner;
  String fileId;
  final String name;
  final String currency;

  @override
  String toString() => '$fileId $name $currency';
}

final class _Case {
  final src = <_Source>[];
  final early = <Entry>[];
  final late = <Entry>[];
  final bookAccounts = <Account>[];
  final bookEntries = <Entry>[];
  final hand = <String>[];

  /// The name and currency of each line by hand, by its amount.
  final handOf = <int, (String, String?)>{};
  var ranged = false;
}

typedef _Asked = ({AccountQuestion q, String answer});

String _amountText(int v, String currency) => currency == homeCode
    ? '$v'
    : '$currency ${v ~/ 100}.${(v % 100).toString().padLeft(2, '0')}';

/// A source book and its lines, and, unless read [again], a book to read
/// them into.
_Case _generate(Random r, {bool again = false}) {
  final c = _Case();
  final n = 1 + r.nextInt(4);
  for (var i = 0; i < n; i++) {
    final id = switch (r.nextInt(6)) {
      0 => '${_odd[r.nextInt(_odd.length)]}$i',
      1 => '${'L' * 70}$i',
      _ => '0190abcd-0000-7000-8000-00000000000$i',
    };
    c.src.add(
      _Source(
        'S$i',
        id,
        _names[r.nextInt(2)],
        r.nextInt(3) == 0 ? 'USD' : homeCode,
      ),
    );
  }
  // One id of two names or currencies.
  if (n >= 2 && r.nextInt(again ? 3 : 6) == 0) {
    final (a, b) = (c.src[0], c.src[1]);
    if (a.name != b.name || a.currency != b.currency) b.fileId = a.fileId;
  }
  var ids = 0;
  int amount() => 1000 + r.nextInt(90000);
  for (var j = 2 + r.nextInt(7); j > 0; j--) {
    final day = 1 + r.nextInt(14);
    final s = c.src[r.nextInt(n)];
    var t = s;
    if (n >= 2 && r.nextInt(4) == 0) {
      while (identical(t, s)) {
        t = c.src[r.nextInt(n)];
      }
    }
    final e = Entry(
      id: 'f${ids++}',
      date: DateTime.utc(2026, 10, day),
      type: identical(t, s) ? EntryType.expense : EntryType.transfer,
      amount: amount(),
      account: s.inner,
      to: identical(t, s) ? null : t.inner,
      received: identical(t, s) || s.currency == t.currency ? null : amount(),
      category: identical(t, s) ? '飲食日常' : '',
    );
    (day <= 7 ? c.early : c.late).add(e);
  }
  c.bookAccounts.add(const Account('other', '錢包', AccountKind.cash, 0));
  if (!again) _bookFor(r, c);
  if (r.nextInt(3) == 0) {
    for (var h = 1 + r.nextInt(3); h > 0; h--) {
      final name = _names[r.nextInt(2)];
      final code = r.nextInt(3) == 0 ? 'USD' : null;
      final v = 901 + c.handOf.length;
      c.handOf[v] = (name, code);
      final text = code == null ? '$v' : _amountText(v, code);
      c.hand.add('2026-10-06,支出,$text,$name,飲食日常');
    }
  }
  return c;
}

/// The book [c]'s file is read into: for each account of the file, of
/// its id (of its name or renamed, archived or not; of another currency
/// or another name), of its name only, of its name in another currency,
/// or none; a few namesakes more; some of the early lines held.
void _bookFor(Random r, _Case c) {
  final truth = <String, String>{};
  Account account(String id, String name, String currency, {bool? archived}) =>
      Account(
        id,
        name,
        AccountKind.bank,
        0,
        currency: currency,
        archived: archived ?? r.nextInt(4) == 0,
      );
  String other(String currency) => currency == homeCode ? 'USD' : homeCode;
  for (final s in c.src) {
    final k = r.nextInt(9);
    if (c.bookAccounts.any((a) => a.id == s.fileId) && k <= 4) continue;
    switch (k) {
      case 0 || 1:
        final name = k == 0 ? s.name : '${s.name}改';
        c.bookAccounts.add(account(s.fileId, name, s.currency));
        truth[s.inner] = s.fileId;
      case 2:
        c.bookAccounts.add(
          account(s.fileId, s.name, other(s.currency), archived: false),
        );
      case 3:
        c.bookAccounts.add(
          account(s.fileId, '錢包2', s.currency, archived: false),
        );
      case 4 || 5:
        c.bookAccounts.add(account('t_${s.inner}', s.name, s.currency));
        truth[s.inner] = 't_${s.inner}';
      case 6:
        c.bookAccounts.add(
          account('o_${s.inner}', s.name, other(s.currency), archived: false),
        );
    }
  }
  for (var x = r.nextInt(3); x > 0; x--) {
    c.bookAccounts.add(
      account(
        'e$x',
        _names[r.nextInt(2)],
        r.nextInt(3) == 0 ? 'USD' : homeCode,
      ),
    );
  }
  final byInner = {for (final s in c.src) s.inner: s};
  for (final e in c.early) {
    if (r.nextInt(4) != 0) continue;
    final s = byInner[e.account]!;
    var into = truth[s.inner];
    // A foreign line booked before in a NT$ account of its name.
    if (s.currency != homeCode && r.nextBool()) {
      into =
          c.bookAccounts
              .where((a) => a.name == s.name && a.currency == homeCode)
              .firstOrNull
              ?.id ??
          into;
    }
    if (into == null) continue;
    final to = e.to == null ? null : truth[e.to!];
    if (e.to != null && (to == null || to == into)) continue;
    c.bookEntries.add(
      Entry(
        id: e.id,
        date: e.date,
        type: e.type,
        amount: e.amount,
        account: into,
        to: to,
        received: e.received,
        category: e.category,
      ),
    );
  }
  c.ranged = r.nextInt(3) == 0;
}

/// The app's export of [entries] from [c]'s source book, the ids it gives
/// accounts those of [c]; and [c]'s lines by hand when [hand].
String _fileOf(_Case c, List<Entry> entries, {bool hand = true}) {
  final source = FakeBook(
    accounts: [
      for (final s in c.src)
        Account(s.inner, s.name, AccountKind.bank, 0, currency: s.currency),
    ],
    rates: _rates,
  );
  final ids = {for (final s in c.src) s.inner: s.fileId};
  final lines = toCsv(source.account, entries).split('\r\n');
  return [
    lines.first,
    for (final line in lines.skip(1))
      if (line.isNotEmpty)
        () {
          final cells = line.split(',');
          final n = cells.length;
          cells[n - 2] = ids[cells[n - 2]] ?? cells[n - 2];
          cells[n - 1] = ids[cells[n - 1]] ?? cells[n - 1];
          return cells.join(',');
        }(),
    if (hand) ...c.hand,
  ].join('\n');
}

FakeBook _bookOf(_Case c) => FakeBook(
  accounts: [...c.bookAccounts],
  entries: [...c.bookEntries],
  rates: _rates,
);

Import _read(FakeBook book, String text, Map<AccountKey, String> chosen) =>
    importCsv(book, text, fallback: 'other', accounts: chosen);

/// Every answer [q] offers: each account, to add one, and to put the
/// lines in the one this import adds when it says so.
List<String> _answers(AccountQuestion q) => [
  for (final a in q.among) a.id,
  addAccountAnswer,
  if (q.joins) joinAddedAnswer,
];

/// Whether [key] is the question of the file's account [s].
bool _isOf(AccountKey key, _Source s) =>
    key.name == s.name &&
    (key.currency ?? homeCode) == s.currency &&
    (key.fileId?.startsWith(s.fileId) ?? false);

_Source? _sourceOf(_Case c, AccountKey key) =>
    c.src.where((s) => _isOf(key, s)).firstOrNull;

/// What was found wrong, by kind, with the first cases of each.
final class _Broken {
  final found = <String, List<String>>{};
  void add(String kind, String what) {
    final cases = found[kind] ??= [];
    if (cases.length < 3) cases.add(what);
  }

  @override
  String toString() => [
    for (final MapEntry(:key, :value) in found.entries)
      '$key:\n  ${value.join('\n  ')}',
  ].join('\n');
}

/// Reads [text] into [book] once for each path of answers, the first
/// question answered each way, at most 48 paths; [leaf] told each read
/// that asks nothing, and the answers given.
void _explore(
  FakeBook book,
  String text,
  _Broken broken,
  String tag,
  void Function(Import found, List<_Asked> asked) leaf,
) {
  var leaves = 0;
  void go(Map<AccountKey, String> chosen, List<_Asked> asked) {
    if (leaves >= 48) return;
    if (asked.length >= 8) {
      broken.add('questions never end', tag);
      leaves++;
      return;
    }
    final found = _read(book, text, chosen);
    if (found.asking.isEmpty) {
      leaves++;
      leaf(found, asked);
      return;
    }
    final q = found.asking.first;
    for (final answer in _answers(q)) {
      go({...chosen, q.key: answer}, [...asked, (q: q, answer: answer)]);
    }
  }

  go({}, []);
}

void _check(
  _Broken broken,
  _Case c,
  FakeBook book,
  String text,
  Import found,
  List<_Asked> asked,
  String tag,
) {
  final codes = text.contains('USD ');
  final lines = text.split('\n').where((l) => l.isNotEmpty).length - 1;
  if (found.entries.length + found.skipped != lines) {
    broken.add('a line neither read nor left out', tag);
  }
  if (found.problems.length != found.skipped) {
    broken.add('a line left out unsaid', tag);
  }
  Account accountOf(String id) =>
      found.accounts.where((a) => a.id == id).firstOrNull ?? book.account(id);
  final byInner = {for (final s in c.src) s.inner: s};
  final lineOf = {
    for (final e in [...c.early, ...c.late]) e.id: e,
  };
  // Each account of the file (or name of a line by hand): the accounts
  // booked in; and each account: those of the file booked in it.
  final into = <String, Set<String>>{};
  final from = <String, Set<String>>{};
  final said = 'asked ${[for (final a in asked) '${a.q.key}=${a.answer}']}';
  void booked(Entry e, _Source s, String id) {
    final a = accountOf(id);
    if (a.currency != s.currency) {
      broken.add('booked in another currency', '$tag ${e.id} $s -> $id');
    }
    if (a.name != s.name &&
        !asked.any((x) => x.answer == id && _isOf(x.q.key, s))) {
      broken.add(
        'booked in another name unasked',
        '$tag ${e.id} $s -> $id ${a.name} $said',
      );
    }
    if (book.holdsAccount(s.fileId)) {
      final of = book.account(s.fileId);
      if (of.currency == s.currency &&
          of.name == s.name &&
          !of.archived &&
          id != s.fileId) {
        broken.add(
          'the book\'s account of the id and name passed over',
          '$tag ${e.id} $s -> $id',
        );
      }
      if (of.currency == s.currency &&
          id != s.fileId &&
          !asked.any((x) => _isOf(x.q.key, s)) &&
          !c.src.any((o) => o != s && o.fileId == s.fileId)) {
        broken.add(
          'the book\'s account of the id passed over unasked',
          '$tag ${e.id} $s -> $id',
        );
      }
    }
    final file = 'file $s';
    (into[file] ??= {}).add(id);
    (from[id] ??= {}).add(file);
  }

  for (final e in found.entries) {
    if (lineOf[e.id] case final line?) {
      booked(e, byInner[line.account]!, e.account);
      if (line.to case final to?) {
        if (e.to == null) {
          broken.add('a transfer\'s receiving end lost', '$tag ${e.id}');
        } else {
          booked(e, byInner[to]!, e.to!);
        }
      }
      continue;
    }
    final (name, code) = c.handOf[e.amount] ?? c.handOf[e.amount ~/ 100]!;
    final a = accountOf(e.account);
    final hand = 'hand $name ${code ?? (codes ? homeCode : '-')}';
    (into[hand] ??= {}).add(e.account);
    (from[e.account] ??= {}).add(hand);
    if (code == null && codes && a.currency != homeCode) {
      broken.add('a line of no code read in a foreign account', tag);
    }
    if (code != null && a.currency != code) {
      broken.add('booked in another currency', '$tag $hand -> ${a.id}');
    }
    if (a.name != name &&
        !asked.any((x) => x.answer == e.account && x.q.key.name == name)) {
      broken.add('a line by hand in another name unasked', tag);
    }
  }
  for (final MapEntry(:key, :value) in into.entries) {
    if (value.length > 1 && key.startsWith('file')) {
      broken.add('an account of the file split', '$tag $key -> $value $said');
    }
  }
  for (final MapEntry(key: id, value: files) in from.entries) {
    final ofFile = files.where((f) => f.startsWith('file')).toList();
    if (ofFile.length < 2) continue;
    final chose = asked.where((a) => a.answer == id).length;
    if (chose < ofFile.length) {
      broken.add(
        'two accounts of the file merged, not each chosen',
        '$tag $id <- $ofFile $said',
      );
    }
  }
  for (final a in asked) {
    final key = a.q.key;
    if (a.answer != addAccountAnswer && a.answer != joinAddedAnswer) continue;
    final s = _sourceOf(c, key);
    final id = key.fileId == null
        ? into['hand ${key.name} ${key.currency ?? (codes ? homeCode : '-')}']
              ?.firstOrNull
        : s == null
        ? null
        : into['file $s']?.firstOrNull;
    if (id == null) continue;
    if (book.holdsAccount(id)) {
      broken.add('an account added is the book\'s', '$tag $key -> $id');
    }
    // Added for an account of the file: none other of the file in it.
    // For a name by hand: alone in it, unless said to join one.
    final self = key.fileId == null
        ? 'hand ${key.name} ${key.currency ?? (codes ? homeCode : '-')}'
        : 'file $s';
    final others = (from[id] ?? {}).where(
      (x) => x != self && (key.fileId == null || x.startsWith('file')),
    );
    final joins = a.answer == joinAddedAnswer;
    if (others.isNotEmpty != joins) {
      broken.add(
        joins
            ? 'said to join one added, a new one'
            : 'said to add one, joined another',
        '$tag $key -> $id ${from[id]} $said',
      );
    }
    if (found.joining.contains(key) != joins) {
      broken.add('the answer said otherwise once read', '$tag $key');
    }
  }
}
