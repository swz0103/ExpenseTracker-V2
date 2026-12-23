import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/glyphs.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_recap/src/feature/recap_looks.dart';
import 'package:ledger_recap/src/model/recap_reads.dart';

/// September 2026, looked back on from 2 October.
final september = YearMonth(2026, 9);
final today = DateTime.utc(2026, 10, 2);

var _serial = 0;

/// An expense of [amount] on [day] of [month] in 2026.
Entry spent(
  int day,
  int amount, {
  int month = 9,
  String category = '飲食',
  String note = '',
  String merchant = '',
  EntryType type = EntryType.expense,
  String? refundOf,
}) => Entry(
  id: 'e${_serial++}',
  date: DateTime.utc(2026, month, day),
  type: type,
  amount: amount,
  account: 'cash',
  category: category,
  note: note,
  merchant: merchant,
  refundOf: refundOf,
);

/// What a purchase under [category] gave back on [day].
Entry refunded(int day, int amount, {required String category}) => spent(
  day,
  amount,
  category: category,
  type: EntryType.income,
  refundOf: 'before',
);

/// Income of [amount] on the first of [month].
Entry earned(int amount, {int month = 9}) =>
    spent(1, amount, month: month, category: '薪資', type: EntryType.income);

/// A goal half way, 100 put in over the month, unless said.
RecapGoal goalOf({
  String name = '旅行',
  int target = 1000,
  int saved = 500,
  int put = 100,
  int? monthly,
  bool late = false,
}) => RecapGoal(
  name: name,
  icon: 'plane',
  color: 0xFF4F7CAC,
  target: target,
  saved: saved,
  percent: saved * 100 ~/ target,
  put: put,
  monthly: monthly,
  late: late,
);

/// A book of [entries], its categories under those [parents] says and all
/// drawn alike.
final class FakeReads implements RecapReads {
  FakeReads(this.entries, {this.parents = const {}, this.goals = const []});

  final List<Entry> entries;
  final Map<String, String> parents;
  final List<RecapGoal> goals;

  @override
  List<Entry> inMonth(int year, int month) => [
    for (final e in entries)
      if (e.date.year == year && e.date.month == month) e,
  ];

  @override
  String? parentOf(String name) => parents[name];

  @override
  RecapCategory category(String name) => (icon: 'food', color: 0xFFD08B5B);

  @override
  List<RecapGoal> goalsBy(YearMonth month) => goals;
}

/// The app's looks, noting each failure kept in [kept].
RecapLooks looksOf([List<String>? kept]) => RecapLooks(
  glyphOf: (icon) => Glyph.values.byName(icon),
  problemNote: (what, error) => '$what，請再試一次',
  record: (what, error, [stack]) => kept?.add('$what: $error'),
);
