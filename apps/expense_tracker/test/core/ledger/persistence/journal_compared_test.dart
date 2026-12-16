import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_keeper.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

import '../../../scenarios/ledger/journal/awkward_book.dart';

/// Review 138 R138-1: a whole comparison of the journal with what the
/// app shows that found them the same is kept with the journal; an
/// opening at the same revision, rules, build and day compares nothing
/// again, and any of the four changed compares the whole book as before.
void main() {
  late Directory scratch;
  late EncryptedDatabase store;
  setUp(() {
    scratch = Directory.systemTemp.createTempSync('compared-');
    store = keptStore(scratch);
  });
  tearDown(() => scratch.deleteSync(recursive: true));

  /// How many whole comparisons the last [open]'s source ran so far.
  late int Function() wholes;

  /// The kept book opened as the app opens it, by [build] on [clock]'s
  /// day, once its journal's work is done: how many whole comparisons
  /// the opening ran.
  Future<(int, SqlLedgerDataSource, Ledger)> open({
    int build = 7,
    Clock? clock,
  }) async {
    var compares = 0;
    final source = SqlLedgerDataSource(
      store,
      clock: clock ?? keptClock,
      keepsJournal: true,
    );
    source.journal.compared
      ..build = build
      ..onWhole = () => compares++;
    final ledger = await source.load();
    await ledger.settled;
    await source.journal.settled;
    wholes = () => compares;
    return (compares, source, ledger);
  }

  const day = 20261004;

  test('a book compared whole and found the same is not compared again at '
      'its next opening', () async {
    final (first, source, _) = await open();
    expect(first, 1);
    expect(source.journal.lastParity, isA<InParity>());
    expect(store.journal.checked, (
      rules: journalRules,
      revision: store.revision,
      build: 7,
      day: day,
    ));
    final (again, reopened, _) = await open();
    expect(again, 0, reason: 'nothing changed since it was compared');
    expect(reopened.journal.lastParity, isNull);
    expect(store.journal.mark, (rules: journalRules, revision: store.revision));
  });

  test('another build compares the whole book again', () async {
    await open();
    final (compares, _, _) = await open(build: 8);
    expect(compares, 1);
    expect(store.journal.checked?.build, 8);
    expect((await open(build: 8)).$1, 0);
  });

  test('another day compares the whole book again', () async {
    await open();
    final tomorrow = FixedClock(UtcInstant(DateTime.utc(2026, 10, 5, 4)));
    expect((await open(clock: tomorrow)).$1, 1);
    expect(store.journal.checked?.day, 20261005);
  });

  test('another version of the posting rules compares it again', () async {
    await open();
    final kept = store.journal.checked!;
    // As kept by a version whose rules were one before these.
    store.journal.transaction(
      () => store.journal.keepChecked((
        rules: journalRules - 1,
        revision: kept.revision,
        build: kept.build,
        day: kept.day,
      )),
    );
    expect((await open()).$1, 1);
    expect(store.journal.checked?.rules, journalRules);
  });

  test('a change kept moves the revision: the next opening compares the '
      'whole book', () async {
    final (_, source, ledger) = await open();
    final before = store.revision;
    ledger.entryCommands.remove(ledger.entries.all.first.id);
    await ledger.settled;
    await source.journal.settled;
    expect(wholes(), 1, reason: 'the change compared in part');
    expect(store.revision, greaterThan(before));
    expect(store.journal.checked, isNull, reason: 'let go with the mark');
    expect((await open()).$1, 1);
    expect((await open()).$1, 0);
  });

  test(
    'a change the journal did not see is posted and compared whole',
    () async {
      await open();
      store.write((w) => w.drop('entry', 'pay'));
      final (compares, source, _) = await open();
      expect(compares, 1);
      expect(source.journal.lastParity, isA<InParity>());
    },
  );

  test('a build not known (made by hand, a test) compares every opening '
      'and keeps nothing', () async {
    expect((await open(build: 0)).$1, 1);
    expect(store.journal.checked, isNull);
    expect((await open(build: 0)).$1, 1);
  });
}
