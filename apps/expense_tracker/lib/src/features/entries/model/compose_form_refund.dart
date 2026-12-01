import 'package:core/time/calendar_day.dart' show BusinessDate;
import 'package:core/foundation_values.dart' show BoardSide;
import 'package:core/fx/dated_figures.dart' show FigureOn, FoundOn;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/amount_messages.dart';
import 'compose_form.dart';

/// What a refund being written gives back of its purchase, and the worth
/// at home of a foreign entry.
extension RefundFields on ComposeForm {
  /// [home], else the refunded share of the purchase's worth (the rest of
  /// it for the refund that gives back the rest, D62), else the amount at
  /// the rate of its day (D58: that day's board, else the nearest earlier
  /// day's, else today's); null without a rate.
  int? get homeValue {
    final typed = home;
    if (typed != null) return typed;
    if (refundBeingWritten?.home case final share?) return share;
    return ledger.marketData.toHomeOn(amount, currency, date);
  }

  /// [received], else the amount at the rates of its day (D58: that
  /// day's board, else the nearest earlier day's, else today's): sent at
  /// the buying rate, received at the selling rate (review 50 3).
  int? get receivedValue =>
      received ??
      ledger.marketData.convertOn(amount, currency, toCurrency, date);

  /// What is said under [homeValue] of the rate it is worked out at; null
  /// once typed, or without a rate. A board kept for the entry's day or
  /// before it is named by its day (D58), today's as today's; a day gone
  /// by with no board kept on or before it, or only one more than
  /// `doubtfulMoveKeptDays` older (D123), is valued at today's rate only
  /// as an estimate (R5), said with why.
  String? get homeRateLine =>
      home != null ? null : _rateLine(ledger.marketData.rateOn(currency, date));

  /// What is said under [receivedValue] of the rate it is worked out at,
  /// as [homeRateLine] says it (review 50 3): into a foreign account the
  /// board's selling rate of what arrives, else the buying rate of what
  /// is sent; null once typed, or without a rate.
  String? get receivedRateLine {
    if (received != null) return null;
    final market = ledger.marketData;
    if (toCurrency == homeCode) return _rateLine(market.rateOn(currency, date));
    final selling = market.rateOn(toCurrency, date, side: BoardSide.selling);
    final into = selling != null
        ? _rateLine(selling, selling: true)
        : _rateLine(market.rateOn(toCurrency, date));
    if (currency == homeCode || into == null) return into;
    // Foreign to foreign: both rates it is worked out at, each with its
    // own day or estimate (review 67 #2).
    final from = _rateLine(market.rateOn(currency, date));
    return from == null ? into : '$currency $from · $toCurrency $into';
  }

  /// The words for a rate [found] for the entry's day: a board kept for
  /// it or before it named by its day (D58), today's as today's; a day
  /// gone by valued at today's rate is an estimate (R5, D123).
  String? _rateLine(FigureOn? found, {bool selling = false}) {
    final today = ledger.today;
    return switch (found) {
      null => null,
      // A rate kept from a board that no longer quotes it, standing in
      // for the day: its own day named, an estimate (review 67 #1).
      (
        :final figure,
        :final of?,
        found: FoundOn.today || FoundOn.todayEarlierTooOld,
      )
          when of != BusinessDate.of(today) =>
        estimatedAtKeptRate(
          figure,
          of.asUtcMidnight,
          today: today,
          selling: selling,
        ),
      (:final figure, found: FoundOn.today, of: _) =>
        date.isBefore(today)
            ? estimatedAtTodaysRate(figure, selling: selling)
            : todaysRate(figure, selling: selling),
      (:final figure, found: FoundOn.todayEarlierTooOld, of: _) =>
        date.isBefore(today)
            ? estimatedPastOldBoard(figure, selling: selling)
            : todaysRate(figure, selling: selling),
      (:final figure, :final of?, found: _)
          when ledger.marketData.history.foldedMonths.contains(of) =>
        rateOfMonthEnd(figure, of.asUtcMidnight, selling: selling),
      (:final figure, :final of?, found: _) when of != BusinessDate.of(today) =>
        rateOfDay(figure, of.asUtcMidnight, today: today, selling: selling),
      (:final figure, of: _, found: _) => todaysRate(figure, selling: selling),
    };
  }

  /// The spending the entry gives back: [refunded], or the one a refund
  /// being changed gives back; null for any other entry.
  Entry? get refundedPurchase {
    final opened = refunded;
    if (opened != null) return opened;
    final of = editing?.refundOf;
    return of == null ? null : ledger.entries.byId(of);
  }

  /// What the refund being written gives back of its purchase, as the
  /// ledger's one rule shares it (`refundShare`: its worth, split and
  /// tags, D62, D65); null when it is no refund.
  RefundShare? get refundBeingWritten {
    final original = refundedPurchase;
    if (original == null || type != EntryType.income) return null;
    return refundShare(
      original,
      amount,
      earlier: [
        for (final e in ledger.entries.refundsOf(original.id))
          if (e.id != editing?.id) e,
      ],
    );
  }
}
