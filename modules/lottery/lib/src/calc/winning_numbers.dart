import 'package:core/foundation_values.dart' show YearMonth, rocYearOffset;

import '../model/words.dart';
import 'draw_period.dart';

/// The prizes an invoice's eight digits can win, the largest first: the
/// last [digits] of them are the same as a number drawn, for what it [pays].
/// The cloud invoices' own prizes are drawn apart, from lists of
/// thousands, and are not among them.
///
/// Last checked: 2027-01-02. Next check: 2027-12-01. Source: the notes under
/// each period's numbers, such as 財政部稅務入口網「115年07~08月統一發票中獎
/// 號碼」: https://www.etax.nat.gov.tw/etw-main/ETW183W2_11507/
enum Prize {
  special(10000000, 8),
  grand(2000000, 8),
  first(200000, 8),
  second(40000, 7),
  third(10000, 6),
  fourth(4000, 5),
  fifth(1000, 4),
  sixth(200, 3);

  const Prize(this.pays, this.digits);

  /// What it pays, in NT$, before tax.
  final int pays;

  /// How many digits from the end are the same.
  final int digits;

  /// Whether tax is held back from it: from 三獎 up.
  bool get isTaxed => pays >= third.pays;

  /// Whether stamp duty is paid on it: from 五獎 up.
  bool get isStamped => pays >= fifth.pays;

  /// Whether the convenience stores and supermarkets pay it out: 五獎 and
  /// 六獎; a larger one only a bank does.
  bool get isPaidInShops => pays <= fifth.pays;
}

/// The numbers drawn for a period: one 特別獎, one 特獎, and those of 頭獎,
/// whose last digits win 二獎 to 六獎.
final class WinningNumbers {
  WinningNumbers({
    required this.special,
    required this.grand,
    required Iterable<String> first,
    this.typed = false,
  }) : first = List.unmodifiable(first);

  final String special;
  final String grand;
  final List<String> first;

  /// Typed in by the person, not the ministry's own: put right by the
  /// next download.
  final bool typed;

  /// What a number drawn looks like.
  static final _number = RegExp(r'^\d{8}$');

  static bool isNumber(String text) => _number.hasMatch(text);

  /// Whether every one of them is a number, with one at least for 頭獎.
  bool get isWhole =>
      first.isNotEmpty && [special, grand, ...first].every(isNumber);

  /// What the invoice number [digits] (its eight digits) wins; the
  /// largest when it comes to more than one, as only one is paid; null
  /// for none.
  Prize? prizeOf(String digits) {
    if (digits == special) return Prize.special;
    if (digits == grand) return Prize.grand;
    for (final prize in Prize.values.skip(2)) {
      final end = digits.substring(digits.length - prize.digits);
      if (first.any((number) => number.endsWith(end))) return prize;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is WinningNumbers &&
      other.special == special &&
      other.grand == grand &&
      other.typed == typed &&
      other.first.join(',') == first.join(',');

  @override
  int get hashCode => Object.hash(special, grand, typed, first.join(','));
}

/// The numbers in the ministry's feed [text] (`invoice.xml`), by period:
/// each `<item>` is titled 「115年 09~10月」, in the years of the Republic,
/// and says 特別獎, 特獎 and 頭獎 with their numbers. An item that does not
/// read so is left out, never guessed.
Map<DrawPeriod, WinningNumbers> readNumbersFeed(String text) {
  final read = <DrawPeriod, WinningNumbers>{};
  for (final item in _item.allMatches(text)) {
    final words = item.group(1)!;
    final title = _title.firstMatch(words);
    if (title == null) continue;
    final month = _monthOf(title);
    if (month == null) continue;
    final numbers = WinningNumbers(
      special: _after(FeedWords.special, words).firstOrNull ?? '',
      grand: _after(FeedWords.grand, words).firstOrNull ?? '',
      first: _after(FeedWords.first, words),
    );
    if (numbers.isWhole) read[DrawPeriod(month)] = numbers;
  }
  return read;
}

/// The first month [title] names, when it and the one after are a period.
YearMonth? _monthOf(RegExpMatch title) {
  final [year, from, to] = [
    for (final part in title.groups(const [1, 2, 3])) int.tryParse(part!) ?? 0,
  ];
  if (from.isEven || from > 11 || to != from + 1) return null;
  return YearMonth(year + rocYearOffset, from);
}

final _item = RegExp('<item>(.*?)</item>', dotAll: true);
final _title = RegExp(FeedWords.months);

/// The numbers written after [name] and its colon, up to the end of its
/// paragraph.
List<String> _after(String name, String words) {
  final line = RegExp('$name[：:]([^<]*)').firstMatch(words)?.group(1) ?? '';
  return [
    for (final part in line.split(RegExp('[、,，\\s]+')))
      if (part.isNotEmpty) part,
  ];
}
