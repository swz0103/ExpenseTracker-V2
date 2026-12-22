import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_goals/src/model/words.dart';

void main() {
  test('months are said as one says them', () {
    expect(
      [
        for (final months in const [3, 6, 12, 24]) GoalWords.inMonths(months),
      ],
      ['3 個月', '半年', '1 年', '2 年'],
    );
    expect(GoalWords.monthsLeft(1), '這個月到期');
    expect(GoalWords.monthsLeft(2), '還有 2 個月');
  });

  test('an estimate says how late it is only when it is', () {
    expect(GoalWords.estimate(' 2027 年 3 月', 0), '照最近的速度，約 2027 年 3 月存到');
    expect(
      GoalWords.estimate(' 2027 年 3 月', 2),
      '照最近的速度，約 2027 年 3 月存到，晚 2 個月',
    );
  });

  test('one that is late says by how much to put in more', () {
    expect(GoalWords.behindBy('300'), '比計畫少 300');
    expect(GoalWords.toKeepUp('500'), '要準時，每月要存 500');
    expect(GoalWords.noPace(3), '最近 3 個月沒有存，算不出什麼時候存到');
  });

  test('the two buttons that ask how much name the goal', () {
    expect(GoalWords.howMuchIn('旅行'), '撥入「旅行」');
    expect(GoalWords.howMuchOut('旅行'), '從「旅行」拿出來');
  });

  test('no icon is offered twice', () {
    final keys = [for (final (key, _) in GoalWords.icons) key];
    expect(keys.toSet(), hasLength(keys.length));
    final names = [for (final (_, name) in GoalWords.icons) name];
    expect(names.toSet(), hasLength(names.length));
  });
}
