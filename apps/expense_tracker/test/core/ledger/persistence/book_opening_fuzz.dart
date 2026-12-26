import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:expense_tracker/src/core/ledger/persistence/book_opening.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_shape.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

/// Savings goals, which no version before 0.23 kept: one with all it can
/// hold, and one with only what it must.
const _goals = [
  '{"id":"g1","name":"旅行","icon":"plane","color":1,"target":900,'
      '"since":"2026-05-01","due":"2027-03-01","opening":50,'
      '"puts":[{"on":"2026-06-01","amount":100},'
      '{"on":"2026-07-01","amount":-20}],"closedOn":"2026-09-01"}',
  '{"id":"g2","name":"備用金","icon":"umbrella","color":2,"target":9,'
      '"since":"2026-05-01"}',
];

/// Purchases read from outside the book, kept since 0.23 too: one with
/// all it can hold, and one with only what it must.
const _captures = [
  '{"id":"c1","amount":75,"day":"2026-12-20","minute":1013,'
      '"merchant":"早餐店","lastFour":"1234","sources":[{"id":"c1",'
      '"from":"cathay"},{"id":"w1","from":"wallet"}],"state":"booked"}',
  '{"id":"c2","amount":5,"day":"2026-12-20","minute":0,'
      '"sources":[{"id":"c2","from":"cathay"}]}',
];

/// R12, run by book_opening_test.dart: the books kept by every released
/// version, their rows mutated at random (seeded), opened. Reading never throws, every row is read or
/// set aside, and nothing read breaks restore's shape rules. A few
/// hundred cases here; `FUZZ_CASES=3000` for a nightly run.
void bookOpeningFuzz() {
  final cases = int.tryParse(Platform.environment['FUZZ_CASES'] ?? '') ?? 300;
  const shelfOf = {
    'accounts': 'account',
    'categories': 'category',
    'entries': 'entry',
    'budgets': 'budget',
    'recurring': 'recurring',
    'trash': 'trash',
    'goals': 'goal',
    'captures': 'capture',
  };

  // By name: a folder lists its own in an order that differs from machine
  // to machine, and the seed would then meet other books on each.
  final fixtures = [
    for (final path in [
      for (final d in Directory('test/fixtures/books').listSync())
        if (d is Directory) d.path,
    ]..sort())
      jsonDecode(File('$path/records.json').readAsStringSync())
          as Map<String, Object?>,
  ];

  List<StoredRow> rowsOf(Map<String, Object?> fixture) {
    final rows = <StoredRow>[];
    var seq = 1;
    for (final MapEntry(key: name, value: shelf) in shelfOf.entries) {
      for (final (i, body) in (fixture[name] as List? ?? const []).indexed) {
        final json = jsonDecode(body as String) as Map<String, Object?>;
        final id = (json['id'] ?? json['category'] ?? 'x$i') as String;
        rows.add(StoredRow(seq++, shelf, id, body));
      }
    }
    for (final (shelf, bodies) in [('goal', _goals), ('capture', _captures)]) {
      for (final body in bodies) {
        final id = (jsonDecode(body) as Map<String, Object?>)['id']! as String;
        rows.add(StoredRow(seq++, shelf, id, body));
      }
    }
    return rows;
  }

  const pool = <Object?>[
    null, true, false, 0, -1, 1, 2, 40, 99999999999, //
    9223372036854775807, -9223372036854775807, 1.5, 1e300, -0.0, //
    'x', '', '2026-13-01', '0000-00-00', '9999-12-31', '2026-02-30', //
    '\u0000', '😀', [], {}, [null], {'a': 1}, 'expense', 'buy', 'sell',
  ];

  Object? mutateJson(Random r, Object? v) {
    if (v is Map<String, Object?>) {
      final m = Map<String, Object?>.of(v);
      if (m.isEmpty || r.nextInt(5) == 0) {
        m['zz${r.nextInt(5)}'] = pool[r.nextInt(pool.length)];
        return m;
      }
      final k = m.keys.elementAt(r.nextInt(m.length));
      switch (r.nextInt(4)) {
        case 0:
          m.remove(k);
        case 1:
          m[k] = pool[r.nextInt(pool.length)];
        default:
          m[k] = mutateJson(r, m[k]);
      }
      return m;
    }
    if (v is List<Object?>) {
      final l = List<Object?>.of(v);
      if (l.isEmpty || r.nextInt(4) == 0) {
        return l..add(pool[r.nextInt(pool.length)]);
      }
      final i = r.nextInt(l.length);
      if (r.nextBool()) {
        l[i] = mutateJson(r, l[i]);
      } else {
        l.removeAt(i);
      }
      return l;
    }
    return r.nextInt(3) == 0 ? pool[r.nextInt(pool.length)] : v;
  }

  String mutateText(Random r, String s) {
    var t = s;
    for (var k = 0; k < 1 + r.nextInt(3) && t.isNotEmpty; k++) {
      final at = r.nextInt(t.length);
      const bits = ['{', '}', '[', ']', '"', ',', ':', 'null', '1e999', '-'];
      t = switch (r.nextInt(4)) {
        0 => t.substring(0, at),
        1 => t.substring(0, at) + t.substring(at + 1),
        2 =>
          t.substring(0, at) +
              String.fromCharCode(r.nextInt(0x600)) +
              t.substring(at),
        _ =>
          t.substring(0, at) + bits[r.nextInt(bits.length)] + t.substring(at),
      };
    }
    return t;
  }

  test('$cases mutated books: every row read or set aside, none throws', () {
    final r = Random(777);
    for (var iteration = 0; iteration < cases; iteration++) {
      final rows = [
        for (final row in rowsOf(fixtures[r.nextInt(fixtures.length)]))
          if (r.nextInt(4) != 0)
            row
          else
            StoredRow(
              row.seq,
              row.shelf,
              row.id,
              r.nextBool()
                  ? jsonEncode(mutateJson(r, jsonDecode(row.body)))
                  : mutateText(r, row.body),
            ),
      ];
      final DecodedBook book;
      try {
        book = decodeBook(
          shelvesOf(rows),
          expiry: (clock: 1, elapsed: const Duration(days: 40)),
          today: DateTime.utc(2026, 10, 4),
        );
      } on Object catch (error) {
        fail('case $iteration threw $error');
      }
      final read =
          book.accounts.length +
          book.categories.length +
          book.entries.length +
          book.budgets.length +
          book.recurring.length +
          book.goals.length +
          book.captures.length +
          book.trash.length;
      final expired = book.expired.where((c) => c.shelf == 'trash').length;
      // A mutated id can repeat another's, which the shelf keeps once.
      final distinct = {for (final row in rows) '${row.shelf}/${row.id}'};
      expect(
        read + book.aside.length + expired,
        greaterThanOrEqualTo(distinct.length),
        reason: 'case $iteration lost a row',
      );
      for (final Object record in [
        ...book.accounts,
        ...book.entries,
        ...book.budgets,
        ...book.recurring,
        ...book.goals,
        ...book.captures,
        ...book.trash,
      ]) {
        expect(shapeIssues(record), isEmpty, reason: 'case $iteration');
      }
      for (final e in book.entries) {
        // What was read writes back and reads back the same.
        final back = entryFromJson(
          jsonDecode(jsonEncode(entryToJson(e))) as Map<String, Object?>,
        );
        expect((back.amount, back.date), (e.amount, e.date));
      }
    }
  });
}
