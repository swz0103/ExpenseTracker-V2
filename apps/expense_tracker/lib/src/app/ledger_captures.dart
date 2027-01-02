import 'package:core/time/utc_days.dart';
import 'package:domain/data_exchange.dart' show shopName;
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_import_export/ledger_import_export.dart'
    show guessCategory;

import '../core/ledger/ledger.dart';
import '../core/ledger/repositories/market_data_repository.dart'
    show ListsStocks;
import 'ledger_heard_trades.dart';

/// What waits in 通知匣 as the captures module's pages read and change it
/// ([CapturesBook]), over the app's [ledger] and its capture commands.
final class LedgerCaptures implements CapturesBook {
  const LedgerCaptures(this.ledger, {this._names});

  final Ledger ledger;

  /// Where every listed stock's name comes from; none in the preview.
  final ListsStocks? _names;

  @override
  TradesBook get trades => LedgerHeardTrades(ledger, names: _names);

  @override
  List<Capture> get waiting => ledger.captures.waiting;

  @override
  List<Capture> get done => ledger.captures.done;

  @override
  List<CaptureCard> get cards => [
    for (final a in ledger.accounts.open)
      if (a.kind == AccountKind.card)
        CaptureCard(id: a.id, name: a.name, fours: a.fours),
  ];

  /// The kinds of account a shop is paid from.
  static const _pays = {
    AccountKind.cash,
    AccountKind.bank,
    AccountKind.wallet,
    AccountKind.card,
  };

  @override
  List<CaptureCard> get payers => [
    for (final a in ledger.accounts.open)
      // An invoice is in NT$: only an account in it can pay one.
      if (_pays.contains(a.kind) && a.currency == homeCode)
        CaptureCard(id: a.id, name: a.name, fours: a.fours),
  ];

  @override
  String? get lastPayer {
    final on = <String, int>{};
    DateTime? month;
    for (final c in ledger.captures.done) {
      if (c.invoice == null) continue;
      final account = entryOf(c)?.account;
      if (account == null || !payers.any((p) => p.id == account)) continue;
      // The latest month's alone: what the person does now.
      if (monthStart(c.at) != (month ??= monthStart(c.at))) break;
      on[account] = (on[account] ?? 0) + 1;
    }
    return on.keys.fold<String?>(
      null,
      (most, id) => most == null || on[id]! > on[most]! ? id : most,
    );
  }

  @override
  DateTime get today => ledger.today;

  @override
  List<Entry> spentOn(DateTime day) => [
    // Exception to as-of-today: one written ahead for the day is the same
    // spending.
    for (final e in ledger.entries.onDay(day))
      if (e.type == EntryType.expense) e,
  ];

  @override
  Entry? entryOf(Capture capture) => ledger.entries.byId(capture.entryId);

  @override
  Entry? lastBookedAt(String told) {
    for (final c in ledger.captures.done) {
      if (shopName(c.merchant) != told) continue;
      if (entryOf(c) case final entry?) return entry;
    }
    return null;
  }

  @override
  String categoryFor(String shop, {String kind = ''}) => guessCategory(
    _lastAt(shop),
    () => ledger.categories.forEntries(income: false),
    shop,
    kind,
  );

  /// The category last used at [shop], while it is still in use.
  String? _lastAt(String shop) {
    if (shop.isEmpty) return null;
    // One booked under its registered name, before that was made short, is
    // the same shop.
    final last =
        ledger.nameService.categoryAt(shop) ??
        switch (lastBookedAt(shop)) {
          final before? => ledger.nameService.categoryAt(before.merchant),
          null => null,
        };
    final open = ledger.categories.forEntries(income: false);
    return open.any((c) => c.name == last) ? last : null;
  }

  @override
  bool knows(String shop) => _lastAt(shop) != null;

  @override
  bool repeats(int amount, String card) => ledger.recurring.all.any(
    (r) => r.active && !r.income && r.amount == amount && r.account == card,
  );

  @override
  // Exception to undo rule: the module's pages tell it with 復原.
  void Function() book(List<Entry> entries) =>
      // Exception to undo rule: the module's pages tell it with 復原.
      ledger.captureCommands.book(entries);

  @override
  // Exception to undo rule: the module's pages tell it with 復原.
  void Function()? ignore(Iterable<String> ids) =>
      // Exception to undo rule: the module's pages tell it with 復原.
      ledger.captureCommands.ignore(ids);

  @override
  bool canPutBack(String id) => ledger.captureCommands.canAskAgain(id);

  @override
  // Exception to undo rule: the module's pages tell it with 復原.
  void Function()? putBack(String id) =>
      // Exception to undo rule: the module's pages tell it with 復原.
      ledger.captureCommands.askAgain(id);

  @override
  // Exception to undo rule: the module's pages tell it with 復原.
  void Function()? endsIn(String card, String digits) {
    final before = ledger.account(card).fours;
    if (before.contains(digits)) return null;
    void set(List<String> fours) => ledger.accountCommands.updateAccount(
      ledger.account(card).withFours(fours),
    );
    // Added to those it is known by, never in their place: one card is
    // named by a number of its own on each phone.
    set([...before, digits]);
    return () => set(before);
  }
}
