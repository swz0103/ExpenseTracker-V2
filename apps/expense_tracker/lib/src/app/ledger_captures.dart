import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_import_export/ledger_import_export.dart'
    show guessCategory;

import '../core/ledger/ledger.dart';

/// What waits in 通知匣 as the captures module's pages read and change it
/// ([CapturesBook]), over the app's [ledger] and its capture commands.
final class LedgerCaptures implements CapturesBook {
  const LedgerCaptures(this.ledger);

  final Ledger ledger;

  @override
  List<Capture> get waiting => ledger.captures.waiting;

  @override
  List<Capture> get done => ledger.captures.done;

  @override
  List<CaptureCard> get cards => [
    for (final a in ledger.accounts.open)
      if (a.kind == AccountKind.card)
        CaptureCard(id: a.id, name: a.name, lastFour: a.lastFour),
  ];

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
      if (c.merchant != told) continue;
      if (entryOf(c) case final entry?) return entry;
    }
    return null;
  }

  @override
  String categoryFor(String shop, {String kind = ''}) {
    final open = ledger.categories.forEntries(income: false);
    final last = shop.isEmpty ? null : ledger.nameService.categoryAt(shop);
    return guessCategory(
      open.any((c) => c.name == last) ? last : null,
      () => open,
      shop,
      kind,
    );
  }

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
    final before = ledger.account(card).lastFour;
    if (before == digits) return null;
    void set(String? digits) => ledger.accountCommands.updateAccount(
      digits == null
          ? ledger.account(card).copyWith(cleared: {AccountOptional.lastFour})
          : ledger.account(card).copyWith(lastFour: digits),
    );
    set(digits);
    return () => set(before);
  }
}
