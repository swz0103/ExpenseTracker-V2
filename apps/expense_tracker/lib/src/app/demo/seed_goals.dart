import '../../core/ledger/ledger.dart';
import '../../core/messages/demo_messages.dart';

/// The demo book's savings goals as of 2026-10-04: one behind its plan,
/// one that keeps up and is due first, one with no month in mind, and one
/// come to and spent.
List<Goal> demoGoals() => [
  Goal(
    id: 'goal-tokyo',
    name: DemoGoalNames.trip,
    icon: 'plane',
    color: 0xFF5B8DB0,
    target: 60000,
    since: DateTime.utc(2026, 5),
    due: DateTime.utc(2027, 3),
    opening: 5000,
    puts: [
      GoalPut(DateTime.utc(2026, 5, 31), 5000),
      GoalPut(DateTime.utc(2026, 6, 30), 5000),
      GoalPut(DateTime.utc(2026, 7, 31), 5000),
      GoalPut(DateTime.utc(2026, 8, 31), 3000),
      GoalPut(DateTime.utc(2026, 9, 30), 5000),
    ],
  ),
  Goal(
    id: 'goal-laptop',
    name: DemoGoalNames.laptop,
    icon: 'laptop',
    color: 0xFF5C9A83,
    target: 45000,
    since: DateTime.utc(2026, 7),
    due: DateTime.utc(2026, 12),
    puts: [
      GoalPut(DateTime.utc(2026, 7, 31), 7500),
      GoalPut(DateTime.utc(2026, 8, 31), 7500),
      GoalPut(DateTime.utc(2026, 9, 30), 9000),
    ],
  ),
  Goal(
    id: 'goal-rainy',
    name: DemoGoalNames.rainyDay,
    icon: 'umbrella',
    color: 0xFF8E7CC0,
    target: 150000,
    since: DateTime.utc(2026),
    opening: 60000,
    puts: [
      GoalPut(DateTime.utc(2026, 6, 15), 10000),
      GoalPut(DateTime.utc(2026, 9, 15), 10000),
    ],
  ),
  Goal(
    id: 'goal-camera',
    name: DemoGoalNames.camera,
    icon: 'camera',
    color: 0xFFD08B5B,
    target: 18000,
    since: DateTime.utc(2026, 3),
    due: DateTime.utc(2026, 7),
    puts: [
      GoalPut(DateTime.utc(2026, 4, 30), 8000),
      GoalPut(DateTime.utc(2026, 6, 30), 10000),
    ],
    closedOn: DateTime.utc(2026, 7, 11),
  ),
];
