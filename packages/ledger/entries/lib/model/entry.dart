import 'package:core/foundation_values.dart' show Currency, Money;
import 'package:ledger_trade_costs/calc/settlement.dart';
import 'package:ledger_trade_costs/model/trade_values.dart';

import 'entry_reads.dart';
import 'trade_price.dart';

// Exception to ledger words: 轉帳, 投資, 股息收入 and 其他支出 are names the
// book keeps as data, the categories a transfer, a trade, a dividend and
// a fee are written in.

/// The category every transfer carries.
// Exception to shared words: a name kept in every book, which cannot
// follow what the screens say.
const transferCategory = '轉帳';

/// The category an entry of [type] is kept under, given [category]: a
/// transfer with none carries [transferCategory]. The one rule for it,
/// as the book is read and as a form saves, so opening a transfer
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

/// The category a loan repayment's interest is spending under: the
/// fee of a transfer into a loan ([Entry.feeAs]). A starter category.
const interestCategory = '利息';

/// Where income goes that has no category of their own, such as a card's
/// cashback or money a reconcile found: [feeCategory]'s twin.
const otherIncomeCategory = '其他收入';

/// The names the app books under by itself, each with whether it is
/// income's: what no one picked a category for. A book may call its own
/// otherwise; a category that was called so stands for the name from then
/// on (`Category.standsFor`), and what is booked goes under it
/// ([Entry.filed]).
const bookedNames = {
  feeCategory: false,
  otherIncomeCategory: true,
  dividendCategory: true,
};

/// The note of a reconciliation adjustment (對帳調整), written when
/// the balance the person counts differs from the book's.
const reconcileNote = '對帳調整';

/// What an entry does. Buys, sells and dividends are investment entries.
enum EntryType { expense, income, transfer, buy, sell, dividend }

/// What an entry is besides its type, for the figures that count it:
/// known by this, never by a tag's words, so renaming a tag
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
  /// (改記成支出): what tells a later import of that line that it is
  /// in the book already, not a refund of it. Spending
  /// typed in or imported otherwise never has it.
  readAsSpending,

  /// A reconciliation adjustment (對帳調整), written by 對帳 and a
  /// balance typed into an account's form: it counts as neither spending
  /// nor income whatever its note ([Entry.isReconciliation]). An older
  /// app reads it as no mark and keeps it.
  reconciliation,

  /// Shares bought on a day the person does not remember (過往投資): the
  /// day it is dated on is only where it stands among the others, so no
  /// yearly return is worked out from it. An older app reads it as no
  /// mark and keeps it.
  undated,
}

/// One line of the book, in the smallest unit of its account's currency
/// (whole NT$ for most). What most entries leave as it is (a stock, a fee,
/// a group, ...) is kept beside it in [_More], made only when one is set;
/// its date and amount are counted as read ([EntryReads]).
final class Entry {
  Entry({
    required this.id,
    required this._date,
    required this.type,
    required this._amount,
    required this.account,
    this.category = '',
    this.note = '',
    this.to,
    String? holding,
    int shares = 0,
    String? recurring,
    this.merchant = '',
    this.tags = const [],
    List<(String, int)> parts = const [],
    int fee = 0,
    int tax = 0,
    String? refundOf,
    int installments = 0,
    bool average = false,
    bool split = false,
    int? home,
    int? received,
    String? group,
    bool dayTrade = false,
    EntryMark? mark,
    List<String> settles = const [],
    String? feeAs,
    String? feeFiled,
    int? loanPeriod,
    double? price,
  }) : _more = _More.of(
         holding: holding,
         shares: shares,
         recurring: recurring,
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
         feeFiled: feeFiled,
         loanPeriod: loanPeriod,
         price: type == EntryType.buy || type == EntryType.sell
             ? keptPrice(price, shares: shares, amount: _amount)
             : null,
       );

  final String id;

  /// Midnight UTC of the day.
  DateTime get date => EntryReads.read(_date);
  final DateTime _date;
  final EntryType type;
  int get amount => EntryReads.read(_amount);
  final int _amount;
  final String account;
  final String category;
  final String note;

  /// The receiving account of a transfer.
  final String? to;

  /// Where the money went, such as 全聯福利中心; empty when not noted.
  final String merchant;

  /// Labels that cut across categories, such as 家用.
  final List<String> tags;

  /// The fields below, when any is set; null for an entry with each its
  /// default.
  final _More? _more;

  /// The stock code of an investment entry.
  String? get holding => _more?.holding;
  int get shares => _more?.shares ?? 0;

  /// What a share was traded at, as it was typed or as the broker's
  /// statement writes it, where [amount] over [shares] does not tell it:
  /// 3 at 96.35 are 289 to the dollar, a third of which is 96.33. Null
  /// where it does, for none written, and for one that no longer makes
  /// [amount], as an older version changing the shares leaves it. Said
  /// to the person alone: every sum is of [amount].
  double? get price => _more?.price;

  /// What a share was traded at: [price], else [amount] over [shares]; 0
  /// of none.
  double get sharePrice => price ?? (shares == 0 ? 0 : amount / shares);

  /// The recurring item this entry confirms.
  String? get recurring => _more?.recurring;

  /// A spending split across categories, each with its amount; empty when
  /// the whole goes to [category].
  List<(String, int)> get parts => _more?.parts ?? const [];

  /// The bank's fee on a transfer, the broker's on a trade.
  int get fee => _more?.fee ?? 0;

  /// What ties entries written as one together, such as a dinner paid
  /// partly for oneself and partly for friends: a spending and a transfer
  /// to each friend, with the same group. Null for an entry on its own.
  String? get group => _more?.group;

  /// The securities transaction tax on a sale; the NHI supplementary
  /// premium (二代健保) withheld from a dividend.
  int get tax => _more?.tax ?? 0;

  /// The spending this income gives back, for a refund.
  String? get refundOf => _more?.refundOf;

  /// How many monthly instalments a card purchase is paid in; 0 for one.
  int get installments => _more?.installments ?? 0;

  /// A sale costed at the average price rather than first in, first out.
  bool get average => _more?.average ?? false;

  /// A dividend entry whose [shares] come from a split rather than a stock
  /// dividend: the shares held multiply at the same cost.
  bool get split => _more?.split ?? false;

  /// A sale closing a position opened the same day (當日沖銷), whose
  /// securities transaction tax is the day-trade rate of the dated table
  /// (`TaiwanRates.dayTradeTax`) while that rate lasts. Only a sale may
  /// be one.
  bool get dayTrade => _more?.dayTrade ?? false;

  /// For spending or income in a foreign-currency account: what it was
  /// worth in whole NT$ that day, which the reports and budgets count.
  int? get home => _more?.home;

  /// For a transfer between accounts in different currencies: what
  /// reached [to], in the smallest unit of its currency.
  int? get received => _more?.received;

  /// What the entry is besides its type, if anything ([EntryMark]).
  EntryMark? get mark => _more?.mark;

  /// For money paid back by a person (a transfer out of their account):
  /// the sums paid for them it settles, by id, as ticked on 對方還錢. What
  /// is paid back goes to these first, then to the oldest still owed;
  /// empty for one that ticked none, which settles the oldest first.
  List<String> get settles => _more?.settles ?? const [];

  /// For a transfer: the category its [fee] is spending under; null for
  /// [feeCategory]. A loan repayment books its interest this way, the
  /// transfer itself being the principal ([interestCategory]).
  String? get feeAs => _more?.feeAs;

  /// For a transfer: the category its [fee] is spending under in the book
  /// as it is now: [feeAs], else the one standing for [feeCategory] as
  /// [filed] last put it there. Never kept with the entry: a book that
  /// calls its 其他支出 otherwise has every such fee there, as of today.
  String get feeUnder => feeAs ?? _more?.feeFiled ?? feeCategory;

  /// For a repayment into a loan: the period it pays, counted from 1, as
  /// the person said it; null when not said.
  int? get loanPeriod => _more?.loanPeriod;
  bool get isRefund => refundOf != null;

  /// A reconciliation adjustment: it moves the balance, and so net worth, to
  /// what the person counted, and is neither spending nor income, so the
  /// reports, budgets and tags leave it out.
  ///
  /// One marked [EntryMark.reconciliation] is one, an expense or an income,
  /// whatever its note or category: renaming it changes nothing. One with
  /// no mark is told by its shape, which books kept before the mark
  /// hold: an expense under [feeCategory] or an income under
  /// [otherIncomeCategory], noted [reconcileNote], no refund, split or
  /// instalments. Those are not rewritten (no book step, nothing an older
  /// app or a backup reads differently) until their category changes,
  /// renamed, merged or another: [withCategory] then marks them, as the
  /// shape would no longer tell them.
  bool get isReconciliation => switch (mark) {
    EntryMark.reconciliation =>
      type == EntryType.expense || type == EntryType.income,
    null => isReconciliationByShape,
    _ => false,
  };

  /// Whether this entry has the shape of a reconciliation adjustment,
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

  /// A visit to its [merchant], as a shop's times and sums count them:
  /// spending there. A refund gives back of one and is none itself.
  bool get isVisit => type == EntryType.expense && merchant.isNotEmpty;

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

  /// What the entry put into shares: a purchase with its fee; 0 for any
  /// other entry, a sale too. What the budget for buying counts.
  int get invested => type == EntryType.buy ? -settlement : 0;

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
  /// [feeUnder]; a refund's parts give back.
  List<(String, int)> get spendingParts {
    if (spending == 0) return const [];
    if (type == EntryType.transfer) return [(feeUnder, fee)];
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

  /// This entry with the fields given changed, each other kept; for one
  /// that may be null, [_keep] keeps it.
  Entry _with({
    String? id,
    int? amount,
    String? account,
    String? category,
    String? merchant,
    List<String>? tags,
    List<(String, int)>? parts,
    Object? home = _keep,
    Object? received = _keep,
    Object? group = _keep,
    Object? recurring = _keep,
    Object? mark = _keep,
    bool? dayTrade,
    List<String>? settles,
    String? feeAs,
    Object? feeFiled = _keep,
  }) => Entry(
    id: id ?? this.id,
    date: _date,
    type: type,
    amount: amount ?? _amount,
    account: account ?? this.account,
    category: category ?? this.category,
    note: note,
    to: to,
    holding: holding,
    shares: shares,
    recurring: _kept(recurring, this.recurring),
    merchant: merchant ?? this.merchant,
    tags: tags ?? this.tags,
    parts: parts ?? this.parts,
    fee: fee,
    tax: tax,
    refundOf: refundOf,
    installments: installments,
    average: average,
    split: split,
    home: _kept(home, this.home),
    received: _kept(received, this.received),
    group: _kept(group, this.group),
    dayTrade: dayTrade ?? this.dayTrade,
    mark: _kept(mark, this.mark),
    settles: settles ?? this.settles,
    feeAs: feeAs ?? this.feeAs,
    feeFiled: _kept(feeFiled, _more?.feeFiled),
    loanPeriod: loanPeriod,
    price: price,
  );

  /// This entry as one of those written together as [group] (none when
  /// null), under [id] and for [amount] when given: a part of the whole,
  /// whose worth at home ([home]) is then the same part of the whole's,
  /// rounded half away from zero.
  Entry inGroup(String? group, {String? id, int? amount}) => _with(
    id: id,
    amount: amount,
    home: amount == null ? home : _homeOf(amount),
    group: group,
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
  /// it is a [dayTrade], each replaced, as a file read back writes them;
  /// and the sums it [settles], when given.
  Entry withLinks({
    String? group,
    String? recurring,
    EntryMark? mark,
    bool dayTrade = false,
    List<String>? settles,
  }) => _with(
    group: group,
    recurring: recurring,
    mark: mark,
    dayTrade: dayTrade,
    settles: settles,
  );

  /// This refund with what it gives back of its spending as that
  /// spending now stands: the [account] it went back to, its
  /// [category], [parts], [tags] and worth at [home].
  Entry withShare({
    required String account,
    required String category,
    required List<(String, int)> parts,
    required List<String> tags,
    required int? home,
  }) => _with(
    account: account,
    category: category,
    parts: parts,
    tags: tags,
    home: home,
  );

  /// This entry with its worth at [home] and what it delivers,
  /// [received], as given: null for either works it out anew.
  Entry withWorth({required int? home, required int? received}) =>
      _with(home: home, received: received);

  /// This entry under another [id], as the store knows it after an edit.
  Entry withId(String id) => _with(id: id);

  /// This entry with its fee under [category].
  Entry _feeAs(String category) => _with(feeAs: category);

  /// This entry with what it names of [bookedNames] under the category
  /// [standing] gives for that name, the name itself when a category has
  /// it or none stands for it: its category, its parts and its fee, and
  /// where a fee with no category of its own goes ([feeUnder]). This
  /// entry itself when that changes nothing.
  Entry filed(String Function(String name) standing) {
    var filed = this;
    for (final name in bookedNames.keys) {
      if (category != name &&
          feeAs != name &&
          !parts.any((part) => part.$1 == name)) {
        continue;
      }
      final under = standing(name);
      if (under != name) filed = filed.withCategory(under, from: name);
    }
    final plain = type == EntryType.transfer && fee > 0 && feeAs == null;
    final under = plain ? standing(feeCategory) : feeCategory;
    final kept = under == feeCategory ? null : under;
    return kept == _more?.feeFiled ? filed : filed._with(feeFiled: kept);
  }

  /// This entry kept in [account] instead.
  Entry withAccount(String account) => _with(account: account);

  /// This entry with its merchant or tags changed.
  Entry withLabels({String? merchant, List<String>? tags}) =>
      _with(merchant: merchant, tags: tags);

  /// This entry with [from], or its category, renamed to [name]. One
  /// told for a reconciliation by its shape, which names its category, is
  /// marked as one: it stays neither spending nor income.
  Entry withCategory(String name, {String? from}) {
    // Parts that end up in the same category become one.
    final merged = <String, int>{};
    for (final (part, value) in parts) {
      final into = part == (from ?? category) ? name : part;
      merged[into] = (merged[into] ?? 0) + value;
    }
    final renamed = from == null || category == from ? name : category;
    final marked = renamed != category && mark == null && isReconciliation
        ? EntryMark.reconciliation
        : mark;
    if (feeAs != null && feeAs == from) {
      return _with(
        category: renamed,
        mark: marked,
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
      mark: marked,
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

/// What [Entry._with] is given for a field that may be null to keep it.
const _keep = Object();

/// [given], or [kept] when [given] is [_keep].
T _kept<T>(Object? given, T kept) =>
    identical(given, _keep) ? kept : given as T;

/// The fields of an [Entry] most entries leave as they are, kept apart
/// so a plain one carries one reference for them all.
final class _More {
  const _More({
    required this.holding,
    required this.shares,
    required this.recurring,
    required this.parts,
    required this.fee,
    required this.tax,
    required this.refundOf,
    required this.installments,
    required this.average,
    required this.split,
    required this.home,
    required this.received,
    required this.group,
    required this.dayTrade,
    required this.mark,
    required this.settles,
    required this.feeAs,
    required this.feeFiled,
    required this.loanPeriod,
    required this.price,
  });

  /// These fields, or null when each is its default.
  static _More? of({
    required String? holding,
    required int shares,
    required String? recurring,
    required List<(String, int)> parts,
    required int fee,
    required int tax,
    required String? refundOf,
    required int installments,
    required bool average,
    required bool split,
    required int? home,
    required int? received,
    required String? group,
    required bool dayTrade,
    required EntryMark? mark,
    required List<String> settles,
    required String? feeAs,
    required String? feeFiled,
    required int? loanPeriod,
    required double? price,
  }) {
    if (holding == null &&
        shares == 0 &&
        recurring == null &&
        parts.isEmpty &&
        fee == 0 &&
        tax == 0 &&
        refundOf == null &&
        installments == 0 &&
        !average &&
        !split &&
        home == null &&
        received == null &&
        group == null &&
        !dayTrade &&
        mark == null &&
        settles.isEmpty &&
        feeAs == null &&
        feeFiled == null &&
        loanPeriod == null &&
        price == null) {
      return null;
    }
    return _More(
      holding: holding,
      shares: shares,
      recurring: recurring,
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
      feeFiled: feeFiled,
      loanPeriod: loanPeriod,
      price: price,
    );
  }

  final String? holding;
  final int shares;
  final String? recurring;
  final List<(String, int)> parts;
  final int fee;
  final int tax;
  final String? refundOf;
  final int installments;
  final bool average;
  final bool split;
  final int? home;
  final int? received;
  final String? group;
  final bool dayTrade;
  final EntryMark? mark;
  final List<String> settles;
  final String? feeAs;
  final String? feeFiled;
  final int? loanPeriod;
  final double? price;
}
