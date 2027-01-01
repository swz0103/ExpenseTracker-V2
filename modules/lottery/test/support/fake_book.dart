import 'package:core/foundation_values.dart'
    show HolidayCalendar, YearMonth, taiwanHolidays;
import 'package:flutter/foundation.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_lottery/src/calc/draw_period.dart';
import 'package:ledger_lottery/src/calc/period_check.dart';
import 'package:ledger_lottery/src/calc/winning_numbers.dart';
import 'package:ledger_lottery/src/model/lottery_book.dart';

/// September and October 2026, drawn on 25 November; looked at on 22
/// December.
final autumn = DrawPeriod(YearMonth(2026, 9));
final today = DateTime.utc(2026, 12, 22);

/// The numbers the ministry drew for it.
final autumnNumbers = WinningNumbers(
  special: '97606522',
  grand: '76160702',
  first: const ['02096005', '28745017', '76740352'],
);

var _serial = 0;

/// Spending on the invoice [number], on [day] of [month] in 2026; its note
/// is the number.
Entry bought(
  String number, {
  int month = 9,
  int day = 1,
  int amount = 100,
  String shop = '',
  EntryType type = EntryType.expense,
}) => Entry(
  id: 'e${_serial++}',
  date: DateTime.utc(2026, month, day),
  type: type,
  amount: amount,
  account: 'cash',
  category: '飲食',
  note: number,
  merchant: shop,
);

String? numberOf(Entry entry) => entry.note.isEmpty ? null : entry.note;

/// A book of [entries], with the [numbers] kept; what is asked of the
/// download is noted in [asked].
final class FakeBook extends ChangeNotifier implements LotteryBook {
  FakeBook(this.entries, {Map<DrawPeriod, WinningNumbers>? numbers, this.day})
    : numbers = numbers ?? {autumn: autumnNumbers};

  final List<Entry> entries;
  final Map<DrawPeriod, WinningNumbers> numbers;

  /// The day it is; [today] unless given.
  final DateTime? day;

  final List<String> asked = [];

  @override
  HolidayCalendar holidays = taiwanHolidays;

  @override
  bool canFetch = true;

  @override
  bool fetching = false;

  @override
  String? problem;

  void changed() => notifyListeners();

  @override
  List<LotteryInvoice> invoicesIn(DrawPeriod period) => invoicesOf(
    entries.where((e) => DrawPeriod.of(e.date) == period),
    day ?? today,
    numberIn: numberOf,
  );

  @override
  WinningNumbers? numbersOf(DrawPeriod period) => numbers[period];

  @override
  DrawPeriod? get earliest =>
      numbers.isEmpty ? null : (numbers.keys.toList()..sort()).first;

  @override
  Future<void> fetch({bool force = false}) async {
    asked.add(force ? 'fetch now' : 'fetch');
  }

  @override
  void type(DrawPeriod period, WinningNumbers typed) {
    numbers[period] = typed;
    asked.add('typed $period');
    notifyListeners();
  }
}
