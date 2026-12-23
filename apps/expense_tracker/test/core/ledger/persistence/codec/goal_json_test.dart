import 'dart:convert';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/goal_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_fields.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a savings goal reads back whole; one with little set keeps only '
      'that', () {
    final goal = Goal(
      id: 'g',
      name: '旅行',
      icon: 'plane',
      color: 0xFF4F7CAC,
      target: 60000,
      since: DateTime.utc(2026, 5),
      due: DateTime.utc(2027, 3),
      opening: 5000,
      puts: [
        GoalPut(DateTime.utc(2026, 5, 31), 4000),
        GoalPut(DateTime.utc(2026, 6, 30), -500),
      ],
      closedOn: DateTime.utc(2026, 7, 2),
    );
    final json = jsonDecode(jsonEncode(goalToJson(goal)));
    final back = goalFromJson(json as Map<String, Object?>);
    expect(goalToJson(back), json);
    expect((back.due, back.closedOn), (goal.due, goal.closedOn));
    expect(back.saved, 8500);
    expect(back.puts, goal.puts);
    expect(json.keys.toSet(), recordFields['goal']);

    final plain = goalToJson(
      Goal(
        id: 'g',
        name: '備用金',
        icon: 'umbrella',
        color: 1,
        target: 9,
        since: DateTime.utc(2026, 5),
      ),
    );
    expect(plain.keys, ['id', 'name', 'icon', 'color', 'target', 'since']);
    final open = goalFromJson(plain);
    expect((open.due, open.closedOn, open.saved), (null, null, 0));
  });
}
