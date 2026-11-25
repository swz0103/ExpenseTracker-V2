import 'package:flutter/material.dart';

import '../../../core/design_system/dialogs.dart';
import '../../../../design_system/display/amount.dart';
import '../../../core/design_system/theme.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/ledger/ledger.dart';
import '../../../core/widgets/calculator.dart';
import '../../../core/widgets/problem_note.dart';
import '../model/reconcile.dart';
import '../../../core/formatting/words.dart';
import '../../../core/messages/flow_messages.dart';

/// 對帳: asks what [account] holds (or, for a card or loan, owes) as the
/// bank or the wallet shows it, and records the difference as an
/// adjustment dated today, once the person agrees.
Future<void> reconcileAccount(
  BuildContext context,
  Ledger ledger,
  Account account,
) async {
  final debt = account.kind.isDebt;
  final book = shownBalance(ledger.balanceService, account);
  final counted = await showCalculator(
    context,
    title: debt ? '實際欠款' : '實際餘額',
    initial: book,
    color: AppColors.accent,
  );
  if (counted == null || !context.mounted) return;
  final entry = reconcile(
    ledger.balanceService,
    account,
    counted,
    id: ledger.newId(),
    today: ledger.today,
  );
  if (entry == null) {
    showNote(context, '帳上金額一致，不用調整');
    return;
  }
  final spent = entry.type == EntryType.expense;
  final ok = await confirm(
    context,
    '記一筆「$reconcileNote」${spent ? Words.expense : Words.income}'
        '（${entry.category}）？',
    '記下',
    body: FlowWords.reconcileGap(
      amountIn(book, account.currency),
      amountIn(counted, account.currency),
      amountIn(entry.amount, account.currency),
    ),
  );
  if (!ok || !context.mounted) return;
  if (!refusalShown(context, () => ledger.entryCommands.add(entry))) return;
  final note =
      '已記下對帳調整 ${spent ? '−' : '+'}${amountIn(entry.amount, account.currency)}';
  showNote(
    context,
    note,
    spoken: readOut(
      note,
      entry.amount,
      currency: account.currency,
      sense: spent ? AmountSense.spending : AmountSense.income,
    ),
  );
}
