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
        days: RateDays([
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

  test('the rates of the moment are kept beside the days\', with when they '
      'were, and either is replaced alone', () {
    final at = DateTime.utc(2026, 12, 25, 6, 15);
    final kept = RatesKept()
      ..keep(
        days: RateDays([
          RatesOn(friday, {'JPY': 0.2042, 'USD': 32}),
        ]),
      )
      ..keep(now: RatesOn(friday, {'JPY': 0.203}, at: {'JPY': at}));
    for (final of in [kept, read(kept.plainFields)]) {
      expect(of.days.worthOf('JPY'), 0.203);
      expect(of.days.whenOf('JPY'), (day: friday, at: at));
      expect(of.days.worthOf('USD'), 32);
      // The days as they were downloaded, not with the moment's in them.
      expect(of.plainFields['rateDays'], {
        '2026-12-25': {'JPY': 0.2042, 'USD': 32},
      });
    }
    kept.keep(
      days: RateDays([
        RatesOn(friday, {'JPY': 0.2044, 'USD': 33}),
      ]),
    );
    expect(kept.days.worthOf('JPY'), 0.203);
    expect(kept.days.worthOf('USD'), 33);

    // A moment that does not read costs only itself.
    final rate = {
      '2026-12-25': {'JPY': 0.203},
    };
    for (final (now, times, whole) in [
      ('gone', 'gone', false),
      (rate, 'gone', true),
      (rate, {'JPY': 'noon'}, true),
    ]) {
      final again = read({
        'rateDays': {
          '2026-12-25': {'JPY': 0.2042},
        },
        'rateNow': now,
        'rateNowAt': times,
      });
      expect(again.days.worthOf('JPY'), whole ? 0.203 : 0.2042);
      expect(again.days.whenOf('JPY'), (day: friday, at: null));
    }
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
        days: RateDays([
          RatesOn(friday, {'JPY': 0.2}),
        ]),
      );
    expect(kept.shown, ['JPY']);
    expect(told, ['page', 'page', 'days']);
  });
}
