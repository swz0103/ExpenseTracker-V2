import 'package:sqlite3/sqlite3.dart';

/// The journal's tables and indexes, as the last version that kept one
/// made them.
const _oldJournalSchema = [
  '''
    CREATE TABLE IF NOT EXISTS account (
      id TEXT PRIMARY KEY,
      class TEXT NOT NULL,
      name TEXT NOT NULL,
      owner TEXT NOT NULL,
      parent TEXT,
      currency TEXT,
      commodity TEXT,
      tag TEXT NOT NULL,
      in_net_worth INTEGER NOT NULL,
      in_flow_reports INTEGER NOT NULL
    ) STRICT, WITHOUT ROWID
  ''',
  '''
    CREATE TABLE IF NOT EXISTS account_key (
      key INTEGER PRIMARY KEY,
      id TEXT NOT NULL UNIQUE
    ) STRICT
  ''',
  '''
    CREATE TABLE IF NOT EXISTS intent_index (
      key INTEGER PRIMARY KEY,
      id TEXT NOT NULL,
      type TEXT NOT NULL,
      date INTEGER NOT NULL,
      seq INTEGER NOT NULL
    ) STRICT
  ''',
  '''
    CREATE TABLE IF NOT EXISTS intent_stream (
      stream TEXT NOT NULL,
      date INTEGER NOT NULL,
      seq INTEGER NOT NULL,
      intent INTEGER NOT NULL,
      PRIMARY KEY (stream, date, seq, intent)
    ) STRICT, WITHOUT ROWID
  ''',
  '''
    CREATE TABLE IF NOT EXISTS posting (
      intent INTEGER NOT NULL,
      line INTEGER NOT NULL,
      account INTEGER NOT NULL,
      currency TEXT NOT NULL,
      amount INTEGER NOT NULL,
      units INTEGER NOT NULL,
      parts INTEGER NOT NULL,
      sub TEXT NOT NULL,
      date INTEGER NOT NULL,
      seq INTEGER NOT NULL,
      PRIMARY KEY (intent, line)
    ) STRICT, WITHOUT ROWID
  ''',
  '''
    CREATE TABLE IF NOT EXISTS month_sum (
      account INTEGER NOT NULL,
      currency TEXT NOT NULL,
      month INTEGER NOT NULL,
      amount INTEGER NOT NULL,
      units_hi INTEGER NOT NULL,
      units_lo INTEGER NOT NULL,
      parts_hi INTEGER NOT NULL,
      parts_lo INTEGER NOT NULL,
      PRIMARY KEY (account, currency, month)
    ) STRICT, WITHOUT ROWID
  ''',
  '''
    CREATE TABLE IF NOT EXISTS journal_owed (
      revision INTEGER NOT NULL,
      shelf TEXT NOT NULL,
      id TEXT NOT NULL,
      PRIMARY KEY (revision, shelf, id)
    ) STRICT, WITHOUT ROWID
  ''',
  'CREATE UNIQUE INDEX IF NOT EXISTS intent_id ON intent_index (id)',
  'CREATE INDEX IF NOT EXISTS intent_stream_intent ON intent_stream (intent)',
  'CREATE INDEX IF NOT EXISTS month_sum_month ON month_sum (month, account, currency, amount, units_hi, units_lo, parts_hi, parts_lo)',
  'CREATE INDEX IF NOT EXISTS posting_date ON posting (date)',
  'CREATE INDEX IF NOT EXISTS posting_account ON posting (account, date, seq)',
];

/// Makes the journal's tables in [db] as the last version that kept one
/// made them, and keeps [intents] intents of two postings each in them,
/// with a month's sum and a note owed for each, and, when [marked], the
/// journal's mark (at [revision]) and last comparison in its meta: the
/// journal of postings as a version before D174 left it in the file.
/// Tests only (`EncryptedDatabase`'s `keepOldJournal`): the app keeps
/// no journal (ADR-0014).
void keepOldJournalIn(
  Database db, {
  required int revision,
  required int intents,
  required bool marked,
}) {
  _oldJournalSchema.forEach(db.execute);
  db.execute('BEGIN');
  _keepIntents(db, intents);
  for (final (key, value) in [
    if (marked) ...[
      ('journal.rules', 5),
      ('journal.revision', revision),
      ('journal.checked.rules', 5),
      ('journal.checked.revision', revision),
      ('journal.checked.build', 1),
      ('journal.checked.day', 2),
    ],
  ]) {
    db.execute('INSERT INTO meta VALUES (?, ?)', [key, value]);
  }
  db.execute('COMMIT');
}

/// [intents] intents of two postings each, with a month's sum and a note
/// owed for each, and the two accounts they post to when there are any.
void _keepIntents(Database db, int intents) {
  final intent = db.prepare('INSERT INTO intent_index VALUES (?, ?, ?, ?, ?)');
  final stream = db.prepare('INSERT INTO intent_stream VALUES (?, ?, ?, ?)');
  final posting = db.prepare(
    'INSERT INTO posting VALUES (?, ?, ?, ?, ?, 0, 0, ?, ?, ?)',
  );
  final month = db.prepare(
    "INSERT OR REPLACE INTO month_sum VALUES (?, 'USD', ?, ?, 0, 0, 0, 0)",
  );
  final owed = db.prepare("INSERT INTO journal_owed VALUES (?, 'entry', ?)");
  if (intents > 0) {
    db.execute("INSERT INTO account_key VALUES (1, 'bank'), (2, 'food')");
    db.execute(
      "INSERT INTO account VALUES ('bank', 'asset', 'Bank', 'accounts', "
      "NULL, 'USD', NULL, 'bank', 1, 1), ('food', 'expense', 'Food', "
      "'entries', NULL, NULL, NULL, 'category', 0, 1)",
    );
  }
  for (var i = 0; i < intents; i++) {
    final key = i + 1;
    final date = 20260101 + i % 28;
    intent.execute([key, 'intent-$i-${'x' * 40}', 'spend', date, i]);
    stream.execute(['stream-$i', date, i, key]);
    posting.execute([key, 0, 1, 'USD', -100 - i, 'sub-$i', date, i]);
    posting.execute([key, 1, 2, 'USD', 100 + i, 'sub-$i', date, i]);
    month.execute([1, 202601, -100 - i]);
    owed.execute([i, 'e$i']);
  }
  for (final s in [intent, stream, posting, month, owed]) {
    s.close();
  }
}
