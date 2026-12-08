import 'package:expense_tracker/src/core/ledger/cache/query_cache.dart';
import 'package:expense_tracker/src/core/ledger/cache/topic.dart';
import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:expense_tracker/src/core/ledger/repositories/account_repository.dart';
import 'package:expense_tracker/src/core/ledger/repositories/entry_change_log.dart';
import 'package:expense_tracker/src/core/ledger/repositories/entry_repository.dart';
import 'package:expense_tracker/src/core/ledger/repositories/holding_repository.dart';
import 'package:expense_tracker/src/core/ledger/repositories/market_data_repository.dart';
import 'package:expense_tracker/src/core/ledger/services/balance_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// The entries' versions are exact on the web too (review 102, R102-1,
/// R102-2): packed by multiplying, not by `<< 32`, which dart2js works
/// in 32 bits, so a batch import kept every version as it was and a
/// balance stale. Run on the VM with the app's tests, and on the web
/// with `flutter test --platform chrome` on this file.
void main() {
  Entry spend(int i, {int amount = 100, String? holding}) => Entry(
    id: 'x$i',
    date: DateTime.utc(2026, 10, 1 + i % 10),
    type: holding == null ? EntryType.expense : EntryType.buy,
    amount: amount,
    account: 'cash',
    holding: holding,
    shares: holding == null ? 0 : 10,
  );

  test('a version packs and unpacks exactly up to its last generation', () {
    for (final (generation, count) in [
      (0, 0),
      (1, 0),
      (0, EntryVersion.counts - 1),
      (EntryVersion.generations - 1, EntryVersion.counts - 1),
      (12345, 678),
    ]) {
      final v = EntryVersion.pack(generation, count);
      expect(EntryVersion.generationOf(v), generation);
      expect(EntryVersion.countOf(v), count);
      // Below 2^53: a number the web holds exactly.
      expect(v, lessThanOrEqualTo(9007199254740991));
    }
    expect(
      EntryVersion.pack(1, 0),
      isNot(EntryVersion.pack(0, 0)),
      reason: 'a generation never packs to nothing',
    );
  });

  test('a batch import moves every version, and what is followed after it '
      'is followed again', () {
    final repo = EntryRepository([spend(0), spend(1)]);
    final before = repo.versionOf('cash');
    final stocks = repo.holdingsVersion;
    // More than are followed one by one: the indexes are thrown away.
    repo.addAll([for (var i = 2; i < 72; i++) spend(i)]);
    expect(repo.versionOf('cash'), isNot(before));
    expect(repo.changesOf('cash', before), isNull);
    expect(repo.holdingsVersion, isNot(stocks));
    expect(repo.holdingsChangedSince(stocks), isNull);

    final v = repo.versionOf('cash');
    final h = repo.holdingsVersion;
    repo
      ..add(spend(99))
      ..add(spend(100, holding: '1101'));
    expect(repo.changesOf('cash', v)?.length, 2);
    expect(repo.holdingsChangedSince(h), {'1101'});
  });

  test('after untracked changes, saves are followed one by one again, '
      'whatever the generation (R102-2: the web gave up after the first)', () {
    final repo = EntryRepository([spend(0)]);
    for (var round = 0; round < 3; round++) {
      // A reload or a large import: the indexes thrown away again.
      repo.addAll([for (var i = 0; i < 70; i++) spend(1000 * round + i + 1)]);
      final v = repo.versionOf('cash');
      final h = repo.holdingsVersion;
      repo
        ..add(spend(5000 + round))
        ..add(spend(6000 + round, holding: '110$round'));
      expect(repo.changesOf('cash', v)?.length, 2, reason: 'round $round');
      expect(repo.holdingsChangedSince(h), {'110$round'});
    }
  });

  test('a balance follows a batch import (the web showed 99,900)', () {
    final today = DateTime.utc(2026, 10, 15);
    final entries = EntryRepository();
    final cache = QueryCache();
    final balances = BalanceService(
      entries: entries,
      accounts: AccountRepository(const [
        Account('cash', '現金', AccountKind.cash, 100000),
      ]),
      holdings: HoldingRepository(const [], moveOf: (_) => null)
        ..replay(const [], today: today),
      market: MarketDataRepository(),
      cache: cache,
      today: () => today,
    );
    int read() {
      cache.forget({Topic.entries});
      return balances.balance('cash');
    }

    entries.add(spend(0));
    expect(read(), 99900);
    entries.addAll([for (var i = 1; i <= 70; i++) spend(i, amount: 10)]);
    expect(read(), 99200);
    entries.add(spend(200, amount: 1));
    expect(read(), 99199);
  });
}
