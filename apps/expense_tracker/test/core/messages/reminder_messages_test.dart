import 'package:expense_tracker/src/core/messages/reminder_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nothing due within the plan says how far it looks', () {
    expect(ReminderMessages.nothingDueWithin(62), '62 天內沒有到期的項目');
  });
}
