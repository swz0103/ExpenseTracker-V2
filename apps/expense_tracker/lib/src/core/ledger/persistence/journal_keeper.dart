import 'dart:async';

import 'package:core/time/work_slice.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_postings/model/intents.dart';
import 'package:ledger_postings/model/vocabulary.dart';

import '../../diagnostics/error_log.dart';
import '../../diagnostics/error_steps.dart';
import '../journal/book_mapping.dart';
import '../journal/module_registry.dart';
import '../journal/parity.dart';
import '../journal/replay.dart';
import '../journal/valuation.dart';
import '../ledger.dart';
import '../repositories/holding_repository.dart';
import 'journal_rebuild.dart' show Owed, catchesUp, owedBatch;
import 'records_before.dart';
import 'write_batch.dart';
import 'write_scope.dart';

/// The version of the posting rules. Postings an older version posted are
/// posted afresh when the book opens: raise it when a rule changes what a
/// record posts.
const journalRules = 5;

/// How many intents one transaction posts when the whole book is posted
/// afresh: about 12 ms of a desktop's time (journal bench), so the screen
/// is drawn between them on a phone too, at a few more commits.
const journalChunk = 100;

/// Keeps the journal of postings beside the records, and checks it. When
/// the book opens, its postings are posted afresh unless they are the
/// records' own (the store's mark: this [journalRules] and the records'
/// revision); after each change kept, the changed records are posted;
/// then, in the background, the journal's sums are compared with the
/// figures the app shows. A difference is kept in the diagnostics log,
/// never shown and never in the way: nothing the person sees reads the
/// journal yet. A whole comparison that found them the same is kept in
/// the store ([PostingStore.checked]); an opening at the same rules,
/// revision, build and day compares nothing again (R138-1).
final class JournalKeeper {
  JournalKeeper({
    required this._store,
    required this._revision,
    required this._entrySeqs,
    required this._recordOf,
    required this._isOpen,
    this._busy = _never,
    this._quiet = _now,
    this._postApart,
    this._fault = _unheard,
    this._owed = _unknown,
    this.compares = true,
    this._build = 0,
    ModuleRegistry? modules,
  }) : _modules = modules ?? ModuleRegistry();

  /// The modules (their balance-sheet claims), installed once (app/modules.dart).
  final ModuleRegistry _modules;

  /// Told of each fault of the journal's work, as it is logged: a page of
  /// its tables found damaged is the data source's to act on (D102).
  final void Function(Object error) _fault;

  static void _unheard(Object error) {}

  /// What the changes after a revision kept up to another; null: unknown.
  final List<Owed>? Function(int after, int upTo) _owed;
  static List<Owed>? _unknown(int after, int upTo) => null;

  final PostingStore _store;

  /// The records' revision now.
  final int Function() _revision;

  /// Where each entry kept stands, by id: the order the records keep.
  final Map<String, int> Function() _entrySeqs;

  /// The entry kept under an id, with its place, read from the records.
  final KeptEntry? Function(String id) _recordOf;

  /// Whether the store can still be read and written: work left when the
  /// book is closed is let go.
  final bool Function() _isOpen;

  /// Whether another isolate uses the records' connection now (a write
  /// or a read apart, a posting afresh): the journal shares it, so it
  /// never posts, reads or compares while one does.
  final bool Function() _busy;

  /// Done once no other isolate uses the connection; [_busy] is asked
  /// again after, since another may have taken it meanwhile.
  final Future<void> Function() _quiet;

  static bool _never() => false;
  static Future<void> _now() async {}

  /// Posts the whole book afresh off this isolate, from the records as
  /// kept, given the stocks held from the start, and keeps the mark of
  /// the records' revision last; none (tests in memory) posts it here.
  final Future<ReplayReport> Function(List<Holding> start)? _postApart;

  /// The build of the app (`currentBuild`, the `APP_BUILD` define): a
  /// whole comparison is kept as made by it. 0, a build made by hand or
  /// a test's, is not known: its every opening compares the whole book.
  final int _build;

  /// How many whole comparisons this keeper ran: what an opening the
  /// store kept as compared saves is counted, not timed (R138-1).
  int get wholeCompares => _wholeCompares;
  var _wholeCompares = 0;

  /// Whether the journal is compared with the figures the app shows
  /// after it changes: as the app keeps it; a bench timing the posting
  /// alone leaves it out.
  final bool compares;

  var _chain = Future<void>.value();
  var _queued = 0;
  Ledger? _ledger;
  Journal? _journal;
  late BookMapping _mapping;
  final _accounts = <String, Account>{};
  final _categories = <String, Category>{};
  List<Holding> _start = const [];

  /// What a record changed or taken away was, its new version not saying:
  /// the purchase a refund gave back, the stock a trade was of.
  final _before = RecordsBefore();
  ParityScope? _wanted;
  var _checking = false;

  /// What the last comparison found; null before one finished.
  Parity? get lastParity => _last;
  Parity? _last;

  /// What the last posting afresh found; null when the book opened with
  /// its postings up to date.
  ReplayReport? get lastReplay => _replay;
  ReplayReport? _replay;

  /// Done once everything asked so far is done, and what that asked in
  /// turn (a comparison after a change).
  Future<void> get settled async {
    for (;;) {
      final waiting = _chain;
      await waiting;
      if (identical(waiting, _chain)) return;
    }
  }

  /// The journal's sums, as the comparison reads them.
  BookReader get reader {
    final contributions = _modules.contributions;
    BookReader read() =>
        BookReader(_store, _journal!.accounts, contributions, homeCurrency);
    final valuer = appValuer(
      holdings: _ledger!.holdings,
      market: _ledger!.marketData,
    );
    _modules.bind(valuer: valuer, reader: read);
    return read();
  }

  /// Takes up [ledger], just opened: posts the book afresh when its
  /// postings are not the records' own, then compares everything, unless
  /// the store keeps that it was compared as it is ([_compared]).
  /// [posted] is the posting afresh already under way as the book was
  /// read (decision D51: the book decoded once), what it found when done;
  /// null when it posted nothing.
  ///
  /// The accounts, categories and starting stocks are taken here, as the
  /// book was read, not once [posted] is done: a change kept meanwhile is
  /// then told apart from what the journal holds (r14 F1).
  void open(Ledger ledger, {Future<ReplayReport?>? posted}) {
    _ledger = ledger;
    _accounts
      ..clear()
      ..addEntries(ledger.accounts.all.map((a) => MapEntry(a.id, a)));
    _categories
      ..clear()
      ..addEntries(ledger.categories.all.map((c) => MapEntry(c.id, c)));
    _start = (ledger.holdings as HoldingRepository).start;
    // Exception to as-of-today: every refund and trade kept, whatever its
    // day, is remembered.
    _before.take(ledger.entries.all);
    var whole = true;
    _then(() async => whole = await _open(posted), () {
      if (whole) _wantAll();
    }, ErrorSteps.journalUpdate);
  }

  /// Brings the journal up to date with [batch], just kept.
  void kept(WriteBatch batch) {
    if (batch.onlyDrafts || batch.isEmpty) return;
    final revision = _revision();
    var scope = everything;
    _then(
      () async => scope = await _apply(batch, revision),
      () => _want(scope),
      ErrorSteps.journalUpdate,
    );
  }

  /// Runs [step] after what is queued, then asks for a check; a fault is
  /// kept in the log as [what], and leaves the journal to be posted
  /// afresh at the next opening (its mark is not moved).
  void _then(Future<void> Function() step, void Function() then, String what) {
    _queued++;
    _chain = _chain.then((_) async {
      try {
        while (_blocked) {
          await _quiet();
        }
        await step();
        then();
      } on Object catch (error, stack) {
        // The book closed (locked, left): what was left is let go, the
        // mark not moved, so it is posted afresh at the next opening.
        if (error is! _Closed) {
          ErrorLog.instance.record(what, error, stack);
          // Not the records' own now: nothing more is posted on it, nor
          // its mark moved past what it lacks (PRF-06), until it opens.
          _journal = null;
          _fault(error);
        }
      } finally {
        _queued--;
      }
      _checkWhenIdle();
    });
  }

  /// Brings the journal up to the records; whether the whole book is to
  /// be compared then.
  Future<bool> _open(Future<ReplayReport?>? posted) async {
    var afresh = false;
    if (posted != null) {
      try {
        if (await posted case final report?) {
          _replay = report;
          afresh = true;
        }
      } on Object catch (error, stack) {
        // The mark is not moved: the book is posted afresh below.
        ErrorLog.instance.record(ErrorSteps.journalUpdate, error, stack);
        _fault(error);
      }
      while (_blocked) {
        await _quiet();
      }
    }
    _remap();
    final tree = AccountTree([..._store.accounts(), ..._mapping.tree]);
    _journal = Journal(
      registry: registryFor(() => _mapping),
      accounts: tree,
      store: _store,
      source: (id) => switch (_recordOf(id.value)) {
        final kept? => _mapping.map(kept.entry, kept.seq).intent,
        null => null,
      },
    );
    final revision = _revision();
    final mark = _store.mark;
    if (mark == (rules: journalRules, revision: revision)) {
      return afresh || !_compared(revision);
    }
    // Behind by changes noted as they were kept (stopped between a save
    // and its posting): those alone posted, not the book (PRF-08).
    final owed = mark?.rules == journalRules
        ? _owed(mark!.revision, revision)
        : null;
    if (owed != null && catchesUp(owed)) {
      try {
        await _apply(owedBatch(owed, (id) => _recordOf(id)?.entry), revision);
        return true;
      } on _Closed {
        rethrow;
      } on Object catch (error, stack) {
        // Caught up by the same work every time: should it fail, it would
        // fail at every opening. Posted afresh instead (review 126 LOW-2).
        ErrorLog.instance.record(ErrorSteps.journalUpdate, error, stack);
      }
    }
    await _rebuild(revision);
    return true;
  }

  /// Whether the store keeps a whole comparison that found the journal
  /// and the records the same, as they are now: at [revision], under
  /// these rules, by this build, today. Comparing again would find
  /// nothing new, so this is not sampling (ADR-0014 point 2); any of the
  /// four changed, the whole book is compared. Today counts since what
  /// the app shows is as of today (a 預定 entry's day come, a price).
  bool _compared(int revision) =>
      _build != 0 && _store.checked == _checkOf(revision);

  JournalCheck _checkOf(int revision) {
    final today = _ledger!.today;
    return (
      rules: journalRules,
      revision: revision,
      build: _build,
      day: today.year * 10000 + today.month * 100 + today.day,
    );
  }

  void _remap() => _mapping = BookMapping(
    accounts: _accounts.values,
    categories: _categories.values,
    start: _start,
    entryById: (id) => _ledger?.entries.byId(id),
    refundsOf: (id) => _ledger?.entries.refundsOf(id) ?? const [],
  );

  /// Posts the whole book afresh, as of [revision]: off this isolate when
  /// the store can ([_postApart]), the tree then read back; else here,
  /// from the records as the ledger holds them.
  Future<void> _rebuild(int revision) async {
    final apart = _postApart;
    if (apart != null) {
      while (_blocked) {
        await _quiet();
      }
      _replay = await apart(_start);
      while (_blocked) {
        await _quiet();
      }
      _store.accounts().forEach(_journal!.accounts.put);
      return;
    }
    final ledger = _ledger!;
    final seqs = _entrySeqs();
    _replay = await replayBook(
      mapping: _mapping,
      journal: _journal!,
      store: _store,
      entries: [
        // Exception to as-of-today: the journal posts every record, a
        // 預定 one at its own day; what counts today is read up to today.
        for (final e in ledger.entries.all)
          if (seqs[e.id] case final seq?) (entry: e, seq: seq),
      ],
      chunk: journalChunk,
      pause: _slicer(),
    );
    _store.transaction(
      () => _store.keepMark((rules: journalRules, revision: revision)),
    );
  }

  /// Brings the journal up to date with [batch], kept as of [revision];
  /// what of the book the check after it compares ([scopeOfWrite]).
  Future<ParityScope> _apply(WriteBatch batch, int revision) async {
    final journal = _journal;
    if (journal == null) return everything;
    final streams = <String>{};
    final gone = <IntentId>[];
    final intents = <LedgerIntent>[];
    final records = <IntentId, Entry>{};
    var remap = batch.categories.isNotEmpty;
    // An account whose currency or kind changed changes how every record
    // on it posts (its money, a card's bills): the whole book is posted
    // afresh (r9 break 9).
    var restate = false;
    for (final a in batch.accounts) {
      final was = _accounts[a.id];
      _accounts[a.id] = a;
      remap = true;
      if (was != null && (was.currency != a.currency || was.kind != a.kind)) {
        restate = true;
      }
      if (was != null && !sameSchedule(was, a)) {
        streams.add(Streams.instalments(moneyAccount(a.id)));
      }
      if (was?.opening != a.opening) {
        if (a.opening != 0) {
          intents.add(
            OpeningBalance(
              id: BookMapping.openingId(a.id),
              seq: 0,
              account: moneyAccount(a.id),
              amount: a.opening,
            ),
          );
        } else if (was != null) {
          gone.add(BookMapping.openingId(a.id));
        }
      }
    }
    for (final c in batch.categories) {
      _categories[c.id] = c;
    }
    for (final (collection, key) in batch.dropped) {
      switch (collection) {
        case Collection.entry:
          gone.add(IntentId(key));
        case Collection.account:
          if (_accounts.remove(key) != null) {
            gone.add(BookMapping.openingId(key));
            remap = true;
          }
        case Collection.category:
          remap |= _categories.remove(key) != null;
        case _:
          break;
      }
    }
    if (remap) {
      _remap();
      _mapping.tree.forEach(journal.accounts.put);
    }
    void post(Entry e, int seq) {
      final mapped = _mapping.map(e, seq);
      mapped.accounts.forEach(journal.accounts.put);
      intents.add(mapped.intent);
      records[mapped.intent.id] = e;
    }

    for (final e in batch.entries) {
      final seq = _recordOf(e.id)?.seq;
      if (seq == null) continue; // taken away by a later change, kept since
      post(e, seq);
    }
    final also = _before.change(
      batch,
      (id) => _ledger?.entries.refundsOf(id) ?? const [],
    );
    for (final id in also.refunds) {
      if (_recordOf(id) case final kept?) post(kept.entry, kept.seq);
    }
    void mark() {
      _store.keepAccounts(journal.accounts.all);
      _store.keepMark((rules: journalRules, revision: revision));
    }

    // What each record was posted as, read before it is posted again.
    final touched = {...gone, for (final i in intents) i.id};
    final reads = touched.length <= scopeReadsUpTo;
    final before = reads ? _postingsOf(touched) : null;
    final unknownGone = reads && _unknownGone(batch);
    // Past the reads, a record already posted rewritten: what it was is
    // not known (review 126 LOW-1).
    final rewritten = !reads && touched.any((id) => _store.intent(id) != null);
    // Written whole: no follower left as it was (stale), which would
    // leave postings the records no longer say.
    bool whole(JournalResult r) => r is Written && r.report.stale.isEmpty;
    var sound = !restate;
    for (final id in gone) {
      final r = journal.delete(id);
      sound &= whole(r) || r is IntentNotFound;
    }
    for (final stream in streams) {
      sound &= whole(journal.rematerialise(stream));
    }
    while (sound) {
      final r = journal.putAll(intents, also: mark);
      if (whole(r)) break;
      if (r is Written) {
        // The mark was not moved past the stale followers.
        sound = false;
        break;
      }
      final refused = r as JournalRefusal;
      final at = intents.indexWhere((i) => i.id == refused.intent);
      final entry = records[refused.intent];
      // An old sale oversold when it is written again: posted as its
      // holdings read it today, as when the book is posted afresh.
      if (at >= 0 &&
          entry != null &&
          refused is RuleRejected &&
          refused.code == Refusals.oversold &&
          intents[at] is! OutOfHoldings) {
        intents[at] = _mapping.outOfHoldings(entry, intents[at]);
        continue;
      }
      sound = false;
    }
    // A change the journal could not take as it is (a later trade of its
    // stock refused, a follower the records no longer hold, an account's
    // currency or kind changed): the whole book is posted afresh.
    if (!sound) {
      await _rebuild(revision);
      return everything;
    }
    return scopeOfWrite(
      batch,
      postings: before == null ? null : [...before, ..._postingsOf(touched)],
      unknownGone: unknownGone,
      accounts: _accounts.values,
      formerCodes: also.codes,
      rewritten: rewritten,
    );
  }

  /// The postings of [ids] as the journal holds them now.
  List<Posting> _postingsOf(Set<IntentId> ids) => [
    for (final id in ids) ..._store.postingsOfIntent(id),
  ];

  /// Whether an entry [batch] took away was not in the journal.
  bool _unknownGone(WriteBatch batch) => batch.dropped.any(
    (d) => d.$1 == Collection.entry && _store.intent(IntentId(d.$2)) == null,
  );

  void _wantAll() => _want(everything);

  void _want(ParityScope scope) => _wanted = widen(_wanted, scope);

  /// Compares once nothing else is queued and the ledger's own writes
  /// have all been kept, so both sides say the same book.
  void _checkWhenIdle() {
    if (!compares || _queued > 0 || _checking || _wanted == null) return;
    _checking = true;
    _queued++;
    _chain = _chain.then((_) async {
      try {
        await _check();
      } on Object catch (error, stack) {
        // Closed under it: compared again after the next opening.
        if (error is! _Closed) {
          ErrorLog.instance.record(ErrorSteps.journalParity, error, stack);
          _fault(error);
        }
      } finally {
        _queued--;
        _checking = false;
      }
    });
  }

  Future<void> _check() async {
    final ledger = _ledger;
    final scope = _wanted;
    if (ledger == null || scope == null || _journal == null) return;
    await ledger.settled;
    while (_blocked) {
      await _quiet();
    }
    if (_queued > 1) return; // more changes to take first; they ask again
    _wanted = null;
    final revision = ledger.revision;
    final kept = _revision();
    if (scope == everything) _wholeCompares++;
    final parity = await checkParity(
      today: (
        day: ledger.today,
        entries: ledger.entries,
        accounts: ledger.accounts,
        holdings: ledger.holdings,
        balances: ledger.balanceService,
        reports: ledger.reportService,
        statements: ledger.statementService,
        categories: ledger.categories,
      ),
      reader: reader,
      scope: scope,
      shapes: _replay?.shapes ?? const {},
      unposted: _replay?.unposted ?? const [],
      pause: _slicer(),
    );
    if (ledger.revision != revision || !_isOpen()) {
      // The book changed while it was compared: compared again once that
      // change is kept.
      _want(scope);
      return;
    }
    _last = parity;
    if (parity is OutOfParity) {
      final figures = {for (final d in parity.differences) d.figure.name};
      ErrorLog.instance.record(
        ErrorSteps.journalParity,
        // Exception to error data: the names of the book's figures.
        StateError('figures differ: ${figures.join(', ')}'),
      );
    } else if (scope == everything) {
      await _keepCompared(kept);
    }
  }

  /// Keeps that the whole book was compared as of [revision] and found
  /// the same, unless the journal moved meanwhile ([_compared]).
  Future<void> _keepCompared(int revision) async {
    if (_build == 0) return;
    while (_blocked) {
      await _quiet();
    }
    if (_revision() != revision ||
        _store.mark != (rules: journalRules, revision: revision)) {
      return;
    }
    _store.transaction(() => _store.keepChecked(_checkOf(revision)));
  }

  /// A pause that lets the screen draw once [workSlice] has passed
  /// since the last one, and otherwise none.
  ///
  /// After any pause the store is ready again ([_blocked]) before the work
  /// goes on: no write apart running, the book not closing.
  Future<void> Function() _slicer() {
    final watch = Stopwatch()..start();
    return () async {
      if (watch.elapsed < workSlice) return;
      await Future<void>.delayed(Duration.zero);
      while (_blocked) {
        await _quiet();
      }
      watch.reset();
    };
  }

  /// Whether another isolate uses the store now; throws [_Closed] once
  /// the book is closing or closed. Asked in a loop, `while (_blocked)
  /// await _quiet();`, so that what follows the loop, up to the next
  /// await, has the store to itself: the check and the work run with
  /// nothing else on this isolate in between (a backup waiting for the
  /// same moment may take the store first; then this waits again).
  bool get _blocked {
    if (!_isOpen()) throw const _Closed();
    return _busy();
  }
}

/// The book closed under the journal's work in the background.
final class _Closed implements Exception {
  const _Closed();
}
