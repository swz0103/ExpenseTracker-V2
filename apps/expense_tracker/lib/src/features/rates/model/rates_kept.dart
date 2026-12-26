import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:ledger_rates/ledger_rates.dart';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/saved_state.dart';

/// The part of [RatesKept] to follow.
enum RatesTopic {
  /// The latest days' rates.
  days,

  /// The places shown and the exchange the page opens on.
  page,
}

/// What 匯率 keeps on this phone, in a file of its own (`StateFolder`): the
/// latest rates, the same for everyone, for when there is no connection;
/// and how the page was left: the places shown, the currency and the way
/// round. The sum itself is kept only while the app runs: the file is
/// plain, and no amount is written plain. Not in the book: this phone's.
final class RatesKept extends SavedState<RatesTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its file (`StateFolder.keep`).
  RatesKept() : super(RatesTopic.values);

  static const savedAs = StatePart(
    'rates',
    keys: ['rateDays', 'ratePlaces', 'rateCurrency', 'rateBack'],
  );

  var _days = RateDays(const []);
  var _shown = RatePlaces.first;
  var _asked = Exchange(code: RatePlaces.first.first);

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    final kept = json.object('rateDays');
    _days = RateDays([
      if (kept != null)
        for (final day in kept.json.keys)
          if ((_dayOf(day), kept.object(day)) case (final date?, final fields?))
            RatesOn(date, {
              for (final MapEntry(key: code, value: worth)
                  in fields.json.entries)
                if (worth is num && worth > 0) code: worth.toDouble(),
            }),
    ]);
    final shown = [
      for (final code in json.texts('ratePlaces') ?? const <String>[])
        if (RatePlaces.all.contains(code)) code,
    ];
    if (shown.isNotEmpty) _shown = shown.toSet().toList();
    final code = json.text('rateCurrency');
    _asked = Exchange(
      code: _shown.contains(code) ? code! : _shown.first,
      back: json.flag('rateBack') ?? false,
    );
  }

  static DateTime? _dayOf(String text) {
    try {
      return BusinessDate.parse(text).asUtcMidnight;
    } on FormatException catch (error, stack) {
      // Written by this class: another text costs only its own day.
      ErrorLog.instance.record(ErrorSteps.preferencesRead, error, stack);
      return null;
    }
  }

  @override
  Map<String, Object?> get plainFields => {
    'rateDays': {
      for (final on in _days.days) '${BusinessDate.of(on.day)}': on.worth,
    },
    'ratePlaces': _shown,
    'rateCurrency': _asked.code,
    'rateBack': _asked.back,
  };

  @override
  List<Object?> of(RatesTopic topic) => switch (topic) {
    RatesTopic.days => [_days],
    RatesTopic.page => [..._shown, _asked],
  };

  RateDays get days => _days;
  List<String> get shown => _shown;
  Exchange get asked => _asked;

  /// Keeps [days] in place of those there were.
  void keep(RateDays days) => change(() => _days = days);

  /// Shows [codes], one at least, from now on.
  void show(List<String> codes) {
    if (codes.isEmpty) return;
    change(() => _shown = List.unmodifiable(codes));
  }

  void ask(Exchange next) => change(() => _asked = next);
}
