import 'package:ledger_loans/ledger_loans.dart';

import '../../../core/ledger/ledger.dart';
import 'debts.dart' as debts;

/// People paid for and loans as the loans module's pages read them
/// ([DebtsReads]), worked out over the book's [accounts], [balances]
/// and [reports] by `debts.dart`, the one place each of these figures is
/// decided.
final class LedgerDebts implements DebtsReads {
  const LedgerDebts({
    required this.accounts,
    required this.balances,
    required this.reports,
  });

  final AccountReader accounts;
  final BalanceService balances;
  final ReportService reports;

  @override
  List<String> peopleOwing() => [
    for (final a in debts.peopleOwing(accounts, balances)) a.id,
  ];

  @override
  int owedByPeople() => debts.owedByPeople(accounts, balances);

  @override
  int owedToPeople() => debts.owedToPeople(accounts, balances);

  @override
  List<String> openLoans() => [for (final a in debts.openLoans(accounts)) a.id];

  @override
  List<String> archived() => [
    for (final a in debts.archivedDebts(accounts)) a.id,
  ];

  @override
  int owedOnLoans() => debts.owedOnAll(balances, debts.openLoans(accounts));

  @override
  int owedFrom(String person) =>
      debts.owedFrom(balances, accounts.resolve(person));

  @override
  int owedOn(String loan) => debts.owedOn(balances, accounts.resolve(loan));

  @override
  double? paidShare(String loan) =>
      debts.paidShare(balances, accounts.resolve(loan));

  @override
  List<(Entry, int)> owedBy(String person) => reports.owedBy(person);
}
