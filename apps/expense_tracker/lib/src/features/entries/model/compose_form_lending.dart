import '../../../core/ledger/ledger.dart';

import 'package:design/words/words.dart';

import 'compose_form.dart';

// 代墊 and 對方還錢: whom an entry was paid for, and what each owes.

extension Lending on ComposeForm {
  /// Opens a transfer to or from someone's account as 代墊 or 還款.
  void findLending(Entry entry) {
    if (entry.type != EntryType.transfer) return;
    final other = entry.to;
    if (other == null) return;
    if (ledger.account(other).kind == AccountKind.receivable) {
      // Paid for someone: a spending of which none is one's own.
      mode = ComposeMode.expense;
      back = false;
      lent = [(other, entry.amount)];
      lentWhole = true;
      keptLentIds[other] = entry.id;
      keptIds.add(entry.id);
      final common = categoryChoices();
      category = common.isEmpty ? '' : common.first;
    } else if (ledger.account(entry.account).kind == AccountKind.receivable) {
      // Saved from the person to the account; the form keeps the person
      // in [to] either way.
      mode = ComposeMode.lend;
      back = true;
      account = other;
      to = entry.account;
      // Kept with the person's side as the amount (in their currency)
      // and what arrived as received; the form has the box in the
      // receiving account's currency (review 42 #2).
      if (entry.received case final arrived?) {
        received = entry.amount;
        amount = arrived;
      }
      // The sums it was ticked against, as kept; what was owed from the
      // start as its row's id.
      paying = {
        for (final id in entry.settles)
          TransferDrafts.namesOpening(id)
              ? TransferDrafts.openingOwedId(to)
              : id,
      };
    }
  }

  /// Puts the entries written as one with [entry] in the fields: the
  /// spending, and what was paid in it for each person.
  void loadGroup(Entry entry) {
    final members = ledger.entryQueryService.groupOf(entry);
    final own = [
      for (final m in members)
        if (m.type == EntryType.expense) m,
    ];
    final others = [
      for (final m in members)
        if (m.type == EntryType.transfer && m.to != null) m,
    ];
    load(own.isEmpty ? members.first : own.first);
    mode = ComposeMode.expense;
    if (own.isEmpty) {
      final common = categoryChoices();
      category = common.isEmpty ? '' : common.first;
      merchant = '';
    }
    keptGroup = entry.group;
    keptOwnId = own.isEmpty ? null : own.first.id;
    // What the form does not show of one's own spending stays with it,
    // whichever member the group was opened from (review 43 #2): its
    // receipt photo, saved on it, and the recurring item it books.
    if (own.isNotEmpty) {
      receipt = ledger.receipts.of(own.first.id);
      keptOwnRecurring = own.first.recurring;
    }
    keptIds.addAll([for (final m in members) m.id]);
    for (final m in others) {
      keptLentIds[m.to!] = m.id;
    }
    lent = [for (final m in others) (m.to!, m.amount)];
    amount = members.fold(0, (sum, m) => sum + m.amount);
    // The form holds the whole group, so its NT\$ worth is the whole's:
    // one's own share's, which saving scales down to that share again
    // (review 64, 1); kept as it was, each save halved it.
    final mine = own.isEmpty ? null : own.first;
    final worth = mine?.home;
    if (mine != null && mine.amount > 0 && worth != null) {
      // To the nearest NT\$, halves up.
      final twice = BigInt.from(worth) * BigInt.from(amount) * BigInt.two;
      final share = BigInt.from(mine.amount);
      home = ((twice + share) ~/ (share * BigInt.two)).toInt();
    }
  }

  /// Receives into [id] instead (review 64, 2): paying back, what the
  /// person pays stays what it was in their currency, and is worked out
  /// again in the new account's.
  void receiveInto(String id) {
    final owed = lendingBack ? paidBack : null;
    pickAccount(id);
    home = null;
    received = null;
    if (owed != null && owed > 0) _payBack(owed);
  }

  /// The ids of the entries the form was opened from: one, or all those
  /// written as one with it.
  Set<String> get openedIds => {...keptIds, ?editing?.id};

  /// Starts paying for [people] in this spending, or changes who: the
  /// amount is shared evenly, one's own share counted too, the rest of a
  /// cent going to one's own. Splitting stops, as the two do not mix.
  void lendTo(List<String> people) {
    if (people.isEmpty) {
      lent = null;
      return;
    }
    parts = null;
    lentWhole = false;
    final share = amount ~/ (people.length + 1);
    lent = [for (final p in people) (p, share)];
  }

  /// What is paid for the person at [index] changed.
  void setLent(int index, int value) {
    final now = lent;
    if (now == null) return;
    lentWhole = false;
    lent = [
      for (final (i, p) in now.indexed)
        if (i == index) (p.$1, value) else p,
    ];
  }

  /// One's own share changed: what is paid for each other person stays,
  /// and the whole is the new share and theirs.
  void setOwn(int value) {
    final others = lent;
    final theirs = amount - own;
    setAmount(value + theirs);
    lent = others;
    lentWhole = false;
  }

  /// Back to a spending all one's own.
  void stopLending() {
    lent = null;
    lentWhole = false;
  }

  /// Paying for others in a spending.
  bool get lending => mode == ComposeMode.expense && lent != null;

  /// One's own share of a spending paid partly for others.
  int get own =>
      amount -
      (lent ?? const <(String, int)>[]).fold(0, (sum, p) => sum + p.$2);

  /// The tab showing: 代墊 sits under 支出, 還款 under 收入.
  ComposeMode get tab => switch (mode) {
    ComposeMode.lend => back ? ComposeMode.income : ComposeMode.expense,
    final mode => mode,
  };

  /// 代墊 from the expense tab, 對方還錢 from the income tab; the amount,
  /// date and notes stay.
  void lend({required bool back}) {
    mode = ComposeMode.lend;
    this.back = back;
    parts = null;
    installments = 0;
    final main = ledger.accounts.main;
    if (main.isNotEmpty) account = main;
    final known = {for (final a in people) a.id};
    if (!known.contains(to)) to = people.isEmpty ? '' : people.first.id;
  }

  /// Everything the person in [to] owes is being paid back: each sum
  /// ticked and the amount all they owe.
  void payAll() {
    if (to.isEmpty) return;
    final sums = owedSums;
    paying = {for (final (e, _) in sums) e.id};
    final owed = sums.fold(0, (sum, o) => sum + o.$2);
    if (owed > 0) _payBack(owed);
  }

  /// [owed], in the person's currency, as what is paid back: the amount
  /// box is in the receiving account's currency, so a person kept in
  /// another is worked out at the day's rate (D58) and their side kept
  /// exactly as [received] (review 42 #2). Without a rate the box stays
  /// as it was, for the amount to be typed.
  void _payBack(int owed) {
    if (!crossing) return setAmount(owed);
    final there = ledger.marketData.convertOn(owed, toCurrency, currency, date);
    if (there != null) setAmount(there);
    received = owed;
  }

  /// What is being paid back, in the person's currency: the amount, or
  /// what it comes to in their currency when the account keeps another.
  int get paidBack => crossing ? receivedValue ?? 0 : amount;

  /// One sum ticked or not among what is being paid back; the amount
  /// follows: all they owe but the sums not ticked, which stay owed.
  void togglePaying(String id) {
    paying = {...paying};
    if (!paying.remove(id)) paying.add(id);
    final left = owedSums.fold(
      0,
      (sum, o) => paying.contains(o.$1.id) ? sum + o.$2 : sum,
    );
    _payBack(left);
  }

  /// The sums ticked as paid back, oldest first, which a payback keeps
  /// (review 53, 3); none for anything else.
  List<String> get settlesTicked => lendingBack
      ? [
          for (final (e, _) in owedSums.reversed)
            if (paying.contains(e.id)) TransferDrafts.settledAs(e),
        ]
      : const [];

  /// What the person in [to] owes now; nothing without one.
  int get owedNow => to.isEmpty ? 0 : ledger.balanceService.balance(to);

  /// The sums the person in [to] still owes, each with what is left of
  /// it, as the book stands without what is being changed (review 62,
  /// 2): the sums a payback paid off are listed again when it is opened.
  List<(Entry, int)> get owedSums => to.isEmpty
      ? const []
      : ledger.reportService.owedBy(to, without: openedIds);

  /// What a sum owed was for: its note, or the merchant or note of the
  /// spending it was paid in; 代墊 without any.
  String owedTitle(Entry e) {
    if (TransferDrafts.isOpeningOwed(e)) return Words.owedFromStart;
    final lead = ledger.entryQueryService.groupLead(e);
    for (final words in [e.note, lead.merchant, lead.note]) {
      if (words.isNotEmpty) return words;
    }
    return Words.lend;
  }

  /// Opens an account for a new person called [name], to keep what they
  /// owe, and returns it; null for a name with nothing in it.
  Account? addPerson(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final account = Account(ledger.newId(), trimmed, AccountKind.receivable, 0);
    ledger.accountCommands.addAccount(account);
    return account;
  }
}
