import 'dart:async';

import 'package:expense_tracker/src/features/lottery/model/lottery_feed.dart';
import 'package:ledger_lottery/ledger_lottery.dart';

/// The ministry's file, made up: [answer], or [error] thrown, or held back
/// until [gate] opens; [asked] counts how often it was asked for.
final class FakeLotteryPort implements LotteryPort {
  FakeLotteryPort([this.answer = '']);

  String answer;
  Exception? error;
  Completer<void>? gate;
  var asked = 0;

  @override
  Future<String> feed() async {
    asked++;
    await gate?.future;
    if (error case final error?) throw error;
    return answer;
  }
}

/// A file that holds [period]'s numbers, as the ministry writes one.
String feedOf(DrawPeriod period) {
  String two(int month) => '$month'.padLeft(2, '0');
  final months = '${two(period.first.month)}~${two(period.second.month)}月';
  return '<rss><channel><item>'
      '<title><![CDATA[${period.first.year - 1911}年 $months]]></title>'
      '<description><![CDATA[<p>特別獎：11111111</p><p>特獎：22222222</p>'
      '<p>頭獎：33333333、44444444、55555555</p>]]></description>'
      '</item></channel></rss>';
}
