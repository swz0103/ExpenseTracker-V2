import 'package:expense_tracker/src/features/accounts/forms/fours_formatter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TextEditingValue at(String text, [int? caret]) => TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: caret ?? text.length),
  );
  (String, int) typed(TextEditingValue old, TextEditingValue now) {
    final to = const FoursFormatter().formatEditUpdate(old, now);
    return (to.text, to.selection.end);
  }

  test('a mark after every four digits, typed or pasted', () {
    expect(typed(at('123'), at('1234')), ('1234', 4));
    expect(typed(at('1234'), at('12345')), ('1234、5', 6));
    expect(typed(at(''), at('1234 5678')), ('1234、5678', 9));
    expect(typed(at(''), at('卡號 0012')), ('0012', 4));
  });

  test('a mark taken away takes the digit before it', () {
    expect(typed(at('1234、5'), at('1234、')), ('1234', 4));
    expect(typed(at('1234、5678', 5), at('12345678', 4)), ('1235、678', 3));
  });

  test('a digit typed inside moves the marks after it, and the caret', () {
    expect(typed(at('1234、5678', 2), at('12934、5678', 3)), ('1293、4567、8', 3));
    expect(
      const FoursFormatter()
          .formatEditUpdate(
            TextEditingValue.empty,
            const TextEditingValue(text: '12345'),
          )
          .selection
          .end,
      6,
    );
  });
}
