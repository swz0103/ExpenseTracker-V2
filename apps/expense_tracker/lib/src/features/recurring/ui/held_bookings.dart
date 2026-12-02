import 'package:flutter/material.dart';

import 'package:design/dialogs.dart' show confirm;
import 'package:design/feedback.dart' show showNote;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/recurring_messages.dart';

/// What the automatic booking left (D61, R5), told as the ledger opens
/// and comes back: asked once before booking the items with more than
/// one day waiting, and said once what could not be booked by itself.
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
      final ok = await confirm(
        context,
        heldTitle,
        heldConfirm,
        body: heldBody(asked, today: today),
      );
      if (ok) {
        var count = 0;
        for (final h in asked) {
          count += commands.bookDays(h.item, h.days);
        }
        if (context.mounted && count > 0) {
          showNote(context, heldBooked(count));
        }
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
