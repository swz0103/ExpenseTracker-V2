// Exception to file length: one reader of a CSV line into the book's
// records, each kind beside the rules it shares; held at its size.
// Exception to shared words: the words a reader of a file's rows says of
// a line it leaves out are kept beside the rule that leaves it out.
import 'dart:collection' show SplayTreeMap;

import 'package:core/constants/category_colors.dart';
import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/money/typed_text.dart' show plainText;
import 'package:domain/credit_cards.dart' show CardSchedule;
import 'package:domain/data_exchange.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart';

import '../model/import_book.dart';
import '../model/words.dart';
import 'exchange_cells.dart';
import 'import.dart';
import 'import_lines.dart';

/// A cell of the line being read, by its column ([ExchangeHeader.cell]).
typedef ImportCell = String Function(ExchangeColumn column);

final class ImportReader {
  ImportReader(this.book, this.fallback, {this.signs = SpendingSigns.none})
    : _names = {for (final a in book.accounts) plainText(a.name): a.id},
      _categoryByName = {
        for (final c in book.categories.reversed) plainText(c.name): c,
      };

  final ImportBook book;
  final String fallback;

  /// How the file writes its 支出 amounts, found from all its lines
  /// before the first is read (D139).
  final SpendingSigns signs;
  final Map<String, String> _names;
  final _accounts = <Account>[];
  final _categories = <Category>[];

  /// Every category of the book and of this file, by name, the book's
  /// first where two share one: found at once, not line by line.
  final Map<String, Category> _categoryByName;

  /// The lines read, with the line each came from.
  final _found = <(int, Entry)>[];

  /// The lines the person decides on (D147), by entry id.
  final _doubtful = <String, DoubtfulLine>{};

  /// The refunds read of a purchase the book holds as this very line with
  /// no mark (R84-9), by entry id: that purchase, asked about once the
  /// whole file is read ([_stillMaybe]).
  final _maybe = <String, Entry>{};

  /// The entries read by their 編號 in the file, for a later refund.
  final _byFileId = <String, Entry>{};

  /// The entries read by the id each takes, for the spending a refund
  /// read names to be found, the book not having it yet.
  final _byId = <String, Entry>{};

  /// Refunds already given against spending in this file, by its id.
  final _refunded = <String, int>{};

  /// The refunds read, by the id of the spending each gives back to, in
  /// the order read: not a pass over the lines read a refund (R86-2).
  final _refundsRead = <String, List<Entry>>{};

  /// The spending a refund without a 退款對象 may take back, by account
  /// (`(account, null)`) and by account and shop (`(account, shop)`):
  /// the book's, then this file's as each is read, the oldest day first
  /// and in that order within a day. Made once, on the first such refund,
  /// so a file of refunds is not a pass over the book a line (review 86,
  /// R86-2).
  Map<(String, String?), _ByDay>? _spendingIndex;

  /// The book's entries that book a fee as a category ([Entry.feeAs]), in
  /// the order written: all a loan's interest is looked for among, found
  /// once, on the first transfer into a loan with a fee (review 86, R86-2).
  List<Entry>? _withFees;

  /// How many lines of the file were left out as the same as an entry of
  /// the book with no 改記支出 mark, by what makes them the same.
  final _matched = <Object, int>{};

  /// How many lines were left out as the same as one marked as booked
  /// from a positive 支出 (review 97, R97-1), counted apart.
  final _matchedMarked = <Object, int>{};

  /// The plain purchase lines left out on a marked entry, there being no
  /// unmarked one left, by what makes them the same: a positive line read
  /// later takes the marked entry from the latest of them (review 100,
  /// R100-1).
  final _heldBack = <Object, List<({int line, Entry made, String id})>>{};

  /// The group each 群組 written in the file is kept under in the book.
  final _groupOf = <String, String>{};
  final _problems = <String>[];

  /// The line of the file being read, and the id its entry takes.
  var _line = 1;
  var _id = '';
  var _skipped = 0;

  /// The entries whose worth at home is an estimate ([Import.estimated]).
  final _estimated = <String, FoundOn>{};

  /// [amount] of [currency] in whole NT\$ at the rate of [day] (D58,
  /// D123); the line's entry noted as estimated when today's rate stands
  /// in for a day gone by.
  int? _atRateOf(int amount, String currency, DateTime day) {
    final found = book.rateFoundOn(currency, day);
    if (found != null && found.isTodays && day.isBefore(book.today)) {
      _estimated[_id] = found;
    }
    return book.toHomeOn(amount, currency, day);
  }

  void skip(int line, String why) {
    _skipped++;
    _problems.add(ImportLineWords.skipped(line, why));
  }

  Account _account(String id) {
    for (final a in _accounts) {
      if (a.id == id) return a;
    }
    return book.account(id);
  }

  /// The account named [name], added when the book has none: kept in
  /// [currency], the one the line's amount names (IMP-02), else in NT\$.
  /// A card or a loan is kept in NT\$ only, so one named in another
  /// currency is made a bank account.
  String _accountNamed(String name, {String? currency}) {
    if (name.isEmpty) return fallback;
    final known = _names[name];
    if (known != null) return known;
    final code = currency ?? homeCode;
    final named = accountKindNamed(name);
    final kind = code != homeCode && named.isDebt ? AccountKind.bank : named;
    final card = kind == AccountKind.card;
    final made = Account(
      book.newId(),
      name,
      kind,
      0,
      currency: code,
      closingDay: card ? CardSchedule.defaultClosingDay : null,
      dueDay: card ? CardSchedule.defaultDueDay : null,
    );
    _accounts.add(made);
    return _names[name] = made.id;
  }

  /// Why the account [id] cannot take an amount the line says is in
  /// [currency]: it is kept in another; null when it can, or the line
  /// names no currency (its amount is then in the account's own).
  String? _currencyRefused(String id, String? currency) {
    final kept = _account(id).currency;
    if (currency == null || currency == kept) return null;
    return importCurrencyWords(_account(id).name, kept: kept, read: currency);
  }

  /// The category named [name] for income or spending, added when the
  /// book has none; a name the other side uses goes to 其他.
  String _categoryNamed(String name, {required bool income}) {
    final other = income ? otherIncomeCategory : feeCategory;
    if (name.isEmpty) return other;
    if (_categoryByName[name] case final c?) {
      return c.income == income ? c.name : other;
    }
    // A name the book keeps for itself is not made a category.
    if (!book.isCategoryNameFree(name)) return other;
    final count = book.categories.length + _categories.length;
    final made = Category(
      name,
      income ? 'income' : 'other',
      nextCategoryColor(count),
      income: income,
    );
    _categories.add(made);
    _categoryByName[name] = made;
    return name;
  }

  /// The id the entry of a line takes: the 編號 [written], unless the
  /// trash holds an entry of it; a new one when none is written. Null,
  /// with why, when the line cannot be kept for it.
  (String?, String?) _idOf(String written) {
    if (written.isEmpty) return (book.newId(), null);
    if (book.entry(written) != null) return (null, ImportLineWords.inBook);
    if (_byFileId.containsKey(written)) {
      return (null, importRepeatedIdWords(written));
    }
    return (book.inTrash(written) ? book.newId() : written, null);
  }

  /// The group the entries of the 群組 [written] are kept under: the one
  /// written while neither the book nor its trash has an entry of it, so
  /// an entry read never joins a group of the book (review 37 2); a new
  /// one otherwise, the same for every line of the file that writes it.
  String? _groupNamed(String written) {
    if (written.isEmpty) return null;
    // Exception to as-of-today: a group of any day is one not to join.
    final taken = book.inGroup(written).isNotEmpty;
    return _groupOf[written] ??= taken || book.groupInTrash(written)
        ? book.newId()
        : written;
  }

  /// Reads the [line] of the file; why it cannot be kept, or null.
  String? read(ImportCell cell, {required int line}) {
    _line = line;
    final latest = latestEntryDay(book.today);
    final read = ExchangeColumn.date.cell.read(
      cell(ExchangeColumn.date),
      latest: BusinessDate.of(latest),
    );
    if (read case DayRefused(problem: DayProblem.tooLate)) {
      // A transfer the app wrote, 編號 kept, as the settlement before an
      // account is archived may be dated beyond the limit (review 38 1).
      final kind = ExchangeColumn.kind.cell.read(cell(ExchangeColumn.kind));
      return importTooLateWords(
        latest,
        transfer:
            kind is KindNamed &&
            kind.kind == LineKind.transfer &&
            cell(ExchangeColumn.id).isNotEmpty,
      );
    }
    if (read case DayRefused(:final problem)) return dayProblemWords(problem);
    final day = utcDayOf(read)!;
    final LineKind? named;
    switch (ExchangeColumn.kind.cell.read(cell(ExchangeColumn.kind))) {
      case KindUnknown(:final words):
        return ImportLineWords.unknownKind(words);
      case KindNamed(:final kind):
        named = kind;
    }
    final dayTrade = ExchangeColumn.dayTrade.cell.read(
      cell(ExchangeColumn.dayTrade),
    );
    if (dayTrade == null) return importDayTradeWords;
    final LineMark? mark;
    switch (ExchangeColumn.mark.cell.read(cell(ExchangeColumn.mark))) {
      case MarkUnknown(:final words):
        return importMarkWords(words);
      case MarkNamed(mark: final named):
        mark = named;
    }
    final fileId = cell(ExchangeColumn.id);
    final (id, taken) = _idOf(fileId);
    if (taken != null) return taken;
    _id = id!;
    final currency = AmountCell.codeOf(cell(ExchangeColumn.amount));
    final account = _accountNamed(
      cell(ExchangeColumn.account),
      currency: currency,
    );
    if (_currencyRefused(account, currency) case final why?) return why;
    final from = _account(account);
    final (value, unreadable) = readCellAmount(
      book,
      cell,
      ExchangeColumn.amount,
      from.currency,
    );
    if (unreadable != null) return unreadable;
    final kind = lineKindRead(
      named,
      value,
      signed: signs == SpendingSigns.signed,
    );
    final stock = kind == LineKind.stock || kind == LineKind.split;
    if (kind == null || !stock && (value ?? 0) == 0) return importAmountWords;
    final amount = (value ?? 0).abs();
    final note = cell(ExchangeColumn.note);
    // A positive 支出 an earlier import booked as spending (D147, marked
    // EntryMark.readAsSpending) is in the book as that spending: left out
    // as already there, not read as a refund of the spending it made
    // (review 80, 1). Spending without the mark, typed in or imported
    // otherwise, is a purchase the line may take back (review 83, 2).
    if (kind == LineKind.refund &&
        named == LineKind.expense &&
        signs == SpendingSigns.signed &&
        _bookedAsSpending(day, account, amount, note)) {
      return ImportLineWords.inBook;
    }
    _spentReading = null;
    final entry = switch (kind) {
      LineKind.expense || LineKind.income => _cashFlow(
        cell,
        day,
        account,
        from,
        amount,
        note,
        income: kind == LineKind.income,
      ),
      // Spending taken back: a refund only of the same shop's purchase,
      // never of the latest unrelated one (D139); else income.
      LineKind.refund when named == LineKind.expense => switch (_refund(
        cell,
        day,
        account,
        from,
        amount,
        note,
        sameShop: true,
      )) {
        importNoOriginalWords when signs == SpendingSigns.signed => _eitherWay(
          cell,
          day,
          account,
          from,
          amount,
          note,
        ),
        importNoOriginalWords => _cashFlow(
          cell,
          day,
          account,
          from,
          amount,
          note,
          income: true,
        ),
        final made => made,
      },
      LineKind.refund => _refund(cell, day, account, from, amount, note),
      LineKind.transfer => _transfer(cell, day, account, from, amount, note),
      _ => _investment(cell, kind, day, account, from, amount, note),
    };
    if (entry is! Entry) return entry as String;
    final recurring = cell(ExchangeColumn.recurring);
    Entry linked(Entry e, {EntryMark? marked}) => e.withLinks(
      group: _groupNamed(cell(ExchangeColumn.group)),
      // A link to an item the book does not have is no link.
      recurring: !book.holdsRecurring(recurring) ? null : recurring,
      mark: marked ?? entryMarkOf(mark),
      dayTrade: dayTrade,
    );
    final made = linked(entry);
    // D147: the same line read as spending, for the person to choose;
    // marked so a later import of the line finds it in the book (review
    // 83, 2), whatever mark the file gives the line.
    final spent = _spentReading;
    final other = spent == null
        ? null
        : linked(spent, marked: EntryMark.readAsSpending);
    // Checked as one typed in would be, with the accounts this file adds;
    // the shares its trades take are checked together when it is added.
    final original = made.refundOf == null
        ? null
        : _byId[made.refundOf!] ?? book.entry(made.refundOf!);
    final failure = book.validate(
      made,
      holdings: false,
      opening: _accounts,
      refunding: original == null
          ? null
          : (original: original, left: _left(original)),
    );
    if (failure is MissingHomeAmount) return importMissingHomeWords;
    if (failure is RefundOtherCurrency || failure is RefundToOtherAccount) {
      return importRefundTargetWords(
        cell(ExchangeColumn.refundOf),
        book.explain(failure!),
      );
    }
    if (failure is RefundExceedsRemaining) return importNoOriginalWords;
    if (failure != null) return book.explain(failure);
    // The spending reading is checked as well, so what the book would
    // refuse of it (a split that does not add up, instalments) is said on
    // its line and not offered, rather than refusing the whole import
    // once it is chosen (review 80, 6).
    final otherFailure = other == null
        ? null
        : book.validate(other, holdings: false, opening: _accounts);
    // One entry of the book stands for one line of the file (review 4
    // F10): two lunches of 120 the same day, one kept, bring in the other.
    // The book's entries marked as booked from a positive 支出 are kept
    // apart for those lines to claim (review 97, R97-1): a purchase line
    // takes an unmarked one first, a line itself marked a marked one
    // first. A plain purchase line that falls back on a marked one only
    // holds it until a positive line of the file claims it, which then
    // gives the purchase line back as one to add (review 100, R100-1): the
    // positive lines have it first, whatever order the lines come in.
    final same = sameEntryKey(made);
    final held = sameEntriesIn(book.inMonth, made);
    final marked = _markedIn(made);
    final plain = (counts: _matched, held: held - marked);
    final flipped = (counts: _matchedMarked, held: marked);
    for (final (:counts, held: of)
        in made.mark == EntryMark.readAsSpending
            ? [flipped, plain]
            : [plain, flipped]) {
      final matched = counts[same] ?? 0;
      if (matched < of) {
        counts[same] = matched + 1;
        if (identical(counts, _matchedMarked) &&
            made.mark != EntryMark.readAsSpending) {
          (_heldBack[same] ??= []).add((line: _line, made: made, id: fileId));
        }
        return ImportLineWords.inBook;
      }
    }
    // A reversal of a purchase the book holds as this very line, with no
    // mark and no refund, may be that line booked as spending by a D147
    // build before the mark (R84-9): still read as the refund, ticked,
    // and asked about, never left silent. Only the purchase it refunds
    // is that line (review 88, R88-3).
    final twin =
        made.isRefund &&
            named == LineKind.expense &&
            signs == SpendingSigns.signed &&
            cell(ExchangeColumn.refundOf).isEmpty
        ? _heldUnmarked(
            made.refundOf!,
            day,
            account,
            amount,
            note,
            cell(ExchangeColumn.merchant),
          )
        : null;
    if (made.isRefund) {
      _refunded[made.refundOf!] = (_refunded[made.refundOf!] ?? 0) + amount;
      (_refundsRead[made.refundOf!] ??= []).add(made);
    }
    _found.add((_line, made));
    if (_spendingIndex case final index? when _isSpending(made)) {
      _place(index, made);
    }
    if (twin != null) _maybe[made.id] = twin;
    if (other != null) {
      _doubtful[made.id] = otherFailure == null
          ? (reason: importPositiveSpendingWords, other: other)
          : (
              reason: importSpendingRefusedWords(book.explain(otherFailure)),
              other: null,
            );
    }
    _byId[made.id] = made;
    if (fileId.isNotEmpty) _byFileId[fileId] = made;
    return null;
  }

  /// Whether the book holds the line of [day], [account], [amount] and
  /// [note] as the spending an earlier import booked it as (D147: marked
  /// [EntryMark.readAsSpending]), one not already matched to a line before
  /// it ([sameEntryKey]); it is then matched to this one. Only that mark
  /// says so: an unmarked purchase of the same key is one this line may
  /// take back (review 83, 2), and one the book holds a refund of is
  /// taken back already.
  bool _bookedAsSpending(
    DateTime day,
    String account,
    int amount,
    String note,
  ) {
    final key = sameEntryKey(
      Entry(
        id: '',
        date: day,
        type: EntryType.expense,
        amount: amount,
        account: account,
        note: note,
      ),
    );
    final held = [
      // Exception to as-of-today: a duplicate check looks at every entry
      // written.
      for (final e in book.inMonth(day.year, day.month))
        if (e.mark == EntryMark.readAsSpending &&
            sameEntryKey(e) == key &&
            book.refundsOf(e.id).isEmpty)
          e,
    ].length;
    final matched = _matchedMarked[key] ?? 0;
    if (matched < held) {
      _matchedMarked[key] = matched + 1;
      return true;
    }
    // Held by a plain purchase line before: this line has it, and that
    // line is one to add after all (review 100, R100-1).
    final back = _heldBack[key];
    if (back == null || back.isEmpty) return false;
    final (:line, :made, :id) = back.removeLast();
    _skipped--;
    _problems.remove(ImportLineWords.skipped(line, ImportLineWords.inBook));
    _found.add((line, made));
    if (_spendingIndex case final index? when _isSpending(made)) {
      _place(index, made);
    }
    _byId[made.id] = made;
    if (id.isNotEmpty) _byFileId[id] = made;
    return true;
  }

  /// How many entries of [entry]'s month are the same as it
  /// ([sameEntryKey]) and marked as booked from a positive 支出.
  int _markedIn(Entry entry) {
    final key = sameEntryKey(entry);
    // Exception to as-of-today: a duplicate check looks at every entry
    // written.
    return book
        .inMonth(entry.date.year, entry.date.month)
        .where((e) => e.mark == EntryMark.readAsSpending)
        .where((e) => sameEntryKey(e) == key)
        .length;
  }

  /// The purchase [id] a refund read takes back, when the book holds it
  /// as the line of [day], [account], [amount], [note] and [shop] would
  /// have been booked as spending ([sameEntryKey], the shop too), with no
  /// mark and nothing given back of it in the book or by a line before
  /// (R84-9, review 88, R88-3); else null.
  Entry? _heldUnmarked(
    String id,
    DateTime day,
    String account,
    int amount,
    String note,
    String shop,
  ) {
    final held = book.entry(id);
    if (held == null ||
        held.mark != null ||
        held.merchant != shop ||
        book.refundsOf(id).isNotEmpty ||
        (_refunded[id] ?? 0) != 0) {
      return null;
    }
    final line = Entry(
      id: '',
      date: day,
      type: EntryType.expense,
      amount: amount,
      account: account,
      note: note,
    );
    return sameEntryKey(held) == sameEntryKey(line) ? held : null;
  }

  /// Whether [twin] may still be a line booked as spending, the whole
  /// file read: not when the file's own purchase lines were matched to
  /// every entry of the book the same as it (review 88, R88-2), as then
  /// the file holds that purchase and the line is its refund.
  bool _stillMaybe(Entry twin) =>
      (_matched[sameEntryKey(twin)] ?? 0) <
      sameEntriesIn(book.inMonth, twin) - _markedIn(twin);

  /// The line being read as spending, beside its reading as income, when
  /// the person decides which (D147); null for any other line.
  Entry? _spentReading;

  /// A positive 支出 of a signed file that no purchase of the same shop
  /// takes back (D147): read as income, and as spending into
  /// [_spentReading]. Spending first, so a category it names is made a
  /// spending one, as a 支出 line means; the income reading then counts
  /// as 其他收入.
  Object _eitherWay(
    ImportCell cell,
    DateTime day,
    String account,
    Account from,
    int amount,
    String note,
  ) {
    final spent = _cashFlow(
      cell,
      day,
      account,
      from,
      amount,
      note,
      income: false,
    );
    _spentReading = spent is Entry ? spent : null;
    return _cashFlow(cell, day, account, from, amount, note, income: true);
  }

  Object _cashFlow(
    ImportCell cell,
    DateTime day,
    String account,
    Account from,
    int amount,
    String note, {
    required bool income,
  }) {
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
        category = _categoryNamed(name, income: income);
      // Parts that do not add up to the amount are the ledger's to
      // refuse, as a split typed in.
      case SplitCategory(parts: final written):
        parts = [
          for (final (name, part) in written)
            (_categoryNamed(name, income: false), part),
        ];
        category = parts.first.$1;
    }
    final (home, homeProblem) = readCellAmount(book, cell, ExchangeColumn.home);
    if (homeProblem != null) return homeProblem;
    final card = from.kind == AccountKind.card;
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
      installments: card && !income
          ? ExchangeColumn.installments.cell.read(
                  cell(ExchangeColumn.installments),
                ) ??
                0
          : 0,
      home: from.foreign ? home ?? _atRateOf(amount, from.currency, day) : null,
    );
  }

  /// A refund of the spending its 退款對象 names, when the book or the
  /// file has it with that much left to give back; else of the latest
  /// spending on [account] up to [day] with that much left, the same
  /// shop's first; only the same shop's when [sameShop], for spending
  /// taken back with no 退款對象 (D139). On a foreign account its worth at home is the 台幣金額
  /// written, when it is within what of the purchase's worth is left,
  /// else its share of the purchase's worth (D62), else the amount at
  /// the rate of its day (D58).
  Object _refund(
    ImportCell cell,
    DateTime day,
    String account,
    Account from,
    int amount,
    String note, {
    bool sameShop = false,
  }) {
    bool spending(Entry e) => _isSpending(e) && !e.date.isAfter(day);
    final shop = cell(ExchangeColumn.merchant);
    final named = cell(ExchangeColumn.refundOf);
    final Entry? linked = named.isEmpty
        ? null
        : _byFileId[named] ?? book.entry(named);
    // A 退款對象 written and not found is left out, said why, never taken
    // back from the latest purchase instead (review 100, R100-3).
    if (named.isNotEmpty && linked == null) {
      return importRefundTargetMissingWords(
        named,
        trashed: book.inTrash(named),
      );
    }
    final Entry original;
    if (linked != null) {
      // What is left of it to give back is weighed by the write rules,
      // once they know it goes back to an account that can take it.
      if (!spending(linked)) return importNoOriginalWords;
      original = linked;
    } else {
      // Only the same shop's, and no shop named: none to take back.
      if (sameShop && shop.isEmpty) return importNoOriginalWords;
      final index = _spendingIndex ??= _indexSpending();
      Entry? latestOf(String? at) =>
          _latestRefundable(index[(account, at)], day, amount);
      // A positive 支出 of a signed file takes back its exact twin first,
      // the one the R84-9 question is about, whatever was written before
      // it that day (review 94, R94-1).
      final twin = sameShop && signs == SpendingSigns.signed
          ? _twinOf(index[(account, shop)]?[day], day, account, amount, note)
          : null;
      final found =
          twin ??
          (shop.isEmpty ? null : latestOf(shop)) ??
          (sameShop ? null : latestOf(null));
      if (found == null) return importNoOriginalWords;
      original = found;
    }
    // As the composer writes it: the purchase's split and tags (D65).
    final earlier = [
      ...book.refundsOf(original.id),
      ...?_refundsRead[original.id],
    ];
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
        return refundHomeWords(left);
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

  /// Of [spent], one day's spending at a shop, the book's purchase the
  /// line of [day], [account], [amount] and [note] would have been booked
  /// as ([sameEntryKey]), with no mark and nothing given back of it yet:
  /// the first written; null when none.
  Entry? _twinOf(
    List<Entry>? spent,
    DateTime day,
    String account,
    int amount,
    String note,
  ) {
    if (spent == null) return null;
    final key = sameEntryKey(
      Entry(
        id: '',
        date: day,
        type: EntryType.expense,
        amount: amount,
        account: account,
        note: note,
      ),
    );
    for (final e in spent) {
      if (e.mark == null &&
          sameEntryKey(e) == key &&
          book.entry(e.id) != null &&
          book.refundsOf(e.id).isEmpty &&
          (_refunded[e.id] ?? 0) == 0) {
        return e;
      }
    }
    return null;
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

  /// Spending a refund may take back.
  static bool _isSpending(Entry e) =>
      e.type == EntryType.expense && !e.isRefund;

  /// The latest of [spent] up to [day] with [amount] left to give back;
  /// of one day's, the first written, the book's before this file's.
  /// Each day's in turn, the latest first, stopping at the first found.
  Entry? _latestRefundable(_ByDay? spent, DateTime day, int amount) {
    if (spent == null) return null;
    for (
      var at = spent.containsKey(day) ? day : spent.lastKeyBefore(day);
      at != null;
      at = spent.lastKeyBefore(at)
    ) {
      for (final e in spent[at]!) {
        if (_left(e) >= amount) return e;
      }
    }
    return null;
  }

  /// [_spendingIndex], made: the book's spending and this file's so far,
  /// by day, the order written kept within a day.
  Map<(String, String?), _ByDay> _indexSpending() {
    final index = <(String, String?), _ByDay>{};
    // Exception to as-of-today: a refund may take back spending of any
    // day written.
    for (final e in book.entries.followedBy([for (final (_, f) in _found) f])) {
      if (_isSpending(e)) _place(index, e);
    }
    return index;
  }

  /// [spending] put in [index] under its account and its shop, after the
  /// spending of its day already there.
  static void _place(Map<(String, String?), _ByDay> index, Entry spending) {
    for (final key in [
      (spending.account, null),
      (spending.account, spending.merchant),
    ]) {
      ((index[key] ??= _ByDay())[spending.date] ??= []).add(spending);
    }
  }

  int _left(Entry e) {
    final inBook = book.entry(e.id) == null ? e.amount : book.refundable(e);
    return inBook - (_refunded[e.id] ?? 0);
  }

  Object _transfer(
    ImportCell cell,
    DateTime day,
    String account,
    Account from,
    int amount,
    String note,
  ) {
    final into = cell(ExchangeColumn.into);
    if (into.isEmpty) return ImportLineWords.transferInto;
    final arrived = AmountCell.codeOf(cell(ExchangeColumn.received));
    final to = _accountNamed(into, currency: arrived);
    if (_currencyRefused(to, arrived) case final why?) return why;
    final target = _account(to);
    if (from.kind == AccountKind.card) return ImportLineWords.cardTransfer;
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
    if (target.kind == AccountKind.card && fee > 0) {
      return ImportLineWords.cardPaymentFee;
    }
    if (fee > 0 && from.foreign) return ImportLineWords.foreignFee;
    // Into a loan, interest, as the composer books it (review 62, 7).
    final interest = fee > 0 && target.kind == AccountKind.loan
        ? loanInterestAmong(
            book.categoryNamed,
            // Exception to as-of-today: the latest interest of any day. By
            // day, the order written breaking a tie: the latest dated, not
            // the latest written (review 91, R91-7).
            _withFees ??= _byDay([
              for (final e in book.entries)
                if (e.feeAs != null) e,
            ]),
            _categories,
            loan: target.id,
            today: book.today,
          )
        : null;
    return TransferDrafts.between(
      id: _id,
      date: day,
      amount: amount,
      from: account,
      note: note,
      to: to,
      fee: fee,
      feeAs: interest,
      received: received,
    );
  }

  Object _investment(
    ImportCell cell,
    LineKind kind,
    DateTime day,
    String account,
    Account from,
    int amount,
    String note,
  ) {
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
    return Entry(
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
    );
  }

  /// What was read, oldest first, less trades that sell or take away more
  /// shares than are held by then: null after each step of the work, so
  /// a long file can be read a slice at a time, then the import, last.
  Iterable<Import?> result() sync* {
    // By day, then in the order read: each day's places gathered a step
    // at a time, then only the days sorted.
    final byDay = <int, List<int>>{};
    for (final (i, (_, e)) in _found.indexed) {
      (byDay[e.date.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay] ??=
              [])
          .add(i);
      yield null;
    }
    final days = byDay.keys.toList()..sort();
    yield null;
    final kept = <Entry>[];
    final keptLines = <int>[];
    // Each trade checked after the book and those read before it.
    final trades = book.tradeRun();
    final used = <String>{};
    final cats = <String>{};
    for (final i in days.expand((day) => byDay[day]!)) {
      final (line, e) = _found[i];
      yield null;
      if (e.isInvestment) {
        // Only a sale or a reduction can leave a stock short of shares.
        final takes = e.type == EntryType.sell || e.isReduction;
        if (takes && !trades.holds(e)) {
          skip(line, ImportLineWords.short(e.holding));
          continue;
        }
        trades.add(e);
      }
      kept.add(e);
      keptLines.add(line);
      used.add(e.account);
      if (e.to case final to?) used.add(to);
      cats.add(e.category);
      if (e.feeAs case final feeAs?) cats.add(feeAs);
      for (final (name, _) in e.parts) {
        cats.add(name);
      }
      // The other reading's categories, for a tick to find (D147).
      if (_doubtful[e.id]?.other case final other?) {
        cats.add(other.category);
        for (final (name, _) in other.parts) {
          cats.add(name);
        }
      }
    }
    // Asked about once the whole file is read (review 88, R88-2).
    final held = {
      for (final e in kept)
        if (_maybe[e.id] case final twin? when _stillMaybe(twin)) e.id: twin,
    };
    yield Import(
      kept,
      _skipped,
      accounts: [
        for (final a in _accounts)
          if (used.contains(a.id)) a,
      ],
      categories: [
        for (final c in _categories)
          if (cats.contains(c.name)) c,
      ],
      problems: _problems,
      estimated: {for (final e in kept) e.id: ?_estimated[e.id]},
      signs: signs,
      doubtful: {
        for (final e in kept) e.id: ?_doubtful[e.id],
        for (final e in kept)
          if (held[e.id] case final twin?)
            e.id: (reason: importMaybeBookedWords(twin), other: null),
      },
      held: held,
      lines: keptLines,
    );
  }
}

/// Spending by its day, the days in order: one list of [ImportReader]'s
/// index of what a refund may take back.
typedef _ByDay = SplayTreeMap<DateTime, List<Entry>>;
