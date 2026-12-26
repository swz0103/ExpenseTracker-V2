import 'package:ledger_entries/model.dart' show Entry;

/// What the loans module's pages read of people paid for and loans,
/// worked out by the app from its book (`features/debts/model/debts.dart`
/// is the one place each figure is decided). Ids are accounts' ids;
/// amounts are in the account's own currency unless they say NT$.
abstract interface class DebtsReads {
  /// The open people paid for, most owed first in NT$.
  List<String> peopleOwing();

  /// What the open people owe in all, in whole NT$: the one figure 更多
  /// and 代墊與借貸 both show.
  int owedByPeople();

  /// What the open people paid back beyond what they owed, in all, in
  /// whole NT$: owed to them.
  int owedToPeople();

  /// The open loans.
  List<String> openLoans();

  /// The people and then the loans put away (封存), each by name.
  List<String> archived();

  /// What is left on the open loans in all, in whole NT$.
  int owedOnLoans();

  /// What [person] owes in all, as a positive amount or nothing.
  int owedFrom(String person);

  /// What is left on [loan], as a positive amount or nothing.
  int owedOn(String loan);

  /// How much of [loan] is paid, 0 to 1; null without its amount when
  /// taken out.
  double? paidShare(String loan);

  /// The sums paid for [person] not yet paid back, newest first, each
  /// with what is left of it.
  List<(Entry, int)> owedBy(String person);
}
