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
  ImportReader(
    this.book,
    this.fallback, {
    this.signs = SpendingSigns.none,
    this.reading,
    this.mostlyNegative = false,
    this.chosen = const {},
  }) : _named = _byName(book.accounts),
       _categoryByName = {
         for (final c in book.categories.reversed) plainText(c.name): c,
       };

  final ImportBook book;
  final String fallback;

  /// How the file writes its 支出 amounts, found from all its lines
  /// before the first is read (D139).
  final SpendingSigns signs;

  /// What a positive amount is, for a file with no 類型 column (D155):
  /// as spending, every line is read as a 支出 of a plain file.
  final UntypedReading? reading;

  /// Whether the lines with no 類型 are mostly negative, counted as D139
  /// counts a signed file (review 110, R110-6).
  final bool mostlyNegative;

  /// The account the person chose for each name of the file that is more
  /// than one of the book's (COR-01), by id.
  final Map<AccountKey, String> chosen;

  /// Every account of the book and of this file, by name: two may share
  /// one, such as a NT$ and a US$ account both called 國泰 (COR-01).
  final Map<String, List<Account>> _named;

  /// The accounts the file's own ids ([ExchangeColumn.accountId]) were
  /// found to be, or made for, by that id.
  final _byFileAccount = <String, String>{};

  /// The names of the file that are more than one account, still to be
  /// chosen among, with how many lines name each, in the order found.
  final _asking = <AccountKey, (List<Account>, int)>{};

  /// How many lines were read: all held while [_asking] waits.
  var _readCount = 0;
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
  /// no mark and no line of the file for it (R84-9), by entry id: that
  /// purchase, asked about.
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

  /// The lines read, their entries still to make: matched to the book
  /// once the whole file is read ([result]).
  final _lines = <_Line>[];

  /// The 編號 written in the file so far.
  final _written = <String>{};

  /// The book's entries a line of the file is (review 105): each is one
  /// line's at most.
  final _claimed = <String>{};

  /// Those of [_claimed] that are the spending a positive 支出 was booked
  /// as: never what a refund without a 退款對象 takes back.
  final _claimedAsSpending = <String>{};

  /// The group each 群組 written in the file is kept under in the book.
  final _groupOf = <String, String>{};

  /// Why each line left out was, by its line.
  final _problems = <(int, String)>[];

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
    _problems.add((line, ImportLineWords.skipped(line, why)));
  }

  Account _account(String id) {
    for (final a in _accounts) {
      if (a.id == id) return a;
    }
    return book.account(id);
  }

  static Map<String, List<Account>> _byName(List<Account> accounts) {
    final named = <String, List<Account>>{};
    for (final a in accounts) {
      (named[plainText(a.name)] ??= []).add(a);
    }
    return named;
  }

  /// The account a line names by [name], its amount in [currency] (null
  /// when it names none), and by the id the file gives it ([fileId], of
  /// the app's own export: COR-01). Found, in order:
  ///
  /// 1. by [fileId], when the book has an account of that id and name;
  /// 2. by [name] and currency: an amount naming none is in NT\$ in the
  ///    app's own file, so of [fileId]'s file only NT\$ accounts are
  ///    taken; of a file of names alone, a name of one account is it
  ///    whatever its currency (the amount then in its own), and of more,
  ///    the NT\$ ones;
  /// 3. when that leaves more than one, the one the person [chosen];
  ///    else none, null, the name asked about ([Import.asking]).
  ///
  /// None found, an account is added: one for each [fileId], or one for
  /// a name alone.
  String? _accountNamed(String name, {String? currency, String fileId = ''}) {
    if (name.isEmpty) return fallback;
    if (fileId.isNotEmpty) {
      if (_byFileAccount[fileId] case final id?) return id;
      if (book.holdsAccount(fileId) &&
          plainText(book.account(fileId).name) == name) {
        return _byFileAccount[fileId] = fileId;
      }
    }
    final all = _named[name] ?? const <Account>[];
    final List<Account> among;
    if (fileId.isNotEmpty) {
      among = [
        for (final a in all)
          if (a.currency == (currency ?? homeCode)) a,
      ];
      if (among.isEmpty) return _byFileAccount[fileId] = _made(name, currency);
    } else {
      if (all.isEmpty) return _made(name, currency);
      if (all.length == 1) return all.single.id;
      final same = [
        for (final a in all)
          if (a.currency == (currency ?? homeCode)) a,
      ];
      // Of another currency than the line's: refused, said why.
      if (same.isEmpty && currency != null) return all.first.id;
      among = same.isEmpty ? all : same;
    }
    final String found;
    if (among.length == 1) {
      found = among.single.id;
    } else {
      final key = (name: name, currency: currency);
      final picked = chosen[key];
      if (picked == null || !among.any((a) => a.id == picked)) {
        final (_, lines) = _asking[key] ?? (among, 0);
        _asking[key] = (among, lines + 1);
        return null;
      }
      found = picked;
    }
    if (fileId.isNotEmpty) _byFileAccount[fileId] = found;
    return found;
  }

  /// The receiving account of a transfer line, found as [_accountNamed]
  /// finds its account, by the currency of what it received.
  String? _into(ImportCell cell) => _accountNamed(
    cell(ExchangeColumn.into),
    currency: AmountCell.codeOf(cell(ExchangeColumn.received)),
    fileId: cell(ExchangeColumn.intoId),
  );

  /// An account named [name] added: kept in [currency], the one the
  /// line's amount names (IMP-02), else in NT\$. A card or a loan is kept
  /// in NT\$ only, so one named in another currency is made a bank
  /// account.
  String _made(String name, String? currency) {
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
    (_named[name] ??= []).add(made);
    return made.id;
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
    if (!_written.add(written)) {
      return (null, importRepeatedIdWords(written));
    }
    // Rule 1 of the matching: a 編號 the book holds is that entry, which
    // no other line can then be (review 105, R105-2).
    if (book.entry(written) case final held?) {
      _claim(held, asSpending: held.mark == EntryMark.readAsSpending);
      _byFileId[written] = held;
      return (null, ImportLineWords.inBook);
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
    _readCount++;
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
    final bool blank;
    switch (ExchangeColumn.kind.cell.read(cell(ExchangeColumn.kind))) {
      case KindUnknown(:final words):
        return ImportLineWords.unknownKind(words);
      case KindNamed(:final kind):
        // A line with no 類型, the column missing or its cell blank, read
        // as the person said (D155; review 110, R110-1): as spending, a
        // 支出 of a plain file, whatever the signs of the typed lines.
        blank = kind == null;
        named =
            kind ??
            (reading == UntypedReading.spending ? LineKind.expense : null);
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
      fileId: cell(ExchangeColumn.accountId),
    );
    // A name of more than one account: held until the person says which
    // (COR-01).
    if (account == null) return null;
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
      signed: signs == SpendingSigns.signed && !blank,
    );
    final stock = kind == LineKind.stock || kind == LineKind.split;
    if (kind == null || !stock && (value ?? 0) == 0) return importAmountWords;
    final amount = (value ?? 0).abs();
    // A transfer into a name of more than one account: held as well.
    if (kind == LineKind.transfer &&
        cell(ExchangeColumn.into).isNotEmpty &&
        _into(cell) == null) {
      return null;
    }
    final note = cell(ExchangeColumn.note);
    // The entry is made, and matched to the book, once the whole file is
    // read ([result]): one pass of rules, whatever order the lines come
    // in (review 105).
    _lines.add((
      line: line,
      cell: cell,
      day: day,
      account: account,
      from: from,
      amount: amount,
      note: note,
      kind: kind,
      named: named,
      mark: mark,
      dayTrade: dayTrade,
      fileId: fileId,
      id: id,
      blank: blank,
    ));
    return null;
  }

  /// Rule 2 for [l], a positive 支出 of a signed file or a line marked
  /// 改記支出: the book's spending booked from such a line (D148, marked
  /// [EntryMark.readAsSpending]), the same as it ([sameEntryKey]), not
  /// given back and not yet another line's, is this one: claimed, and the
  /// line left out as in the book (review 80, 1). Whether one was.
  bool _claimBookedAsSpending(_Line l) {
    final key = _spendingKey(l);
    // Exception to as-of-today: a duplicate check looks at every entry
    // written.
    for (final e in book.inMonth(l.day.year, l.day.month).reversed) {
      if (e.mark == EntryMark.readAsSpending &&
          !_claimed.contains(e.id) &&
          sameEntryKey(e) == key &&
          book.refundsOf(e.id).isEmpty) {
        _claim(e, asSpending: true);
        if (l.fileId.isNotEmpty) _byFileId[l.fileId] = e;
        return true;
      }
    }
    return false;
  }

  /// [l] as the spending it would be booked as: what [sameEntryKey] finds
  /// it by in the book.
  static Object _spendingKey(_Line l) => sameEntryKey(
    Entry(
      id: '',
      date: l.day,
      type: EntryType.expense,
      amount: l.amount,
      account: l.account,
      note: l.note,
    ),
  );

  /// Whether [l] is the spending a positive 支出 was booked as: one of a
  /// signed file, or a line marked 改記支出 (the app's own export).
  bool _readsAsSpending(_Line l) =>
      l.kind == LineKind.refund &&
          l.named == LineKind.expense &&
          signs == SpendingSigns.signed &&
          !l.blank ||
      l.kind == LineKind.expense && l.mark == LineMark.readAsSpending;

  /// Notes [e] of the book as a line of this file: no other line is it,
  /// and, when [asSpending], no refund without a 退款對象 takes it back.
  void _claim(Entry e, {required bool asSpending}) {
    _claimed.add(e.id);
    if (asSpending) _claimedAsSpending.add(e.id);
  }

  /// Makes the entry of [l] and matches it to the book: why it is left
  /// out, or null.
  String? _build(_Line l) {
    _line = l.line;
    _id = l.id;
    _askedTwin = null;
    _signedNow = signs == SpendingSigns.signed && !l.blank;
    final ImportCell cell = l.cell;
    final day = l.day;
    final account = l.account;
    final from = l.from;
    final amount = l.amount;
    final note = l.note;
    final kind = l.kind;
    final named = l.named;
    final mark = l.mark;
    final dayTrade = l.dayTrade;
    final fileId = l.fileId;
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
        importNoOriginalWords when _signedNow => _eitherWay(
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
    // Rule 2 of the matching: one entry of the book stands for one line
    // of the file (review 4 F10): two lunches of 120 the same day, one
    // kept, bring in the other. A line booked as spending from a positive
    // 支出 takes such an entry first, any other line only one not so
    // marked, never one another line has (review 105, R105-1, R105-2).
    if (_heldAs(made) case final held?) {
      _claim(held, asSpending: false);
      if (fileId.isNotEmpty) _byFileId[fileId] = held;
      return ImportLineWords.inBook;
    }
    // A reversal of a purchase the book holds as this very line, with no
    // mark, no refund and no line of the file for it, may be that line
    // booked as spending by a D147 build before the mark (R84-9): still
    // read as the refund, ticked, and asked about, never left silent.
    final twin = _askedTwin;
    if (made.isRefund) {
      _refunded[made.refundOf!] = (_refunded[made.refundOf!] ?? 0) + amount;
      (_refundsRead[made.refundOf!] ??= []).add(made);
    }
    _found.add((_line, made));
    if (_spendingIndex case final index? when _isSpending(made)) {
      _place(index, made);
    }
    if (twin != null) _maybe[made.id] = twin;
    // A line with no 類型 is looked for in the book the other way round
    // once every line is built ([_otherWay]).
    if (l.blank) _untyped[l.id] = (made, cell(ExchangeColumn.merchant));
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

  /// The entry of the book [made] is, not yet another line's: one marked
  /// 改記支出 first for a line so marked, else one not so marked.
  Entry? _heldAs(Entry made) {
    final key = sameEntryKey(made);
    Entry? held({required bool marked}) {
      // Exception to as-of-today: a duplicate check looks at every entry
      // written.
      for (final e in book.inMonth(made.date.year, made.date.month).reversed) {
        if ((e.mark == EntryMark.readAsSpending) == marked &&
            !_claimed.contains(e.id) &&
            sameEntryKey(e) == key) {
          return e;
        }
      }
      return null;
    }

    return made.mark == EntryMark.readAsSpending
        ? held(marked: true) ?? held(marked: false)
        : held(marked: false);
  }

  /// Whether the line being made is a 支出 of a signed file (D139): not
  /// one with no 類型, read as the person said (review 110, R110-1).
  var _signedNow = false;

  /// The entries made of the lines with no 類型, with the shop each line
  /// names, by the id each takes: looked for in the book the other way
  /// round once every line is built ([_otherWay]).
  final _untyped = <String, (Entry, String)>{};

  /// Each line with no 類型 the book holds the other way round: likely
  /// the file read before with the other answer (D155). Asked, unticked,
  /// not booked twice in silence (review 110, R110-2).
  ///
  /// Looked for once every line is built (review 113, R113-2), so no
  /// book entry a line of the file is counts, whatever order the lines
  /// come in; the lines in the file's order, each book entry the reason
  /// for one line at most (R113-5).
  Iterable<Import?> _otherWay() sync* {
    final taken = <String>{};
    for (final l in _lines) {
      final (made, shop) = _untyped[l.id] ?? (null, '');
      if (made == null) continue;
      yield null;
      if (_heldTheOtherWay(made, shop, taken) case final held?) {
        taken.add(held.id);
        _doubtful[made.id] = (reason: importOtherWayInBookWords, other: null);
      }
    }
  }

  /// The book's entry that is [made] the other way round, not a line of
  /// the file and not in [taken]: spending for income (a refund
  /// included), income for spending, the same day, amount, account and
  /// note, and the same [shop] ([_shopOf]). Never the purchase [made]
  /// takes back: a refund of the book's purchase is that reading (D139),
  /// not the file read before.
  Entry? _heldTheOtherWay(Entry made, String shop, Set<String> taken) {
    final flipped = switch (made.type) {
      EntryType.income => EntryType.expense,
      EntryType.expense => EntryType.income,
      _ => null,
    };
    if (flipped == null) return null;
    final key = sameEntryKey(
      Entry(
        id: '',
        date: made.date,
        type: flipped,
        amount: made.amount,
        account: made.account,
        note: made.note,
      ),
    );
    // Exception to as-of-today: a duplicate check looks at every entry
    // written.
    for (final e in book.inMonth(made.date.year, made.date.month)) {
      if (!_claimed.contains(e.id) &&
          !taken.contains(e.id) &&
          e.id != made.refundOf &&
          sameEntryKey(e) == key &&
          _shopOf(e) == shop) {
        return e;
      }
    }
    return null;
  }

  /// The shop of the book's [e] as a line of a file names it: its own, or
  /// a refund's, which keeps none, its purchase's.
  String _shopOf(Entry e) => switch (e.refundOf) {
    final of? when e.merchant.isEmpty => book.entry(of)?.merchant ?? '',
    _ => e.merchant,
  };

  /// The exact twin the refund being made takes back, asked about (R84-9):
  /// set by [_refund], read by [_build].
  Entry? _askedTwin;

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
      // Rule 3 of the matching. A positive 支出 of a signed file takes
      // back its exact twin first (review 94, R94-1): one no line of the
      // file is, asked about (R84-9); else one a purchase line of the file
      // is, its refund then plain (review 88, R88-2). Else the latest of
      // the shop (D139, D150), never the spending a positive 支出 was
      // booked as (review 105, R105-1).
      final twins = sameShop && _signedNow
          ? _twinsOf(index[(account, shop)]?[day], day, account, amount, note)
          : const <Entry>[];
      final unclaimed = twins.where((e) => !_claimed.contains(e.id));
      if (unclaimed.isNotEmpty) _askedTwin = unclaimed.first;
      final found =
          _askedTwin ??
          twins.firstOrNull ??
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

  /// Of [spent], one day's spending at a shop, the book's purchases the
  /// line of [day], [account], [amount] and [note] would have been booked
  /// as ([sameEntryKey]), with no mark and nothing given back of them
  /// yet, in the order written.
  List<Entry> _twinsOf(
    List<Entry>? spent,
    DateTime day,
    String account,
    int amount,
    String note,
  ) {
    if (spent == null) return const [];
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
    return [
      for (final e in spent)
        if (e.mark == null &&
            sameEntryKey(e) == key &&
            book.entry(e.id) != null &&
            book.refundsOf(e.id).isEmpty &&
            (_refunded[e.id] ?? 0) == 0)
          e,
    ];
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
        // Never the spending a positive 支出 was booked as (review 105,
        // R105-1): that line's, not a purchase to take back.
        if (e.mark == EntryMark.readAsSpending ||
            _claimedAsSpending.contains(e.id)) {
          continue;
        }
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
    if (cell(ExchangeColumn.into).isEmpty) return ImportLineWords.transferInto;
    final arrived = AmountCell.codeOf(cell(ExchangeColumn.received));
    // Found when the line was read ([read]): nothing is made of a file
    // while a name of it is asked about.
    final to = _into(cell)!;
    if (_currencyRefused(to, arrived) case final why?) return why;
    final target = _account(to);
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
    // A card's transfer out, a fee on a card's payment or on a foreign
    // transfer: refused by the book's rules when the line is checked as
    // typed in, in their words (review 101, R101-3).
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
    // A name of more than one account, the person not having said which:
    // nothing read, nor guessed at, until then (COR-01), as a file of no
    // 類型 waits (D155).
    if (_asking.isNotEmpty) {
      yield Import(
        const [],
        0,
        asking: [
          for (final MapEntry(:key, value: (among, lines)) in _asking.entries)
            (key: key, among: among, lines: lines),
        ],
        waiting: _readCount,
      );
      return;
    }
    // The matching, the whole file read (review 105), a step a line:
    // rule 1, a 編號 the book holds, was applied as each line was read.
    // Rule 2: the lines booked as spending from a positive 支出 claim the
    // spending so booked first, whatever order the lines come in.
    final left = <_Line>[];
    for (final l in _lines) {
      yield null;
      if (_readsAsSpending(l) && _claimBookedAsSpending(l)) {
        skip(l.line, ImportLineWords.inBook);
      } else {
        left.add(l);
      }
    }
    // Then every line but a refund, matched to the book or made, so every
    // purchase of the file is known (_byFileId, the claims) before any
    // refund is matched to what it takes back (rule 3).
    for (final refunds in [false, true]) {
      for (final l in left) {
        if ((l.kind == LineKind.refund) != refunds) continue;
        yield null;
        if (_build(l) case final why?) skip(l.line, why);
      }
    }
    yield* _otherWay();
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
    // Each day's in the file's order, whatever order the lines were made
    // in (review 105, R105-5): a day's places sorted by line, a day at a
    // time.
    for (final day in days) {
      byDay[day]!.sort((a, b) => _found[a].$1.compareTo(_found[b].$1));
      yield null;
    }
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
    // Asked about (R84-9): a refund of an exact twin no line of the file
    // is (review 88, R88-2).
    final held = {for (final e in kept) e.id: ?_maybe[e.id]};
    // Each line's note in the file's order.
    final problems = [..._problems.indexed]
      ..sort((a, b) {
        final byLine = a.$2.$1.compareTo(b.$2.$1);
        return byLine != 0 ? byLine : a.$1.compareTo(b.$1);
      });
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
      problems: [for (final (_, (_, why)) in problems) why],
      estimated: {for (final e in kept) e.id: ?_estimated[e.id]},
      signs: signs,
      untyped: reading != null,
      reading: reading,
      untypedMostlyNegative: reading != null && mostlyNegative,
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

/// A line of the file read, its entry still to make: what [ImportReader]
/// matches to the book once the whole file is read.
typedef _Line = ({
  int line,
  ImportCell cell,
  DateTime day,
  String account,
  Account from,
  int amount,
  String note,
  LineKind kind,
  LineKind? named,
  LineMark? mark,
  bool dayTrade,
  String fileId,
  String id,
  bool blank,
});
