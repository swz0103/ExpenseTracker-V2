import 'package:flutter/material.dart';
import 'package:design/display/amount.dart';
import 'package:design/design_system.dart';

import '../core/ledger/ledger.dart';
import '../core/messages/shell_messages.dart';
import '../core/widgets/shown_amounts.dart';

/// Says [saved] is kept, with what a sale [made] when it made anything.
///
/// A new entry comes with 復原, which takes it away again (to 最近刪除,
/// as a deleted one goes), and [again]: 再記一筆 for a spending or
/// income, doing [onAgain]; 查看 otherwise, doing [onLook]. One changed
/// has 查看 alone: what it was before is not kept to go back to.
void tellKept(
  BuildContext context,
  Ledger ledger,
  Entry saved, {
  required bool updated,
  required bool again,
  int? made,
  required VoidCallback onAgain,
  required VoidCallback onLook,
}) {
  final note = ShellWords.kept(
    updated: updated,
    realized: made == null || made == 0 ? null : ledger.orDots(signed(made)),
  );
  final spoken = made == null
      ? null
      : ledger.readAloud(note, made, sense: AmountSense.gain);
  final action = again ? ShellWords.recordAgain : ShellWords.look;
  final onAction = again ? onAgain : onLook;
  if (updated) {
    showNote(context, note, spoken: spoken, action: action, onAction: onAction);
    return;
  }
  showUndo(
    context,
    note,
    () => ledger.entryCommands.removeAll({
      for (final e in ledger.entryQueryService.groupOf(saved)) e.id,
    }),
    spoken: spoken,
    again: action,
    onAgain: onAction,
  );
}

/// A new entry like [saved], for 再記一筆: its category, account, merchant,
/// amount and tags, on [today], without its note, receipt or instalments.
Entry sameAgain(Entry saved, DateTime today) => Entry(
  id: '',
  date: today,
  type: saved.type,
  amount: saved.amount,
  account: saved.account,
  category: saved.category,
  merchant: saved.merchant,
  tags: saved.tags,
  parts: saved.parts,
  home: saved.home,
);
