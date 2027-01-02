import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:flutter_test/flutter_test.dart';

/// An entry keeps the fields most entries leave as they are in
/// one object beside it, made only when one of them is set. What an entry
/// answers is the same as before: every field, every figure worked out of
/// it, its JSON, what each `with` gives and how it compares. Each batch's
/// digest was taken from the entry as it was before (`GOLDEN=1` prints
/// them), over every field alone and thousands of entries mixing them.
/// Retaken twice since, on purpose: a dividend's fee now comes off what it
/// brings in, and an adjustment told by its shape is given its mark when it
/// is put under another category, which would no longer tell it; each
/// changes the batches holding one.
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
  // The marks there were when the digests were taken: one added since
  // would change which entries are made, not what one answers.
  'mark': [
    null,
    for (final mark in EntryMark.values)
      if (mark != EntryMark.undated) mark,
  ],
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

/// Each batch's digest, taken while an entry was still kept whole.
const _golden = [
  'cf9582955cfb8535',
  '3ac3d15ab54af72b',
  '908545dbb92c6e2a',
  '0714bd251b6db241',
  '8277b4b4f6e93aa9',
  'af5a1e2db7b153f0',
  'ad3e2939dfe01056',
  '42d10f85d29d9de6',
  '401eca0b9611898c',
  '1ace48aedce02921',
  '35bdc7a88014f807',
  '852c7c85f76ff6e5',
  '39ab12a82e990550',
  'cc4d857769462a58',
  '427b2ef12b9d4354',
  'af05ec87a57a0ba5',
  '9494b2e4b517df16',
  'ee3ee62d7b75f343',
  'fd36c770005cd5ca',
  '065315d53b722008',
  '95afa17793008c9d',
  '32866b1a7cfe004f',
  'df06337fb9914f28',
  'fda2b1ab69d4f79e',
  'bf1130f0fe12b707',
  '44103ae0deaa4624',
  '05163704d058a990',
  '5d74a625cf41312c',
  '4f8a61d3a5431a4f',
  '457f00eb4404b59c',
  '8977a5588e48dedd',
  'fc70d50f2dfa1012',
  'c653d545ef0bf393',
  '40fad134c1179941',
  '6dd409e4f2b77f8b',
  '6e5b80c7f12a8c66',
  '60061b35af0681b4',
  '18ea1a0ac528f87a',
  'e60964162c034b9d',
  'c957710fd92311a8',
];
