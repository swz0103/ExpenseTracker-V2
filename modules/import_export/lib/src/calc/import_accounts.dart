import 'package:domain/data_exchange.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';

import '../model/import_book.dart';
import 'import.dart';
import 'import_account_notes.dart';
import 'import_examples.dart';
import 'import_lines.dart';

/// The accounts a CSV's lines name, found in the book or added:
/// by the id the app's own file gives each (帳戶編號), else by name and
/// the currency of the line's amount; what is still more than one is
/// asked about ([questions]), never guessed at.
///
/// Every line of the file is [note]d first, and every account the file
/// gives an id is found, added or asked about before any line is read:
/// what a line of a name alone may be is then the
/// same whatever the order of the lines.
///
/// 1. An id the book has as an account of that currency is that
///    account, whatever it is called now, unless the book holds
///    its lines in others only: of the name and not archived, at once;
///    renamed since, archived, or claimed by another name of the id, the
///    person is asked, it offered first.
/// 2. A line the book holds by its 編號 tells where its account is:
/// the account it is booked in, of its currency,
///    whatever it is called now, is its and no other's; asked
///    about, it first, when renamed, archived, found for another account
///    of the file too, or one of more.
/// 3. The rest, by name and currency, among the book's accounts no
///    account of the file is: none, one added for each (kept by the id
///    the file gives it when of an account id's shape),
///    or asked about when read before; one, it, when the file
///    has one such account and it is not archived; else the
///    person says, for each.
///
/// An id the file gives accounts of two names, or currencies, is two
/// accounts, never one.
final class ImportAccounts {
  ImportAccounts(this.book, this.fallback, {this.chosen = const {}})
    : _named = accountsByName(book.accounts),
      _bookNamed = accountsByName(book.accounts);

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
  /// those offered the next read.
  final _unsteady = <String>{};

  /// What the file says of each account it gives an id, in the order
  /// first written: the lines read of it. Kept by the id; a second name
  /// or currency of an id by a key of its own ([_fileKey]).
  final _noted = <String, FileAccount>{};

  /// The book's accounts the lines the book holds by their 編號 are
  /// booked in, by their account in the file.
  final _learned = <LearnedKey, Set<String>>{};

  /// The 編號 noted: a line repeating one is left out, as when read.
  final _ids = <String>{};

  /// The account each id the file gives was found to be, or made for.
  final _byFileAccount = <String, String>{};

  /// The book's accounts an id of the file was found to be: never what
  /// another of its ids is taken for.
  final _taken = <String>{};

  var _settled = false;

  /// Whether the file writes a currency's code before an amount: of such
  /// a file, as the app's own, an amount of no code is in NT\$,
  /// never read in a foreign account's own.
  var _codes = false;
  bool get codes => _codes;

  /// The account added for an answer of [addAccountAnswer] to a question
  /// of a name alone, by its key.
  final _addedFor = <AccountKey, String>{};

  /// What was asked, in the order found.
  final _asked = <AccountKey, AskedAccount>{};

  /// The questions whose answer was read.
  final _used = <AccountKey>{};

  /// The answers of [chosen] this read did not follow, as of a question
  /// asked no more, once another is chosen again, its answer no longer
  /// one it may take: never shown as chosen, what
  /// is read being otherwise. Known once every line is read.
  Set<AccountKey> get stale => {
    for (final key in chosen.keys)
      if (!_used.contains(key)) key,
  };

  /// The line of the file being read, and its cells: a transfer's two
  /// ends of one name are one line that names it.
  var line = 0;
  LineCell? cell;

  /// The questions answered to put the lines in the one this import adds
  /// of the name ([joinAddedAnswer]).
  Set<AccountKey> get joining => {
    for (final MapEntry(:key, :value) in _asked.entries)
      if (value.answered && chosen[key] == joinAddedAnswer) key,
  };

  /// The questions not answered, in the order found: nothing of the file
  /// is read until each is.
  List<AccountQuestion> get questions {
    _settle();
    return accountQuestionsOf(book, [
      for (final MapEntry(:key, :value) in _asked.entries)
        if (!value.answered) (key, value),
    ], (id) => _noted[id]?.examples.firstOrNull);
  }

  /// Notes the accounts the line [line] of [cell] names, before any line
  /// is read. A line left out before its account is looked for is left
  /// out here too; one the book holds by its 編號
  /// asks nothing but tells what its accounts' ids
  /// are in the book.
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
        _learn(learnedKeyOf(cell, amount), [held.account]);
        _learn(learnedKeyOf(cell, received, into: true), [?held.to]);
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
      final code = keyedCurrency(currency);
      final noted = _noted[_fileKey(fileId, name, code)] ??= FileAccount(
        fileId,
        name,
        code,
      )..kind ??= kindSaid(cell, into: into);
      if (noted.lines.add(line) && noted.examples.length < 2) {
        noted.examples.add(lineExampleOf(cell, into: into));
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

  /// Notes that the file's account [key] is booked in [booked] of the
  /// book, whatever that is called now.
  void _learn(LearnedKey key, List<String> booked) {
    if (key.$1.isEmpty) return;
    for (final id in booked) {
      if (book.holdsAccount(id)) (_learned[key] ??= {}).add(id);
    }
  }

  /// What the file's account of the id [fileId], [name] and [code] is
  /// kept by: the id, unless the file gave it first to an account of
  /// another name or currency, a second account then,
  /// never merged into the first unasked.
  String _fileKey(String fileId, String name, String? code) {
    final first = _noted[fileId];
    if (first == null || first.name == name && first.currency == code) {
      return fileId;
    }
    return '$fileId\u0000$name\u0000${code ?? ''}';
  }

  /// Finds, adds or asks about every account the file gives an id, once,
  /// the whole file noted.
  void _settle() {
    if (_settled) return;
    _settled = true;
    // The book's account each account of the file was found to be that
    // is asked about: renamed since, archived, or found for another of
    // the file's accounts too; and whether found by the lines the book
    // holds, not by its id.
    final asking = <String, FoundAccount>{};
    _settleById(asking);
    _settleByLearning(asking);
    // The rest, by name and currency: the one account of the book of
    // the name for one account of the file taken before any account
    // found by its id is asked about, so never offered for it too, two
    // accounts of the file then merged unasked.
    final groups = <(String, String?), List<String>>{};
    for (final MapEntry(:key, value: noted) in _noted.entries) {
      if (_byFileAccount.containsKey(key) || asking.containsKey(key)) continue;
      (groups[(noted.name, noted.currency)] ??= []).add(key);
    }
    for (final MapEntry(key: (name, code), value: ids) in groups.entries) {
      final among = _among(name, code);
      if (among.length == 1 && ids.length == 1 && !among.single.archived) {
        _byFileAccount[ids.single] = among.single.id;
        _taken.add(among.single.id);
      }
    }
    for (final MapEntry(key: id, value: found) in asking.entries) {
      _settleFound(id, found);
    }
    for (final MapEntry(key: (name, code), value: ids) in groups.entries) {
      if (ids.any(_byFileAccount.containsKey)) continue;
      _settleGroup(name, code, ids);
    }
  }

  /// 1. An id the book has as an account of that currency, whatever it is
  /// called now, unless the book holds its lines in others only.
  void _settleById(Map<String, FoundAccount> asking) {
    final byId = <String, List<String>>{};
    for (final MapEntry(:key, value: noted) in _noted.entries) {
      if (!book.holdsAccount(noted.fileId)) continue;
      final account = book.account(noted.fileId);
      if (account.currency != (noted.currency ?? homeCode)) continue;
      (byId[noted.fileId] ??= []).add(key);
    }
    byId.forEach((id, keys) => _settleOneId(id, keys, asking));
  }

  /// Finds or asks about the file's accounts [keys] of the id [id], the
  /// book's own. Of an id the file gives two names: the one whose lines
  /// the book holds in it, else any; of those, the one of the account's
  /// name, whatever the order written; none of it, each asked.
  void _settleOneId(
    String id,
    List<String> keys,
    Map<String, FoundAccount> asking,
  ) {
    final account = book.account(id);
    final now = accountNameOf(account);
    final booked = [
      for (final k in keys)
        if (_bookedOf(_noted[k]!).contains(id)) k,
    ];
    final free = [
      for (final k in keys)
        if (_bookedOf(_noted[k]!).isEmpty) k,
    ];
    final claim = booked.isEmpty ? free : booked;
    final named = claim.where((k) => _noted[k]!.name == now).firstOrNull;
    _taken.add(id);
    // Of the account's name, the book holding none of its lines: asked
    // too, never given another account of the name unasked.
    final ask = named == null
        ? {...claim, ...free.where((k) => _noted[k]!.name == now)}
        : {named, ...booked};
    for (final key in ask) {
      if (key == named && !account.archived) {
        _byFileAccount[key] = id;
      } else {
        final shared = ask.length > 1;
        asking[key] = (account: account, learned: false, shared: shared);
      }
      // Where the lines the book holds of it are booked: its too, never
      // another account's of the file unasked.
      _taken.addAll(_bookedOf(_noted[key]!));
    }
  }

  /// 2. What the lines the book holds say: one account of the book of the
  /// account's currency, whatever it is called now, for one account of
  /// the file. Of the file's account's own name only: what lines of
  /// another name of its id say is not its. Asked about, it first, when
  /// renamed or archived; and when found for another account of the file
  /// too, by its id or by its lines, never passed over for an account of
  /// the name, nor given to a third account by its name.
  void _settleByLearning(Map<String, FoundAccount> asking) {
    final byLearning = <String, ({List<String> keys, int heldOnly})>{};
    void learnt(String id, String? key) {
      final was = byLearning[id];
      byLearning[id] = (
        keys: [...?was?.keys, ?key],
        heldOnly: (was?.heldOnly ?? 0) + (key == null ? 1 : 0),
      );
    }

    for (final MapEntry(:key, value: noted) in _noted.entries) {
      if (_byFileAccount.containsKey(key) || asking.containsKey(key)) continue;
      final kept = _bookedOf(noted);
      if (kept.isEmpty) continue;
      if (kept.length > 1 || _taken.contains(kept.single)) {
        // In more than one: asked about, each offered.
        _taken.addAll(kept);
        final account = book.account(kept.first);
        final shared = kept.length == 1;
        asking[key] = (account: account, learned: true, shared: shared);
      } else {
        learnt(kept.single, key);
      }
    }
    // An account of the file of no line but those the book holds: the
    // book's account it is booked in is its, never another's.
    for (final MapEntry(:key, value: booked) in _learned.entries) {
      if (_noted.values.any((n) => n.learnedKey == key)) continue;
      if (booked.length != 1 || _taken.contains(booked.single)) continue;
      learnt(booked.single, null);
    }
    for (final MapEntry(key: id, value: (:keys, :heldOnly))
        in byLearning.entries) {
      final account = book.account(id);
      final now = accountNameOf(account);
      final shared = keys.length + heldOnly > 1;
      _taken.add(id);
      for (final key in keys) {
        if (shared || account.archived || now != _noted[key]!.name) {
          asking[key] = (account: account, learned: true, shared: shared);
        } else {
          _byFileAccount[key] = id;
        }
      }
    }
  }

  /// The book's accounts the lines it holds of the file's account [noted]
  /// are booked in, of its currency.
  List<String> _bookedOf(FileAccount noted) => [
    for (final id in _learned[noted.learnedKey] ?? const <String>{})
      if (book.account(id).currency == (noted.currency ?? homeCode)) id,
  ];

  /// The book's accounts of [name] and [code] no id of the file is.
  List<Account> _among(String name, String? code) => [
    for (final a in _bookNamed[name] ?? const <Account>[])
      if (a.currency == (code ?? homeCode) && !_taken.contains(a.id)) a,
  ];

  /// Asks about the file's account [id], [found] to be an account of the
  /// book by its id, or by the lines the book holds, but renamed since,
  /// archived, or found for another account of the file too:
  /// it offered
  /// first, then the book's accounts the lines it holds of it are booked
  /// in and the book's of its id, then the book's others of the
  /// file's name and currency no account of the file is.
  void _settleFound(String id, FoundAccount found) {
    final noted = _noted[id]!;
    final account = found.account;
    final among = [account];
    for (final a in [
      for (final b in _bookedOf(noted)) book.account(b),
      if (book.holdsAccount(noted.fileId)) book.account(noted.fileId),
      ..._among(noted.name, noted.currency),
    ]) {
      if (a.currency != (noted.currency ?? homeCode)) continue;
      if (!among.any((o) => o.id == a.id)) among.add(a);
    }
    final now = accountNameOf(account);
    // Of lines the book holds in more than one account, none said first.
    final one = !found.learned || _bookedOf(noted).length < 2;
    _ask(
      id,
      AskedAccount(
        among,
        several: false,
        renamed: now == noted.name || !one ? null : now,
        archived: one && account.archived,
        learned: found.learned,
        shared: found.shared,
      ),
    );
  }

  /// Finds, adds or asks about the file's accounts [ids] of [name] and
  /// [code], none of them found by its id.
  void _settleGroup(String name, String? code, List<String> ids) {
    final among = _among(name, code);
    if (among.isEmpty) {
      for (final id in ids) {
        // Read before, the lines the book holds of it in no account of
        // its name and currency, as one booked by an earlier version in
        // another currency: asked among the book's of the
        // currency no account of the file is, never one added unasked.
        final noted = _noted[id]!;
        final booked = _bookedOf(noted);
        final may = (_learned[noted.learnedKey] ?? {}).isEmpty
            ? const <Account>[]
            : [
                for (final b in booked) book.account(b),
                for (final a in book.accounts)
                  if (a.currency == (code ?? homeCode) &&
                      !_taken.contains(a.id) &&
                      !booked.contains(a.id))
                    a,
              ];
        if (may.isEmpty) {
          _byFileAccount[id] = _made(name, code, id, noted.kind);
        } else {
          _ask(id, AskedAccount(may, several: false, lost: true));
        }
      }
      return;
    }
    if (among.length == 1 && ids.length == 1 && !among.single.archived) {
      _byFileAccount[ids.single] = among.single.id;
      return;
    }
    for (final id in ids) {
      _ask(id, AskedAccount(among, several: ids.length > 1));
    }
  }

  /// Asks [asked] about the file's account [id], found once answered.
  void _ask(String id, AskedAccount asked) {
    final noted = _noted[id]!;
    final key = (name: noted.name, currency: noted.currency, fileId: id);
    _asked[key] = asked
      ..lines.addAll(noted.lines)
      ..examples.addAll(noted.examples);
    if (_answer(key, asked.among) case final answer?) {
      _byFileAccount[id] = answer == addAccountAnswer
          ? _made(noted.name, noted.currency, id, noted.kind)
          : answer;
    }
  }

  /// The account a line names by [name], its amount in [currency] (null
  /// when it names none), and by the id the file gives it ([fileId], of
  /// the app's own export), as the receiving end of a transfer
  /// when [into]; null when it is asked about. An id the file gives is
  /// found as [ImportAccounts] says; a [name] alone: one account of it
  /// is it, whatever its currency (the amount then in its own), unless
  /// archived; of more, those of the amount's currency, an amount of no
  /// code the NT\$ ones only of a file writing codes; still more
  /// than one, or one archived, the person says.
  String? find(
    String name, {
    String? currency,
    String fileId = '',
    bool into = false,
  }) {
    if (name.isEmpty) return fallback;
    _settle();
    final code = keyedCurrency(currency);
    return fileId.isEmpty
        ? _findByName(name, code, into: into)
        : _findById(fileId, name, code, into: into);
  }

  String? _findById(
    String fileId,
    String name,
    String? code, {
    required bool into,
  }) {
    final key = _fileKey(fileId, name, code);
    if (_byFileAccount[key] case final id?) return id;
    if (_noted.containsKey(key)) return null;
    // A line not noted, as one read on its own: found as it is read.
    final noted = _noted[key] = FileAccount(fileId, name, code)
      ..lines.add(line);
    if (cell case final cell?) {
      noted
        ..kind = kindSaid(cell, into: into)
        ..examples.add(lineExampleOf(cell, into: into));
    }
    _settleGroup(name, code, [key]);
    return _byFileAccount[key];
  }

  String? _findByName(String name, String? code, {required bool into}) {
    final key = (name: name, currency: code, fileId: null);
    final kind = kindSaid(cell, into: into);
    // An answer to add one, kept whatever else is answered, though the
    // name be asked about no more.
    if (chosen[key] == addAccountAnswer) {
      _used.add(key);
      return _addedFor[key] ??= _made(name, code, '', kind);
    }
    final all = _named[name] ?? const <Account>[];
    // Only accounts this import adds (or none), none of the currency the
    // line names: one added in it, never the line refused.
    final added = all.every((a) => !book.holdsAccount(a.id));
    // The currency of the line's amount: of a file writing codes, one of
    // none in NT\$, never read in a foreign account's own, the book's or
    // one this import adds alike; null of a file writing none, read in
    // its account's own.
    final says = code ?? (_codes && !into ? homeCode : null);
    if (all.length == 1 &&
        !all.single.archived &&
        (says == null || all.single.currency == says || !added)) {
      return _foundUnasked(key, all.single.id);
    }
    final same = [
      for (final a in all)
        if (a.currency == (code ?? homeCode)) a,
    ];
    if (same.isEmpty) {
      if (all.isEmpty || code != null && added) {
        return _foundUnasked(key, _made(name, code, '', kind));
      }
      // Of another currency than the line's: refused, said why.
      if (says != null) return all.first.id;
    }
    final among = same.isEmpty || code == null && !_codes ? all : same;
    if (among.length == 1 && !among.single.archived) {
      return _foundUnasked(key, among.single.id);
    }
    return _askByName(key, among, into: into);
  }

  /// [id], found for [key] unasked: an answer to it is kept only when the
  /// same.
  String _foundUnasked(AccountKey key, String id) {
    final answer = chosen[key];
    if (answer == id || answer == joinAddedAnswer && _unsteady.contains(id)) {
      _used.add(key);
    }
    return id;
  }

  /// Asks which of [among] the line's name alone, [key], is: the answer,
  /// null without one.
  ///
  /// One this import adds of the name by an id made anew each read is not
  /// offered: the lines may be put in it, an answer of its own, so to add
  /// one adds one, whatever is answered before or after. Which one, as
  /// the question's first line is read.
  String? _askByName(
    AccountKey key,
    List<Account> among, {
    required bool into,
  }) {
    final offered = [
      for (final a in among)
        if (!_unsteady.contains(a.id)) a,
    ];
    final asked = _asked[key] ??= AskedAccount(
      offered,
      several: false,
      joins: among.where((a) => _unsteady.contains(a.id)).firstOrNull?.id,
    );
    if (asked.lines.add(line) && asked.examples.length < 2) {
      if (cell case final cell?) {
        asked.examples.add(lineExampleOf(cell, into: into));
      }
    }
    return switch (_answer(key, offered, joins: asked.joins != null)) {
      joinAddedAnswer => asked.joins,
      final answer => answer,
    };
  }

  /// The person's answer to [key], one of [among], to add one, or, when
  /// it [joins] one added, that; null, noted as not answered, when there
  /// is none.
  String? _answer(AccountKey key, List<Account> among, {bool joins = false}) {
    final answer = chosen[key];
    final ok =
        answer == addAccountAnswer ||
        joins && answer == joinAddedAnswer ||
        among.any((a) => a.id == answer);
    _asked[key]!
      ..among = among
      ..answered = ok;
    if (ok) _used.add(key);
    return ok ? answer : null;
  }

  /// An account named [name] added ([addedAccount]), in [code], of [kind]
  /// when the file says it; of the id [fileId] the file gives it when the
  /// book has no account of that id and it is of an account id's shape.
  String _made(String name, String? code, String fileId, AccountKind? kind) {
    final steady =
        keepableFileId(fileId) &&
        !book.holdsAccount(fileId) &&
        !made.any((a) => a.id == fileId);
    final id = steady ? fileId : _newId();
    final account = addedAccount(id, name, code, kind: kind);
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
