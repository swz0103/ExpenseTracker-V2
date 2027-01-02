// Exception to ledger words: a new book's first categories and accounts
// are written as data, and the diagnostics log is labelled in words.
// The rows of a change are made by batch_rows.dart, the records naming
// a category by name noted by category_names.dart, a backup's rows checked
// by restore_check.dart; the market's rows are fetched and kept by
// market_sync.dart.

import 'dart:async' show FutureOr;

import 'package:core/app_core.dart';
import 'package:core/time/work_slice.dart';
import 'package:core/fx/dated_figures.dart' show MarketHistory;
import 'package:market/market_data.dart';
import 'package:storage/storage.dart';

import 'batch_rows.dart';
import 'board_answers.dart';
import 'book_migrations.dart';
import 'category_names.dart';
import 'book_opening.dart';
import 'market_rows.dart';
import 'market_sync.dart';
import 'damage_report.dart';
import 'opening_apart.dart';
import 'ledger_data_source.dart';
import '../repositories/book_settings_repository.dart';
import '../ledger.dart';
import 'codec/category_refs.dart';
import 'quarantine.dart';
import 'renamed_starters.dart';
import 'restore_check.dart';
import 'upgrade_backup.dart';
import 'trash_clock_kept.dart';
import 'codec/book_settings_json.dart';
import '../../diagnostics/performance_monitor.dart';
import '../../diagnostics/error_log.dart';
import '../../diagnostics/error_steps.dart';
import '../../diagnostics/app_fault.dart';

/// The collection of the last closing prices and rate board, kept so holdings
/// and foreign accounts are valued offline.
const _market = marketShelf;

/// Up to this many rows a book is read and decoded here, on the screen's
/// isolate (less than a frame); above it, on a worker
/// ([EncryptedDatabase.workApart]), as it is brought up there.
const _decodeApart = bringUpApartFrom;

/// How many rows a book is read at a time when it opens.
const readPage = 5000;

/// From this many records a change is written on a worker isolate
/// ([EncryptedDatabase.writeApart]): a merchant renamed on every entry,
/// categories merged, an import. Fewer, it is written at once, as a
/// single save is (well under a frame: storage's README).
const writeApartFrom = 500;

/// The book kept in the encrypted ledger: each of the screens' records a
/// row of JSON, written as the [Ledger] hands over each change.
///
/// Opening reads row by row: a row this version cannot read is set aside
/// ([quarantined]), kept on disk as it is and never written over, and
/// the rest of the book opens. A book kept by an earlier version is first
/// brought up (book_migrations.dart), only once [beforeUpgrade] has kept a
/// copy of it ([bringUp]).
final class SqlLedgerDataSource implements LedgerDataSource {
  SqlLedgerDataSource(
    this._store, {
    this._clock = const SystemClock(),
    MarketDataGateway? market,
    this._boardAnswers,
    this._readPage = readPage,
    this._writeApartFrom = writeApartFrom,
    this.beforeUpgrade,
  }) : _gateway = market;

  /// Told of damage found in the tables of a journal of postings an
  /// earlier version kept, as it is let go ([journalLetGo]): the book is
  /// made again from its records.
  final journalDamage = DamageReport();

  final EncryptedDatabase _store;

  /// The app's one clock, and the trash's count that goes by it.
  final Clock _clock;
  late final _trash = BookTrashCount(_store, _whenQuiet, _clock);

  /// How many rows are read at a time when the book opens.
  final int _readPage;

  /// From how many records a change is written apart ([writeApartFrom]).
  final int _writeApartFrom;

  /// Where closing prices and rates come from; none in tests.
  final MarketDataGateway? _gateway;

  /// Which stocks the quote board has answered for ([MarketSync]).
  final BoardAnswers? _boardAnswers;

  /// Fetches the closes and the board and keeps them in the market rows.
  late final _marketSync = MarketSync(
    _store,
    _gateway,
    whenQuiet: _whenQuiet,
    clock: _clock,
    answers: _boardAnswers,
  );

  /// Keeps a copy of the book as it is, before a book kept by an earlier
  /// version is brought up; none in tests. A copy that cannot be kept
  /// keeps the book from being brought up: [bringUp] says why, and
  /// [load] refuses the book until the person decides.
  final Future<UpgradeBackup> Function()? beforeUpgrade;

  /// Which category each id stands for, as the records are read and kept.
  final _refs = CategoryRefs();

  /// The rows set aside as the book was last opened, in the order kept.
  List<QuarantinedRow> get quarantined => _aside.rows;
  final _aside = Quarantine();

  /// The categories the book last opened was found to call otherwise than
  /// it was given them ([renamedStarters]), shown so and not written: told,
  /// then kept (`CategoryCommands.keepStanding`), else found again at the
  /// next opening.
  List<Reconnected> reconnected = const [];

  /// The records kept naming a category by name ([NamedByName]).
  late final _names = NamedByName(_store, _aside, _refs);

  /// The rows each change is made into ([BatchRows]).
  late final _rows = BatchRows(_store, _clock, _refs, _aside, _names, _trash);

  /// The exchanges, for a holding's daily closes; none in tests and the
  /// preview.
  MarketDataGateway? get gateway => _gateway;

  /// How long the closes and rates fetched stand before the exchanges are
  /// asked again.
  static const marketGap = MarketDataGateway.refreshGap;

  DateTime _today() => _clock.today().asUtcMidnight;

  @override
  Future<Ledger> load() => PerformanceMonitor.instance.timeLoad(() async {
    try {
      return await _load();
    } on StateError catch (error) {
      throw DataSourceException(error);
    }
  });

  /// Brings the book up to this version before it is read: a new one is
  /// given its first records, one of an earlier version goes through the
  /// steps it lacks, once [beforeUpgrade] has kept a copy of it, or not
  /// when the person chose [withoutBackup]. A book opened before is never
  /// given records again, even when the person removed every account.
  ///
  /// The copy that could not be kept, the book left as it was; null once
  /// the book is at this version (or later).
  Future<UpgradeBackupFailed?> bringUp({bool withoutBackup = false}) async {
    switch (await _whenQuiet(() => standingOf(_store))) {
      case BookStanding.fresh:
        await _whenQuiet(_start);
      case BookStanding.behind:
        if (!withoutBackup) {
          if (await beforeUpgrade?.call() case final UpgradeBackupFailed no) {
            return no;
          }
        }
        await _whenQuiet(() => bringUpOpened(_store, today: _today()));
      case BookStanding.current || BookStanding.ahead:
        break;
    }
    return null;
  }

  Future<Ledger> _load() async {
    final watch = Stopwatch()..start();
    _aside.clear();
    _names.clear();
    // Never read a book left behind: the copy before its upgrade was not
    // kept, and the person has not chosen to go on without it.
    if (await bringUp() case final no?) throw UpgradeHeld(no);
    final today = _today();
    final expiry = await _trash.read();
    final renamed = await _whenQuiet(() => renamedStarters(_store));
    final DecodedBook book;
    OpeningWorked? worked;
    if (_store.count > _decodeApart) {
      (:book, :worked) = await openBookApart(
        _store,
        whenQuiet: _whenQuiet,
        today: today,
        expiry: expiry,
        renamed: renamed,
      );
      if (worked.helperFault case final fault?) {
        // Opened all the same, later: the second worker's half was decoded
        // on the first. Exception to error data: what describe kept of it.
        ErrorLog.instance.record(ErrorSteps.openingHelper, StateError(fault));
      }
    } else {
      book = decodeBook(
        standingIn(await rowsByShelf(_store, page: _readPage), renamed),
        expiry: expiry,
        today: today,
      );
      if (book.expired.isNotEmpty) {
        await _whenQuiet(
          () => _store.write(
            (w) => _apply(w, book.expired),
            counts: book.expiredCounts,
          ),
        );
      }
    }
    for (final row in book.aside) {
      _aside.adopt(row);
    }
    book.namesOf.forEach(_names.found);
    _refs.fill(book.categoryNames);
    reconnected = reconnectedIn(book, renamed);
    // The book's market already has the months long gone as one day row
    // each, folded on its worker; the fold is kept later,
    // never waited on here.
    final market = readMarketRows(book.market);
    _keepFold(book.marketFolds);
    final ledger = Ledger(
      today: today,
      clock: _today,
      accounts: book.accounts,
      loans: book.loans,
      categories: book.categories,
      entries: book.entries,
      entryPlaces: book.entryPlaces,
      holdings: holdingsOf(market),
      budgets: book.budgets,
      recurring: book.recurring,
      goals: book.goals,
      captures: book.captures,
      rates: market.rates,
      sellRates: market.sellRates,
      moves: movesOf(market),
      quotedOn: market.quotedOn,
      quoteDays: quoteDaysOf(market),
      typedQuotes: typedCodesOf(market),
      history: datedOfMarket(market),
      trash: book.trash,
      trashClock: _trash.clock,
      receipts: book.receipts,
      drafts: book.drafts,
      settings: BookSettingsRepository(
        broker: brokerSettingsKept(book.settings[brokerSettingId]),
        autoFixes: autoFixesKept(book.settings[autoFixSettingId]),
        stockNames: stockNamesKept(book.settings[stockNamesSettingId]),
      ),
      readHoldings: book.holdings,
      dataSource: this,
    );
    if (!_aside.isEmpty) {
      ErrorLog.instance.record(
        ErrorSteps.bookOpen,
        StateError('${_aside.rows.length} rows set aside'),
      );
    }
    _letJournalGo();
    lastOpening = (
      us: watch.elapsedMicroseconds,
      workerUs: worked?.us,
      split: worked?.split ?? false,
    );
    return ledger;
  }

  /// Keeps [fold], the months long gone of the market folded into a row
  /// each (`foldedMarket`), once no other isolate uses the store: after
  /// the opening, never on its way, as letting go of an old
  /// journal can hold the store for seconds. The rows changed since
  /// it was worked out, it is left to the next opening
  /// (`foldStillApplies`). Done when it is kept or left ([folding]).
  void _keepFold(({List<RowChange> changes, Map<String, String> from}) fold) {
    if (fold.changes.isEmpty) return;
    folding =
        _whenQuiet(() {
          if (!foldStillApplies(fold.from, _store.rows(shelf: _market))) return;
          _store.write((w) => _apply(w, fold.changes), counts: false);
        }).catchError((Object error, StackTrace stack) {
          // The fold is only a smaller table: the next opening tries again.
          ErrorLog.instance.record(ErrorSteps.marketRead, error, stack);
        });
  }

  /// Lets go of a journal of postings an earlier version kept, and gives
  /// its room back, on a worker once the store is free, after the opening,
  /// never on its way (the app keeps none):
  /// `EncryptedDatabase.letGoJournalApart`. A failure is logged and tried
  /// again at the next opening; a page found damaged is told
  /// ([journalDamage]). Done when it is let go or left
  /// ([journalLetGo]).
  void _letJournalGo() {
    journalLetGo =
        _whenQuiet(() async {
          if (_store.holdsJournal) await _store.letGoJournalApart();
        }).catchError((Object error, StackTrace stack) {
          ErrorLog.instance.record(ErrorSteps.journalLetGo, error, stack);
          if (EncryptedDatabase.damageIn(error)) journalDamage(error);
        });
  }

  /// Done once the journal an earlier version kept is let go or left
  /// ([_letJournalGo]); at once when none was.
  Future<void> journalLetGo = Future.value();

  /// Done once the market's fold the last [load] found is kept or left
  /// ([_keepFold]); at once when it found none.
  Future<void> folding = Future.value();

  /// How long the last [load] took, and how much of it the book's worker
  /// spent reading it (null when it was read here, a small book), in
  /// microseconds: what is left is starting the worker, handing the book
  /// back and making the ledger of it, the part the screen's isolate
  /// waits on or does (open_gate_test.dart); and whether the worker had
  /// half of the entries decoded on a second one (`openingWork`). Null
  /// before a load.
  ({int us, int? workerUs, bool split})? lastOpening;

  /// Applies [changes] through [w].
  static void _apply(RowWriter w, List<RowChange> changes) =>
      changes.forEach(w.apply);

  /// [changes] and the [meta] beside them, in one transaction on a worker.
  /// Static, so the closure sent there carries them, never `this`.
  static Future<void> Function(ApartStore) _writingWith(
    List<RowChange> changes,
    Map<String, int> meta, {
    required bool counts,
  }) =>
      (store) async => store.writeWith((w) {
        meta.forEach(w.setMeta);
        _apply(w, changes);
      }, counts: counts);

  /// Gives a ledger just made its first categories, and a cash and a bank
  /// account, so the first entry can be written at once; and notes that
  /// it is at this version, in the same write.
  void _start() {
    _write(
      WriteBatch(categories: starterCategories(), accounts: starterAccounts()),
      also: markCurrent,
    );
  }

  @override
  Future<void> keep(WriteBatch batch) async {
    try {
      // A category made or renamed reads the records naming it as the
      // change is written (NamedByName.claim): such a change is written at
      // once.
      if (_sizeOf(batch) >= _writeApartFrom && _names.claimed(batch).isEmpty) {
        await _writeApart(batch);
      } else {
        // A backup reading the book on a worker holds the store for that
        // read: the change is written once it is done, never into
        // the middle of it, and before another can start.
        await _whenQuiet(() => _write(batch));
      }
    } on Object catch (error) {
      throw DataSourceException(error);
    }
  }

  static int _sizeOf(WriteBatch batch) =>
      batch.accounts.length +
      batch.categories.length +
      batch.entries.length +
      batch.budgets.length +
      batch.recurring.length +
      batch.goals.length +
      batch.captures.length +
      batch.trash.length +
      batch.receipts.length +
      batch.dropped.length +
      batch.drafts.length;

  /// Runs [then] once no other isolate uses the store (a write apart, or
  /// a backup's read), in the same turn as the last look at it: nothing,
  /// a backup starting included, comes between the look and [then].
  /// The one way a change of the open book reaches the store.
  Future<T> _whenQuiet<T>(FutureOr<T> Function() then) async {
    while (_store.busyApart) {
      await _store.idle;
    }
    // [then] starts here, in this turn; a write apart is awaited whole.
    return await then();
  }

  /// Writes [batch] at once, in one transaction, with what [also] adds.
  void _write(WriteBatch batch, {void Function(RowWriter writer)? also}) {
    final after = <void Function()>[];
    _store.write((w) {
      for (final _ in _rows.fill(
        batch,
        put: w.put,
        putAt: w.putAt,
        move: w.move,
        drop: w.drop,
        after: after,
        claim: w,
      )) {}
      also?.call(w);
      _trash.keepWith(batch, w);
    }, counts: !batch.onlyDrafts);
    for (final note in after) {
      note();
    }
  }

  /// Writes [batch] on a worker isolate: its rows are made here a
  /// slice at a time, the screen drawn between slices ([workSlice]), then
  /// kept in one transaction apart; what this notes of them follows once
  /// they are kept, a slice at a time too.
  Future<void> _writeApart(WriteBatch batch) async {
    final changes = <RowChange>[];
    final after = <void Function()>[];
    final watch = Stopwatch()..start();
    Future<void> breathe() async {
      if (watch.elapsed < workSlice) return;
      await Future<void>.delayed(Duration.zero);
      watch.reset();
    }

    final rows = _rows
        .fill(
          batch,
          put: (shelf, id, body) => changes.add(RowChange.put(shelf, id, body)),
          putAt: (shelf, id, body, seq) =>
              changes.add(RowChange.putAt(shelf, id, body, seq)),
          move: (from, shelf, id, body) =>
              changes.add(RowChange.move(from, shelf, id, body)),
          drop: (shelf, id) => changes.add(RowChange.drop(shelf, id)),
          after: after,
        )
        .iterator;
    // A record's rows are made from what the store keeps of it (its
    // unknown fields, where it stood), so each is made while no worker
    // has the store, in the turn of the last look at it: a backup's read
    // or an old journal being let go is waited for, not failed on.
    while (_store.busyApart
        ? await _whenQuiet(rows.moveNext)
        : rows.moveNext()) {
      await breathe();
    }
    // The trash's count of time goes in the same transaction as the
    // rows: a stop part way never keeps one without the other.
    final meta = _trash.metaFor(batch);
    await _whenQuiet(
      () => _store.writingApart(
        _writingWith(changes, meta, counts: !batch.onlyDrafts),
      ),
    );
    for (final note in after) {
      note();
      await breathe();
    }
  }

  /// Throws a [FormatException] for a book restored into [staging] whose
  /// categories are on a loop of parents ([checkRestoredBook]).
  static void checkRestored(EncryptedDatabase staging, {bool partly = false}) =>
      checkRestoredBook(staging, partly: partly);

  /// The shelves this version reads ([knownShelves]).
  static Set<String> get shelvesRead => knownShelves;

  /// Throws a [FormatException] naming the row for a record this app
  /// cannot read or no version of it would write; lets a later version's
  /// row through ([checkRow]).
  static void check(String collection, String id, String body) =>
      checkRow(collection, id, body);

  // Market data: fetched and kept by [MarketSync].

  /// The closes and board last fetched, for `HoldingCommands.setMarket`.
  ({
    List<Holding> holdings,
    Map<String, double> moves,
    Map<String, double> rates,
    Map<String, double> sellRates,
    DateTime? quotedOn,
    Map<String, DateTime> days,
    Set<String> typed,
    MarketHistory history,
  })
  market() => _marketSync.market();

  /// See [MarketSync.typeClose].
  Future<void> typeClose(String code, double price) =>
      _marketSync.typeClose(code, price);

  /// See [MarketSync.refreshRates].
  Future<bool> refreshRates() => _marketSync.refreshRates();

  /// See [MarketSync.refreshQuotes].
  Future<bool> refreshQuotes(
    Iterable<String> codes, {
    double? Function(String code, DateTime? day) reshapedBy =
        MarketSync.neverReshaped,
  }) => _marketSync.refreshQuotes(codes, reshapedBy: reshapedBy);

  /// See [MarketSync.keepPastCloses].
  Future<bool> keepPastCloses(
    String code,
    Iterable<(DateTime, double)> closes, {
    double? Function(String code, DateTime? day) reshapedBy =
        MarketSync.neverReshaped,
  }) => _marketSync.keepPastCloses(code, closes, reshapedBy: reshapedBy);

  /// See [MarketSync.unquoted].
  List<String> get unquoted => _marketSync.unquoted;

  /// See [MarketSync.exchangesUnreachable].
  bool get exchangesUnreachable => _marketSync.exchangesUnreachable;

  /// See [MarketSync.doubtfulCloses].
  List<String> get doubtfulCloses => _marketSync.doubtfulCloses;

  /// See [MarketSync.doubtfulRates].
  List<String> get doubtfulRates => _marketSync.doubtfulRates;
  set doubtfulRates(List<String> codes) => _marketSync.doubtfulRates = codes;
}

/// A book kept by an earlier version was not opened: the copy kept before
/// bringing it up could not be written ([SqlLedgerDataSource.bringUp]).
final class UpgradeHeld implements AppFault {
  const UpgradeHeld(this.failure);

  final UpgradeBackupFailed failure;

  @override
  String toString() => 'UpgradeHeld(${failure.problem.name})';
}
