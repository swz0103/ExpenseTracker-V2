import 'package:design/words/words.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/flow_messages.dart';
import '../../../core/widgets/shown_amounts.dart';

/// What heads [day] in the record list: what it spent, or, while the
/// list is narrowed, what its listed entries earned and spent ([sums]);
/// for one [account], what came into and left it, in its currency, as
/// the balance above says it. Null when there is nothing to say.
String? dayHeadingWords(
  Ledger ledger,
  DateTime day,
  ({int income, int expense})? sums, {
  String? account,
}) {
  final (income, expense) = sums == null
      ? (0, ledger.reportService.spentOn(day))
      : (sums.income, sums.expense);
  final flow = account != null && sums != null;
  String money(int v) => flow
      ? ledger.moneyIn(v, ledger.account(account).currency)
      : ledger.money(v);
  final parts = [
    if (income != 0)
      '${flow ? FlowWords.inflow : Words.income} ${money(income)}',
    if (expense != 0)
      '${flow ? FlowWords.outflow : Words.expense} ${money(expense)}',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}
