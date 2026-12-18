import 'package:design/display/shown.dart';
import 'package:design/words/words.dart';

import '../../../core/ledger/ledger.dart' show AccountReader, ReportService;
import '../../../core/messages/flow_messages.dart';

/// What heads [day] in the record list: what it spent, or, while the
/// list is narrowed, what its listed entries earned and spent ([sums]);
/// for one [account], what came into and left it, in its currency, as
/// the balance above says it, as the [book] hides amounts or not.
/// Null when there is nothing to say.
String? dayHeadingWords(
  (ReportService, AccountReader, Shown) book,
  DateTime day,
  ({int income, int expense})? sums, {
  String? account,
}) {
  final (reports, accounts, shown) = book;
  final (income, expense) = sums == null
      ? (0, reports.spentOn(day))
      : (sums.income, sums.expense);
  final flow = account != null && sums != null;
  String money(int v) => flow
      ? shown.moneyIn(v, accounts.resolve(account).currency)
      : shown.money(v);
  final parts = [
    if (income != 0)
      '${flow ? FlowWords.inflow : Words.income} ${money(income)}',
    if (expense != 0)
      '${flow ? FlowWords.outflow : Words.expense} ${money(expense)}',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}
