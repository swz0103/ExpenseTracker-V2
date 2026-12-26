import 'package:flutter/foundation.dart';
import 'package:ledger_rates/ledger_rates.dart';

/// The day the rates are of: Friday, 25 December 2026.
final latest = DateTime.utc(2026, 12, 25);

/// The rates of [latest], and of a week before it: the yen fell 1%, the
/// dollar rose 1%, the won stood still.
RateDays weekOfRates() => RateDays([
  RatesOn(latest.subtract(const Duration(days: 7)), const {
    'JPY': 0.2,
    'USD': 32,
    'KRW': 0.022,
  }),
  RatesOn(latest, const {
    'JPY': 0.198,
    'USD': 32.32,
    'KRW': 0.022,
    'VND': 0.00125,
  }),
]);

/// A year of a currency's rates to [latest], a day apart, from [from] to
/// [to] in even steps.
RateLine yearOfRates({double from = 0.21, double to = 0.198}) => RateLine([
  for (var ago = 364; ago >= 0; ago--)
    (latest.subtract(Duration(days: ago)), to + (from - to) * ago / 364),
]);

/// The rates [days], [shown] and [asked] as kept; what is asked of the
/// downloads is noted in [did].
base class FakeBook extends ChangeNotifier implements RatesBook {
  FakeBook({
    RateDays? days,
    this.shown = const ['JPY', 'USD', 'KRW'],
    this.asked = const Exchange(code: 'JPY'),
    this.year,
  }) : days = days ?? weekOfRates();

  @override
  RateDays days;

  @override
  List<String> shown;

  @override
  Exchange asked;

  /// What [yearOf] brings.
  RateLine? year;

  final List<String> did = [];

  @override
  bool canFetch = true;

  @override
  bool fetching = false;

  @override
  String? problem;

  void changed() => notifyListeners();

  @override
  void show(List<String> codes) {
    shown = codes;
    notifyListeners();
  }

  @override
  void ask(Exchange next) {
    asked = next;
    notifyListeners();
  }

  @override
  Future<void> fetch({bool force = false}) async =>
      did.add(force ? 'fetch now' : 'fetch');

  @override
  Future<RateLine?> yearOf(String code) async {
    did.add('year of $code');
    return year;
  }
}
