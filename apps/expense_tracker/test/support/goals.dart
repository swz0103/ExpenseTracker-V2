import 'package:expense_tracker/src/core/ledger/models/models.dart';

/// A savings goal as a test needs it: 1,000 to save from October 2026.
Goal goalOf(
  String id, {
  String? name,
  int target = 1000,
  int opening = 0,
  DateTime? due,
  List<GoalPut> puts = const [],
  DateTime? closedOn,
}) => Goal(
  id: id,
  name: name ?? id,
  icon: 'plane',
  color: 0xFF4F7CAC,
  target: target,
  since: DateTime.utc(2026, 10),
  due: due,
  opening: opening,
  puts: puts,
  closedOn: closedOn,
);
