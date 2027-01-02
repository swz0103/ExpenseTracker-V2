import 'dart:math' show max;

import '../model/entry.dart';
import '../model/past_investments.dart';

/// Whether the book's [e] is the trade a broker tells of: the same way,
/// [day] and [shares], for the same [amount] but for a hundredth of it, as
/// one typed with its fee in the price or a rounded price is. One whose
/// day was not remembered is told by its shares and amount.
bool isTradeTold(
  Entry e, {
  required bool sell,
  required DateTime day,
  required int shares,
  required int amount,
}) =>
    e.type == (sell ? EntryType.sell : EntryType.buy) &&
    (e.isUndated || e.date == day) &&
    e.shares == shares &&
    (e.amount - amount).abs() * 100 <= max(100, amount);
