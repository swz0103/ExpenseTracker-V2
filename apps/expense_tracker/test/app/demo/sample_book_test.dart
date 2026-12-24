import 'dart:io';

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/time/utc_days.dart';
import 'package:expense_tracker/src/app/demo/sample_book.dart';
import 'package:expense_tracker/src/app/production_startup.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:expense_tracker/src/core/time/app_clock.dart';
import 'package:flutter_test/flutter_test.dart';

/// D219: the test app opens on a made-up book kept as a real one is.
void main() {
  late Directory folder;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('sample-book-');
    addTearDown(() => folder.deleteSync(recursive: true));
  });

  /// The book in [folder] as the app opens it, [startup] left open.
  Future<(Ledger, SqlLedgerDataSource)> opened(Startup startup) async {
    await startup.openQuietly();
    final kept = SqlLedgerDataSource((startup.state as Ready).vault.store);
    return (await kept.load(), kept);
  }

  test('a phone with no ledger opens on the made-up book: no password, no '
      'code to write down, no tour', () async {
    await makeSampleBook(folder);

    final startup = productionStartup(folder);
    addTearDown(startup.lock);
    expect(startup.passwordless, isTrue);
    final (book, kept) = await opened(startup);
    expect(startup.takeRecoveryCode(), isNull);
    expect(startup.takeFresh(), isFalse);
    expect(kept.quarantined, isEmpty);
    expect(book.problem.value, isNull);

    // Every page has something on it.
    expect(book.accounts.all, hasLength(14));
    expect(book.loanOf('car-loan'), isNotNull);
    expect(book.holdings.held, hasLength(12));
    expect(book.budgets.all, isNotEmpty);
    expect(book.recurring.all, hasLength(5));
    expect(book.goals.all, hasLength(4));
    expect(book.captures.waiting, isNotEmpty);
    // The month under way too.
    final today = AppClock.today();
    expect(
      book.entries.all.where(
        (e) => e.date.year == today.year && e.date.month == today.month,
      ),
      isNotEmpty,
    );
  });

  test('a ledger already there is left as it is', () async {
    final startup = productionStartup(folder);
    await startup.setUpWithoutPassword();
    final mine = SqlLedgerDataSource((startup.state as Ready).vault.store);
    final before = (await mine.load()).accounts.all.map((a) => a.id).toList();
    startup.lock();

    await makeSampleBook(folder);

    final (book, _) = await opened(startup);
    addTearDown(startup.lock);
    expect(book.entries.all, isEmpty);
    expect(book.accounts.all.map((a) => a.id), before);
  });

  for (final today in [
    DateTime.utc(2026, 12, 25),
    DateTime.utc(2027, 1, 1),
    DateTime.utc(2027, 2, 28),
    DateTime.utc(2027, 3, 31),
    DateTime.utc(2026, 10, 4),
    DateTime.utc(2026, 9, 2),
  ]) {
    test('on ${BusinessDate.of(today)} nothing is dated after today, and '
        'each rent is told by its month', () {
      final made = sampleRecords(today);
      expect(
        made.entries.map((e) => e.id).toSet(),
        hasLength(made.entries.length),
      );
      for (final e in made.entries) {
        expect(e.date.isAfter(today), isFalse, reason: e.id);
        if (e.note.endsWith('房租')) {
          expect(e.note, '${e.date.month}月房租');
        }
      }
      expect(
        made.entries.where((e) => !e.date.isBefore(monthStart(today))),
        isNotEmpty,
      );
      for (final c in made.captures) {
        expect(dayOf(c.at).isAfter(today), isFalse, reason: c.id);
      }
    });
  }
}
