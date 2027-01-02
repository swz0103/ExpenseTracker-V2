import 'dart:io';
import 'dart:math';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:storage/storage.dart';

import '../seeded_book.dart' as seeded;

/// A book in use over its real encrypted file, which can also be opened
/// from a copy of that file ([reopened]) as the app's next start would.
final class KeptBook {
  KeptBook._(this._folder, this.clock, this._key);

  /// A new book of the seeded book's accounts and categories, with a loan,
  /// a second person, another currency and a second card.
  ///
  /// A batch of more than [writeApartFrom] records is written apart.
  /// One write in [refuses] is refused, none when null.
  static Future<KeptBook> begin(
    int seed, {
    int writeApartFrom = 500,
    int? refuses,
  }) async {
    final kept = KeptBook._(
      Directory.systemTemp.createTempSync('kept-book-'),
      FixedClock(UtcInstant(DateTime.utc(2026, 9, 28, 4))),
      StorageKey.random(),
    );
    final store = kept._open(kept._file);
    final source = SqlLedgerDataSource(
      store,
      clock: kept.clock,
      writeApartFrom: writeApartFrom,
    );
    final first = await source.load();
    first.entryCommands.addAll(
      const [],
      accounts: _accounts,
      categories: _categories,
    );
    await first.settled;
    final made = await source.load();
    final refusing = kept._refusing = _RefusingSource(source, Random(seed));
    kept.ledger = refuses == null ? made : kept._over(made, refusing);
    refusing.oneIn = refuses;
    _giveRates(kept.ledger);
    return kept;
  }

  static const _accounts = [
    ...seeded.accounts,
    Account('loan', '房貸', AccountKind.loan, -900000),
    Account('ana', '小安', AccountKind.receivable, 1200),
    Account('jpy', '日圓', AccountKind.cash, 80000, currency: 'JPY'),
    Account(
      'card2',
      '卡二',
      AccountKind.card,
      -2000,
      closingDay: 31,
      dueDay: 15,
      limit: 90000,
    ),
  ];
  static final _categories = [
    ...seeded.categories,
    Category(feeCategory, 'other', 0xFF777777),
    Category('利息', 'coins', 0xFF888888),
  ];

  final Directory _folder;
  final FixedClock clock;
  final StorageKey _key;
  final _stores = <EncryptedDatabase>[];
  late final _RefusingSource _refusing;

  late final Ledger ledger;

  /// How many writes were refused.
  int get refused => _refusing.refused;

  File get _file => File('${_folder.path}/ledger.db');

  EncryptedDatabase _open(File file) {
    final store = EncryptedDatabase.open(file, _key);
    _stores.add(store);
    return store;
  }

  /// [made], a book just begun, kept through [source].
  Ledger _over(Ledger made, LedgerDataSource source) => Ledger(
    today: clock.today().asUtcMidnight,
    clock: () => clock.today().asUtcMidnight,
    accounts: made.accounts.all,
    loans: {for (final a in made.accounts.all) a.id: ?made.loanOf(a.id)},
    categories: made.categories.all,
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    dataSource: source,
  );

  /// The market is not in the file: every ledger opened is given the same.
  static void _giveRates(Ledger ledger) => ledger.holdingCommands.setMarket(
    holdings: const [],
    moves: const {},
    rates: const {'USD': 32.0, 'JPY': 0.21},
  );

  /// Waits for every write, and for the book to be read back after one
  /// refused.
  Future<void> settle() async {
    final oneIn = _refusing.oneIn;
    _refusing.oneIn = null;
    for (var i = 0; i < 5; i++) {
      await ledger.settled;
      if (oneIn == null) return;
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    _refusing.oneIn = oneIn;
  }

  /// The book as the app's next start reads it, from a copy of the file.
  Future<Ledger> reopened() async {
    final copy = '${_folder.path}/copy${_stores.length}.db';
    for (final beside in ['', '-wal', '-shm']) {
      final file = File('${_file.path}$beside');
      if (file.existsSync()) file.copySync('$copy$beside');
    }
    final opened = await SqlLedgerDataSource(
      _open(File(copy)),
      clock: clock,
    ).load();
    _giveRates(opened);
    return opened;
  }

  void end() {
    for (final store in _stores) {
      store.close();
    }
    _folder.deleteSync(recursive: true);
  }
}

/// A source that refuses some writes, as a full phone does.
final class _RefusingSource implements LedgerDataSource {
  _RefusingSource(this._source, this._random);

  final LedgerDataSource _source;
  final Random _random;

  /// One write in this many is refused; none when null.
  int? oneIn;
  var refused = 0;

  @override
  Future<Ledger> load() async {
    final ledger = await _source.load();
    KeptBook._giveRates(ledger);
    return ledger;
  }

  @override
  Future<void> keep(WriteBatch batch) {
    final oneIn = this.oneIn;
    if (oneIn == null || _random.nextInt(oneIn) > 0) return _source.keep(batch);
    refused++;
    return Future.error(const DataSourceException('full'));
  }
}
