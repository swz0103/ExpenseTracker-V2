import 'package:design/words/words.dart';
import 'package:ledger_import_export/ledger_import_export.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/validation_messages.dart'
    show categoryGoneWords, personGoneWords;
import 'compose_draft.dart' show DraftPick;
import 'compose_form.dart';

// How a form starts other than empty: from a paper e-invoice, from a
// usual entry, or from a form put aside, checked against the book as it
// is now.

extension StartFields on ComposeForm {
  /// Fills a new expense from a scanned paper e-invoice: its day and total,
  /// its items and number in the note, tagged 發票, and a category guessed
  /// from the items; the merchant is left to pick, which brings its usual
  /// category and account.
  void fillInvoice(InvoiceQr invoice) {
    date = invoice.date;
    note = invoice.note;
    if (!tags.contains(Words.invoice)) tags = [...tags, Words.invoice];
    mark = EntryMark.invoice;
    more = true;
    category = guessCategory(
      ledger.nameService.categoryAt(merchant),
      () => ledger.categories.forEntries(income: false),
      merchant,
      [for (final item in invoice.items) item.name].join(' '),
    );
    // An invoice is in NT$: on an account in another currency, the first
    // open one in NT$ pays it.
    if (currency != homeCode) {
      for (final a in ledger.accounts.open) {
        if (a.currency == homeCode) {
          account = a.id;
          break;
        }
      }
    }
    setAmount(invoice.total);
  }

  /// Starts a new expense from [entry], one of `EntryQueryService.usual`: its
  /// category, merchant, account and amount, on today. What the person
  /// typed or picked already stays, but for what the entry is called by:
  /// its merchant or, without one, its category (A56, F17).
  void startFrom(Entry entry) {
    final before = startedFrom, typed = amountTyped;
    startedFrom = entry;
    final called = entry.merchant.isNotEmpty;
    if (!called || !categoryPicked) category = entry.category;
    if (called || merchant == before?.merchant) merchant = entry.merchant;
    if (called) more = true;
    final open = {for (final a in ledger.accounts.open) a.id};
    final own = ledger.account(entry.account).currency;
    // An amount typed stays in its unit.
    if (open.contains(entry.account) &&
        !accountPicked &&
        (!typed || own == currency)) {
      account = entry.account;
    }
    // The entry's amount only in its own unit.
    if (!typed && own == currency) setAmount(entry.amount);
  }

  /// Notes the categories of a form put aside, [entry], that the book no
  /// longer has.
  void _noteCategoriesGone(Entry entry) {
    if (entry.type != EntryType.expense && entry.type != EntryType.income) {
      return;
    }
    final kept = {for (final c in ledger.categories.all) c.name};
    gone.addAll([
      for (final name in [
        entry.category,
        for (final (part, _) in entry.parts) part,
      ])
        if (name.isNotEmpty && !kept.contains(name)) name,
    ]);
  }

  /// Notes the people of [lent], as a form put aside left it, that are
  /// no longer open to pay for.
  void notePeopleGone() {
    final open = {for (final a in people) a.id};
    gone.addAll([
      for (final (person, _) in lent ?? const <(String, int)>[])
        if (!open.contains(person)) person,
    ]);
  }

  /// Why the form cannot be kept as it names what [gone] holds; null when
  /// it names none of it.
  String? get goneProblem {
    if (gone.isEmpty) return null;
    for (final name in [
      category,
      for (final (part, _) in parts ?? const <(String, int)>[]) part,
    ]) {
      if (gone.contains(name)) return categoryGoneWords(name);
    }
    for (final (person, _) in lending ? lent! : const <(String, int)>[]) {
      if (gone.contains(person)) return personGoneWords;
    }
    return null;
  }

  /// Brings back a form put aside ([entry], its photo), on open accounts,
  /// what the person [picked] picked again (review 109, R109-4).
  void restore(Entry entry, String? photo, {Set<DraftPick> picked = const {}}) {
    refunded = ledger.entryQueryService.originalOf(entry) ?? refunded;
    _noteCategoriesGone(entry);
    load(entry);
    findLending(entry);
    if (entry.isInvestment) trade = entry.type;
    receipt = photo;
    final accounts = ledger.accounts.open;
    final open = {for (final a in accounts) a.id};
    if (!open.contains(account) && accounts.isNotEmpty) {
      account = accounts.first.id;
    }
    if (!open.contains(to)) to = account;
    accountPicked = picked.contains(DraftPick.account);
    categoryPicked = picked.contains(DraftPick.category);
  }
}
