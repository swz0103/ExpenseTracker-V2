import 'dart:math';

import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';

import '../support/fake_book.dart';
import '../support/import_accounts_oracle.dart';

/// The accounts a CSV's lines are booked in (129), against
/// random books and files of the app's own export: accounts of two names
/// and currencies, ids of an account's shape or not, one id of two
/// names, the book's accounts of the id renamed, archived, of another
/// currency or of another name, namesakes of another id, lines the book
/// holds (some booked before in an account of another currency), a
/// month's export, and lines by hand. Each file read with every answer
/// of the first question, then each of the next, and in random orders,
/// answers chosen again; whatever is answered, what
/// `import_accounts_oracle.dart` says holds. Read again (all of it, or a
/// month's), after the book renames and archives accounts and the file
/// renames one: each account of the file where its lines were booked,
/// or asked, that account offered. Of many imports in a row, see
/// `import_accounts_history_test.dart`.
void main() {
  test('one import, every answer', () {
    final broken = Broken();
    for (var seed = 0; seed < 300; seed++) {
      final r = Random(seed);
      final c = _generate(r);
      final entries = c.ranged ? c.late : [...c.early, ...c.late];
      if (entries.isEmpty && c.hand.isEmpty) continue;
      final text = _fileOf(c, entries);
      final book = _bookOf(c);
      final own = ownOf(book, c.byLine, c.byInto);
      void check(Import found, Map<AccountKey, String> chosen) => checkImport(
        broken,
        'seed $seed',
        book: book,
        text: text,
        exported: entries,
        byInner: c.byInner,
        hand: c.handOf,
        found: found,
        given: chosen,
        own: own,
      );
      _explore(book, text, broken, 'seed $seed', check);
      for (var k = 0; k < 3; k++) {
        final chosen = <AccountKey, String>{};
        final found = answered(r, book, text, chosen, [], broken: broken);
        if (found == null) {
          broken.add('questions never end', 'seed $seed');
        } else {
          check(found, chosen);
          final again = _read(book, text, chosen);
          if (again.entries.length != found.entries.length ||
              again.asking.isNotEmpty) {
            broken.add('read again, not the same', 'seed $seed');
          }
        }
      }
    }
    expect(broken.found, isEmpty, reason: broken.toString());
  });

  test('read again, after the book renames and archives accounts', () {
    final broken = Broken();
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
      final found = answered(r, book, first, chosen, [], broken: broken);
      if (found == null) {
        broken.add('questions never end', tag);
        continue;
      }
      final where = checkImport(
        broken,
        tag,
        book: book,
        text: first,
        exported: c.early,
        byInner: c.byInner,
        hand: const {},
        found: found,
        given: chosen,
      );
      book.accounts.addAll(found.accounts);
      book.entries.addAll(found.entries);
      for (var j = 0; j < book.accounts.length; j++) {
        final a = book.accounts[j];
        if (a.id == 'other') continue;
        final k = r.nextInt(6);
        if (k > 2) continue;
        book.accounts[j] = Account(
          a.id,
          k == 0 ? a.name : '${a.name}改',
          a.kind,
          a.opening,
          currency: a.currency,
          archived: a.archived || k == 0,
        );
      }
      // The source renames an account of its own.
      if (r.nextInt(4) == 0) {
        final s = c.src[r.nextInt(c.src.length)];
        final name = s.name == _names[0] ? _names[1] : _names[0];
        if (!c.src.any((o) => o.fileId == s.fileId && o.name == name)) {
          s.name = name;
        }
      }
      final ranged = r.nextInt(3) == 0;
      final lines = ranged ? c.late : [...c.early, ...c.late];
      final second = _fileOf(c, lines, hand: false);
      final chosen2 = <AccountKey, String>{};
      final asked2 = <Asked>[];
      final again = answered(r, book, second, chosen2, asked2, broken: broken);
      if (again == null) {
        broken.add('questions never end', tag);
        continue;
      }
      final own = ownOf(book, c.byLine, c.byInto);
      final now = checkImport(
        broken,
        tag,
        book: book,
        text: second,
        exported: lines,
        byInner: c.byInner,
        hand: const {},
        found: again,
        given: chosen2,
        own: own,
      );
      for (final MapEntry(key: who, value: id) in now.entries) {
        final was = where[who];
        if (was == null || was == id || !book.holdsAccount(was)) continue;
        final s = c.src.firstWhere((s) => s.tag == who);
        if (book.account(was).currency != s.currency) continue;
        // A month's export: of an id no account's, the file says nothing
        // of where its lines were booked (a limitation said so).
        if (ranged && was != s.fileId) continue;
        final offered = asked2.any(
          (a) => isOf(a.q.key, s) && a.q.among.any((o) => o.id == was),
        );
        if (!offered) {
          broken.add(
            'an account of the file booked elsewhere, where it was not offered',
            '$tag $s was $was now $id ranged=$ranged',
          );
        }
      }
    }
    expect(broken.found, isEmpty, reason: broken.toString());
  });
}

final _rates = {'USD': (32.0, FoundOn.theDay)};
const _names = ['現金', '國泰'];
const _odd = ['a:b', 'x y', '帳戶', 'cash', 'k/1', 'z.9', 'p+q'];

final class _Case {
  final src = <SourceAccount>[];
  final early = <Entry>[];
  final late = <Entry>[];
  final bookAccounts = <Account>[];
  final bookEntries = <Entry>[];
  final hand = <String>[];

  /// Each line by hand, by its amount.
  final handOf = <int, HandLine>{};
  var ranged = false;

  Map<String, SourceAccount> get byInner => {for (final s in src) s.inner: s};

  /// The account of the source each line's id was written from, and the
  /// one a transfer moved money into.
  Map<String, SourceAccount> get byLine => {
    for (final e in [...early, ...late]) e.id: byInner[e.account]!,
  };
  Map<String, SourceAccount> get byInto => {
    for (final e in [...early, ...late])
      if (e.to != null) e.id: byInner[e.to!]!,
  };
}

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
      SourceAccount(
        0,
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
      c.handOf[v] = (name: name, code: code, into: null);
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
  final byInner = c.byInner;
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
  final head = lines.first.split(',');
  final idsAt = [head.indexOf('帳戶編號'), head.indexOf('轉入帳戶編號')];
  return [
    lines.first,
    for (final line in lines.skip(1))
      if (line.isNotEmpty)
        () {
          final cells = line.split(',');
          for (final at in idsAt) {
            cells[at] = ids[cells[at]] ?? cells[at];
          }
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

/// Reads [text] into [book] once for each path of answers, the first
/// question answered each way, at most 48 paths; [leaf] told each read
/// that asks nothing, and the answers given.
void _explore(
  FakeBook book,
  String text,
  Broken broken,
  String tag,
  void Function(Import found, Map<AccountKey, String> chosen) leaf,
) {
  var leaves = 0;
  void go(Map<AccountKey, String> chosen) {
    if (leaves >= 48) return;
    if (chosen.length >= 8) {
      broken.add('questions never end', tag);
      leaves++;
      return;
    }
    final found = _read(book, text, chosen);
    if (found.asking.isEmpty) {
      leaves++;
      leaf(found, chosen);
      return;
    }
    final q = found.asking.first;
    checkQuestion(broken, q);
    for (final answer in answersOf(q)) {
      go({...chosen, q.key: answer});
    }
  }

  go({});
}
