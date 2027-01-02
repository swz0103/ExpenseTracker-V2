import 'dart:math' show min;

import 'package:flutter/material.dart';

import 'package:design/dialogs.dart' show ChoiceTone, DialogBlock, DialogChoice;
import 'package:design/keys.dart';
import 'package:design/components/panels.dart' show showPanel;
import 'package:design/words/words.dart';
import 'package:design/feedback.dart' show showNote;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/recurring_messages.dart';

/// What the automatic booking left, told as the ledger opens
/// and comes back: asked once before booking the items with more than
/// one day waiting, or one from before its schedule changed, and said
/// once what could not be booked by itself.
final class HeldBookings {
  HeldBookings({required this.notice});

  /// Tells what could not be booked by itself: a title and the words.
  final Future<void> Function(String title, String text) notice;

  /// What was told already, so coming back does not ask again about the
  /// same days.
  final _told = <String>{};

  /// Tells in [context] how many days were [booked] by themselves, then
  /// [held]: the question first, booked through [commands] once confirmed,
  /// then [notice] with what could not be booked by itself.
  Future<void> tell(
    BuildContext context,
    RecurringCommands commands,
    int booked,
    List<HeldBooking> held, {
    DateTime? today,
  }) async {
    if (booked > 0) showNote(context, autoBooked(booked));
    final fresh = [
      for (final h in held)
        if (_told.add('${h.item.id}:${h.days.length}:${h.days.first}')) h,
    ];
    final asked = [
      for (final h in fresh)
        if (h.confirmable) h,
    ];
    final refused = [
      for (final h in fresh)
        if (!h.confirmable) h,
    ];
    if (asked.isNotEmpty && context.mounted) {
      final answer = await _ask(context, asked, today);
      final waiting = asked.fold(0, (sum, h) => sum + h.days.length);
      if (answer == _Answer.book) {
        // Booked at once, at most [RecurringCommands.bookedAtOnce] a
        // time; those past it are asked again next time, and those within
        // it refused (no rate for the day) are not.
        var count = 0;
        var left = 0;
        var refused = 0;
        for (final h in asked) {
          final booked = commands.bookDays(h.item, h.days);
          final tried = min(h.days.length, RecurringCommands.bookedAtOnce);
          count += booked;
          refused += tried - booked;
          left += h.days.length - tried;
        }
        if (context.mounted && (count > 0 || left > 0 || refused > 0)) {
          showNote(context, heldBooked(count, left: left, refused: refused));
        }
      } else if (answer == _Answer.skip) {
        for (final h in asked) {
          commands.skipAll(h.item, h.days);
        }
        if (context.mounted) showNote(context, heldSkipped(waiting));
      }
    }
    if (refused.isNotEmpty && context.mounted) {
      await notice(
        heldRefusedTitle,
        refused.map((h) => heldLine(h, today: today)).join('\n'),
      );
    }
  }
}

/// The answers to [heldTitle].
enum _Answer { book, skip }

/// Asks [heldTitle] over [heldBody]: 全部入帳, 全部略過, or neither.
Future<_Answer?> _ask(
  BuildContext context,
  List<HeldBooking> held,
  DateTime? today,
) => showPanel<_Answer>(
  context,
  (context) => DialogBlock(
    title: heldTitle(held),
    body: heldBody(held, today: today),
    choices: [
      DialogChoice(
        Words.cancel,
        key: Keys.confirmCancel,
        onTap: () => Navigator.of(context).pop(),
      ),
      DialogChoice(
        heldSkipAll,
        key: Keys.heldSkipAll,
        onTap: () => Navigator.of(context).pop(_Answer.skip),
      ),
      DialogChoice(
        heldConfirm,
        key: Keys.confirm,
        tone: ChoiceTone.main,
        onTap: () => Navigator.of(context).pop(_Answer.book),
      ),
    ],
  ),
);
