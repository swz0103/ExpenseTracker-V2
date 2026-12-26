import '../calc/exchange.dart';
import '../calc/rate_days.dart';
import '../calc/rate_line.dart';

/// What 匯率 reads and keeps: the rates downloaded, which places the
/// person looks at, and the sum last worked out. The phone's own, not in
/// the book; the app answers it (`app/ledger_rates.dart`).
abstract interface class RatesBook {
  /// The latest rates, kept from the last time when there are none new.
  RateDays get days;

  /// The codes of the places shown, in their order; never none.
  List<String> get shown;

  /// Shows [codes] from now on.
  void show(List<String> codes);

  /// The sum last worked out, which the page opens on.
  Exchange get asked;
  void ask(Exchange next);

  /// Whether rates can be downloaded here.
  bool get canFetch;

  /// A download is under way.
  bool get fetching;

  /// Why the last download did not work, in words for the person.
  String? get problem;

  /// Downloads the latest rates, at most once in a while unless [force].
  Future<void> fetch({bool force = false});

  /// The rates of [code] over the last year, those of an earlier time
  /// said to be ([RateLine.old]); null when they cannot be had now.
  Future<RateLine?> yearOf(String code);
}
