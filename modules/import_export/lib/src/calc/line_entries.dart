import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/money/price.dart' show scaledPrice;
import 'package:domain/data_exchange.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart';

import '../model/import_book.dart';
import '../model/words.dart';
import 'book_matches.dart';
import 'file_categories.dart';
import 'file_refunds.dart';
import 'import.dart';
import 'import_accounts.dart';
import 'import_lines.dart';

/// Makes the entry a line of the file says, each kind beside the rules it
/// shares. Of the line last made: its reading as spending too ([spent]),
/// and the purchase it takes back that is asked about ([askedTwin]).
final class LineEntries {
  LineEntries(
    this.book,
    this.accounts,
    this.categories,
    this.matches,
    this.refunds, {
    required this.signs,
  });

  final ImportBook book;
  final ImportAccounts accounts;
  final FileCategories categories;
  final BookMatches matches;
  final FileRefunds refunds;

  /// How the file writes its 支出 amounts.
  final SpendingSigns signs;

  /// The id the entry being made takes.
  var _id = '';

  /// The entries whose worth at home is an estimate (`Import.estimated`).
  final estimated = <String, FoundOn>{};

  /// The trades whose 成交價 does not make their amount
  /// (`Import.unpriced`).
  final unpriced = <String>{};

  /// The book's entries that book a fee as a category ([Entry.feeAs]), in
  /// the order written: all a loan's interest is looked for among, found
  /// once, on the first transfer into a loan with a fee.
  List<Entry>? _withFees;

  /// Whether the line being made is a 支出 of a signed file: not
  /// one with no 類型, read as the person said.
  var _signedNow = false;

  /// The exact twin the refund being made takes back, asked about.
  Entry? get askedTwin => _askedTwin;
  Entry? _askedTwin;

  /// The line being made as spending, beside its reading as income, when
  /// the person decides which; null for any other line.
  Entry? get spent => _spent;
  Entry? _spent;

  /// The entry of [l], or why it is left out.
  Object of(ReadLine l) {
    _id = l.id;
    _askedTwin = null;
    _spent = null;
    _signedNow = signs == SpendingSigns.signed && !l.blank;
    return switch (l.kind) {
      LineKind.expense => _cashFlow(l, income: false),
      LineKind.income => _cashFlow(l, income: true),
      // Spending taken back: a refund only of the same shop's purchase,
      // never of the latest unrelated one; else income.
      LineKind.refund when l.named == LineKind.expense => switch (_refund(
        l,
        sameShop: true,
      )) {
        importNoOriginalWords when _signedNow => _eitherWay(l),
        importNoOriginalWords => _cashFlow(l, income: true),
        final made => made,
      },
      LineKind.refund => _refund(l),
      LineKind.transfer => _transfer(l),
      _ => _investment(l),
    };
  }

  /// A positive 支出 of a signed file that no purchase of the same shop
  /// takes back: read as income, and as spending into [spent].
  /// Spending first, so a category it names is made a spending one, as a
  /// 支出 line means; the income reading then counts as 其他收入.
  Object _eitherWay(ReadLine l) {
    final spending = _cashFlow(l, income: false);
    _spent = spending is Entry ? spending : null;
    return _cashFlow(l, income: true);
  }

  Object _cashFlow(ReadLine l, {required bool income}) {
    final ReadLine(:cell, :day, :account, :from, :amount, :note) = l;
    final String category;
    var parts = const <(String, int)>[];
    switch (ExchangeColumn.category.cell.read(
      cell(ExchangeColumn.category),
      from.currency,
      split: !income,
    )) {
      case SplitUnreadable():
        return ImportLineWords.splitUnread;
      case OneCategory(:final name):
        category = categories.named(name, income: income);
      // Parts that do not add up to the amount are the ledger's to
      // refuse, as a split typed in.
      case SplitCategory(parts: final written):
        parts = [
          for (final (name, part) in written)
            (categories.named(name, income: false), part),
        ];
        category = parts.first.$1;
    }
    final (home, homeProblem) = readCellAmount(book, cell, ExchangeColumn.home);
    if (homeProblem != null) return homeProblem;
    final installments = income
        ? 0
        : ExchangeColumn.installments.cell.read(
                cell(ExchangeColumn.installments),
              ) ??
              0;
    return Entry(
      id: _id,
      date: day,
      type: income ? EntryType.income : EntryType.expense,
      amount: amount,
      account: account,
      category: category,
      parts: parts,
      note: note,
      merchant: cell(ExchangeColumn.merchant),
      tags: ExchangeColumn.tags.cell.read(cell(ExchangeColumn.tags)),
      // More than one off a card is the ledger's to refuse, as typed in.
      installments: installments > 1 || from.kind == AccountKind.card
          ? installments
          : 0,
      home: from.foreign ? home ?? _atRateOf(amount, from.currency, day) : null,
    );
  }

  /// A refund of the spending it takes back ([_takenBack]). On a foreign
  /// account its worth at home is the 台幣金額 written, when it is within
  /// what of the purchase's worth is left, else its share of the
  /// purchase's worth, else the amount at the rate of its day.
  Object _refund(ReadLine l, {bool sameShop = false}) {
    final original = _takenBack(l, sameShop: sameShop);
    if (original is! Entry) return original;
    final ReadLine(:cell, :day, :account, :from, :amount, :note) = l;
    // As the composer writes it: the purchase's split and tags.
    final earlier = refunds.of(original);
    final share = refundShare(original, amount, earlier: earlier);
    final (typed, homeProblem) = readCellAmount(
      book,
      cell,
      ExchangeColumn.home,
    );
    if (homeProblem != null) return homeProblem;
    int? home;
    if (from.foreign) {
      // What of the purchase's worth is not yet given back: a refund of
      // all that is left takes all of it.
      final left = refundShare(
        original,
        original.amount,
        earlier: earlier,
      ).home;
      if (typed != null && typed <= 0) return refundHomeWords(null);
      if (typed != null && left != null && typed > left) {
        return refundHomeWords(left, hidden: book.amountsHidden);
      }
      home = typed ?? share.home ?? _atRateOf(amount, from.currency, day);
    }
    return Entry(
      id: _id,
      date: day,
      type: EntryType.income,
      amount: amount,
      account: account,
      category: share.category,
      note: note,
      tags: share.tags,
      parts: share.parts,
      refundOf: original.id,
      home: home,
    );
  }

  /// The spending the refund [l] takes back: the one its 退款對象 names,
  /// when the book or the file has it; else the latest on the same account
  /// up to its day with that much left to give back, the same shop's
  /// first; only the same shop's when [sameShop], for spending taken back
  /// with no 退款對象. Why there is none, when there is none.
  Object _takenBack(ReadLine l, {required bool sameShop}) {
    final ReadLine(:cell, :day, :account, :amount, :note) = l;
    final shop = cell(ExchangeColumn.merchant);
    final named = cell(ExchangeColumn.refundOf);
    if (named.isNotEmpty) {
      final linked = refunds.byFileId[named] ?? book.entry(named);
      // A 退款對象 written and not found is left out, said why, never taken
      // back from the latest purchase instead.
      if (linked == null) {
        return importRefundTargetMissingWords(
          named,
          trashed: book.inTrash(named),
        );
      }
      // What is left of it to give back is weighed by the write rules,
      // once they know it goes back to an account that can take it.
      return FileRefunds.isSpending(linked) && !linked.date.isAfter(day)
          ? linked
          : importNoOriginalWords;
    }
    // Only the same shop's, and no shop named: none to take back.
    if (sameShop && shop.isEmpty) return importNoOriginalWords;
    Entry? latestOf(String? at) => refunds.latest(account, at, day, amount);
    // Rule 3 of the matching. A positive 支出 of a signed file takes back
    // its exact twin first: one no line of the file is,
    // asked about; else one a purchase line of the file is, its
    // refund then plain. Else the latest of the shop,
    // never the spending a positive 支出 was booked as.
    final twins = sameShop && _signedNow
        ? refunds.twins(account, shop, day, amount, note)
        : const <Entry>[];
    _askedTwin = twins.where((e) => !matches.claimed(e)).firstOrNull;
    return _askedTwin ??
        twins.firstOrNull ??
        (shop.isEmpty ? null : latestOf(shop)) ??
        (sameShop ? null : latestOf(null)) ??
        importNoOriginalWords;
  }

  Object _transfer(ReadLine l) {
    final ReadLine(:cell, :day, :account, :from, :amount, :note) = l;
    // Found when the line was read: nothing is made of a file while a
    // name of it is asked about.
    final to = l.into;
    if (to == null) return ImportLineWords.transferInto;
    // Two accounts of the file found one of the book, or a line of one
    // account into itself: said, never dropped unsaid.
    if (to == account) return importSameAccountWords(from.name);
    final arrived = AmountCell.codeOf(cell(ExchangeColumn.received));
    if (currencyRefused(to, arrived) case final why?) return why;
    final target = this.account(to);
    // Of a file writing codes, what a foreign account of another currency
    // got names it, as the app writes it: an amount of none is in NT\$,
    // never read in the account's own.
    if (arrived == null &&
        accounts.codes &&
        target.foreign &&
        target.currency != from.currency &&
        cell(ExchangeColumn.received).isNotEmpty) {
      return importUncodedWords(
        target.name,
        kept: target.currency,
        received: true,
      );
    }
    final (charged, feeProblem) = readCellAmount(
      book,
      cell,
      ExchangeColumn.fee,
    );
    final (received, receivedProblem) = target.currency == from.currency
        ? (null, null)
        : readCellAmount(book, cell, ExchangeColumn.received, target.currency);
    if (feeProblem ?? receivedProblem case final why?) return why;
    final fee = charged ?? 0;
    final repays = target.kind == AccountKind.loan;
    final period = repays
        ? ExchangeColumn.loanPeriod.cell.read(cell(ExchangeColumn.loanPeriod))
        : 0;
    if (period == null) return ImportLineWords.loanPeriod;
    // A card's transfer out, a fee on a card's payment or on a foreign
    // transfer: refused by the book's rules when the line is checked as
    // typed in, in their words.
    return TransferDrafts.between(
      id: _id,
      date: day,
      amount: amount,
      from: account,
      note: note,
      to: to,
      fee: fee,
      feeAs: switch (cell(ExchangeColumn.feeAs)) {
        '' => repays && fee > 0 ? _interestOf(target) : null,
        final named => categories.ofFee(named),
      },
      received: received,
      loanPeriod: period == 0 ? null : period,
      // By their 編號 in the file, until every line is made.
      settles: ExchangeColumn.settles.cell.read(cell(ExchangeColumn.settles)),
    );
  }

  /// What the fee into [loan] is spending under where the line does not
  /// say: interest, as the composer books it.
  String? _interestOf(Account loan) => loanInterestAmong(
    book.categoryNamed,
    // Exception to as-of-today: the latest interest of any day. By day, the
    // order written breaking a tie: the latest dated, not the latest
    // written.
    _withFees ??= _byDay([
      for (final e in book.entries)
        if (e.feeAs != null) e,
    ]),
    categories.made,
    loan: loan.id,
    today: book.today,
  );

  Object _investment(ReadLine l) {
    final ReadLine(:cell, :kind, :day, :account, :from, :amount, :note) = l;
    final code = cell(ExchangeColumn.code).toUpperCase();
    if (code.isEmpty) return ImportLineWords.code;
    if (from.kind == AccountKind.card) return ImportLineWords.cardTrade;
    final shares =
        ExchangeColumn.shares.cell.read(cell(ExchangeColumn.shares)) ?? 0;
    final needsShares = kind != LineKind.cash;
    if (needsShares && shares <= 0) return ImportLineWords.shares;
    final trade = kind == LineKind.buy || kind == LineKind.sell;
    final (fee, feeProblem) = trade
        ? readCellAmount(book, cell, ExchangeColumn.fee)
        : (null, null);
    final (tax, taxProblem) = kind == LineKind.cut
        ? (null, null)
        : readCellAmount(book, cell, ExchangeColumn.tax);
    if (feeProblem ?? taxProblem case final why?) return why;
    final price = trade
        ? ExchangeColumn.price.cell.read(cell(ExchangeColumn.price))
        : 0.0;
    if (price == null) return ImportLineWords.price;
    final made = Entry(
      id: _id,
      date: day,
      type: switch (kind) {
        LineKind.buy => EntryType.buy,
        LineKind.sell => EntryType.sell,
        _ => EntryType.dividend,
      },
      amount: amount,
      account: account,
      category: trade ? investmentCategory : dividendCategory,
      note: note,
      holding: code,
      shares: switch (kind) {
        LineKind.cash => 0,
        LineKind.cut => -shares,
        _ => shares,
      },
      fee: fee ?? 0,
      tax: tax ?? 0,
      split: kind == LineKind.split,
      average:
          kind == LineKind.sell &&
          ExchangeColumn.costing.cell.read(cell(ExchangeColumn.costing)),
      price: price,
    );
    // The entry keeps a price that makes its amount, or says it by the
    // amount over the shares ([Entry.sharePrice]): one it says otherwise
    // was let go of, the amount staying as the file has it.
    if (price != 0 && scaledPrice(made.sharePrice) != scaledPrice(price)) {
      unpriced.add(_id);
    }
    return made;
  }

  /// The account [id]: one this file adds, or the book's.
  Account account(String id) {
    for (final a in accounts.made) {
      if (a.id == id) return a;
    }
    return book.account(id);
  }

  /// Why the account [id] cannot take an amount the line says is in
  /// [currency]: it is kept in another; null when it can, or the line
  /// names no currency (its amount is then in the account's own).
  String? currencyRefused(String id, String? currency) {
    final kept = account(id).currency;
    if (currency == null || currency == kept) return null;
    return importCurrencyWords(account(id).name, kept: kept, read: currency);
  }

  /// [amount] of [currency] in whole NT\$ at the rate of [day];
  /// the line's entry noted as estimated when today's rate stands
  /// in for a day gone by.
  int? _atRateOf(int amount, String currency, DateTime day) {
    final found = book.rateFoundOn(currency, day);
    if (found != null && found.isTodays && day.isBefore(book.today)) {
      estimated[_id] = found;
    }
    return book.toHomeOn(amount, currency, day);
  }

  /// [written], entries in the order written, oldest day first; of a
  /// day's, in the order written.
  static List<Entry> _byDay(List<Entry> written) {
    final placed = [...written.indexed]
      ..sort((a, b) {
        final byDay = a.$2.date.compareTo(b.$2.date);
        return byDay != 0 ? byDay : a.$1.compareTo(b.$1);
      });
    return [for (final (_, e) in placed) e];
  }
}
