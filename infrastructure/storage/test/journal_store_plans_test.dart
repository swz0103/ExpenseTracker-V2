// Review 148 R148-5 (R144-1 step 3): every statement the journal's store
// prepares keeps the plan the query planner gives it today, each through
// a key or an index. A plan that changes fails here against the snapshot
// (journal_store_plans.txt; `UPDATE_PLANS=1 dart test` writes it again,
// to be read before it is committed), and a scan of a table that grows
// with the book fails whatever the snapshot says. No time is measured:
// the same on any machine.
import 'dart:io';

import 'package:kernel/kernel.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:storage/src/journal_store.dart' show createJournalTables;
import 'package:storage/storage.dart';
import 'package:test/test.dart';

const _twd = CurrencyCode('TWD');
const _usd = CurrencyCode('USD');
const _bank = AccountId('bank');
const _food = AccountId('food');

Posting _p(
  String intent,
  int line,
  AccountId account,
  int amount,
  int ymd,
  int seq, {
  int quantity = 0,
  String sub = '',
  CurrencyCode currency = _twd,
}) => Posting(
  intent: IntentId(intent),
  line: line,
  account: account,
  amount: amount,
  currency: currency,
  date: Day.stored(ymd),
  seq: seq,
  quantity: BigInt.from(quantity),
  sub: sub,
);

IntentRow _row(String id, int ymd, int seq) => IntentRow(
  id: IntentId(id),
  type: const IntentType('t'),
  date: Day.stored(ymd),
  seq: seq,
  streams: const ['s', 'u'],
);

List<Posting> _pair(String id, int ymd, int seq, int amount) => [
  _p(id, 0, _bank, -amount, ymd, seq, sub: 'a', quantity: seq),
  _p(id, 1, _food, amount, ymd, seq, currency: seq.isEven ? _usd : _twd),
];

/// Every read and write the store has, each way its statements differ.
void _everyCall(SqlPostingStore store) {
  final fill = store.begin();
  fill
    ..add(
      FreshPostingStore()
        ..put(_row('f1', 20250105, 1), _pair('f1', 20250105, 1, 10))
        ..put(_row('f2', 20250210, 2), _pair('f2', 20250210, 2, 20)),
    )
    ..finish(accounts: const [], mark: (rules: 1, revision: 1));
  store.transaction(() {
    for (var i = 0; i < 12; i++) {
      final ymd = 20250301 + (i % 3) * 100 + i;
      store.put(_row('e$i', ymd, 10 + i), _pair('e$i', ymd, 10 + i, i + 1));
    }
    // Put again: what it had goes first.
    store.put(_row('e3', 20250520, 30), _pair('e3', 20250520, 30, 9));
    store.remove(const IntentId('e4'));
    store.keepMark((rules: 1, revision: 2));
    store.keepChecked((rules: 1, revision: 2, build: 3, day: 4));
    store.keepAccounts(const [
      LedgerAccount(
        id: _bank,
        cls: AccountClass.asset,
        name: 'b',
        owner: OwnerId('t'),
        currency: _twd,
      ),
    ]);
  });
  store
    ..mark
    ..checked
    ..owed(after: 0, upTo: 2)
    ..intent(const IntentId('e1'))
    ..postingsOfIntent(const IntentId('e1'))
    ..inStream('s', from: startOfBook)
    ..postingsOf(_bank)
    ..postingsOf(
      _bank,
      before: (date: Day.stored(20250501), seq: 3),
      from: Day.stored(20250301),
    )
    ..daySums(_bank)
    ..daySums(_bank, from: Day.stored(20250301), until: Day.stored(20250430))
    // From the start (whole months by account), a span of whole months,
    // and months cut at either end.
    ..sums()
    ..sums(from: Day.stored(20250301), until: Day.stored(20250430))
    ..sums(from: Day.stored(20250305), until: Day.stored(20250520))
    ..sums(from: Day.stored(20250305), until: Day.stored(20250320))
    ..subSums(_bank)
    ..subSums(_bank, until: Day.stored(20250401))
    ..accounts()
    ..intentCount
    ..postingCount
    ..forgetMark();
}

/// The tables that grow with the book: never read whole but where a
/// statement is let to ([_scans]).
const _large = ['posting', 'intent_index', 'intent_stream', 'month_sum'];

/// The statements that read a large table whole on purpose: a count of it,
/// and the months' sums from the start, read in the table's own order
/// (`+month` turns the index off).
bool _scans(String sql) =>
    sql.startsWith('SELECT count(*)') || sql.contains('+month BETWEEN');

/// The large tables [plan] reads whole, by the names [sql] gives them.
/// The planner names a table by its alias where [sql] gives it one
/// (`FROM posting p` scans as `SCAN p`), so each name a scan reads is
/// taken back to its table first; a name that is neither a table nor an
/// alias of [sql] counts as a whole read too, so that nothing it fails
/// to follow slips through. Rows of a VALUES clause and a subquery are
/// not tables.
Set<String> wholeReads(String sql, String plan) {
  final tables = <String, String>{};
  final named = RegExp(
    r'\b(?:FROM|JOIN)\s+(\w+)(?:\s+(?:AS\s+)?(\w+))?',
    caseSensitive: false,
  );
  for (final m in named.allMatches(sql)) {
    tables[m[1]!] = m[1]!;
    // A keyword after the table (WHERE, ORDER, ON…) is never a name a
    // plan scans, so taking it for an alias does no harm.
    if (m[2] case final alias?) tables.putIfAbsent(alias, () => m[1]!);
  }
  final whole = <String>{};
  for (final m in RegExp(r'\bSCAN ([A-Za-z_]\w*)').allMatches(plan)) {
    final name = m[1]!;
    if (name == 'CONSTANT') continue; // SCAN CONSTANT ROW: no table
    final table = tables[name];
    if (table == null || _large.contains(table)) whole.add(table ?? name);
  }
  return whole;
}

/// [sql] on one line, the rows of an insert of many written once with
/// how many there are.
String _oneLine(String sql) {
  final line = sql.replaceAll(RegExp(r'\s+'), ' ').trim();
  final rows = RegExp(r'(\([?, ]+\))(?:, \1)+');
  // n rows of one length with ', ' between: n * (row + 2) - 2 long.
  return line.replaceAllMapped(
    rows,
    (m) => '${m[1]} × ${(m[0]!.length + 2) ~/ (m[1]!.length + 2)}',
  );
}

void main() {
  test('every statement of the journal keeps its plan, and none reads a '
      'large table whole but those that mean to', () {
    // The store's meta table as the book's file has it
    // (`EncryptedDatabase._createTables`), then the journal's own.
    final db = sqlite3.openInMemory()
      ..execute(
        'CREATE TABLE meta (key TEXT PRIMARY KEY, value INTEGER NOT NULL) '
        'STRICT, WITHOUT ROWID',
      );
    addTearDown(db.close);
    createJournalTables(db);
    final store = SqlPostingStore(db);
    _everyCall(store);
    // A store on a file written before: each account read by its number.
    final later = SqlPostingStore(db)..sums();
    store.clear();

    final plans = <String, String>{};
    for (final sql in {...store.statements, ...later.statements}) {
      final holes = '?'.allMatches(sql).length;
      final plan = [
        for (final r in db.select(
          'EXPLAIN QUERY PLAN $sql',
          List<Object?>.filled(holes, null),
        ))
          r['detail'] as String,
      ].join(' | ');
      plans[_oneLine(sql)] = plan;
    }
    for (final MapEntry(key: sql, value: plan) in plans.entries) {
      final whole = wholeReads(sql, plan);
      expect(
        whole.isNotEmpty && !_scans(sql),
        isFalse,
        reason: '$sql\n    reads ${whole.join(', ')} whole: $plan',
      );
    }

    final written = [
      for (final sql in plans.keys.toList()..sort())
        '$sql\n    => ${plans[sql]}',
    ].join('\n');
    final snapshot = File('test/journal_store_plans.txt');
    if (Platform.environment['UPDATE_PLANS'] != null) {
      snapshot.writeAsStringSync('$written\n');
    }
    expect(
      '$written\n',
      snapshot.readAsStringSync(),
      reason:
          'a statement or its plan changed: read the plans, then '
          'UPDATE_PLANS=1 dart test test/journal_store_plans_test.dart',
    );
  });

  group('wholeReads', () {
    late Database db;
    setUp(() {
      db = sqlite3.openInMemory();
      createJournalTables(db);
    });
    tearDown(() => db.close());
    String plan(String sql) => [
      for (final r in db.select(
        'EXPLAIN QUERY PLAN $sql',
        List<Object?>.filled('?'.allMatches(sql).length, null),
      ))
        r['detail'] as String,
    ].join(' | ');
    Set<String> of(String sql) => wholeReads(sql, plan(sql));

    test('a large table scanned under an alias is a whole read', () {
      // Review 150 R150-1: no index on amount, and the plan says `SCAN p`.
      const aliased =
          'SELECT i.id, p.* FROM posting p JOIN intent_index i '
          'ON i.key = p.intent WHERE p.amount = ?';
      expect(plan(aliased), contains('SCAN p'));
      expect(of(aliased), {'posting'});
      expect(
        of(
          'SELECT p.* FROM posting AS p JOIN intent_index i '
          'ON i.key = p.intent WHERE p.amount = ?',
        ),
        {'posting'},
      );
      expect(of('SELECT * FROM posting WHERE amount = ?'), {'posting'});
    });

    test('the same statement through an index reads nothing whole', () {
      expect(
        of(
          'SELECT i.id, p.* FROM posting p JOIN intent_index i '
          'ON i.key = p.intent WHERE p.account = ?',
        ),
        isEmpty,
      );
      // A small table read whole is let be.
      expect(of('SELECT * FROM account'), isEmpty);
    });

    test('a scanned name it cannot follow counts as a whole read', () {
      expect(wholeReads('SELECT * FROM posting', 'SCAN q'), {'q'});
      expect(wholeReads('SELECT 1', 'SCAN CONSTANT ROW'), isEmpty);
      expect(
        wholeReads(
          'INSERT INTO posting VALUES (?)',
          'SCAN 500-ROW VALUES CLAUSE',
        ),
        isEmpty,
      );
    });
  });

  test('every statement the store can prepare is one the test asks about', () {
    // A statement added to the store must be added to [_everyCall] too:
    // the store's calls to prepare one, counted in its source.
    final source = File('lib/src/journal_store.dart').readAsStringSync();
    expect('_sql('.allMatches(source).length - 1, _sqlCalls);
  });
}

/// The places journal_store.dart prepares a statement (`_sql(`), its own
/// definition left out.
const _sqlCalls = 35;
