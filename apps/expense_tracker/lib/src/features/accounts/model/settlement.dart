import '../../../core/ledger/ledger.dart';
import '../../../core/messages/flow_messages.dart';

/// The transfer [id] that settles [account] before it is archived: what
/// is left in [balances] once what is dated ahead has come moves to
/// [into], or a debt is paid from it, on the day of the last entry dated
/// ahead or today when none is (D120).
Entry settlementOf(
  BalanceService balances,
  Account account,
  String into, {
  required String id,
}) {
  final left = balances.finalBalance(account.id);
  return TransferDrafts.between(
    id: id,
    date: balances.lastDayAhead(account.id),
    amount: left.abs(),
    from: left > 0 ? account.id : into,
    note: SettleWords.settling(account.name),
    to: left > 0 ? into : account.id,
  );
}
