import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:flutter_test/flutter_test.dart';

/// WP4-M1: an entry keeps the fields most entries leave as they are in
/// one object beside it, made only when one of them is set. What an entry
/// answers is the same as before: every field, every figure worked out of
/// it, its JSON, what each `with` gives and how it compares. Each batch's
/// digest was taken from the entry as it was before (`GOLDEN=1` prints
/// them), over every field alone and thousands of entries mixing them.
void main() {
  test('every entry answers as the entry kept whole did', () {
    final entries = _generated();
    final digests = [
      for (var i = 0; i < entries.length; i += _batch)
        _digest([for (final e in entries.skip(i).take(_batch)) _answers(e)]),
    ];
    if (Platform.environment['GOLDEN'] != null) {
      // ignore: avoid_print
      print(digests.map((d) => "'$d',").join('\n'));
    }
    for (final (i, digest) in digests.indexed) {
      expect(
        digest,
        _golden[i],
        reason: 'batch $i: ${_answers(entries[i * _batch])}',
      );
    }
    expect(digests, hasLength(_golden.length));
  });

  test('an entry is equal to itself alone, as before', () {
    for (final e in _generated().take(200)) {
      expect(e == e, isTrue);
      expect(e.hashCode, identityHashCode(e));
      final again = e.withId(e.id);
      expect(again == e, isFalse);
      expect(identical(again, e), isFalse);
      expect(_describe(again), _describe(e));
    }
  });
}

const _batch = 100;

/// Each field's values: its default first, then others.
final Map<String, List<Object?>> _values = {
  'type': EntryType.values,
  'amount': [100, 0, -5, 123456, 1 << 40],
  'date': [DateTime.utc(2026, 3, 1), DateTime.utc(1999, 12, 31)],
  'account': ['a', 'b'],
  'category': ['', '飲食', feeCategory, otherIncomeCategory, '轉帳'],
  'note': ['', reconcileNote, '午餐', '一個很長而且不會重複的備註 #1'],
  'to': [null, 'b'],
  'holding': [null, '2330'],
  'shares': [0, 10, -3],
  'recurring': [null, 'r1'],
  'merchant': ['', '全聯'],
  'tags': [
    const <String>[],
    ['家用'],
    ['甲', '乙'],
  ],
  'parts': [
    const <(String, int)>[],
    [('飲食', 60), ('交通', 40)],
    [(feeCategory, 5)],
  ],
  'fee': [0, 20],
  'tax': [0, 7],
  'refundOf': [null, 'e0'],
  'installments': [0, 1, 6],
  'average': [false, true],
  'split': [false, true],
  'home': [null, 300, 0],
  'received': [null, 50],
  'group': [null, 'g'],
  'dayTrade': [false, true],
  'mark': [null, ...EntryMark.values],
  'settles': [
    const <String>[],
    ['x', 'y'],
  ],
  'feeAs': [null, interestCategory, '飲食'],
  'loanPeriod': [null, 3],
};

Entry _entry(int i, Map<String, Object?> v) => Entry(
  id: 'e$i',
  date: v['date']! as DateTime,
  type: v['type']! as EntryType,
  amount: v['amount']! as int,
  account: v['account']! as String,
  category: v['category']! as String,
  note: v['note']! as String,
  to: v['to'] as String?,
  holding: v['holding'] as String?,
  shares: v['shares']! as int,
  recurring: v['recurring'] as String?,
  merchant: v['merchant']! as String,
  tags: v['tags']! as List<String>,
  parts: v['parts']! as List<(String, int)>,
  fee: v['fee']! as int,
  tax: v['tax']! as int,
  refundOf: v['refundOf'] as String?,
  installments: v['installments']! as int,
  average: v['average']! as bool,
  split: v['split']! as bool,
  home: v['home'] as int?,
  received: v['received'] as int?,
  group: v['group'] as String?,
  dayTrade: v['dayTrade']! as bool,
  mark: v['mark'] as EntryMark?,
  settles: v['settles']! as List<String>,
  feeAs: v['feeAs'] as String?,
  loanPeriod: v['loanPeriod'] as int?,
);

/// Every field alone at each of its values, each type with every field
/// set, then mixes: each field its default half the time.
List<Entry> _generated() {
  final defaults = {
    for (final MapEntry(:key, :value) in _values.entries) key: value.first,
  };
  final out = <Entry>[_entry(0, defaults)];
  for (final type in EntryType.values) {
    for (final MapEntry(:key, :value) in _values.entries) {
      for (final one in value.skip(1)) {
        out.add(_entry(out.length, {...defaults, 'type': type, key: one}));
      }
    }
    out.add(
      _entry(out.length, {
        for (final MapEntry(:key, :value) in _values.entries) key: value.last,
        'type': type,
      }),
    );
  }
  final r = Random(4);
  while (out.length < 4000) {
    out.add(
      _entry(out.length, {
        for (final MapEntry(:key, :value) in _values.entries)
          key: r.nextBool() ? value.first : value[r.nextInt(value.length)],
      }),
    );
  }
  return out;
}

/// What [e] answers, as one line: each field, each figure, its JSON.
String _describe(Entry e) {
  String safe(Object? Function() read) {
    try {
      return '${read()}';
    } catch (error) {
      return 'throws ${error.runtimeType}';
    }
  }

  return [
    e.id,
    e.date,
    e.type,
    e.amount,
    e.account,
    e.category,
    e.note,
    e.to,
    e.holding,
    e.shares,
    e.recurring,
    e.merchant,
    e.tags,
    e.parts,
    e.fee,
    e.tax,
    e.refundOf,
    e.installments,
    e.average,
    e.split,
    e.home,
    e.received,
    e.group,
    e.dayTrade,
    e.mark,
    e.settles,
    e.feeAs,
    e.loanPeriod,
    e.isRefund,
    e.isReconciliation,
    e.isReconciliationByShape,
    e.worth,
    e.arrived,
    safe(() => e.spending),
    e.isReduction,
    safe(() => e.settlement),
    safe(() => e.dividendNet),
    safe(() => e.earning),
    safe(() => e.spendingParts),
    e.amountParts,
    e.title,
    e.isInvestment,
    jsonEncode(entryToJson(e)),
  ].join('|');
}

/// What [e] answers and what each of its `with`s gives.
String _answers(Entry e) =>
    [for (final made in _withs) _made(() => made(e))].join('\n');

String _made(Entry Function() make) {
  try {
    return _describe(make());
  } catch (error) {
    return 'throws ${error.runtimeType}';
  }
}

/// Each way an entry is made from another, the entry itself first.
final List<Entry Function(Entry)> _withs = [
  (e) => e,
  (e) => e.withId('z'),
  (e) => e.withAccount('c'),
  (e) => e.withLabels(),
  (e) => e.withLabels(merchant: 'm'),
  (e) => e.withLabels(tags: ['t']),
  (e) => e.withCategory('新'),
  (e) => e.withCategory('新', from: '飲食'),
  (e) => e.withCategory('新', from: interestCategory),
  (e) => e.withCategory(feeCategory, from: '交通'),
  (e) => e.inGroup('g2'),
  (e) => e.inGroup(null, id: 'q', amount: 7),
  (e) => e.inGroup('g3', amount: e.amount ~/ 3),
  (e) => e.withLinks(),
  (e) => e.withLinks(
    group: 'g',
    recurring: 'r',
    mark: EntryMark.invoice,
    dayTrade: true,
  ),
  (e) => e.withShare(
    account: 's',
    category: '購物',
    parts: const [('購物', 1)],
    tags: const ['退'],
    home: 11,
  ),
  (e) => e.withWorth(home: null, received: null),
  (e) => e.withWorth(home: 9, received: 8),
  (e) => entryFromJson(entryToJson(e)),
];

/// FNV-1a over [lines], as 16 hex digits.
String _digest(List<String> lines) {
  var hash = 0xcbf29ce484222325;
  for (final unit in lines.join('\n').codeUnits) {
    hash = (hash ^ unit) * 0x100000001b3;
  }
  String half(int bits) => bits.toRadixString(16).padLeft(8, '0');
  return half(hash >>> 32) + half(hash & 0xffffffff);
}

/// Each batch's digest, taken from the entry kept whole (3ed0f03).
const _golden = [
  'cf9582955cfb8535',
  '3ac3d15ab54af72b',
  '9b149914f595bf99',
  '953d58110f8a44d1',
  '6f7cd502050e6456',
  'f7fccc8c79694739',
  'df6a9f1bcb87828d',
  '42d10f85d29d9de6',
  'd9aa206368314496',
  'ba97795e96961b34',
  'c75c01cfef58a4b6',
  'b9a7153b63e9fa19',
  '39ab12a82e990550',
  '4232f4f16dd0e4d8',
  'a7f9560825a70008',
  'e92a1e619462627a',
  '1d493267b6c0ddaa',
  'e12cc8872cab8741',
  'ce13d4c0cf21c79e',
  '115bc851cab55db7',
  '1d2b11b0a5618012',
  '11ee5a889a627246',
  '4a2744059926232e',
  '1fdc1a23048739f7',
  'e3bb99dc0f59a1ec',
  '44103ae0deaa4624',
  'f2105f21fe07d104',
  'd969ba1bc09b1909',
  '5ff6d23d71cede31',
  '1b65aaffb0d9d874',
  'efe055c71e7ae5b6',
  '6ed153dd75b0ef35',
  '6780239fdacda0bb',
  '4c5c101df7fa0b64',
  'caacfd544d4ef3c8',
  'a10ac71118556bc5',
  '198cbd807dfd776f',
  '4cd7e268da93f4f4',
  '74de1e89d5076f1c',
  'a4cdfca4b848712e',
];
