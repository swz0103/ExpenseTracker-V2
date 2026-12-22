import 'package:ledger_lottery/ledger_lottery.dart';

import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/saved_state.dart';

/// The part of [LotteryNumbers] to follow.
enum LotteryTopic {
  /// The numbers drawn, of every period kept.
  numbers,
}

/// The winning numbers of the invoice lottery kept on this phone, by
/// period, in a file of its own (`StateFolder`): downloaded, or typed in
/// by the person. The ministry's own and the same for everyone, so kept
/// plain; not in the book, as they can be downloaded again.
final class LotteryNumbers extends SavedState<LotteryTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its file (`StateFolder.keep`).
  LotteryNumbers() : super(LotteryTopic.values);

  static const savedAs = StatePart('lottery', keys: ['winningNumbers']);

  var _numbers = const <DrawPeriod, WinningNumbers>{};

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    final kept = json.object('winningNumbers');
    _numbers = {
      if (kept != null)
        for (final key in kept.json.keys)
          if ((DrawPeriod.tryParse(key), kept.object(key)) case (
            final period?,
            final fields?,
          ))
            if (_read(fields) case final numbers when numbers.isWhole)
              period: numbers,
    };
  }

  static WinningNumbers _read(JsonFields fields) => WinningNumbers(
    special: fields.text('special') ?? '',
    grand: fields.text('grand') ?? '',
    first: fields.texts('first') ?? const [],
    typed: fields.flag('typed') ?? false,
  );

  @override
  Map<String, Object?> get plainFields => {
    'winningNumbers': {
      for (final MapEntry(key: period, value: numbers) in _numbers.entries)
        '$period': {
          'special': numbers.special,
          'grand': numbers.grand,
          'first': numbers.first,
          'typed': numbers.typed,
        },
    },
  };

  @override
  List<Object?> of(LotteryTopic topic) => switch (topic) {
    LotteryTopic.numbers => [
      for (final MapEntry(key: period, value: numbers) in _numbers.entries) ...[
        period,
        numbers,
      ],
    ],
  };

  /// The numbers of [period]; null while there are none.
  WinningNumbers? operator [](DrawPeriod period) => _numbers[period];

  /// The earliest period there are numbers of; null with none.
  DrawPeriod? get earliest => _numbers.keys.fold(
    null,
    (first, period) =>
        first == null || period.compareTo(first) < 0 ? period : first,
  );

  /// Keeps [numbers], each in place of any there were for its period.
  void keep(Map<DrawPeriod, WinningNumbers> numbers) =>
      change(() => _numbers = {..._numbers, ...numbers});
}
