import 'package:core/money/typed_text.dart' show plainText;
import 'package:domain/credit_cards.dart' show CardSchedule;
import 'package:domain/data_exchange.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';

import '../model/import_book.dart';
import 'import.dart';
import 'import_lines.dart';

/// A cell of a line of the file, by its column ([ExchangeHeader.cell]).
typedef AccountCell = String Function(ExchangeColumn column);

/// The accounts a CSV's lines name, found in the book or added (COR-01):
/// by the id the app's own file gives each (帳戶編號), else by name and
/// the currency of the line's amount; what is still more than one is
/// asked about ([questions]), never guessed at.
///
/// Every line of the file is [note]d first, so what the file holds of a
/// name is known before its first line is read: two accounts of one name
/// the book has not by their ids are two, never made one (review 118,
/// R118-1, R118-2).
final class ImportAccounts {
  ImportAccounts(this.book, this.fallback, {this.chosen = const {}})
    : _named = _byName(book.accounts),
      _bookNamed = _byName(book.accounts);

  final ImportBook book;

  /// The account of a line that names none.
  final String fallback;

  /// The person's answer to each of [questions], by its key: an account
  /// of the book's id, or [addAccountAnswer].
  final Map<AccountKey, String> chosen;

  /// The accounts added, in the order made.
  final made = <Account>[];

  /// The book's accounts, by name.
  final Map<String, List<Account>> _bookNamed;

  /// The book's accounts and those added, by name: what a name alone may
  /// be.
  final Map<String, List<Account>> _named;

  /// The accounts each id the file gives was found to be, or made for.
  final _byFileAccount = <String, String>{};

  /// The ids the file gives accounts the book has not by that id and
  /// name, by name and currency, in the order first written.
  final _fileIds = <(String, String?), List<String>>{};

  /// The ids the file gives that are the book's account of that id and
  /// name: never what another of the file's accounts is taken for.
  final _fileHolds = <String>{};

  /// Whether the file writes a currency's code before an amount: of such
  /// a file, as the app's since IMP-02, an amount of no code is in NT\$.
  var _codes = false;

  /// The account added for an answer of [addAccountAnswer] to a question
  /// of a name alone, by its key.
  final _addedFor = <AccountKey, String>{};

  /// What was asked: the accounts it may be, the lines that name it, and
  /// whether answered, in the order found.
  final _asked = <AccountKey, (List<Account>, Set<int>, bool)>{};

  /// The line of the file being read: a transfer's two ends of one name
  /// are one line that names it.
  var line = 0;

  /// The questions not answered, in the order found: nothing of the file
  /// is read until each is.
  List<AccountQuestion> get questions => [
    for (final MapEntry(:key, value: (among, lines, answered))
        in _asked.entries)
      if (!answered) (key: key, among: among, lines: lines.length),
  ];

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

  /// Notes the accounts the line of [cell] names, before any line is
  /// read. A line the book holds by its 編號 is left out, as it is when
  /// read: never a question (review 118, R118-3).
  void note(AccountCell cell) {
    final amount = AmountCell.codeOf(cell(ExchangeColumn.amount));
    final received = AmountCell.codeOf(cell(ExchangeColumn.received));
    if (amount != null || received != null) _codes = true;
    final id = cell(ExchangeColumn.id);
    if (id.isNotEmpty && book.entry(id) != null) return;
    void named(String name, String fileId, String? currency) {
      if (name.isEmpty || fileId.isEmpty) return;
      if (book.holdsAccount(fileId) &&
          plainText(book.account(fileId).name) == name) {
        _fileHolds.add(fileId);
        return;
      }
      final ids = _fileIds[(name, _keyed(currency))] ??= [];
      if (!ids.contains(fileId)) ids.add(fileId);
    }

    named(cell(ExchangeColumn.account), cell(ExchangeColumn.accountId), amount);
    named(cell(ExchangeColumn.into), cell(ExchangeColumn.intoId), received);
  }

  /// The account a line names by [name], its amount in [currency] (null
  /// when it names none), and by the id the file gives it ([fileId], of
  /// the app's own export: COR-01); null when it is asked about. Found,
  /// in order:
  ///
  /// 1. by [fileId], when the book has an account of that id and name;
  /// 2. by [fileId] and name: the book's accounts of the name and
  ///    currency (an amount of no code is in NT\$ in the app's file) that
  ///    are not another of the file's by their ids. None, one added for
  ///    each id (R118-1); one, it, when the file has one such id; else
  ///    the person says which, or to add one, for each id (R118-2);
  /// 3. by [name] alone: one account of it is it, whatever its currency
  ///    (the amount then in its own); of more, those of the amount's
  ///    currency, an amount of no code the NT\$ ones only of a file
  ///    writing codes (R118-7); still more than one, the person says.
  String? find(String name, {String? currency, String fileId = ''}) {
    if (name.isEmpty) return fallback;
    final code = _keyed(currency);
    if (fileId.isNotEmpty) {
      if (_byFileAccount[fileId] case final id?) return id;
      if (book.holdsAccount(fileId) &&
          plainText(book.account(fileId).name) == name) {
        return _byFileAccount[fileId] = fileId;
      }
      final ids = _fileIds[(name, code)] ?? [fileId];
      final among = [
        for (final a in _bookNamed[name] ?? const <Account>[])
          if (a.currency == (code ?? homeCode) && !_fileHolds.contains(a.id)) a,
      ];
      if (among.isEmpty) return _byFileAccount[fileId] = _made(name, currency);
      if (among.length == 1 && ids.length < 2) {
        return _byFileAccount[fileId] = among.single.id;
      }
      final key = (
        name: name,
        currency: code,
        fileId: fileId,
        place: ids.length < 2 ? null : ids.indexOf(fileId) + 1,
      );
      final answer = _answer(key, among);
      if (answer == null) return null;
      return _byFileAccount[fileId] = answer == addAccountAnswer
          ? _made(name, currency)
          : answer;
    }
    final all = _named[name] ?? const <Account>[];
    if (all.isEmpty) return _made(name, currency);
    if (all.length == 1) return all.single.id;
    final same = [
      for (final a in all)
        if (a.currency == (code ?? homeCode)) a,
    ];
    // Of another currency than the line's: refused, said why.
    if (same.isEmpty && code != null) return all.first.id;
    final among = same.isEmpty || code == null && !_codes ? all : same;
    if (among.length == 1) return among.single.id;
    final key = (name: name, currency: code, fileId: null, place: null);
    final answer = _answer(key, among);
    if (answer != addAccountAnswer) return answer;
    return _addedFor[key] ??= _made(name, currency);
  }

  /// The person's answer to [key], one of [among] or to add one; null,
  /// the line counted as asked about, when there is none.
  String? _answer(AccountKey key, List<Account> among) {
    final answer = chosen[key];
    final ok = answer == addAccountAnswer || among.any((a) => a.id == answer);
    final (_, lines, _) = _asked[key] ?? (among, <int>{}, ok);
    _asked[key] = (among, lines..add(line), ok);
    return ok ? answer : null;
  }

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
    this.made.add(made);
    (_named[name] ??= []).add(made);
    return made.id;
  }
}
