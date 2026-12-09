import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/money/typed_text.dart' show plainText;
import 'package:domain/credit_cards.dart' show CardSchedule;
import 'package:domain/data_exchange.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';

import '../model/import_book.dart';
import '../model/words.dart';
import 'import.dart';
import 'import_lines.dart';

/// A cell of a line of the file, by its column ([ExchangeHeader.cell]).
typedef AccountCell = LineCell;

/// The accounts a CSV's lines name, found in the book or added (COR-01):
/// by the id the app's own file gives each (帳戶編號), else by name and
/// the currency of the line's amount; what is still more than one is
/// asked about ([questions]), never guessed at.
///
/// Every line of the file is [note]d first, and every account the file
/// gives an id is found, added or asked about before any line is read
/// (review 121, R121-4): what a line of a name alone may be is then the
/// same whatever the order of the lines.
///
/// 1. An id the book has as an account of that name is that account.
/// 2. A line the book holds by its 編號 tells what its accounts' ids
///    are in the book (R121-1): the account it is booked in, when of the
///    name (or of that very id), is the id's, and no other id's.
/// 3. The rest, by name and currency, among the book's accounts no id of
///    the file is: none, one added for each id, kept by the id the file
///    gives it when the book has no account of it, so a file read again,
///    or a later export of the same book, finds it by its id (R121-1,
///    R121-3); one, it, when the file has one such id and it is not
///    archived (R121-7); else the person says, for each id.
final class ImportAccounts {
  ImportAccounts(this.book, this.fallback, {this.chosen = const {}})
    : _named = _byName(book.accounts),
      _bookNamed = _byName(book.accounts);

  final ImportBook book;

  /// The account of a line that names none.
  final String fallback;

  /// The person's answer to each of [questions], by its key: an account
  /// of the book's id, one added for an id of the file (the same id each
  /// read), or [addAccountAnswer].
  final Map<AccountKey, String> chosen;

  /// The accounts added, in the order made.
  final made = <Account>[];

  /// The book's accounts, by name.
  final Map<String, List<Account>> _bookNamed;

  /// The book's accounts and those added, by name: what a name alone may
  /// be.
  final Map<String, List<Account>> _named;

  /// The accounts added whose id is not the file's: made anew each read,
  /// so never offered as an answer, which would then never be one of
  /// those offered the next read (review 121, R121-3).
  final _unsteady = <String>{};

  /// What the file says of each account it gives an id, in the order
  /// first written: the lines read of it.
  final _noted = <String, _FileAccount>{};

  /// The book's accounts the lines the book holds by their 編號 are
  /// booked in, by the id the file gives their account (R121-1).
  final _learned = <String, Set<String>>{};

  /// The 編號 noted: a line repeating one is left out, as when read.
  final _ids = <String>{};

  /// The account each id the file gives was found to be, or made for.
  final _byFileAccount = <String, String>{};

  /// The book's accounts an id of the file was found to be: never what
  /// another of its ids is taken for.
  final _taken = <String>{};

  var _settled = false;

  /// Whether the file writes a currency's code before an amount: of such
  /// a file, as the app's since IMP-02, an amount of no code is in NT\$.
  var _codes = false;

  /// The account added for an answer of [addAccountAnswer] to a question
  /// of a name alone, by its key.
  final _addedFor = <AccountKey, String>{};

  /// What was asked, in the order found.
  final _asked = <AccountKey, _Asked>{};

  /// The line of the file being read, and its cells: a transfer's two
  /// ends of one name are one line that names it.
  var line = 0;
  LineCell? cell;

  /// The questions not answered, in the order found: nothing of the file
  /// is read until each is.
  List<AccountQuestion> get questions {
    _settle();
    final open = [
      for (final MapEntry(:key, :value) in _asked.entries)
        if (!value.answered) (key, value),
    ];
    final latest = _latestOf({
      for (final (_, a) in open)
        for (final account in a.among)
          if (book.holdsAccount(account.id)) account.id,
    });
    for (final (_, a) in open) {
      for (final account in a.among) {
        if (_noted[account.id]?.examples.firstOrNull case final first?
            when !book.holdsAccount(account.id)) {
          latest[account.id] = first;
        }
      }
    }
    return [
      for (final (key, a) in open)
        (
          key: key,
          among: a.among,
          lines: a.lines.length,
          examples: a.examples,
          several: a.several,
          latest: {
            for (final account in a.among) account.id: ?latest[account.id],
          },
          adding: {
            for (final account in a.among)
              if (!book.holdsAccount(account.id)) account.id,
          },
        ),
    ];
  }

  static Map<String, List<Account>> _byName(List<Account> accounts) {
    final named = <String, List<Account>>{};
    for (final a in accounts) {
      (named[plainText(a.name)] ??= []).add(a);
    }
    return named;
  }

  /// [currency] as a question is kept by: null for NT\$, written or not
  /// (review 118, R118-6).
  static String? _keyed(String? currency) =>
      currency == homeCode ? null : currency;

  /// Notes the accounts the line [line] of [cell] names, before any line
  /// is read. A line left out before its account is looked for is left
  /// out here too (review 121, R121-6); one the book holds by its 編號
  /// asks nothing (review 118, R118-3) but tells what its accounts' ids
  /// are in the book (R121-1).
  void note(LineCell cell, {required int line}) {
    final amount = AmountCell.codeOf(cell(ExchangeColumn.amount));
    final received = AmountCell.codeOf(cell(ExchangeColumn.received));
    if (amount != null || received != null) _codes = true;
    final (head, _) = lineHead(cell, book.today);
    if (head == null) return;
    final id = cell(ExchangeColumn.id);
    if (id.isNotEmpty) {
      if (!_ids.add(id)) return;
      if (book.entry(id) case final held?) {
        _learn(cell(ExchangeColumn.account), cell(ExchangeColumn.accountId), [
          held.account,
        ]);
        _learn(cell(ExchangeColumn.into), cell(ExchangeColumn.intoId), [
          ?held.to,
        ]);
        return;
      }
    }
    void named(
      String name,
      String fileId,
      String? currency, {
      bool into = false,
    }) {
      if (name.isEmpty || fileId.isEmpty) return;
      final noted = _noted[fileId] ??= _FileAccount(name, _keyed(currency));
      if (noted.lines.add(line) && noted.examples.length < 2) {
        noted.examples.add(_exampleOf(cell, into: into));
      }
    }

    named(cell(ExchangeColumn.account), cell(ExchangeColumn.accountId), amount);
    if (head.kind == LineKind.transfer) {
      named(
        cell(ExchangeColumn.into),
        cell(ExchangeColumn.intoId),
        received,
        into: true,
      );
    }
  }

  /// Notes that the file's account [fileId], called [name], is booked in
  /// [booked] of the book, when that is of the name or of that very id.
  void _learn(String name, String fileId, List<String> booked) {
    if (fileId.isEmpty) return;
    for (final id in booked) {
      if (!book.holdsAccount(id)) continue;
      if (id != fileId && plainText(book.account(id).name) != name) continue;
      (_learned[fileId] ??= {}).add(id);
    }
  }

  /// Finds, adds or asks about every account the file gives an id, once,
  /// the whole file noted.
  void _settle() {
    if (_settled) return;
    _settled = true;
    // 1. An id the book has as an account of that name.
    for (final MapEntry(key: id, value: noted) in _noted.entries) {
      if (book.holdsAccount(id) &&
          plainText(book.account(id).name) == noted.name) {
        _byFileAccount[id] = id;
        _taken.add(id);
      }
    }
    // 2. What the lines the book holds say: one account of the book for
    // one id; one said of two ids (the two merged since) is neither's.
    final byLearning = <String, List<String>>{};
    for (final MapEntry(key: id, value: booked) in _learned.entries) {
      if (_byFileAccount.containsKey(id) || booked.length != 1) continue;
      if (_taken.contains(booked.single)) continue;
      (byLearning[booked.single] ??= []).add(id);
    }
    for (final MapEntry(key: account, value: ids) in byLearning.entries) {
      if (ids.length != 1) continue;
      _byFileAccount[ids.single] = account;
      _taken.add(account);
    }
    // 3. The rest, by name and currency.
    final groups = <(String, String?), List<String>>{};
    for (final MapEntry(key: id, value: noted) in _noted.entries) {
      if (_byFileAccount.containsKey(id)) continue;
      (groups[(noted.name, noted.currency)] ??= []).add(id);
    }
    for (final MapEntry(key: (name, code), value: ids) in groups.entries) {
      _settleGroup(name, code, ids);
    }
  }

  /// Finds, adds or asks about the file's accounts [ids] of [name] and
  /// [code], none of them found by its id.
  void _settleGroup(String name, String? code, List<String> ids) {
    final among = [
      for (final a in _bookNamed[name] ?? const <Account>[])
        if (a.currency == (code ?? homeCode) && !_taken.contains(a.id)) a,
    ];
    if (among.isEmpty) {
      for (final id in ids) {
        _byFileAccount[id] = _made(name, code, id);
      }
      return;
    }
    if (among.length == 1 && ids.length == 1 && !among.single.archived) {
      _byFileAccount[ids.single] = among.single.id;
      return;
    }
    for (final id in ids) {
      final noted = _noted[id]!;
      final key = (name: name, currency: code, fileId: id);
      _asked[key] = _Asked(among, several: ids.length > 1)
        ..lines.addAll(noted.lines)
        ..examples.addAll(noted.examples);
      if (_answer(key, among) case final answer?) {
        _byFileAccount[id] = answer == addAccountAnswer
            ? _made(name, code, id)
            : answer;
      }
    }
  }

  /// The account a line names by [name], its amount in [currency] (null
  /// when it names none), and by the id the file gives it ([fileId], of
  /// the app's own export: COR-01), as the receiving end of a transfer
  /// when [into]; null when it is asked about. An id the file gives is
  /// found as [ImportAccounts] says; a [name] alone: one account of it
  /// is it, whatever its currency (the amount then in its own), unless
  /// archived; of more, those of the amount's currency, an amount of no
  /// code the NT\$ ones only of a file writing codes (R118-7); still more
  /// than one, or one archived, the person says.
  String? find(
    String name, {
    String? currency,
    String fileId = '',
    bool into = false,
  }) {
    if (name.isEmpty) return fallback;
    _settle();
    final code = _keyed(currency);
    if (fileId.isNotEmpty) {
      if (_byFileAccount[fileId] case final id?) return id;
      if (_noted.containsKey(fileId)) return null;
      // A line not noted, as one read on its own: found as it is read.
      final noted = _noted[fileId] = _FileAccount(name, code)..lines.add(line);
      if (cell case final cell?) {
        noted.examples.add(_exampleOf(cell, into: into));
      }
      _settleGroup(name, code, [fileId]);
      return _byFileAccount[fileId];
    }
    final all = _named[name] ?? const <Account>[];
    if (all.isEmpty) return _made(name, code, '');
    // Only accounts this import adds, none of the currency the line
    // names: one added in it (review 121), never the line refused. A line
    // naming none reads in the account's own (IMP-02).
    final added = all.every((a) => !book.holdsAccount(a.id));
    if (all.length == 1 &&
        !all.single.archived &&
        (code == null || all.single.currency == code || !added)) {
      return all.single.id;
    }
    final same = [
      for (final a in all)
        if (a.currency == (code ?? homeCode)) a,
    ];
    if (same.isEmpty && code != null && added) return _made(name, code, '');
    // Of another currency than the line's: refused, said why.
    if (same.isEmpty && code != null) return all.first.id;
    final among = same.isEmpty || code == null && !_codes ? all : same;
    if (among.length == 1 && !among.single.archived) return among.single.id;
    final key = (name: name, currency: code, fileId: null);
    final offered = [
      for (final a in among)
        if (!_unsteady.contains(a.id)) a,
    ];
    final asked = _asked[key] ??= _Asked(offered, several: false);
    if (asked.lines.add(line) && asked.examples.length < 2) {
      if (cell case final cell?) {
        asked.examples.add(_exampleOf(cell, into: into));
      }
    }
    final answer = _answer(key, offered);
    if (answer != addAccountAnswer) return answer;
    return _addedFor[key] ??=
        among.where((a) => _unsteady.contains(a.id)).firstOrNull?.id ??
        _made(name, code, '');
  }

  /// The person's answer to [key], one of [among] or to add one; null,
  /// noted as not answered, when there is none.
  String? _answer(AccountKey key, List<Account> among) {
    final answer = chosen[key];
    final ok = answer == addAccountAnswer || among.any((a) => a.id == answer);
    _asked[key]!
      ..among = among
      ..answered = ok;
    return ok ? answer : null;
  }

  /// The line of [cell] as a question shows it: of its receiving end
  /// when [into].
  static LineExample _exampleOf(LineCell cell, {required bool into}) {
    final received = cell(ExchangeColumn.received);
    final to = cell(ExchangeColumn.into);
    return (
      day: cell(ExchangeColumn.date),
      amount: into && received.isNotEmpty
          ? received
          : cell(ExchangeColumn.amount),
      what: [
        cell(ExchangeColumn.merchant),
        cell(ExchangeColumn.note),
        if (to.isNotEmpty) ImportPageWords.transferTo(to),
        cell(ExchangeColumn.category),
      ].firstWhere((w) => w.isNotEmpty, orElse: () => ''),
    );
  }

  /// The latest entry of the book naming each of [ids], as a question
  /// shows it: one pass from the newest month, stopped once all are found.
  Map<String, LineExample> _latestOf(Set<String> ids) {
    final found = <String, LineExample>{};
    if (ids.isEmpty) return found;
    final left = {...ids};
    // Exception to as-of-today: an account's latest entry of any day
    // tells it apart from another of its name.
    for (final month in book.newestMonths) {
      for (final e in month) {
        for (final id in [e.account, ?e.to]) {
          if (left.remove(id)) found[id] = _exampleOfEntry(e, id);
        }
      }
      if (left.isEmpty) break;
    }
    return found;
  }

  LineExample _exampleOfEntry(Entry e, String id) {
    final account = book.account(id);
    final to = e.to;
    return (
      day: ExchangeColumn.date.cell.write(BusinessDate.of(e.date)),
      amount: ExchangeColumn.amount.cell.write(
        id == to ? e.arrived : e.amount,
        account.currency,
        coded: account.foreign,
      ),
      what: [
        e.merchant,
        e.note,
        if (to != null) ImportPageWords.transferTo(book.account(to).name),
        e.category,
      ].firstWhere((w) => w.isNotEmpty, orElse: () => ''),
    );
  }

  /// An account named [name] added: kept in [code], the currency the
  /// line's amount names (IMP-02), else in NT\$; of the id [fileId] the
  /// file gives it when the book has no account of that id (review 121,
  /// R121-1). A card or a loan is kept in NT\$ only, so one named in
  /// another currency is made a bank account.
  String _made(String name, String? code, String fileId) {
    final currency = code ?? homeCode;
    final named = accountKindNamed(name);
    final kind = currency != homeCode && named.isDebt
        ? AccountKind.bank
        : named;
    final card = kind == AccountKind.card;
    final steady =
        fileId.isNotEmpty &&
        !book.holdsAccount(fileId) &&
        !made.any((a) => a.id == fileId);
    final account = Account(
      steady ? fileId : _newId(),
      name,
      kind,
      0,
      currency: currency,
      closingDay: card ? CardSchedule.defaultClosingDay : null,
      dueDay: card ? CardSchedule.defaultDueDay : null,
    );
    if (!steady) _unsteady.add(account.id);
    made.add(account);
    (_named[name] ??= []).add(account);
    return account.id;
  }

  /// A new id for an account added, of no account of the book, of this
  /// import or of the file.
  String _newId() {
    while (true) {
      final id = book.newId();
      if (!book.holdsAccount(id) &&
          !_noted.containsKey(id) &&
          !made.any((a) => a.id == id)) {
        return id;
      }
    }
  }
}

/// What the file says of an account it gives an id: its [name], the
/// [currency] of its amounts (null for NT\$), and its lines read.
final class _FileAccount {
  _FileAccount(this.name, this.currency);

  final String name;
  final String? currency;
  final lines = <int>{};
  final examples = <LineExample>[];
}

/// A question: the accounts it may be, the lines that name it, the first
/// of them, and whether answered.
final class _Asked {
  _Asked(this.among, {required this.several});

  List<Account> among;
  final bool several;
  final lines = <int>{};
  final examples = <LineExample>[];
  var answered = false;
}
