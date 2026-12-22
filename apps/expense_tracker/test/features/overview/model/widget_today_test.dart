import 'package:expense_tracker/src/features/overview/model/widget_today.dart';
import 'package:flutter_test/flutter_test.dart';

/// 今天還能花 on the home screen: its words and figures for each way a day
/// can stand. The split itself is `dayShare`'s (modules/budgets).
void main() {
  Map<String, Object?> face({
    bool amounts = true,
    int? allowance = 20000,
    int before = 12000,
    int spent = 300,
    String state = '',
  }) => todayFace(
    amounts: amounts,
    month: 12,
    allowance: allowance,
    before: before,
    spent: spent,
    daysLeft: 10,
    state: state,
  );

  test('what today may still take, and what it took', () {
    // 8,000 over ten days: 800 a day, 300 of it spent.
    expect(face(), {
      'dayLabel': '今天還能花',
      'dayFigure': '500',
      'dayDetail': '今天花了 300',
      'dayProgress': 38,
      'dayState': '',
    });
  });

  test('nothing spent yet, or only given back', () {
    expect(face(spent: 0), containsPair('dayDetail', '今天還沒花'));
    expect(face(spent: 0), containsPair('dayFigure', '800'));
    expect(face(spent: 0), containsPair('dayProgress', 0));
    final refunded = face(spent: -100);
    expect(refunded, containsPair('dayDetail', '今天還沒花'));
    expect(refunded, containsPair('dayFigure', '900'));
    expect(refunded, containsPair('dayProgress', 0));
  });

  test('its share taken whole leaves 0; one more is over the share', () {
    expect(face(spent: 800), containsPair('dayLabel', '今天還能花'));
    expect(face(spent: 800), containsPair('dayFigure', '0'));
    expect(face(spent: 801), {
      'dayLabel': '今天多花了',
      'dayFigure': '1',
      'dayDetail': '今天花了 801',
      'dayProgress': 100,
      'dayState': 'near',
    });
  });

  test('the month over its budget says by how much, in its own state', () {
    expect(face(before: 19900, spent: 300, state: 'over'), {
      'dayLabel': '12 月超支',
      'dayFigure': '200',
      'dayDetail': '今天花了 300',
      'dayProgress': 100,
      'dayState': 'over',
    });
    // All of it spent before today, nothing over: nothing is left today.
    expect(face(before: 20000, spent: 0, state: 'near'), {
      'dayLabel': '今天還能花',
      'dayFigure': '0',
      'dayDetail': '今天還沒花',
      'dayProgress': 100,
      'dayState': '',
    });
  });

  test('with no budget, what today spent', () {
    expect(face(allowance: null), {
      'dayLabel': '今天花了',
      'dayFigure': '300',
      'dayDetail': '沒有設定每月總預算',
      'dayProgress': null,
      'dayState': '',
    });
    expect(face(allowance: null, spent: -5)['dayFigure'], '0');
  });

  test('as shares alone, no amount is in it', () {
    expect(face(amounts: false), {
      'dayLabel': '今天的預算',
      'dayFigure': '已用 38%',
      'dayDetail': '',
      'dayProgress': 38,
      'dayState': '',
    });
    expect(face(amounts: false, spent: 1000)['dayFigure'], '已用 125%');
    expect(face(amounts: false, before: 21000, spent: 0, state: 'over'), {
      'dayLabel': '12 月預算',
      'dayFigure': '已用 105%',
      'dayDetail': '超支',
      'dayProgress': 100,
      'dayState': 'over',
    });
    expect(face(amounts: false, allowance: null), {
      'dayLabel': '今天的預算',
      'dayFigure': '—',
      'dayDetail': '沒有設定每月總預算',
      'dayProgress': null,
      'dayState': '',
    });
  });
}
