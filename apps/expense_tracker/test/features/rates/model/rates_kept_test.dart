import 'dart:convert';

import 'package:expense_tracker/src/core/formatting/json_fields.dart';
import 'package:expense_tracker/src/features/rates/model/rates_kept.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';

void main() {
  final friday = DateTime.utc(2026, 12, 25);
  final thursday = DateTime.utc(2026, 12, 24);

  RatesKept read(Map<String, Object?> written) => RatesKept()
    ..keepInMemory(
      JsonFields(jsonDecode(jsonEncode(written)) as Map<String, Object?>),
      const JsonFields({}),
    );

  test('what is written is read again', () {
    final kept = RatesKept()
      ..keep(
        RateDays([
          RatesOn(thursday, {'JPY': 0.2041, 'USD': 32}),
          RatesOn(friday, {'JPY': 0.2042}),
        ]),
      )
      ..show(['USD', 'JPY'])
      ..ask(const Exchange(code: 'JPY', back: true));
    final again = read(kept.plainFields);
    expect(again.days.asOf, friday);
    expect(again.days.worthOf('JPY'), 0.2042);
    expect(again.days.worthOf('USD'), 32);
    expect(again.shown, ['USD', 'JPY']);
    expect((again.asked.code, again.asked.back), ('JPY', true));
  });

  test('the sum is never written: the file is plain', () {
    final kept = RatesKept()
      ..ask(const Exchange(code: 'JPY', hundredths: 12345600));
    expect(jsonEncode(kept.plainFields), isNot(contains('123456')));
    expect(read(kept.plainFields).asked, const Exchange(code: 'JPY'));
  });

  test('nothing kept, or what does not read, is as at first', () {
    final first = RatesKept();
    for (final written in <Map<String, Object?>>[
      {},
      {'rateDays': 'gone', 'ratePlaces': 3, 'rateCurrency': 1},
      {
        'ratePlaces': ['XXX'],
        'rateCurrency': 'XXX',
      },
    ]) {
      final kept = read(written);
      expect(kept.days.isEmpty, isTrue);
      expect(kept.shown, first.shown);
      expect(kept.asked, first.asked);
    }
  });

  test('a day, a rate or a place that does not read is left out alone', () {
    final kept = read({
      'rateDays': {
        '2026-12-25': {'JPY': 0.2, 'USD': '32', 'EUR': 0, 'GBP': -1},
        'someday': {'JPY': 0.3},
        '2026-12-24': 'closed',
      },
      'ratePlaces': ['JPY', 'XXX', 'USD', 'JPY'],
      'rateCurrency': 'EUR',
    });
    expect(kept.days.days.single.worth, {'JPY': 0.2});
    expect(kept.shown, ['JPY', 'USD']);
    // Not among those shown: the first that is.
    expect(kept.asked.code, 'JPY');
  });

  test('each part tells of itself, and no place at all is not kept', () {
    final kept = RatesKept();
    final told = <String>[];
    for (final topic in RatesTopic.values) {
      kept.watch({topic}).addListener(() => told.add(topic.name));
    }
    kept
      ..show(const [])
      ..show(['JPY'])
      ..ask(const Exchange(code: 'JPY', hundredths: 100))
      ..keep(
        RateDays([
          RatesOn(friday, {'JPY': 0.2}),
        ]),
      );
    expect(kept.shown, ['JPY']);
    expect(told, ['page', 'page', 'days']);
  });
}
