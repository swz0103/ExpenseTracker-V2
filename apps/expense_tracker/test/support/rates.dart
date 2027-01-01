import 'dart:async';

import 'package:expense_tracker/src/features/rates/model/rate_feed.dart';
import 'package:ledger_rates/ledger_rates.dart';

/// The rates, made up: a yen worth 0.2 and a dollar worth 32 on [days], or
/// [error] thrown, or held back until [gate] opens; [asked] keeps from
/// when and for which currencies they were asked. At the [moment] a yen is
/// worth a little less, unless [nowError] is thrown; [nowAsked] counts.
final class FakeRatePort implements RatePort {
  FakeRatePort(this.days);

  List<DateTime> days;
  var old = false;
  Exception? error;
  Completer<void>? gate;
  final asked = <(DateTime, List<String>)>[];

  static const _worth = {'JPY': 0.2, 'USD': 32.0};

  /// When the rates of the moment are of.
  static final at = DateTime.utc(2026, 12, 25, 8, 55);
  var moment = {'JPY': 0.199};
  Exception? nowError;
  var nowAsked = 0;

  @override
  Future<RatesOn> now(DateTime today, List<String> codes) async {
    nowAsked++;
    if (nowError case final error?) throw error;
    return RatesOn(today, moment, at: {for (final c in moment.keys) c: at});
  }

  @override
  Future<({List<RatesOn> days, bool old})> since(
    DateTime from,
    List<String> codes,
  ) async {
    asked.add((from, codes));
    await gate?.future;
    if (error case final error?) throw error;
    return (
      days: [
        for (final day in days)
          RatesOn(day, {for (final code in codes) code: ?_worth[code]}),
      ],
      old: old,
    );
  }
}
