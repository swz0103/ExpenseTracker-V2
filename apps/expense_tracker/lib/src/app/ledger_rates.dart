import 'package:flutter/foundation.dart' show Listenable;
import 'package:ledger_rates/ledger_rates.dart';

import '../features/rates/model/rate_feed.dart';
import '../features/rates/model/rates_kept.dart';

/// 匯率 as its module reads and keeps it ([RatesBook]): the rates kept on
/// this phone with their download ([feed]), and how the page was left.
final class LedgerRates implements RatesBook {
  LedgerRates(this.feed);

  final RateFeed feed;

  /// Tells when the rates or what is kept of the page change, or a
  /// download starts or ends.
  late final Listenable changes = Listenable.merge([
    feed,
    feed.kept.watch(RatesTopic.values.toSet()),
  ]);

  @override
  RateDays get days => feed.kept.days;

  @override
  List<String> get shown => feed.kept.shown;

  @override
  void show(List<String> codes) => feed.kept.show(codes);

  @override
  Exchange get asked => feed.kept.asked;

  @override
  void ask(Exchange next) => feed.kept.ask(next);

  @override
  bool get canFetch => feed.canFetch;

  @override
  bool get fetching => feed.busy;

  @override
  String? get problem => feed.problem;

  @override
  Future<void> fetch({bool force = false}) => feed.refresh(force: force);

  @override
  Future<RateLine?> yearOf(String code) => feed.yearOf(code);
}
