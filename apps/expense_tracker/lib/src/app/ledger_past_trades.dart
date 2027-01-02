import 'package:flutter/foundation.dart' show compute;
import 'package:ledger_investments/ledger_investments.dart';

import '../core/ledger/ledger.dart';
import '../core/ledger/ledger.dart' as order show newestFirst;
import '../core/ledger/repositories/market_data_repository.dart'
    show ListsStocks;
import '../core/platform/unpacked.dart';
import '../features/backup/model/backup_manager.dart';

/// The names of the stocks [ledger] has, by code: those that say more than
/// the code does.
Map<String, String> namesHeld(Ledger ledger) => {
  for (final h in ledger.holdings.every)
    if (h.name.isNotEmpty && h.name != h.code) h.code: h.name,
};

/// 過往投資 over the app's [ledger] ([PastTrades]): its trades are entries
/// of the built-in account `pastInvestmentsId`, beside them the splits
/// they have been through, kept by [keep] and [catchUp] alone.
final class LedgerPastTrades implements PastTrades {
  const LedgerPastTrades(this.ledger, {this.listed, this.files});

  final Ledger ledger;

  /// Where every listed stock's name comes from; none in the preview.
  final ListsStocks? listed;

  /// Where statements are chosen; none in the preview.
  final BackupManager? files;

  // Exception to as-of-today: the trades written, listed to be changed.
  Iterable<Entry> get _past => ledger.entries.ofAccount(pastInvestmentsId);

  @override
  List<Entry> get written => [
    for (final e in _past)
      if (!isKeptSplit(e)) e,
  ]..sort(order.newestFirst(ledger.entries));

  @override
  List<Entry> splitsOf(String code) => _splitsOf(ledger, code);

  static List<Entry> _splitsOf(Ledger ledger, String code) => [
    // Exception to as-of-today: those kept, to be put in place of others.
    for (final e in ledger.entries.ofHolding(code))
      if (isKeptSplit(e)) e,
  ]..sort((a, b) => a.date.compareTo(b.date));

  @override
  int sharesOf(String code) => pastSharesHeld([
    for (final e in countedOn(ledger.entries.ofHolding(code), ledger.today))
      if (e.isPast) e,
  ], ledger.holding(code)?.shares ?? 0);

  @override
  String newId() => ledger.newId();

  @override
  DateTime undatedDayOf(String code) => undatedDay(
    code,
    // Exception to as-of-today: a write rule over the whole timeline.
    ledger.entries.ofHolding(code),
    today: ledger.today,
    began: ledger.entries.firstDate,
  );

  @override
  // Exception to undo rule: the module's pages tell it with 復原.
  void Function() keep(
    List<Entry> trades, {
    Iterable<String> replacing = const [],
  }) {
    final gone = {...replacing};
    final was = [for (final id in gone) ?ledger.entries.byId(id)];
    final codes = {for (final e in trades.followedBy(was)) ?e.holding};
    final (splits, old) = _splits(ledger, codes, trades: trades, gone: gone);
    final next = [...trades, ...splits];
    final before = [...was, ...old];
    ledger.entryCommands.save(
      next,
      replacing: {...gone, for (final e in old) e.id},
    );
    return () => ledger.entryCommands.save(
      before,
      replacing: {for (final e in next) e.id},
    );
  }

  /// The splits to keep of [codes] once [trades] are in the book in place
  /// of those of the ids [gone], and those kept now.
  static (List<Entry> next, List<Entry> now) _splits(
    Ledger ledger,
    Iterable<String> codes, {
    List<Entry> trades = const [],
    Set<String> gone = const {},
  }) {
    final next = <Entry>[];
    final now = <Entry>[];
    for (final code in codes) {
      now.addAll(_splitsOf(ledger, code));
      // Exception to as-of-today: a write rule over the whole timeline.
      final standing = ledger.entries.ofHolding(code);
      next.addAll(
        splitsKept(
          code,
          [
            for (final e in standing)
              if (!gone.contains(e.id)) e,
            for (final e in trades)
              if (e.holding == code) e,
          ],
          today: ledger.today,
          standing: standing,
        ),
      );
    }
    return (next, now);
  }

  /// Brings the splits kept beside the past trades of [ledger] up to its
  /// day and to what this version knows: one come since, or one the
  /// person has since written by hand. Nothing when they stand.
  static void catchUp(Ledger ledger) {
    final codes = {
      // Exception to as-of-today: the stocks whose splits are kept.
      for (final e in ledger.entries.ofAccount(pastInvestmentsId)) ?e.holding,
    };
    final (next, now) = _splits(ledger, codes);
    Set<Object> said(List<Entry> splits) => {
      for (final e in splits) (e.id, e.date, e.shares),
    };
    final (known, kept) = (said(next), said(now));
    if (known.length == kept.length && known.containsAll(kept)) return;
    ledger.entryCommands.save(next, replacing: [for (final e in now) e.id]);
  }

  @override
  Future<StockNames> stocks() async =>
      StockNames({...?await listed?.listedNames(), ...namesHeld(ledger)});

  @override
  bool get choosesFiles => files != null;

  @override
  Future<List<StatementFile>?> chooseFiles() async => files?.readFiles();

  @override
  Future<StatementRead> read(List<StatementFile> files, {String? password}) =>
      compute(_read, (files, password));

  static StatementRead _read((List<StatementFile>, String?) asked) =>
      readStatements(asked.$1, inflate: unpacked, password: asked.$2);
}
