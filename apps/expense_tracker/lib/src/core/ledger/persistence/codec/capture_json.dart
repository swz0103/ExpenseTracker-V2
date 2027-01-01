import '../../models/models.dart';
import 'field_reads.dart';
import 'record_json.dart' show lastFourOf;

/// A capture (自動帶入) as its row keeps it: what is not set is left out,
/// and the minute it was spent is kept as the day and the minute of it.
Map<String, Object?> captureToJson(Capture c) => {
  'id': c.id,
  'amount': c.amount,
  'day': dayText(c.at),
  'minute': c.at.hour * 60 + c.at.minute,
  if (c.merchant.isNotEmpty) 'merchant': c.merchant,
  'lastFour': ?c.lastFour,
  'kind': ?c.kind,
  'invoice': ?c.invoice,
  'text': ?c.text,
  if (c.unverified) 'unverified': true,
  'sources': [
    for (final s in c.sources) {'id': s.id, 'from': s.from},
  ],
  if (c.state != CaptureState.waiting) 'state': c.state.name,
};

Capture captureFromJson(Map<String, Object?> json) => readRecord(() {
  final minute = intOf(json['minute']);
  if (minute < 0 || minute >= 24 * 60) {
    throw const FormatException('minute: not one of a day');
  }
  final sources = [
    for (final source
        in (listOrNone(json, 'sources') ?? const [])
            .cast<Map<String, Object?>>())
      CaptureSource(needWords(source, 'id'), needWords(source, 'from')),
  ];
  if (sources.isEmpty) throw const FormatException('sources: none');
  return Capture(
    id: needWords(json, 'id'),
    amount: intOf(json['amount']),
    at: dateOf(needWords(json, 'day')).add(Duration(minutes: minute)),
    merchant: wordsOrNone(json, 'merchant') ?? '',
    lastFour: lastFourOf(json['lastFour']),
    kind: wordsOrNone(json, 'kind'),
    invoice: wordsOrNone(json, 'invoice'),
    text: wordsOrNone(json, 'text'),
    unverified: json['unverified'] == true,
    sources: List.unmodifiable(sources),
    state: switch (wordsOrNone(json, 'state')) {
      null => CaptureState.waiting,
      final name =>
        CaptureState.values.asNameMap()[name] ??
            (throw FormatException('state: $name is none')),
    },
  );
});
