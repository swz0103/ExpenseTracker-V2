import 'package:domain/data_exchange.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart';

import '../model/import_book.dart';
import '../model/words.dart';
import 'book_matches.dart';
import 'exchange_cells.dart';
import 'file_categories.dart';
import 'file_refunds.dart';
import 'import.dart';
import 'import_account_notes.dart' show keepableFileId;
import 'import_accounts.dart';
import 'import_lines.dart';
import 'line_entries.dart';

/// Reads a file's lines into an [Import]: each line's account and amount
/// as it comes ([read]), its entry once the whole file is read ([result]),
/// made by [LineEntries] and matched to the book by [BookMatches].
final class ImportReader {
  ImportReader(
    this.book,
    this.fallback, {
    this.signs = SpendingSigns.none,
    this.negativeSpending = false,
    this.reading,
    this.mostlyNegative = false,
    this.fewSigned = false,
    ImportAccounts? accounts,
  }) : accounts = accounts ?? ImportAccounts(book, fallback);

  final ImportBook book;
  final String fallback;

  /// How the file writes its 支出 amounts, found from all its lines
  /// before the first is read.
  final SpendingSigns signs;

  /// Whether some 支出 of the file is below zero ([Import.negativeSpending]).
  final bool negativeSpending;

  /// What a positive amount is, for a file with no 類型 column:
  /// as spending, every line is read as a 支出 of a plain file.
  final UntypedReading? reading;

  /// Whether the lines with no 類型 are mostly negative, counted as
  /// counts a signed file.
  final bool mostlyNegative;

  /// Whether most of the file's 支出 lines are negative but too few to
  /// read it as [SpendingSigns.signed] ([signedSpendingAtLeast]), the
  /// way not chosen by the person: a negative 支出 read as income is
  /// then asked about, unticked, not booked as income in silence.
  final bool fewSigned;

  /// The accounts the file's lines name, found or added.
  final ImportAccounts accounts;

  /// How many lines were read: all held while a question waits.
  var _readCount = 0;

  /// The categories the file's lines name, found or added.
  late final _categories = FileCategories(book);

  /// The book's entries the file's lines are.
  late final _matches = BookMatches(book);

  /// The refunds of the file, and what each takes back.
  late final _refunds = FileRefunds(book, _matches);

  /// Makes the entry a line says.
  late final _entries = LineEntries(
    book,
    accounts,
    _categories,
    _matches,
    _refunds,
    signs: signs,
  );

  /// The lines read, with the line each came from.
  final _found = <(int, Entry)>[];

  /// The lines the person decides on, by entry id.
  final _doubtful = <String, DoubtfulLine>{};

  /// The refunds read of a purchase the book holds as this very line with
  /// no mark and no line of the file for it, by entry id: that
  /// purchase, asked about.
  final _maybe = <String, Entry>{};

  /// The entries read by the id each takes, for the spending a refund
  /// read names to be found, the book not having it yet.
  final _byId = <String, Entry>{};

  /// The lines read, their entries still to make: matched to the book
  /// once the whole file is read ([result]).
  final _lines = <ReadLine>[];

  /// The 編號 written in the file so far.
  final _written = <String>{};

  /// The group each 群組 written in the file is kept under in the book.
  final _groupOf = <String, String>{};

  /// Why each line left out was, by its line.
  final _problems = <(int, String)>[];

  var _skipped = 0;

  void skip(int line, String why) {
    _skipped++;
    _problems.add((line, ImportLineWords.skipped(line, why)));
  }

  /// The account of the line of [cell], of the kind [named], its amount in
  /// [currency]. Null for a name of more than one account: the line is held
  /// until the person says which; a transfer's receiving account
  /// asked about at once too, all asked in one go.
  String? _accountOf(LineCell cell, LineKind? named, String? currency) {
    final account = accounts.find(
      cell(ExchangeColumn.account),
      currency: currency,
      fileId: cell(ExchangeColumn.accountId),
    );
    if (account == null &&
        named == LineKind.transfer &&
        cell(ExchangeColumn.into).isNotEmpty) {
      _into(cell);
    }
    return account;
  }

  /// The receiving account of a transfer line, found as its account is
  /// ([ImportAccounts.find]), by the currency of what it received.
  String? _into(LineCell cell) => accounts.find(
    cell(ExchangeColumn.into),
    currency: AmountCell.codeOf(cell(ExchangeColumn.received)),
    fileId: cell(ExchangeColumn.intoId),
    into: true,
  );

  /// The id the entry of a line takes: the 編號 [written], unless the
  /// trash holds an entry of it or it is not of an id's shape
  /// ([keepableFileId]); a new one when none is written. Null,
  /// with why, when the line cannot be kept for it.
  (String?, String?) _idOf(String written) {
    if (written.isEmpty) return (book.newId(), null);
    if (!_written.add(written)) {
      return (null, importRepeatedIdWords(written));
    }
    // Rule 1 of the matching: a 編號 the book holds is that entry, which
    // no other line can then be.
    if (book.entry(written) case final held?) {
      _matches.claim(held, asSpending: held.mark == EntryMark.readAsSpending);
      _refunds.byFileId[written] = held;
      return (null, ImportLineWords.inBook);
    }
    // One the book could not have made, or one in 最近刪除, is given a
    // new id; the line is still found by what it wrote, as a 退款對象.
    return (
      book.inTrash(written) || !keepableFileId(written)
          ? book.newId()
          : written,
      null,
    );
  }

  /// The group the entries of the 群組 [written] are kept under: the one
  /// written while neither the book nor its trash has an entry of it, so
  /// an entry read never joins a group of the book; a new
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
  String? read(LineCell cell, {required int line}) {
    accounts
      ..line = line
      ..cell = cell;
    _readCount++;
    final (head, refused) = lineHead(cell, book.today);
    if (refused != null) return refused;
    final (:day, kind: written, :dayTrade, :mark) = head!;
    // A line with no 類型, the column missing or its cell blank, read as
    // the person said: as spending, a 支出 of
    // a plain file, whatever the signs of the typed lines.
    final blank = written == null;
    final named =
        written ??
        (reading == UntypedReading.spending ? LineKind.expense : null);
    final fileId = cell(ExchangeColumn.id);
    final (id, taken) = _idOf(fileId);
    if (taken != null) return taken;
    final currency = AmountCell.codeOf(cell(ExchangeColumn.amount));
    final account = _accountOf(cell, named, currency);
    if (account == null) return null;
    if (_entries.currencyRefused(account, currency) case final why?) return why;
    final from = _entries.account(account);
    // Of a file writing codes, an amount of none is in NT\$: never read
    // in a foreign account's own.
    if (currency == null && accounts.codes && from.foreign) {
      return importUncodedWords(from.name, kept: from.currency);
    }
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
    final into =
        kind == LineKind.transfer && cell(ExchangeColumn.into).isNotEmpty
        ? _into(cell)
        : null;
    if (kind == LineKind.transfer &&
        cell(ExchangeColumn.into).isNotEmpty &&
        into == null) {
      return null;
    }
    final note = cell(ExchangeColumn.note);
    // The entry is made, and matched to the book, once the whole file is
    // read ([result]): one pass of rules, whatever order the lines come
    // in.
    _lines.add(
      ReadLine(
        line: line,
        cell: cell,
        day: day,
        account: account,
        from: from,
        amount: amount,
        note: note,
        kind: kind,
        into: into,
        named: named,
        mark: mark,
        dayTrade: dayTrade,
        fileId: fileId,
        id: id!,
        blank: blank,
      ),
    );
    return null;
  }

  /// Whether [l] is the spending a positive 支出 was booked as, one of a
  /// signed file or a line marked 改記支出 (the app's own export), and the
  /// book holds it ([BookMatches.bookedAsSpending]): claimed, the line left
  /// out as in the book.
  bool _claimedAsSpending(ReadLine l) {
    final reads =
        l.kind == LineKind.refund &&
            l.named == LineKind.expense &&
            signs == SpendingSigns.signed &&
            !l.blank ||
        l.kind == LineKind.expense && l.mark == LineMark.readAsSpending;
    final held = reads ? _matches.bookedAsSpending(l) : null;
    if (held == null) return false;
    _matches.claim(held, asSpending: true);
    if (l.fileId.isNotEmpty) _refunds.byFileId[l.fileId] = held;
    return true;
  }

  /// Makes the entry of [l] and matches it to the book: why it is left
  /// out, or null.
  String? _build(ReadLine l) {
    final ReadLine(:cell, :kind, :named, :mark, :dayTrade, :fileId) = l;
    final entry = _entries.of(l);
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
    // The same line read as spending, for the person to choose;
    // marked so a later import of the line finds it in the book,
    // whatever mark the file gives the line.
    final spent = _entries.spent;
    final other = spent == null
        ? null
        : linked(spent, marked: EntryMark.readAsSpending);
    if (_refused(made, cell) case final why?) return why;
    // The spending reading is checked as well, so what the book would
    // refuse of it (a split that does not add up, instalments) is said on
    // its line and not offered, rather than refusing the whole import
    // once it is chosen.
    final otherFailure = other == null
        ? null
        : book.validate(other, holdings: false, opening: accounts.made);
    // Rule 2 of the matching: one entry of the book stands for one line
    // of the file: two lunches of 120 the same day, one
    // kept, bring in the other. A line booked as spending from a positive
    // 支出 takes such an entry first, any other line only one not so
    // marked, never one another line has.
    if (_matches.heldAs(made) case final held?) {
      _matches.claim(held, asSpending: false);
      if (fileId.isNotEmpty) _refunds.byFileId[fileId] = held;
      return ImportLineWords.inBook;
    }
    // A reversal of a purchase the book holds as this very line, with no
    // mark, no refund and no line of the file for it, may be that line
    // booked as spending by a version before the mark: still
    // read as the refund, ticked, and asked about, never left silent.
    final twin = _entries.askedTwin;
    _refunds.add(made);
    _found.add((l.line, made));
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
    } else if (fewSigned &&
        !l.blank &&
        mark == null &&
        named == LineKind.expense &&
        kind == LineKind.refund &&
        made.type == EntryType.income) {
      _doubtful[made.id] = (reason: importFewSignedWords, other: null);
    }
    _byId[made.id] = made;
    if (fileId.isNotEmpty) _refunds.byFileId[fileId] = made;
    return null;
  }

  /// Why the book refuses [made], the entry of the line of [cell]; null
  /// when it does not.
  String? _refused(Entry made, LineCell cell) {
    // Checked as one typed in would be, with the accounts this file adds;
    // the shares its trades take are checked together when it is added.
    final original = made.refundOf == null
        ? null
        : _byId[made.refundOf!] ?? book.entry(made.refundOf!);
    final failure = book.validate(
      made,
      holdings: false,
      opening: accounts.made,
      refunding: original == null
          ? null
          : (original: original, left: _refunds.left(original)),
    );
    if (failure is MissingHomeAmount) return importMissingHomeWords;
    if (failure is InstallmentsOffCard) {
      return importInstallmentsWords(_entries.account(made.account).name);
    }
    if (failure is RefundOtherCurrency || failure is RefundToOtherAccount) {
      return importRefundTargetWords(
        cell(ExchangeColumn.refundOf),
        book.explain(failure!),
      );
    }
    if (failure is RefundExceedsRemaining) return importNoOriginalWords;
    return failure == null ? null : book.explain(failure);
  }

  /// The entries made of the lines with no 類型, with the shop each line
  /// names, by the id each takes: looked for in the book the other way
  /// round once every line is built ([_otherWay]).
  final _untyped = <String, (Entry, String)>{};

  /// Each line with no 類型 the book holds the other way round: likely
  /// the file read before with the other answer. Asked, unticked,
  /// not booked twice in silence.
  ///
  /// Looked for once every line is built, so no
  /// book entry a line of the file is counts, whatever order the lines
  /// come in; the lines in the file's order, each book entry the reason
  /// for one line at most.
  Iterable<Import?> _otherWay() sync* {
    final taken = <String>{};
    for (final l in _lines) {
      final (made, shop) = _untyped[l.id] ?? (null, '');
      if (made == null) continue;
      yield null;
      if (_matches.heldTheOtherWay(made, shop, taken) case final held?) {
        taken.add(held.id);
        _doubtful[made.id] = (reason: importOtherWayInBookWords, other: null);
      }
    }
  }

  /// What was read, oldest first, less trades that sell or take away more
  /// shares than are held by then: null after each step of the work, so
  /// a long file can be read a slice at a time, then the import, last.
  Iterable<Import?> result() sync* {
    // A name of more than one account, the person not having said which:
    // nothing read, nor guessed at, until then, as a file of no
    // 類型 waits.
    final asking = accounts.questions;
    if (asking.isNotEmpty) {
      yield Import(
        const [],
        0,
        asking: asking,
        joining: accounts.joining,
        stale: accounts.stale,
        waiting: _readCount,
      );
      return;
    }
    yield* _matched();
    final order = <int>[];
    yield* _byDay(order);
    yield* _imported(order);
  }

  /// The matching, the whole file read, a step a line.
  Iterable<Import?> _matched() sync* {
    // rule 1, a 編號 the book holds, was applied as each line was read.
    // Rule 2: the lines booked as spending from a positive 支出 claim the
    // spending so booked first, whatever order the lines come in.
    final left = <ReadLine>[];
    for (final l in _lines) {
      yield null;
      if (_claimedAsSpending(l)) {
        skip(l.line, ImportLineWords.inBook);
      } else {
        left.add(l);
      }
    }
    // Then every line but a refund, matched to the book or made, so every
    // purchase of the file is known (its 編號, the claims) before any
    // refund is matched to what it takes back (rule 3).
    for (final refunds in [false, true]) {
      for (final l in left) {
        if ((l.kind == LineKind.refund) != refunds) continue;
        yield null;
        if (_build(l) case final why?) skip(l.line, why);
      }
    }
    yield* _nameSettled();
    yield* _otherWay();
  }

  /// Names what each payback read settles by the ids those sums took, or
  /// have in the book, once every line is made: their lines may come after
  /// its own. One neither has is kept, as of a file read later, if it is of
  /// an id's shape. A step a line.
  Iterable<Import?> _nameSettled() sync* {
    String? named(String written) {
      if (TransferDrafts.namesOpening(written)) {
        return TransferDrafts.openingSettled;
      }
      final known = _refunds.byFileId[written]?.id ?? book.entry(written)?.id;
      return known ?? (keepableFileId(written) ? written : null);
    }

    for (final (i, (line, e)) in _found.indexed) {
      yield null;
      if (e.settles.isEmpty) continue;
      final settled = e.withLinks(
        group: e.group,
        recurring: e.recurring,
        mark: e.mark,
        dayTrade: e.dayTrade,
        settles: [for (final id in e.settles) ?named(id)],
      );
      _found[i] = (line, settled);
    }
  }

  /// Puts the places of what was found in [order]: by day, then in the
  /// order read, each day's gathered a step at a time, then only the days
  /// sorted.
  Iterable<Import?> _byDay(List<int> order) sync* {
    final byDay = <int, List<int>>{};
    for (final (i, (_, e)) in _found.indexed) {
      (byDay[e.date.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay] ??=
              [])
          .add(i);
      yield null;
    }
    final days = byDay.keys.toList()..sort();
    // Each day's in the file's order, whatever order the lines were made
    // in: a day's places sorted by line, a day at a
    // time.
    for (final day in days) {
      byDay[day]!.sort((a, b) => _found[a].$1.compareTo(_found[b].$1));
      yield null;
    }
    order.addAll(days.expand((day) => byDay[day]!));
    yield null;
  }

  /// The import of what was found, in [order], less trades that sell or
  /// take away more shares than are held by then.
  Iterable<Import?> _imported(List<int> order) sync* {
    final kept = <Entry>[];
    final keptLines = <int>[];
    // Each trade checked after the book and those read before it.
    final trades = book.tradeRun();
    final used = <String>{};
    final cats = <String>{};
    for (final i in order) {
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
      // The other reading's categories, for a tick to find.
      if (_doubtful[e.id]?.other case final other?) {
        cats.add(other.category);
        for (final (name, _) in other.parts) {
          cats.add(name);
        }
      }
    }
    // Asked about: a refund of an exact twin no line of the file
    // is.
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
        for (final a in accounts.made)
          if (used.contains(a.id)) a,
      ],
      categories: [
        for (final c in _categories.made)
          if (cats.contains(c.name)) c,
      ],
      problems: [for (final (_, (_, why)) in problems) why],
      estimated: {for (final e in kept) e.id: ?_entries.estimated[e.id]},
      unpriced: {
        for (final e in kept)
          if (_entries.unpriced.contains(e.id)) e.id,
      },
      signs: signs,
      negativeSpending: negativeSpending,
      untyped: reading != null,
      reading: reading,
      untypedMostlyNegative: reading != null && mostlyNegative,
      joining: accounts.joining,
      stale: accounts.stale,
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
