import 'package:flutter/material.dart';
import 'package:design/display/amount.dart';
import 'package:design/design_system.dart';
import 'package:ledger_captures/ledger_captures.dart' show CaptureWords;

import '../core/ledger/ledger.dart';
import '../core/messages/shell_messages.dart';
import '../core/widgets/entry_tile.dart' show deleteEntries;
import '../core/widgets/shown_amounts.dart';

/// Says [saved] is kept, with what a sale [made] when it made anything.
///
/// A new entry comes with 復原, which takes it away again (to 最近刪除,
/// as a deleted one goes), and [again]: 再記一筆 for a spending or
/// income, doing [onAgain]; 查看 otherwise, doing [onLook]. One changed
/// has 查看 alone: what it was before is not kept to go back to.
///
/// One written of a purchase in 通知匣 is marked booked there.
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
  List<Entry> group() => ledger.entryQueryService.groupOf(saved);
  // One from 通知匣 is done with there, and waits there again once undone:
  // it has no need of the trash.
  // Exception to undo rule: told as one with the entry, just below.
  final settled = ledger.captureCommands.settle({
    for (final e in group()) e.id,
  });
  showUndo(
    context,
    note,
    () {
      if (settled == null) {
        ledger.entryCommands.removeAll({for (final e in group()) e.id});
      } else if (ledger.entryCommands.takeBack(group())) {
        settled();
      }
    },
    spoken: spoken,
    again: action,
    onAgain: onAction,
  );
}

/// Takes [gone] away as the person asked in its form, told with 復原: an
/// entry to 最近刪除; a purchase of 通知匣, in no book yet, is left out.
void tellGone(BuildContext context, Ledger ledger, Entry gone) {
  final heard = ledger.captures.ofEntry(gone.id);
  if (heard == null || ledger.entries.byId(gone.id) != null) {
    deleteEntries(context, ledger, [gone]);
    return;
  }
  // Exception to undo rule: told as one, just below.
  final undo = ledger.captureCommands.ignore([heard.id]);
  if (undo != null) showUndo(context, CaptureWords.didSkip(1), undo);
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
