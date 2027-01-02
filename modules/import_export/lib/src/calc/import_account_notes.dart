import 'package:core/money/typed_text.dart' show plainText;
import 'package:domain/data_exchange.dart' show ExchangeColumn;
import 'package:domain/credit_cards.dart' show CardSchedule;
import 'package:ledger_entries/model.dart';
import 'package:ledger_accounts/model.dart';

import '../model/import_book.dart';
import 'import.dart' show AccountKey, AccountQuestion, LineExample;
import 'exchange_cells.dart' show accountKindOf;
import 'import_examples.dart';
import 'import_lines.dart' show LineCell, accountKindNamed;

/// What an account of the book is called, as a file's account is
/// compared with it: its plain text, of no space before or after, as a
/// file's cells are read.
String accountNameOf(Account account) => plainText(account.name).trim();

/// An account of [id] named [name] an import adds: of the [kind] the file
/// says, else the one its name does; kept in [code], the currency the
/// line's amount names, else in NT\$. A card or a loan is kept in NT\$
/// only, so one named in another currency is made a bank account.
Account addedAccount(
  String id,
  String name,
  String? code, {
  AccountKind? kind,
}) {
  final currency = code ?? homeCode;
  final named = kind ?? accountKindNamed(name);
  final made = currency != homeCode && named.isDebt ? AccountKind.bank : named;
  final card = made == AccountKind.card;
  return Account(
    id,
    name,
    made,
    0,
    currency: currency,
    closingDay: card ? CardSchedule.defaultClosingDay : null,
    dueDay: card ? CardSchedule.defaultDueDay : null,
  );
}

/// [currency] as a question is kept by: null for NT\$, written or not.
String? keyedCurrency(String? currency) =>
    currency == homeCode ? null : currency;

/// The book's account an account of the file is found to be that is
/// asked about, whether found by the lines the book holds, and whether
/// found for another account of the file too.
typedef FoundAccount = ({Account account, bool learned, bool shared});

/// [accounts] by what each is called ([accountNameOf]).
Map<String, List<Account>> accountsByName(List<Account> accounts) {
  final named = <String, List<Account>>{};
  for (final a in accounts) {
    (named[accountNameOf(a)] ??= []).add(a);
  }
  return named;
}

/// Whether [id], an id a file gives an account or an entry, may be the
/// id of one added: of letters, digits, `-` and `_`, 64 at most (the
/// app's own are UUIDs), so never one an id made of another's could be
/// read as, as `X:instalments` once was, nor a path
/// or a few thousand characters kept in every index.
bool keepableFileId(String id) => _idShape.hasMatch(id);
final _idShape = RegExp(r'^[0-9A-Za-z_-]{1,64}$');

/// The questions [open], as the preview asks them of [book]: each
/// account offered told by its latest entry, or, of one an import adds,
/// its first line in the file ([firstOf]).
List<AccountQuestion> accountQuestionsOf(
  ImportBook book,
  List<(AccountKey, AskedAccount)> open,
  LineExample? Function(String id) firstOf,
) {
  final latest = accountExamplesOf(book, [
    for (final (_, a) in open) ...a.among,
  ], firstOf);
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
        renamed: a.renamed,
        archived: a.archived,
        learned: a.learned,
        shared: a.shared,
        lost: a.lost,
        joins: a.joins != null,
      ),
  ];
}

/// What a file's account is known by as the lines the book holds are
/// learnt from: the id the file gives it, its name,
/// and the currency the line writes ([keyedCurrency]), as what NT\$ lines
/// say is not what a US\$ account of the same id and name has.
typedef LearnedKey = (String fileId, String name, String? code);

/// The [LearnedKey] of the account the line of [cell] names, its 轉入
/// account if [into], the line writing [code].
LearnedKey learnedKeyOf(LineCell cell, String? code, {bool into = false}) => (
  cell(into ? ExchangeColumn.intoId : ExchangeColumn.accountId),
  cell(into ? ExchangeColumn.into : ExchangeColumn.account),
  keyedCurrency(code),
);

/// The kind the line of [cell] says its account is of, its 轉入 account if
/// [into]; null when it says none, or there is no line.
AccountKind? kindSaid(LineCell? cell, {bool into = false}) {
  final column = into ? ExchangeColumn.intoKind : ExchangeColumn.accountKind;
  return accountKindOf(column.cell.read(cell?.call(column) ?? ''));
}

/// What a file says of an account it gives an id: the id [fileId], its
/// [name], the [currency] of its amounts (null for NT\$), its [kind] when
/// a line says it, and its lines read.
final class FileAccount {
  FileAccount(this.fileId, this.name, this.currency);

  final String fileId;
  final String name;
  final String? currency;
  AccountKind? kind;
  final lines = <int>{};
  final examples = <LineExample>[];

  LearnedKey get learnedKey => (fileId, name, currency);
}

/// A question about an account of a file: the accounts it may be, the
/// lines that name it, the first of them, and whether answered; of an
/// account found by its id, or by the lines the book holds when
/// [learned], what the book calls it now when [renamed], whether
/// [archived], and whether another account of the file is found to be
/// it too ([shared]); [lost] when the lines
/// the book holds of it are in no account it may be; the
/// account an import adds that the lines may be put in ([joins]).
final class AskedAccount {
  AskedAccount(
    this.among, {
    required this.several,
    this.renamed,
    this.archived = false,
    this.learned = false,
    this.shared = false,
    this.lost = false,
    this.joins,
  });

  List<Account> among;
  final bool several;
  final String? renamed;
  final bool archived;
  final bool learned;
  final bool shared;
  final bool lost;
  final String? joins;
  final lines = <int>{};
  final examples = <LineExample>[];
  var answered = false;
}
