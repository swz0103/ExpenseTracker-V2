import '../../models/models.dart';
import 'field_reads.dart';
import 'record_json.dart' show lastFourOf;

/// A capture (自動帶入) as its row keeps it: what is not set is left out,
/// and the minute it was spent is kept as the day and the minute of it.
///
/// A trade is beside its words in `text`, its `amount` nothing: a version
/// that does not know `trade` shows those as a message it could not read,
/// books nothing of it, and keeps the field as it is.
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
  'trade': ?_tradeToJson(c.trade),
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
  final id = needWords(json, 'id');
  final at = dateOf(needWords(json, 'day')).add(Duration(minutes: minute));
  final text = wordsOrNone(json, 'text');
  final unverified = json['unverified'] == true;
  final state = switch (wordsOrNone(json, 'state')) {
    null => CaptureState.waiting,
    final name =>
      CaptureState.values.asNameMap()[name] ??
          (throw FormatException('state: $name is none')),
  };
  if (_tradeOrNone(json) case final trade?) {
    return Capture.traded(
      id: id,
      at: at,
      trade: trade,
      text: text!,
      unverified: unverified,
      sources: List.unmodifiable(sources),
      state: state,
    );
  }
  return Capture(
    id: id,
    amount: intOf(json['amount']),
    at: at,
    merchant: wordsOrNone(json, 'merchant') ?? '',
    lastFour: lastFourOf(json['lastFour']),
    kind: wordsOrNone(json, 'kind'),
    invoice: wordsOrNone(json, 'invoice'),
    text: text,
    unverified: unverified,
    sources: List.unmodifiable(sources),
    state: state,
  );
});

Map<String, Object?>? _tradeToJson(CaptureTrade? t) => t == null
    ? null
    : {
        if (t.sell) 'sell': true,
        'name': t.name,
        'code': ?t.code,
        'shares': t.shares,
        'price': ?t.price,
        'amount': t.amount,
        if (t.fee != 0) 'fee': t.fee,
        if (t.tax != 0) 'tax': t.tax,
        if (t.dayTrade) 'dayTrade': true,
        if (!t.agrees) 'differs': true,
        'settles': ?switch (t.settles) {
          final day? => dayText(day),
          null => null,
        },
      };

/// Every key this version writes of a trade.
const _tradeKeys = {
  'sell',
  'name',
  'code',
  'shares',
  'price',
  'amount',
  'fee',
  'tax',
  'dayTrade',
  'differs',
  'settles',
};

/// The trade [capture] keeps; null for none, or for one not written as
/// this version writes them ([tradeUnread]).
CaptureTrade? _tradeOrNone(Map<String, Object?> capture) {
  if (capture['text'] is! String) return null;
  if (capture['trade']
      case {
            'name': final String name,
            'shares': final int shares,
            'amount': final int amount,
          } &&
          final Map<String, Object?> json
      when _tradeKeys.containsAll(json.keys)) {
    final told = (
      json['code'],
      json['price'],
      json['fee'],
      json['tax'],
      json['settles'],
    );
    if (told
        case (
          final String? code,
          final num? price,
          final int? fee,
          final int? tax,
          final String? settles,
        )
        when settles == null || _dayOrNone(settles) != null) {
      return CaptureTrade(
        sell: json['sell'] == true,
        name: name,
        code: code,
        shares: shares,
        price: price?.toDouble(),
        amount: amount,
        fee: fee ?? 0,
        tax: tax ?? 0,
        dayTrade: json['dayTrade'] == true,
        agrees: json['differs'] != true,
        settles: settles == null ? null : _dayOrNone(settles),
      );
    }
  }
  return null;
}

/// The day [dayText] wrote, as [dateOf] has it; null for what is none.
DateTime? _dayOrNone(String text) {
  final midnight = '${text}T00:00:00.000Z';
  final day = DateTime.tryParse(midnight);
  return day?.toIso8601String() == midnight ? day : null;
}

/// Whether the trade [capture] keeps is written in a way this version does
/// not know: it is then told by its words, and the field kept as a later
/// version wrote it.
bool tradeUnread(Map<String, Object?> capture) =>
    capture['trade'] != null && _tradeOrNone(capture) == null;
