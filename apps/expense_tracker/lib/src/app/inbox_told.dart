import 'dart:async';

import 'package:design/dialogs.dart';
import 'package:design/display/amount.dart';
import 'package:design/feedback.dart';
import 'package:flutter/widgets.dart';
import 'package:ledger_captures/ledger_captures.dart' show CaptureWords;

import '../core/ledger/ledger.dart';
import '../core/messages/shell_messages.dart';
import '../core/messages/usual_name.dart';
import '../features/captures/model/self_booked.dart';
import '../features/reminders/model/inbox_apply.dart';

/// Tells what the inbox booked in [ledger], and what it could not, listed
/// once.
void tellInbox(BuildContext context, Ledger ledger, InboxOutcome outcome) {
  final booked = countOf(outcome.booked, CountUnit.entries);
  if ((outcome.recorded, outcome.takeBack) case (final all, final undo?)) {
    showUndo(
      context,
      ShellWords.inboxRecorded(
        all.length == 1
            ? usualName(
                all.single,
                currency: ledger.account(all.single.account).currency,
                hidden: ledger.amounts.hidden,
              )
            : countOf(all.length, CountUnit.entries),
        outcome.booked > 0 ? booked : null,
      ),
      undo,
    );
  } else if (outcome.booked > 0) {
    showNote(context, ShellWords.inboxBooked(booked));
  }
  if (outcome.review.isEmpty) return;
  unawaited(tell(context, ShellWords.inboxHeading, outcome.review.join('\n')));
}

/// Tells how many purchases were [booked] by themselves (刷卡自動入帳),
/// with 復原; behind the note showing, as no one asked for it just now.
void tellSelfBooked(BuildContext context, SelfBooked booked) => showUndo(
  context,
  CaptureWords.didBookSelf(booked.count),
  booked.undo,
  waits: true,
);
