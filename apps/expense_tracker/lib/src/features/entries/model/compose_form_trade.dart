import 'dart:math';

import 'package:core/foundation_values.dart'
    show BusinessDate, BusinessDayAnswer;
import 'package:design/display/amount.dart' show stockPrice;
import 'package:ledger_trade_costs/calc/settlement.dart';
import 'package:ledger_trade_costs/model/trade_values.dart' show TradeKind;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/trade_messages.dart';
import '../../../core/messages/validation_messages.dart';
import '../../../core/ledger/trading.dart';
import 'compose_form.dart';

// A buy or sale of shares: what the shares sold cost, and when it settles;
// and how a dividend changes the shares held.

/// How a dividend changes the shares held: not at all, by shares paid out
/// (配股), by a split (分割), or by a capital reduction (減資).
enum ShareChange { none, stockDividend, split, capitalReduction }

extension TradeFields on ComposeForm {
  /// The broker's fee and tax the ledger's Taiwan rules suggest for the
  /// trade being written.
  (int, int) get suggested =>
      suggestedFor(type, holding ?? '', amount, shares, date, dayTraded);

  /// Whether the sale is taxed as a day trade: chosen, and still one that
  /// can be.
  bool get dayTraded => dayTrade && dayTradeOffered;

  /// Whether the sale can be a day trade: of a company's shares, and of no
  /// more than were bought that day and not sold as one already. So can one
  /// the book keeps as such, as its buy may be in no record here, until its
  /// stock or day is changed.
  bool get dayTradeOffered {
    final code = holding;
    if (type != EntryType.sell || code == null) return false;
    final own = editing;
    if (own != null &&
        own.dayTrade &&
        own.holding == code &&
        own.date == date) {
      return true;
    }
    if (!dayTradeTaxed(code)) return false;
    var left = 0;
    for (final e in ledger.entryQueryService.tradesInBookOrder(code)) {
      if (e.date != date || e.id == own?.id) continue;
      if (e.type == EntryType.buy) left += e.shares;
      if (e.dayTrade) left -= e.shares;
    }
    return left > 0 && shares <= left;
  }

  /// The broker's discount a trade from or into [account] is charged at:
  /// the account's own, else the phone-wide [brokerDiscount].
  int get tradeDiscount =>
      ledger.accounts.byId(account)?.brokerDiscount ?? brokerDiscount;

  /// The fee and tax the rules suggest for a [kind] of [shares] of [code]
  /// for [amount] on [day], at the [tradeDiscount]; a [dayTrade] sale at
  /// the day-trade tax rate.
  (int, int) suggestedFor(
    EntryType kind,
    String code,
    int amount,
    int shares,
    DateTime day,
    bool dayTrade,
  ) {
    final tax = kind == EntryType.sell
        ? saleTax(code, amount, shares, day, dayTrade: dayTrade)
        : 0;
    return (
      brokerFee(
        amount,
        shares,
        discount: tradeDiscount,
        minimums: brokerMinimums,
      ),
      tax,
    );
  }

  /// The trade's fee and tax: as typed, else as suggested.
  (int, int) get charges {
    if (type != EntryType.buy && type != EntryType.sell) return (0, 0);
    final (fee, tax) = suggested;
    return (tradeFee ?? fee, tradeTax ?? tax);
  }

  /// What a trade settles at, by the same rule as the saved entry
  /// (`settlementAmount`): paid for a buy with its fee, received for a
  /// sale less fee and tax; as a size, without its sign.
  int get settlement {
    final (fee, tax) = charges;
    final kind = trade == EntryType.sell ? TradeKind.sell : TradeKind.buy;
    return settlementAmount(kind, gross: amount, fee: fee, tax: tax).abs();
  }

  /// What the shares being sold cost, by the method chosen ([average] or
  /// first in, first out), from the lots held on the sale's day: the
  /// stock's trades up to then ([tradesBefore]), the sale being changed
  /// left out. Null for a buy, before a holding is chosen, and for more
  /// shares than were held then, which no cost answers.
  ///
  /// Worked out again only when what it rests on changes (the stock, the
  /// shares, the method, the day, the book's entries and holdings, or
  /// today), not on every keystroke elsewhere in the form.
  int? get saleCost {
    final code = holding;
    if (trade != EntryType.sell || code == null) return null;
    final key = (
      code,
      shares,
      average,
      date,
      editing?.id,
      ledger.today,
      ledger.revisionOf(Topic.entries),
      // The holdings the book starts from change with the market.
      ledger.revisionOf(Topic.market),
    );
    if (key == keptSaleCostKey) return keptSaleCost;
    keptSaleCostKey = key;
    return keptSaleCost = ledger.holdings.saleCostWith(
      tradesBefore(code),
      code,
      shares,
      average: average,
    );
  }

  /// The book's trades of [code] before the one being written: those of
  /// earlier days and, on its day, those written before it; the entry
  /// being changed is left out, and so is all that follows it on its day.
  /// A stock's lots are worked out from its own trades alone, so the
  /// other stocks' are left out too.
  List<Entry> tradesBefore(String code) {
    final changed = editing;
    final before = <Entry>[];
    var past = false;
    // The stock's own entries, in the book's order, when the entry being
    // changed is one of them (or none is): where it stands among them is
    // all that decides which of its day come before. Otherwise every
    // entry, to find where it stands.
    final source = changed == null || changed.holding == code
        ? ledger.entryQueryService.tradesInBookOrder(code)
        // Exception to as-of-today: taken through countedOn just below.
        : ledger.entries.all;
    // A trade is dated today at the latest: one an old book dated
    // later is not before it, as the holdings do not count it yet.
    for (final e in countedOn(source, ledger.today)) {
      if (changed != null && e.id == changed.id) {
        past = true;
        continue;
      }
      if (e.holding != code || e.date.isAfter(date)) continue;
      // On the day itself, a new entry comes after all; one changed keeps
      // its place, unless it moved to another day.
      if (past && changed!.date == date && e.date == date) continue;
      before.add(e);
    }
    return before;
  }

  /// The day the trade settles: two exchange days after it (T+2),
  /// holidays skipped where the calendar knows the year.
  BusinessDayAnswer<BusinessDate> get settles => settlementDay(date);

  /// The shares of the stock held on the day written, without this entry's
  /// own: what a sale can sell and a split or 配股 is counted on. Null
  /// when none were.
  int? get heldShares {
    final code = holding;
    if (code == null) return null;
    final own = editing;
    final counted = ledger.holdings.sharesCountedOn(code, date);
    final held = own == null || own.holding != code || own.date.isAfter(date)
        ? counted
        : counted -
              switch (own.type) {
                EntryType.sell => -own.shares,
                EntryType.buy || EntryType.dividend => own.shares,
                _ => 0,
              };
    return held > 0 ? held : null;
  }

  /// The close kept of the stock traded, when it is of about the day
  /// written; null when none is, as for a trade of long ago.
  double? get closeNear {
    final code = holding, day = ledger.marketData.quotedOn;
    if (code == null || day == null || !ledger.holdings.hasQuote(code)) {
      return null;
    }
    if (date.difference(day).inDays.abs() > 7) return null;
    return ledger.holdings.byCode(code)?.price;
  }

  /// Whether the price typed is a fifth or more away from [closeNear]: a
  /// day moves one by a tenth at most, so it may be typed wrong.
  bool get priceFarFromClose => switch (closeNear) {
    final close? when close > 0 && price > 0 =>
      (price - close).abs() >= close / 5,
    _ => false,
  };

  /// The shares the dividend adds or takes when [rate] is what the
  /// company says: the shares one becomes for a split, those
  /// given or given back for a thousand otherwise. Counted on
  /// [heldShares], the part of a share left out, as it is paid in cash.
  int sharesFromRate(double rate) {
    final held = heldShares ?? 0;
    // A hair more, so 0.1 × 3 does not lose the share it comes to.
    int whole(double shares) => (shares + 1e-6).floor();
    return switch (shareChangeKind) {
      ShareChange.none => 0,
      ShareChange.stockDividend => whole(held * rate / 1000),
      ShareChange.split => max(0, whole(held * rate) - held),
      ShareChange.capitalReduction => max(0, held - whole(held * rate / 1000)),
    };
  }

  /// Whether the dividend's premium is worked out from its amount; when
  /// not, it is none until typed from the notice.
  bool get premiumKnown => premiumFollowsAmount(holding ?? '');

  /// How the dividend being written changes the shares held.
  ShareChange get shareChangeKind => !shareChange
      ? ShareChange.none
      : reduce
      ? ShareChange.capitalReduction
      : splitShares
      ? ShareChange.split
      : ShareChange.stockDividend;

  /// Changes the shares held by [kind]; none leaves no shares written.
  void setShareChange(ShareChange kind) {
    shareChange = kind != ShareChange.none;
    splitShares = kind == ShareChange.split;
    reduce = kind == ShareChange.capitalReduction;
    if (kind == ShareChange.none) shares = 0;
  }
}

/// What the ledger says before a trade is kept, such as a cash account
/// left below nothing by buying shares.
extension SaveWarning on ComposeForm {
  /// What the ledger says before keeping the entry, which may still be
  /// kept, such as a cash account left below nothing by buying shares;
  /// null when nothing, or while the entry would be refused. Worked out
  /// once per change of the entry or the book, not on every frame that
  /// shows it.
  String? get warning {
    final made = buildAll();
    final key =
        '${ledger.revision}|$figures|$closeNear|${made.map(_fields).join('|')}';
    if (key == keptWarningFor) return keptWarning;
    keptWarningFor = key;
    return keptWarning = _warningOf(made);
  }

  String? _warningOf(List<Entry> made) {
    RecordIssue? said;
    for (final e in made) {
      final was = ledger.entries.byId(e.id);
      // The shares a sale takes are the save's to check, by replaying the
      // trades; no warning rests on them.
      for (final issue in ledger.entryValidator.issues(
        e,
        replacing: was,
        holdings: false,
      )) {
        if (issue.isError) return null;
        said ??= issue;
      }
    }
    if (said != null) return validationMessage(said, figures: figures);
    return trading && priceFarFromClose
        ? TradeWords.farFromClose(stockPrice(closeNear!))
        : null;
  }

  /// Every field of [e] but its id, which a new entry draws afresh each
  /// time it is built.
  static String _fields(Entry e) => (
    e.date,
    e.type,
    e.amount,
    e.account,
    e.category,
    e.to,
    e.holding,
    e.shares,
    e.parts,
    e.fee,
    e.tax,
    e.refundOf,
    e.installments,
    e.average,
    e.dayTrade,
    e.split,
    e.home,
    e.received,
    e.group,
  ).toString();
}
