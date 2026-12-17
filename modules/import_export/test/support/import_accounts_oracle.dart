import 'dart:math';

import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';

import 'fake_book.dart';

/// What the import of a CSV's accounts must hold to, whatever is
/// answered (reviews 125, 129), checked against what the file was
/// written from, never against how the import works:
/// - every line of the file the book does not hold is imported, or said
///   why, a transfer's two ends only when the person made them one;
/// - each amount, and what a transfer received, as the file says;
/// - an amount booked in an account of its own currency;
/// - an account of another name than the file's, or archived, only when
///   the person chose it for that account of the file;
/// - an account of the file one account; two in one only when each chose
///   it, but for one of them whose own it is (its id, or where the book
///   holds its lines); and across imports, never put unasked in an
///   account the file tells holds another of its accounts' lines (review
///   131, R131-3);
/// - an answer to add one adds one, to put the lines in one added puts
///   them there, and any answer not said to be dropped ([Import.stale])
///   is what is done.

/// An account of a source book: its [ledger], its id there ([inner]),
/// the id its file gives it, its name and currency.
final class SourceAccount {
  SourceAccount(this.ledger, this.inner, this.fileId, this.name, this.currency);
  final int ledger;
  final String inner;
  String fileId;
  String name;
  final String currency;

  String get tag => '$ledger:$inner';

  @override
  String toString() => '$tag[$fileId $name $currency]';
}

/// A line written by hand: its account's name, the code of its amount
/// (null for none), and the account it moves money into, if a transfer.
typedef HandLine = ({String name, String? code, String? into});

/// A question asked and the answer given to it.
typedef Asked = ({AccountQuestion q, String answer});

/// What was found wrong, by kind, with the first cases of each.
final class Broken {
  final found = <String, List<String>>{};
  final counts = <String, int>{};
  void add(String kind, String what) {
    counts[kind] = (counts[kind] ?? 0) + 1;
    final cases = found[kind] ??= [];
    if (cases.length < 3) cases.add(what);
  }

  @override
  String toString() => [
    for (final MapEntry(:key, :value) in found.entries)
      '${counts[key]} × $key:\n  ${value.join('\n  ')}',
  ].join('\n');
}

/// Whether [key] is the question of the file's account [s].
bool isOf(AccountKey key, SourceAccount s) =>
    key.name == s.name &&
    (key.currency ?? homeCode) == s.currency &&
    (key.fileId == s.fileId ||
        (key.fileId ?? '').startsWith('${s.fileId}\u0000'));

/// Every answer [q] offers: each account, to add one, and to put the
/// lines in the one this import adds when it says so.
List<String> answersOf(AccountQuestion q) => [
  for (final a in q.among) a.id,
  addAccountAnswer,
  if (q.joins) joinAddedAnswer,
];

/// Reads [text] into [book], answering what is asked in random order a
/// random few at a time, now and then choosing again an answer given,
/// the answers a read drops ([Import.stale]) let go as the preview does; null when the
/// questions never end. [pick] answers a question, a random answer of it
/// when null; [asked] told each.
Import? answered(
  Random r,
  FakeBook book,
  String text,
  Map<AccountKey, String> chosen,
  List<Asked> asked, {
  Broken? broken,
  String Function(AccountQuestion q)? pick,
}) {
  Import read() => importCsv(book, text, fallback: 'other', accounts: chosen);
  final offered = <AccountKey, List<String>>{};
  var found = read();
  for (var round = 0; round < 14; round++) {
    chosen.removeWhere((key, _) => found.stale.contains(key));
    if (found.asking.isEmpty) return found;
    final open = [...found.asking]..shuffle(r);
    for (final q in open.take(1 + r.nextInt(open.length))) {
      if (broken != null) checkQuestion(broken, q);
      final answers = answersOf(q);
      offered[q.key] = answers;
      final answer = pick?.call(q) ?? answers[r.nextInt(answers.length)];
      chosen[q.key] = answer;
      asked.add((q: q, answer: answer));
    }
    if (r.nextInt(6) == 0 && pick == null) {
      final key = offered.keys.elementAt(r.nextInt(offered.length));
      final answers = offered[key]!;
      chosen[key] = answers[r.nextInt(answers.length)];
    }
    found = read();
  }
  return null;
}

/// Checks what [q] says it found against what it offers first.
void checkQuestion(Broken broken, AccountQuestion q) {
  final first = q.among.firstOrNull;
  if (q.renamed != null &&
      (first == null ||
          first.name.trim() != q.renamed ||
          q.renamed == q.key.name)) {
    broken.add('a question says renamed, not so', '${q.key} ${q.renamed}');
  }
  if (q.archived && !(first?.archived ?? false)) {
    broken.add('a question says archived, not so', '${q.key}');
  }
}

/// The accounts of [book] holding the lines of each account of a source
/// ([byLine]: the account each line's id was written from), of its
/// currency, by its tag.
Map<String, Set<String>> ownOf(
  FakeBook book,
  Map<String, SourceAccount> byLine,
  Map<String, SourceAccount> byInto,
) {
  final own = <String, Set<String>>{};
  void hold(SourceAccount? s, String? id) {
    if (s == null || id == null || !book.holdsAccount(id)) return;
    if (book.account(id).currency != s.currency) return;
    (own[s.tag] ??= {}).add(id);
  }

  for (final e in book.entries) {
    hold(byLine[e.id], e.account);
    hold(byInto[e.id], e.to);
  }
  return own;
}

/// Checks [found], [text] read into [book] with the answers [given] (as
/// [answered] leaves them), against the source: [exported] the entries
/// the file was written from, of the accounts [byInner]; [hand] the
/// lines by hand, by their amount; [own] where the book holds the lines
/// of each account of the source (by its tag). Gives the book's account
/// each account of the file was booked in, by its tag.
Map<String, String> checkImport(
  Broken broken,
  String tag, {
  required FakeBook book,
  required String text,
  required List<Entry> exported,
  required Map<String, SourceAccount> byInner,
  required Map<int, HandLine> hand,
  required Import found,
  required Map<AccountKey, String> given,
  Map<String, Set<String>> own = const {},
}) {
  // The answers the preview keeps: those the read followed.
  final chosen = {
    for (final MapEntry(:key, :value) in given.entries)
      if (!found.stale.contains(key)) key: value,
  };
  final codes = text.contains('USD ');
  final rows = text.split('\n').where((l) => l.isNotEmpty).skip(1).toList();
  if (found.entries.length + found.skipped != rows.length) {
    broken.add('a line neither read nor left out', tag);
  }
  if (found.problems.length != found.skipped) {
    broken.add('a line left out unsaid', tag);
  }
  Account accountOf(String id) =>
      found.accounts.where((a) => a.id == id).firstOrNull ?? book.account(id);
  String? said(int row) =>
      found.problems.where((p) => p.startsWith('第 ${row + 2} 行：')).firstOrNull;
  final said2 = 'chosen $chosen';
  // Each account of the file, by its tag (or a name by hand, by its key):
  // the accounts booked in; and each account: those booked in it.
  final into = <String, Set<String>>{};
  final from = <String, Set<String>>{};
  bool chose(String id, bool Function(AccountKey) of) =>
      chosen.entries.any((c) => c.value == id && of(c.key));
  void booked(
    String what,
    String who,
    String id,
    String currency,
    String name,
    bool Function(AccountKey) of,
  ) {
    final a = accountOf(id);
    if (a.currency != currency) {
      broken.add('booked in another currency', '$tag $what $who -> $id');
    }
    if (a.name.trim() != name && !chose(id, of)) {
      broken.add(
        'booked in another name unasked',
        '$tag $what $who -> $id ${a.name} $said2',
      );
    }
    if (a.archived && !chose(id, of)) {
      broken.add(
        'booked in an archived account unasked',
        '$tag $what $who -> $id $said2',
      );
    }
    (into[who] ??= {}).add(id);
    (from[id] ??= {}).add(who);
  }

  final byId = {for (final e in found.entries) e.id: e};
  final source = {for (final e in exported) e.id: e};
  final held = {for (final e in book.entries) e.id};
  for (final (row, line) in rows.indexed) {
    final id = line.split(',').length > 20 ? line.split(',')[19] : '';
    final s = source[id];
    if (s == null) continue;
    final e = byId[id];
    if (held.contains(id)) {
      if (e != null) broken.add('a line the book holds read again', '$tag $id');
      continue;
    }
    if (e == null) {
      final why = said(row) ?? '';
      final one = s.to != null && why.contains('轉出與轉入都是');
      final ends = [byInner[s.account]!, ?byInner[s.to]];
      if (!one || !chosen.keys.any((k) => ends.any((o) => isOf(k, o)))) {
        broken.add('a new line not imported', '$tag $id $why $said2');
      }
      continue;
    }
    if (e.amount != s.amount) broken.add('an amount changed', '$tag $id');
    if (s.received != null && e.received != s.received) {
      broken.add('what was received changed', '$tag $id');
    }
    final at = byInner[s.account]!;
    booked(id, at.tag, e.account, at.currency, at.name, (k) => isOf(k, at));
    if (s.to case final to?) {
      final t = byInner[to]!;
      if (e.to == null) {
        broken.add('a transfer\'s receiving end lost', '$tag $id');
      } else {
        booked(id, t.tag, e.to!, t.currency, t.name, (k) => isOf(k, t));
      }
    }
  }
  final handFound = <int, Entry>{
    for (final e in found.entries)
      if (!source.containsKey(e.id)) e.amount: e,
  };
  for (final (row, line) in rows.indexed) {
    if (line.split(',').length > 20 &&
        source.containsKey(line.split(',')[19])) {
      continue;
    }
    final v = int.parse(line.split(',')[2].replaceAll(RegExp('[^0-9]'), ''));
    final h = hand[v]!;
    // Of no code, in its account's own currency when the file writes none.
    final e = handFound[v] ?? (h.code == null ? handFound[v * 100] : null);
    if (e == null) {
      if (said(row) == null) broken.add('a line by hand not read, unsaid', tag);
      continue;
    }
    final key = (name: h.name, currency: h.code, fileId: null);
    final who = 'hand ${h.name} ${h.code}';
    final a = accountOf(e.account);
    final currency = h.code ?? (codes ? homeCode : a.currency);
    booked('hand', who, e.account, currency, h.name, (k) => k == key);
    if (h.into case final name? when e.to != null) {
      final t = accountOf(e.to!);
      final to = (name: name, currency: null, fileId: null);
      if (t.name.trim() != name && !chose(t.id, (k) => k == to)) {
        broken.add('a line by hand in another name unasked', '$tag $name');
      }
    }
  }
  for (final MapEntry(key: who, value: ids) in into.entries) {
    if (ids.length > 1 && !who.startsWith('hand')) {
      broken.add('an account of the file split', '$tag $who -> $ids $said2');
    }
  }
  final sources = {for (final s in byInner.values) s.tag: s};
  for (final MapEntry(key: id, value: whos) in from.entries) {
    final files = [for (final w in whos) ?sources[w]];
    if (files.length < 2) continue;
    final unasked = [
      for (final s in files)
        if (!chose(id, (k) => isOf(k, s))) s,
    ];
    final ownId = unasked.where(
      (s) => s.fileId == id || (own[s.tag]?.contains(id) ?? false),
    );
    if (unasked.length > 1 || unasked.length > ownId.length) {
      broken.add(
        'accounts of the file merged unasked',
        '$tag $id <- $unasked $said2',
      );
    }
  }
  // Across imports (review 131, R131-3): an account of the file is never
  // put unasked in an account the file itself tells holds the lines of
  // another of its accounts (a line of it the book holds), unless that
  // account is its own as well (its id, or where the book holds its
  // lines). The check above sees only the lines of this import; a month's
  // export, telling nothing of where earlier lines are, is a limitation
  // said so.
  final bookById = {for (final e in book.entries) e.id: e};
  final told = <String, Set<String>>{};
  for (final line in rows) {
    final cells = line.split(',');
    if (cells.length <= 20) continue;
    final s = source[cells[19]];
    final e = bookById[cells[19]];
    if (s == null || e == null) continue;
    (told[e.account] ??= {}).add(byInner[s.account]!.tag);
    if ((s.to, e.to) case (final to?, final at?)) {
      (told[at] ??= {}).add(byInner[to]!.tag);
    }
  }
  for (final MapEntry(key: who, value: ids) in into.entries) {
    final s = sources[who];
    if (s == null) continue;
    for (final id in ids) {
      if (s.fileId == id || (own[who]?.contains(id) ?? false)) continue;
      if (chose(id, (k) => isOf(k, s))) continue;
      final others = {...?told[id]}..remove(who);
      if (others.isNotEmpty) {
        broken.add(
          'accounts of the file merged across imports unasked',
          '$tag $who -> $id, where the book holds $others $said2',
        );
      }
    }
  }
  // Each answer kept is what was done.
  final made = {for (final a in found.accounts) a.id};
  for (final MapEntry(:key, value: answer) in chosen.entries) {
    final String who;
    if (key.fileId == null) {
      who = 'hand ${key.name} ${key.currency}';
    } else {
      final s = byInner.values.where((s) => isOf(key, s)).firstOrNull;
      if (s == null) continue;
      who = s.tag;
    }
    final id = into[who]?.firstOrNull;
    if (id == null) continue;
    final others = from[id]!.where((w) => w != who);
    final ofFile = others.where((w) => !w.startsWith('hand'));
    switch (answer) {
      case addAccountAnswer:
        if (!made.contains(id) ||
            (key.fileId == null ? others : ofFile).isNotEmpty) {
          broken.add('said to add one, not so', '$tag $key -> $id ${from[id]}');
        }
      case joinAddedAnswer:
        if (!made.contains(id) || others.isEmpty) {
          broken.add(
            'said to join one added, not so',
            '$tag $key -> $id ${from[id]}',
          );
        }
      default:
        if (answer != id) {
          broken.add(
            'an answer shown, not followed',
            '$tag $key $answer -> $id',
          );
        }
    }
  }
  return {
    for (final MapEntry(key: who, value: ids) in into.entries)
      if (!who.startsWith('hand')) who: ids.first,
  };
}
