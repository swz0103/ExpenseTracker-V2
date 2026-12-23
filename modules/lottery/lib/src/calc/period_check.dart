import 'package:ledger_entries/model.dart';

import 'draw_period.dart';
import 'winning_numbers.dart';

/// An invoice in the book: its [number] (`AB12345678`) and the entries
/// that carry it, one unless the spending was split.
final class LotteryInvoice {
  LotteryInvoice(this.number, Iterable<Entry> entries)
    : entries = List.unmodifiable(entries);

  final String number;
  final List<Entry> entries;

  /// The entry it is opened by.
  Entry get entry => entries.first;

  DateTime get day => entry.date;
  String get shop => entry.merchant;

  /// What was spent on it in all, in NT$.
  int get spent => entries.fold(0, (sum, e) => sum + e.spending);

  /// Its eight digits, what the numbers drawn are held against.
  String get digits => number.substring(number.length - _digits);

  static const _digits = 8;
}

/// An invoice that won, and what.
typedef Win = ({LotteryInvoice invoice, Prize prize});

/// The invoices of [entries] as [numberIn] finds their numbers, the latest
/// first, each once however many entries carry it; none dated after
/// today.
List<LotteryInvoice> invoicesOf(
  Iterable<Entry> entries,
  DateTime today, {
  required String? Function(Entry entry) numberIn,
}) {
  final byNumber = <String, List<Entry>>{};
  for (final entry in entries) {
    if (entry.type != EntryType.expense) continue;
    // The number first: few entries have one, and 更多 asks this of two
    // whole months each time it is opened.
    final number = numberIn(entry);
    if (number == null || entry.date.isAfter(today)) continue;
    byNumber.putIfAbsent(number, () => []).add(entry);
  }
  return [
    for (final MapEntry(:key, :value) in byNumber.entries)
      LotteryInvoice(key, value),
  ]..sort((a, b) {
    final byDay = b.day.compareTo(a.day);
    return byDay != 0 ? byDay : a.number.compareTo(b.number);
  });
}

/// The [invoices] of [period] held against its [numbers]: which won and
/// which did not; none told either way while there are no numbers.
final class PeriodCheck {
  PeriodCheck(this.period, this.invoices, this.numbers) {
    final numbers = this.numbers;
    if (numbers == null) return;
    final byPrize = <Prize?, List<LotteryInvoice>>{};
    for (final invoice in invoices) {
      byPrize
          .putIfAbsent(numbers.prizeOf(invoice.digits), () => [])
          .add(invoice);
    }
    lost.addAll(byPrize[null] ?? const []);
    // The largest first; the latest first among the same, as they come.
    for (final prize in Prize.values) {
      for (final invoice in byPrize[prize] ?? const <LotteryInvoice>[]) {
        wins.add((invoice: invoice, prize: prize));
      }
    }
  }

  final DrawPeriod period;
  final List<LotteryInvoice> invoices;
  final WinningNumbers? numbers;

  final wins = <Win>[];
  final lost = <LotteryInvoice>[];

  bool get isChecked => numbers != null;

  /// What they won in all, before tax.
  int get won => wins.fold(0, (sum, win) => sum + win.prize.pays);
}
