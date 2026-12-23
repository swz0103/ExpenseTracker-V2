import 'package:ledger_entries/model/goal.dart';

DateTime day(int year, int month, int day) => DateTime.utc(year, month, day);

/// A goal as a test needs it: set in January 2026 with no month due
/// unless said, holding [opening] and what [puts] put in.
Goal goalOf({
  String id = 'goal',
  String name = '日本旅行',
  String icon = 'plane',
  int color = 0xFF4F7CAC,
  required int target,
  (int, int) since = const (2026, 1),
  (int, int)? due,
  int opening = 0,
  List<(DateTime, int)> puts = const [],
}) => Goal(
  id: id,
  name: name,
  icon: icon,
  color: color,
  target: target,
  since: DateTime.utc(since.$1, since.$2),
  due: due == null ? null : DateTime.utc(due.$1, due.$2),
  opening: opening,
  puts: [for (final (on, amount) in puts) GoalPut(on, amount)],
);
