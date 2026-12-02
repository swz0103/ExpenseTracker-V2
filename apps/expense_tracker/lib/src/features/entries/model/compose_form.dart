// Exception to models take what they use: the entry form is the page's
// whole state and reads eleven parts of the ledger (ADR-0013).

import 'package:core/money/price.dart' show timesPrice;
import 'package:design/display/amount.dart' show groupDigits;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/validation_messages.dart';
import 'compose_form_refund.dart';
import '../../../core/ledger/trading.dart';

import 'package:design/words/words.dart';

export 'compose_form_refund.dart' show RefundFields;
export 'compose_form_extras.dart' show ExtraFields;
export 'compose_form_lending.dart' show Lending;
export 'compose_form_split.dart' show Splitting;
export 'compose_form_start.dart' show StartFields;
export 'compose_form_trade.dart' show SaveWarning, ShareChange, TradeFields;
export 'compose_form_transfer.dart' show TransferFields;
import 'compose_form_lending.dart';
import 'compose_form_split.dart';
import 'compose_form_start.dart';
import 'compose_form_trade.dart';
import 'compose_form_transfer.dart';

/// The kinds of record the composer makes. 代墊 has no tab of its own:
/// it is picked inside 支出 (paid for someone) or 收入 (paid back).
enum ComposeMode {
  expense(Words.expense),
  income(Words.income),
  transfer(Words.transfer),
  lend(Words.lend),
  investment(Words.investment);

  const ComposeMode(this.label);

  final String label;

  static ComposeMode of(EntryType type) => switch (type) {
    EntryType.expense => expense,
    EntryType.income => income,
    EntryType.transfer => transfer,
    _ => investment,
  };
}

/// What 記一筆 holds while it is being filled in, and the entry it makes:
/// every field, the choices each tab starts with, and the rules that tie
/// fields together (a trade's amount from shares and price, a split that
/// must add up, the fee and tax a trade suggests). The screen only shows
/// it and passes on what is tapped, so all of this is tested without one.
final class ComposeForm {
  /// A form for a new entry of [type], filled in from [draft] if given;
  /// to change [editing]; or to refund [refunded].
  ComposeForm(
    this.ledger, {
    required EntryType type,
    this.editing,
    this.draft,
    Entry? refunded,
    this.brokerDiscount = defaultBrokerDiscount,
    this.brokerMinimums = BrokerMinimums.standard,
  }) : refunded = refunded ?? ledger.entryQueryService.originalOf(draft) {
    mode = ComposeMode.of(type);
    trade = type.index >= EntryType.buy.index ? type : EntryType.buy;
    fresh();
    final source = editing ?? draft;
    final editingNow = editing;
    if (editingNow != null) receipt = ledger.receipts.of(editingNow.id);
    final refundedNow = refunded;
    if (editing != null && editing!.group != null) {
      loadGroup(editing!);
    } else if (source != null) {
      load(source);
      findLending(source);
    } else if (refundedNow != null) {
      mode = ComposeMode.income;
      amount = ledger.entryQueryService.refundable(refundedNow);
      account = refundedNow.account;
      category = refundedNow.category;
    }
  }

  final Ledger ledger;

  /// The entry being changed, if any.
  final Entry? editing;

  /// A new entry's starting values, such as a card payment.
  final Entry? draft;

  /// The spending refunded: given, or named by the draft taken up (D79).
  Entry? refunded;

  /// The phone's broker discount (basis points of the full fee, for an
  /// account without its own) and least fees (D136), as the settings say.
  final int brokerDiscount;
  final BrokerMinimums brokerMinimums;

  late ComposeMode mode;
  late EntryType trade;
  late int amount;
  late DateTime date;

  /// The account paying or receiving. Spending split in NT\$ moved to an
  /// account in another currency ends its split, under its first part's
  /// category: a foreign amount is kept whole (review 43 5), and a split
  /// still shown would be saved as none.
  String get account => _account;
  set account(String id) {
    _account = id;
    final split = parts;
    final code = ledger.accounts.byId(id)?.currency;
    if (split != null && code != null && code != homeCode) {
      if (split.isNotEmpty) category = split.first.$1;
      parts = null;
    }
  }

  late String _account;

  /// Whether the person picked the account or the category themselves on
  /// this tab: a merchant picked after leaves them as they are (ENT-05).
  var _accountPicked = false;
  var _categoryPicked = false;

  /// An account the person picked: kept when a merchant is picked after.
  void pickAccount(String id) {
    account = id;
    _accountPicked = true;
  }

  late String to;
  late String category;
  String? holding;
  late int shares;
  var price = 0.0;
  var merchant = '';
  var tags = <String>[];
  var note = '';

  /// What the entry is besides its type (D52): a card's cashback or
  /// annual fee as the card page starts it, an e-invoice scanned; kept
  /// through an edit.
  EntryMark? mark;

  /// The parts of a split, or null when the whole goes to [category].
  List<(String, int)>? parts;

  /// What was paid in a spending for others, by person (the account that
  /// keeps what they owe), or null when none was; the rest is one's own.
  /// Kept apart from [parts]: a spending is split or paid for others,
  /// not both.
  List<(String, int)>? lent;

  /// The entries the form was opened from when they were written as one,
  /// by id, so a change keeps their ids: the spending's, and each
  /// person's.
  final keptIds = <String>{};
  String? keptOwnId;

  /// The recurring item one's own spending books, kept (review 43 #2).
  String? keptOwnRecurring;
  final keptLentIds = <String, String>{};

  /// Paid wholly for the one person in [lent] (opened from 幫忙付): their
  /// share follows the amount typed, rather than half of it.
  var lentWhole = false;

  /// The sums someone paid back is made of, by entry, while 對方還錢.
  Set<String> paying = {};
  String? keptGroup;
  var fee = 0;

  /// What a foreign amount is worth in NT$, and what a transfer between
  /// currencies delivers, as typed; null works them out at today's rate.
  int? home;
  int? received;

  /// The 二代健保 premium withheld from a cash dividend, as typed; null
  /// works it out from the amount and day.
  int? premium;
  var installments = 0;
  var average = false;

  /// A sale that is a day trade (當日沖銷), as the entry being changed
  /// was kept: no field shows it yet (D6), but it is kept, and its tax
  /// suggested at the day-trade rate.
  var dayTrade = false;
  var splitShares = false;

  /// A dividend that changes the shares held, opened from its link: most
  /// dividends are cash only.
  var shareChange = false;

  /// A capital reduction: the shares go down and cash comes back.
  var reduce = false;

  /// 代墊: money coming back from the person rather than paid for them.
  var back = false;

  /// The receipt photo's file name; null when none.
  String? receipt;

  /// Shows the merchant, tags and note: hidden until asked for, or until
  /// an entry that has them is opened, so a quick entry stays short.
  var more = false;

  /// A trade's broker fee and tax as the person typed them; null while
  /// untouched, which takes the suggestion and so follows every change of
  /// shares, price, stock or day. A saved value equal to what was
  /// suggested for it is read as untouched.
  int? tradeFee;
  int? tradeTax;

  /// Puts [entry]'s values in the fields.
  void load(Entry entry) {
    mark = entry.mark;
    amount = entry.amount;
    date = entry.date;
    account = entry.account;
    to = entry.to ?? to;
    category = entry.category.isEmpty ? category : entry.category;
    holding = entry.holding ?? holding;
    shares = entry.shares;
    price = entry.shares == 0 ? 0 : entry.amount / entry.shares;
    note = entry.note;
    merchant = entry.merchant;
    tags = [...entry.tags.toSet()]; // Each once (review 88, R88-6).
    more =
        entry.merchant.isNotEmpty ||
        entry.tags.isNotEmpty ||
        entry.note.isNotEmpty;
    parts = entry.parts.isEmpty ? null : [...entry.parts];
    fee = entry.type == EntryType.transfer ? entry.fee : 0;
    home = entry.home;
    received = entry.received;
    premium = entry.type == EntryType.dividend ? entry.tax : null;
    installments = entry.installments;
    average = entry.average;
    dayTrade = entry.dayTrade;
    splitShares = entry.split;
    shareChange = entry.type == EntryType.dividend && entry.shares != 0;
    reduce = entry.isReduction;
    if (reduce) shares = -entry.shares;
    if (entry.type == EntryType.buy || entry.type == EntryType.sell) {
      // Charges still at what the rules suggested were never typed: they
      // follow the trade when it changes. Others were, and stay.
      final (fee, tax) = suggestedFor(
        entry.type,
        entry.holding ?? '',
        entry.amount,
        entry.shares,
        entry.date,
        entry.dayTrade,
      );
      tradeFee = entry.fee == fee ? null : entry.fee;
      tradeTax = entry.tax == tax ? null : entry.tax;
    }
  }

  /// The accounts a form may start on: the open ones, or every one when
  /// all are archived (the composer makes sure there is an open one
  /// first, but a form put aside may outlive it).
  List<Account> get startAccounts {
    final open = ledger.accounts.open;
    return open.isNotEmpty ? open : ledger.accounts.all;
  }

  /// Empty fields with sensible first choices for the current tab.
  void fresh() {
    mark = null;
    _accountPicked = false;
    _categoryPicked = false;
    final accounts = startAccounts;
    amount = 0;
    date = ledger.today;
    account = accounts.first.id;
    to = accounts.length > 1 ? accounts[1].id : accounts.first.id;
    final common = categoryChoices();
    category = common.isEmpty ? '' : common.first;
    holding = ledger.holdings.all.isEmpty
        ? null
        : ledger.holdings.all.first.code;
    shares = 0;
    price = 0;
    note = '';
    merchant = '';
    tags = [];
    parts = null;
    fee = 0;
    tradeFee = null;
    tradeTax = null;
    home = null;
    received = null;
    premium = null;
    installments = 0;
    average = false;
    dayTrade = false;
    splitShares = false;
    shareChange = false;
    reduce = false;
    back = false;
    receipt = null;
    lent = null;
    lentWhole = false;
    if (mode == ComposeMode.lend) {
      // Paid from the main account, for the first person owing.
      final main = ledger.accounts.main;
      if (main.isNotEmpty) account = main;
      to = people.isEmpty ? '' : people.first.id;
    }
  }

  /// The tabs along the top.
  static const tabs = [
    ComposeMode.expense,
    ComposeMode.income,
    ComposeMode.transfer,
    ComposeMode.investment,
  ];

  /// A category picked: from 代墊's own tab (paying for someone, or
  /// their paying back) back to a plain expense or income. A spending
  /// shared with someone stays shared; only its category changes.
  void pickCategory(String name) {
    mode = tab;
    category = name;
    _categoryPicked = true;
  }

  /// A merchant picked: on a new entry, the category it was last filed
  /// under comes with it (unless split), and the account it was paid
  /// from, while that account is open and in the same currency. An
  /// account or category the person already picked stays (ENT-05).
  void pickMerchant(String name) {
    merchant = name;
    if (editing != null) return;
    final last = ledger.entryQueryService.lastAt(name);
    if (last == null) return;
    if (parts == null && !_categoryPicked) category = last.category;
    if (!_accountPicked) _accountFrom(last);
  }

  /// [entry]'s account, when it is open and keeps the same currency as
  /// the one chosen, so an amount typed stays in its unit.
  void _accountFrom(Entry entry) {
    final open = {for (final a in ledger.accounts.open) a.id};
    if (!open.contains(entry.account)) return;
    if (ledger.account(entry.account).currency != currency) return;
    account = entry.account;
  }

  /// The accounts that keep what someone owes, one per person.
  List<Account> get people => [
    for (final a in ledger.accounts.open)
      if (a.kind == AccountKind.receivable) a,
  ];

  /// Categories of this tab, the most used lately first.
  List<String> categoryChoices() =>
      ledger.reportService.categoriesByUse(income: tab == ComposeMode.income);

  /// What a form put aside named that the book no longer keeps open: a
  /// category since merged away or removed, a person since archived or
  /// removed. While the form still names one, [problem] says so rather
  /// than save under it (review 44 3).
  final gone = <String>{};

  /// Moves to the tab [next] with fresh fields, keeping a receipt photo
  /// already chosen: the photo is of what was bought or paid, whichever
  /// kind of entry it turns out to be.
  void switchTo(ComposeMode next) {
    final photo = receipt;
    mode = next;
    fresh();
    receipt = photo;
  }

  /// A new amount typed: what was worked out from the old one goes.
  void setAmount(int value) {
    // Shares still even follow the new amount; those typed stay.
    final split = lent;
    if (lentWhole && split != null && split.length == 1) {
      lent = [(split.first.$1, value)];
    } else if (split != null &&
        split.every((p) => p.$2 == split.first.$2) &&
        split.first.$2 == amount ~/ (split.length + 1)) {
      final share = value ~/ (split.length + 1);
      lent = [for (final (p, _) in split) (p, share)];
    }
    amount = value;
    home = null;
    received = null;
    premium = null;
    if (trading && shares > 0) price = value / shares;
  }

  /// The shares of a trade: the amount follows at the same price.
  void setShares(int value) {
    shares = value;
    if (trading) amount = timesPrice(shares, price);
  }

  /// The price of a trade: the amount follows for the same shares.
  void setPrice(double value) {
    price = value;
    if (trading) amount = timesPrice(shares, price);
  }

  EntryType get type => switch (mode) {
    ComposeMode.expense => EntryType.expense,
    ComposeMode.income => EntryType.income,
    ComposeMode.transfer || ComposeMode.lend => EntryType.transfer,
    ComposeMode.investment => trade,
  };

  /// The sign written before the amount.
  String get sign => switch (type) {
    _ when amount == 0 => '',
    EntryType.expense || EntryType.buy => '−',
    EntryType.transfer => '',
    _ => '+',
  };

  /// A buy or sale, whose amount comes from shares and price.
  bool get trading =>
      mode == ComposeMode.investment && trade != EntryType.dividend;

  bool get onCard =>
      type == EntryType.expense &&
      ledger.account(account).kind == AccountKind.card;

  /// A transfer with a fee field: from an NT$ account, whose fee counts
  /// as NT$ spending, and not to a card, whose payment carries none.
  bool get takesFee =>
      currency == homeCode && ledger.account(to).kind != AccountKind.card;

  /// The currency of the account paying or receiving, and of a
  /// transfer's receiving account.
  String get currency => ledger.account(account).currency;
  String get toCurrency => ledger.account(to).currency;

  /// Spending or income in a foreign-currency account, which also needs
  /// its worth in NT$.
  bool get foreign =>
      currency != homeCode &&
      (type == EntryType.expense || type == EntryType.income);

  /// A transfer between accounts kept in different currencies.
  bool get crossing => type == EntryType.transfer && currency != toCurrency;

  /// The premium withheld from the cash dividend being written.
  int get withheld => premium ?? dividendPremium(amount, date);

  /// Why the entry cannot be kept yet; null when it can: the ledger's
  /// write rules, which the save asks again, on the entry as it stands
  /// (a split of one part included, though it is kept as no split).
  String? get problem {
    if (goneProblem case final said?) return said;
    if (mode == ComposeMode.lend && to.isEmpty) return lendToWhomWords;
    if (lending) return _lendingProblem;
    final found = ledger.entryValidator.validate(
      build(wholeSplit: true),
      replacing: editing,
    );
    if (found != null) return validationMessage(found);
    return prepayProblem ?? _refundsProblem(build());
  }

  /// Why the refunds of the spending being changed cannot follow [e]
  /// (D126), as the save asks again; null when they can.
  String? _refundsProblem(Entry e) =>
      switch (ledger.entryQueryService.refundsAfter(e)) {
        RefundsRefused(:final issue) => validationMessage(issue),
        RefundsCarried() => null,
      };

  /// What [warning] and [saleCost] were last worked out for, and what
  /// they came to (compose_form_trade.dart).
  String? keptWarningFor;
  String? keptWarning;
  Object? keptSaleCostKey;
  int? keptSaleCost;

  String? get _lendingProblem {
    if (amount <= 0) {
      return validationMessage(const MissingAmount(trade: false));
    }
    if (lent!.any((p) => p.$2 <= 0)) return lentNotPositiveWords;
    if (own < 0) return lentOverTotalWords(groupDigits(-own));
    for (final e in buildAll()) {
      final was = ledger.entries.byId(e.id);
      final found = ledger.entryValidator.validate(e, replacing: was);
      if (found != null) return validationMessage(found);
      if (_refundsProblem(e) case final said?) return said;
    }
    return null;
  }

  bool get lendingBack => mode == ComposeMode.lend && back;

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
              : ledger.newId());
      made.add(build().inGroup(null, id: ownId, amount: mine));
    }
    for (final (person, value) in shares) {
      made.add(
        TransferDrafts.between(
          id: keptLentIds[person] ?? ledger.newId(),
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

  /// The entry as the form now stands. A split of one part is kept as
  /// The recurring item the entry books: the opened entry's or the
  /// draft's, while it is still of the item's kind (spending or income).
  /// Made a transfer, a trade or the other kind, it books the item no
  /// more, and saving it lets its day go (review 50 5); one whose item is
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

  /// none, unless [wholeSplit], for its part to be checked.
  Entry build({bool wholeSplit = false}) {
    final kind = type;
    final refund = refundBeingWritten;
    final split = refund == null ? splitParts : refund.parts;
    final (tradeFee, tradeTax) = charges;
    // Paid back across currencies: their side, then the box (review 42 #2).
    final backAcross = lendingBack && crossing;
    final across = crossing ? receivedValue : null;
    return Entry(
      id: editing?.id ?? ledger.newId(),
      date: date,
      type: kind,
      amount: backAcross ? across ?? amount : amount,
      // Paid back: from the person's account into the chosen one.
      account: lendingBack ? to : account,
      category: switch (kind) {
        EntryType.transfer => keptCategory(kind, editing?.category ?? ''),
        EntryType.dividend => dividendCategory,
        EntryType.buy || EntryType.sell => investmentCategory,
        _ when refund != null => refund.category,
        _ => split == null || split.isEmpty ? category : split.first.$1,
      },
      note: note.trim(),
      to: lendingBack
          ? account
          : kind == EntryType.transfer
          ? to
          : null,
      holding: mode == ComposeMode.investment ? holding : null,
      shares: mode != ComposeMode.investment
          ? 0
          : reducing
          ? -shares
          : shares,
      recurring: _bookingOf(kind),
      merchant: kind == EntryType.expense ? merchant : '',
      tags: refund != null
          ? refund.tags
          : kind == EntryType.expense || kind == EntryType.income
          ? tags
          : [],
      parts: split != null && split.length > (wholeSplit ? 0 : 1)
          ? split
          : const [],
      fee: kind == EntryType.transfer ? (takesFee ? fee : 0) : tradeFee,
      feeAs: kind == EntryType.transfer && takesFee && fee > 0 ? feeAs : null,
      loanPeriod: repaysLoan ? loanPeriod : null,
      tax: kind == EntryType.dividend ? (reducing ? 0 : withheld) : tradeTax,
      refundOf: refunded?.id ?? editing?.refundOf,
      installments: onCard ? installments : 0,
      average: kind == EntryType.sell && average,
      dayTrade: kind == EntryType.sell && dayTrade,
      split: stock && splitShares && !reducing,
      home: foreign ? homeValue : null,
      received: backAcross ? (across == null ? null : amount) : across,
      mark: kind == EntryType.expense || kind == EntryType.income ? mark : null,
      settles: settlesTicked,
    );
  }
}
