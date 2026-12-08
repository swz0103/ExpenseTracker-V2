import 'package:core/foundation_values.dart' show Currency, Money;
import 'package:ledger_trade_costs/calc/settlement.dart';
import 'package:ledger_trade_costs/model/trade_values.dart';

// Exception to ledger words: 轉帳, 投資, 股息收入 and 其他支出 are names the
// book keeps as data, the categories a transfer, a trade, a dividend and
// a fee are written in.

/// The category every transfer carries.
// Exception to shared words: a name kept in every book, which cannot
// follow what the screens say.
const transferCategory = '轉帳';

/// The category an entry of [type] is kept under, given [category]: a
/// transfer with none carries [transferCategory]. The one rule for it,
/// as the book is read and as a form saves (D80), so opening a transfer
/// and saving it unchanged changes nothing.
String keptCategory(EntryType type, String category) =>
    type == EntryType.transfer && category.trim().isEmpty
    ? transferCategory
    : category;

/// The category every buy and sell of shares carries.
// Exception to shared words: kept in every book, as above.
const investmentCategory = '投資';

/// The category a dividend is written under.
const dividendCategory = '股息收入';

/// Where fees go that have no category of their own, such as a
/// transfer's.
const feeCategory = '其他支出';

/// The category a loan repayment's interest is spending under (D131): the
/// fee of a transfer into a loan ([Entry.feeAs]). A starter category.
const interestCategory = '利息';

/// Where income goes that has no category of their own, such as a card's
/// cashback or money a reconcile found: [feeCategory]'s twin.
const otherIncomeCategory = '其他收入';

/// The note of a reconciliation adjustment (對帳調整, D130), written when
/// the balance the person counts differs from the book's.
const reconcileNote = '對帳調整';

/// What an entry does. Buys, sells and dividends are investment entries.
enum EntryType { expense, income, transfer, buy, sell, dividend }

/// What an entry is besides its type, for the figures that count it
/// (D52): known by this, never by a tag's words, so renaming a tag
/// changes no figure.
enum EntryMark {
  /// A card's cashback, credited as income on the card.
  reward,

  /// A card's annual fee, spent on the card.
  annualFee,

  /// A spending read from an e-invoice, scanned or imported: what finds
  /// an invoice already in the book.
  invoice,

  /// A positive 支出 of a signed file the person booked as spending
  /// (D147, 改記成支出): what tells a later import of that line that it is
  /// in the book already, not a refund of it (review 83, 2). Spending
  /// typed in or imported otherwise never has it.
  readAsSpending,

  /// A reconciliation adjustment (對帳調整, D154), written by 對帳 and a
  /// balance typed into an account's form: it counts as neither spending
  /// nor income whatever its note ([Entry.isReconciliation]). An older
  /// app reads it as no mark and keeps it.
  reconciliation,
}

/// One line of the book, in the smallest unit of its account's currency:
/// whole NT$ for most.
final class Entry {
  const Entry({
    required this.id,
    required this.date,
    required this.type,
    required this.amount,
    required this.account,
    this.category = '',
    this.note = '',
    this.to,
    this.holding,
    this.shares = 0,
    this.recurring,
    this.merchant = '',
    this.tags = const [],
    this.parts = const [],
    this.fee = 0,
    this.tax = 0,
    this.refundOf,
    this.installments = 0,
    this.average = false,
    this.split = false,
    this.home,
    this.received,
    this.group,
    this.dayTrade = false,
    this.mark,
    this.settles = const [],
    this.feeAs,
    this.loanPeriod,
  });

  final String id;

  /// Midnight UTC of the day.
  final DateTime date;
  final EntryType type;
  final int amount;
  final String account;
  final String category;
  final String note;

  /// The receiving account of a transfer.
  final String? to;

  /// The stock code of an investment entry.
  final String? holding;
  final int shares;

  /// The recurring item this entry confirms.
  final String? recurring;

  /// Where the money went, such as 全聯福利中心; empty when not noted.
  final String merchant;

  /// Labels that cut across categories, such as 家用.
  final List<String> tags;

  /// A spending split across categories, each with its amount; empty when
  /// the whole goes to [category].
  final List<(String, int)> parts;

  /// The bank's fee on a transfer, the broker's on a trade.
  final int fee;

  /// What ties entries written as one together, such as a dinner paid
  /// partly for oneself and partly for friends: a spending and a transfer
  /// to each friend, with the same group. Null for an entry on its own.
  final String? group;

  /// The securities transaction tax on a sale; the NHI supplementary
  /// premium (二代健保) withheld from a dividend.
  final int tax;

  /// The spending this income gives back, for a refund.
  final String? refundOf;

  /// How many monthly instalments a card purchase is paid in; 0 for one.
  final int installments;

  /// A sale costed at the average price rather than first in, first out.
  final bool average;

  /// A dividend entry whose [shares] come from a split rather than a stock
  /// dividend: the shares held multiply at the same cost.
  final bool split;

  /// A sale closing a position opened the same day (當日沖銷), whose
  /// securities transaction tax is the day-trade rate of the dated table
  /// (`TaiwanRates.dayTradeTax`) while that rate lasts. Only a sale may
  /// be one (D6); kept by the model and commands, with no field on screen
  /// yet.
  final bool dayTrade;

  /// For spending or income in a foreign-currency account: what it was
  /// worth in whole NT$ that day, which the reports and budgets count.
  final int? home;

  /// For a transfer between accounts in different currencies: what
  /// reached [to], in the smallest unit of its currency.
  final int? received;

  /// What the entry is besides its type, if anything ([EntryMark]).
  final EntryMark? mark;

  /// For money paid back by a person (a transfer out of their account):
  /// the sums paid for them it settles, by id, as ticked on 對方還錢. What
  /// is paid back goes to these first, then to the oldest still owed;
  /// empty for one that ticked none, which settles the oldest first.
  final List<String> settles;

  /// For a transfer: the category its [fee] is spending under; null for
  /// [feeCategory]. A loan repayment books its interest this way, the
  /// transfer itself being the principal (D131: [interestCategory]).
  final String? feeAs;

  /// For a repayment into a loan: the period it pays, counted from 1, as
  /// the person said it (D144); null when not said.
  final int? loanPeriod;

  bool get isRefund => refundOf != null;

  /// A reconciliation adjustment (D154, replacing D130's provisional
  /// spending or income): it moves the balance, and so net worth, to what
  /// the person counted, and is neither spending nor income, so the
  /// reports, budgets and tags leave it out.
  ///
  /// One marked [EntryMark.reconciliation] is one, an expense or an income,
  /// whatever its note or category: renaming it changes nothing. One with
  /// no mark is told by D130's shape, which books kept before the mark
  /// hold: an expense under [feeCategory] or an income under
  /// [otherIncomeCategory], noted [reconcileNote], no refund, split or
  /// instalments. Those are not rewritten (no book step, nothing an older
  /// app or a backup reads differently); an edit through the ledger marks
  /// one ([EntryMark.reconciliation]), so its note is free from then on.
  bool get isReconciliation => switch (mark) {
    EntryMark.reconciliation =>
      type == EntryType.expense || type == EntryType.income,
    null => isReconciliationByShape,
    _ => false,
  };

  /// Whether this entry has D130's shape of a reconciliation adjustment,
  /// as books kept before [EntryMark.reconciliation] hold it.
  bool get isReconciliationByShape =>
      note == reconcileNote &&
      !isRefund &&
      parts.isEmpty &&
      installments <= 1 &&
      switch (type) {
        EntryType.expense => category == feeCategory,
        EntryType.income => category == otherIncomeCategory,
        _ => false,
      };

  /// [amount] in whole NT$: [home] when the entry has one.
  int get worth => home ?? amount;

  /// What reached [to] for a transfer.
  int get arrived => received ?? amount;

  /// What the entry adds to spending: an expense, a transfer's fee; a
  /// refund takes some back. Not a reconciliation ([isReconciliation]).
  int get spending => switch (type) {
    _ when isReconciliation => 0,
    EntryType.expense => worth,
    EntryType.transfer => fee,
    EntryType.income when isRefund => -worth,
    _ => 0,
  };

  /// A capital reduction: the company takes back [shares] (negative) and
  /// returns [amount] in cash, which lowers the cost rather than earning.
  bool get isReduction => type == EntryType.dividend && shares < 0;

  /// What an investment entry moves on its account, from the one rule
  /// for a trade's money (`settlementAmount`): a buy paid with its fee
  /// (negative), a sale received less fee and tax, a cash dividend less
  /// the premium withheld, the cash back of a capital reduction. 0 for
  /// any other entry.
  int get settlement {
    final kind = switch (type) {
      EntryType.buy => TradeKind.buy,
      EntryType.sell => TradeKind.sell,
      EntryType.dividend when isReduction => TradeKind.capitalReturn,
      EntryType.dividend => TradeKind.dividend,
      _ => null,
    };
    if (kind == null) return 0;
    return settlementAmount(kind, gross: amount, fee: fee, tax: tax);
  }

  /// What a dividend paid out, after the premium withheld.
  int get dividendNet =>
      type == EntryType.dividend && !isReduction ? settlement : 0;

  /// What the entry brings in: income and dividends, not refunds nor a
  /// reconciliation ([isReconciliation]).
  int get earning => switch (type) {
    _ when isReconciliation => 0,
    EntryType.income when !isRefund => worth,
    EntryType.dividend => dividendNet,
    _ => 0,
  };

  /// [spending] by category: the parts of a split, a transfer's fee under
  /// [feeCategory]; a refund's parts give back (D65).
  List<(String, int)> get spendingParts {
    if (spending == 0) return const [];
    if (type == EntryType.transfer) return [(feeAs ?? feeCategory, fee)];
    if (_splitCounts) {
      return isRefund
          ? [for (final (name, value) in parts) (name, -value)]
          : parts;
    }
    return [(category, spending)];
  }

  /// [amount] by category, in the account's own currency: the parts of a
  /// split, or the whole under [category]. A foreign entry with a value at
  /// home goes whole under [category], as [spendingParts] counts it.
  List<(String, int)> get amountParts =>
      _splitCounts ? parts : [(category, amount)];

  /// Whether the parts of a split are what is counted by category.
  bool get _splitCounts => parts.isNotEmpty && home == null;

  /// This entry with the given fields changed.
  Entry _with({
    String? id,
    String? account,
    String? category,
    String? merchant,
    List<String>? tags,
    List<(String, int)>? parts,
  }) => Entry(
    id: id ?? this.id,
    date: date,
    type: type,
    amount: amount,
    account: account ?? this.account,
    category: category ?? this.category,
    note: note,
    to: to,
    holding: holding,
    shares: shares,
    recurring: recurring,
    merchant: merchant ?? this.merchant,
    tags: tags ?? this.tags,
    parts: parts ?? this.parts,
    fee: fee,
    tax: tax,
    refundOf: refundOf,
    installments: installments,
    average: average,
    split: split,
    home: home,
    received: received,
    group: group,
    dayTrade: dayTrade,
    mark: mark,
    settles: settles,
    feeAs: feeAs,
    loanPeriod: loanPeriod,
  );

  /// This entry as one of those written together as [group] (none when
  /// null), under [id] and for [amount] when given: a part of the whole,
  /// whose worth at home ([home]) is then the same part of the whole's,
  /// rounded half away from zero (review 43 #6).
  Entry inGroup(String? group, {String? id, int? amount}) => Entry(
    id: id ?? this.id,
    date: date,
    type: type,
    amount: amount ?? this.amount,
    account: account,
    category: category,
    note: note,
    to: to,
    holding: holding,
    shares: shares,
    recurring: recurring,
    merchant: merchant,
    tags: tags,
    parts: parts,
    fee: fee,
    tax: tax,
    refundOf: refundOf,
    installments: installments,
    average: average,
    split: split,
    home: amount == null ? home : _homeOf(amount),
    received: received,
    group: group,
    dayTrade: dayTrade,
    mark: mark,
    settles: settles,
    feeAs: feeAs,
    loanPeriod: loanPeriod,
  );

  /// [home] for [part] of [amount].
  int? _homeOf(int part) {
    final whole = home;
    if (whole == null || amount == 0 || part == amount) return whole;
    return Money.quantizeRatio(
      Currency.units,
      BigInt.from(whole) * BigInt.from(part),
      BigInt.from(amount),
    ).minorUnits.toInt();
  }

  /// This entry with what ties it to others and what marks it as given:
  /// its [group], the [recurring] item it books, its [mark] and whether
  /// it is a [dayTrade], each replaced, as a file read back writes them.
  Entry withLinks({
    String? group,
    String? recurring,
    EntryMark? mark,
    bool dayTrade = false,
  }) => Entry(
    id: id,
    date: date,
    type: type,
    amount: amount,
    account: account,
    category: category,
    note: note,
    to: to,
    holding: holding,
    shares: shares,
    recurring: recurring,
    merchant: merchant,
    tags: tags,
    parts: parts,
    fee: fee,
    tax: tax,
    refundOf: refundOf,
    installments: installments,
    average: average,
    split: split,
    home: home,
    received: received,
    group: group,
    dayTrade: dayTrade,
    mark: mark,
    settles: settles,
    feeAs: feeAs,
    loanPeriod: loanPeriod,
  );

  /// This refund with what it gives back of its spending as that
  /// spending now stands (D126): the [account] it went back to, its
  /// [category], [parts], [tags] and worth at [home].
  Entry withShare({
    required String account,
    required String category,
    required List<(String, int)> parts,
    required List<String> tags,
    required int? home,
  }) => Entry(
    id: id,
    date: date,
    type: type,
    amount: amount,
    account: account,
    category: category,
    note: note,
    to: to,
    holding: holding,
    shares: shares,
    recurring: recurring,
    merchant: merchant,
    tags: tags,
    parts: parts,
    fee: fee,
    tax: tax,
    refundOf: refundOf,
    installments: installments,
    average: average,
    split: split,
    home: home,
    received: received,
    group: group,
    dayTrade: dayTrade,
    mark: mark,
    settles: settles,
    feeAs: feeAs,
    loanPeriod: loanPeriod,
  );

  /// This entry with its worth at [home] and what it delivers,
  /// [received], as given: null for either works it out anew.
  Entry withWorth({required int? home, required int? received}) => Entry(
    id: id,
    date: date,
    type: type,
    amount: amount,
    account: account,
    category: category,
    note: note,
    to: to,
    holding: holding,
    shares: shares,
    recurring: recurring,
    merchant: merchant,
    tags: tags,
    parts: parts,
    fee: fee,
    tax: tax,
    refundOf: refundOf,
    installments: installments,
    average: average,
    split: split,
    home: home,
    received: received,
    group: group,
    dayTrade: dayTrade,
    mark: mark,
    settles: settles,
    feeAs: feeAs,
    loanPeriod: loanPeriod,
  );

  /// This entry under another [id], as the store knows it after an edit.
  Entry withId(String id) => _with(id: id);

  /// This entry with its fee under [category].
  Entry _feeAs(String category) => Entry(
    id: id,
    date: date,
    type: type,
    amount: amount,
    account: account,
    category: this.category,
    note: note,
    to: to,
    holding: holding,
    shares: shares,
    recurring: recurring,
    merchant: merchant,
    tags: tags,
    parts: parts,
    fee: fee,
    tax: tax,
    refundOf: refundOf,
    installments: installments,
    average: average,
    split: split,
    home: home,
    received: received,
    group: group,
    dayTrade: dayTrade,
    mark: mark,
    settles: settles,
    feeAs: category,
    loanPeriod: loanPeriod,
  );

  /// This entry kept in [account] instead.
  Entry withAccount(String account) => _with(account: account);

  /// This entry with its merchant or tags changed.
  Entry withLabels({String? merchant, List<String>? tags}) =>
      _with(merchant: merchant, tags: tags);

  /// This entry with [from], or its category, renamed to [name].
  Entry withCategory(String name, {String? from}) {
    // Parts that end up in the same category become one.
    final merged = <String, int>{};
    for (final (part, value) in parts) {
      final into = part == (from ?? category) ? name : part;
      merged[into] = (merged[into] ?? 0) + value;
    }
    final renamed = from == null || category == from ? name : category;
    if (feeAs != null && feeAs == from) {
      return _with(
        category: renamed,
        parts: merged.length < 2
            ? const []
            : [
                for (final MapEntry(:key, :value) in merged.entries)
                  (key, value),
              ],
      )._feeAs(name);
    }
    return _with(
      category: merged.length == 1 ? merged.keys.single : renamed,
      parts: merged.length < 2
          ? const []
          : [for (final MapEntry(:key, :value) in merged.entries) (key, value)],
    );
  }

  /// What the lists show: the note, else the category.
  String get title => note.isNotEmpty ? note : category;

  bool get isInvestment =>
      type == EntryType.buy ||
      type == EntryType.sell ||
      type == EntryType.dividend;
}
