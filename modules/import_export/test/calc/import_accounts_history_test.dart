import 'dart:math';

import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';

import '../support/fake_book.dart';
import '../support/import_accounts_oracle.dart';

/// The accounts a CSV's lines are booked in, over many imports into one
/// book: one or two source books read in turn (the second
/// may give its accounts the first's ids, as two books' 現金 may share
/// one), three imports each, of the whole book or of the month's lines
/// alone; after each, the book renames (now and then to another's name)
/// and archives accounts, and the source renames one; a US\$ line put
/// by an earlier version in a NT\$ account of its name; ids of an
/// account's shape or not, of 70 letters, or the book's first 現金's;
/// one id of two names; lines by hand, transfers among them; questions
/// answered in random orders, a few at a time, answers chosen again.
/// Each import holds to what `import_accounts_oracle.dart` says, reads
/// the same again, and books an account of the file where the book
/// holds its lines, or asks, offering one of those (a month's export of
/// an id no account's, a limitation said so, aside).
void main() {
  test('many imports into one book', () {
    final broken = Broken();
    for (final (base, collide) in [(12900000, true), (22900000, false)]) {
      for (var seed = base; seed < base + 400; seed++) {
        _history(Random(seed), broken, 'seed $seed', collide: collide);
      }
    }
    expect(broken.found, isEmpty, reason: broken.toString());
  });
}

final _rates = {'USD': (32.0, FoundOn.theDay)};
const _pool = ['現金', '國泰', '零用金'];

String _amountText(int v, String currency) => currency == homeCode
    ? '$v'
    : '$currency ${v ~/ 100}.${(v % 100).toString().padLeft(2, '0')}';

/// A source book: its accounts and lines.
final class _Source {
  _Source(this.n);
  final int n;
  final accounts = <SourceAccount>[];
  final entries = <Entry>[];
}

void _history(Random r, Broken broken, String tag, {required bool collide}) {
  final book = FakeBook(
    accounts: [
      const Account('other', '錢包', AccountKind.cash, 0),
      if (r.nextInt(3) != 0) const Account('mine', '現金', AccountKind.cash, 0),
      if (r.nextInt(4) == 0)
        Account(
          'm2',
          _pool[r.nextInt(3)],
          AccountKind.bank,
          0,
          currency: r.nextInt(3) == 0 ? 'USD' : homeCode,
          archived: r.nextInt(3) == 0,
        ),
    ],
    rates: _rates,
  );
  final sources = <_Source>[];
  for (var b = r.nextInt(3) == 0 ? 2 : 1; sources.length < b;) {
    final source = _Source(sources.length);
    final n = 1 + r.nextInt(3);
    for (var i = 0; i < n; i++) {
      final s = source.n;
      final id = switch (r.nextInt(8)) {
        0 => 'a:b$s$i',
        1 => '${'L' * 70}$s$i',
        2 when collide => 'mine',
        3 when s == 1 =>
          sources[0].accounts[r.nextInt(sources[0].accounts.length)].fileId,
        4 => 'cash$s$i',
        _ => '0190abcd-0000-7000-8000-0000000$s${i}0',
      };
      source.accounts.add(
        SourceAccount(
          s,
          'S$i',
          id,
          _pool[r.nextInt(3)],
          r.nextInt(3) == 0 ? 'USD' : homeCode,
        ),
      );
    }
    // One id, many names.
    if (n >= 2 && r.nextInt(4) == 0) {
      for (var i = 1; i < n; i++) {
        if (r.nextBool()) source.accounts[i].fileId = source.accounts[0].fileId;
      }
    }
    final seen = <String>{};
    source.accounts.retainWhere(
      (a) => seen.add('${a.fileId}|${a.name}|${a.currency}'),
    );
    sources.add(source);
  }
  var lines = 0;
  final hand = <int, HandLine>{};
  for (var step = 0; step < 3; step++) {
    final source = sources[r.nextInt(sources.length)];
    final accounts = source.accounts;
    final fresh = <Entry>[];
    for (var j = 1 + r.nextInt(5); j > 0; j--) {
      final s = accounts[r.nextInt(accounts.length)];
      var t = s;
      if (accounts.length > 1 && r.nextInt(3) == 0) {
        while (identical(t, s)) {
          t = accounts[r.nextInt(accounts.length)];
        }
      }
      fresh.add(
        Entry(
          id: 'B${source.n}e${lines++}',
          date: DateTime.utc(2026, 10, 1 + step * 4 + r.nextInt(4)),
          type: identical(t, s) ? EntryType.expense : EntryType.transfer,
          amount: 100 * (10 + r.nextInt(800)),
          account: s.inner,
          to: identical(t, s) ? null : t.inner,
          received: identical(t, s) || s.currency == t.currency
              ? null
              : 100 * (10 + r.nextInt(800)),
          category: identical(t, s) ? '飲食日常' : '',
        ),
      );
    }
    source.entries.addAll(fresh);
    // The source renames an account.
    if (step > 0 && r.nextInt(4) == 0) {
      final s = accounts[r.nextInt(accounts.length)];
      final name = _pool[r.nextInt(3)];
      if (!accounts.any(
        (o) =>
            o != s &&
            o.fileId == s.fileId &&
            o.name == name &&
            o.currency == s.currency,
      )) {
        s.name = name;
      }
    }
    final ranged = step > 0 && r.nextInt(3) == 0;
    final exported = ranged ? fresh : [...source.entries];
    final byInner = {for (final s in accounts) s.inner: s};
    final text = [
      _fileOf(accounts, exported),
      for (var h = r.nextInt(3) == 0 ? 1 + r.nextInt(3) : 0; h > 0; h--)
        _byHand(r, hand, step),
    ].join('\n');
    final chosen = <AccountKey, String>{};
    final asked = <Asked>[];
    final found = answered(r, book, text, chosen, asked, broken: broken);
    final at = '$tag step $step';
    if (found == null) {
      broken.add('questions never end', at);
      return;
    }
    final again = importCsv(book, text, fallback: 'other', accounts: chosen);
    if (again.entries.length != found.entries.length ||
        again.skipped != found.skipped ||
        again.asking.isNotEmpty) {
      broken.add('read again, not the same', at);
    }
    final byLine = <String, SourceAccount>{};
    final byInto = <String, SourceAccount>{};
    for (final o in sources) {
      final of = {for (final s in o.accounts) s.inner: s};
      for (final e in o.entries) {
        byLine[e.id] = of[e.account]!;
        if (e.to case final to?) byInto[e.id] = of[to]!;
      }
    }
    final own = ownOf(book, byLine, byInto);
    final now = checkImport(
      broken,
      at,
      book: book,
      text: text,
      exported: exported,
      byInner: byInner,
      hand: hand,
      found: found,
      given: chosen,
      own: own,
    );
    final heldIds = {for (final e in book.entries) e.id};
    for (final MapEntry(key: who, value: id) in now.entries) {
      final held = own[who] ?? const <String>{};
      if (held.isEmpty || held.contains(id)) continue;
      final s = accounts.firstWhere((s) => s.tag == who);
      // A month's export of an id no account of the book is: the file
      // says nothing of where its lines are (a limitation said so).
      if (ranged && !held.contains(s.fileId)) continue;
      // Of an id the file gives two names, none of this one's lines the
      // book holds in the file: the book's account of the id is the
      // other's, of its name now.
      final told = exported.any(
        (e) =>
            heldIds.contains(e.id) &&
            (byInner[e.account] == s || byInner[e.to] == s),
      );
      if (!told &&
          book.holdsAccount(s.fileId) &&
          accounts.any(
            (o) =>
                o != s &&
                o.fileId == s.fileId &&
                o.name == book.account(s.fileId).name.trim(),
          )) {
        continue;
      }
      if (!asked.any(
        (a) => isOf(a.q.key, s) && a.q.among.any((o) => held.contains(o.id)),
      )) {
        broken.add(
          'an account of the file booked elsewhere, where it was not offered',
          '$at $s held in $held now $id ranged=$ranged',
        );
      }
    }
    book.accounts.addAll(found.accounts);
    book.entries.addAll(found.entries);
    // An earlier version's: a US$ line put in a NT$ account of its name.
    if (r.nextInt(6) == 0) {
      for (final (i, e) in book.entries.indexed) {
        final a = book.account(e.account);
        if (a.currency == homeCode || e.to != null) continue;
        final namesake = book.accounts
            .where((x) => x.name == a.name && x.currency == homeCode)
            .firstOrNull;
        if (namesake == null) continue;
        book.entries[i] = Entry(
          id: e.id,
          date: e.date,
          type: e.type,
          amount: e.amount,
          account: namesake.id,
          category: e.category,
        );
        break;
      }
    }
    // The book renames, now and then to another's name, and archives.
    for (final (i, a) in book.accounts.indexed) {
      if (a.id == 'other') continue;
      final k = r.nextInt(8);
      if (k > 2) continue;
      book.accounts[i] = Account(
        a.id,
        switch (k) {
          0 => '${a.name}改',
          1 => _pool[r.nextInt(3)],
          _ => a.name,
        },
        a.kind,
        a.opening,
        currency: a.currency,
        archived: a.archived || k == 2,
      );
    }
  }
}

/// The app's export of [entries] from a source book of [accounts], the
/// ids it gives them theirs.
String _fileOf(List<SourceAccount> accounts, List<Entry> entries) {
  final source = FakeBook(
    accounts: [
      for (final s in accounts)
        Account(s.inner, s.name, AccountKind.bank, 0, currency: s.currency),
    ],
    rates: _rates,
  );
  final ids = {for (final s in accounts) s.inner: s.fileId};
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
  ].join('\n');
}

/// A line by hand, noted in [hand] by its amount: spending in NT\$ or
/// US\$, or a NT\$ transfer to another name.
String _byHand(Random r, Map<int, HandLine> hand, int step) {
  final v = 9001 + hand.length;
  final name = _pool[r.nextInt(3)];
  final day = '2026-10-0${1 + step * 3}';
  if (r.nextInt(4) == 0) {
    var into = _pool[r.nextInt(3)];
    if (into == name) into = '錢包';
    hand[v] = (name: name, code: null, into: into);
    final cells = List.filled(25, '');
    cells
      ..[0] = day
      ..[1] = '轉帳'
      ..[2] = '$v'
      ..[3] = name
      ..[4] = into;
    return cells.join(',');
  }
  final code = r.nextInt(3) == 0 ? 'USD' : null;
  hand[v] = (name: name, code: code, into: null);
  return '$day,支出,${code == null ? '$v' : _amountText(v, code)},$name,飲食日常';
}
