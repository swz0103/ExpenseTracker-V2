import '../../../core/ledger/ledger.dart';
import 'compose_form.dart';

// The entries the form makes, as they are saved.

extension Building on ComposeForm {
  /// The draft's id, as a purchase from 通知匣 has one, if it is free.
  String get _newId => switch (draft?.id) {
    final id? when id.isNotEmpty && ledger.entries.byId(id) == null => id,
    _ => ledger.newId(),
  };

  /// The entries the form makes: the one of [build], or, paying for
  /// others, one's own spending (none when nothing of it is one's own)
  /// and a transfer to each person, written as one.
  List<Entry> buildAll() {
    final shares = lent;
    if (!lending || shares == null) return [build()];
    final made = <Entry>[];
    final group = keptGroup ?? ledger.newId();
    final mine = own;
    if (mine > 0) {
      final opened = editing;
      final ownId =
          keptOwnId ??
          (opened != null && !keptLentIds.containsValue(opened.id)
              ? opened.id
              : _newId);
      made.add(build().inGroup(null, id: ownId, amount: mine));
    }
    for (final (person, value) in shares) {
      made.add(
        TransferDrafts.between(
          id: keptLentIds[person] ?? (made.isEmpty ? _newId : ledger.newId()),
          date: date,
          amount: value,
          from: account,
          note: note.trim(),
          to: person,
        ),
      );
    }
    // One alone needs no group: all of it paid for one person is a
    // transfer to them, as 代墊 always was.
    if (made.length < 2) return made;
    return [for (final e in made) e.inGroup(group)];
  }

  /// The recurring item the entry books: the opened entry's or the
  /// draft's, while it is still of the item's kind (spending or income).
  /// Made a transfer, a trade or the other kind, it books the item no
  /// more, and saving it lets its day go; one whose item is
  /// gone keeps the link as it was.
  String? _bookingOf(EntryType kind) {
    final id = keptOwnRecurring ?? editing?.recurring ?? draft?.recurring;
    if (id == null) return null;
    final item = ledger.recurring.byId(id);
    if (item == null) return id;
    return kind == (item.income ? EntryType.income : EntryType.expense)
        ? id
        : null;
  }

  /// The entry as the form now stands. A split of one part is kept as
  /// none, unless [wholeSplit], for its part to be checked.
  Entry build({bool wholeSplit = false}) {
    final kind = type;
    final refund = refundBeingWritten;
    // Paid back across currencies: their side, then the box.
    final backAcross = lendingBack && crossing;
    final across = crossing ? receivedValue : null;
    final (fee, tax) = _chargesOf(kind);
    return Entry(
      id: editing?.id ?? _newId,
      date: date,
      type: kind,
      amount: backAcross ? across ?? amount : amount,
      // Paid back: from the person's account into the chosen one.
      account: lendingBack ? to : account,
      category: refund?.category ?? _categoryOf(kind),
      note: note.trim(),
      to: _toOf(kind),
      holding: mode == ComposeMode.investment ? holding : null,
      shares: _sharesChanged,
      price: trading ? price : null,
      recurring: _bookingOf(kind),
      merchant: kind == EntryType.expense ? merchant : '',
      tags: refund?.tags ?? (_isCash(kind) ? tags : []),
      parts: _partsOf(refund, whole: wholeSplit),
      fee: fee,
      feeAs: kind == EntryType.transfer && fee > 0 ? feeAs : null,
      loanPeriod: repaysLoan ? loanPeriod : null,
      tax: tax,
      refundOf: refunded?.id ?? editing?.refundOf,
      installments: onCard ? installments : 0,
      average: kind == EntryType.sell && average,
      dayTrade: kind == EntryType.sell && dayTrade,
      split: stock && splitShares && !reducing,
      home: foreign ? homeValue : null,
      received: backAcross ? (across == null ? null : amount) : across,
      mark: _isCash(kind) ? mark : null,
      settles: settlesTicked,
    );
  }

  static bool _isCash(EntryType kind) =>
      kind == EntryType.expense || kind == EntryType.income;

  /// What an entry of [kind] is filed under: one of a kind of its own
  /// under that, any other under the category chosen, or the first of a
  /// split.
  String _categoryOf(EntryType kind) => switch (kind) {
    EntryType.transfer => keptCategory(kind, editing?.category ?? ''),
    EntryType.dividend => dividendCategory,
    EntryType.buy || EntryType.sell => investmentCategory,
    _ => splitParts?.firstOrNull?.$1 ?? category,
  };

  /// The account a transfer goes to; paid back, the chosen one.
  String? _toOf(EntryType kind) {
    if (lendingBack) return account;
    return kind == EntryType.transfer ? to : null;
  }

  /// The shares an investment moves: taken away by a reduction.
  int get _sharesChanged {
    if (mode != ComposeMode.investment) return 0;
    return reducing ? -shares : shares;
  }

  /// The parts of a split, the [refund]'s own for one; one part alone only
  /// when [whole].
  List<(String, int)> _partsOf(RefundShare? refund, {required bool whole}) {
    final split = refund == null ? splitParts : refund.parts;
    return split != null && split.length > (whole ? 0 : 1) ? split : const [];
  }

  /// The fee and the tax of an entry of [kind]: a transfer's fee where one
  /// is taken, a dividend's premium withheld, a trade's charges.
  (int, int) _chargesOf(EntryType kind) {
    final (tradeFee, tradeTax) = charges;
    return switch (kind) {
      EntryType.transfer => (takesFee ? fee : 0, tradeTax),
      EntryType.dividend => (tradeFee, reducing ? 0 : withheld),
      _ => (tradeFee, tradeTax),
    };
  }
}
