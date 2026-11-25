import '../ledger/ledger.dart';
import '../../../design_system/display/amount.dart';

/// The instalment counts the entry form offers, 0 for 不分期: up to the
/// write rules' [maxInstallments], so the form never offers a count the
/// ledger would refuse, nor stops short of one it keeps (D11).
const installmentChoices = [0, 3, 6, 12, 24, 30, 36, 48, maxInstallments];

/// How [total] paid in [count] instalments is written, each amount as
/// [money] writes it: 「3 期 · 每期 3,000」, or when it does not divide
/// evenly, with the remainder where the bank puts it, 「3 期 · 首期 3,335，
/// 其後每期 3,333」.
String installmentPlan(
  int total,
  int count, {
  String Function(int amount) money = groupDigits,
}) {
  final amounts = installmentAmounts(total, count);
  final (first, rest) = (amounts.first, amounts.last);
  return first == rest
      ? '${countOf(count, CountUnit.periods)} · 每期 ${money(rest)}'
      : '${countOf(count, CountUnit.periods)} · 首期 ${money(first)}，其後每期 ${money(rest)}';
}

/// A card's instalment row: what the next statement bills of a purchase,
/// as [amount] writes it, refunds taken off (review 48 #3).
String nextInstalment(String amount) => '下期 $amount';
