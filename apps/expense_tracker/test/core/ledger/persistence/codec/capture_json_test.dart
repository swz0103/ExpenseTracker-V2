import 'dart:convert';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/capture_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_fields.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/captures.dart';

void main() {
  Map<String, Object?> kept(Capture c) =>
      jsonDecode(jsonEncode(captureToJson(c))) as Map<String, Object?>;

  test('a capture reads back whole; one with little told keeps only that', () {
    final whole = captureOf(
      'a',
      kind: '餐飲',
      invoice: '拿鐵 發票 AB12345678',
      text: '消費通知',
      unverified: true,
      state: CaptureState.booked,
    ).heardAs(captureOf('w', from: 'wallet', unverified: true));
    final back = captureFromJson(kept(whole));
    expect(kept(back), kept(whole));
    expect((back.at, back.state), (whole.at, CaptureState.booked));
    expect(back.sources, whole.sources);
    expect(
      (back.kind, back.invoice, back.text, back.unverified),
      ('餐飲', '拿鐵 發票 AB12345678', '消費通知', true),
    );
    expect(kept(whole).keys.toSet(), recordFields['capture']);

    final plain = captureOf('b', merchant: '', lastFour: null);
    expect(kept(plain).keys, ['id', 'amount', 'day', 'minute', 'sources']);
    final read = captureFromJson(kept(plain));
    expect(
      (read.merchant, read.lastFour, read.kind, read.unverified, read.state),
      ('', null, null, false, CaptureState.waiting),
    );
  });

  test('what no capture has is a slip', () {
    final good = kept(captureOf('a'));
    for (final (key, value) in <(String, Object?)>[
      ('minute', 1440),
      ('minute', -1),
      ('day', '2026-13-01'),
      ('sources', <Object?>[]),
      ('sources', null),
      ('sources', <Object?>[1]),
      ('state', 'later'),
      ('id', null),
    ]) {
      expect(
        () => captureFromJson({...good, key: value}),
        throwsFormatException,
        reason: '$key: $value',
      );
    }
  });

  test('digits that are no card are none', () {
    final odd = captureFromJson({...kept(captureOf('a')), 'lastFour': '12'});
    expect(odd.lastFour, isNull);
  });
}
