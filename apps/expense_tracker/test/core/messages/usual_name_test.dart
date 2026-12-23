import 'package:expense_tracker/src/core/messages/usual_name.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

/// What an entry recorded again and again is called off the app's screens.
void main() {
  Entry entry({String merchant = '早餐店'}) => Entry(
    id: 'e',
    date: DateTime.utc(2026, 11, 23),
    type: EntryType.expense,
    amount: 1250,
    account: 'cash',
    category: '飲食',
    merchant: merchant,
  );

  test('its merchant and amount, or its category without one', () {
    expect(usualName(entry(), currency: 'TWD', hidden: false), '早餐店 1,250');
    expect(
      usualName(entry(merchant: ''), currency: 'TWD', hidden: false),
      '飲食 1,250',
    );
    // US$12.50: the amount in its currency's own decimals.
    expect(
      usualName(entry(), currency: 'USD', hidden: false),
      contains('12.5'),
    );
  });

  test('no amount while amounts are hidden', () {
    expect(usualName(entry(), currency: 'TWD', hidden: true), '早餐店');
  });
}
