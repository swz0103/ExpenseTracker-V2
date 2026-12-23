import 'package:expense_tracker/src/features/captures/model/self_booked.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final undone = <String>[];
  setUp(undone.clear);
  SelfBooked booked(int count, String name) =>
      (count: count, undo: () => undone.add(name));

  test('two are told as one, the later taken back first', () {
    final both = bothBooked(booked(2, 'inbox'), booked(1, 'mail'))!;
    expect(both.count, 3);
    both.undo();
    expect(undone, ['mail', 'inbox']);
  });

  test('one alone is told as it is, and none as none', () {
    final one = booked(2, 'inbox');
    expect(bothBooked(one, null), same(one));
    expect(bothBooked(null, one), same(one));
    expect(bothBooked(null, null), isNull);
  });
}
