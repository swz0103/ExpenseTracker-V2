import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/money/amount_parser.dart'
    show AmountOk, AmountProblem, AmountRefused;
import 'package:domain/data_exchange.dart' show AmountCell, ExchangeColumn;
import 'package:ledger_accounts/model.dart' show Account, Category;
import 'package:ledger_entries/model.dart';

import '../model/import_book.dart';
import '../model/words.dart';
import 'import_lines.dart' show SpendingSigns, UntypedReading;

/// A line the person decides on (D147): read one way, the preview shows
/// it unticked with `reason`; `other` is the same line read the other way
/// (as spending for one read as income, and back), or null when the book
/// would refuse it read that way, `reason` then saying why (review 80, 6).
typedef DoubtfulLine = ({String reason, Entry? other});

/// An account of the file the person says the book's account of, as
/// [Import.asking] asks: one of `name`, its amounts in `currency` (null
/// for NT\$, written or not: review 118, R118-6). Of a file of names
/// alone (an earlier version's, or one written by hand) `fileId` is null,
/// every line of the name one account; of the app's own file, it is the
/// id the file gives the account (帳戶編號): what the person's choice is
/// kept by (COR-01), the same however often the file is read.
typedef AccountKey = ({String name, String? currency, String? fileId});

/// The answer to an [AccountQuestion] that adds an account of its name,
/// in place of one of the book's (review 118, R118-2): never an account's
/// id, as those are never blank.
const addAccountAnswer = '';

/// The answer to an [AccountQuestion] that `joins` an account this import
/// adds of its name: the lines put in it (review 123, R123-6), where
/// [addAccountAnswer] adds one of their own whatever else is answered
/// (review 125, R125-4). Never an account's id.
const joinAddedAnswer = '\u0000';

/// A line of a file, or an entry of the book, as a question shows it, so
/// the person can tell two accounts of one name apart (review 121,
/// R121-2): its `day`, `amount` and what it was (商家, 備註 or 分類), as
/// the file writes them.
typedef LineExample = ({String day, String amount, String what});

/// An account of a file the book has more than one account it may be,
/// or, of the app's own file, one of two or more of one name the book
/// has not by their ids (COR-01; review 118, R118-2): which of `among`,
/// or a new one ([addAccountAnswer]), the `lines` that name it go to is
/// the person's to say ([Import.asking]), never guessed at. `examples`
/// are the first of those lines; `several` whether the file has more
/// than one account of the name and currency to ask about; `latest`
/// each of `among`'s latest entry in the book, or, of one this import
/// adds (its id in `adding`), its first line in the file (R121-2). Of
/// an account the file gives an id the book has, `among` is that one
/// first: `renamed` what the book calls it now when renamed since, and
/// `archived` whether it is (review 123, R123-1, R123-4); `learned` when
/// found by the lines the book holds, not by its id (review 125,
/// R125-1), of none of these when those lines are in more than one;
/// `shared` when found for another account of the file too (review 129,
/// R129-1, R129-2); `lost` when the lines the book holds of it are in no
/// account of its name and currency (R129-5). `joins`: the
/// lines may be put in one this import adds of the name already
/// ([joinAddedAnswer]; R123-6).
typedef AccountQuestion = ({
  AccountKey key,
  List<Account> among,
  int lines,
  List<LineExample> examples,
  bool several,
  Map<String, LineExample> latest,
  Set<String> adding,
  String? renamed,
  bool archived,
  bool learned,
  bool shared,
  bool lost,
  bool joins,
});

/// How many accounts and categories together an import adds, at least,
/// for it to be asked about first ([Import.addsMany]): more than a book
/// of the app's own export brings into an empty one, as a rule, and far
/// fewer than a file whose every line names its own.
const manyAddedAtLeast = 30;

/// What an import found: the entries to add, the accounts and categories
/// they name that the book does not have yet, and the lines left out, as
/// already in the book or unusable.
final class Import {
  const Import(
    this.entries,
    this.skipped, {
    this.accounts = const [],
    this.categories = const [],
    this.problems = const [],
    this.estimated = const {},
    this.signs = SpendingSigns.none,
    this.negativeSpending = false,
    this.doubtful = const {},
    this.held = const {},
    this.marking = const [],
    this.lines = const [],
    this.untyped = false,
    this.reading,
    this.waiting = 0,
    this.untypedMostlyNegative = false,
    this.asking = const [],
    this.joining = const {},
    this.stale = const {},
  });

  /// The answers given this read did not follow (review 129, R129-3):
  /// of a question asked no more, or no longer one it may take, once
  /// another question is answered again. Never shown as chosen.
  final Set<AccountKey> stale;

  /// The questions answered to put the lines in the one this import adds
  /// of the name already ([joinAddedAnswer]; review 123, R123-6).
  final Set<AccountKey> joining;

  /// The names of the file that are more than one account of the book,
  /// in the order first written (COR-01): until the person says which
  /// each is, nothing is read, the file's [waiting] lines held, as those
  /// of an [untyped] file are.
  final List<AccountQuestion> asking;

  final List<Entry> entries;

  /// The line of the file each of [entries] was read from, at the same
  /// place: what a preview keys a line by, as a reading of the file the
  /// other way may make more or fewer entries of it (review 83, 3). Empty
  /// for an import that does not say, each entry then its own place.
  final List<int> lines;

  /// The line of the file the entry at [place] was read from.
  int lineOf(int place) => lines.isEmpty ? place : lines[place];

  /// The entries, by id, the person decides on (D147): the preview leaves
  /// them unticked and says why. A tick books the entry as it stands in
  /// [entries]: as income at first, or as spending once read the other
  /// way ([readOtherWay]).
  final Map<String, DoubtfulLine> doubtful;

  /// The entries of [doubtful] the preview starts ticked, by id, each
  /// with the purchase of the book it may be the line booked as spending
  /// of: read as its refund, the way a file of this version means (R84-9).
  final Map<String, Entry> held;

  /// The ids of [held]: the doubtful entries that start ticked.
  Set<String> get ticked => held.keys.toSet();

  /// The purchases of the book this import marks as booked from a line
  /// read as spending ([EntryMark.readAsSpending]), with what it adds:
  /// those of [held] whose line the person left out, so a later import of
  /// the file leaves that line out as in the book (review 88, R88-1).
  final List<Entry> marking;

  /// This import with each entry of [ids] among [doubtful] read the other
  /// way, at the same place: income becomes spending, and back.
  Import readOtherWay(Set<String> ids) {
    if (ids.isEmpty) return this;
    final byId = {for (final e in entries) e.id: e};
    return Import(
      [
        for (final e in entries)
          if (ids.contains(e.id)) doubtful[e.id]?.other ?? e else e,
      ],
      skipped,
      accounts: accounts,
      categories: categories,
      problems: problems,
      estimated: estimated,
      signs: signs,
      negativeSpending: negativeSpending,
      untyped: untyped,
      reading: reading,
      untypedMostlyNegative: untypedMostlyNegative,
      asking: asking,
      joining: joining,
      stale: stale,
      waiting: waiting,
      lines: lines,
      held: held,
      marking: marking,
      doubtful: {
        for (final MapEntry(key: id, value: d) in doubtful.entries)
          id: ids.contains(id) && d.other != null && byId[id] != null
              ? (reason: d.reason, other: byId[id]!)
              : d,
      },
    );
  }

  /// How the file writes its 支出 amounts (D139), as the preview says
  /// ([plainSpendingWords], [signedSpendingWords]).
  final SpendingSigns signs;

  /// Whether some 支出 of the file is below zero: only then does the way
  /// of [signs] change what is read, and is it offered to change.
  final bool negativeSpending;

  /// Whether the file has no 類型 column (D155): what its positive
  /// amounts are is the person's to say ([reading]); until then nothing is
  /// read.
  final bool untyped;

  /// What the positive amounts of an [untyped] file were read as; null
  /// until the person says.
  final UntypedReading? reading;

  /// The lines of an [untyped] file waiting for that answer, none read
  /// yet: what the preview says in place of 讀到 0 筆 (review 110,
  /// R110-4).
  final int waiting;

  /// Whether the amounts of the lines with no 類型 of an [untyped] file
  /// are mostly negative, as D139 counts a signed file: an answer of
  /// spending is then likely the wrong way round (review 110, R110-6).
  final bool untypedMostlyNegative;

  /// What the preview says of [signs]; null for a file with no 支出.
  String? get signsWords => switch (signs) {
    SpendingSigns.none => null,
    SpendingSigns.plain => plainSpendingWords,
    SpendingSigns.signed => signedSpendingWords,
  };
  final int skipped;
  final List<Account> accounts;
  final List<Category> categories;

  /// Whether the import adds so many accounts and categories
  /// ([manyAddedAtLeast]) that a file read wrong is likelier than a book
  /// that has them: said in the preview and asked before 匯入, each left
  /// to remove one by one after.
  bool get addsMany => accounts.length + categories.length >= manyAddedAtLeast;

  /// Whether 匯入 would change the book: an entry to add, or a purchase
  /// to mark as booked from a line.
  bool get addsAnything => entries.isNotEmpty || marking.isNotEmpty;

  /// The entries, by id, whose worth at home is an estimate at today's
  /// rate (R5, D123), as their row says ([importEstimatedWords]): how
  /// the rate was found, no board of their day or a recent day before it
  /// being kept.
  final Map<String, FoundOn> estimated;

  /// Why each line was left out, such as 「第 3 行：日期看不懂」, as
  /// 略過 N 行 lists them.
  final List<String> problems;

  /// What these entries bring in and take out of the book, by currency:
  /// income and cash dividends in, spending out, each in its account's
  /// currency ([currencyOf] an account of the book; one this import adds
  /// is found among [accounts]). Transfers and trades only move money
  /// between accounts and are left out. In the order they first appear.
  Map<String, ({int gained, int spent})> flows(
    String Function(String account) currencyOf,
  ) {
    final made = {for (final a in accounts) a.id: a.currency};
    final sums = <String, ({int gained, int spent})>{};
    for (final e in entries) {
      final (gained, spent) = switch (e.type) {
        EntryType.income || EntryType.dividend => (e.amount, 0),
        EntryType.expense => (0, e.amount),
        _ => (0, 0),
      };
      if (gained == 0 && spent == 0) continue;
      final currency = made[e.account] ?? currencyOf(e.account);
      final before = sums[currency] ?? (gained: 0, spent: 0);
      sums[currency] = (
        gained: before.gained + gained,
        spent: before.spent + spent,
      );
    }
    return sums;
  }

  /// What these entries change the book by, by currency (review 53 4):
  /// what [flows] in less what flows out. NT\$ first, the rest in the
  /// order they first appear.
  Map<String, int> totals(String Function(String account) currencyOf) {
    final sums = {
      homeCode: 0,
      for (final MapEntry(:key, :value) in flows(currencyOf).entries)
        key: value.gained - value.spent,
    };
    return {
      for (final MapEntry(:key, :value) in sums.entries)
        if (value != 0 || key == homeCode) key: value,
    };
  }

  /// The places of [entries] that are refunds of the entry at [place]
  /// (review 91, R91-4).
  Set<int> refundsOfPlace(int place) => {
    for (final (i, e) in entries.indexed)
      if (e.refundOf == entries[place].id) i,
  };

  /// The place of the purchase in [entries] the refund at [place] takes
  /// back; null when it takes back one of the book, or is no refund.
  int? purchaseOfPlace(int place) {
    final of = entries[place].refundOf;
    if (of == null) return null;
    final i = entries.indexWhere((e) => e.id == of);
    return i < 0 ? null : i;
  }

  /// This import with only the entries at [kept] (their places in
  /// [entries]), and only the new accounts and categories those use. A
  /// refund of a purchase of this import left out is left out with it
  /// (review 91, R91-4): booked, it would take back nothing the book
  /// holds. The preview unticks it with its purchase.
  Import only(Set<int> kept) {
    final dropped = {
      for (final (i, e) in entries.indexed)
        if (!kept.contains(i)) e.id,
    };
    kept = {
      for (final i in kept)
        if (!dropped.contains(entries[i].refundOf)) i,
    };
    final chosen = [
      for (final (i, e) in entries.indexed)
        if (kept.contains(i)) e,
    ];
    final chosenIds = {for (final e in chosen) e.id};
    final accountsUsed = {
      for (final e in chosen) ...[e.account, ?e.to],
    };
    // Every name an entry books to: its category, its split's, and a
    // loan payment's fee category (review 91, R91-3), as result() counts.
    final categoriesUsed = {
      for (final e in chosen) ...[
        e.category,
        for (final (name, _) in e.parts) name,
        ?e.feeAs,
      ],
    };
    return Import(
      chosen,
      skipped,
      accounts: [
        for (final a in accounts)
          if (accountsUsed.contains(a.id)) a,
      ],
      categories: [
        for (final c in categories)
          if (categoriesUsed.contains(c.name)) c,
      ],
      problems: problems,
      estimated: {for (final e in chosen) e.id: ?estimated[e.id]},
      signs: signs,
      negativeSpending: negativeSpending,
      untyped: untyped,
      reading: reading,
      untypedMostlyNegative: untypedMostlyNegative,
      asking: asking,
      joining: joining,
      stale: stale,
      waiting: waiting,
      doubtful: {for (final e in chosen) e.id: ?doubtful[e.id]},
      held: {for (final e in chosen) e.id: ?held[e.id]},
      marking: [
        ...marking,
        for (final MapEntry(key: id, value: twin) in held.entries)
          if (!chosenIds.contains(id))
            twin.withLinks(
              group: twin.group,
              recurring: twin.recurring,
              mark: EntryMark.readAsSpending,
              dayTrade: twin.dayTrade,
            ),
      ],
      lines: [
        if (lines.isNotEmpty)
          for (final (i, line) in lines.indexed)
            if (kept.contains(i)) line,
      ],
    );
  }
}

/// The amount in [column] of a line, read by [cell], in [currency]: its
/// minor units (null when left empty), or why it is not an amount, as
/// [book] says it.
(int?, String?) readCellAmount(
  ImportBook book,
  String Function(ExchangeColumn) cell,
  ExchangeColumn<AmountCell> column, [
  String currency = homeCode,
]) => switch (column.cell.read(cell(column), currency)) {
  AmountOk(:final minor) => (minor, null),
  AmountRefused(problem: AmountProblem.empty) => (null, null),
  AmountRefused(:final problem) => (
    null,
    unreadableColumnWords(column.name, book.amountProblem(problem)),
  ),
};
