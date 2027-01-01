// Exception to ledger words: the built-in account of 過往投資 has a name, as
// the archived one of missingAccountId has.
// Exception to shared words: the ledger draws nothing, so it names it itself.
import 'package:ledger_accounts/model/account.dart';
import 'package:ledger_entries/model.dart';

/// The account 過往投資 is kept on ([pastInvestmentsId]): built in, so it
/// is never written to the book nor listed, and its balance is no one's
/// money. An older version, which does not know it, would show a bank
/// account named by the id with what the shares cost, not counted either.
const pastInvestments = Account(
  pastInvestmentsId,
  '過往投資',
  AccountKind.bank,
  0,
  inNetWorth: false,
);
