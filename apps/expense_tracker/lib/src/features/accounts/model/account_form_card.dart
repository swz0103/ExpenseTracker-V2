import 'dart:math' show max;

import 'package:core/foundation_values.dart' show Currency;
import 'package:core/money/amount_parser.dart';
import 'package:design/display/amount.dart' show amountIn;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/account_messages.dart';
import '../../../core/messages/amount_messages.dart';
import 'account_form.dart';

/// A card's own fields of the account form: its limit, the fours of its
/// number, and how much of what it owed when added its last bill asks.
extension CardFields on AccountForm {
  /// What is wrong with the card's credit limit as typed: 80,000 and
  /// 80000.0 are 80,000, but 8萬 or 1.234,5 is not a limit, and is said
  /// so rather than kept as no limit. Null when it is fine or left empty.
  String? get limitProblem => card ? typedProblem(_limitTyped) : null;

  /// The card's credit limit as typed; null when left empty or not a
  /// limit ([limitProblem]).
  int? get typedLimit => card ? _limitTyped.minorOrNull : null;

  /// What is wrong with the card's last fours as typed; null when each is
  /// four digits, or left empty.
  String? get lastFourProblem => card && LastFour.readAll(lastFour) == null
      ? AccountWords.lastFourShort
      : null;

  /// The card's last fours as typed; none when left empty, not four digits
  /// each ([lastFourProblem]) or not a card.
  List<String> get typedFours =>
      (card ? LastFour.readAll(lastFour) : null) ?? const [];

  AmountResult get _limitTyped =>
      parseAmount(limit, scale: Currency.scaleOf(homeCode));

  /// The card as the book keeps it; null for one being added, or an
  /// account of another kind becoming a card.
  Account? get _kept => switch (old) {
    final old? when old.kind == AccountKind.card => old,
    _ => null,
  };

  /// The last bill of the card as the form stands: its first and last day
  /// and when it must be paid. One kept bills by the days it has, which
  /// new ones only change from the next close.
  (DateTime, DateTime, DateTime) get _lastBill {
    final statements = ledger.statementService;
    return switch (_kept) {
      final kept? => statements.statement(kept),
      null => ledger.billing.closedBy(
        Account('', '', AccountKind.card, 0, closingDay: closing, dueDay: due),
        statements.closedBy,
      ),
    };
  }

  /// The day the last bill closed.
  DateTime get billClosed => _lastBill.$2;

  /// The card's opening as saving would keep it: 目前欠款 on a card with no
  /// records, 期初欠款 on one with some.
  int get _openingAhead {
    final before = old;
    if (before == null) return typedBalance ?? 0;
    return (opensApart ? typedOpening : typedBalance) ?? before.opening;
  }

  /// What was owed when the card was added, as the form stands.
  int get _debt => max(0, -_openingAhead);

  /// What the last bill would still ask had all of [_debt] been on it.
  int get _mostBilled => switch (_kept) {
    final kept? => max(
      0,
      ledger.statementService.owedFromClose(kept) +
          kept.opening -
          _openingAhead,
    ),
    null => _debt,
  };

  /// The least the last bill asks: what is on it by its own purchases.
  int get _leastBilled => max(0, _mostBilled - _debt);

  /// Whether 本期應繳 is asked: on a card that owed something when added,
  /// until it has records older than its last bill, by when that debt is
  /// long billed.
  bool get asksBill {
    if (!card || _mostBilled == 0 || _debt == 0) return false;
    final kept = _kept;
    if (kept == null) return true;
    // Exception to as-of-today: the card's first record, whatever its day.
    final own = ledger.entries.ofAccount(kept.id);
    return own.isEmpty || !own.first.date.isBefore(_lastBill.$1);
  }

  /// How much of [_debt] is on no bill yet: what is left of it beside the
  /// bill typed. Left alone, as the card keeps it; and of a card being
  /// added, all of it once the last bill's day to pay has gone, as that
  /// bill is paid by then, else none.
  int get _unbilled {
    final debt = _debt;
    final typed = bill;
    if (typed != null) return (_mostBilled - typed).clamp(0, debt);
    final kept = _kept;
    if (kept == null) {
      final (_, _, due) = _lastBill;
      final paid = ledger.today.isAfter(payByOf(due).value.asUtcMidnight);
      return paid ? debt : 0;
    }
    final part = ledger.statementService.openedSince(kept);
    return part == 0 ? 0 : (part + kept.opening - _openingAhead).clamp(0, debt);
  }

  /// What the last bill still asks, as typed or worked out.
  int get billShown => bill ?? max(0, _mostBilled - _unbilled);

  /// What is wrong with the bill typed: more than is owed, or less than
  /// the card's own purchases on it. Null when it is fine or not asked.
  String? get billProblem {
    final typed = bill;
    if (typed == null || !asksBill) return null;
    final (least, most) = (_leastBilled, _mostBilled);
    return typed < least || typed > most
        ? AccountWords.billBetween(
            amountIn(least, homeCode),
            amountIn(most, homeCode),
          )
        : null;
  }

  /// The part of the opening the card keeps as not billed, from today
  /// unless it was before; as it was where the form does not ask.
  ({int owed, DateTime on})? get unbilledOpening {
    if (!card) return null;
    final before = _kept?.unbilledOpening;
    if (!asksBill) return before;
    final owed = _unbilled;
    if (owed == 0) return null;
    final since = before != null && before.on.isAfter(billClosed);
    return (owed: owed, on: since ? before.on : ledger.today);
  }
}
