// Exception to ledger words: a new book's first accounts are written as
// data, named as the person will see them.
import 'package:core/foundation_values.dart' show PublicId;
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model/account_kind.dart';

/// The accounts a new ledger starts with, each with an id of its own: a
/// cash one and a bank one, so the first entry can be written at once.
List<Account> starterAccounts() => [
  Account(PublicId.generate().value, '現金', AccountKind.cash, 0),
  Account(PublicId.generate().value, '銀行帳戶', AccountKind.bank, 0),
];
