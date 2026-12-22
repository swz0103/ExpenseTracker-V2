import 'package:design/display/amount.dart' show amountIn;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/reminder_messages.dart';
import '../../../core/messages/usual_name.dart';
import '../../../core/messages/widget_messages.dart';

/// How many of what is recorded again and again 一鍵記 lists.
const usualShown = 4;

/// 一鍵記 on the home screen: [usual], each to be recorded again with one
/// tap, in the currency its account keeps, with what the widget says once
/// it is recorded and how it is taken back.
///
/// Only the entry's id, its shop (or category) and, with [amounts], its
/// amount leave the book, and only while a widget that lists them is on
/// the home screen (`HomeWidget`).
Map<String, Object?> usualFace(
  List<Entry> usual, {
  required String Function(Entry entry) currencyOf,
  required bool amounts,
}) => {
  'title': WidgetWords.usual,
  'items': [
    for (final entry in usual.take(usualShown))
      _item(entry, currencyOf(entry), amounts: amounts),
  ],
  'empty': WidgetWords.noUsual,
  'many': WidgetWords.usualMany,
  'failed': WidgetWords.usualFailed,
  'waiting': WidgetWords.usualWaiting,
  'undo': ReminderMessages.takeBack,
};

Map<String, Object?> _item(
  Entry entry,
  String currency, {
  required bool amounts,
}) {
  final whole = usualName(entry, currency: currency, hidden: !amounts);
  return {
    'entry': entry.id,
    'name': usualName(entry, currency: currency, hidden: true),
    'amount': amounts ? amountIn(entry.amount, currency) : '',
    'say': ReminderMessages.recordThis(whole),
    'done': ReminderMessages.recorded(whole),
  };
}
